# M1.6 change 8: the objective coefficients of VAR_NCAP for the reports, COEF_OBJINV, PAR_OBJCAP,
# PAR_OBJSAL and COEF_RTP (src/report/rpt_objc.jl).
# GAMS: rpt_objc.rpt L1-89, L127-128, v4.9.8.
#
# Hand-made states (no file, no GAMS): one small case of one region and four processes, each
# statement with the entries it makes and the ones its conditions keep out; the expected numbers
# are written out from the GAMS lines. With TIMESJL_LAYER4_REFERENCE (reference run folders, `;`
# between them, as test_rpt_layer4.jl reads it) also against GAMS: COEF_OBJINV, MY_ARRAY and
# VAR_NCAP.M equal `final/`, and PAR_OBJSAL gives the CST_SALV of `final/` through cost_ann.rpt
# L205 and L208. Of the open references only the crafted case demo12_ncapcst sets RPT_OPT('NCAP','1'):
# there COEF_RTP (L89) is compared with its records. L30 and L66-75 are tested on hand-made states only.

using Test
using TIMES
using TIMES: ReportState, postsolve_state, rpt_records, rpt_set, rpt_param, rpt_attr, rpt_put!, rpt_has, rpt_objc!

module RptObjcHelpers
import TIMES
const Ref = TIMES.Reference

"""
A state in memory. `syms`: `name => (domain, records)` for a set (records: keys) or a parameter
(a Dict key => value; a value 0.0 is EPS), `name => (:var, domain, Dict(key => (level, marginal)))`
for a positive variable, `name => "TARGET"` for an alias. A later entry of the same name replaces
an earlier one. The labels are in the order the records first name them.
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
        if s[1] === :var
            _, domain, recs = s
            N = length(domain)
            ks = sort!(NTuple{N,String}[NTuple{N,String}(k) for k in keys(recs)])
            n = length(ks)
            info = Ref.SymbolInfo(name, :variable, "positive", N, String.(domain), "", n, nothing, nothing)
            vals = Dict("level" => Float64[recs[k][1] for k in ks], "marginal" => Float64[recs[k][2] for k in ks],
                        "lower" => zeros(n), "upper" => fill(Inf, n), "scale" => ones(n))
            svs = Dict(c => fill(Ref.SV_NONE, n) for c in keys(vals))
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
const E = "EUR"
const A = "ANNUAL"
const YEARS = string.(2009:2016)

"""
The symbols rpt_objc.rpt L1-89 reads and writes, with one small case, then `over` (name => spec).
Region R1, currency EUR, milestone years 2010 and 2012, the past year 2009. Processes:
- P1: investment, tax, subsidy, decommissioning, fixed costs, surveillance, a flow tied to its
  capacity, a salvage value and an early retirement;
