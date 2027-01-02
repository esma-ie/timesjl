# M1.6 change 10: the marginal costs of trade, PAR_IPRIC, REG_IREC and CST_IREC
# (src/report/cost_ann_ire.jl).
# GAMS: cost_ann.rpt L124-161, v4.9.8.
#
# Hand-made states (no file, no GAMS): one small case of two regions, each statement with the
# entries it makes and the ones its conditions keep out; the expected numbers are written out from
# the GAMS lines. The values with -INF are the ones GAMS 54.6.1 gives in small programs of the same
# shapes (G124). With TIMESJL_LAYER4_REFERENCE (reference run folders, `;` between them, as
# test_rpt_layer4.jl reads it) also against GAMS: with PAR_IRE as `final/` has it (sol_ire.rpt,
# M1.6 change 5), PAR_IPRIC, REG_IREC and CST_IREC equal `final/`.

using Test
using TIMES
using TIMES: ReportState, postsolve_state, rpt_records, rpt_set, rpt_param, rpt_put!, cost_ann_ire!

module CostAnnIreHelpers
import TIMES
const Ref = TIMES.Reference

"""
A state in memory. `syms`: `name => (domain, records)` for a set (records: keys) or a parameter
(a Dict key => value; a value 0.0 is EPS), `name => (:equ, domain, Dict(key => marginal))` for an
equation (a marginal 0.0 is EPS), `name => "TARGET"` for an alias. A later entry of the same name
replaces an earlier one. The labels are in the order the records first name them.
"""
function state(syms)
    spec = Dict{String,Any}()
    order = String[]
    for (name, s) in syms
        haskey(spec, name) || push!(order, name)
        spec[name] = s
    end
    infos = Dict{String,Ref.SymbolInfo}()
    records = Dict{String,Any}()
    uels = String[]
    for name in order
        s = spec[name]
        if s isa String
            infos[name] = Ref.SymbolInfo(name, :alias, "", 1, ["*"], "", 0, nothing, s)
            continue
        end
        if s[1] === :equ
            _, domain, recs = s
            N = length(domain)
            ks = sort!(NTuple{N,String}[NTuple{N,String}(k) for k in keys(recs)])
            n = length(ks)
            info = Ref.SymbolInfo(name, :equation, "eq", N, String.(domain), "", n, nothing, nothing)
            vals = Dict("level" => zeros(n), "marginal" => Float64[recs[k] for k in ks], "lower" => zeros(n),
                        "upper" => zeros(n), "scale" => ones(n))
            svs = Dict(c => fill(Ref.SV_NONE, n) for c in keys(vals))
            svs["marginal"] = Ref.SpecialValue[recs[k] == 0.0 ? Ref.SV_EPS : Ref.SV_NONE for k in ks]
            records[name] = Ref.SymbolRecords{N}(info, ks, vals, svs, String[])
        else
            domain, recs = s
            N = length(domain)
            if recs isa AbstractDict
                ks = sort!(NTuple{N,String}[NTuple{N,String}(k) for k in keys(recs)])
                vals = Float64[recs[k] == 0.0 ? -0.0 : recs[k] for k in ks]
                svs = Ref.SpecialValue[recs[k] == 0.0 ? Ref.SV_EPS : Ref.SV_NONE for k in ks]
                info = Ref.SymbolInfo(name, :parameter, "", N, String.(domain), "", length(ks), nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict("value" => vals), Dict("value" => svs), String[])
            else
                ks = NTuple{N,String}[NTuple{N,String}(r) for r in recs]
                info = Ref.SymbolInfo(name, :set, "", N, String.(domain), "", length(ks), nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict{String,Vector{Float64}}(),
                                                     Dict{String,Vector{Ref.SpecialValue}}(), String[])
            end
        end
        infos[name] = records[name].info
        for k in records[name].keys, l in k
            l in uels || push!(uels, l)
        end
    end
    rank, from, _ = TIMES.gams_label_rank(String[], uels, (records[k] for k in order if haskey(records, k)))
    return TIMES.ReportState("hand-made", uels, rank, length(rank) - length(from), from, "test", infos, order, records,
                             Set{String}(), Dict{String,Any}(), Dict{String,String}(), 1.0, 1.0)
end

none(n) = Dict{NTuple{n,String},Float64}()
noset(n) = NTuple{n,String}[]
const A = "ANNUAL"

