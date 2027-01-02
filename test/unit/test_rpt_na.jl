# M1.6 change 24 (docs/m16-plan.md, "Change 24"): the reports of a mixed-integer run, whose marginals
# are NA (GAMS 54), TIMES v4.9.8.
#
# 1. NA in the report state (src/report/rpt_state.jl): read, carried through the arithmetic, written; what
#    is still refused; a NaN that Julia makes itself is not NA.
# 2. Hand-made states (Arrow format v1, in temporary folders) for the report lines that read a marginal.
#    The expected values are GAMS 54.6.1's: the report lines as they stand in the source were run on the same states
#    (2 Jan 2027). Except the state `trade(; out=true)`: its values are worked out by hand from cost_ann.rpt L127-160.
# 3. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders, `;` between them), not in CI: for a run with
#    NA marginals, every step that reads a marginal on `postsolve/` against `final/` (layer 4, 1e-6), and with
#    HiGHS's variables and equations against `final_highs/`; the other runs are skipped.

using Test, JSON
using TIMES: TIMES, ReportState, GNum, GZERO, GEPS, GamsParam, RPT_NA, rpt_isna, rpt_gmax, rpt_gmin, rpt_param, rpt_marginal, rpt_level, rpt_put!,
             rpt_put_attr!, rpt_records, postsolve_state, layer4
using TIMES.Reference: SV_NONE, SV_EPS, SV_NA, SV_UNDEF

module RptNaHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow
const SV = Dict(:eps => TIMES.Reference.SV_EPS, :na => TIMES.Reference.SV_NA, :undef => TIMES.Reference.SV_UNDEF)
num(x) = x === :eps ? -0.0 : x isa Symbol ? NaN : Float64(x)
sv(x) = Int8(x isa Symbol ? Int(SV[x]) : 0)

"""
Write a dump folder. `syms` is a list of (name, :set, dimension, members), (name, :parameter, dimension, labels =>
value), (name, :variable or :equation, dimension, labels => marginal) (levels are 0) or (name, :alias, target);
:eps, :na and :undef are the special values.
"""
function write_dump(dir, syms, labels)
    entries = Any[]
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"], "description" => "",
                                "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, N, recs = s
        ks = [kind == :set ? r : r.first for r in recs]
        n = length(recs)
        cols = Pair{Symbol,Any}[Symbol("d", i) => String[k[i] for k in ks] for i in 1:N]
        if kind == :set
            push!(cols, :element_text => fill("", n))
        else
            vals = Any[r.second for r in recs]
            col = kind == :parameter ? "value" : "marginal"
            for c in TIMES.Reference.VALUE_COLUMNS[kind]
                x = c == col ? vals : fill(c == "scale" ? 1.0 : c == "upper" && kind == :variable ? Inf : 0.0, n)
                push!(cols, Symbol(c) => Float64[num(v) for v in x], Symbol(c, "__sv") => Int8[sv(v) for v in x])
            end
        end
        file = n == 0 ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "positive" : kind == :equation ? "eq" : "",
                            "dimension" => N, "domain" => fill("*", N), "description" => "", "records" => n, "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=labels,))
    open(io -> JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                                   "symbols" => entries)), joinpath(dir, "manifest.json"), "w")
    return dir
end

const LABELS = ["0", "2000", "2010", "2020", "R1", "R2", "P1", "P2", "C1", "C2", "ACT", "ANNUAL", "S1", "S2", "IMP", "EXP", "IN", "OUT", "LO", "UP",
                "FX", "U1", "U2", "EUR", "INV", "NONE", "SEASON", "DAYNITE", "COMPRD", "FLO", "CAP", "NCAP", "COMNET", "1", "2", "3", "4", "5", "9",
                "N", "IT1"]
one(ls...) = [(l,) for l in ls]
set(n, N, ks=NTuple{N,String}[]) = (n, :set, N, ks)
prm(n, N, rs=[]) = (n, :parameter, N, rs)
var(n, N, rs=[]) = (n, :variable, N, rs)
equ(n, N, rs=[]) = (n, :equation, N, rs)

