# M1.6 change 9: the annual investment, decommissioning and fixed costs, CST_INVC, CST_INVX, CST_DECC,
# CST_FIXC and CST_FIXX (src/report/cost_ann.jl).
# GAMS: cost_ann.rpt L15-123, v4.9.8.
#
# One hand-made case (`CostAnnHelpers.base`: one region, three processes, three periods) and one row per change to it,
# each statement and each condition with a row that shows it. The expected values (CA_WANT) are the ones GAMS 54.6.1
# gives for the same data with L15-121 of cost_ann.rpt taken verbatim (31 Dec 2026), never the output of the Julia code;
# the first testset works some of them out by hand. (Row "L112: a subsidy with a shape": L110-114 verbatim, 1 Jan 2027.)
# A second table has the divisions: where GAMS logs a division by
# zero the function stops, and nowhere else (G129).
# With TIMESJL_LAYER4_REFERENCE (reference run folders, `;` between them, as test_rpt_layer4.jl reads it) also against
# GAMS's own runs: the five costs and NCAP_YES equal `final/`.

using Test
using TIMES
using TIMES: postsolve_state, rpt_records, rpt_has, rptlite!, rpt_obj!, cost_ann!

module CostAnnHelpers
import TIMES
const Ref = TIMES.Reference
const YEARS = [string.(1998:2032); "0"]                  # ALLYEAR as TIMES has it: '0' is last
const Rec = Dict{Any,Float64}

"The sets that name labels, and their aliases."
const LABELS = ["ALLYEAR" => YEARS, "AGE" => string.(1:30), "J" => ["1", "2", "3"], "R" => ["R1", "R2"], "P" => ["P1", "P2", "P3"],
                "CUR" => ["EUR", "USD"], "SYSUC" => ["INV", "INV+", "FIX"], "ITEM" => ["OBJ"], "ALLSOW" => ["1", "2", "3"]]
const ALIASES = ["LL" => "ALLYEAR", "YEAR" => "ALLYEAR", "JOT" => "AGE", "LIFE" => "AGE", "JJ" => "J", "REG" => "R", "PRC" => "P", "WW" => "ALLSOW",
                 "V" => "MODLYEAR", "T" => "MILESTONYR", "K" => "EACHYEAR"]
"Every set (of years, tuples ...) the lines read or write, with its domain."
const SETS = ["MODLYEAR" => "ALLYEAR", "MILESTONYR" => "ALLYEAR", "EACHYEAR" => "ALLYEAR", "K_EOH" => "ALLYEAR", "Y" => "ALLYEAR", "PYR_S" => "ALLYEAR",
    "FIL" => "ALLYEAR", "OBJ_YES" => "R ALLYEAR P", "NCAP_YES" => "R ALLYEAR P", "RTP" => "R ALLYEAR P", "RTP_CPTYR" => "R ALLYEAR ALLYEAR P",
    "PRC_RCAP" => "R P", "OBJ_ICUR" => "R ALLYEAR P CUR", "OBJ_FCUR" => "R ALLYEAR P CUR", "SYSINV" => "SYSUC", "RDCUR" => "R CUR",
    "YKK" => "ALLYEAR ALLYEAR ALLYEAR", "OBJ_SUMII" => "R ALLYEAR P AGE ALLYEAR AGE", "VNT" => "ALLYEAR ALLYEAR", "YK" => "ALLYEAR ALLYEAR",
    "INVSPRED" => "ALLYEAR AGE ALLYEAR ALLYEAR", "OBJ_SUMSI" => "R ALLYEAR P ALLYEAR", "OBJ_SUMIII" => "R ALLYEAR P ALLYEAR YEAR ALLYEAR",
    "OBJ_SUMIVS" => "R ALLYEAR P ALLYEAR ALLYEAR", "YKAGE" => "ALLYEAR ALLYEAR AGE", "OBJ_SUMIV" => "ALLYEAR R ALLYEAR P AGE AGE",
    "INVSTEP" => "ALLYEAR AGE ALLYEAR AGE", "OPYEAR" => "AGE LIFE", "RTP_SHAPE" => "R ALLYEAR P J J J", "SW_TSW" => "ALLSOW ALLYEAR ALLSOW",
    "SOW" => "ALLSOW"]
"Every parameter and scalar, with its domain."
const PARS = ["COEF_CAP" => "R ALLYEAR LL P", "RPT_OPT" => "ITEM J", "RTP_CAPVL" => "R YEAR P", "PAR_OBJCAP" => "R ALLYEAR P CUR", "COEF_CPT" => "R ALLYEAR T P",
    "OBJ_PVT" => "R YEAR CUR", "RTP_OBJ" => "J R ALLYEAR P CUR", "RTP_NPV" => "J R ALLYEAR P CUR", "SYSONE" => "SYSUC", "SYSPLIT" => "SYSUC",
    "COEF_CRF" => "R ALLYEAR P CUR", "PASTSUM" => "R ALLYEAR P", "OBJ_SIC" => "R T P ALLSOW", "COEF_RVPT" => "R ALLYEAR P T", "PRC_RESID" => "R ALLYEAR P",
    "OBJ_CRF" => "R ALLYEAR P CUR", "OBJ_DIVI" => "R ALLYEAR P", "M" => "ALLYEAR", "YEARVAL" => "ALLYEAR", "CSTVPJ" => "R LL P J SYSUC YEAR",
    "CSTVNT" => "J R LL YEAR P SYSUC", "OB_ICOST" => "R P CUR ALLYEAR", "OB_ITAX" => "R P CUR ALLYEAR", "OB_ISUB" => "R P CUR ALLYEAR", "FIL2" => "ALLYEAR",
    "MY_FIL2" => "ALLYEAR", "NCAP_PASTI" => "R ALLYEAR P", "RTFORC" => "R LL LL P", "OB_DCC" => "R P CUR ALLYEAR", "OB_DLC" => "R P CUR ALLYEAR",
    "OBJ_DIVIII" => "R ALLYEAR P", "NCAP_ELIFE" => "R ALLYEAR P", "OBJ_DISC" => "R ALLYEAR CUR", "COR_SALVD" => "R ALLYEAR P CUR",
    "RTP_CPX" => "R ALLYEAR P LL", "NCAP_CPX" => "R ALLYEAR P", "OBJ_DIVIV" => "R ALLYEAR P", "B" => "ALLYEAR", "NCAP_ILED" => "R ALLYEAR P",
    "OB_FOM" => "R P CUR ALLYEAR", "OB_FTX" => "R P CUR ALLYEAR", "OB_FSB" => "R P CUR ALLYEAR", "SHAPE" => "J AGE", "MULTI" => "J ALLYEAR",
    "CNT" => "", "ACL" => "", "F" => "", "Z" => "", "MY_F" => ""]
"The annual costs, without and with the include's first index."
const COSTS = ["CST_INVC" => "R ALLYEAR T P SYSUC", "CST_INVX" => "R ALLYEAR T P SYSUC", "CST_DECC" => "R ALLYEAR T P", "CST_FIXC" => "R ALLYEAR T P",
               "CST_FIXX" => "R ALLYEAR T P"]
const ALLPARS = [PARS; COSTS; ["S" * n => "ALLSOW " * d for (n, d) in COSTS]]
"What L15-121 write, besides the costs."
const WORK = ["OBJ_YES", "NCAP_YES", "OBJ_SUMSI", "FIL", "YKK", "YKAGE", "COEF_CAP", "PAR_OBJCAP", "RTP_OBJ", "RTP_NPV", "PASTSUM", "COEF_RVPT", "SYSPLIT",
              "CSTVPJ", "CSTVNT", "FIL2", "MY_FIL2", "CNT", "F", "Z", "MY_F"]
isaset(n) = any(p -> p.first == n, SETS)

"The report state of the symbols `sp` (name => members, or name => entries; 0.0 is EPS); a symbol not named is empty."
function state(sp)
    infos = Dict{String,Ref.SymbolInfo}()
    records = Dict{String,Any}()
    order, uels = String[], String[]
    function add!(name, dom, x, kind)
        N = length(dom)
        tup(k) = k isa Tuple ? NTuple{N,String}(k) : (String(k),)
        if kind === :set
            ks, vals = NTuple{N,String}[tup(k) for k in x], Float64[]
        else
            ks = NTuple{N,String}[tup(k) for (k, _) in x]
            vals = Float64[v == 0.0 ? -0.0 : v for (_, v) in x]
        end
        foreach(k -> foreach(l -> l in uels || push!(uels, l), k), ks)
        o = sortperm([map(l -> findfirst(==(l), uels), k) for k in ks])       # GAMS's record order
        ks = ks[o]
        n = length(ks)
        col(v) = fill(v, n)
        if kind === :set
            info = Ref.SymbolInfo(name, :set, "", N, dom, "", n, nothing, nothing)
            records[name] = Ref.SymbolRecords{N}(info, ks, Dict{String,Vector{Float64}}(), Dict{String,Vector{Ref.SpecialValue}}(), String[])
        else
            v = vals[o]
            sv = Ref.SpecialValue[y == 0.0 ? Ref.SV_EPS : Ref.SV_NONE for y in v]
            none = col(Ref.SV_NONE)
            if kind === :parameter
                info = Ref.SymbolInfo(name, :parameter, "", N, dom, "", n, nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict("value" => v), Dict("value" => sv), String[])
            else
                info = Ref.SymbolInfo(name, :variable, "positive", N, dom, "", n, nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict("level" => v, "marginal" => col(0.0), "lower" => col(0.0), "upper" => col(Inf), "scale" => col(1.0)),
                    Dict("level" => sv, "marginal" => none, "lower" => none, "upper" => none, "scale" => none), String[])
            end
        end
        infos[name] = records[name].info
        push!(order, name)
    end
    for (n, ls) in LABELS
        add!(n, ["*"], ls, :set)
    end
    for (n, d) in SETS
        add!(n, String.(split(d)), get(sp, n, ()), :set)
    end
    for (n, d) in ALLPARS
        add!(n, String.(split(d)), get(sp, n, Rec()), :parameter)
    end
    add!("VAR_SCAP", ["R", "ALLYEAR", "LL", "P"], get(sp, "VAR_SCAP", Rec()), :variable)
    for (a, n) in ALIASES
        infos[a] = Ref.SymbolInfo(a, :alias, "", 1, ["*"], "", 0, nothing, n)
        push!(order, a)
    end
    rank, from, _ = TIMES.gams_label_rank(String[], uels, (records[k] for k in order if haskey(records, k)))
    return TIMES.ReportState("hand-made", uels, rank, length(rank) - length(from), from, "test", infos, order, records,
                             Set{String}(), Dict{String,Any}(), Dict{String,String}(), 1.0, 1.0)
end

"What the state holds of symbol `n`: its entries (0.0 is EPS), or its members with 1.0."
entries(st, n) = isaset(n) ? Rec(k => 1.0 for k in TIMES.rpt_set(st, n).keys) : Rec(k => v for (k, v) in TIMES.rpt_param(st, n).values)