"""
The symbols cost_ann.rpt L126-160 reads and writes, with one small case, then `over` (name => spec).
Regions R1 and R2 of the model, EXT outside it. Trade processes:
- X: R1 exports G, R2 imports it as G and as H (bilateral; the equation is on R2's import);
- X2: as X for G, and with a link to EXT;
- MK: a market in R1 (the link G to H inside R1, RPC_MARKET on the import of H), which R2 takes K from;
- D: R1's export of G has the equation (RPC_EQIRE 'EXP'), R2 imports G in the timeslice W.
"""
function base(over=Pair{String,Any}[]; h2=false)
    b = Pair{String,Any}[
        # the label order: H2 after H here, before it with h2=true
        "COM" => (["*"], h2 ? [("H2",), ("G",), ("H",), ("K",)] : [("G",), ("H",), ("K",), ("H2",)]), "C" => "COM",
        "ALL_REG" => (["*"], [("R1",), ("R2",), ("EXT",)]),
        "REG" => (["ALL_REG"], [("R1",), ("R2",)]), "R" => "REG",
        "PRC" => (["*"], [("X",), ("X2",), ("MK",), ("D",), ("OLD",)]), "P" => "PRC",
        "ALLYEAR" => (["*"], [("2030",), ("2040",), ("2050",)]),
        "MILESTONYR" => (["ALLYEAR"], [("2030",), ("2040",), ("2050",)]), "T" => "MILESTONYR",
        "MODLYEAR" => (["ALLYEAR"], [("2030",), ("2040",), ("2050",)]), "V" => "MODLYEAR",
        "ALL_TS" => (["*"], [(A,), ("W",)]),
        "IMPEXP" => (["*"], [("IMP",), ("EXP",)]),
        "IO" => (["*"], [("IN",), ("OUT",)]),
        "SOW" => (["*"], [("1",), ("2",)]),
        "RTP" => (["R", "ALLYEAR", "P"], [(r, t, p) for r in ("R1", "R2") for t in ("2030", "2040", "2050") for p in ("X", "MK", "D")]),
        # EQ_IRE.M(R,T,P,C,IE,S)
        "EQ_IRE" => (:equ, ["R", "ALLYEAR", "P", "C", "IE", "S"], Dict(
            ("R2", "2030", "X", "G", "IMP", A) => -4.0,
            ("R2", "2040", "X", "G", "IMP", A) => 5.0, ("R2", "2040", "X", "G", "IMP", "W") => 10.0, ("R2", "2040", "X", "H", "IMP", A) => 2.0,
            ("R2", "2050", "X", "G", "IMP", A) => 0.0,                       # EPS
            ("R2", "2030", "X2", "G", "IMP", A) => -4.0,                     # (R2,2030,X2) is not in RTP
            ("R1", "2030", "MK", "H", "IMP", A) => -6.0, ("R1", "2030", "MK", "H", "IMP", "W") => -2.0,
            ("R2", "2040", "MK", "K", "IMP", "W") => -1.0,
            ("R1", "2030", "D", "G", "EXP", A) => 8.0)),
        # TOP_IRE(R1,C1,R2,C2,P)
        "TOP_IRE" => (["ALL_REG", "COM", "ALL_REG", "COM", "PRC"], [
            ("R1", "G", "R2", "G", "X"), ("R1", "G", "R2", "H", "X"),
            ("R1", "G", "R2", "G", "X2"), ("R1", "G", "EXT", "G", "X2"),
            ("R1", "G", "R1", "H", "MK"), ("R1", "G", "R2", "K", "MK"),
            ("R1", "G", "R2", "G", "D")]),
        "RPC_MARKET" => (["R", "P", "C", "IE"], [("R1", "MK", "H", "IMP"), ("R1", "MK", "H2", "IMP"), ("R1", "MK", "G", "EXP")]),
        "RPC_EQIRE" => (["R", "P", "C", "IE"], [("R2", "X", "G", "IMP"), ("R1", "D", "G", "EXP")]),
        "RPC_IREIO" => (["R", "P", "C", "IE", "IO"], [
            ("R2", "X", "G", "IMP", "IN"), ("R1", "X", "G", "EXP", "IN"), ("R1", "X2", "G", "EXP", "IN"), ("R1", "MK", "H", "IMP", "OUT")]),
        "RTPCS_VARF" => (["ALL_REG", "ALLYEAR", "P", "C", "ALL_TS"], [
            ("R1", "2030", "X", "G", A), ("R1", "2040", "X", "G", A), ("R1", "2050", "X", "G", A), ("R1", "2030", "X2", "G", A),
            ("R2", "2030", "MK", "K", "W"), ("R2", "2040", "MK", "K", "W"),
            ("R2", "2030", "D", "G", "W"),
            ("R2", "2030", "X", "G", A), ("R2", "2050", "X", "G", A)]),     # not (R2,2040,X,G,ANNUAL)
        # RS_TREE(R,S1,S2); R1 has (ANNUAL,W) and not (W,ANNUAL): L136 reads it as (TS,ALL_TS)
        "RS_TREE" => (["ALL_REG", "TS", "TS"], [("R1", A, A), ("R1", A, "W"), ("R2", A, "W"), ("R2", "W", "W")]),
        "RS_FR" => (["R", "S", "S"], Dict(("R1", A, A) => 1.0, ("R1", "W", A) => 0.1, ("R2", A, "W") => 0.25, ("R2", "W", "W") => 1.0)),
        "IRE_TSCVT" => (["ALL_REG", "ALL_TS", "ALL_REG", "ALL_TS"], Dict(
            ("R1", A, "R2", A) => 1.0, ("R1", "W", "R2", "W") => 0.5, ("R2", A, "R1", A) => 1.0, ("R2", "W", "R1", "W") => 0.5)),
        "IRE_CCVT" => (["ALL_REG", "COM", "ALL_REG", "COM"], Dict(
            ("R1", "G", "R2", "G") => 2.0, ("R1", "G", "R2", "H") => 1.0, ("R1", "G", "R1", "H") => 3.0, ("R2", "K", "R1", "G") => 0.5,
            ("R2", "G", "R1", "G") => 2.0)),
        "IRE_FLO" => (["ALL_R", "ALLYEAR", "PRC", "COM", "ALL_R", "COM", "TS"], Dict(
            ("R1", "2030", "X", "G", "R2", "G", A) => 0.9, ("R1", "2040", "X", "G", "R2", "G", A) => 0.9, ("R1", "2050", "X", "G", "R2", "G", A) => 0.9,
            ("R1", "2040", "X", "G", "R2", "G", "W") => 1.0, ("R1", "2040", "X", "G", "R2", "H", A) => 0.5,
            ("R1", "2030", "X2", "G", "R2", "G", A) => 0.9,
            ("R1", "2030", "D", "G", "R2", "G", "W") => 0.8)),
        "COEF_PVT" => (["R", "T"], Dict((r, t) => v for r in ("R1", "R2") for (t, v) in (("2030", 2.0), ("2040", 4.0), ("2050", 5.0)))),
        # PAR_IRE(R,V,T,P,C,S,IE), as sol_ire.rpt leaves it
        "PAR_IRE" => (["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IMPEXP"], Dict(
            ("R2", "2030", "2030", "X", "G", A, "IMP") => 10.0, ("R2", "2030", "2040", "X", "G", A, "IMP") => 2.0,
            ("R1", "2040", "2040", "X", "G", A, "EXP") => 3.0, ("R2", "2050", "2050", "X", "G", A, "IMP") => 7.0,
            ("R1", "2030", "2030", "MK", "H", A, "IMP") => 1.0)),            # RPC_IREIO has it 'OUT' only
        "RP_IRE" => (["ALL_REG", "P"], [(r, p) for r in ("R1", "R2") for p in ("X", "MK", "D")]),
        "RTP_VINTYR" => (["REG", "ALLYEAR", "ALLYEAR", "PRC"], [
            ("R2", "2030", "2030", "X"), ("R2", "2030", "2040", "X"), ("R1", "2040", "2040", "X"), ("R2", "2050", "2050", "X"),
            ("R1", "2030", "2030", "MK")]),
        "RPCS_VAR" => (["R", "P", "C", "ALL_TS"], [("R2", "X", "G", A), ("R1", "X", "G", A), ("R1", "MK", "H", A)]),
        "RPC" => (["R", "P", "C"], [("R2", "X", "G"), ("R1", "X", "G"), ("R1", "MK", "H")]),
        # what is there before: work symbols with something left in them, and what L126 and L153 clear
        "CG_GRP" => (["REG", "PRC", "CG", "CG"], [("R2", "MK", "K", "K")]),
        "PRC_YMAX" => (["REG", "PRC"], Dict(("R2", "OLD") => 1.0)),
        "PAR_XPRI" => (["R", "T", "P", "C", "TS", "REG", "COM"], Dict(("R2", "2030", "OLD", "G", A, "R1", "G") => 5.0)),
        "PAR_IPRIC" => (["R", "ALLYEAR", "P", "C", "TS", "IE"], Dict(("R1", "2030", "OLD", "G", A, "IMP") => 99.0)),
        "OBJ_YES" => (["REG", "ALLYEAR", "P"], [("R1", "2030", "X")]),
        "CSTVNT" => (["J", "R", "LL", "YEAR", "P", "SYSUC"], Dict(("1", "R1", "2030", "2030", "X", "INV") => 1.0)),
        "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2030", "X", "EUR") => 1.0)),
        "RTP_OBJ" => (["J", "R", "ALLYEAR", "P", "CUR"], Dict(("1", "R1", "2030", "X", "EUR") => 1.0)),
        "RTP_NPV" => (["J", "R", "ALLYEAR", "P", "CUR"], Dict(("1", "R1", "2030", "X", "EUR") => 1.0)),
        "COEF_CRF" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2030", "X", "EUR") => 1.0)),
        "COEF_RVPT" => (["R", "ALLYEAR", "P", "T"], Dict(("R1", "2030", "X", "2030") => 1.0)),
        "REG_IREC" => (["REG"], none(1)),
        "CST_IREC" => (["R", "ALLYEAR", "T", "P", "C"], none(5)),
        "SREG_IREC" => (["SOW", "REG"], none(2)),
        "SCST_IREC" => (["SOW", "R", "ALLYEAR", "T", "P", "C"], none(6)),
        "SPAR_IPRIC" => (["SOW", "R", "ALLYEAR", "P", "C", "TS", "IE"], none(7)),
    ]
    append!(b, over)
    return state(b)