"The sets and aliases every state has: two regions, milestone years 2010 and 2020, two processes and commodities, two timeslices."
base() = Any[set("LL", 1, one("0", "2000", "2010", "2020")), set("V", 1, one("2000", "2010", "2020")), set("T", 1, one("2010", "2020")),
             ("TT", :alias, "T"), ("K", :alias, "LL"), ("YEAR", :alias, "LL"), set("PYR", 1, one("2000")), set("PYR_S", 1, one("2000")),
             set("R", 1, one("R1", "R2")), ("REG", :alias, "R"), ("ALL_R", :alias, "R"), set("P", 1, one("P1", "P2")),
             set("COM_GRP", 1, one("C1", "C2", "ACT")), ("CG", :alias, "COM_GRP"), ("CG1", :alias, "COM_GRP"), set("COM", 1, one("C1", "C2")),
             ("C", :alias, "COM"), ("COM1", :alias, "COM"), set("ALL_TS", 1, one("ANNUAL", "S1", "S2")), ("S", :alias, "ALL_TS"),
             ("TS", :alias, "ALL_TS"), ("SL", :alias, "ALL_TS"), set("ANNUAL", 1, one("ANNUAL")), set("IE", 1, one("IMP", "EXP")),
             set("IO", 1, one("IN", "OUT")), set("BD", 1, one("LO", "UP", "FX")), set("UC_N", 1, one("U1", "U2")), ("UCN", :alias, "UC_N"),
             set("CUR", 1, one("EUR")), set("COSTAGG", 1, one("INV"))]

"sol_flo.red (the marginals) and sol_ire.rpt: P1 with activity flows, P2 without an activity variable."
flows() = vcat(base(), Any[
    set("RTP_VINTYR", 4, [("R1", "2010", "2010", "P1"), ("R1", "2010", "2020", "P2")]),
    prm("PRC_ACTFLO", 4, [("R1", "2010", "P1", "C1") => 2.0, ("R1", "2010", "P1", "C2") => 4.0, ("R1", "2010", "P2", "C1") => 2.0, ("R1", "2010", "P2", "C2") => 2.0]),
    var("VAR_ACT", 5, [("R1", "2010", "2010", "P1", "S1") => :na, ("R1", "2010", "2010", "P1", "S2") => 8.0]),
    var("VAR_FLO", 6, [("R1", "2010", "2020", "P2", "C1", "S1") => :na, ("R1", "2010", "2020", "P2", "C1", "S2") => 3.0]),
    var("VAR_IRE", 7, [("R1", "2010", "2010", "P1", "C2", "S1", "IMP") => :na, ("R1", "2010", "2010", "P1", "C2", "S2", "IMP") => :eps]),
    set("RP_PGACT", 2, [("R1", "P1")]), set("RPC_ACT", 3, [("R1", "P1", "C1")]), set("PRC_TS", 3, [("R1", "P1", "S1"), ("R1", "P1", "S2")]),
    set("NO_ACT", 2, [("R1", "P2")]), set("RP_FLO", 2, [("R1", "P2")]), set("RPC_PG", 3, [("R1", "P2", "C1")]), set("RP_AIRE", 3),
    set("RPC_IRE", 4, [("R1", "P1", "C1", "IMP"), ("R1", "P1", "C2", "IMP")]), set("RPC_AIRE", 3, [("R1", "P1", "C1")]),
    set("RTPCS_VARF", 5, [("R1", "2010", "P1", c, s) for c in ("C1", "C2") for s in ("S1", "S2")]), set("F_IOSET", 7), prm("IRE_FLOSUM", 8),
    prm("F_INOUTS", 7), prm("PAR_IRE", 7), prm("PAR_IREM", 7), prm("PAR_FLO", 6), prm("PAR_FLOM", 6)])