"""
The hand-made case. Milestone years 2005, 2010 and 2020; past years 2000 and 2004 (2004 is PYR_S, the vintage
of the residual capacities). In region R1:
- P1: new capacity 2 in 2010, paid in two halves (2008, 2009), and capacity 4 in 2020 for which the objective
  has no member of OBJ_SUMII. Investment cost, tax and subsidy, a hurdle rate; decommissioning and surveillance
  costs; fixed cost, tax and subsidy with a shape;
- P2: capacity 8 of 2000 and residual capacity 16 of 2004 (PRC_RESID('0')), falling over time;
- P3: capacity 4 of 2005 that is retired early (PRC_RCAP), all of it in 2020; vintage 2010 is in OBJ_YES only.
"""
function base()
    V, T, K = ["2000", "2004", "2005", "2010", "2020"], ["2005", "2010", "2020"], string.(2000:2032)
    r1(d) = Rec(("R1", k...) => v for (k, v) in d)
    years(p, cur, v, ys=K) = [("R1", p, cur, y) => v for y in ys]
    cpt = Rec(("R1", "2010", "2010", "P1") => 0.5, ("R1", "2010", "2020", "P1") => 0.75, ("R1", "2020", "2020", "P1") => 0.5,
        ("R1", "2000", "2005", "P2") => 1.0, ("R1", "2000", "2010", "P2") => 0.5,
        ("R1", "2004", "2005", "P2") => 1.0, ("R1", "2004", "2010", "P2") => 0.5, ("R1", "2004", "2020", "P2") => 0.25,
        ("R1", "2005", "2005", "P3") => 1.0, ("R1", "2005", "2010", "P3") => 1.0, ("R1", "2005", "2020", "P3") => 0.5, ("R1", "2010", "2010", "P3") => 0.5)
    vint = [("R1", "2010", "P1"), ("R1", "2020", "P1"), ("R1", "2000", "P2"), ("R1", "2004", "P2"), ("R1", "2005", "P3"), ("R1", "2010", "P3")]
    eur(ks) = [(k..., "EUR") for k in ks]
    every(ks, v) = Rec(k => v for k in ks)
    return Dict{String,Any}(
        "MODLYEAR" => V, "MILESTONYR" => T, "EACHYEAR" => K, "K_EOH" => K, "Y" => K, "PYR_S" => ["2004"],
        "RTP" => vint, "NCAP_YES" => vint[1:5], "OBJ_YES" => vint[6:6], "RTP_CPTYR" => collect(keys(cpt)), "COEF_CPT" => cpt,
        "OBJ_ICUR" => eur(vint), "OBJ_FCUR" => eur(vint), "RDCUR" => [("R1", "EUR")], "SYSINV" => ["INV", "INV+"], "SYSONE" => Rec("INV" => 1.0),
        "VNT" => [(v, t) for v in V for t in T if v <= t], "YK" => [(a, b) for a in K for b in K if a >= b],
        "RTP_CAPVL" => Rec(vint .=> [2.0, 4.0, 8.0, 16.0, 4.0, 2.0]), "NCAP_PASTI" => Rec(vint[3] => 8.0, vint[4] => 16.0),
        "PRC_RESID" => Rec(("R1", "0", "P2") => 16.0, ("R1", "2005", "P3") => 1.0), "NCAP_ELIFE" => every(vint, 10.0),
        "M" => Rec("2000" => 2000, "2004" => 2004, "2005" => 2005, "2010" => 2010, "2020" => 2020),
        "B" => Rec("2000" => 2000, "2004" => 2004, "2005" => 2005, "2010" => 2008, "2020" => 2016),
        "YEARVAL" => Rec(y => parse(Float64, y) for y in YEARS if y != "0"),
        # investment
        "OBJ_CRF" => every(eur(vint), 0.25), "OBJ_DIVI" => every(vint, 2.0), "COEF_CRF" => Rec((vint[1]..., "EUR") => 0.25, (vint[4]..., "EUR") => 0.5),
        "OBJ_SUMII" => [(vint[1]..., "10", "2008", "2"), (vint[1]..., "10", "2009", "3"), (vint[3]..., "20", "2000", "1"), (vint[5]..., "10", "2005", "1")],
        "INVSPRED" => [("2008", "2", "2008", "2008"), ("2008", "2", "2009", "2009"), ("2009", "3", "2011", "2010"), ("2000", "1", "2000", "2000"), ("2005", "1", "2005", "2005")],
        "OB_ICOST" => Rec([years("P1", "EUR", 4.0); years("P2", "EUR", 1.0); years("P3", "EUR", 2.0); [("R1", "P1", "EUR", "2009") => 6.0]]),
        "OB_ITAX" => Rec([years("P1", "EUR", 2.0); years("P2", "EUR", 0.5)]), "OB_ISUB" => Rec(years("P1", "EUR", 1.0)),
        "RTFORC" => Rec(("R1", "2004", "2010", "P2") => 1.0),
        "OBJ_PVT" => Rec(("R1", "2005", "EUR") => 2.0, ("R1", "2010", "EUR") => 1.0, ("R1", "2020", "EUR") => 0.5),
        "RTP_OBJ" => Rec([[("1", k...) => 7.0 for k in eur(vint[1:5])]; [("2", eur(vint)[1]...) => 3.5]]),
        "RTP_NPV" => Rec([[("1", k...) => 14.0 for k in eur(vint[1:5])]; [("2", eur(vint)[1]...) => 1.75]]),
        # decommissioning of P1's vintage 2010 from 2018 on, over 10 years, with a surveillance cost
        "OBJ_SUMIII" => [(vint[1]..., "2018", "2018", "2018"), (vint[1]..., "2018", "2019", "2019")], "OBJ_SUMIVS" => [(vint[1]..., "2018", "2020")],
        "OB_DCC" => Rec(years("P1", "EUR", 8.0)), "OB_DLC" => Rec(years("P1", "EUR", 2.0)), "OBJ_DIVIII" => every(vint, 0.5), "COR_SALVD" => every(eur(vint), 0.5),
        "OBJ_DISC" => Rec([[("R1", y, "EUR") => 1.0 for y in K]; [("R1", "2018", "EUR") => 0.5, ("R1", "2020", "EUR") => 0.25]]),
        # fixed costs
        "OBJ_DIVIV" => every(vint[1:2], 4.0),
        "OBJ_SUMIV" => [("2008", vint[1]..., "2", "10"), ("2016", vint[2]..., "1", "10"), ("2000", vint[3]..., "1", "20"), ("2005", vint[5]..., "1", "20"), ("2008", vint[6]..., "1", "20")],
        "INVSTEP" => [("2008", "2", "2008", "2"), ("2008", "2", "2009", "2"), ("2008", "1", "2008", "1"), ("2016", "1", "2016", "1"), ("2000", "1", "2000", "1"), ("2005", "1", "2005", "1")],
        "OPYEAR" => [(string(l), string(a)) for l in 1:30 for a in 1:l],
        "OB_FOM" => Rec([years("P1", "EUR", 4.0); years("P2", "EUR", 1.0); years("P3", "EUR", 2.0); [("R1", "P1", "EUR", "2009") => 8.0]]),
        "OB_FTX" => Rec([years("P1", "EUR", 1.0); years("P2", "EUR", 0.5)]), "OB_FSB" => Rec(years("P1", "EUR", 0.5)),
        "RTP_SHAPE" => [(vint[1]..., "1", "1", "2"), (vint[1]..., "2", "2", "2"), (vint[1]..., "3", "3", "2"), (vint[4]..., "1", "1", "2"), (vint[4]..., "2", "1", "3")],
        "SHAPE" => Rec([[("1", string(a)) => 1.0 + a / 8 for a in 1:30]; [("2", string(a)) => 2.0 for a in 1:30]; [("3", string(a)) => a / 2 for a in 1:30]]),
        "MULTI" => Rec(("2", "2005") => 1.0, ("2", "2010") => 1.5, ("2", "2020") => 2.0, ("3", "2005") => 1.0, ("3", "2010") => 2.0, ("3", "2020") => 3.0),
        # early retirement
        "PRC_RCAP" => [("R1", "P3")], "VAR_SCAP" => Rec(("R1", "2005", "2010", "P3") => 1.0, ("R1", "2005", "2020", "P3") => 4.0),
        # a stochastic run
        "SW_TSW" => [("1", "2010", "1"), ("2", "2010", "2"), ("3", "2010", "3"), ("1", "2005", "1"), ("2", "2005", "1")],
        "OBJ_SIC" => Rec(("R1", "2010", "P1", "1") => 0.5, ("R1", "2010", "P1", "2") => 0.25, ("R1", "2010", "P1", "3") => 4.0, ("R1", "2005", "P3", "1") => 0.125))
end

# changes of a case: each takes the case and gives it back
put(n, ps...) = b -> (b[n] = merge(b[n], Rec(ps...)); b)                          # entries set
cut(n, ks...) = b -> (b[n] = isaset(n) ? filter(k -> !(k in ks), b[n]) : filter(p -> !(p.first in ks), b[n]); b)
add(n, ks...) = b -> (b[n] = [get(b, n, []); collect(ks)]; b)                       # members added
give(n, x) = b -> (b[n] = x; b)                                                   # the whole symbol
with(changes...) = foldl((b, f) -> f(b), changes; init=base())
end # module
const CA = CostAnnHelpers

const CA1 = ("R1", "2010", "P1")
const CA2 = ("R1", "2020", "P1")
const CA3 = ("R1", "2000", "P2")
const CA4 = ("R1", "2004", "P2")
const CA5 = ("R1", "2005", "P3")
const CA6 = ("R1", "2010", "P3")
const CA_E, CA_U = "EUR", "USD"
const CA_ALL = string.(2000:2032)
ca_all(p, cur, v) = [("R1", p, cur, y) => v for y in CA_ALL]
# the second currency, after EUR: costs of P1 in USD
const CA_USD = [CA.add("RDCUR", ("R1", CA_U)), CA.put("OBJ_CRF", (CA1..., CA_U) => 0.5), CA.put("OBJ_DISC", (("R1", y, CA_U) => 1.0 for y in CA_ALL)...),
                CA.put("COR_SALVD", (CA1..., CA_U) => 1.0), CA.put("OBJ_PVT", ("R1", "2010", CA_U) => 4.0)]
const CA_CNT = CA.give("RPT_OPT", CA.Rec(("OBJ", "2") => 1.0))
const CA_LEV = [CA_CNT, CA.give("ACL", CA.Rec(() => 2005.0))]
# what the residual vintage 2004 of P2 would have if it were an ordinary one
const CA_MEM4 = [CA.add("OBJ_SUMII", (CA4..., "10", "2004", "1")), CA.add("INVSPRED", ("2004", "1", "2004", "2004")), CA.add("OBJ_SUMIV", ("2004", CA4..., "1", "20")),
                 CA.add("INVSTEP", ("2004", "1", "2004", "1"))]
# years that are not model or milestone years, in the symbols whose domain is ALLYEAR
const CA_STRAY = [CA.add("RTP_CPTYR", ("R1", "2007", "2010", "P1"), ("R1", "2005", "2011", "P3")), CA.put("COEF_CPT", ("R1", "2007", "2010", "P1") => 1.0),
                  CA.put("VAR_SCAP", ("R1", "2005", "2011", "P3") => 1.0),
                  CA.add("NCAP_YES", ("R1", "2007", "P1")), CA.put("RTP_CAPVL", ("R1", "2007", "P1") => 2.0), CA.add("OBJ_ICUR", ("R1", "2007", "P1", CA_E)),
                  CA.add("OBJ_FCUR", ("R1", "2007", "P1", CA_E)), CA.put("RTP_OBJ", ("1", "R1", "2007", "P1", CA_E) => 5.0), CA.put("OBJ_PVT", ("R1", "2011", CA_E) => 1.0),
                  CA.add("VNT", ("2010", "2019"), ("2010", "2011"), ("2007", "2010"))]