- P2: fixed costs with a shape (RTP_ISHPR); a member of OBJ_SUMIII without a decommissioning cost;
- P3: not in PRC_CAP;
- P4: in PRC_CAP, with no investment cost.
(R1,2012,P1) is in OBJ_ICUR with no member of OBJ_SUMII and no OBJ_DIVI.
"""
function base(over=Pair{String,Any}[]; cnt=1.0)
    b = Pair{String,Any}[
        "ALLYEAR" => (["*"], [(y,) for y in YEARS]), "LL" => "ALLYEAR",
        "AGE" => (["*"], [("1",), ("2",), ("3",)]), "LIFE" => "AGE", "JOT" => "AGE",
        "J" => (["*"], [("1",), ("2",), ("3",)]), "JJ" => "J",
        "REG" => (["*"], [("R1",)]), "R" => "REG",
        "PRC" => (["*"], [("P1",), ("P2",), ("P3",), ("P4",)]), "P" => "PRC",
        "CUR" => (["*"], [(E,)]),
        "COM" => (["*"], [("C1",), ("C2",)]), "C" => "COM",
        "ALL_TS" => (["*"], [(A,), ("W",)]), "TS" => "ALL_TS", "SL" => "ALL_TS",
        "IO" => (["*"], [("IN",), ("OUT",)]),
        "ITEM" => (["*"], [("NCAP",), ("0",)]),
        "MILESTONYR" => (["ALLYEAR"], [("2010",), ("2012",)]), "T" => "MILESTONYR", "TT" => "MILESTONYR",
        "MODLYEAR" => (["ALLYEAR"], [("2009",), ("2010",), ("2012",)]), "V" => "MODLYEAR",
        "EACHYEAR" => (["ALLYEAR"], [(y,) for y in YEARS]), "K" => "EACHYEAR",
        "Y" => (["ALLYEAR"], [(y,) for y in YEARS]),
        "Y_EOH" => (["ALLYEAR"], [(y,) for y in YEARS[2:6]]),         # 2010 to 2014
        "K_EOH" => (["ALLYEAR"], [(y,) for y in YEARS[2:6]]),
        "RTP" => (["R", "ALLYEAR", "P"], [("R1", "2009", "P1"), ("R1", "2010", "P1"), ("R1", "2012", "P1"), ("R1", "2010", "P2"),
                                          ("R1", "2010", "P3"), ("R1", "2010", "P4")]),
        "RTP_OFF" => (["R", "ALLYEAR", "P"], [("R1", "2012", "P1"), ("R1", "2009", "P1")]),
        "PRC_CAP" => (["R", "P"], [("R1", "P1"), ("R1", "P2"), ("R1", "P4")]),
        "RDCUR" => (["R", "CUR"], [("R1", E)]),
        "G_RCUR" => (["R", "CUR"], [("R1", E)]),
        "RPT_OPT" => (["ITEM", "J"], cnt == 0 ? none(2) : Dict(("NCAP", "1") => cnt)),
        "VAR_NCAP" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => (4.0, 0.0), ("R1", "2012", "P1") => (0.0, 7.0),
                                                         ("R1", "2009", "P1") => (0.0, 9.0), ("R1", "2010", "P4") => (0.0, 5.0))),
        "OBJ_DISC" => (["R", "ALLYEAR", "CUR"], Dict(("R1", "2010", E) => 1.0, ("R1", "2011", E) => 0.5, ("R1", "2012", E) => 0.25,
                                                     ("R1", "2013", E) => 0.125, ("R1", "2014", E) => 0.0625)),
        # L13-15, L26-30
        "OBJ_ICUR" => (["R", "ALLYEAR", "P", "CUR"], [("R1", "2009", "P1", E), ("R1", "2010", "P1", E), ("R1", "2012", "P1", E), ("R1", "2010", "P2", E)]),
        "COR_SALVI" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2009", "P1", E) => 9.0, ("R1", "2010", "P1", E) => 3.0, ("R1", "2010", "P2", E) => 1.0)),
        "OBJ_DIVI" => (["R", "ALLYEAR", "P"], Dict(("R1", "2009", "P1") => 1.0, ("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 1.0)),
        "OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"], [("R1", "2009", "P1", "2", "2010", "1"), ("R1", "2010", "P1", "2", "2010", "1"),
                                                                        ("R1", "2010", "P2", "2", "2010", "1")]),
        "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"], [("2010", "1", "2010", "2010"), ("2010", "1", "2011", "2011")]),
        "OBJ_SUMS" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P1")]),
        "SALV_INV" => (["R", "ALLYEAR", "P", "ALLYEAR"], Dict(("R1", "2010", "P1", "2011") => 0.25, ("R1", "2010", "P1", "2013") => 0.5,
                                                              ("R1", "2010", "P2", "2011") => 0.9)),
        "OBJ_JD" => (["R", "CUR", "ALLYEAR", "AGE"], Dict(("R1", E, "2010", "1") => 2.0)),
        "OBJ_WD" => (["R", "CUR", "ALLYEAR", "AGE", "ALLYEAR"], Dict(("R1", E, "2010", "1", "2010") => 2.0, ("R1", E, "2010", "1", "2011") => 4.0)),
        "OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 10.0, ("R1", "P1", E, "2011") => 20.0, ("R1", "P2", E, "2010") => 2.0)),
        "OB_ITAX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 1.0)),
        "OB_ISUB" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2011") => 4.0)),
        # L17
        "LEAD" => (["ALLYEAR"], Dict(("2010",) => 2.0, ("2012",) => 2.0)),
        "PERDINV" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2011"), ("2012", "2012"), ("2012", "2013")]),
        "MY_ARRAY" => (["ALLYEAR"], Dict(("2009",) => 77.0, ("2012",) => 66.0)),
        "COEF_OBJINV" => (["R", "ALLYEAR", "P"], none(3)),
        # L35-36
        "COR_SALVD" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2010", "P1", E) => 2.0)),
        "OBJ_DIVIII" => (["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => 4.0)),
        "OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2010", "2012", "2013"),
                                                                                 ("R1", "2010", "P2", "2010", "2012", "2013")]),
        "OB_DCC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 5.0, ("R1", "P1", E, "2012") => 6.0, ("R1", "P2", E, "2012") => 6.0)),
        # L43-56
        "OBJ_FCUR" => (["R", "ALLYEAR", "P", "CUR"], [("R1", "2009", "P1", E), ("R1", "2010", "P1", E), ("R1", "2010", "P2", E)]),
        "OBJ_SUMIV" => (["ALLYEAR", "R", "ALLYEAR", "P", "AGE", "AGE"], [("2010", "R1", "2009", "P1", "1", "2"), ("2010", "R1", "2010", "P1", "1", "2"),
                                                                        ("2010", "R1", "2010", "P2", "1", "2")]),
        "RTP_ISHPR" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P2")]),
        "OBJ_LIFE" => (["ALLYEAR", "R", "AGE", "AGE", "CUR"], Dict(("2010", "R1", "1", "2", E) => 1.5, ("2011", "R1", "1", "2", E) => 0.75)),
        "OBJ_DIVIV" => (["R", "ALLYEAR", "P"], Dict(("R1", "2009", "P1") => 1.0, ("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 7.0)),
        "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 2.0, ("R1", "P1", E, "2011") => 2.0,
                                                        ("R1", "P2", E, "2010") => 4.0, ("R1", "P2", E, "2011") => 4.0)),
        "OB_FTX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 0.5)),
        "OB_FSB" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2011") => 1.0)),
        "OPYEAR" => (["AGE", "AGE"], [("2", "1"), ("2", "2")]),
        "RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], [("R1", "2010", "P2", "1", "2", "3")]),
        "SHAPE" => (["J", "AGE"], Dict(("2", "1") => 1.0, ("2", "2") => 2.0)),
        "MULTI" => (["J", "ALLYEAR"], Dict(("3", "2010") => 1.0, ("3", "2011") => 1.5, ("3", "2012") => 0.5)),
        # L61-62, L86-87
        "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 3.0, ("R1", "P1", E, "2013") => 2.0)),
        "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2013", "2014")]),
        # L66-75
        "PASTSUM" => (["R", "ALLYEAR", "P"], none(3)),
        "RPC_CAPFLO" => (["R", "ALLYEAR", "P", "C"], [("R1", "2010", "P1", "C1")]),
        "VNT" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2012")]),
        "COEF_ICOM" => (["R", "ALLYEAR", "ALLYEAR", "P", "C"], Dict(("R1", "2010", "2010", "P1", "C1") => 2.0)),
        "COEF_OCOM" => (["R", "ALLYEAR", "ALLYEAR", "P", "C"], Dict(("R1", "2010", "2012", "P1", "C1") => 1.0)),
        "RPCS_VAR" => (["R", "P", "C", "ALL_TS"], [("R1", "P1", "C1", A)]),
        "G_YRFR" => (["R", "ALL_TS"], Dict(("R1", A) => 1.0, ("R1", "W") => 0.5)),
        "TS_ANN" => (["ALL_TS", "ALL_TS"], [(A, A)]),
        "PERIODYR" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2011"), ("2012", "2012"), ("2012", "2013")]),
        "OB_FCOS" => (["R", "P", "C", "ALL_TS", "CUR", "ALLYEAR"], Dict(("R1", "P1", "C1", A, E, y) => 1.0 for y in ("2010", "2011", "2012", "2013"))),
        "OB_FDEL" => (["R", "P", "C", "ALL_TS", "CUR", "ALLYEAR"], Dict(("R1", "P1", "C1", A, E, "2010") => 1.0)),
        "OB_FTAX" => (["R", "P", "C", "ALL_TS", "CUR", "ALLYEAR"], Dict(("R1", "P1", "C1", A, E, "2012") => 2.0)),
        "RTP_CPTYR" => (["R", "ALLYEAR", "ALLYEAR", "P"], [("R1", "2010", "2010", "P1")]),
        "NCAP_COM" => (["R", "ALLYEAR", "P", "C", "IO"], Dict(("R1", "2010", "P1", "C1", "IN") => 0.5)),
        "COEF_CPT" => (["R", "ALLYEAR", "ALLYEAR", "P"], Dict(("R1", "2010", "2010", "P1") => 0.8)),
        "COEF_CIO" => (["R", "ALLYEAR", "ALLYEAR", "P", "C", "IO"], Dict(("R1", "2010", "2010", "P1", "C1", "IN") => 0.25)),
        # L80-87
        "OBJSCC" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2010", "P1", E) => 0.5, ("R1", "2010", "P2", E) => 0.9)),
        "OBJ_DCEOH" => (["R", "CUR"], Dict(("R1", E) => 0.5)),
        "RVPRL" => (["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => 1.0)),
        "NCAP_YES" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P1")]),
        "RTP_CAPVL" => (["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => 4.0)),
        "VAR_SCAP" => (:var, ["R", "ALLYEAR", "ITEM", "P"], Dict(("R1", "2010", "0", "P1") => (3.0, 0.0))),
        "OBJ_SUMS3" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P1")]),
        "SALV_DEC" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2010", "P1", E) => 0.25)),
        # what the lines write or clear
        "CNT" => (String[], none(0)),
        "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2012", "P1", E) => 55.0)),
        "PAR_OBJSAL" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2012", "P1", E) => 44.0)),
        "COEF_RTP" => (["R", "ALLYEAR", "P"], Dict(("R1", "2012", "P1") => 33.0)),
        "RVP" => (["R", "ALLYEAR", "P"], [("R1", "2012", "P1")]),
    ]
    return state(vcat(b, over))
end

end # module

const OC = RptObjcHelpers
const OCE = OC.E
oc_vals(st, n) = rpt_param(st, n).values
oc_std(; kw...) = (; capjd=false, capwd=false, tpulse=:periodyr, stages=false, kw...)
oc_p1, oc_p2 = ("R1", "2010", "P1"), ("R1", "2010", "P2")

@testset "rpt_objc.rpt L9, L12-18: the marginals of RTP_OFF, CNT, MY_ARRAY and COEF_OBJINV" begin
    st = OC.base(; cnt=0.0)
    tr = Dict{String,Any}()
    @test rpt_objc!(st; oc_std()..., trace=tr) === st
    # L9: the marginal of an RTP_OFF entry at a milestone year goes (2012); the past year 2009 is not a T; others stay
    m = rpt_attr(st, "VAR_NCAP", "marginal").values
    @test m == Dict(("R1", "2009", "P1") => 9.0, ("R1", "2010", "P4") => 5.0)
    @test rpt_attr(st, "VAR_NCAP", "level").values == Dict(oc_p1 => 4.0)
    # the same with every marginal NA, as in a mixed-integer run (M1.6 change 24; L9 run on GAMS 54.6.1): the others stay NA
    sn = OC.base(; cnt=0.0)
    fill!(rpt_records(sn, "VAR_NCAP").special["marginal"], TIMES.Reference.SV_NA)
    off = [k in (("R1", "2012", "P1"),) for k in rpt_records(sn, "VAR_NCAP").keys]
    rpt_objc!(sn; oc_std()...)
    @test any(off) && rpt_records(sn, "VAR_NCAP").special["marginal"] == [o ? TIMES.Reference.SV_NONE : TIMES.Reference.SV_NA for o in off]
    @test isempty(oc_vals(st, "CNT"))
    # L13-15: 3/2 * (1*1 + (1-0.25)*0.5) for P1 (in OBJ_SUMS), 1/1 * (1 + 0.5) for P2 (its SALV_INV does not count);
    # 2009 is not a T; (R1,2012,P1) has no member of OBJ_SUMII: nothing, and nothing is divided though OBJ_DIVI is absent
    @test tr["PAR_OBJCAP@L13"] == Dict((oc_p1..., OCE) => 1.5 * 1.375, (oc_p2..., OCE) => 1.5)
    # L17: (1 + 0.5)/2 and (0.25 + 0.125)/2; the entry of 2009 stays, that of 2012 is written over
    @test oc_vals(st, "MY_ARRAY") == Dict(("2009",) => 77.0, ("2010",) => 0.75, ("2012",) => 0.1875)
    # L17: for the processes of PRC_CAP at milestone years (P3 is not one); L18: P1 and P2 get the sum of PAR_OBJCAP
    @test oc_vals(st, "COEF_OBJINV") == Dict(oc_p1 => 1.5 * 1.375, oc_p2 => 1.5, ("R1", "2012", "P1") => 0.1875, ("R1", "2010", "P4") => 0.75)
    # CNT is 0: L24 leaves PAR_OBJCAP empty, L89 gives no COEF_RTP, L80-87 still give PAR_OBJSAL
    @test isempty(oc_vals(st, "PAR_OBJCAP")) && isempty(oc_vals(st, "COEF_RTP"))
    @test oc_vals(st, "PAR_OBJSAL") == Dict((oc_p1..., OCE) => 0.5 * 0.5 * 0.75 + 0.25 * 0.5 + 0.0625 * 2.0 * 0.5)
    @test isempty(tr["PASTSUM@L66"]) && !haskey(tr, "PAR_OBJSAL@L35")
    # L128
    @test isempty(oc_vals(st, "PASTSUM")) && isempty(rpt_set(st, "RVP").keys)

    # %CAPJD%: OBJ_JD(R,CUR,K_EOH,JOT) multiplies the inner sum
    st = OC.base(; cnt=0.0)
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std(capjd=true)..., trace=tr)
    @test tr["PAR_OBJCAP@L13"] == Dict((oc_p1..., OCE) => 1.5 * (2.0 * 1.375), (oc_p2..., OCE) => 2.0 * 1.5)
    # L18 is a `$=`: without PAR_OBJCAP the value of L17 stays; and it sums over RDCUR only
    st = OC.base(["RDCUR" => (["R", "CUR"], OC.noset(2))]; cnt=0.0)
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "COEF_OBJINV") == Dict(oc_p1 => 0.75, oc_p2 => 0.75, ("R1", "2012", "P1") => 0.1875, ("R1", "2010", "P4") => 0.75)
    @test isempty(oc_vals(st, "PAR_OBJSAL"))                     # L80: `$RDCUR(R,CUR)`
    # L17: the loop is over G_RCUR; without a pair nothing is written
    st = OC.base(["G_RCUR" => (["R", "CUR"], OC.noset(2))]; cnt=0.0)
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "MY_ARRAY") == Dict(("2009",) => 77.0, ("2012",) => 66.0)
    @test oc_vals(st, "COEF_OBJINV") == Dict(oc_p1 => 1.5 * 1.375, oc_p2 => 1.5)
    # L17: an old COEF_OBJINV of a process outside PRC_CAP stays (rptlite.rpt L148 clears it before, change 4)
    st = OC.base(["COEF_OBJINV" => (["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P3") => 8.0))]; cnt=0.0)
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "COEF_OBJINV")[("R1", "2010", "P3")] == 8.0
end

@testset "rpt_objc.rpt L24-62, L89: the cost of one unit of new capacity (CNT not zero)" begin
    st = OC.base()
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test oc_vals(st, "CNT") == Dict(() => 1.0)
    # L26-30: P1 1.5 * (1*(10+1-0) + 0.5*(20+0-4)) = 28.5; P2 1 * (1*2) = 2
    # L35-36: P1 2/4 * 0.125*6 = 0.375; P2 is a member of OBJ_SUMIII without OB_DCC at 2010: nothing, no division
    @test tr["PAR_OBJSAL@L35"] == Dict((oc_p1..., OCE) => 0.375)
    # L43-46: P1 (1.5*(2+0.5-0) + 0.75*(2+0-1))/2 = 2.25
    # L48-56: P2, shaped: (1*4*1*1 + 0.5*4*2*1.5 + 0.5*4*1*1.5 + 0.25*4*2*0.5)/7 = 14/7
    @test tr["PAR_OBJSAL@L43"] == Dict((oc_p1..., OCE) => 2.25, (oc_p2..., OCE) => 2.0)
    # L61-62: P1 + 0.0625*2
    @test oc_vals(st, "PAR_OBJCAP") == Dict((oc_p1..., OCE) => 28.5 + 0.375 + 2.25 + 0.125, (oc_p2..., OCE) => 2.0 + 2.0)
    # L80-87 and L89
    @test oc_vals(st, "PAR_OBJSAL") == Dict((oc_p1..., OCE) => 0.375)
    @test oc_vals(st, "COEF_RTP") == Dict(oc_p1 => 31.25 - 0.375, oc_p2 => 4.0)
    # COEF_OBJINV does not depend on CNT
    @test oc_vals(st, "COEF_OBJINV")[oc_p1] == 1.5 * 1.375

    # %CAPJD% (L27) and %CAPWD% (L45, L50)
    st = OC.base()
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std(capjd=true, capwd=true)..., trace=tr)
    @test tr["PAR_OBJSAL@L43"] == Dict((oc_p1..., OCE) => (1.5 * 2.0 * 2.5 + 0.75 * 4.0 * 1.0) / 2,
                                       (oc_p2..., OCE) => (2.0 * (4.0 + 6.0) + 4.0 * (3.0 + 1.0)) / 7)
    @test oc_vals(st, "PAR_OBJCAP")[(oc_p1..., OCE)] == 2 * 28.5 + 0.375 + (1.5 * 2.0 * 2.5 + 0.75 * 4.0 * 1.0) / 2 + 0.125

    # L89: ROUND(...,7), a tie away from zero; a difference that rounds to 0 gives no record
    st = OC.base(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2010") => 10.0, ("R1", "P1", OCE, "2011") => 20.0,
                                                                   ("R1", "P2", OCE, "2010") => 0.25e-7)),
                  "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2010") => 2.0, ("R1", "P1", OCE, "2011") => 2.0))])
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "PAR_OBJCAP")[(oc_p2..., OCE)] == 0.25e-7
    @test !haskey(oc_vals(st, "COEF_RTP"), oc_p2)
    st = OC.base(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 0.5 + 2.0^-24)),
                  "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "COEF_RTP")[oc_p2] == 0.5000001             # 0.5 + 5.96e-8 rounds up to 7 places

    # an EPS cost: OBJ_ICOST EPS gives an EPS PAR_OBJCAP, and ROUND of EPS is a plain 0 (G38): no COEF_RTP
    st = OC.base(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 0.0)),
                  "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    rpt_objc!(st; oc_std()...)
    @test get(oc_vals(st, "PAR_OBJCAP"), (oc_p2..., OCE), 1.0) == 0.0
    r = rpt_records(st, "PAR_OBJCAP")
    @test r.special["value"][findfirst(==((oc_p2..., OCE)), r.keys)] == TIMES.Reference.SV_EPS
    @test !haskey(oc_vals(st, "COEF_RTP"), oc_p2) && haskey(oc_vals(st, "COEF_RTP"), oc_p1)
end

@testset "rpt_objc.rpt L30: STAGES, the sum over the members of SOW the caller gives" begin
    stc = ["SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], [("1", "2010", "1"), ("2", "2010", "2"), ("3", "2010", "2"), ("2", "2012", "2")]),
           "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", "2010", "P1", "1") => 0.5, ("R1", "2010", "P1", "2") => 2.0))]
    # P1 without stages: 1.5 * (1*11 + 0.5*16) = 28.5. The term of L30 for (y,k) = (2010,2010): sic*10*(1-0);
    # for (2011,2011): sic*20*(1-0.25)
    l30(sic) = 1.5 * (1.0 * (11.0 + sic * 10.0) + 0.5 * (16.0 + sic * 20.0 * 0.75))
    cap(st) = oc_vals(st, "PAR_OBJCAP")[(oc_p1..., OCE)] - 0.375 - 2.25 - 0.125
    for (sow, sic) in ((["1"], 0.5), (["2"], 2.0), (["1", "2"], 2.5), (["2", "3"], 4.0), (String[], 0.0))
        st = OC.base(stc)
        rpt_objc!(st; oc_std(stages=true, sow=sow)...)
        @test cap(st) ≈ l30(sic) rtol = 1e-14
    end
    # SALV_INV has no `$OBJ_SUMS` here, as it has at L15: P2 is not in OBJ_SUMS and its SALV_INV of 2011, 0.9, counts:
    # 1 * (1*(2 + 0.5*2) + 0.5*(4 + 0.5*4*(1-0.9))) = 5.1, and the fixed cost 2 of L48-56
    st = OC.base(["SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], [("1", "2010", "1")]),
                  "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", "2010", "P2", "1") => 0.5)),
                  "OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 2.0, ("R1", "P2", OCE, "2011") => 4.0))])
    rpt_objc!(st; oc_std(stages=true, sow=["1"])...)
    @test oc_vals(st, "PAR_OBJCAP")[(oc_p2..., OCE)] ≈ 5.1 + 2.0 rtol = 1e-14
    # not compiled without stages, whatever the state holds
    st = OC.base(stc)
    rpt_objc!(st; oc_std()...)
    @test cap(st) == 28.5
    # with stages the caller must give the members
    @test_throws ArgumentError rpt_objc!(OC.base(stc); oc_std(stages=true)...)
    @test_throws ArgumentError rpt_objc!(OC.base(); oc_std(tpulse=:other)...)
end

@testset "rpt_objc.rpt L66-75, L128: the flows tied to capacity, by the text of %TPULSE%" begin
    # F(t) = SUM(TPULSE (fcost + fdelv + ftax)); a = (ICOM+OCOM)*F over VNT; b = COEF_CPT*NCAP_COM*(1+COEF_CIO)*F over RTP_CPTYR
    function pastsum(over, tp)
        st = OC.base(over)
        tr = Dict{String,Any}()
        rpt_objc!(st; oc_std(tpulse=tp)..., trace=tr)
        @test isempty(oc_vals(st, "PASTSUM"))                    # L128
        return tr["PASTSUM@L66"]
    end
    # L121: F(2010) = 1*(1+1) + 0.5*1 = 2.5, F(2012) = 0.25*(1+2) + 0.125*1 = 0.875
    @test pastsum(Pair{String,Any}[], :periodyr) == Dict(oc_p1 => (2.0 * 2.5 + 1.0 * 0.875) + 0.8 * 0.5 * 1.25 * 2.5)
    # L123: times OBJ_ALTV(R,T)
    altv = ["OBJ_ALTV" => (["R", "ALLYEAR"], Dict(("R1", "2010") => 2.0, ("R1", "2012") => 4.0))]
    @test pastsum(altv, :alt) == Dict(oc_p1 => (2.0 * 5.0 + 1.0 * 3.5) + 0.8 * 0.5 * 1.25 * 5.0)
    # L124: TPULSEYR(T,Y_EOH), TPULSE(T,Y_EOH)*OBJ_DISC: F(2010) = 3*1*2 = 6, F(2012) = 2*0.125*1 = 0.25
    lin = ["TPULSEYR" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2012", "2013"), ("2012", "2016")]),
           "TPULSE" => (["ALLYEAR", "ALLYEAR"], Dict(("2010", "2010") => 3.0, ("2012", "2013") => 2.0, ("2012", "2016") => 9.0))]
    @test pastsum(lin, :lin) == Dict(oc_p1 => (2.0 * 6.0 + 1.0 * 0.25) + 0.8 * 0.5 * 1.25 * 6.0)
    # L125: Y_EOH$OBJ_LINT(R,T,Y_EOH,CUR), OBJ_LINT: F(2010) = 0.5*1 (2011), F(2012) = 2*(1+2) (2012); 2016 is not in Y_EOH
    lint = ["OBJ_LINT" => (["R", "ALLYEAR", "ALLYEAR", "CUR"], Dict(("R1", "2010", "2011", OCE) => 0.5, ("R1", "2012", "2012", OCE) => 2.0,
                                                                   ("R1", "2012", "2016", OCE) => 9.0))]
    @test pastsum(lint, :varcost_lin) == Dict(oc_p1 => (2.0 * 0.5 + 1.0 * 6.0) + 0.8 * 0.5 * 1.25 * 0.5)
    # the Y_EOH of L124 and L125: 2016 is not in it, and here has a discount factor and a flow cost: the same sums
    cost16 = ["OBJ_DISC" => (["R", "ALLYEAR", "CUR"], merge(oc_vals(OC.base(), "OBJ_DISC"), Dict(("R1", "2016", OCE) => 0.5))),
              "OB_FCOS" => (["R", "P", "C", "ALL_TS", "CUR", "ALLYEAR"], merge(oc_vals(OC.base(), "OB_FCOS"), Dict(("R1", "P1", "C1", OC.A, OCE, "2016") => 1.0)))]
    @test pastsum(vcat(lin, cost16), :lin) == Dict(oc_p1 => (2.0 * 6.0 + 1.0 * 0.25) + 0.8 * 0.5 * 1.25 * 6.0)
    @test pastsum(vcat(lint, cost16), :varcost_lin) == Dict(oc_p1 => (2.0 * 0.5 + 1.0 * 6.0) + 0.8 * 0.5 * 1.25 * 0.5)
    # CNT zero: `$CNT`, nothing is assigned and an old entry stays until L128
    st = OC.base(["PASTSUM" => (["R", "ALLYEAR", "P"], Dict(oc_p1 => 5.0))]; cnt=0.0)
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test tr["PASTSUM@L66"] == Dict(oc_p1 => 5.0) && isempty(oc_vals(st, "PASTSUM"))
    # CNT not zero: an old entry of a milestone model year with no flow goes; one of a past year stays (V(TT))
    st = OC.base(["PASTSUM" => (["R", "ALLYEAR", "P"], Dict(oc_p2 => 5.0, ("R1", "2009", "P1") => 6.0)),
                  "RPC_CAPFLO" => (["R", "ALLYEAR", "P", "C"], [("R1", "2010", "P1", "C1"), ("R1", "2009", "P1", "C1")])])
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test Set(keys(tr["PASTSUM@L66"])) == Set([oc_p1, ("R1", "2009", "P1")])
end

@testset "rpt_objc.rpt: the divisions of the rule of G110 stop on a zero divisor; the others divide nothing" begin
    # each row is a state of rpt_objc.rpt L9-62 and L79-89 run on GAMS 54.6.1 with zero divisors (G110). What GAMS
    # evaluates outside the rule (U46; at L35 a later period of the same process and currency) has no row: with a zero
    # or absent divisor (L13, L26, L35) GAMS then has UNDF in PAR_OBJCAP, COEF_RTP or COEF_OBJINV, the function a number or no record
    D4, D3 = ["R", "ALLYEAR", "P", "CUR"], ["R", "ALLYEAR", "P"]
    # L13 and L26: a member of OBJ_SUMII and no OBJ_DIVI: GAMS logs a division by zero; also for EPS, and with no COR_SALVI
    for divi in (OC.none(3), Dict(oc_p1 => 0.0))
        @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, divi)]; cnt=0.0); oc_std()...)
    end
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "COR_SALVI" => (D4, OC.none(4))]; cnt=0.0); oc_std()...)
    # no member of OBJ_SUMII: the product is 0 without the division, whatever the divisor
    st = OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"], OC.noset(6))])
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test isempty(tr["PAR_OBJCAP@L13"])
    @test oc_vals(st, "PAR_OBJCAP")[(oc_p1..., OCE)] == 0.375 + 2.25 + 0.125
    # a record of OBJ_SUMII whose year is not in K_EOH adds nothing to the sum, but GAMS evaluates the quotient for it:
    # with a divisor the product is 0 and there is no record, without one GAMS logs a division by zero
    S6 = ["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"]
    out_keoh = "OBJ_SUMII" => (S6, [("R1", "2010", "P1", "2", "2016", "1")])
    st = OC.base([out_keoh]; cnt=0.0)
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test isempty(tr["PAR_OBJCAP@L13"])
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, OC.none(3)), out_keoh]; cnt=0.0); oc_std()...)
    # L13: no record of OBJ_DISC for the region: nothing is divided; one record, in any year and currency, and it is
    DC = ["R", "ALLYEAR", "CUR"]
    st = OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_DISC" => (DC, Dict(("R2", "2010", OCE) => 1.0))]; cnt=0.0)
    tr = Dict{String,Any}()
    rpt_objc!(st; oc_std()..., trace=tr)
    @test isempty(tr["PAR_OBJCAP@L13"])
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_DISC" => (DC, Dict(("R1", "2016", "USD") => 1.0)),
                                                  "LEAD" => (["ALLYEAR"], Dict(("2010",) => 2.0, ("2012",) => 2.0))]; cnt=0.0); oc_std()...)
    # L13 with %CAPJD%: no record of OBJ_JD for the region and currency: nothing is divided (another currency does not
    # count); one record for them, of another year and age, and it is
    JD = ["R", "CUR", "ALLYEAR", "AGE"]
    for jd in (OC.none(4), Dict(("R1", "USD", "2010", "1") => 2.0), Dict(("R2", OCE, "2010", "1") => 2.0))
        st = OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_JD" => (JD, jd)]; cnt=0.0)
        tr = Dict{String,Any}()
        rpt_objc!(st; oc_std(capjd=true)..., trace=tr)
        @test isempty(tr["PAR_OBJCAP@L13"])
    end
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_JD" => (JD, Dict(("R1", OCE, "2014", "3") => 2.0))]; cnt=0.0);
                                         oc_std(capjd=true)...)
    # without %CAPJD% OBJ_JD is not read
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVI" => (D3, OC.none(3)), "OBJ_JD" => (JD, OC.none(4))]; cnt=0.0); oc_std()...)
    # an EPS record in COR_SALVI or OBJ_DIVI, on an entry no line reads: L13 evaluates every entry of OBJ_ICUR, so
    # (R1,2012,P1), with no member of OBJ_SUMII and no OBJ_DIVI, is a division by zero
    for (n, dom, k) in (("COR_SALVI", D4, ("R1", "2016", "P3", OCE)), ("OBJ_DIVI", D3, ("R1", "2016", "P3")))
        ok = Dict{NTuple{length(k),String},Float64}(oc_vals(OC.base(), n))
        rpt_objc!(OC.base([n => (dom, merge(ok, Dict(k => 1.0)))]; cnt=0.0); oc_std()...)
        @test_throws ArgumentError rpt_objc!(OC.base([n => (dom, merge(ok, Dict(k => 0.0)))]; cnt=0.0); oc_std()...)
    end
    # an EPS record in OBJ_DISC: the other factor of its product, OBJ_JD, is no longer needed; and the other way round.
    # An EPS in SALV_INV, behind the `$` of L15, changes nothing
    nodivi = "OBJ_DIVI" => (D3, OC.none(3))
    disc_r2(v) = "OBJ_DISC" => (DC, Dict(("R2", "2016", OCE) => v))
    disc_eps = "OBJ_DISC" => (DC, Dict(("R1", "2010", OCE) => 1.0, ("R2", "2016", OCE) => 0.0))
    @test_throws ArgumentError rpt_objc!(OC.base([nodivi, disc_eps, "OBJ_JD" => (JD, OC.none(4))]; cnt=0.0); oc_std(capjd=true)...)
    for (v, stop) in ((1.0, false), (0.0, true))
        st = OC.base([nodivi, disc_r2(1.0), "OBJ_JD" => (JD, Dict(("R1", OCE, "2010", "1") => 2.0, ("R2", OCE, "2010", "1") => v))]; cnt=0.0)
        stop ? (@test_throws ArgumentError rpt_objc!(st; oc_std(capjd=true)...)) : (@test rpt_objc!(st; oc_std(capjd=true)...) === st)
    end
    st = OC.base([nodivi, disc_r2(1.0), "SALV_INV" => (["R", "ALLYEAR", "P", "ALLYEAR"], Dict(("R1", "2010", "P1", "2011") => 0.0))]; cnt=0.0)
    @test rpt_objc!(st; oc_std()...) === st
    # L26 needs what L13 needs, so L13 has stopped before it, but for an EPS: with an EPS in a cost (or, with L30, in
    # OBJ_SIC or SALV_INV) OBJ_DISC is no longer needed, and L26 divides where L13 does not
    C4 = ["R", "P", "CUR", "ALLYEAR"]
    for n in ("OB_ICOST", "OB_ITAX", "OB_ISUB"), (v, stop) in ((1.0, false), (0.0, true))
        st = OC.base([nodivi, disc_r2(1.0), n => (C4, Dict(("R1", "P1", OCE, "2010") => 1.0, ("R1", "P3", OCE, "2016") => v)), "OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR", "ALLYEAR"], OC.noset(6))])
        stop ? (@test_throws ArgumentError rpt_objc!(st; oc_std()...)) : (@test rpt_objc!(st; oc_std()...) === st)
    end
    # the cost must be one of the process and currency (here of P3 and of USD); OBJ_SIC alone is not enough, since its
    # term has OBJ_ICOST as a factor, but with an EPS in OBJ_SIC it is
    nocost = ["OB_ICOST" => (C4, Dict(("R1", "P3", OCE, "2010") => 0.0, ("R1", "P1", "USD", "2010") => 1.0)), "OB_ITAX" => (C4, OC.none(4)), "OB_ISUB" => (C4, OC.none(4))]
    st = OC.base(vcat([nodivi, disc_r2(1.0)], nocost))
    @test rpt_objc!(st; oc_std()...) === st
    nocost[1] = "OB_ICOST" => (C4, Dict(("R1", "P1", "USD", "2010") => 1.0))
    for (v, stop) in ((1.0, false), (0.0, true))
        st = OC.base(vcat([nodivi, disc_r2(1.0)], nocost, ["SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], [("1", "2010", "1")]),
                          "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", "2010", "P1", "1") => v))]))
        stop ? (@test_throws ArgumentError rpt_objc!(st; oc_std(stages=true, sow=["1"])...)) : (@test rpt_objc!(st; oc_std(stages=true, sow=["1"])...) === st)
    end
    # so not with an EPS in the OBJ_ICOST of another process (OBJ_DISC is not needed then, a cost of P1 is); an EPS in
    # SALV_INV, a factor of the same term at L30, takes the need for OBJ_ICOST and OBJ_DISC away
    sic1 = ["SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], [("1", "2010", "1")]), "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", "2010", "P1", "1") => 1.0))]
    icost_eps = "OB_ICOST" => (C4, Dict(("R1", "P3", OCE, "2010") => 0.0, ("R1", "P1", "USD", "2010") => 1.0))
    st = OC.base(vcat([nodivi, disc_r2(1.0), icost_eps], nocost[2:3], sic1))
    @test rpt_objc!(st; oc_std(stages=true, sow=["1"])...) === st
    for (v, stop) in ((1.0, false), (0.0, true))
        st = OC.base(vcat([nodivi, disc_r2(1.0)], nocost, sic1, ["SALV_INV" => (["R", "ALLYEAR", "P", "ALLYEAR"], Dict(("R1", "2012", "P3", "2016") => v))]))
        stop ? (@test_throws ArgumentError rpt_objc!(st; oc_std(stages=true, sow=["1"])...)) : (@test rpt_objc!(st; oc_std(stages=true, sow=["1"])...) === st)
    end
    # L17: SUM/LEAD is evaluated for every T, also with an empty sum
    @test_throws ArgumentError rpt_objc!(OC.base(["LEAD" => (["ALLYEAR"], Dict(("2010",) => 2.0))]; cnt=0.0); oc_std()...)
    @test_throws ArgumentError rpt_objc!(OC.base(["LEAD" => (["ALLYEAR"], Dict(("2010",) => 2.0)),
                                                  "PERDINV" => (["ALLYEAR", "ALLYEAR"], OC.noset(2))]; cnt=0.0); oc_std()...)
    # L35: a member that passes the `$` and no OBJ_DIVIII stops; P2's member does not pass it and divides nothing (the base case);
    # with CNT zero the statement is not run
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVIII" => (D3, OC.none(3))]); oc_std()...)
    rpt_objc!(OC.base(["OBJ_DIVIII" => (D3, OC.none(3))]; cnt=0.0); oc_std()...)
    # L35: a record of OBJ_SUMIII whose K is not in EACHYEAR, or whose Y is not in Y, adds nothing, but GAMS evaluates
    # the quotient for it; the `$` is at the period and in the currency (P2, with a member at one period only, has a cost
    # in 2012 only: nothing is divided, in GAMS either)
    S3 = ["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR", "ALLYEAR"]
    for (kk, y, each, ys) in (("2016", "2013", OC.YEARS[1:7], OC.YEARS), ("2012", "2016", OC.YEARS, OC.YEARS[1:7]))
        over = ["OBJ_SUMIII" => (S3, [("R1", "2010", "P1", "2010", kk, y)]), "EACHYEAR" => (["ALLYEAR"], [(x,) for x in each]),
                "Y" => (["ALLYEAR"], [(x,) for x in ys])]
        _, tr = let st = OC.base(over), tr = Dict{String,Any}()
            rpt_objc!(st; oc_std()..., trace=tr); (st, tr)
        end
        @test isempty(tr["PAR_OBJSAL@L35"])
        @test_throws ArgumentError rpt_objc!(OC.base(vcat(over, ["OBJ_DIVIII" => (D3, OC.none(3))])); oc_std()...)
    end
    rpt_objc!(OC.base(["OBJ_DIVIII" => (D3, OC.none(3)), "OBJ_SUMIII" => (S3, [("R1", "2010", "P2", "2010", "2012", "2013")])]); oc_std()...)
    rpt_objc!(OC.base(["OBJ_DIVIII" => (D3, OC.none(3)), "OBJ_SUMIII" => (S3, OC.noset(6))]); oc_std()...)
    # L35: no record of OBJ_DISC for the region: nothing is divided; with an EPS in OB_DCC OBJ_DISC is no longer needed
    nodiviii = "OBJ_DIVIII" => (D3, OC.none(3))
    st = OC.base([nodiviii, disc_r2(1.0)])
    @test rpt_objc!(st; oc_std()...) === st
    @test_throws ArgumentError rpt_objc!(OC.base([nodiviii, disc_r2(1.0), "OB_DCC" => (C4, Dict(("R1", "P1", OCE, "2010") => 5.0, ("R1", "P3", OCE, "2016") => 0.0))]); oc_std()...)
    # an EPS in COR_SALVD or OBJ_DIVIII: every entry of RTP at a milestone year is evaluated, also one without OBJ_SUMIII
    for (n, dom, k) in (("COR_SALVD", D4, ("R1", "2016", "P3", OCE)), ("OBJ_DIVIII", D3, ("R1", "2016", "P3")))
        ok = Dict{NTuple{length(k),String},Float64}(oc_vals(OC.base(), n))
        rpt_objc!(OC.base([n => (dom, merge(ok, Dict(k => 1.0)))]); oc_std()...)
        @test_throws ArgumentError rpt_objc!(OC.base([n => (dom, merge(ok, Dict(k => 0.0)))]); oc_std()...)
    end
    # L46 and L56: evaluated for every member of OBJ_SUMIV, also when the inner sum is empty
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVIV" => (D3, Dict(oc_p2 => 7.0))]); oc_std()...)
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVIV" => (D3, Dict(oc_p1 => 2.0))]); oc_std()...)
    @test_throws ArgumentError rpt_objc!(OC.base(["OBJ_DIVIV" => (D3, Dict(oc_p2 => 7.0)),
                                                  "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"], OC.noset(4))]); oc_std()...)
    # the entry of 2009 is not a T: its OBJ_DIVIV is not read
    rpt_objc!(OC.base(["OBJ_DIVIV" => (D3, Dict(oc_p1 => 2.0, oc_p2 => 7.0))]); oc_std()...)
    # L80-87. GAMS evaluates the right-hand side, the quotient of L82 with it, when at each of R, T, P and CUR one of the
    # three terms has records: OBJ_SUMS with OBJSCC and OBJ_DCEOH, OBJ_SUMS3 with SALV_DEC and OBJ_DCEOH, or OBJ_SUMIVS
    # with SALV_INV, OBJ_DISC and OBJ_DLAGC. P1 has RVPRL and NCAP_YES; `no` takes the other sums away, so that each row
    # has one of them at P. Without RTP_CAPVL:
    nocap = "RTP_CAPVL" => (D3, OC.none(3))
    S5, SI = ["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], ["R", "ALLYEAR", "P", "ALLYEAR"]
    no_s, no_s3, no_ivs = "OBJ_SUMS" => (D3, OC.noset(3)), "OBJ_SUMS3" => (D3, OC.noset(3)), "OBJ_SUMIVS" => (S5, OC.noset(5))
    stops(over) = @test_throws ArgumentError rpt_objc!(OC.base(vcat(Pair{String,Any}[nocap], over); cnt=0.0); oc_std()...)
    function nothing_divided(over)
        st = OC.base(vcat(Pair{String,Any}[nocap], over); cnt=0.0)
        rpt_objc!(st; oc_std()...)
        @test isempty(oc_vals(st, "PAR_OBJSAL"))
    end
    stops(Pair{String,Any}[])                                    # all three sums
    # the first sum alone: in OBJ_SUMS with an OBJSCC, also one of another currency only (at CUR the OBJ_DLAGC of the
    # third term holds); not without OBJSCC, and not with OBJSCC outside OBJ_SUMS
    stops([no_s3, no_ivs])
    stops([no_s3, no_ivs, "OBJSCC" => (D4, Dict((oc_p1..., "USD") => 0.5))])
    nothing_divided([no_s3, no_ivs, "OBJSCC" => (D4, OC.none(4))])
    nothing_divided([no_s, no_s3, no_ivs])
    # the second alone: the entry is not in OBJ_SUMS and GAMS still evaluates the quotient; not without SALV_DEC
    stops([no_s, no_ivs])
    stops([no_s, no_ivs, "SALV_DEC" => (D4, Dict((oc_p1..., "USD") => 0.25))])
    nothing_divided([no_s, no_ivs, "SALV_DEC" => (D4, OC.none(4))])
    nothing_divided([no_s3, no_ivs, "OBJSCC" => (D4, OC.none(4)), "SALV_DEC" => (D4, Dict((oc_p1..., OCE) => 0.25))])
    # the third alone: a record of OBJ_SUMIVS, also one whose K is not in EACHYEAR, with a SALV_INV of the entry, also
    # one of another year only; not without any SALV_INV, and not with SALV_INV and no record of OBJ_SUMIVS
    stops([no_s, no_s3])
    stops([no_s, no_s3, "OBJ_SUMIVS" => (S5, [("R1", "2010", "P1", "2016", "2014")]), "EACHYEAR" => (["ALLYEAR"], [(y,) for y in OC.YEARS[1:7]])])
    stops([no_s, no_s3, "SALV_INV" => (SI, Dict(("R1", "2010", "P1", "2011") => 0.25))])
    nothing_divided([no_s, no_s3, "SALV_INV" => (SI, Dict(("R1", "2010", "P2", "2013") => 0.9))])
    # none of the three: nothing is evaluated
    nothing_divided([no_s, no_s3, no_ivs])
    # at CUR: OBJSCC or SALV_DEC of the currency with OBJ_DCEOH of the region and currency, or an OBJ_DLAGC of the
    # process and currency, whichever term held at P. Without OBJ_DLAGC the first and second need their own:
    no_dlc, usd_dceoh = "OB_DLC" => (C4, OC.none(4)), "OBJ_DCEOH" => (["R", "CUR"], Dict(("R1", "USD") => 0.5))
    stops([no_s3, no_ivs, no_dlc])
    stops([no_s, no_ivs, no_dlc])
    nothing_divided([no_s3, no_ivs, no_dlc, "OBJSCC" => (D4, Dict((oc_p1..., "USD") => 0.5)), "SALV_DEC" => (D4, OC.none(4))])
    nothing_divided([no_s, no_ivs, no_dlc, "SALV_DEC" => (D4, Dict((oc_p1..., "USD") => 0.5)), "OBJSCC" => (D4, OC.none(4))])
    nothing_divided([no_s3, no_ivs, no_dlc, usd_dceoh])
    nothing_divided([no_s, no_ivs, no_dlc, usd_dceoh])
    # the OBJSCC of the currency counts at CUR for an entry outside OBJ_SUMS that the second term brings to P
    stops([no_s, no_ivs, no_dlc, "SALV_DEC" => (D4, Dict((oc_p1..., "USD") => 0.5))])
    # the OBJ_DLAGC in place of OBJ_DCEOH at CUR; of another process or currency it does not count
    stops([no_s3, no_ivs, usd_dceoh])
    for k in (("R1", "P2", OCE, "2013"), ("R1", "P1", "USD", "2013"))
        nothing_divided([no_s3, no_ivs, usd_dceoh, "OB_DLC" => (C4, Dict(k => 2.0))])
    end
    # at R: no OBJ_DCEOH for the region: the third term must hold there, in any period and process; here it does not
    # (no OBJ_SUMIVS, then no OBJ_DISC, no SALV_INV, no OBJ_DLAGC), then it does, with an OBJ_SUMIVS of P2
    no_dceoh, ivs2 = "OBJ_DCEOH" => (["R", "CUR"], OC.none(2)), "OBJ_SUMIVS" => (S5, [("R1", "2012", "P2", "2013", "2014")])
    nothing_divided([no_s3, no_ivs, no_dceoh])
    stops([no_s3, ivs2, no_dceoh])
    nothing_divided([no_s3, ivs2, no_dceoh, disc_r2(1.0)])
    nothing_divided([no_s3, ivs2, no_dceoh, "SALV_INV" => (SI, OC.none(4))])
    nothing_divided([no_s3, ivs2, no_dceoh, no_dlc])
    # the third term alone needs OBJ_DISC for the region, OBJ_DLAGC for the process, and for the currency
    nothing_divided([no_s, no_s3, no_dceoh, disc_r2(1.0)])
    nothing_divided([no_s, no_s3, "OB_DLC" => (C4, Dict(("R1", "P2", OCE, "2013") => 2.0))])
    nothing_divided([no_s, no_s3, "OBJSCC" => (D4, OC.none(4)), "SALV_DEC" => (D4, OC.none(4)), "OB_DLC" => (C4, Dict(("R1", "P1", "USD", "2013") => 2.0))])
    # EPS: in RVPRL every entry is evaluated, also one in no sum, and in OBJ_DCEOH every entry with an OBJ_DCEOH for its
    # region and currency; in OBJSCC OBJ_DCEOH is no longer needed;
    # in OB_DLC the OBJ_DISC of the third term is not
    stops([no_s, no_s3, no_ivs, "RVPRL" => (D3, Dict(oc_p1 => 1.0, ("R1", "2016", "P3") => 0.0))])
    stops([no_s, no_s3, no_ivs, "OBJ_DCEOH" => (["R", "CUR"], Dict(("R1", OCE) => 0.5, ("R2", OCE) => 0.0))])
    nothing_divided([no_s, no_s3, no_ivs, "OBJ_DCEOH" => (["R", "CUR"], Dict(("R1", OCE) => 0.5, ("R2", OCE) => 1.0))])
    stops([no_s3, no_ivs, no_dlc, no_dceoh, "OBJSCC" => (D4, Dict((oc_p1..., OCE) => 0.5, ("R1", "2016", "P3", OCE) => 0.0))])
    stops([no_s, no_s3, no_dceoh, disc_r2(1.0), "OB_DLC" => (C4, Dict(("R1", "P1", OCE, "2013") => 2.0, ("R1", "P3", OCE, "2016") => 0.0))])
    # evaluated, and no RVPRL or no NCAP_YES: the factor is 1 and nothing is divided (the entry not in OBJ_SUMS)
    for off in ("RVPRL" => (D3, OC.none(3)), "NCAP_YES" => (D3, OC.noset(3)))
        st = OC.base([nocap, no_s, off]; cnt=0.0)
        rpt_objc!(st; oc_std()...)
        @test oc_vals(st, "PAR_OBJSAL") == Dict((oc_p1..., OCE) => 0.25 * 0.5 + 0.0625 * 2.0 * 0.5)
    end
    # an EPS divisor is a division by zero too
    @test_throws ArgumentError rpt_objc!(OC.base(["RTP_CAPVL" => (D3, Dict(oc_p1 => 0.0)), no_s]; cnt=0.0); oc_std()...)
    # with a divisor, an entry outside OBJ_SUMS has the other two terms only
    st = OC.base([no_s]; cnt=0.0)
    rpt_objc!(st; oc_std()...)
    @test oc_vals(st, "PAR_OBJSAL") == Dict((oc_p1..., OCE) => 0.25 * 0.5 + 0.0625 * 2.0 * 0.5)
end

@testset "rpt_objc.rpt: single conditions, one row each" begin
    D4, D3 = ["R", "ALLYEAR", "P", "CUR"], ["R", "ALLYEAR", "P"]
    run(over; cnt=1.0, kw...) = (st = OC.base(over; cnt); tr = Dict{String,Any}(); rpt_objc!(st; oc_std(; kw...)..., trace=tr); (st, tr))
    k1, k2 = (oc_p1..., OCE), (oc_p2..., OCE)
    # L15: the Y and K filters of INVSPRED(K_EOH,JOT,Y,K)
    st, tr = run(["Y" => (["ALLYEAR"], [("2010",)])]; cnt=0.0)
    @test tr["PAR_OBJCAP@L13"][k1] == 1.5 * 1.0
    st, tr = run(["EACHYEAR" => (["ALLYEAR"], [("2011",), ("2012",), ("2013",)])]; cnt=0.0)
    @test tr["PAR_OBJCAP@L13"][k1] == 1.5 * (0.75 * 0.5)
    # L14 and L27: the K_EOH of OBJ_SUMII(R,T,P,LIFE,K_EOH,JOT): a member of 2016, which is not in K_EOH, and an INVSPRED
    # with 2016 as its first year and a discount factor and a cost at its K: the same values as without them
    st, tr = run(["OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"], [("R1", "2010", "P1", "2", "2010", "1"), ("R1", "2010", "P1", "2", "2016", "1")]),
                  "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"], [("2010", "1", "2010", "2010"), ("2010", "1", "2011", "2011"), ("2016", "1", "2010", "2010")])])
    @test tr["PAR_OBJCAP@L13"] == Dict(k1 => 1.5 * 1.375)
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25 + 0.125
    # L17: the Y filter of PERDINV(T,Y)
    st, _ = run(["Y" => (["ALLYEAR"], [("2010",), ("2011",), ("2012",)])]; cnt=0.0)
    @test oc_vals(st, "MY_ARRAY")[("2012",)] == 0.125
    # L18: RTP: a PAR_OBJCAP entry outside RTP gives no COEF_OBJINV
    st, _ = run(["RTP" => (D3, [oc_p1, ("R1", "2012", "P1"), ("R1", "2010", "P4")])]; cnt=0.0)
    @test !haskey(oc_vals(st, "COEF_OBJINV"), oc_p2)
    # L26-30: tax is added and subsidy taken off (one row each)
    st, _ = run(["OB_ITAX" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 1.5 * (10.0 + 0.5 * 16.0) + 0.375 + 2.25 + 0.125
    st, _ = run(["OB_ISUB" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 1.5 * (11.0 + 0.5 * 20.0) + 0.375 + 2.25 + 0.125
    # L35: `$RDCUR`, RTP, the K and Y filters of OBJ_SUMIII, and the `$OBJ_DCOST(R,T,P,CUR)` at the period, not at K
    _, tr = run(["OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2010", "2012", "2013"),
                                                                                         ("R1", "2010", "P1", "2010", "2012", "2016")]),
                 "Y" => (["ALLYEAR"], [(y,) for y in OC.YEARS[1:7]]),
                 "OBJ_DISC" => (["R", "ALLYEAR", "CUR"], Dict(("R1", "2010", OCE) => 1.0, ("R1", "2011", OCE) => 0.5, ("R1", "2012", OCE) => 0.25,
                                                              ("R1", "2013", OCE) => 0.125, ("R1", "2014", OCE) => 0.0625, ("R1", "2016", OCE) => 1.0))])
    @test tr["PAR_OBJSAL@L35"] == Dict(k1 => 0.375)             # 2016 has a discount factor and is not in Y
    _, tr = run(["EACHYEAR" => (["ALLYEAR"], [(y,) for y in OC.YEARS if y != "2012"])])
    @test isempty(tr["PAR_OBJSAL@L35"])
    _, tr = run(["OB_DCC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2012") => 6.0))])
    @test isempty(tr["PAR_OBJSAL@L35"])
    _, tr = run(["RTP" => (D3, [oc_p2, ("R1", "2012", "P1")])])
    @test isempty(tr["PAR_OBJSAL@L35"])
    # L38 and L58 add where PAR_OBJSAL has a value (the base case); L41 clears between them: P2's 2.0 is fixed cost only
    st, _ = run(Pair{String,Any}[])
    @test oc_vals(st, "PAR_OBJCAP")[k2] == 4.0
    # L43-46: the K filter of INVSPRED(K_EOH,JOT,LL,K), the K_EOH filter of OBJ_SUMIV, `$(NOT RTP_ISHPR)`
    _, tr = run(["EACHYEAR" => (["ALLYEAR"], [(y,) for y in OC.YEARS if y != "2011"])])
    @test tr["PAR_OBJSAL@L43"][k1] == 1.5 * 2.5 / 2
    _, tr = run(["K_EOH" => (["ALLYEAR"], [("2011",), ("2012",)])])
    @test isempty(tr["PAR_OBJSAL@L43"])
    _, tr = run(["RTP_ISHPR" => (D3, OC.noset(3))])
    @test tr["PAR_OBJSAL@L43"][k2] == (1.5 * 4.0 + 0.75 * 4.0) / 7
    # L48-56: OPYEAR(LIFE,AGE); the year LL+(ORD(AGE)-1) must be in Y_EOH; each of the three shapes
    _, tr = run(["OPYEAR" => (["AGE", "AGE"], [("2", "1"), ("3", "2")])])
    @test tr["PAR_OBJSAL@L43"][k2] == (1.0 * 4.0 + 0.5 * 4.0 * 1.5) / 7
    _, tr = run(["Y_EOH" => (["ALLYEAR"], [("2010",), ("2011",)])])
    @test tr["PAR_OBJSAL@L43"][k2] == (4.0 + 6.0 + 3.0) / 7
    fx = ["OB_FTX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 1.0)),
          "OB_FSB" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2011") => 2.0)),
          "RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], [("R1", "2010", "P2", "1", "2", "3"), ("R1", "2010", "P2", "2", "2", "3")])]
    _, tr = run(fx)
    # (ll,k) = (2010,2010): fom 4, ftx 1 shaped like fom, fsb 0; (2011,2011): fom 4, fsb 2 unshaped (1)
    @test tr["PAR_OBJSAL@L43"][k2] == ((1.0 * (4.0 * 1.0 + 1.0 * 1.0) + 0.5 * (4.0 * 3.0 + 1.0 * 3.0)) + (0.5 * (4.0 * 1.5 - 2.0) + 0.25 * (4.0 * 1.0 - 2.0))) / 7
    # L53: the tax has the shape of class '2', here not that of class '1' (SHAPE 1 and 2 at ages 1 and 2): SHAPE 3 and 5, so at
    # (ll,k) = (2010,2010) the tax 1 is times 3*1 and 5*1.5; the fixed cost 4 is shaped as in the base case, 14 in all
    _, tr = run(["OB_FTX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 1.0)),
                 "RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], [("R1", "2010", "P2", "1", "2", "3"), ("R1", "2010", "P2", "2", "1", "3")]),
                 "SHAPE" => (["J", "AGE"], Dict(("2", "1") => 1.0, ("2", "2") => 2.0, ("1", "1") => 3.0, ("1", "2") => 5.0))])
    @test tr["PAR_OBJSAL@L43"][k2] == (14.0 + 1.0 * 3.0 + 0.5 * 7.5) / 7
    # L61-62: `$OBJ_DLAGC(R,T,P,CUR)` at the period; the K and Y filters of OBJ_SUMIVS; RTP
    st, _ = run(["OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2013") => 2.0))])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25
    st, _ = run(["Y" => (["ALLYEAR"], [(y,) for y in OC.YEARS if y != "2014"])])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25 && oc_vals(st, "PAR_OBJSAL")[k1] == 0.1875 + 0.125
    # L66-75: `$(COEF_ICOM+COEF_OCOM)`, `$NCAP_COM`, the T filters of VNT and RTP_CPTYR, RDCUR, G_YRFR and TS_ANN
    _, tr = run(["COEF_OCOM" => (["R", "ALLYEAR", "ALLYEAR", "P", "C"], OC.none(5))])
    @test tr["PASTSUM@L66"][oc_p1] == 2.0 * 2.5 + 1.25
    _, tr = run(["NCAP_COM" => (["R", "ALLYEAR", "P", "C", "IO"], OC.none(5))])
    @test tr["PASTSUM@L66"][oc_p1] == 5.875
    _, tr = run(["VNT" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2012"), ("2010", "2011")]),
                 "COEF_ICOM" => (["R", "ALLYEAR", "ALLYEAR", "P", "C"], Dict(("R1", "2010", "2010", "P1", "C1") => 2.0, ("R1", "2010", "2011", "P1", "C1") => 9.0)),
                 "RTP_CPTYR" => (["R", "ALLYEAR", "ALLYEAR", "P"], [("R1", "2010", "2010", "P1"), ("R1", "2010", "2011", "P1")]),
                 "COEF_CPT" => (["R", "ALLYEAR", "ALLYEAR", "P"], Dict(("R1", "2010", "2010", "P1") => 0.8, ("R1", "2010", "2011", "P1") => 0.8)),
                 "PERIODYR" => (["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2011"), ("2011", "2011"), ("2012", "2012"), ("2012", "2013")])])
    @test tr["PASTSUM@L66"][oc_p1] == 5.875 + 1.25
    _, tr = run(["RPCS_VAR" => (["R", "P", "C", "ALL_TS"], [("R1", "P1", "C1", "W")]), "TS_ANN" => (["ALL_TS", "ALL_TS"], [("W", OC.A), (OC.A, OC.A)])])
    @test tr["PASTSUM@L66"][oc_p1] == 0.5 * (5.875 + 1.25)
    _, tr = run(["RPCS_VAR" => (["R", "P", "C", "ALL_TS"], [("R1", "P1", "C1", "W")])])
    @test !haskey(tr["PASTSUM@L66"], oc_p1)
    # L82: `$RVPRL`, NCAP_YES and OBJ_SUMS, one each; L84: OBJ_SUMS3; L86: `$SALV_INV(R,T,P,K)`
    st, _ = run(["RVPRL" => (D3, OC.none(3))]; cnt=0.0)
    @test oc_vals(st, "PAR_OBJSAL")[k1] == 0.5 * 0.5 + 0.125 + 0.0625
    st, _ = run(["NCAP_YES" => (D3, OC.noset(3))]; cnt=0.0)
    @test oc_vals(st, "PAR_OBJSAL")[k1] == 0.5 * 0.5 + 0.125 + 0.0625
    st, _ = run(["OBJ_SUMS3" => (D3, OC.noset(3))]; cnt=0.0)
    @test oc_vals(st, "PAR_OBJSAL")[k1] == 0.1875 + 0.0625
    st, _ = run(["SALV_INV" => (["R", "ALLYEAR", "P", "ALLYEAR"], Dict(("R1", "2010", "P1", "2011") => 0.25))]; cnt=0.0)
    @test oc_vals(st, "PAR_OBJSAL")[k1] == 0.1875 + 0.125
    # L80: only milestone years: an OBJSCC of 2009 gives nothing
    st, _ = run(["OBJSCC" => (D4, Dict(("R1", "2009", "P1", OCE) => 0.5)), "OBJ_SUMS" => (D3, [("R1", "2009", "P1")]),
                 "OBJ_SUMS3" => (D3, OC.noset(3)), "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], OC.noset(5))]; cnt=0.0)
    @test isempty(oc_vals(st, "PAR_OBJSAL"))
    # L89: `$PAR_OBJCAP`: a salvage value alone gives no COEF_RTP (P1 without any cost)
    st, _ = run(["OBJ_ICUR" => (D4, [k2]), "OBJ_FCUR" => (D4, [k2]), "OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR", "ALLYEAR"], OC.noset(6)),
                 "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    @test oc_vals(st, "COEF_RTP") == Dict(oc_p2 => 4.0) && haskey(oc_vals(st, "PAR_OBJSAL"), k1)
    # L9: CNT is the value of RPT_OPT('NCAP','1'), not 1
    st, _ = run(Pair{String,Any}[]; cnt=-2.0)
    @test oc_vals(st, "CNT") == Dict(() => -2.0) && oc_vals(st, "COEF_RTP")[oc_p2] == 4.0
    # L15: SALV_INV is read at Y and OBJ_DISC at K: a member of INVSPRED with Y 2011 and K 2012
    _, tr = run(["INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"], [("2010", "1", "2010", "2010"), ("2010", "1", "2011", "2012")])]; cnt=0.0)
    @test tr["PAR_OBJCAP@L13"][k1] == 1.5 * (1.0 + (1 - 0.25) * 0.25)
    # Two currencies. L17: the loop over G_RCUR runs in its order and `MY_ARRAY(T) =` writes over: the last pair
    # (R1,USD) has no discount factor, so MY_ARRAY loses its milestone years and COEF_OBJINV keeps only what L18 gives.
    # L89: `CUR$PAR_OBJCAP`: P1 has a cost in EUR only; its salvage value in USD (0.5*2*0.75) is not taken off.
    usd = ["CUR" => (["*"], [(OCE,), ("USD",)]), "RDCUR" => (["R", "CUR"], [("R1", OCE), ("R1", "USD")]),
           "G_RCUR" => (["R", "CUR"], [("R1", OCE), ("R1", "USD")]),
           "OBJSCC" => (D4, Dict(k1 => 0.5, k2 => 0.9, (oc_p1..., "USD") => 0.5)),
           "OBJ_DCEOH" => (["R", "CUR"], Dict(("R1", OCE) => 0.5, ("R1", "USD") => 2.0))]
    st, _ = run(usd)
    @test oc_vals(st, "MY_ARRAY") == Dict(("2009",) => 77.0)
    @test oc_vals(st, "COEF_OBJINV") == Dict(oc_p1 => 1.5 * 1.375, oc_p2 => 1.5)
    @test oc_vals(st, "PAR_OBJSAL") == Dict(k1 => 0.375, (oc_p1..., "USD") => 0.75)
    @test oc_vals(st, "COEF_RTP") == Dict(oc_p1 => 31.25 - 0.375, oc_p2 => 4.0)
    # L41 clears PAR_OBJSAL before L43: without a fixed cost (not in OBJ_FCUR) P1's 0.375 of L35 is added once, at L38
    st, _ = run(["OBJ_FCUR" => (D4, [("R1", "2009", "P1", OCE), k2])])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 0.125
    # L54: the shape of the subsidy (class '3'): at (2011,2011) the subsidy 2 is times 1.5 at age 1 and times 1 at age 2
    _, tr = run(vcat(fx[1:2], ["RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], [("R1", "2010", "P2", "1", "2", "3"), ("R1", "2010", "P2", "2", "2", "3"),
                                                                                    ("R1", "2010", "P2", "3", "2", "3")])]))
    @test tr["PAR_OBJSAL@L43"][k2] == ((1.0 * (4.0 * 1.0 + 1.0 * 1.0) + 0.5 * (4.0 * 3.0 + 1.0 * 3.0)) + (0.5 * (4.0 * 1.5 - 2.0 * 1.5) + 0.25 * (4.0 * 1.0 - 2.0))) / 7
    # L58: `PAR_OBJCAP(RTP(R,T,P),CUR)`: outside RTP the fixed cost is not added (L26 has no RTP: the 2.0 stays)
    st, _ = run(["RTP" => (D3, [oc_p1, ("R1", "2012", "P1"), ("R1", "2010", "P4")])])
    @test oc_vals(st, "PAR_OBJCAP")[k2] == 2.0
    # L61: `RTP(R,T,P)`: a cost of 2009, not a milestone year, with a member of OBJ_SUMIVS gives nothing
    st, _ = run(["OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2010") => 3.0, ("R1", "P1", OCE, "2013") => 2.0, ("R1", "P1", OCE, "2009") => 1.0)),
                 "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2013", "2014"), ("R1", "2009", "P1", "2013", "2014")])])
    @test !haskey(oc_vals(st, "PAR_OBJCAP"), ("R1", "2009", "P1", OCE)) && oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25 + 0.125
    # L61: `RTP(R,T,P)` at a milestone year: (R1,2012,P3) is not in RTP; its cost and its member of OBJ_SUMIVS give nothing
    st, _ = run(["OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", OCE, "2010") => 3.0, ("R1", "P1", OCE, "2013") => 2.0,
                                                                ("R1", "P3", OCE, "2012") => 1.0, ("R1", "P3", OCE, "2013") => 2.0)),
                 "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2013", "2014"), ("R1", "2012", "P3", "2013", "2014")])])
    @test !haskey(oc_vals(st, "PAR_OBJCAP"), ("R1", "2012", "P3", OCE)) && oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25 + 0.125
    # L62, L86: the K of OBJ_SUMIVS(R,T,P,K,Y)
    st, _ = run(["EACHYEAR" => (["ALLYEAR"], [(y,) for y in OC.YEARS if y != "2013"])])
    @test oc_vals(st, "PAR_OBJCAP")[k1] == 28.5 + 0.375 + 2.25 && oc_vals(st, "PAR_OBJSAL")[k1] == 0.1875 + 0.125
    # L66-75: the Y_EOH of %TPULSE%: without 2013, F(2012) = 0.25*3; `RTP(R,V(TT),P)`: a milestone year outside V gets nothing
    _, tr = run(["Y_EOH" => (["ALLYEAR"], [("2010",), ("2011",), ("2012",), ("2014",)])])
    @test tr["PASTSUM@L66"][oc_p1] == (2.0 * 2.5 + 1.0 * 0.75) + 1.25
    _, tr = run(["MODLYEAR" => (["ALLYEAR"], [("2009",), ("2012",)])])
    @test !haskey(tr["PASTSUM@L66"], oc_p1)
    # L66 without any RPC_CAPFLO: the sum is 0 for every RTP(R,V(TT),P), so an old entry of one goes
    _, tr = run(["RPC_CAPFLO" => (["R", "ALLYEAR", "P", "C"], OC.noset(4)),
                 "PASTSUM" => (D3, Dict(oc_p2 => 5.0, ("R1", "2009", "P1") => 6.0))])
    @test tr["PASTSUM@L66"] == Dict(("R1", "2009", "P1") => 6.0)
    # L89: ROUND(x,7) takes a half away from zero (GAMS 54.6.1: ROUND(2.5e-7,7) is 3e-7, ROUND(-2.5,0) is -3)
    st, _ = run(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", OCE, "2010") => 2.5e-7)),
                 "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], OC.none(4))])
    @test oc_vals(st, "PAR_OBJCAP")[k2] == 2.5e-7 && oc_vals(st, "COEF_RTP")[oc_p2] == 3.0 / 1e7
end

# With GAMS: what rpt_objc.rpt leaves in `final/`. The symbols rpt_obj.rpt writes before the include (M1.6 change 6, not
# on this branch) are put in first: RTP_CAPVL by its L12, NCAP_YES by L14 (no reference sets RPT_OPT('NCAP','9')),
# RTP_ISHPR and VAR_SCAP.L from `final/`.
let refs = filter(!isempty, split(get(ENV, "TIMESJL_LAYER4_REFERENCE", ""), ';'))
    for dir in refs
        @testset "rpt_objc.rpt on a GAMS reference: $dir" begin
            st = postsolve_state(String(dir))
            fd = TIMES.Reference.load_dump(joinpath(String(dir), "final"))
            sw(k) = uppercase(strip(get(st.switches, k, ""), ['\'', '"', ' ']))
            obj = sw("OBJ")
            # %CTST% (initmty.mod L426-430): OBJ ALT or LIN, or %OBLONG% YES. With OBJ MOD, L427 sets the global
            # OBLONG to YES; %OBLONG% at L429 reads a scoped variable first, so a `$SET OBLONG` of the run file
            # wins (demo12_oblno) and a `$SETGLOBAL OBLONG` of the run file is written over (demo12_oblglob).
            # The state's switches do not keep the two apart: the run file is read here.
            run = TIMES.postsolve_run(String(dir))
            scoped, glob = nothing, nothing
            if run !== nothing && isfile(joinpath(String(dir), "raw", "tjl_" * run[1] * ".run"))
                for ln in eachline(joinpath(String(dir), "raw", "tjl_" * run[1] * ".run"))
                    startswith(lstrip(ln), "*") && continue
                    m = match(r"^\s*\$\s*set(global)?\s+OBLONG\s+'?([^'\s]*)'?"i, ln)
                    m === nothing && continue
                    m[1] === nothing ? (scoped = uppercase(m[2])) : (glob = uppercase(m[2]))
                end
            end
            oblong = scoped !== nothing ? scoped : obj == "MOD" ? "YES" : something(glob, "")
            ctst = obj in ("ALT", "LIN") || oblong == "YES"
            tp = sw("VARCOST") == "LIN" ? :varcost_lin : obj == "LIN" ? :lin : obj == "ALT" ? :alt : :periodyr
            @test sw("STAGES") != "YES"                          # a stochastic reference needs the caller's SOW
            lvl = rpt_attr(st, "VAR_NCAP", "level").values
            pasti = rpt_param(st, "NCAP_PASTI").values
            capvl = Dict(k => get(lvl, k, 0.0) + get(pasti, k, 0.0) for k in rpt_set(st, "RTP").keys if get(lvl, k, 0.0) + get(pasti, k, 0.0) != 0.0)
            rpt_put!(st, "RTP_CAPVL", TIMES.GamsParam{3}("RTP_CAPVL", collect(keys(capvl)), capvl))
            # rpt_obj.rpt L13-14: Z=MAX(0,RPT_OPT('NCAP','9')$RPT_OPT('CAP','9')/8); NCAP_YES where RTP_CAPVL > Z-Z$NCAP_PASTI
            ro = rpt_param(st, "RPT_OPT").values
            z = max(0.0, (get(ro, ("CAP", "9"), 0.0) != 0.0 ? get(ro, ("NCAP", "9"), 0.0) : 0.0) / 8)
            yes = Set(k for (k, v) in capvl if v > z - (haskey(pasti, k) ? z : 0.0))
            rpt_put!(st, "NCAP_YES", TIMES.GamsSet{3}("NCAP_YES", collect(yes), yes))
            rpt_put!(st, "RTP_ISHPR", TIMES.GamsSet(TIMES.Reference.read_symbol(fd, "RTP_ISHPR")))
            if rpt_has(st, "VAR_SCAP")
                r = TIMES.Reference.read_symbol(fd, "VAR_SCAP")
                d = Dict(k => (sv == TIMES.Reference.SV_EPS ? 0.0 : v) for (k, v, sv) in zip(r.keys, r.values["level"], r.special["level"])
                         if v != 0.0 || sv == TIMES.Reference.SV_EPS)
                TIMES.rpt_put_attr!(st, "VAR_SCAP", "level", TIMES.GamsParam{4}("VAR_SCAP", collect(keys(d)), d))
            end
            rpt_objc!(st; capjd=ctst, capwd=ctst, tpulse=tp, stages=false)
            # PAR_OBJCAP is cleared before final/ (cost_ann.rpt L153): with RPT_OPT('NCAP','1') not zero its records here
            # have nothing to be compared with, and are seen through COEF_RTP (L89)
            cnt = haskey(ro, ("NCAP", "1"))
            @test cnt == !isempty(rpt_records(st, "COEF_RTP").keys)
            for name in ("COEF_OBJINV", "MY_ARRAY", "COEF_RTP", "PASTSUM", (cnt ? () : ("PAR_OBJCAP",))...)
                a, b = rpt_records(st, name), TIMES.Reference.read_symbol(fd, name)
                @test a.keys == b.keys
                @test a.special["value"] == b.special["value"]
                @test a.values["value"] == b.values["value"]
            end
            a, b = rpt_records(st, "VAR_NCAP"), TIMES.Reference.read_symbol(fd, "VAR_NCAP")
            @test a.keys == b.keys && a.special["marginal"] == b.special["marginal"]
            @test all(x == y || (isnan(x) && isnan(y)) for (x, y) in zip(a.values["marginal"], b.values["marginal"]))   # NA in a mixed-integer run
            # PAR_OBJSAL (L80-87) is cleared before final/ (solsetv.v3 L203). cost_ann.rpt L205 and L208 make CST_SALV
            # from it: PAR_OBJSAL * VAR_NCAP.L where NCAP_YES (the set as final/ has it), summed over RDCUR. The
            # processes of TEG get one more term at L207 and are left out.
            sal = rpt_param(st, "PAR_OBJSAL").values
            yesf = Set(TIMES.Reference.read_symbol(fd, "NCAP_YES").keys)
            teg = rpt_has(st, "TEG") ? Set(k[1] for k in rpt_set(st, "TEG").keys) : Set{String}()
            T, rdcur = rpt_set(st, "T"), rpt_set(st, "RDCUR")
            acc = Dict{NTuple{3,String},TIMES.GNum}()              # GAMS's EPS arithmetic: an EPS product is a record
            for k in rpt_set(st, "OBJ_ICUR").keys
                (r, t, p, cur) = k
                ((t,) in T && (r, cur) in rdcur && !(p in teg) && (r, t, p) in yesf) || continue
                acc[(r, t, p)] = get(acc, (r, t, p), TIMES.GZERO) + TIMES._oc_g(sal, k) * TIMES._oc_g(lvl, (r, t, p))
            end
            mine = Dict(k => v.v for (k, v) in acc if !iszero(v))
            c = TIMES.Reference.read_symbol(fd, "CST_SALV")
            theirs = Dict(k => v for (k, v) in zip(c.keys, c.values["value"]) if !(k[3] in teg))
            @test keys(mine) == keys(theirs)
            @test all(mine[k] == theirs[k] for k in keys(mine) if haskey(theirs, k))
        end
    end
end