"""
cost_ann.rpt L126-160: P1 carries C1 from R1 to R2 and to C2 of R2. `gap`: IRE_FLO of the second link has no record at S1;
`eps`: RS_FR has an EPS at R2, which no statement reads here. `out`: the only NA is at S2, a timeslice outside RPCS_VAR
and RTPCS_VARF.
"""
function trade(; gap=false, eps=false, out=false)
    m = Any[("R2", "2010", "P1", "C1", "IMP", "S1") => 3.0, ("R2", "2010", "P1", "C2", "IMP", "S1") => :na,
            ("R2", "2020", "P1", "C1", "IMP", "S1") => 2.0, ("R2", "2020", "P1", "C2", "IMP", "S1") => 1.0]
    out && (m[2] = m[2].first => 1.0; push!(m, ("R2", "2010", "P1", "C1", "IMP", "S2") => :na))
    ts = ("S1",)
    return vcat(base(), Any[
        set("RTP", 3, [(r, t, "P1") for r in ("R1", "R2") for t in ("2010", "2020")]), set("CG_GRP", 4),
        set("TOP_IRE", 5, [("R1", "C1", "R2", "C1", "P1"), ("R1", "C1", "R2", "C2", "P1")]), set("RPC_MARKET", 4), set("RPC_EQIRE", 4),
        set("RPC_IREIO", 5, [("R1", "P1", "C1", "EXP", "IN"), ("R2", "P1", "C1", "IMP", "IN"), ("R2", "P1", "C2", "IMP", "IN")]),
        set("RS_TREE", 3, [(r, s, s) for r in ("R1", "R2") for s in ("S1", "S2")]), set("RP_IRE", 2, [("R1", "P1"), ("R2", "P1")]),
        set("RTP_VINTYR", 4, [(r, v, t, "P1") for r in ("R1", "R2") for (v, t) in (("2010", "2010"), ("2010", "2020"), ("2020", "2020"))]),
        set("RPCS_VAR", 4, [(r, "P1", c, s) for r in ("R1", "R2") for c in ("C1", "C2") for s in ts]),
        set("RTPCS_VARF", 5, [(r, t, "P1", c, s) for r in ("R1", "R2") for t in ("2010", "2020") for c in ("C1", "C2") for s in ts]),
        set("RPC", 3, [(r, "P1", c) for r in ("R1", "R2") for c in ("C1", "C2")]),
        prm("IRE_TSCVT", 4, [("R1", s, "R2", s) => 1.0 for s in ("S1", "S2")]), prm("IRE_CCVT", 4, [("R1", "C1", "R2", c) => 1.0 for c in ("C1", "C2")]),
        prm("IRE_FLO", 7, [("R1", t, "P1", "C1", "R2", c, "S1") => 0.5 for t in ("2010", "2020") for c in ("C1", "C2") if !(gap && c == "C2")]),
        prm("RS_FR", 3, Any[(r, s, s) => (eps && r == "R2" ? :eps : 1.0) for r in ("R1", "R2") for s in ("S1", "S2")]),
        prm("COEF_PVT", 2, [(r, t) => 0.5 for r in ("R1", "R2") for t in ("2010", "2020")]),
        prm("PAR_IRE", 7, [("R1", "2010", "2010", "P1", "C1", "S1", "EXP") => 4.0, ("R1", "2010", "2020", "P1", "C1", "S1", "EXP") => 4.0,
                           ("R2", "2010", "2010", "P1", "C1", "S1", "IMP") => 2.0]),
        equ("EQ_IRE", 6, m), prm("PAR_IPRIC", 6), prm("PAR_XPRI", 7), prm("PRC_YMAX", 2), prm("REG_IREC", 1), prm("CST_IREC", 5),
        set("OBJ_YES", 3), prm("CSTVNT", 3), prm("PAR_OBJCAP", 3), prm("RTP_OBJ", 3), prm("RTP_NPV", 3), prm("COEF_CRF", 3), prm("COEF_RVPT", 3)])
end