ca_clear(n) = CA.give(n, CA.isaset(n) ? [] : CA.Rec())
"The rows: a name, the changes to the hand-made case, and the arguments where they are not the default."
const CA_ROWS = [
    ("default", [], (;)),
    ("CNT", [CA_CNT], (;)),
    ("LEV", CA_LEV, (;)),
    ("STAGES", [], (; stages=true, sow=["1", "2"])),
    ("SOW index", [], (; prefix="S", index2="1")),
    ("SOW index, CNT", [CA_CNT], (; prefix="S", index2="1")),
    ("SOW index, LEV", CA_LEV, (; prefix="S", index2="1")),
    # L16: ROUND, a half away from zero; EPS and 0.4 are 0
    ("L16: 0.5", [CA.give("RPT_OPT", CA.Rec(("OBJ", "2") => 0.5))], (;)),
    ("L16: -0.5", [CA.give("RPT_OPT", CA.Rec(("OBJ", "2") => -0.5))], (;)),
    ("L16: 0.4", [CA.give("RPT_OPT", CA.Rec(("OBJ", "2") => 0.4, ("OBJ", "1") => 1.0))], (;)),
    ("L26, L90: ACL without CNT", [CA_LEV[2]], (;)),
    # what is left in the symbols on entry
    ("left on entry", [CA.give("FIL", ["2005", "2008"]), CA.give("FIL2", CA.Rec("2010" => 9.0, "2008" => 9.0)), CA.give("MY_FIL2", CA.Rec("2010" => 9.0, "2008" => 9.0)),
        CA.give("COEF_CAP", CA.Rec(("R1", "2010", "2010", "P1") => 0.5)), CA.give("PASTSUM", CA.Rec(CA1 => 3.0)), CA.give("YKK", [("2005", "2005", "2005")]),
        CA.give("OBJ_SUMSI", [("R1", "2005", "P3", "2010")]), CA.give("COEF_RVPT", CA.Rec(("R1", "2020", "P3", "2020") => 1.0)),
        CA.give("CSTVPJ", CA.Rec(("R1", "2005", "P1", "1", "INV", "2005") => 5.0, ("R1", "2005", "P1", "2", "INV", "2010") => 6.0, ("R1", "2005", "P1", "1", "FIX", "2010") => 7.0,
                          ("R1", "2008", "P1", "1", "INV", "2010") => 8.0, ("R1", "2010", "P1", "1", "INV", "2011") => 8.0)),
        CA.give("CSTVNT", CA.Rec(("1", "R1", "2005", "2005", "P2", "INV") => 5.0)),
        CA.give("CST_INVC", CA.Rec(("R1", "2010", "2020", "P1", "INV") => 5.0, ("R1", "2010", "2010", "P1", "INV") => 5.0, ("R1", "2004", "2020", "P2", "FIX") => 5.0)),
        CA.give("CST_INVX", CA.Rec(("R1", "2005", "2010", "P3", "INV") => 5.0)), CA.give("CST_DECC", CA.Rec(("R1", "2010", "2010", "P1") => 5.0, ("R1", "2005", "2005", "P3") => 5.0)),
        CA.give("CST_FIXC", CA.Rec(("R1", "2010", "2010", "P3") => 5.0, ("R1", "2010", "2020", "P1") => 5.0)), CA.give("CST_FIXX", CA.Rec(("R1", "2005", "2010", "P3") => 5.0))], (;)),
    ("left on entry, CNT", [CA_CNT, CA.give("PAR_OBJCAP", CA.Rec((CA1..., CA_E) => 9.0, (CA6..., CA_E) => 9.0)), CA.put("RTP_OBJ", ("1", CA6..., CA_E) => 5.0, ("3", CA1..., CA_E) => 3.0),
        CA.give("CSTVPJ", CA.Rec(("R1", "2005", "P1", "1", "FIX", "2010") => 7.0, ("R1", "2005", "P1", "1", "INV", "2020") => 4.0,
                          ("R1", "2008", "P1", "1", "FIX", "2010") => 8.0, ("R1", "2010", "P1", "1", "FIX", "2011") => 8.0, ("R1", "2005", "P1", "2", "INV", "2020") => 4.0)), CA.give("CSTVNT", CA.Rec(("1", "R1", "2005", "2005", "P2", "INV") => 5.0, ("2", "R1", "2005", "2010", "P2", "INV+") => 6.0)),
        CA.give("CST_INVC", CA.Rec(("R1", "2010", "2010", "P3", "INV") => 5.0, ("R1", "2020", "2020", "P1", "INV+") => 5.0))], (;)),
    ("left on entry, LEV", [CA_LEV..., CA.give("FIL2", CA.Rec("2010" => 9.0)), CA.give("MY_FIL2", CA.Rec("2010" => 9.0)), CA.put("RTP_NPV", ("1", CA6..., CA_E) => 5.0),
        CA.give("CST_FIXC", CA.Rec(("R1", "2010", "2010", "P3") => 5.0, ("R1", "2020", "2020", "P1") => 5.0)), CA.cut("OBJ_FCUR", (CA2..., CA_E))], (;)),
    # L17: the retired share, only for NCAP_YES, PRC_RCAP and RTP_CPTYR
    ("V and T: other years", CA_STRAY, (;)),
    ("V and T: other years, CNT", [CA_CNT, CA_STRAY...], (;)),
    ("V and T: other years, LEV", [CA_LEV..., CA_STRAY...], (;)),
    ("L17: not in NCAP_YES", [CA.put("VAR_SCAP", ("R1", "2010", "2010", "P3") => 1.0)], (;)),
    ("L17: not in PRC_RCAP", [CA.put("VAR_SCAP", ("R1", "2010", "2010", "P1") => 1.0)], (;)),
    ("L17: not in RTP_CPTYR", [CA.cut("RTP_CPTYR", ("R1", "2005", "2010", "P3"))], (;)),
    ("L17: nothing retired; L116 with PRC_RCAP", [ca_clear("VAR_SCAP")], (;)),
    ("L116: PRC_RCAP empty", [ca_clear("PRC_RCAP")], (;)),
    # L20-30
    ("L20: not in OBJ_ICUR", [CA_CNT, CA.cut("OBJ_ICUR", (CA1..., CA_E))], (;)),
    ("L20: not in RTP_CPTYR", [CA_CNT, CA.cut("RTP_CPTYR", ("R1", "2010", "2020", "P1"))], (;)),
    ("L23: not in RDCUR", [CA_CNT, ca_clear("RDCUR")], (;)),
    ("L20-25: two currencies", [CA_CNT, CA_USD..., CA.add("OBJ_ICUR", (CA1..., CA_U)), CA.put("RTP_OBJ", ("1", CA1..., CA_U) => 8.0, ("2", CA1..., CA_U) => 4.0)], (;)),
    ("L22: SYSINV without INV+", [CA_CNT, CA.give("SYSINV", ["INV"])], (;)),
    ("L27: not in OBJ_FCUR", [CA_LEV..., CA.cut("OBJ_FCUR", (CA5..., CA_E))], (;)),
    ("L27-30: two currencies", [CA_LEV..., CA_USD..., CA.add("OBJ_FCUR", (CA1..., CA_U)), CA.put("RTP_NPV", ("1", CA1..., CA_U) => 8.0, ("2", CA1..., CA_U) => 4.0)], (;)),
    ("L27, L29: not in RTP_CPTYR", [CA_LEV..., CA.cut("RTP_CPTYR", ("R1", "2010", "2020", "P1"))], (;)),
    # L39: SOW, a period without a member of SW_TSW
    ("L39: SOW 3 only", [], (; stages=true, sow=["3"])),
    ("L39: SOW empty", [CA.give("PASTSUM", CA.Rec(CA1 => 3.0, CA3 => 1.0))], (; stages=true, sow=String[])),
    # L42: the residuals
    ("L42, L59, L110: no residual", [CA.cut("PRC_RESID", ("R1", "0", "P2"))], (;)),
    ("L42: PYR_S empty", [ca_clear("PYR_S")], (;)),
    ("L42, L91: PYR_S empty, CNT", [CA_CNT, ca_clear("PYR_S")], (;)),
    ("L42: a residual with members", CA_MEM4, (;)),
    ("L42: no residual, with members", [CA_MEM4..., CA.cut("PRC_RESID", ("R1", "0", "P2")), CA.put("PRC_RESID", ("R1", "2005", "P2") => 1.0)], (;)),
    ("L91: a residual with members, CNT", [CA_CNT, CA_MEM4...], (;)),
    # L44-52
    ("L45: hurdle share above 1", [CA.put("COEF_CRF", (CA1..., CA_E) => 1.5)], (;)),
    ("L47: M not below the end of life", [CA.put("M", "2020" => 2022.0)], (;)),
    ("L47: M below the end of life", [CA.put("M", "2020" => 2021.75)], (;)),
    ("L47: K_EOH", [CA.cut("K_EOH", "2008")], (;)),
    ("L47: VNT", [CA.cut("VNT", ("2010", "2010"))], (;)),
    ("L47: the last member's FIL", [CA.put("YEARVAL", "2009" => 1990.0)], (;)),
    ("L47: FIL of the entry before", [CA.cut("OBJ_SUMII", (CA5..., "10", "2005", "1")), CA.give("CSTVPJ", CA.Rec(("R1", "2020", "P1", "1", "INV", "2010") => 3.0, ("R1", "2020", "P1", "1", "INV", "2005") => 3.0))], (;)),
    ("L48: YK", [CA.cut("YK", ("2010", "2008"))], (;)),
    ("L48: K", [CA.cut("EACHYEAR", "2010")], (;)),
    ("L48: ORD(YEAR) at the end of life", [CA.give("OBJ_SUMII", [(CA1..., "2", "2008", "2")]), CA.put("M", "2010" => 2000.0)], (;)),
    ("L48: one year twice", [CA.add("OBJ_SUMII", (CA1..., "12", "2008", "2"))], (;)),
    ("L48: two years with one K", [CA.add("INVSPRED", ("2008", "2", "2010", "2009"))], (;)),
    ("L49: two currencies", [CA_USD..., CA.add("OBJ_ICUR", (CA1..., CA_U)), CA.put("OB_ICOST", ca_all("P1", CA_U, 1.0)...)], (;)),
    ("L49: a later currency with no cost", [CA_USD..., CA.add("OBJ_ICUR", (CA1..., CA_U))], (;)),
    ("L50: tax only in a later year", [CA.cut("OB_ITAX", ("R1", "P1", CA_E, "2010")), CA.cut("OB_ISUB", ("R1", "P1", CA_E, "2010"))], (;)),
    ("L50: subsidy only", [CA.cut("OB_ITAX", ("R1", "P1", CA_E, "2010"))], (;)),
    ("L49: EPS cost", [CA.put("OB_ICOST", (("R1", "P3", CA_E, y) => 0.0 for y in CA_ALL)...)], (;)),
    ("L44: not in OBJ_ICUR", [CA.cut("OBJ_ICUR", (CA1..., CA_E), (CA4..., CA_E))], (;)),
    # L59-62
    ("L60: RTFORC, a remainder of 0", [CA.put("RTFORC", ("R1", "2004", "2020", "P2") => 4.0)], (;)),
    ("L60, L111: NCAP_PASTI other than RTP_CAPVL", [CA.put("NCAP_PASTI", CA4 => 12.0)], (;)),
    ("L61: RTP_CPTYR", [CA.cut("RTP_CPTYR", ("R1", "2004", "2010", "P2"))], (;)),
    ("L61: two currencies", [CA_USD..., CA.add("OBJ_ICUR", (CA4..., CA_U)), CA.put("OBJ_CRF", (CA4..., CA_U) => 1.0), CA.put("OB_ICOST", ("R1", "P2", CA_U, "2004") => 2.0)], (;)),
    ("L62: a subsidy", [CA.put("OB_ISUB", ("R1", "P2", CA_E, "2004") => 0.25)], (;)),
    # L78-85
    ("L84: OBJ_DLAGC of the year LL", [CA.put("OB_DLC", ("R1", "P1", CA_E, "2018") => 4.0)], (;)),
    ("L80: no cost in the vintage year", [CA.cut("OB_DCC", ("R1", "P1", CA_E, "2010"))], (;)),
    ("L81: ELIFE of 2.5 is 3 years", [CA.put("NCAP_ELIFE", CA1 => 2.5)], (;)),
    ("L81: ELIFE of 2.25 is 2 years", [CA.put("NCAP_ELIFE", CA1 => 2.25)], (;)),
    ("L82: YK", [CA.cut("YK", ("2020", "2018"))], (;)),
    ("L82: VNT", [CA.cut("VNT", ("2010", "2020"))], (;)),
    ("L83: K", [CA.cut("EACHYEAR", "2019")], (;)),
    ("L83: Y", [CA.cut("Y", "2019")], (;)),
    ("L84: Y", [CA.cut("Y", "2020")], (;)),
    ("L84: K(LL)", [CA.cut("EACHYEAR", "2018")], (;)),
    ("L82: two years", [CA.add("OBJ_SUMIII", (CA1..., "2015", "2015", "2016"))], (;)),
    ("L82: two currencies", [CA_USD..., CA.add("OBJ_ICUR", (CA1..., CA_U)), CA.put("OB_DCC", ca_all("P1", CA_U, 1.0)...)], (;)),
    # L90-98
    ("L91: OBJ_YES", [CA_CNT, ca_clear("OBJ_YES")], (;)),
    ("L92: NCAP_CPX", [CA.give("NCAP_CPX", CA.Rec(CA1 => 1.0)), CA.give("RTP_CPX", CA.Rec(("R1", "2010", "P1", "2010") => 0.5, ("R1", "2005", "P3", "2010") => 0.5, ("R1", "2010", "P1", "2020") => -1.0))], (;)),
    ("L92: OBJ_DIVIV below 1", [CA.put("OBJ_DIVIV", CA1 => 0.5)], (;)),
    ("L92: RTP", [CA.cut("RTP", CA1)], (;)),
    ("L92: EPS in COEF_CPT", [CA.put("COEF_CPT", ("R1", "2010", "2020", "P1") => 0.0, ("R1", "2004", "2020", "P2") => 0.0)], (;)),
    ("L93: not in OBJ_FCUR", [CA.cut("OBJ_FCUR", (CA1..., CA_E), (CA4..., CA_E))], (;)),
    ("L96: NCAP_ILED", [CA_CNT, CA.give("NCAP_ILED", CA.Rec(CA1 => 4.0))], (;)),
    ("L96: NCAP_ILED of 3.5", [CA_CNT, CA.give("NCAP_ILED", CA.Rec(CA1 => 3.5))], (;)),
    ("L97: a lead of a half, NCAP_ILED of 0.5", [CA_CNT, CA.give("NCAP_ILED", CA.Rec(CA1 => 0.5))], (;)),
    ("L96: NCAP_ILED of -2.5", [CA_CNT, CA.give("NCAP_ILED", CA.Rec(CA1 => -2.5))], (;)),
    ("L96: NCAP_ILED without CNT", [CA.give("NCAP_ILED", CA.Rec(CA1 => 4.0))], (;)),
    ("L95: K_EOH", [CA.cut("K_EOH", "2005")], (;)),
    ("L95: two members", [CA.add("OBJ_SUMIV", ("2009", CA1..., "1", "13")), CA.add("INVSTEP", ("2009", "1", "2009", "1"), ("2009", "1", "2010", "1"))], (;)),
    ("L95: two members, CNT", [CA_CNT, CA.add("OBJ_SUMIV", ("2009", CA1..., "1", "13")), CA.add("INVSTEP", ("2009", "1", "2009", "1"), ("2009", "1", "2010", "1"))], (;)),
    ("L97: INVSTEP with another step", [CA.add("INVSTEP", ("2008", "2", "2010", "1"))], (;)),
    ("L97: OPYEAR", [CA.cut("OPYEAR", ("10", "2"))], (;)),
    ("L97: the last age", [CA.give("OBJ_SUMIV", [("2008", CA1..., "2", "30"), ("2000", CA3..., "1", "30")]), CA.give("OPYEAR", [(string(l), string(a)) for l in 1:30 for a in 1:30]), CA.give("INVSTEP", [("2008", "2", "2010", "2"), ("2008", "2", "2011", "2"), ("2000", "1", "1998", "1")])], (;)),
    ("L97: MY_FIL2 of EPS", [CA_CNT, CA.put("COEF_CPT", ("R1", "2010", "2010", "P1") => 0.0)], (;)),
    ("L97: MY_FIL2 of 0", [CA_CNT, CA.cut("COEF_CPT", ("R1", "2010", "2010", "P1"))], (;)),
    ("L100: K", [CA.cut("EACHYEAR", "2009")], (;)),
    ("L98, L100: K, CNT", [CA_CNT, CA.cut("EACHYEAR", "2009")], (;)),
    ("L99: two currencies", [CA_USD..., CA.add("OBJ_FCUR", (CA1..., CA_U)), CA.put("OB_FOM", ca_all("P1", CA_U, 1.0)...)], (;)),
    ("L101: tax only in a later year", [CA.cut("OB_FTX", ("R1", "P1", CA_E, "2010")), CA.cut("OB_FSB", ("R1", "P1", CA_E, "2010"))], (;)),
    ("L101: subsidy only", [CA.cut("OB_FTX", ("R1", "P1", CA_E, "2010"))], (;)),
    ("L100: two shapes", [CA.add("RTP_SHAPE", (CA1..., "1", "2", "3"))], (;)),
    ("L99: EPS cost", [CA.put("OB_FOM", (("R1", "P2", CA_E, y) => 0.0 for y in CA_ALL)...)], (;)),
    # L110-113
    ("L110: not in OBJ_FCUR", [CA.cut("OBJ_FCUR", (CA4..., CA_E))], (;)),
    ("L111: RTP_CPTYR", [CA.cut("RTP_CPTYR", ("R1", "2004", "2010", "P2"))], (;)),
    ("L111: two currencies", [CA_USD..., CA.add("OBJ_FCUR", (CA4..., CA_U)), CA.put("OB_FOM", ("R1", "P2", CA_U, "2004") => 2.0)], (;)),
    ("L112: a subsidy with a shape", [CA.put("OB_FSB", ("R1", "P2", CA_E, "2004") => 0.25), CA.add("RTP_SHAPE", (CA4..., "3", "1", "2"))], (;)),   # class '3' with another MULTI than class '2'
    ("L111: two shapes", [CA.add("RTP_SHAPE", (CA4..., "1", "2", "3"))], (;)),
    # L117-119
    ("L117-119: with CNT", [CA_CNT, CA.put("OB_FTX", ca_all("P3", CA_E, 1.0)...)], (;)),
    ("L119: taxes of P3", [CA.put("OB_FTX", ca_all("P3", CA_E, 1.0)...)], (;)),
]
"The divisions: a name, the changes, and whether GAMS logs an execution error."
const CA_DIV = [
    ("L17: RTP_CAPVL of 0", [CA.cut("RTP_CAPVL", CA5)], true),
    ("L17: RTP_CAPVL of EPS, nothing retired", [CA.put("RTP_CAPVL", CA5 => 0.0), ca_clear("VAR_SCAP")], true),
    ("L17: RTP_CAPVL of 0 outside NCAP_YES", [CA.cut("RTP_CAPVL", CA6), CA.put("VAR_SCAP", ("R1", "2010", "2010", "P3") => 1.0)], false),
    ("L17: RTP_CAPVL of 0 outside PRC_RCAP", [CA.cut("RTP_CAPVL", CA1), CA.put("VAR_SCAP", ("R1", "2010", "2010", "P1") => 1.0)], false),
    ("L21: PAR_OBJCAP of EPS", [CA_CNT, CA.put("COEF_CPT", ("R1", "2020", "2020", "P1") => 0.0)], true),
    ("L21: PAR_OBJCAP of 0", [CA_CNT, CA.cut("COEF_CPT", ("R1", "2020", "2020", "P1"))], false),
    ("L21: PAR_OBJCAP of EPS without RTP_OBJ", [CA_CNT, CA.put("COEF_CPT", ("R1", "2020", "2020", "P1") => 0.0), CA.cut("RTP_OBJ", ("1", CA2..., CA_E))], false),
    ("L28: PAR_OBJCAP of EPS", [CA_LEV..., CA.put("COEF_CPT", ("R1", "2020", "2020", "P1") => 0.0), CA.cut("RTP_OBJ", ("1", CA2..., CA_E))], true),
    ("L46: OBJ_DIVI of 0", [CA.cut("OBJ_DIVI", CA2)], true),
    ("L46: OBJ_DIVI of EPS, no investment", [CA.put("OBJ_DIVI", CA2 => 0.0), CA.cut("RTP_CAPVL", CA2)], true),
    ("L46: OBJ_DIVI of 0 outside NCAP_YES", [CA.cut("OBJ_DIVI", CA6, CA4)], false),
    ("L81: OBJ_DIVIII of 0", [CA.cut("OBJ_DIVIII", CA1)], true),
    ("L81: OBJ_DIVIII of 0 without a decommissioning cost", [CA.cut("OBJ_DIVIII", CA5, CA3)], false),
    ("L84: OBJ_DISC of 0", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E))], true),
    ("L84: OBJ_DISC of EPS, both sums 0", [CA.put("OBJ_DISC", ("R1", "2018", CA_E) => 0.0), CA.cut("EACHYEAR", "2018", "2019")], true),
    ("L84: OBJ_DISC of 0 outside YK", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E)), CA.cut("YK", ("2020", "2018"))], false),
    ("L84: OBJ_DISC of 0 after the last year", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E)), CA.put("NCAP_ELIFE", CA1 => 2.0)], false),
    ("L84: OBJ_DISC empty", [ca_clear("OBJ_DISC")], true),
    ("L84: OBJ_DISC of 0, COR_SALVD and OBJ_DLAGC empty", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E)), ca_clear("COR_SALVD"), ca_clear("OB_DLC")], true),
    ("L84: OBJ_DISC of 0, OBJ_SUMIVS and COR_SALVD empty", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E)), ca_clear("OBJ_SUMIVS"), ca_clear("COR_SALVD")], true),
    ("L84: OBJ_DISC of 0, no investment", [CA.cut("OBJ_DISC", ("R1", "2018", CA_E)), CA.cut("RTP_CAPVL", CA1)], true),
    ("L17: RTP_CAPVL of 0, VAR_SCAP empty", [CA.cut("RTP_CAPVL", CA5), ca_clear("VAR_SCAP")], true),
    ("L17: RTP_CAPVL empty", [ca_clear("RTP_CAPVL")], true),
]