end

"the spec of `name` in `base()` with the entries `drop` taken out and `add` put in"
function changed(st0, name; drop=(), add=())
    r = TIMES.rpt_records(st0, name)
    if haskey(r.values, "value")
        d = Dict(k => (r.special["value"][i] == Ref.SV_EPS ? 0.0 : r.values["value"][i]) for (i, k) in enumerate(r.keys))
        foreach(k -> delete!(d, k), drop)
        foreach(p -> d[p[1]] = p[2], add)
        return name => (r.info.domain, d)
    end
    return name => (r.info.domain, vcat([k for k in r.keys if !(k in drop)], collect(add)))
end

"the marginals of the equation `name` in `st0` with the entries `drop` taken out and `add` put in"
function mchanged(st0, name; drop=(), add=())
    r = TIMES.rpt_records(st0, name)
    d = Dict(k => (r.special["marginal"][i] == Ref.SV_EPS ? 0.0 : r.values["marginal"][i]) for (i, k) in enumerate(r.keys))
    foreach(k -> delete!(d, k), drop)
    foreach(p -> d[p[1]] = p[2], add)
    return name => (:equ, r.info.domain, d)
end
end # module

const CI = CostAnnIreHelpers
ci_val(st, name) = rpt_param(st, name).values
const CIA = "ANNUAL"

@testset "cost_ann.rpt L126-146, L151: PAR_IPRIC" begin
    st = CI.base()
    counts = Dict{String,Int}()
    @test cost_ann_ire!(st; counts) === st
    p = ci_val(st, "PAR_IPRIC")
    # L127: minus the marginal of the import equation, for (R,T,P) of RTP; L151: divided by COEF_PVT (2, 4, 5)
    @test p[("R2", "2030", "X", "G", CIA, "IMP")] == 4.0 / 2
    @test p[("R2", "2040", "X", "G", CIA, "IMP")] == -5.0 / 4
    @test p[("R2", "2040", "X", "G", "W", "IMP")] == -10.0 / 4
    @test p[("R2", "2040", "X", "H", CIA, "IMP")] == -2.0 / 4
    @test p[("R1", "2030", "MK", "H", CIA, "IMP")] == 6.0 / 2
    @test p[("R1", "2030", "MK", "H", "W", "IMP")] == 2.0 / 2
    @test !haskey(p, ("R2", "2030", "X2", "G", CIA, "IMP"))          # (R2,2030,X2) is not in RTP
    # L129-133, the market MK: CG_GRP(R1,MK,G,H) from TOP_IRE(R1,G,R1,H,MK) (L128), RPC_MARKET(R1,MK,H,'IMP'),
    # TOP_IRE(R1,G,R2,K,MK); for (R2,2030,MK,K,W): ALL_TS=ANNUAL, S=ANNUAL: -6 * 3 * 0.5 * 0.25 * 1 = -2.25;
    # ALL_TS=W, S=W: -2 * 3 * 0.5 * 1 * 0.5 = -1.5; minus the sum is 3.75
    @test p[("R2", "2030", "MK", "K", "W", "IMP")] == 3.75 / 2
    # in 2040 the market has no marginal: the `=` of L130 removes what L127 wrote from EQ_IRE.M(R2,2040,MK,K,'IMP',W)
    @test !haskey(p, ("R2", "2040", "MK", "K", "W", "IMP"))
    # L135-139, the export of X from R1. 2030: PAR_XPRI is -4 * 0.9 * 2 * 1 * 1 = -7.2 to (R2,G) and nothing to
    # (R2,H): the maximum over both members is 0, no entry
    @test !haskey(p, ("R1", "2030", "X", "G", CIA, "EXP"))
    # 2040: to (R2,G) 5 * 0.9 * 2 * 1 * 1 = 9 through ANNUAL, and 10 * 1 * 2 * 0.1 * 0.5 = 1 through W, which
    # RS_TREE(R1,ANNUAL,W) reaches (L136: RS_TREE(R,TS,ALL_TS)); to (R2,H) 2 * 0.5 * 1 * 1 * 1 = 1; the maximum is 10
    @test p[("R1", "2040", "X", "G", CIA, "EXP")] == 10.0 / 4
    # 2050: the marginal is EPS: PAR_XPRI is EPS, MAX(EPS, 0) is EPS, `$=` assigns it, EPS / 5 is EPS
    @test p[("R1", "2050", "X", "G", CIA, "EXP")] == 0.0
    @test p[("R2", "2050", "X", "G", CIA, "IMP")] == 0.0
    # X2: the member of TOP_IRE to EXT is not one of SMAX's (REG is the model's regions): -7.2 stays
    @test p[("R1", "2030", "X2", "G", CIA, "EXP")] == -7.2 / 2
    # L141: the marginal of the export equation
    @test p[("R1", "2030", "D", "G", CIA, "EXP")] == 8.0 / 2
    # L142-146, RPC_EQIRE(R1,D,G,'EXP'), TOP_IRE(R1,G,R2,G,D), (R2,2030,D,G,W): ALL_TS=ANNUAL, S=ANNUAL:
    # 8 / 0.8 * 2 * 0.25 * 1 = 5 (IRE_FLO at TS=W); ALL_TS=W, S=W: no marginal, 0; minus the sum is -5
    @test p[("R2", "2030", "D", "G", "W", "IMP")] == -5.0 / 2
    @test length(p) == 13                                            # and L126 cleared the entry of OLD
    @test counts == Dict("L127" => 8, "L130" => 1, "L135" => 5, "L139" => 3, "L141" => 1, "L143" => 1, "L148" => 2, "L150" => 2, "L159" => 3)
    r = rpt_records(st, "PAR_IPRIC")
    @test count(==(TIMES.Reference.SV_EPS), r.special["value"]) == 2