"rptmisc.rpt L11-64: COEF_PVT has no record for R2; `act2` is RPT_OPT('ACT','2')."
function misc(; act2=nothing)
    return vcat(base(), Any[
        prm("COEF_PVT", 2, [("R1", "2010") => 0.5, ("R1", "2020") => 0.25]), prm("RPT_OPT", 2, act2 === nothing ? [] : [("ACT", "2") => act2]),
        prm("R_DF", 2), prm("PAR_ACTM", 5),
        var("VAR_ACT", 5, [("R1", "2010", "2010", "P1", "S1") => :na, ("R1", "2010", "2010", "P1", "S2") => 3.0, ("R2", "2010", "2010", "P1", "S1") => :na,
                           ("R2", "2010", "2010", "P1", "S2") => 3.0]),
        equ("EQL_ACTBND", 4, [("R1", "2010", "P1", "S1") => :na, ("R2", "2010", "P1", "S1") => :na]), equ("EQG_ACTBND", 4), equ("EQE_ACTBND", 4),
        set("RTP", 3, [(r, t, p) for r in ("R1", "R2") for t in ("2010", "2020") for p in ("P1", "P2")]), set("RTP_CPTYR", 4), set("RTP_CAPYR", 4),
        prm("COEF_CAP", 4), prm("COEF_OBJINV", 3, [("R1", "2010", "P1") => 2.0]),
        var("VAR_NCAP", 3, [("R1", "2010", "P1") => :na, ("R1", "2020", "P1") => :na]),
        var("VAR_CAP", 3, [("R1", "2010", "P1") => :na, ("R1", "2020", "P1") => :na, ("R1", "2010", "P2") => 3.0, ("R2", "2010", "P1") => :na]),
        equ("EQE_CPT", 3, [("R1", "2010", "P1") => 5.0, ("R1", "2010", "P2") => 7.0, ("R1", "2020", "P2") => :na]),
        prm("PAR_CAPM", 3), prm("PAR_NCAPM", 3),
        var("VAR_COMPRD", 4, [("R1", "2010", "C1", "S1") => :na]), var("VAR_COMNET", 4, [("R1", "2010", "C1", "S1") => :na]),
        prm("PAR_COMPRDM", 4), prm("PAR_COMNETM", 4), equ("EQG_COMBAL", 4, [("R1", "2010", "C1", "S1") => :na, ("R1", "2010", "C1", "S2") => :na]),
        equ("EQE_COMBAL", 4, [("R1", "2010", "C1", "S2") => 2.0]), equ("EQ_PEAK", 4, [("R1", "2010", "C1", "S1") => :na, ("R2", "2010", "C1", "S1") => :na]),
        prm("PAR_COMBALEM", 4), prm("PAR_PEAKM", 4), prm("Z", 0),
        # what the Julia functions also read
        prm("PAR_ACTL", 5), set("PRC_TS", 3), set("RTP_VINTYR", 4), set("RP_STL", 4), prm("COEF_CPT", 4), prm("PAR_CAPL", 3), prm("PAR_PASTI", 4),
        prm("NCAP_PASTI", 3), prm("RTFORC", 4), var("VAR_SCAP", 4), set("PRC_RCAP", 2), prm("PAR_CUMRET", 4), prm("PAR_CAPBD", 4), prm("CAP_BND", 4),
        prm("RCAP_BND", 4), prm("PRC_RESID", 3), set("RTP_OFF", 3), prm("PAR_NCAPL", 3), prm("PAR_COMPRDL", 4), prm("PAR_COMNETL", 4), prm("COM_AGG", 4),
        set("AGR", 2), prm("AGG_OUT", 4)])
end

"rptmisc.rpt L135-142, L152, L159-162, L176-183."
misc2() = vcat(base(), Any[
    prm("COEF_PVT", 2, [("R1", "2010") => 0.5]), prm("RPT_OPT", 2, [("FLO", "3") => 1.0, ("COMPRD", "4") => 1.0]), prm("R_DF", 2, [("R1", "2010") => 2.0]),
    prm("F_IN", 6, [("R1", "2010", "2010", "P1", "C1", "S1") => 2.0, ("R1", "2010", "2010", "P1", "C1", "S2") => 1.0, ("R1", "2010", "2010", "P2", "C1", "S2") => 3.0]),
    prm("F_OUT", 6, [("R1", "2010", "2010", "P2", "C1", "S1") => 2.0]), prm("PAR_COMBALEM", 4, [("R1", "2010", "C1", "S1") => :na, ("R1", "2010", "C1", "S2") => 5.0]),
    prm("VAL_FLO", 5), prm("F_INOUTS", 7), var("VAR_CUMFLO", 5, [("R1", "P1", "C1", "2010", "2020") => :na]), prm("PAR_CUMFLOM", 5), prm("PAR_CUMFLOL", 5),
    var("VAR_CUMCST", 5), prm("PAR_CUMCST", 5), equ("EQL_FLOMRK", 5, [("R1", "2010", "P1", "C1", "S1") => :na, ("R1", "2010", "IT1", "C1", "S1") => :na]),
    equ("EQG_FLOMRK", 5), equ("EQE_FLOMRK", 5), prm("PAR_UCMRK", 5), set("RX_MARK", 5, [("R1", "2010", "IT1", "C1", "UP")]),
    set("UC_R_SUM", 2, [("R1", "U1"), ("R2", "U1")]), set("UC_TS_EACH", 3, [("R1", "U2", "S1")]), var("VAR_UC", 1, [("U1",) => :na]),
    var("VAR_UCR", 2, [("U1", "R1") => :na]), var("VAR_UCT", 2, [("U1", "2010") => :na]), var("VAR_UCRT", 3, [("U1", "R1", "2010") => :na, ("U1", "R2", "2010") => :na]),
    var("VAR_UCTS", 3, [("U2", "2010", "S1") => :na]), var("VAR_UCRTS", 4, [("U2", "R1", "2010", "S2") => :na]), prm("PAR_UCSM", 4), prm("Z", 0)])