# The results of GAMS: `row | symbol | entry=value ...`. Row "default" is in full, without the index R (always R1); the
# others give what differs from it: `none` an entry that is gone, `yes` a member of a set, EPS a stored zero, `()` a
# scalar. The work symbols are given for the rows that have any here; the other rows compare the costs only.
const CA_WANT = raw"""
default | CST_INVC | 2000.2005.P2.INV=1 2000.2010.P2.INV=1 2004.2005.P2.INV=2 2004.2005.P2.INV+=2 2004.2010.P2.INV=0.875 2004.2010.P2.INV+=0.875 2004.2020.P2.INV=0.5
default | CST_INVC | 2004.2020.P2.INV+=0.5 2005.2005.P3.INV=1 2005.2010.P3.INV=1 2010.2010.P1.INV=1.875 2010.2010.P1.INV+=0.625 2010.2020.P1.INV=0.75
default | CST_INVC | 2010.2020.P1.INV+=0.25
default | CST_INVX | 2000.2005.P2.INV=0.5 2000.2010.P2.INV=0.5 2004.2005.P2.INV=1 2004.2005.P2.INV+=1 2004.2010.P2.INV=0.4375 2004.2010.P2.INV+=0.4375
default | CST_INVX | 2004.2020.P2.INV=0.25 2004.2020.P2.INV+=0.25 2010.2010.P1.INV=0.375 2010.2010.P1.INV+=0.125 2010.2020.P1.INV=0.1875 2010.2020.P1.INV+=0.0625
default | CST_DECC | 2010.2020.P1=13
default | CST_FIXC | 2000.2005.P2=8 2000.2010.P2=8 2004.2005.P2=16 2004.2010.P2=12 2004.2020.P2=8 2005.2005.P3=8 2005.2010.P3=6 2005.2020.P3=EPS 2010.2010.P1=11.625
default | CST_FIXC | 2020.2020.P1=4
default | CST_FIXX | 2000.2005.P2=4 2000.2010.P2=4 2004.2005.P2=8 2004.2010.P2=8 2004.2020.P2=6 2010.2010.P1=2.0625 2020.2020.P1=0.5
default | OBJ_YES | 2000.P2=yes 2004.P2=yes 2005.P3=yes 2010.P1=yes 2010.P3=yes 2020.P1=yes
default | NCAP_YES | 2000.P2=yes 2004.P2=yes 2005.P3=yes 2010.P1=yes 2010.P3=yes 2020.P1=yes
default | OBJ_SUMSI | 2010.P1.2018=yes
default | FIL | 2004=yes
default | YKAGE | 2020.2016.5=yes
default | COEF_CAP | 2005.2010.P3=0.75 2005.2020.P3=EPS
default | RTP_OBJ | 1.2000.P2.EUR=7 1.2004.P2.EUR=7 1.2005.P3.EUR=7 1.2010.P1.EUR=7 1.2020.P1.EUR=7 2.2010.P1.EUR=3.5
default | RTP_NPV | 1.2000.P2.EUR=14 1.2004.P2.EUR=14 1.2005.P3.EUR=14 1.2010.P1.EUR=14 1.2020.P1.EUR=14 2.2010.P1.EUR=1.75
default | COEF_RVPT | 2000.P2.2005=1 2000.P2.2010=1 2004.P2.2005=1 2004.P2.2010=0.5 2004.P2.2020=0.25 2005.P3.2005=1 2005.P3.2010=1 2005.P3.2020=1 2010.P1.2010=0.25
default | COEF_RVPT | 2010.P1.2020=0.25 2010.P3.2010=0.5 2020.P1.2020=0.25
default | SYSPLIT | INV=1
default | CSTVNT | 1.2000.2005.P2.FIX=8 1.2000.2010.P2.FIX=8 1.2005.2005.P3.FIX=8 1.2005.2010.P3.FIX=8 1.2005.2020.P3.FIX=8 1.2010.2010.P1.FIX=11.625
default | CSTVNT | 1.2020.2020.P1.FIX=4 2.2000.2005.P2.FIX=4 2.2000.2010.P2.FIX=4 2.2010.2010.P1.FIX=2.0625 2.2020.2020.P1.FIX=0.5
default | FIL2 | 2020=1
default | MY_FIL2 | 2020=0.25
default | F | ()=4
default | Z | ()=9
default | MY_F | ()=2016
CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333 2004.2020.P2.INV+=0.3333333333333333
CNT | CST_INVC | 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1
CNT | CST_INVC | 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
CNT | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
CNT | CST_DECC | 2010.2020.P1=none
CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
CNT | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
CNT | SYSPLIT | INV=none
CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
CNT | CSTVNT | 2.2010.2020.P1.FIX=-1.125 2.2020.2020.P1.FIX=1
CNT | FIL2 | 2020=2
CNT | MY_FIL2 | 2020=0.5
CNT | CNT | ()=1
LEV | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
LEV | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333 2004.2020.P2.INV+=0.3333333333333333
LEV | CST_INVC | 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1
LEV | CST_INVC | 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
LEV | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
LEV | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
LEV | CST_DECC | 2010.2020.P1=none
LEV | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665 2004.2020.P2=1.3333333333333333
LEV | CST_FIXC | 2005.2005.P3=5.090909090909091 2005.2010.P3=3.8181818181818183 2005.2020.P3=none 2010.2010.P1=8 2010.2020.P1=12 2020.2020.P1=28
LEV | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=1 2010.2020.P1=1.5 2020.2020.P1=none
LEV | FIL | 2004=none
LEV | YKAGE | 2020.2016.5=none
LEV | COEF_CAP | 2005.2010.P3=none 2005.2020.P3=none
LEV | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=2.75 2010.P1.EUR=0.875 2020.P1.EUR=0.25
LEV | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
LEV | RTP_NPV | 1.2000.P2.EUR=5.6 1.2004.P2.EUR=5.333333333333333 1.2005.P3.EUR=5.090909090909091 1.2010.P1.EUR=16 1.2020.P1.EUR=56 2.2010.P1.EUR=2
LEV | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
LEV | SYSPLIT | INV=none
LEV | CSTVNT | 1.2000.2005.P2.FIX=none 1.2000.2010.P2.FIX=none 1.2005.2005.P3.FIX=none 1.2005.2010.P3.FIX=none 1.2005.2020.P3.FIX=none 1.2010.2010.P1.FIX=none
LEV | CSTVNT | 1.2020.2020.P1.FIX=none 2.2000.2005.P2.FIX=none 2.2000.2010.P2.FIX=none 2.2010.2010.P1.FIX=none 2.2020.2020.P1.FIX=none
LEV | FIL2 | 2020=none
LEV | MY_FIL2 | 2020=none
LEV | CNT | ()=1
LEV | F | ()=none
LEV | Z | ()=none
LEV | MY_F | ()=none
STAGES | CST_INVC | 2005.2005.P3.INV=1.25 2005.2010.P3.INV=1.25 2010.2010.P1.INV=3.28125 2010.2010.P1.INV+=1.09375 2010.2020.P1.INV=1.3125 2010.2020.P1.INV+=0.4375
STAGES | PASTSUM | 2005.P3=0.25 2010.P1=0.75
L16: 0.5 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L16: 0.5 | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L16: 0.5 | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537 2005.2020.P3.INV=1.0769230769230769
L16: 0.5 | CST_INVC | 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
L16: 0.5 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L16: 0.5 | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L16: 0.5 | CST_DECC | 2010.2020.P1=none
L16: 0.5 | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L16: 0.5 | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L16: -0.5 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L16: -0.5 | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L16: -0.5 | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L16: -0.5 | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
L16: -0.5 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L16: -0.5 | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L16: -0.5 | CST_DECC | 2010.2020.P1=none
L16: -0.5 | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L16: -0.5 | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L26, L90: ACL without CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=23.25 2020.2020.P1=8
L26, L90: ACL without CNT | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=4.125 2020.2020.P1=1
L26, L90: ACL without CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L26, L90: ACL without CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P1.FIX=23.25 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
L26, L90: ACL without CNT | CSTVNT | 2.2010.2010.P1.FIX=4.125 2.2020.2020.P1.FIX=1
L26, L90: ACL without CNT | FIL2 | 2020=2
L26, L90: ACL without CNT | MY_FIL2 | 2020=0.5
left on entry | CST_INVC | 2004.2020.P2.FIX=5 2005.2005.P1.INV=5
left on entry | CST_INVX | 2005.2010.P1.INV=6 2005.2010.P3.INV=5
left on entry | CST_DECC | 2005.2005.P3=5
left on entry | CST_FIXC | 2010.2010.P3=5 2010.2020.P1=5
left on entry | CST_FIXX | 2005.2010.P3=3.75
left on entry | PASTSUM | 2010.P1=3
left on entry, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
left on entry, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
left on entry, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P2.INV=5 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
left on entry, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2010.P3.INV=5 2010.2020.P1.INV=4.5
left on entry, CNT | CST_INVC | 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
left on entry, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
left on entry, CNT | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2005.2010.P2.INV+=6 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25
left on entry, CNT | CST_INVX | 2010.2020.P1.INV+=0.75
left on entry, CNT | CST_DECC | 2010.2020.P1=none
left on entry, CNT | CST_FIXC | 2000.2010.P2=4 2005.2010.P1=7 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
left on entry, CNT | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
left on entry, CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
left on entry, CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
left on entry, CNT | RTP_OBJ | 3.2010.P1.EUR=3.4285714285714284
left on entry, CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
left on entry, CNT | SYSPLIT | INV=none
left on entry, CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2010.P1.FIX=7 1.2005.2020.P1.INV=4 1.2005.2020.P3.FIX=4 1.2008.2010.P1.FIX=8 1.2010.2010.P3.FIX=2
left on entry, CNT | CSTVNT | 1.2010.2011.P1.FIX=8 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2 2.2005.2020.P1.INV=4 2.2010.2020.P1.FIX=-1.125
left on entry, CNT | CSTVNT | 2.2020.2020.P1.FIX=1
left on entry, CNT | FIL2 | 2020=2
left on entry, CNT | MY_FIL2 | 2020=0.5
left on entry, CNT | CNT | ()=1
left on entry, LEV | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
left on entry, LEV | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
left on entry, LEV | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
left on entry, LEV | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
left on entry, LEV | CST_INVC | 2020.2020.P1.INV=14
left on entry, LEV | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
left on entry, LEV | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
left on entry, LEV | CST_DECC | 2010.2020.P1=none
left on entry, LEV | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665 2004.2020.P2=1.3333333333333333
left on entry, LEV | CST_FIXC | 2005.2005.P3=5.090909090909091 2005.2010.P3=3.8181818181818183 2005.2020.P3=none 2010.2010.P1=8 2010.2010.P3=5 2010.2020.P1=12
left on entry, LEV | CST_FIXC | 2020.2020.P1=28
left on entry, LEV | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=1 2010.2020.P1=1.5
left on entry, LEV | CST_FIXX | 2020.2020.P1=none
left on entry, LEV | FIL | 2004=none
left on entry, LEV | YKAGE | 2020.2016.5=none
left on entry, LEV | COEF_CAP | 2005.2010.P3=none 2005.2020.P3=none
left on entry, LEV | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=2.75 2010.P1.EUR=0.875 2020.P1.EUR=0.25
left on entry, LEV | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
left on entry, LEV | RTP_NPV | 1.2000.P2.EUR=5.6 1.2004.P2.EUR=5.333333333333333 1.2005.P3.EUR=5.090909090909091 1.2010.P1.EUR=16 1.2020.P1.EUR=56 2.2010.P1.EUR=2
left on entry, LEV | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
left on entry, LEV | SYSPLIT | INV=none
left on entry, LEV | CSTVNT | 1.2000.2005.P2.FIX=none 1.2000.2010.P2.FIX=none 1.2005.2005.P3.FIX=none 1.2005.2010.P3.FIX=none 1.2005.2020.P3.FIX=none
left on entry, LEV | CSTVNT | 1.2010.2010.P1.FIX=none 1.2020.2020.P1.FIX=none 2.2000.2005.P2.FIX=none 2.2000.2010.P2.FIX=none 2.2010.2010.P1.FIX=none
left on entry, LEV | CSTVNT | 2.2020.2020.P1.FIX=none
left on entry, LEV | FIL2 | 2010=9 2020=none
left on entry, LEV | MY_FIL2 | 2010=9 2020=none
left on entry, LEV | CNT | ()=1
left on entry, LEV | F | ()=none
left on entry, LEV | Z | ()=none
left on entry, LEV | MY_F | ()=none
V and T: other years | OBJ_YES | 2007.P1=yes
V and T: other years | NCAP_YES | 2007.P1=yes
V and T: other years | RTP_OBJ | 1.2007.P1.EUR=5
V and T: other years | COEF_RVPT | 2007.P1.2010=1
V and T: other years, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
V and T: other years, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
V and T: other years, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
V and T: other years, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
V and T: other years, CNT | CST_INVC | 2020.2020.P1.INV=14
V and T: other years, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
V and T: other years, CNT | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
V and T: other years, CNT | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
V and T: other years, CNT | CST_DECC | 2010.2020.P1=none
V and T: other years, CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
V and T: other years, CNT | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
V and T: other years, CNT | OBJ_YES | 2007.P1=yes
V and T: other years, CNT | NCAP_YES | 2007.P1=yes
V and T: other years, CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
V and T: other years, CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2007.P1.EUR=5 1.2010.P1.EUR=8
V and T: other years, CNT | RTP_OBJ | 1.2020.P1.EUR=28 2.2010.P1.EUR=4
V and T: other years, CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2007.P1.2010=1 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
V and T: other years, CNT | SYSPLIT | INV=none
V and T: other years, CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
V and T: other years, CNT | CSTVNT | 2.2010.2020.P1.FIX=-1.125 2.2020.2020.P1.FIX=1
V and T: other years, CNT | FIL2 | 2020=2
V and T: other years, CNT | MY_FIL2 | 2020=0.5
V and T: other years, CNT | CNT | ()=1
V and T: other years, LEV | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
V and T: other years, LEV | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
V and T: other years, LEV | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
V and T: other years, LEV | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
V and T: other years, LEV | CST_INVC | 2020.2020.P1.INV=14
V and T: other years, LEV | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
V and T: other years, LEV | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
V and T: other years, LEV | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
V and T: other years, LEV | CST_DECC | 2010.2020.P1=none
V and T: other years, LEV | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665
V and T: other years, LEV | CST_FIXC | 2004.2020.P2=1.3333333333333333 2005.2005.P3=5.090909090909091 2005.2010.P3=3.8181818181818183 2005.2020.P3=none 2010.2010.P1=8
V and T: other years, LEV | CST_FIXC | 2010.2020.P1=12 2020.2020.P1=28
V and T: other years, LEV | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=1 2010.2020.P1=1.5
V and T: other years, LEV | CST_FIXX | 2020.2020.P1=none
V and T: other years, LEV | OBJ_YES | 2007.P1=yes
V and T: other years, LEV | NCAP_YES | 2007.P1=yes
V and T: other years, LEV | FIL | 2004=none
V and T: other years, LEV | YKAGE | 2020.2016.5=none
V and T: other years, LEV | COEF_CAP | 2005.2010.P3=none 2005.2020.P3=none
V and T: other years, LEV | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=2.75 2010.P1.EUR=0.875 2020.P1.EUR=0.25
V and T: other years, LEV | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2007.P1.EUR=5 1.2010.P1.EUR=8
V and T: other years, LEV | RTP_OBJ | 1.2020.P1.EUR=28 2.2010.P1.EUR=4
V and T: other years, LEV | RTP_NPV | 1.2000.P2.EUR=5.6 1.2004.P2.EUR=5.333333333333333 1.2005.P3.EUR=5.090909090909091 1.2010.P1.EUR=16 1.2020.P1.EUR=56
V and T: other years, LEV | RTP_NPV | 2.2010.P1.EUR=2
V and T: other years, LEV | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2007.P1.2010=1 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
V and T: other years, LEV | SYSPLIT | INV=none
V and T: other years, LEV | CSTVNT | 1.2000.2005.P2.FIX=none 1.2000.2010.P2.FIX=none 1.2005.2005.P3.FIX=none 1.2005.2010.P3.FIX=none 1.2005.2020.P3.FIX=none
V and T: other years, LEV | CSTVNT | 1.2010.2010.P1.FIX=none 1.2020.2020.P1.FIX=none 2.2000.2005.P2.FIX=none 2.2000.2010.P2.FIX=none 2.2010.2010.P1.FIX=none
V and T: other years, LEV | CSTVNT | 2.2020.2020.P1.FIX=none
V and T: other years, LEV | FIL2 | 2020=none
V and T: other years, LEV | MY_FIL2 | 2020=none
V and T: other years, LEV | CNT | ()=1
V and T: other years, LEV | F | ()=none
V and T: other years, LEV | Z | ()=none
V and T: other years, LEV | MY_F | ()=none
L17: not in RTP_CPTYR | CST_FIXC | 2005.2010.P3=8
L17: nothing retired; L116 with PRC_RCAP | CST_FIXC | 2005.2010.P3=8 2005.2020.P3=8
L116: PRC_RCAP empty | CST_FIXC | 2005.2010.P3=8 2005.2020.P3=8
L20: not in OBJ_ICUR | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L20: not in OBJ_ICUR | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L20: not in OBJ_ICUR | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L20: not in OBJ_ICUR | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L20: not in OBJ_ICUR | CST_INVC | 2020.2020.P1.INV=14
L20: not in OBJ_ICUR | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L20: not in OBJ_ICUR | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L20: not in OBJ_ICUR | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L20: not in OBJ_ICUR | CST_DECC | 2010.2020.P1=none
L20: not in OBJ_ICUR | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L20: not in OBJ_ICUR | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L20: not in RTP_CPTYR | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L20: not in RTP_CPTYR | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L20: not in RTP_CPTYR | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L20: not in RTP_CPTYR | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=5.25 2010.2010.P1.INV+=1.75 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L20: not in RTP_CPTYR | CST_INVC | 2020.2020.P1.INV=14
L20: not in RTP_CPTYR | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L20: not in RTP_CPTYR | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=2.625 2010.2010.P1.INV+=0.875
L20: not in RTP_CPTYR | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L20: not in RTP_CPTYR | CST_DECC | 2010.2020.P1=none
L20: not in RTP_CPTYR | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L20: not in RTP_CPTYR | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L23: not in RDCUR | CST_INVC | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L23: not in RDCUR | CST_INVC | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2005.2005.P3.INV=none 2005.2010.P3.INV=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L23: not in RDCUR | CST_INVC | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L23: not in RDCUR | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L23: not in RDCUR | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L23: not in RDCUR | CST_DECC | 2010.2020.P1=none
L23: not in RDCUR | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L23: not in RDCUR | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L20-25: two currencies | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L20-25: two currencies | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L20-25: two currencies | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L20-25: two currencies | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=5 2010.2010.P1.INV+=1 2010.2020.P1.INV=7.5 2010.2020.P1.INV+=1.5
L20-25: two currencies | CST_INVC | 2020.2020.P1.INV=14
L20-25: two currencies | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L20-25: two currencies | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=2.5 2010.2010.P1.INV+=0.5
L20-25: two currencies | CST_INVX | 2010.2020.P1.INV=3.75 2010.2020.P1.INV+=0.75
L20-25: two currencies | CST_DECC | 2010.2020.P1=none
L20-25: two currencies | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L20-25: two currencies | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L22: SYSINV without INV+ | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=none
L22: SYSINV without INV+ | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=none 2004.2020.P2.INV=0.3333333333333333 2004.2020.P2.INV+=none
L22: SYSINV without INV+ | CST_INVC | 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3
L22: SYSINV without INV+ | CST_INVC | 2010.2010.P1.INV+=none 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=none 2020.2020.P1.INV=14
L22: SYSINV without INV+ | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L22: SYSINV without INV+ | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=none
L22: SYSINV without INV+ | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=none
L22: SYSINV without INV+ | CST_DECC | 2010.2020.P1=none
L22: SYSINV without INV+ | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L22: SYSINV without INV+ | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L27: not in OBJ_FCUR | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L27: not in OBJ_FCUR | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L27: not in OBJ_FCUR | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L27: not in OBJ_FCUR | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L27: not in OBJ_FCUR | CST_INVC | 2020.2020.P1.INV=14
L27: not in OBJ_FCUR | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L27: not in OBJ_FCUR | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25
L27: not in OBJ_FCUR | CST_INVX | 2010.2020.P1.INV+=0.75
L27: not in OBJ_FCUR | CST_DECC | 2010.2020.P1=none
L27: not in OBJ_FCUR | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665 2004.2020.P2=1.3333333333333333
L27: not in OBJ_FCUR | CST_FIXC | 2005.2005.P3=4.3076923076923075 2005.2010.P3=3.230769230769231 2005.2020.P3=none 2010.2010.P1=8 2010.2020.P1=12 2020.2020.P1=28
L27: not in OBJ_FCUR | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=1 2010.2020.P1=1.5
L27: not in OBJ_FCUR | CST_FIXX | 2020.2020.P1=none
L27-30: two currencies | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L27-30: two currencies | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L27-30: two currencies | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L27-30: two currencies | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L27-30: two currencies | CST_INVC | 2020.2020.P1.INV=14
L27-30: two currencies | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L27-30: two currencies | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L27-30: two currencies | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L27-30: two currencies | CST_DECC | 2010.2020.P1=none
L27-30: two currencies | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665 2004.2020.P2=1.3333333333333333
L27-30: two currencies | CST_FIXC | 2005.2005.P3=5.090909090909091 2005.2010.P3=3.8181818181818183 2005.2020.P3=none 2010.2010.P1=10 2010.2020.P1=15 2020.2020.P1=28
L27-30: two currencies | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=2 2010.2020.P1=3
L27-30: two currencies | CST_FIXX | 2020.2020.P1=none
L27, L29: not in RTP_CPTYR | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L27, L29: not in RTP_CPTYR | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L27, L29: not in RTP_CPTYR | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L27, L29: not in RTP_CPTYR | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=5.25 2010.2010.P1.INV+=1.75 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L27, L29: not in RTP_CPTYR | CST_INVC | 2020.2020.P1.INV=14
L27, L29: not in RTP_CPTYR | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L27, L29: not in RTP_CPTYR | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=2.625 2010.2010.P1.INV+=0.875
L27, L29: not in RTP_CPTYR | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L27, L29: not in RTP_CPTYR | CST_DECC | 2010.2020.P1=none
L27, L29: not in RTP_CPTYR | CST_FIXC | 2000.2005.P2=5.6 2000.2010.P2=2.8 2004.2005.P2=5.333333333333333 2004.2010.P2=2.6666666666666665
L27, L29: not in RTP_CPTYR | CST_FIXC | 2004.2020.P2=1.3333333333333333 2005.2005.P3=5.090909090909091 2005.2010.P3=3.8181818181818183 2005.2020.P3=none
L27, L29: not in RTP_CPTYR | CST_FIXC | 2010.2010.P1=14 2020.2020.P1=28
L27, L29: not in RTP_CPTYR | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=1.75 2020.2020.P1=none
L39: SOW 3 only | CST_INVC | 2010.2010.P1.INV=9.375 2010.2010.P1.INV+=3.125 2010.2020.P1.INV=3.75 2010.2020.P1.INV+=1.25
L39: SOW 3 only | PASTSUM | 2010.P1=4
L39: SOW empty | CST_INVC | 2000.2005.P2.INV=2 2000.2010.P2.INV=2
L39: SOW empty | PASTSUM | 2000.P2=1
L42, L59, L110: no residual | CST_INVC | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none
L42, L59, L110: no residual | CST_INVC | 2004.2020.P2.INV+=none
L42, L59, L110: no residual | CST_INVX | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none
L42, L59, L110: no residual | CST_INVX | 2004.2020.P2.INV+=none
L42, L59, L110: no residual | CST_FIXC | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L42, L59, L110: no residual | CST_FIXX | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L42: PYR_S empty | CST_INVC | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none
L42: PYR_S empty | CST_INVX | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none
L42: PYR_S empty | CST_FIXC | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L42: PYR_S empty | CST_FIXX | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L42: PYR_S empty | FIL | 2004=none
L42: PYR_S empty | COEF_RVPT | 2004.P2.2010=1 2004.P2.2020=1
L42, L91: PYR_S empty, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L42, L91: PYR_S empty, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L42, L91: PYR_S empty, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L42, L91: PYR_S empty, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L42, L91: PYR_S empty, CNT | CST_INVC | 2020.2020.P1.INV=14
L42, L91: PYR_S empty, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L42, L91: PYR_S empty, CNT | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L42, L91: PYR_S empty, CNT | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L42, L91: PYR_S empty, CNT | CST_DECC | 2010.2020.P1=none
L42, L91: PYR_S empty, CNT | CST_FIXC | 2000.2010.P2=4 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L42, L91: PYR_S empty, CNT | CST_FIXX | 2000.2010.P2=2 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2020.P1=-1.125 2020.2020.P1=1
L42, L91: PYR_S empty, CNT | FIL | 2004=none
L42, L91: PYR_S empty, CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L42, L91: PYR_S empty, CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28
L42, L91: PYR_S empty, CNT | RTP_OBJ | 2.2010.P1.EUR=4
L42, L91: PYR_S empty, CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L42, L91: PYR_S empty, CNT | SYSPLIT | INV=none
L42, L91: PYR_S empty, CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
L42, L91: PYR_S empty, CNT | CSTVNT | 2.2010.2020.P1.FIX=-1.125 2.2020.2020.P1.FIX=1
L42, L91: PYR_S empty, CNT | FIL2 | 2020=2
L42, L91: PYR_S empty, CNT | MY_FIL2 | 2020=0.5
L42, L91: PYR_S empty, CNT | CNT | ()=1
L42: a residual with members | F |
L42: no residual, with members | CST_INVC | 2004.2005.P2.INV=1 2004.2005.P2.INV+=1 2004.2010.P2.INV=1 2004.2010.P2.INV+=1 2004.2020.P2.INV=none 2004.2020.P2.INV+=none
L42: no residual, with members | CST_INVX | 2004.2005.P2.INV=0.5 2004.2005.P2.INV+=0.5 2004.2010.P2.INV=0.5 2004.2010.P2.INV+=0.5 2004.2020.P2.INV=none
L42: no residual, with members | CST_INVX | 2004.2020.P2.INV+=none
L42: no residual, with members | CST_FIXC | 2004.2005.P2=20 2004.2010.P2=45 2004.2020.P2=100
L42: no residual, with members | CST_FIXX | 2004.2005.P2=10 2004.2010.P2=30 2004.2020.P2=75
L42: no residual, with members | COEF_RVPT | 2004.P2.2010=1 2004.P2.2020=1
L42: no residual, with members | CSTVNT | 1.2004.2005.P2.FIX=20 1.2004.2010.P2.FIX=45 1.2004.2020.P2.FIX=100 2.2004.2005.P2.FIX=10 2.2004.2010.P2.FIX=30
L42: no residual, with members | CSTVNT | 2.2004.2020.P2.FIX=75
L91: a residual with members, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L91: a residual with members, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L91: a residual with members, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L91: a residual with members, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L91: a residual with members, CNT | CST_INVC | 2020.2020.P1.INV=14
L91: a residual with members, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L91: a residual with members, CNT | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L91: a residual with members, CNT | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L91: a residual with members, CNT | CST_DECC | 2010.2020.P1=none
L91: a residual with members, CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L91: a residual with members, CNT | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L91: a residual with members, CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L91: a residual with members, CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28
L91: a residual with members, CNT | RTP_OBJ | 2.2010.P1.EUR=4
L91: a residual with members, CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L91: a residual with members, CNT | SYSPLIT | INV=none
L91: a residual with members, CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8
L91: a residual with members, CNT | CSTVNT | 2.2000.2010.P2.FIX=2 2.2010.2020.P1.FIX=-1.125 2.2020.2020.P1.FIX=1
L91: a residual with members, CNT | FIL2 | 2020=2
L91: a residual with members, CNT | MY_FIL2 | 2020=0.5
L91: a residual with members, CNT | CNT | ()=1
L45: hurdle share above 1 | CST_INVC | 2010.2010.P1.INV=1.25 2010.2010.P1.INV+=3.75 2010.2020.P1.INV=0.5 2010.2020.P1.INV+=1.5
L45: hurdle share above 1 | CST_INVX | 2010.2010.P1.INV=0.25 2010.2010.P1.INV+=0.75 2010.2020.P1.INV=0.125 2010.2020.P1.INV+=0.375
L45: hurdle share above 1 | F |
L47: M not below the end of life | CST_INVC | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L47: M not below the end of life | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L47: K_EOH | CST_INVC | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L47: K_EOH | CST_INVX | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L47: K_EOH | CST_FIXC | 2010.2010.P1=none
L47: K_EOH | CST_FIXX | 2010.2010.P1=none
L47: VNT | CST_INVC | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L47: VNT | CST_INVX | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none
L47: the last member's FIL | CST_INVC | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L47: the last member's FIL | CST_INVX | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L47: FIL of the entry before | CST_INVC | 2005.2005.P3.INV=none 2005.2010.P3.INV=none 2020.2005.P1.INV=3
L48: YK | CST_INVC | 2010.2010.P1.INV=1.125 2010.2010.P1.INV+=0.375
L48: YK | CST_INVX | 2010.2010.P1.INV=0.1875 2010.2010.P1.INV+=0.0625
L48: K | CST_INVC | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L48: K | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L48: ORD(YEAR) at the end of life | CST_INVC | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2005.2005.P3.INV=none 2005.2010.P3.INV=none 2010.2010.P1.INV=1.125
L48: ORD(YEAR) at the end of life | CST_INVC | 2010.2010.P1.INV+=0.375 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L48: ORD(YEAR) at the end of life | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2010.2010.P1.INV=0.1875 2010.2010.P1.INV+=0.0625 2010.2020.P1.INV=none
L48: ORD(YEAR) at the end of life | CST_INVX | 2010.2020.P1.INV+=none
L48: one year twice | CST_INVC | 2010.2020.P1.INV=1.875 2010.2020.P1.INV+=0.625
L48: one year twice | CST_INVX | 2010.2020.P1.INV=0.375 2010.2020.P1.INV+=0.125
L48: two years with one K | CST_INVC | 2010.2010.P1.INV=3 2010.2010.P1.INV+=1
L48: two years with one K | CST_INVX | 2010.2010.P1.INV=0.5625 2010.2010.P1.INV+=0.1875
L49: two currencies | CST_INVC | 2010.2010.P1.INV=1 2010.2010.P1.INV+=none 2010.2020.P1.INV=0.5 2010.2020.P1.INV+=none
L49: a later currency with no cost | CST_INVC | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L50: tax only in a later year | CST_INVX | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L50: subsidy only | CST_INVX | 2010.2020.P1.INV=-0.1875 2010.2020.P1.INV+=-0.0625
L49: EPS cost | CST_INVC | 2005.2005.P3.INV=EPS 2005.2010.P3.INV=EPS
L44: not in OBJ_ICUR | CST_INVC | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none
L44: not in OBJ_ICUR | CST_INVC | 2004.2020.P2.INV+=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L44: not in OBJ_ICUR | CST_INVX | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none
L44: not in OBJ_ICUR | CST_INVX | 2004.2020.P2.INV+=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L44: not in OBJ_ICUR | CST_DECC | 2010.2020.P1=none
L60: RTFORC, a remainder of 0 | CST_INVC | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none
L60: RTFORC, a remainder of 0 | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_INVC | 2004.2005.P2.INV=1.5 2004.2005.P2.INV+=1.5 2004.2010.P2.INV=0.625 2004.2010.P2.INV+=0.625
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_INVC | 2004.2020.P2.INV=0.375 2004.2020.P2.INV+=0.375
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_INVX | 2004.2005.P2.INV=0.75 2004.2005.P2.INV+=0.75 2004.2010.P2.INV=0.3125 2004.2010.P2.INV+=0.3125
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_INVX | 2004.2020.P2.INV=0.1875 2004.2020.P2.INV+=0.1875
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_FIXC | 2004.2005.P2=12 2004.2010.P2=9 2004.2020.P2=6
L60, L111: NCAP_PASTI other than RTP_CAPVL | CST_FIXX | 2004.2005.P2=6 2004.2010.P2=6 2004.2020.P2=4.5
L61: RTP_CPTYR | CST_INVC | 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L61: RTP_CPTYR | CST_INVX | 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L61: RTP_CPTYR | CST_FIXC | 2004.2010.P2=none
L61: RTP_CPTYR | CST_FIXX | 2004.2010.P2=none
L61: two currencies | CST_INVC | 2004.2005.P2.INV=32 2004.2005.P2.INV+=none 2004.2010.P2.INV=14 2004.2010.P2.INV+=none 2004.2020.P2.INV=8 2004.2020.P2.INV+=none
L61: two currencies | CST_INVX | 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none 2004.2020.P2.INV=none
L61: two currencies | CST_INVX | 2004.2020.P2.INV+=none
L62: a subsidy | CST_INVX | 2004.2005.P2.INV=0.5 2004.2005.P2.INV+=0.5 2004.2010.P2.INV=0.21875 2004.2010.P2.INV+=0.21875 2004.2020.P2.INV=0.125
L62: a subsidy | CST_INVX | 2004.2020.P2.INV+=0.125
L84: OBJ_DLAGC of the year LL | CST_DECC | 2010.2020.P1=14
L80: no cost in the vintage year | CST_DECC | 2010.2020.P1=none
L81: ELIFE of 2.25 is 2 years | CST_DECC | 2010.2020.P1=none
L82: YK | CST_DECC | 2010.2020.P1=none
L82: VNT | CST_INVC | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L82: VNT | CST_INVX | 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L82: VNT | CST_DECC | 2010.2020.P1=none
L83: K | CST_DECC | 2010.2020.P1=5
L83: Y | CST_DECC | 2010.2020.P1=5
L84: Y | CST_DECC | 2010.2020.P1=12
L84: K(LL) | CST_DECC | 2010.2020.P1=8
L82: two years | CST_DECC | 2010.2020.P1=17
L82: two currencies | CST_INVC | 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=none 2010.2020.P1.INV+=none
L82: two currencies | CST_DECC | 2010.2020.P1=4
L91: OBJ_YES | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L91: OBJ_YES | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L91: OBJ_YES | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L91: OBJ_YES | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
L91: OBJ_YES | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L91: OBJ_YES | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L91: OBJ_YES | CST_DECC | 2010.2020.P1=none
L91: OBJ_YES | CST_FIXC | 2000.2010.P2=4 2010.2020.P1=39 2020.2020.P1=8
L91: OBJ_YES | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-1.125 2020.2020.P1=1
L92: NCAP_CPX | CST_FIXC | 2010.2010.P1=17.4375
L92: NCAP_CPX | CST_FIXX | 2010.2010.P1=3.09375
L92: OBJ_DIVIV below 1 | CST_FIXC | 2010.2010.P1=46.5
L92: OBJ_DIVIV below 1 | CST_FIXX | 2010.2010.P1=8.25
L92: RTP | CST_FIXC | 2010.2010.P1=23.25
L92: RTP | CST_FIXX | 2010.2010.P1=4.125
L92: RTP | COEF_RVPT | 2010.P1.2010=0.5 2010.P1.2020=0.75
L92: RTP | CSTVNT | 1.2010.2010.P1.FIX=23.25 2.2010.2010.P1.FIX=4.125
L92: EPS in COEF_CPT | CST_INVC | 2004.2020.P2.INV=EPS 2004.2020.P2.INV+=EPS
L92: EPS in COEF_CPT | CST_INVX | 2004.2020.P2.INV=EPS 2004.2020.P2.INV+=EPS
L92: EPS in COEF_CPT | CST_FIXC | 2004.2020.P2=EPS
L92: EPS in COEF_CPT | CST_FIXX | 2004.2020.P2=EPS
L93: not in OBJ_FCUR | CST_FIXC | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=none
L93: not in OBJ_FCUR | CST_FIXX | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none 2010.2010.P1=none
L96: NCAP_ILED | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L96: NCAP_ILED | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L96: NCAP_ILED | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L96: NCAP_ILED | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
L96: NCAP_ILED | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L96: NCAP_ILED | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L96: NCAP_ILED | CST_DECC | 2010.2020.P1=none
L96: NCAP_ILED | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=13.875 2010.2010.P3=2 2020.2020.P1=8
L96: NCAP_ILED | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=1.3125 2020.2020.P1=1
L96: NCAP_ILED of 3.5 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L96: NCAP_ILED of 3.5 | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L96: NCAP_ILED of 3.5 | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L96: NCAP_ILED of 3.5 | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L96: NCAP_ILED of 3.5 | CST_INVC | 2020.2020.P1.INV=14
L96: NCAP_ILED of 3.5 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L96: NCAP_ILED of 3.5 | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L96: NCAP_ILED of 3.5 | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L96: NCAP_ILED of 3.5 | CST_DECC | 2010.2020.P1=none
L96: NCAP_ILED of 3.5 | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=12.75 2010.2010.P3=2 2020.2020.P1=8
L96: NCAP_ILED of 3.5 | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=1.6875 2020.2020.P1=1
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVC | 2004.2005.P2.INV+=1.3333333333333333 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVC | 2004.2020.P2.INV=0.3333333333333333 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVC | 2005.2010.P3.INV=2.1538461538461537 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVC | 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5 2020.2020.P1.INV=14
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L97: a lead of a half, NCAP_ILED of 0.5 | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L97: a lead of a half, NCAP_ILED of 0.5 | CST_DECC | 2010.2020.P1=none
L97: a lead of a half, NCAP_ILED of 0.5 | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=51 2020.2020.P1=8
L97: a lead of a half, NCAP_ILED of 0.5 | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=-0.75 2020.2020.P1=1
L97: a lead of a half, NCAP_ILED of 0.5 | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L97: a lead of a half, NCAP_ILED of 0.5 | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8
L97: a lead of a half, NCAP_ILED of 0.5 | RTP_OBJ | 1.2020.P1.EUR=28 2.2010.P1.EUR=4
L97: a lead of a half, NCAP_ILED of 0.5 | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L97: a lead of a half, NCAP_ILED of 0.5 | SYSPLIT | INV=none
L97: a lead of a half, NCAP_ILED of 0.5 | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=51 1.2020.2020.P1.FIX=8
L97: a lead of a half, NCAP_ILED of 0.5 | CSTVNT | 2.2000.2010.P2.FIX=2 2.2010.2020.P1.FIX=-0.75 2.2020.2020.P1.FIX=1
L97: a lead of a half, NCAP_ILED of 0.5 | FIL2 | 2020=2
L97: a lead of a half, NCAP_ILED of 0.5 | MY_FIL2 | 2020=0.5
L97: a lead of a half, NCAP_ILED of 0.5 | CNT | ()=1
L96: NCAP_ILED of -2.5 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L96: NCAP_ILED of -2.5 | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L96: NCAP_ILED of -2.5 | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L96: NCAP_ILED of -2.5 | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L96: NCAP_ILED of -2.5 | CST_INVC | 2020.2020.P1.INV=14
L96: NCAP_ILED of -2.5 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L96: NCAP_ILED of -2.5 | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L96: NCAP_ILED of -2.5 | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L96: NCAP_ILED of -2.5 | CST_DECC | 2010.2020.P1=none
L96: NCAP_ILED of -2.5 | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=32.25 2020.2020.P1=8
L96: NCAP_ILED of -2.5 | CST_FIXX | 2000.2010.P2=2 2010.2020.P1=1.125 2020.2020.P1=1
L96: NCAP_ILED of -2.5 | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L96: NCAP_ILED of -2.5 | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28
L96: NCAP_ILED of -2.5 | RTP_OBJ | 2.2010.P1.EUR=4
L96: NCAP_ILED of -2.5 | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L96: NCAP_ILED of -2.5 | SYSPLIT | INV=none
L96: NCAP_ILED of -2.5 | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=32.25 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
L96: NCAP_ILED of -2.5 | CSTVNT | 2.2010.2020.P1.FIX=1.125 2.2020.2020.P1.FIX=1
L96: NCAP_ILED of -2.5 | FIL2 | 2020=2
L96: NCAP_ILED of -2.5 | MY_FIL2 | 2020=0.5
L96: NCAP_ILED of -2.5 | CNT | ()=1
L95: K_EOH | CST_INVC | 2005.2005.P3.INV=none 2005.2010.P3.INV=none
L95: K_EOH | CST_FIXC | 2005.2005.P3=none 2005.2010.P3=none 2005.2020.P3=none
L95: two members | CST_FIXC | 2010.2010.P1=15 2010.2020.P1=29.5
L95: two members | CST_FIXX | 2010.2010.P1=3.375 2010.2020.P1=-1.75
L95: two members, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L95: two members, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L95: two members, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L95: two members, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L95: two members, CNT | CST_INVC | 2020.2020.P1.INV=14
L95: two members, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none
L95: two members, CNT | CST_INVX | 2004.2010.P2.INV+=none 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5
L95: two members, CNT | CST_INVX | 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L95: two members, CNT | CST_DECC | 2010.2020.P1=none
L95: two members, CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=10 2010.2010.P3=2 2010.2020.P1=41.625 2020.2020.P1=8
L95: two members, CNT | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=2.25 2010.2020.P1=-1.875 2020.2020.P1=1
L95: two members, CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L95: two members, CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
L95: two members, CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L95: two members, CNT | SYSPLIT | INV=none
L95: two members, CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P1.FIX=10 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=41.625 1.2020.2020.P1.FIX=8
L95: two members, CNT | CSTVNT | 2.2000.2010.P2.FIX=2 2.2010.2010.P1.FIX=2.25 2.2010.2020.P1.FIX=-1.875 2.2020.2020.P1.FIX=1
L95: two members, CNT | FIL2 | 2020=2
L95: two members, CNT | MY_FIL2 | 2020=0.5
L95: two members, CNT | CNT | ()=1
L97: OPYEAR | CST_FIXC | 2010.2010.P1=4.125
L97: OPYEAR | CST_FIXX | 2010.2010.P1=0.9375
L97: the last age | CST_FIXC | 2000.2005.P2=none 2000.2010.P2=none 2005.2005.P3=none 2005.2010.P3=none 2005.2020.P3=none 2010.2010.P1=3.375 2010.2020.P1=18.5
L97: the last age | CST_FIXC | 2020.2020.P1=none
L97: the last age | CST_FIXX | 2000.2005.P2=none 2000.2010.P2=none 2010.2010.P1=1.3125 2010.2020.P1=-1.25 2020.2020.P1=none
L97: MY_FIL2 of EPS | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L97: MY_FIL2 of EPS | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L97: MY_FIL2 of EPS | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L97: MY_FIL2 of EPS | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=EPS 2010.2010.P1.INV+=EPS 2010.2020.P1.INV=10.5 2010.2020.P1.INV+=3.5
L97: MY_FIL2 of EPS | CST_INVC | 2020.2020.P1.INV=14
L97: MY_FIL2 of EPS | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L97: MY_FIL2 of EPS | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=EPS 2010.2010.P1.INV+=EPS 2010.2020.P1.INV=5.25 2010.2020.P1.INV+=1.75
L97: MY_FIL2 of EPS | CST_DECC | 2010.2020.P1=none
L97: MY_FIL2 of EPS | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=EPS 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L97: MY_FIL2 of EPS | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=EPS 2010.2020.P1=-1.125 2020.2020.P1=1
L97: MY_FIL2 of 0 | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L97: MY_FIL2 of 0 | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L97: MY_FIL2 of 0 | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L97: MY_FIL2 of 0 | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=10.5 2010.2020.P1.INV+=3.5
L97: MY_FIL2 of 0 | CST_INVC | 2020.2020.P1.INV=14
L97: MY_FIL2 of 0 | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L97: MY_FIL2 of 0 | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=none 2010.2010.P1.INV+=none 2010.2020.P1.INV=5.25 2010.2020.P1.INV+=1.75
L97: MY_FIL2 of 0 | CST_DECC | 2010.2020.P1=none
L97: MY_FIL2 of 0 | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=none 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L97: MY_FIL2 of 0 | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=none 2010.2020.P1=-1.125 2020.2020.P1=1
L100: K | CST_INVC | 2010.2010.P1.INV=0.75 2010.2010.P1.INV+=0.25
L100: K | CST_INVX | 2010.2010.P1.INV=0.1875 2010.2010.P1.INV+=0.0625
L100: K | CST_FIXC | 2010.2010.P1=4.125
L100: K | CST_FIXX | 2010.2010.P1=0.9375
L98, L100: K, CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L98, L100: K, CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L98, L100: K, CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L98, L100: K, CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L98, L100: K, CNT | CST_INVC | 2020.2020.P1.INV=14
L98, L100: K, CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L98, L100: K, CNT | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L98, L100: K, CNT | CST_DECC | 2010.2020.P1=none
L98, L100: K, CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P1=4.125 2010.2010.P3=2 2010.2020.P1=13.5 2020.2020.P1=8
L98, L100: K, CNT | CST_FIXX | 2000.2010.P2=2 2010.2010.P1=0.9375 2010.2020.P1=-0.75 2020.2020.P1=1
L99: two currencies | CST_FIXC | 2010.2010.P1=1.96875
L99: two currencies | CSTVNT | 1.2010.2010.P1.FIX=1.96875
L101: tax only in a later year | CST_FIXX | 2010.2010.P1=none
L100: two shapes | CST_FIXC | 2010.2010.P1=29.625
L99: EPS cost | CST_FIXC | 2000.2005.P2=EPS 2000.2010.P2=EPS 2004.2005.P2=EPS 2004.2010.P2=EPS 2004.2020.P2=EPS
L110: not in OBJ_FCUR | CST_FIXC | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L110: not in OBJ_FCUR | CST_FIXX | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L111: RTP_CPTYR | CST_INVC | 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L111: RTP_CPTYR | CST_INVX | 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L111: RTP_CPTYR | CST_FIXC | 2004.2010.P2=none
L111: RTP_CPTYR | CST_FIXX | 2004.2010.P2=none
L111: two currencies | CST_FIXC | 2004.2005.P2=32 2004.2010.P2=24 2004.2020.P2=16
L111: two currencies | CST_FIXX | 2004.2005.P2=none 2004.2010.P2=none 2004.2020.P2=none
L112: a subsidy with a shape | CST_FIXX | 2004.2005.P2=4 2004.2010.P2=5 2004.2020.P2=4
L111: two shapes | CST_FIXC | 2004.2010.P2=20 2004.2020.P2=16
L117-119: with CNT | CST_INVC | 2000.2005.P2.INV=2.8 2000.2010.P2.INV=1.4 2004.2005.P2.INV=1.3333333333333333 2004.2005.P2.INV+=1.3333333333333333
L117-119: with CNT | CST_INVC | 2004.2010.P2.INV=0.6666666666666666 2004.2010.P2.INV+=0.6666666666666666 2004.2020.P2.INV=0.3333333333333333
L117-119: with CNT | CST_INVC | 2004.2020.P2.INV+=0.3333333333333333 2005.2005.P3.INV=2.1538461538461537 2005.2010.P3.INV=2.1538461538461537
L117-119: with CNT | CST_INVC | 2005.2020.P3.INV=1.0769230769230769 2010.2010.P1.INV=3 2010.2010.P1.INV+=1 2010.2020.P1.INV=4.5 2010.2020.P1.INV+=1.5
L117-119: with CNT | CST_INVC | 2020.2020.P1.INV=14
L117-119: with CNT | CST_INVX | 2000.2005.P2.INV=none 2000.2010.P2.INV=none 2004.2005.P2.INV=none 2004.2005.P2.INV+=none 2004.2010.P2.INV=none 2004.2010.P2.INV+=none
L117-119: with CNT | CST_INVX | 2004.2020.P2.INV=none 2004.2020.P2.INV+=none 2010.2010.P1.INV=1.5 2010.2010.P1.INV+=0.5 2010.2020.P1.INV=2.25 2010.2020.P1.INV+=0.75
L117-119: with CNT | CST_DECC | 2010.2020.P1=none
L117-119: with CNT | CST_FIXC | 2000.2010.P2=4 2010.2010.P3=2 2010.2020.P1=39 2020.2020.P1=8
L117-119: with CNT | CST_FIXX | 2000.2010.P2=2 2005.2005.P3=4 2005.2010.P3=3 2005.2020.P3=EPS 2010.2010.P3=1 2010.2020.P1=-1.125 2020.2020.P1=1
L117-119: with CNT | PAR_OBJCAP | 2000.P2.EUR=2.5 2004.P2.EUR=2.625 2005.P3.EUR=3.25 2010.P1.EUR=0.875 2020.P1.EUR=0.25
L117-119: with CNT | RTP_OBJ | 1.2000.P2.EUR=2.8 1.2004.P2.EUR=2.6666666666666665 1.2005.P3.EUR=2.1538461538461537 1.2010.P1.EUR=8 1.2020.P1.EUR=28 2.2010.P1.EUR=4
L117-119: with CNT | COEF_RVPT | 2000.P2.2010=0.5 2005.P3.2020=0.5 2010.P1.2010=0.5 2010.P1.2020=0.75 2020.P1.2020=0.5
L117-119: with CNT | SYSPLIT | INV=none
L117-119: with CNT | CSTVNT | 1.2000.2010.P2.FIX=4 1.2005.2020.P3.FIX=4 1.2010.2010.P3.FIX=2 1.2010.2020.P1.FIX=39 1.2020.2020.P1.FIX=8 2.2000.2010.P2.FIX=2
L117-119: with CNT | CSTVNT | 2.2005.2005.P3.FIX=4 2.2005.2010.P3.FIX=4 2.2005.2020.P3.FIX=2 2.2010.2010.P3.FIX=1 2.2010.2020.P1.FIX=-1.125 2.2020.2020.P1.FIX=1
L117-119: with CNT | FIL2 | 2020=2
L117-119: with CNT | MY_FIL2 | 2020=0.5
L117-119: with CNT | CNT | ()=1
L119: taxes of P3 | CST_FIXX | 2005.2005.P3=4 2005.2010.P3=3 2005.2020.P3=EPS
"""