end

@testset "cost_ann.rpt L148-150, L159-160: PRC_YMAX, REG_IREC, CST_IREC" begin
    st = CI.base()
    cost_ann_ire!(st)
    # L148, with the prices before L151: (R2,X): 4 * 10 + (-5) * 2 + EPS * 7 = 30; (R1,X): 10 * 3 = 30;
    # MK's import of H is 'OUT' in RPC_IREIO: not in the sum; the entry of OLD stays ($=)
    @test ci_val(st, "PRC_YMAX") == Dict(("R2", "X") => 30.0, ("R1", "X") => 30.0, ("R2", "OLD") => 1.0)
    # L150: the sum over every process, OLD included
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 31.0, ("R1",) => 30.0)
    # L159-160, with the prices after L151: 2 * 10; 2.5 * 3; EPS * 7 = EPS; (R2,2030,2040,X,G) has no
    # RTPCS_VARF(R2,2040,X,G,ANNUAL): no entry, though L148 (RPCS_VAR) counted it
    @test ci_val(st, "CST_IREC") == Dict(("R2", "2030", "2030", "X", "G") => 20.0, ("R1", "2040", "2040", "X", "G") => 7.5,
                                         ("R2", "2050", "2050", "X", "G") => 0.0)
end

@testset "cost_ann.rpt L126, L153: what is cleared" begin
    st = CI.base()
    cost_ann_ire!(st)
    for s in ("OBJ_YES", "CSTVNT", "CG_GRP", "PAR_OBJCAP", "PAR_XPRI", "RTP_OBJ", "RTP_NPV", "COEF_CRF", "COEF_RVPT")
        @test isempty(rpt_records(st, s).keys)
    end
    @test isempty(ci_val(st, "SREG_IREC")) && isempty(ci_val(st, "SCST_IREC")) && isempty(ci_val(st, "SPAR_IPRIC"))
end