"par_uc.rpt, one prefix: every kind of row."
uc() = vcat(base(), Any[prm("COEF_PVT", 2, [(r, t) => 0.5 for r in ("R1", "R2") for t in ("2010", "2020")]), set("TSL", 1, one("SEASON", "DAYNITE")),
    prm("PAR_UCSM", 4), prm("PAR_RTUS", 4), prm("PAR_URTS", 4), equ("EQE_UC", 1, [("U1",) => :na]), equ("EQE_UCR", 2, [("R1", "U1") => :na]),
    equ("EQE_UCT", 2, [("U1", "2010") => :na]), equ("EQE_UCRT", 3, [("R1", "2010", "U1") => :na, ("R1", "2020", "U1") => 4.0]),
    equ("EQE_UCTS", 3, [("U1", "2010", "S1") => :na]), equ("EQE_UCRS", 5, [("R1", "2010", "U1", "SEASON", "S1") => :na]),
    equ("EQE_UCRTS", 4, [("R1", "2010", "U1", "S2") => :na]), equ("EQE_UCSU", 2), equ("EQE_UCSUS", 3), equ("EQE_UCRSUS", 4), equ("EQE_UCRSU", 3)])

end # module RptNaHelpers

na_state(syms) = ReportState(RptNaHelpers.write_dump(mktempdir(), syms, RptNaHelpers.LABELS); labels=RptNaHelpers.LABELS)
"The records of a column: a number, :eps, :na, or :nan for a NaN without a code."
function na_recs(st, name, col="value")
    r = rpt_records(st, name)
    v(i) = r.special[col][i] == SV_NA ? :na : r.special[col][i] == SV_EPS ? :eps : isnan(r.values[col][i]) ? :nan : r.values[col][i]
    return Dict(k => v(i) for (i, k) in enumerate(r.keys) if v(i) != 0)
end

@testset "NA as a value of the report code" begin
    na = GNum(RPT_NA)
    @test rpt_isna(RPT_NA) && rpt_isna(-RPT_NA) && rpt_isna(na)
    for x in (GNum(2.0), GNum(-0.5), GEPS, na)
        @test all(rpt_isna, (na + x, x + na, na - x, x - na, na * x, x * na))
        @test all(rpt_isna, (rpt_gmax(na, x), rpt_gmax(x, na), rpt_gmin(na, x), rpt_gmin(x, na)))
    end
    @test rpt_isna(na / GNum(2.0)) && rpt_isna(GNum(2.0) / na) && rpt_isna(round(RPT_NA, RoundNearestTiesAway; digits=7))
    @test rpt_isna(na + GZERO) && iszero(na * GZERO)
    @test_throws DomainError na / GEPS
    @test rpt_gmax(GNum(1.0), GNum(2.0)) == GNum(2.0) && rpt_gmax(GZERO, GNum(-1.0)) == GZERO && rpt_gmin(GZERO, GNum(-1.0)) == GNum(-1.0)
    # a NaN Julia makes itself is not NA
    @test !any(rpt_isna, (NaN, Inf - Inf, 0.0 * Inf, Inf / Inf, 1.0, 0.0, Inf))
end

@testset "NA in the report state: read and written" begin
    H = RptNaHelpers
    k1, k2 = ("R1", "2010"), ("R1", "2020")
    st = na_state(vcat(H.base(), Any[H.prm("PAR_UCSM", 2, [k1 => :na, k2 => :eps]), H.prm("SPAR_UCSM", 2, [k1 => :na]), H.prm("COEF_PVT", 2, [k1 => :na]),
                                     H.prm("PAR_CAPM", 2, [k1 => :undef]), H.var("VAR_X", 2, [k1 => :na, k2 => 1.0]), H.var("VAR_Y", 2, [k1 => :undef])]))
    p = rpt_param(st, "PAR_UCSM")
    @test rpt_isna(p[k1]) && haskey(p, k2) && p[k2] == 0.0
    @test rpt_isna(rpt_param(st, "SPAR_UCSM")[k1]) && rpt_isna(rpt_marginal(st, "VAR_X")[k1])
    # refused: NA in a parameter no report makes from a marginal, UNDEF anywhere, NA in a level
    @test_throws "COEF_PVT(\"R1\", \"2010\") is SV_NA" rpt_param(st, "COEF_PVT")
    @test_throws "cannot read UNDEF" rpt_param(st, "PAR_CAPM")
    @test_throws "cannot read UNDEF" rpt_marginal(st, "VAR_Y")
    r = rpt_records(st, "VAR_X")
    r.special["level"][1] = SV_NA
    @test_throws "SV_NA" rpt_level(st, "VAR_X")
    r.special["level"][1] = SV_NONE
    # written: NA with its code and a plain NaN, as a dump has it; a NaN of Julia's own without a code
    rpt_put!(st, "PAR_UCSM", GamsParam{2}("PAR_UCSM", [k1, k2], Dict(k1 => RPT_NA, k2 => Inf - Inf)))
    r = rpt_records(st, "PAR_UCSM")
    @test r.special["value"] == [SV_NA, SV_NONE] && reinterpret(UInt64, r.values["value"][1]) == reinterpret(UInt64, NaN)
    @test na_recs(st, "PAR_UCSM") == Dict(k1 => :na, k2 => :nan)
    rpt_put_attr!(st, "VAR_X", "marginal", GamsParam{2}("VAR_X", [k2], Dict(k2 => RPT_NA)))
    @test na_recs(st, "VAR_X", "marginal") == Dict(k2 => :na)