const CA_DOMAIN = Dict(n => split(d) for (n, d) in [CA.SETS; CA.ALLPARS])
"The rows of CA_WANT: row name => symbol => entries (`nothing` for an entry that is gone), the region R1 put back."
function ca_want(text)
    w = Dict{String,Dict{String,Dict{Any,Union{Nothing,Float64}}}}()
    for line in eachline(IOBuffer(text))
        row, n, es = strip.(split(line, '|'))
        d = get!(() -> Dict{Any,Union{Nothing,Float64}}(), get!(() -> Dict{String,Dict{Any,Union{Nothing,Float64}}}(), w, row), n)
        for e in split(es)
            k, v = rsplit(e, '='; limit=2)
            ls = k == "()" ? String[] : String.(split(k, '.'))
            i = findfirst(==("R"), CA_DOMAIN[n])
            i === nothing || insert!(ls, i, "R1")
            d[Tuple(ls)] = v == "none" ? nothing : v == "yes" ? 1.0 : v == "EPS" ? 0.0 : parse(Float64, v)
        end
    end
    return w
end
ca_close(a, b) = keys(a) == keys(b) && all((v == 0.0) == (b[k] == 0.0) && isapprox(v, b[k]; rtol=1e-12) for (k, v) in a)
const CAW = ca_want(CA_WANT)
const CA_WORKROWS = [["default"]; [nm for (nm, d) in CAW if any(in(CA.WORK), keys(d))]]
"The entries GAMS gives symbol `n` in the row `nm`."
ca_gams(nm, n) = Dict{Any,Float64}(filter(p -> p.second !== nothing, merge(get(CAW["default"], n, Dict()), nm == "default" ? Dict() : get(get(CAW, nm, Dict()), n, Dict()))))