@testset "cost_ann.rpt L128-133: the market loop in GAMS's order, a later member's `=` replaces an earlier one's" begin
    b = CI.base()
    # a second link inside R1, G to H2, with RPC_MARKET(R1,MK,H2,'IMP') and no marginal for H2: its member of
    # CG_GRP writes 0 to (R2,2030,MK,K,W). H2 after H in the label order: the entry is removed.
    link = CI.changed(b, "TOP_IRE"; add=[("R1", "G", "R1", "H2", "MK")])
    st = CI.base([link])
    cost_ann_ire!(st)
    @test !haskey(ci_val(st, "PAR_IPRIC"), ("R2", "2030", "MK", "K", "W", "IMP"))
    # H2 before H: the member of H comes last and its 3.75 stays
    st = CI.base([link]; h2=true)
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "MK", "K", "W", "IMP")] == 3.75 / 2
    # L128 takes only a link inside one region: with RPC_MARKET(R1,X,G,'IMP') the link R1.G to R2.G of X is no
    # member of CG_GRP, and what L127 wrote for R2's import through X stays
    st = CI.base([CI.changed(b, "RPC_MARKET"; add=[("R1", "X", "G", "IMP")])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "X", "G", CIA, "IMP")] == 4.0 / 2
    # L129's RPC_MARKET: a link inside R1 for X, G to K, with no RPC_MARKET(R1,X,K,'IMP'): its member of CG_GRP
    # does nothing, and what L127 wrote stays (the loop would write a 0 over it)
    st = CI.base([CI.changed(b, "TOP_IRE"; add=[("R1", "G", "R1", "K", "X")])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "X", "G", CIA, "IMP")] == 4.0 / 2
    # L128 adds to CG_GRP: the member (R2,MK,K,K) that was there before is a member of the loop. With
    # RPC_MARKET(R2,MK,K,'IMP') and TOP_IRE(R2,K,R1,G,MK), for (R1,2040,MK,G,W): ALL_TS=ANNUAL (RS_TREE(R1,ANNUAL,W)),
    # S=W by IRE_TSCVT(R1,ANNUAL,R2,W)=2: -(-1 * 4 * 0.5 * 0.5 * 2) = 2
    st = CI.base([CI.changed(b, "TOP_IRE"; add=[("R2", "K", "R1", "G", "MK")]), CI.changed(b, "RPC_MARKET"; add=[("R2", "MK", "K", "IMP")]),
                  CI.changed(b, "RTPCS_VARF"; add=[("R1", "2040", "MK", "G", "W")]),
                  CI.changed(b, "IRE_TSCVT"; add=[("R1", CIA, "R2", "W") => 2.0]),
                  CI.changed(b, "IRE_CCVT"; add=[("R2", "K", "R2", "K") => 4.0, ("R1", "G", "R2", "K") => 0.5]),
                  CI.changed(b, "RS_FR"; add=[("R1", CIA, "W") => 0.5])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2040", "MK", "G", "W", "IMP")] == 2.0 / 4
    # L130's TOP_IRE(REG,COM1,R,C,P) takes the market's own link too (R = REG). With RTPCS_VARF(R1,2030,MK,H,ANNUAL),
    # IRE_TSCVT(R1,ANNUAL,R1,ANNUAL)=1 and IRE_CCVT(R1,H,R1,G)=0.5: -(-6 * 3 * 0.5 * 1 * 1) = 9 replaces L127's 6
    st = CI.base([CI.changed(b, "RTPCS_VARF"; add=[("R1", "2030", "MK", "H", CIA)]),
                  CI.changed(b, "IRE_TSCVT"; add=[("R1", CIA, "R1", CIA) => 1.0]),
                  CI.changed(b, "IRE_CCVT"; add=[("R1", "H", "R1", "G") => 0.5])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2030", "MK", "H", CIA, "IMP")] == 9.0 / 2
end

@testset "cost_ann.rpt L135-141: the export price, single conditions" begin
    b = CI.base()
    # RTPCS_VARF(R,T,P,C,TS): T is a milestone year. An entry for 2035, with a marginal and an IRE_FLO, writes nothing
    # (and L151 is not asked for a COEF_PVT of 2035)
    st = CI.base(["ALLYEAR" => (["*"], [("2030",), ("2035",), ("2040",), ("2050",)]),
                  CI.changed(b, "RTPCS_VARF"; add=[("R1", "2035", "X", "G", CIA)]),
                  CI.mchanged(b, "EQ_IRE"; add=[("R2", "2035", "X", "G", "IMP", CIA) => 3.0]),
                  CI.changed(b, "IRE_FLO"; add=[("R1", "2035", "X", "G", "R2", "G", CIA) => 0.9])])
    cost_ann_ire!(st)
    @test length(ci_val(st, "PAR_IPRIC")) == 13 && !any(k -> k[2] == "2035", keys(ci_val(st, "PAR_IPRIC")))
    # RPC_IREIO(R,P,C,'EXP','IN'): an export that is 'OUT' gets no price from L135-139, though it has a link, a
    # marginal on the other side (3) and an IRE_FLO
    st = CI.base([CI.changed(b, "RPC_IREIO"; add=[("R1", "D", "G", "EXP", "OUT")]),
                  CI.changed(b, "RTPCS_VARF"; add=[("R1", "2040", "D", "G", CIA)]),
                  CI.mchanged(b, "EQ_IRE"; add=[("R2", "2040", "D", "G", "IMP", CIA) => 3.0]),
                  CI.changed(b, "IRE_FLO"; add=[("R1", "2040", "D", "G", "R2", "G", CIA) => 0.5])])
    cost_ann_ire!(st)
    @test !haskey(ci_val(st, "PAR_IPRIC"), ("R1", "2040", "D", "G", CIA, "EXP"))
    @test ci_val(st, "PAR_IPRIC")[("R2", "2040", "D", "G", CIA, "IMP")] == -3.0 / 4
    # L136-137 read the marginal of COM, the commodity on the importing side: with 30 on R2's import of H,
    # PAR_XPRI to (R2,H) is 30 * 0.5 * 1 * 1 * 1 = 15, above the 10 to (R2,G)
    st = CI.base([CI.mchanged(b, "EQ_IRE"; add=[("R2", "2040", "X", "H", "IMP", CIA) => 30.0])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2040", "X", "G", CIA, "EXP")] == 15.0 / 4
    # L141 comes after L139 and replaces its value where the export equation has a marginal (6 over the 10 of
    # 2040); its RTP(R,T,P): (R1,2030,X2) is not in RTP, and the -7.2 of L139 stays
    st = CI.base([CI.mchanged(b, "EQ_IRE"; add=[("R1", "2040", "X", "G", "EXP", CIA) => 6.0, ("R1", "2030", "X2", "G", "EXP", CIA) => 6.0])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2040", "X", "G", CIA, "EXP")] == 6.0 / 4
    @test ci_val(st, "PAR_IPRIC")[("R1", "2030", "X2", "G", CIA, "EXP")] == -7.2 / 2
end

@testset "cost_ann.rpt L142-146: the loop over RPC_EQIRE in GAMS's order, and its factors" begin
    b = CI.base()
    # a second export of D with the equation, K, linked to R2's G: both members write (R2,2030,D,G,W). With
    # IRE_TSCVT(R2,ANNUAL,R1,ANNUAL)=4: the member of G gives -(8 / 0.8 * 2 * 0.25 * 4) = -20; the member of K, with a
    # marginal of 3, IRE_FLO(R1,2030,D,K,R2,G,W)=0.5 and IRE_CCVT(R2,G,R1,K)=1, gives -(3 / 0.5 * 1 * 0.25 * 4) = -6.
    # K is after G in the label order, so its value stays.
    over = [CI.changed(b, "RPC_EQIRE"; add=[("R1", "D", "K", "EXP")]), CI.changed(b, "TOP_IRE"; add=[("R1", "K", "R2", "G", "D")]),
            CI.changed(b, "IRE_FLO"; add=[("R1", "2030", "D", "K", "R2", "G", "W") => 0.5]),
            CI.changed(b, "IRE_CCVT"; add=[("R2", "G", "R1", "K") => 1.0]),
            CI.changed(b, "IRE_TSCVT"; add=[("R2", CIA, "R1", CIA) => 4.0]),
            CI.mchanged(b, "EQ_IRE"; add=[("R1", "2030", "D", "K", "EXP", CIA) => 3.0])]
    st = CI.base(over)
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "D", "G", "W", "IMP")] == -6.0 / 2
    @test ci_val(st, "PAR_IPRIC")[("R1", "2030", "D", "K", CIA, "EXP")] == 3.0 / 2      # L141
    # without the second member the first one's value, with the factor IRE_TSCVT
    st = CI.base([CI.changed(b, "IRE_TSCVT"; add=[("R2", CIA, "R1", CIA) => 4.0])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "D", "G", "W", "IMP")] == -20.0 / 2
    # `=`: a sum of zero removes what L127 wrote. (R2,2040,D,G,W) has -4 from L127 and no marginal on R1's export in
    # 2040; IRE_FLO(R1,2040,D,G,R2,G,W) is there, since the division is evaluated for a zero marginal too
    st = CI.base([CI.changed(b, "RTPCS_VARF"; add=[("R2", "2040", "D", "G", "W")]),
                  CI.mchanged(b, "EQ_IRE"; add=[("R2", "2040", "D", "G", "IMP", "W") => 4.0]),
                  CI.changed(b, "IRE_FLO"; add=[("R1", "2040", "D", "G", "R2", "G", "W") => 0.8])])
    cost_ann_ire!(st)
    @test !haskey(ci_val(st, "PAR_IPRIC"), ("R2", "2040", "D", "G", "W", "IMP"))
    # TOP_IRE(REG,COM,R,C,P) is the loop's own process: D's link from G to R2's K (X has none),
    # 8 / 0.5 * 0.5 * 0.25 * 1 = 2, minus
    st = CI.base([CI.changed(b, "TOP_IRE"; add=[("R1", "G", "R2", "K", "D")]), CI.changed(b, "RTPCS_VARF"; add=[("R2", "2030", "D", "K", "W")]),
                  CI.changed(b, "IRE_FLO"; add=[("R1", "2030", "D", "G", "R2", "K", "W") => 0.5])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R2", "2030", "D", "K", "W", "IMP")] == -2.0 / 2
end

@testset "cost_ann.rpt L148-150, L159-160: single conditions, `\$=` and what was there before" begin
    b = CI.base()
    # RP_IRE: (R1,X) is not a trade process: no PRC_YMAX and no CST_IREC for it
    st = CI.base([CI.changed(b, "RP_IRE"; drop=[("R1", "X")])])
    cost_ann_ire!(st)
    @test ci_val(st, "PRC_YMAX") == Dict(("R2", "X") => 30.0, ("R2", "OLD") => 1.0)
    @test !haskey(ci_val(st, "CST_IREC"), ("R1", "2040", "2040", "X", "G")) && length(ci_val(st, "CST_IREC")) == 2
    # RTP_VINTYR: without (R1,2040,2040,X) the flow of that vintage is in neither sum
    st = CI.base([CI.changed(b, "RTP_VINTYR"; drop=[("R1", "2040", "2040", "X")])])
    cost_ann_ire!(st)
    @test ci_val(st, "PRC_YMAX") == Dict(("R2", "X") => 30.0, ("R2", "OLD") => 1.0)
    @test !haskey(ci_val(st, "CST_IREC"), ("R1", "2040", "2040", "X", "G")) && length(ci_val(st, "CST_IREC")) == 2
    # RPC (L159 only): without (R1,X,G) PRC_YMAX keeps its 30 and CST_IREC has no entry
    st = CI.base([CI.changed(b, "RPC"; drop=[("R1", "X", "G")])])
    cost_ann_ire!(st)
    @test ci_val(st, "PRC_YMAX")[("R1", "X")] == 30.0
    @test !haskey(ci_val(st, "CST_IREC"), ("R1", "2040", "2040", "X", "G")) && length(ci_val(st, "CST_IREC")) == 2
    # `$=` at L148 and L159: a sum of zero leaves what was there. MK's export of G is 'IN' and has a flow of 5 but no
    # price (the maximum of L139 is 0): the sums are 0, and PRC_YMAX(R1,MK)=7 and CST_IREC(R1,2030,2030,MK,G)=9 stay
    st = CI.base([CI.changed(b, "RPC_IREIO"; add=[("R1", "MK", "G", "EXP", "IN")]), CI.changed(b, "RPCS_VAR"; add=[("R1", "MK", "G", CIA)]),
                  CI.changed(b, "RPC"; add=[("R1", "MK", "G")]), CI.changed(b, "RTPCS_VARF"; add=[("R1", "2030", "MK", "G", CIA)]),
                  CI.changed(b, "PAR_IRE"; add=[("R1", "2030", "2030", "MK", "G", CIA, "EXP") => 5.0]),
                  CI.changed(b, "PRC_YMAX"; add=[("R1", "MK") => 7.0]),
                  "CST_IREC" => (["R", "ALLYEAR", "T", "P", "C"], Dict(("R1", "2030", "2030", "MK", "G") => 9.0))])
    cost_ann_ire!(st)
    @test !haskey(ci_val(st, "PAR_IPRIC"), ("R1", "2030", "MK", "G", CIA, "EXP"))
    @test ci_val(st, "PRC_YMAX")[("R1", "MK")] == 7.0
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 31.0, ("R1",) => 37.0)
    @test ci_val(st, "CST_IREC")[("R1", "2030", "2030", "MK", "G")] == 9.0 && length(ci_val(st, "CST_IREC")) == 4
    # `$=` at L150: R2's processes sum to 30 - 30 = 0, and the REG_IREC(R2)=5 that was there stays
    st = CI.base([CI.changed(b, "PRC_YMAX"; add=[("R2", "OLD") => -30.0]), "REG_IREC" => (["REG"], Dict(("R2",) => 5.0))])
    cost_ann_ire!(st)
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 5.0, ("R1",) => 30.0)
    # the entries of another first index stay in SREG_IREC, SCST_IREC and SPAR_IPRIC (each is written with `$=`)
    old7 = ("1", "R1", "2030", "OLD", "G", CIA, "IMP")
    st = CI.base(["SREG_IREC" => (["SOW", "REG"], Dict(("1", "R1") => 3.0)),
                  "SCST_IREC" => (["SOW", "R", "ALLYEAR", "T", "P", "C"], Dict(("1", "R1", "2030", "2030", "OLD", "G") => 4.0)),
                  "SPAR_IPRIC" => (["SOW", "R", "ALLYEAR", "P", "C", "TS", "IE"], Dict(old7 => 5.0))])
    cost_ann_ire!(st; prefix="S", index2="2")
    @test ci_val(st, "SREG_IREC") == Dict(("1", "R1") => 3.0, ("2", "R2") => 31.0, ("2", "R1") => 30.0)
    @test ci_val(st, "SCST_IREC")[("1", "R1", "2030", "2030", "OLD", "G")] == 4.0 && length(ci_val(st, "SCST_IREC")) == 4
    @test ci_val(st, "SPAR_IPRIC")[old7] == 5.0 && length(ci_val(st, "SPAR_IPRIC")) == 14
end

@testset "cost_ann.rpt L150, L152, L159 with %1 = S and a first index (rptmain.stc L89: S SOW,; a run file with SOLVEDA 1: '1',)" begin
    st = CI.base()
    cost_ann_ire!(st; prefix="S", index2="2")
    @test ci_val(st, "SREG_IREC") == Dict(("2", "R2") => 31.0, ("2", "R1") => 30.0)
    @test ci_val(st, "SCST_IREC") == Dict(("2", "R2", "2030", "2030", "X", "G") => 20.0, ("2", "R1", "2040", "2040", "X", "G") => 7.5,
                                          ("2", "R2", "2050", "2050", "X", "G") => 0.0)
    p = ci_val(st, "PAR_IPRIC")
    @test length(p) == 13
    @test ci_val(st, "SPAR_IPRIC") == Dict(("2", k...) => v for (k, v) in p)       # L152, EPS entries included
    @test isempty(ci_val(st, "REG_IREC")) && isempty(ci_val(st, "CST_IREC"))
    @test_throws ArgumentError cost_ann_ire!(CI.base(); prefix="S")
    @test_throws ArgumentError cost_ann_ire!(CI.base(); index2="2")
end

@testset "cost_ann.rpt L145, L151: a division by zero or EPS stops (GAMS logs an execution error, stores UNDF and goes on)" begin
    b = CI.base()
    # L145: IRE_FLO(REG,T,P,COM,R,C,TS) is not there; is EPS
    st = CI.base([CI.changed(b, "IRE_FLO"; drop=[("R1", "2030", "D", "G", "R2", "G", "W")])])
    @test_throws ArgumentError cost_ann_ire!(st)
    st = CI.base([CI.changed(b, "IRE_FLO"; add=[("R1", "2030", "D", "G", "R2", "G", "W") => 0.0])])
    @test_throws ArgumentError cost_ann_ire!(st)
    # L151: COEF_PVT(R,T) is not there for an entry of PAR_IPRIC
    st = CI.base([CI.changed(b, "COEF_PVT"; drop=[("R2", "2050")])])
    @test_throws ArgumentError cost_ann_ire!(st)
end

@testset "cost_ann.rpt L139: SMAX over no member is -INF (G124); L141, L148-152, L159-160 after it" begin
    b = CI.base()
    # D's export of K is 'IN' and has no member of TOP_IRE (ppmain.mod L915 can leave this): -INF in every
    # (T,TS) of RTPCS_VARF. Here no flow meets it: RPCS_VAR and RPC do not have (R1,D,K). L151 keeps -INF.
    exp_in = [CI.changed(b, "RPC_IREIO"; add=[("R1", "D", "K", "EXP", "IN")]),
              CI.changed(b, "RTPCS_VARF"; add=[("R1", "2030", "D", "K", CIA), ("R1", "2040", "D", "K", CIA)])]
    k30, k40 = ("R1", "2030", "D", "K", CIA, "EXP"), ("R1", "2040", "D", "K", CIA, "EXP")
    st = CI.base(exp_in)
    counts = Dict{String,Int}()
    cost_ann_ire!(st; counts)
    p = ci_val(st, "PAR_IPRIC")
    @test p[k30] == -Inf && p[k40] == -Inf && length(p) == 15
    @test counts["L139"] == 5
    @test ci_val(st, "PRC_YMAX") == Dict(("R2", "X") => 30.0, ("R1", "X") => 30.0, ("R2", "OLD") => 1.0)
    # L152 copies it
    st = CI.base(exp_in)
    cost_ann_ire!(st; prefix="S", index2="1")
    @test ci_val(st, "SPAR_IPRIC")[("1", k30...)] == -Inf
    # L141 replaces it where the export equation has a marginal: a value in 2030, EPS in 2040
    st = CI.base(vcat(exp_in, [CI.mchanged(b, "EQ_IRE"; add=[("R1", "2030", "D", "K", "EXP", CIA) => 6.0, ("R1", "2040", "D", "K", "EXP", CIA) => 0.0])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[k30] == 6.0 / 2 && ci_val(st, "PAR_IPRIC")[k40] === 0.0
    # L148 and L160: -INF times a flow with a level is -INF (3) or +INF (-5), no error. One flow in 2030, vintage 2030;
    # 2040 has no vintage in RTP_VINTYR, so its -INF meets no member of either sum.
    sums = vcat(exp_in, [CI.changed(b, "RPCS_VAR"; add=[("R1", "D", "K", CIA)]), CI.changed(b, "RPC"; add=[("R1", "D", "K")])])
    flow(v, x) = ("R1", v, "2030", "D", "K", CIA, "EXP") => x
    st = CI.base(vcat(sums, [CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")]), CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0)])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PRC_YMAX")[("R1", "D")] == -Inf
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 31.0, ("R1",) => -Inf)          # 30 and -INF
    @test ci_val(st, "CST_IREC")[("R1", "2030", "2030", "D", "K")] == -Inf
    # two vintages, flows 3 and -5: -INF and +INF in one sum are 0 (L148: no entry); L159 has one entry each
    two = vcat(sums, [CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D"), ("R1", "2040", "2030", "D")])])
    st = CI.base(vcat(two, [CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0), flow("2040", -5.0)])]))
    cost_ann_ire!(st)
    @test !haskey(ci_val(st, "PRC_YMAX"), ("R1", "D"))
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 31.0, ("R1",) => 30.0)
    @test ci_val(st, "CST_IREC")[("R1", "2030", "2030", "D", "K")] == -Inf && ci_val(st, "CST_IREC")[("R1", "2040", "2030", "D", "K")] == Inf
    # L150, the sum in the order of P (X, D, OLD): 30 and -INF are -INF, and -INF and +INF are 0: no entry
    st = CI.base(vcat(sums, [CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")]), CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0)]),
                             CI.changed(b, "PRC_YMAX"; add=[("R1", "OLD") => Inf])]))
    cost_ann_ire!(st)
    @test ci_val(st, "REG_IREC") == Dict(("R2",) => 31.0)
    # the stops: a member of the sum whose flow is absent (the second vintage), or EPS: an execution error in GAMS
    st = CI.base(vcat(two, [CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0)])]))
    @test_throws ArgumentError cost_ann_ire!(st)
    st = CI.base(vcat(two, [CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0), flow("2040", 0.0)])]))
    @test_throws ArgumentError cost_ann_ire!(st)
    # L148 alone (RPCS_VAR, no RPC) and L160 alone (RPC, no RPCS_VAR) stop on the absent flow
    for name in ("RPCS_VAR", "RPC")
        one = vcat(exp_in, [CI.changed(b, name; add=[name == "RPC" ? ("R1", "D", "K") : ("R1", "D", "K", CIA)]),
                            CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")])])
        @test_throws ArgumentError cost_ann_ire!(CI.base(one))
        # and not when L141 has replaced the -INF of 2030 before
        st = CI.base(vcat(one, [CI.mchanged(b, "EQ_IRE"; add=[("R1", "2030", "D", "K", "EXP", CIA) => 6.0])]))
        cost_ann_ire!(st)
        @test ci_val(st, "PAR_IPRIC")[k30] == 3.0 && ci_val(st, "PAR_IPRIC")[k40] == -Inf
    end
    # no stop where no sum has the member: a vintage, and neither RPCS_VAR (L148) nor RPC (L159)
    st = CI.base(vcat(exp_in, [CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[k30] == -Inf && !haskey(ci_val(st, "PRC_YMAX"), ("R1", "D"))
    # RTP_VINTYR(R,V,T,P): V is a model year. A vintage 2035 that is not one is no member, and its absent flow no error
    st = CI.base(vcat(sums, ["ALLYEAR" => (["*"], [("2030",), ("2035",), ("2040",), ("2050",)]),
                             CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D"), ("R1", "2035", "2030", "D")]),
                             CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0)])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PRC_YMAX")[("R1", "D")] == -Inf && ci_val(st, "CST_IREC")[("R1", "2030", "2030", "D", "K")] == -Inf
    # L159-160 sum over the timeslices of RTPCS_VARF: -INF in ANNUAL and in W, flows 3 and -5 of one vintage: 0, no
    # entry. L148 sums over RPCS_VAR, which has ANNUAL only: -INF
    st = CI.base([CI.changed(b, "RPC_IREIO"; add=[("R1", "D", "K", "EXP", "IN")]),
                  CI.changed(b, "RTPCS_VARF"; add=[("R1", "2030", "D", "K", CIA), ("R1", "2030", "D", "K", "W")]),
                  CI.changed(b, "RPCS_VAR"; add=[("R1", "D", "K", CIA)]), CI.changed(b, "RPC"; add=[("R1", "D", "K")]),
                  CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")]),
                  CI.changed(b, "PAR_IRE"; add=[flow("2030", 3.0), ("R1", "2030", "2030", "D", "K", "W", "EXP") => -5.0])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2030", "D", "K", "W", "EXP")] == -Inf
    @test ci_val(st, "PRC_YMAX")[("R1", "D")] == -Inf && !haskey(ci_val(st, "CST_IREC"), ("R1", "2030", "2030", "D", "K"))
    # The order of the terms (GAMS 54.6.1 adds them as the sum's sets are written: L148 by C, IE, V, T, S; L160 by S,
    # then IE). L148: the price of 2040 is 6 (L141), that of 2030 is -INF. Vintage 2030 has a flow of 2 in 2040 (12),
    # vintages 2040 and 2050 have flows 3 and -5 in 2030 (-INF, +INF). By V: 12, -INF, +INF is 0: no entry (the other
    # way round, +INF and -INF are 0 and the 12 stays).
    st = CI.base(vcat(exp_in, [CI.changed(b, "RPCS_VAR"; add=[("R1", "D", "K", CIA)]),
                               CI.mchanged(b, "EQ_IRE"; add=[("R1", "2040", "D", "K", "EXP", CIA) => 6.0]),
                               CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2040", "D"), ("R1", "2040", "2030", "D"), ("R1", "2050", "2030", "D")]),
                               CI.changed(b, "PAR_IRE"; add=[("R1", "2030", "2040", "D", "K", CIA, "EXP") => 2.0, flow("2040", 3.0), flow("2050", -5.0)])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[k30] == -Inf && ci_val(st, "PAR_IPRIC")[k40] == 6.0 / 4
    @test !haskey(ci_val(st, "PRC_YMAX"), ("R1", "D")) && ci_val(st, "REG_IREC")[("R1",)] == 30.0
    # L160: K is also imported by D ('IN'), with a price of 4/2 in ANNUAL and a flow of 10 (20); the export has -INF in
    # ANNUAL and in W with flows 3 and -5. By S, then IE: 20 (ANNUAL, IMP), -INF (ANNUAL, EXP), +INF (W, EXP) is 0: no
    # entry (the other way round the 20 stays).
    st = CI.base([CI.changed(b, "RPC_IREIO"; add=[("R1", "D", "K", "EXP", "IN"), ("R1", "D", "K", "IMP", "IN")]),
                  CI.changed(b, "RTPCS_VARF"; add=[("R1", "2030", "D", "K", CIA), ("R1", "2030", "D", "K", "W")]),
                  CI.changed(b, "RPC"; add=[("R1", "D", "K")]), CI.changed(b, "RTP_VINTYR"; add=[("R1", "2030", "2030", "D")]),
                  CI.mchanged(b, "EQ_IRE"; add=[("R1", "2030", "D", "K", "IMP", CIA) => -4.0]),
                  CI.changed(b, "PAR_IRE"; add=[("R1", "2030", "2030", "D", "K", CIA, "IMP") => 10.0, flow("2030", 3.0),
                                                ("R1", "2030", "2030", "D", "K", "W", "EXP") => -5.0])])
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[("R1", "2030", "D", "K", CIA, "IMP")] == 4.0 / 2 && ci_val(st, "PAR_IPRIC")[k30] == -Inf
    @test !haskey(ci_val(st, "CST_IREC"), ("R1", "2030", "2030", "D", "K"))
    # L141 with a record of EQ_IRE whose marginal is an exact 0, not EPS: `$=` assigns nothing and the -INF stays.
    # (The helper writes 0.0 as EPS, so the record is changed after the state is built.)
    st = CI.base(vcat(exp_in, [CI.mchanged(b, "EQ_IRE"; add=[("R1", "2030", "D", "K", "EXP", CIA) => 0.0])]))
    r = rpt_records(st, "EQ_IRE")
    i = findfirst(==(("R1", "2030", "D", "K", "EXP", CIA)), r.keys)
    r.values["marginal"][i] = 0.0
    r.special["marginal"][i] = TIMES.Reference.SV_NONE
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[k30] == -Inf
    # no stop where a condition of the sum keeps the member out: D is not in RP_IRE
    st = CI.base(vcat(two, [CI.changed(b, "RP_IRE"; drop=[("R1", "D")])]))
    cost_ann_ire!(st)
    @test ci_val(st, "PAR_IPRIC")[k30] == -Inf && !haskey(ci_val(st, "PRC_YMAX"), ("R1", "D"))
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    ci_close6(a, b) = a == b || (isnan(a) && isnan(b)) || abs(a - b) <= 1e-6 * max(abs(a), abs(b))
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "cost_ann.rpt L124-161 on a GAMS reference: $ref" begin
            st = postsolve_state(ref)
            fd = TIMES.Reference.load_dump(joinpath(ref, "final"))
            # PAR_IRE as sol_ire.rpt (M1.6 change 5) leaves it: no later line changes it
            rpt_put!(st, "PAR_IRE", TIMES.GamsParam(TIMES.Reference.read_symbol(fd, "PAR_IRE")))
            cost_ann_ire!(st)
            for s in ("PAR_IPRIC", "REG_IREC", "CST_IREC")
                a, b = rpt_records(st, s), TIMES.Reference.read_symbol(fd, s)
                @test a.keys == b.keys
                @test a.special["value"] == b.special["value"]
                @test a.keys != b.keys || all(ci_close6(x, y) for (x, y) in zip(a.values["value"], b.values["value"]))
            end
            @test isempty(rpt_records(st, "OBJ_YES").keys)
        end
    end
end