end

@testset "the parameters that may hold NA" begin
    # by name, not from RPT_NA_PARAMS: a name that leaves the list fails here
    H = RptNaHelpers
    k = ("R1", "2010")
    made = ["PAR_FLOM", "PAR_IREM", "PAR_IPRIC", "PAR_XPRI", "PRC_YMAX", "REG_IREC", "CST_IREC", "REG_ACOST", "CST_PVP", "PAR_ACTM", "PAR_CAPM", "PAR_NCAPM",
            "PAR_COMPRDM", "PAR_COMNETM", "PAR_COMBALEM", "PAR_PEAKM", "VAL_FLO", "PAR_CUMFLOM", "PAR_UCRTP", "PAR_UCMRK", "PAR_UCSM", "PAR_RTUS", "PAR_URTS",
            "VDA_EMCB", "PAR_RTCS", "PAR_NCAPR"]
    other = ["F_INOUTS", "PASTSUM", "CST_PVC", "REG_WOBJ", "PAR_IRE", "PAR_UCSL", "PAR_COMBALGM"]
    # the others: not made from a marginal in a run TIMES.jl reports, or NA only inside one step (F_INOUTS)
    st = na_state(vcat(H.base(), Any[H.prm(s * n, 2, [k => :na]) for s in ("", "S") for n in vcat(made, other)]))
    reads_na(n) = try rpt_isna(rpt_param(st, n)[k]) catch e; e isa ArgumentError ? false : rethrow() end
    for s in ("", "S"), n in made
        @test (n, s, reads_na(s * n)) == (n, s, true)
    end
    for s in ("", "S"), n in other
        @test_throws "is SV_NA" rpt_param(st, s * n)
    end
end

@testset "sol_flo.red and sol_ire.rpt" begin
    st = na_state(RptNaHelpers.flows())
    TIMES.sol_flo!(st, "PAR_FLO", "M", ".M")
    TIMES.sol_ire!(st)
    a = ("R1", "2010", "2010", "P1")
    @test na_recs(st, "PAR_FLOM") == Dict((a..., "C1", "S1") => :na, (a..., "C1", "S2") => 4.0)
    @test na_recs(st, "VAR_ACT", "marginal") == Dict((a..., "S1") => :na, (a..., "S2") => 8.0, ("R1", "2010", "2020", "P2", "S1") => :na, ("R1", "2010", "2020", "P2", "S2") => 6.0)
    @test na_recs(st, "PAR_IREM") == Dict((a..., "C1", "S1", "IMP") => :na, (a..., "C1", "S2", "IMP") => 4.0, (a..., "C2", "S1", "IMP") => :na, (a..., "C2", "S2", "IMP") => :eps)
end