@testset "worked out by hand" begin
    st = CA.state(CA.with())
    cost_ann!(st; stages=false, etl=false)
    e(n, k...) = CA.entries(st, n)[k]
    # P1, vintage 2010: F = 2*0.25/2 = 0.25; paid in 2008 (4) and 2010 (4), or 2009 (6), over the years that reach 2010
    @test sum(e("CST_INVC", "R1", "2010", "2010", "P1", u) for u in ("INV", "INV+")) == 0.25 * (4 + 6)
    @test e("CST_INVC", "R1", "2010", "2010", "P1", "INV+") == 0.25 * 0.25 * (4 + 6)        # the hurdle share 0.25
    @test sum(e("CST_INVX", "R1", "2010", "2010", "P1", u) for u in ("INV", "INV+")) == 0.25 * (2 - 1) * 2
    # P2, the residual capacity 16 of 2004: (16*COEF_CPT - RTFORC)*OBJ_CRF*cost, half INV and half INV+
    @test e("CST_INVC", "R1", "2004", "2010", "P2", "INV") == 0.5 * (16 * 0.5 - 1) * 0.25 * 1
    # P1's decommissioning: F = 2*0.25/0.5; two years at 8 discounted at 0.5 and 1, times COR_SALVD, and one of surveillance
    @test e("CST_DECC", "R1", "2010", "2020", "P1") == ((0.5 * 8 + 1 * 8) * 0.5 + 0.25 * 2) * (2 * 0.25 / 0.5) / 0.5
    # P3, vintage 2005: a quarter retired in 2010, all of it in 2020 (the cost stays as EPS, L117)
    @test e("CST_FIXC", "R1", "2005", "2005", "P3") == 4 * 2
    @test e("CST_FIXC", "R1", "2005", "2010", "P3") == 0.75 * 4 * 2
    @test e("CST_FIXC", "R1", "2005", "2020", "P3") == 0.0
    # P2's residual capacity: 16*COEF_CPT*cost times the MULTI of its shape
    @test e("CST_FIXC", "R1", "2004", "2010", "P2") == 16 * 0.5 * 1 * 1.5
end

@testset "GAMS's results: $nm" for (nm, ch, kw) in CA_ROWS
    st = CA.state(CA.with(ch...))
    cost_ann!(st; stages=false, etl=false, kw...)
    pre = get(kw, :prefix, "")
    row = nm == "SOW index" ? "default" : replace(nm, "SOW index, " => "")
    for n in first.(CA.COSTS)
        if pre == ""
            @test ca_close(CA.entries(st, n), ca_gams(row, n))
        else                                               # the same values under %1 and the first index, and nothing without
            got = CA.entries(st, pre * n)
            @test all(k[1] == kw.index2 for k in keys(got))
            @test ca_close(CA.Rec(k[2:end] => v for (k, v) in got), ca_gams(row, n))
            @test isempty(CA.entries(st, n))
        end
    end
    if row in CA_WORKROWS
        for n in CA.WORK
            @test ca_close(CA.entries(st, n), ca_gams(row, n))
        end
    end
end

@testset "the divisions GAMS evaluates: $nm" for (nm, ch, stops) in CA_DIV
    st = CA.state(CA.with(ch...))
    if stops
        err = try cost_ann!(st; stages=false, etl=false); nothing catch e; e end
        @test err isa ArgumentError && occursin("cost_ann.rpt", err.msg) && occursin(first(nm, 3), err.msg)
    else
        @test cost_ann!(st; stages=false, etl=false) === st
    end