@testset "cost_ann.rpt L126-160" begin
    exp_(t) = ("R1", t, "P1", "C1", "S1", "EXP")
    imp(t, c) = ("R2", t, "P1", c, "S1", "IMP")
    cst(r, v, t, c="C1") = (r, v, t, "P1", c)
    base = Dict{NTuple{6,String},Any}(imp("2010", "C1") => -6.0, imp("2010", "C2") => :na, imp("2020", "C1") => -4.0, imp("2020", "C2") => -2.0)
    # L139: the maximum of 1.5 and NA is NA. L148, L159: NA also for the import of C2, which PAR_IRE does not have
    for (kw, x10, x20) in (((;), :na, 2.0), ((; gap=true), 3.0, 2.0), ((; gap=true, eps=true), :na, 2.0))
        st = na_state(RptNaHelpers.trade(; kw...))
        TIMES.cost_ann_ire!(st)
        @test na_recs(st, "PAR_IPRIC") == merge(base, Dict(exp_("2010") => x10, exp_("2020") => x20))
        y1 = x10 === :na ? :na : 0.5 * (4x10 + 4x20)
        @test na_recs(st, "PRC_YMAX") == Dict(("R1", "P1") => y1, ("R2", "P1") => :na)
        @test na_recs(st, "REG_IREC") == Dict(("R1",) => y1, ("R2",) => :na)
        @test na_recs(st, "CST_IREC") == Dict(cst("R1", "2010", "2010") => (x10 === :na ? :na : 4x10), cst("R1", "2010", "2020") => 4x20, cst("R2", "2010", "2010") => -12.0,
                                              cst("R2", "2010", "2010", "C2") => :na)
    end
    # L148 sums over RPCS_VAR and L160 over RTPCS_VARF: an NA price at a timeslice outside them (L127 has no such condition) is
    # kept as a price and reaches neither sum. By hand from the source, not run in GAMS
    st = na_state(RptNaHelpers.trade(; out=true))
    TIMES.cost_ann_ire!(st)
    @test na_recs(st, "PAR_IPRIC") == Dict(imp("2010", "C1") => -6.0, imp("2010", "C2") => -2.0, imp("2020", "C1") => -4.0, imp("2020", "C2") => -2.0,
                                           ("R2", "2010", "P1", "C1", "S2", "IMP") => :na, exp_("2010") => 3.0, exp_("2020") => 2.0)
    @test na_recs(st, "PRC_YMAX") == Dict(("R1", "P1") => 10.0, ("R2", "P1") => -6.0)
    @test na_recs(st, "REG_IREC") == Dict(("R1",) => 10.0, ("R2",) => -6.0)
    @test na_recs(st, "CST_IREC") == Dict(cst("R1", "2010", "2010") => 12.0, cst("R1", "2010", "2020") => 8.0, cst("R2", "2010", "2010") => -12.0)
end

@testset "rptmisc.rpt L11-64" begin
    for (act2, on) in ((nothing, true), (-1.0, false))
        st = na_state(RptNaHelpers.misc(; act2))
        TIMES.rptmisc_rdf!(st)
        TIMES.rptmisc_act!(st)
        TIMES.rptmisc_cap!(st)
        TIMES.rptmisc_com!(st)
        # L21: NA also where R_DF has no record (ROUND of NA times 0); L22: nothing there
        act = Dict{NTuple{5,String},Any}(("R1", "0", "2010", "P1", "S1") => :na)
        on && merge!(act, Dict(("R1", "2010", "2010", "P1", "S1") => :na, ("R1", "2010", "2010", "P1", "S2") => 6.0, ("R2", "2010", "2010", "P1", "S1") => :na))
        @test na_recs(st, "PAR_ACTM") == act
        # L31: EQE_CPT.M replaces an NA, not a number
        @test na_recs(st, "VAR_CAP", "marginal") == Dict(("R1", "2010", "P1") => 5.0, ("R1", "2020", "P1") => :na, ("R1", "2010", "P2") => 3.0, ("R1", "2020", "P2") => :na,
                                                         ("R2", "2010", "P1") => :na)
        @test na_recs(st, "PAR_CAPM") == Dict(("R1", "2010", "P1") => 10.0, ("R1", "2020", "P1") => :na, ("R1", "2010", "P2") => 6.0, ("R1", "2020", "P2") => :na)
        @test na_recs(st, "PAR_NCAPM") == Dict(("R1", "2010", "P1") => :na)                 # L44: nothing without COEF_OBJINV
        k = ("R1", "2010", "C1", "S1")
        @test all(n -> na_recs(st, n) == Dict(k => :na), ("PAR_COMPRDM", "PAR_COMNETM", "PAR_PEAKM"))
        @test na_recs(st, "PAR_COMBALEM") == Dict(k => :na, ("R1", "2010", "C1", "S2") => 4.0)
    end
end

@testset "rptmisc.rpt L135-142, L152, L159-162, L176-183" begin
    st = na_state(RptNaHelpers.misc2())
    TIMES.rptmisc_valflo!(st)
    TIMES.rptmisc_cum!(st)
    TIMES.rptmisc_ucmrk!(st)
    TIMES.rptmisc_ucsm!(st)
    @test na_recs(st, "VAL_FLO") == Dict(("R1", "2010", "2010", "P1", "C1") => :na, ("R1", "2010", "2010", "P2", "C1") => :na)
    @test na_recs(st, "PAR_CUMFLOM") == Dict(("R1", "P1", "C1", "2010", "2020") => :na)
    @test na_recs(st, "PAR_UCMRK") == Dict(("R1", "2010", "P1", "C1", "S1") => :na)
    n_ = "NONE"
    @test na_recs(st, "PAR_UCSM") == Dict(k => :na for k in (("U1", "R1", "2010", "ANNUAL"), ("U2", "R1", "2010", "S1"), ("U1", n_, n_, n_), ("U1", "R1", n_, n_),
                                                            ("U1", n_, "2010", n_), ("U1", "R1", "2010", n_), ("U2", n_, "2010", "S1"), ("U2", "R1", "2010", "S2")))