end

@testset "what is refused" begin
    st = CA.state(CA.with())
    msg(; kw...) = try cost_ann!(st; kw...); "" catch e; e isa ArgumentError ? e.msg : rethrow() end
    @test occursin("L65-73", msg(; stages=false, etl=true))
    @test occursin("both arguments", msg(; stages=false, etl=false, prefix="S"))
    @test occursin("both arguments", msg(; stages=false, etl=false, index2="1"))
    @test occursin("L39", msg(; stages=true, etl=false))
    @test CA.entries(st, "CST_INVC") == CA.Rec()                                  # nothing is written before the refusal
    counts = Dict{String,Int}()
    cost_ann!(st; stages=false, etl=false, counts)
    @test counts["L44"] == 4 && counts["L80"] == 2 && !haskey(counts, "L20")     # P2's 2004 is a residual (L42); P1's two vintages
    @test !any(s -> s[1] == "cost_ann", TIMES.RPT_STEPS)                          # not a step of the reports yet
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    ca_close6(a, b) = a == b || abs(a - b) <= 1e-6 * max(abs(a), abs(b))
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "cost_ann.rpt L15-123 on a GAMS reference: $ref" begin
            st = postsolve_state(ref)
            fd = TIMES.Reference.load_dump(joinpath(ref, "final"))
            sw(k) = uppercase(strip(get(st.switches, k, ""), ['\'', '"', ' ']))
            rptlite!(st)
            # what is read of change 6 (NCAP_YES, RTP_CAPVL; with RPT_OPT(OBJ,2) RTP_OBJ, RTP_NPV, COEF_CRF).
            # `capjd` and `capwd`: %CTST% not empty, which OBJ MOD is too unless the run file has `$SET OBLONG NO`
            # (initmty.mod L426-430; not looked at here: demo12_oblno cannot be given)
            alt = sw("OBJ") in ("ALT", "LIN", "MOD")
            shift = sw("MID_YEAR") == "YES" ? 0.5 : haskey(st.switches, "DISCSHIFT") ? parse(Float64, st.switches["DISCSHIFT"]) : 0.0
            rpt_obj!(st; discshift=shift, stages=TIMES.rpt_stages(st), etl=false, vnret=rpt_has(st, "RP_RTF"), capjd=alt, capwd=alt)
            cost_ann!(st; stages=TIMES.rpt_stages(st), etl=false)
            for s in ("CST_INVC", "CST_INVX", "CST_DECC", "CST_FIXC", "CST_FIXX", "NCAP_YES")
                a, b = rpt_records(st, s), TIMES.Reference.read_symbol(fd, s)
                @test a.keys == b.keys
                haskey(b.values, "value") || continue
                @test a.special["value"] == b.special["value"]
                @test a.keys != b.keys || all(ca_close6(x, y) for (x, y) in zip(a.values["value"], b.values["value"]))
            end
        end
    end
end