end

@testset "par_uc.rpt" begin
    st = na_state(RptNaHelpers.uc())
    TIMES.par_uc!(st, "SM", "EQE")
    n_ = "NONE"
    @test na_recs(st, "PAR_UCSM") == Dict(("U1", n_, n_, n_) => :na, ("U1", n_, "2010", n_) => :na, ("U1", n_, "2010", "S1") => :na, ("U1", "R1", n_, n_) => :na,
                                          ("U1", "R1", "2010", n_) => :na, ("U1", "R1", "2020", n_) => 8.0, ("U1", "R1", "2010", "S1") => :na, ("U1", "R1", "2010", "S2") => :na)
end

@testset "rpt_dam.mod L45: an NA of REG_ACOST stays" begin
    H = RptNaHelpers
    st = na_state(vcat(H.base(), Any[H.prm("CST_DAM", 3, [("R1", "2010", "C1") => 2.0]), H.prm("DAM_OBJ", 4), H.prm("DAM_ELAST", 3), H.prm("DAM_STEP", 3),
        H.prm("COEF_PVT", 2), H.prm("OBJ_PVT", 3), H.var("VAR_OBJ", 3), H.set("RXX", 3, [("R1", "2010", "C1")]), H.prm("REG_ACOST", 3, [("R1", "2010", "IRE") => :na]),
        H.prm("CST_PVC", 3), H.prm("REG_WOBJ", 3)]))
    TIMES.rpt_dam_sums!(st)
    @test na_recs(st, "REG_ACOST") == Dict(("R1", "2010", "IRE") => :na, ("R1", "2010", "DAM") => 2.0)
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    # what the steps below write from a marginal
    made = ["PAR_FLOM", "PAR_IREM", "PAR_IPRIC", "REG_IREC", "CST_IREC", "PAR_ACTM", "PAR_CAPM", "PAR_NCAPM", "PAR_COMPRDM", "PAR_COMNETM", "PAR_COMBALEM",
            "PAR_PEAKM", "VAL_FLO", "PAR_CUMFLOM", "PAR_UCMRK", "PAR_UCSM", "VAR_ACT", "VAR_CAP"]
    steps = [TIMES.rptlite!, TIMES.rptlite_flows!, TIMES.cost_ann_ire!, TIMES.rptmisc_part1!, TIMES.rptmisc_part2!, TIMES.rptmisc_uc!, TIMES.par_uc_rptlite!]
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        post = postsolve_state(ref)
        any(==(SV_NA), rpt_records(post, "EQE_COMBAL").special["marginal"]) || (@info "$ref: no NA marginals, skipped"; continue)
        @testset "a mixed-integer run, layer 4: $ref $fin" for fin in ("final", "final_highs")
            isdir(joinpath(ref, fin)) || continue
            st = postsolve_state(ref)
            f = TIMES.Reference.load_dump(joinpath(ref, fin))
            if fin == "final_highs"
                # no postsolve/ of the HiGHS solve: its variables and equations as the reports leave them. The statements that change
                # one (sol_flo.red L25-28, rptmisc.rpt L31, L148, rpt_objc.rpt L9) give the same again on their own result
                for (name, r) in collect(st.records)
                    r.info.kind in (:variable, :equation) && TIMES.Reference.has_symbol(f, name) && (st.records[name] = TIMES.Reference.read_symbol(f, name))
                end
            end
            # what rpt_obj.rpt and rpt_objc.rpt leave for rptmisc.rpt
            for n in ("NCAP_YES", "COEF_OBJINV", "VAR_NCAP")
                st.records[n] = TIMES.Reference.read_symbol(f, n)
            end
            foreach(s -> s(st), steps)
            res = Dict(x.name => x for x in layer4(st, joinpath(ref, fin); rtol=1e-6).symbols)
            for n in made
                @test res[n].status in (:pass, :unchanged)
            end
            nna = sum(n -> count(==(SV_NA), rpt_records(st, n).special[rpt_records(st, n).info.kind == :parameter ? "value" : "marginal"]), made)
            @test nna > 0
            @info "$ref $fin: NA records compared" nna
        end
    end
end
