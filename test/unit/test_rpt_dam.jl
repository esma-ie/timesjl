# M1.6 change 16 (docs/m16-plan.md, "The changes", row 16): rpt_dam.mod L10-54, TIMES v4.9.8
# (src/report/rpt_dam.jl, `rpt_dam!`): the damage report.
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: two regions, the milestone years 2010
#    and 2020 (2000 is not in T), REG1 discounting in EUR and USD, REG2 in EUR. The expected values
#    are worked out by hand from the GAMS statements.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders, `;` between them), not in CI:
#    `RPT_DAM_STEP` on `postsolve/` against `final/` (layer 4, at 1e-6 and at 1e-14 relative), after the steps that
#    give VAR_COMNET its level, with the items of REG_ACOST, CST_PVC and REG_WOBJ that other reports
#    write taken from `final/`: only the damage items are proved.

using Test, JSON
using TIMES: TIMES, ReportState, postsolve_state, run_reports!, layer4, rpt_records, rpt_level, rpt_marginal, rpt_set, rpt_param,
             rpt_put!, rpt_put_attr!, GamsParam, GamsSet, gv, rpt_dam!, rpt_dam_on, RPT_DAM_STEP, RPTLITE_STEP, RPTLITE_FLOWS_STEP,
             RPTMISC_STEP_1, RPTMISC_STEP_2
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module RptDamHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow
const VC = TIMES.Reference.VALUE_COLUMNS

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
labels => value), (name, :variable or :equation, domain, labels => (level, marginal)) (a free
variable, a `=G=` equation) or (name, :alias, target); `:eps` is EPS.
"""
function write_dump(dir, syms)
    entries, seen = Any[], String[]
    num(x) = x === :eps ? -0.0 : Float64(x)
    sv(x) = Int8(x === :eps ? Int(TIMES.Reference.SV_EPS) : 0)
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"],
                                "description" => "", "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, domain, recs = s
        ks = [kind == :set ? r : r.first for r in recs]
        foreach(l -> l in seen || push!(seen, l), Iterators.flatten(ks))
        cols = Pair{Symbol,Any}[Symbol("d", i) => String[k[i] for k in ks] for i in 1:length(domain)]
        if kind == :set
            push!(cols, :element_text => String["" for _ in recs])
        else
            free = kind == :variable
            of(r, c) = kind == :parameter ? r.second : c == "level" ? r.second[1] : c == "marginal" ? r.second[2] :
                       c == "lower" ? (free ? -Inf : 0.0) : c == "upper" ? Inf : 1.0
            for c in VC[kind]
                push!(cols, Symbol(c) => Float64[num(of(r, c)) for r in recs], Symbol(c, "__sv") => Int8[sv(of(r, c)) for r in recs])
            end
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "free" : kind == :equation ? "geq" : "",
                            "dimension" => length(domain), "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow", "symbols" => entries))
    end
    return dir
end
end # module RptDamHelpers

# The state before rpt_dam.mod. Commodities: C1 endogenous damages (no 'N'), C2 DAM_ELAST 'N' 1, C3 no base
# quantity, C4 no DAM_STEP 'FX' (DAM_STEP 'N' given), C5 DAM_ELAST 'N' -1, CM in RTC but not in RC.
# `on`: whether eqdamage.mod was included (OBJDAM in OBV); `net1`: the level of VAR_COMNET of REG1's C1 in 2010;
# `s`: the parameters of the form with %SWP% = S. `more`: symbol name => records to add, in place of a record with
# the same labels (without the SOW label of %SWP% = S).
function rdam_state(; on=true, net1=1.0, s=false, switches=Dict{String,String}(), more=Dict{String,Vector{Any}}())
    with(x) = haskey(more, x[1]) ? (x[1:3]..., vcat([r for r in x[4] if !(r.first in first.(more[x[1]]))], more[x[1]])) : x
    pre, w = s ? ("S", ["ALLSOW"]) : ("", String[])
    at(k...) = s ? ("1", k...) : k
    dir = RptDamHelpers.write_dump(mktempdir(), map(with, [
        ("ALL_REG", :set, ["*"], [("IMPEXP",), ("REG1",), ("REG2",)]), ("REG", :set, ["ALL_REG"], [("REG1",), ("REG2",)]), ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("2000",), ("2010",), ("2020",)]), ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"), ("COM", :set, ["*"], [(c,) for c in ("C1", "C2", "C3", "C4", "C5", "CM")]), ("C", :alias, "COM"),
        ("CUR", :set, ["*"], [("EUR",), ("USD",), ("GBP",)]), ("RDCUR", :set, ["REG", "CUR"], [("REG1", "EUR"), ("REG1", "USD"), ("REG2", "EUR")]),
        ("OBV", :set, ["*"], on ? [("OBJINV",), ("OBJDAM",)] : [("OBJINV",)]),
        ("RC", :set, ["R", "C"], [(r, c) for r in ("REG1", "REG2") for c in ("C1", "C2", "C3", "C4", "C5")]),
        ("RTC", :set, ["R", "ALLYEAR", "C"], [(r, t, c) for r in ("REG1", "REG2") for t in ("2010", "2020") for c in ("C1", "C2", "C3", "C4", "C5", "CM")]),
        ("COM_TS", :set, ["R", "C", "*"], vcat([(r, c, "S1") for r in ("REG1", "REG2") for c in ("C1", "C2", "C3", "C4", "C5", "CM")], [("REG1", "C1", "S2")])),
        ("RXX", :set, ["*", "*", "*"], [("REG1", "2010", "C5")]),                 # what the earlier reports left
        ("DAM_COST", :parameter, ["REG", "ALLYEAR", "COM", "CUR"],
         [("REG1", "2010", "C1", "EUR") => 2.0, ("REG1", "2020", "C1", "EUR") => 2.0, ("REG1", "2020", "C1", "USD") => 3.0,
          ("REG1", "2010", "C2", "EUR") => 1.0, ("REG1", "2010", "C3", "EUR") => 1.0, ("REG1", "2010", "C4", "EUR") => 5.0,
          ("REG1", "2010", "CM", "EUR") => 1.0, ("REG1", "2000", "C1", "EUR") => 1.0,      # 2000: not in RTC
          ("REG2", "2010", "C1", "USD") => 1.0,                                            # a currency of REG1 only
          ("REG2", "2020", "C3", "GBP") => 1.0,                                            # a currency of no region
          ("REG2", "2020", "C1", "EUR") => :eps, ("REG2", "2010", "C5", "EUR") => 10.0, ("REG2", "2020", "C5", "EUR") => 10.0]),
        ("DAM_COEF", :parameter, ["REG", "ALLYEAR", "COM", "S"],
         vcat([(r, t, c, "S1") => 1.0 for r in ("REG1", "REG2") for t in ("2010", "2020") for c in ("C1", "C2", "C3", "C4", "C5", "CM")],
              [("REG1", "2010", "C1", "S2") => 0.5, ("REG1", "2020", "C1", "S2") => 0.5])),
        ("DAM_ELAST", :parameter, ["REG", "COM", "LIM"],
         [("REG1", "C1", "LO") => 1.0, ("REG1", "C1", "UP") => 2.0, ("REG1", "C2", "LO") => 1.0, ("REG1", "C2", "UP") => 1.0, ("REG1", "C2", "N") => 1.0,
          ("REG1", "C4", "LO") => 1.0, ("REG1", "C4", "UP") => 1.0, ("REG2", "C1", "LO") => 1.0, ("REG2", "C1", "UP") => 1.0,
          ("REG2", "C5", "LO") => 1.0, ("REG2", "C5", "UP") => 1.0, ("REG2", "C5", "N") => -1.0]),
        ("DAM_STEP", :parameter, ["REG", "COM", "LIM"],
         [("REG1", "C1", "FX") => 2.0, ("REG1", "C2", "FX") => 2.0, ("REG1", "C3", "FX") => 1.0, ("REG1", "C4", "N") => 1.0,
          ("REG2", "C1", "FX") => 2.0, ("REG2", "C5", "FX") => 2.0]),
        ("DAM_TQTY", :parameter, ["REG", "ALLYEAR", "COM"],
         [(r, t, c) => 10.0 for (r, c) in (("REG1", "C1"), ("REG1", "C2"), ("REG1", "C4"), ("REG2", "C1"), ("REG2", "C5")) for t in ("2010", "2020")]),
        ("DAM_SIZE", :parameter, ["REG", "T", "COM", "LIM"],
         [(r, t, c, "N") => z for (r, c, z) in (("REG1", "C1", 4.0), ("REG1", "C2", 5.0), ("REG1", "C4", 4.0), ("REG2", "C1", 4.0), ("REG2", "C5", 5.0))
                              for t in ("2010", "2020")]),
        ("DAM_TVOC", :parameter, ["REG", "ALLYEAR", "COM", "LIM"], [(r, t, c, "N") => 0.5 for (r, c) in (("REG1", "C2"), ("REG2", "C5")) for t in ("2010", "2020")]),
        ("VAR_COMNET", :variable, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C1", "S1") => (net1, 0.0), ("REG1", "2010", "C1", "S2") => (2.0, 0.0),        # 1 + 0.5*2 = 2
          ("REG1", "2020", "C1", "S1") => (10.0, 0.0), ("REG1", "2020", "C1", "S2") => (4.0, 0.0),        # 10 + 0.5*4 = 12
          ("REG1", "2010", "C2", "S1") => (99.0, 0.0), ("REG1", "2010", "C3", "S1") => (7.0, 0.0), ("REG1", "2010", "C4", "S1") => (6.0, 0.0),
          ("REG1", "2010", "CM", "S1") => (3.0, 0.0), ("REG2", "2010", "C1", "S1") => (6.0, 0.0), ("REG2", "2020", "C1", "S1") => (6.0, 0.0)]),
        ("VAR_COMPRD", :variable, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C1", "S1") => (99.0, 0.0), ("REG1", "2010", "C2", "S1") => (8.0, 0.0),
          ("REG2", "2010", "C5", "S1") => (8.0, 0.0), ("REG2", "2020", "C5", "S1") => (12.0, 0.0)]),
        ("VAR_OBJ", :variable, ["R", "OBV", "CUR"],
         [("REG1", "OBJINV", "EUR") => (1.0, 0.3), ("REG1", "OBJDAM", "EUR") => (50.0, 0.7), ("REG2", "OBJDAM", "EUR") => (3.0, :eps),
          ("REG2", "OBJDAM", "GBP") => (0.0, 0.9)]),
        ("COEF_PVT", :parameter, ["R", "T"], [("REG1", "2010") => 2.0, ("REG1", "2020") => 4.0, ("REG2", "2010") => 1.0, ("REG2", "2020") => 1.0]),
        ("OBJ_PVT", :parameter, ["R", "T", "CUR"],
         [("REG1", "2010", "EUR") => 2.0, ("REG1", "2020", "EUR") => 1.0, ("REG1", "2020", "USD") => 0.5, ("REG2", "2010", "EUR") => 1.0, ("REG2", "2020", "EUR") => 1.0]),
        ("SYSUC", :set, ["*"], [("INV",), ("DAM",), ("DAS",), ("DAM-EXT+",)]),
        (pre * "CST_DAM", :parameter, vcat(w, ["REG", "T", "COM"]), [at("REG1", "2020", "C3") => 1.0]),   # not in RXX: stays
        (pre * "DAM_OBJ", :parameter, vcat(w, ["R", "T", "C", "CUR"]), []),
        (pre * "REG_ACOST", :parameter, vcat(w, ["R", "ALLYEAR", "ITEM"]),
         [at("REG1", "2010", "INV") => 1.0, at("REG2", "2000", "DAM") => 8.0]),                            # another item; a year not in T
        (pre * "CST_PVC", :parameter, vcat(w, ["SYSUC", "R", "C"]), [at("DAM", "REG1", "C4") => 9.0]),     # no DAM_STEP 'FX': stays
        (pre * "REG_WOBJ", :parameter, vcat(w, ["REG", "ITEM", "CUR"]),
         [at("REG1", "INV", "EUR") => 1.0, at("REG2", "DAM", "USD") => 5.0])]))                            # replaced by 0: no record
    return ReportState(dir; labels=String[], switches)
end
function rdam_vals(st, n)
    r = rpt_records(st, n)
    return Dict{Any,Any}(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end
# the same records, EPS as EPS, values to the rounding of `x**y` (G61)
rdam_same(a, b) = keys(a) == keys(b) && all(k -> (a[k] === :eps || b[k] === :eps) ? a[k] === b[k] : isapprox(a[k], b[k]; rtol=1e-12), keys(b))

# The cost curve by hand, for an emission q, base 10:
# - REG1 C1 (SIZE 'N' 4, LO 1, UP 2): q = 2 is free: (2^2-2^2)/20 = 0; q = 12: (10^2-4^2)/20 + (12^3-10^3)/(10^2*3)
const RDAM_C1 = 84 / 20 + 728 / 300
# - REG1 C2 (N 1, SIZE 'N' 5, TVOC 'N' 0.5), q = 8: 0.5*(5+5) + (8^2+(10^2-5^2)-5^2)/20 + (8+10)
const RDAM_C2 = 5 + 114 / 20 + 18
# - REG1 C3 (no base quantity): q = 7, all above 0: 7^1. REG1 C4 (SIZE 'N' 4): q = 6: (6^2-4^2)/20 = 1
# - REG2 C5 (N -1): q = 8: 0.5*(5-5) + (8^2-(10^2-5^2)-5^2)/20 - (8-10) = -1.8+2; q = 12: 0 + (12^2-10^2)/20 - (12-10) = 2.2-2
const RDAM_OBJ = Dict{Any,Any}(
    ("REG1", "2020", "C1", "EUR") => 2 * RDAM_C1, ("REG1", "2020", "C1", "USD") => 3 * RDAM_C1, ("REG1", "2010", "C2", "EUR") => RDAM_C2,
    ("REG1", "2010", "C3", "EUR") => 7.0, ("REG1", "2010", "C4", "EUR") => 5.0,
    ("REG2", "2020", "C1", "EUR") => :eps, ("REG2", "2010", "C5", "EUR") => 2.0, ("REG2", "2020", "C5", "EUR") => 2.0)
const RDAM_CST = Dict{Any,Any}(
    ("REG1", "2020", "C1") => 5 * RDAM_C1, ("REG1", "2010", "C2") => RDAM_C2, ("REG1", "2010", "C3") => 7.0, ("REG1", "2010", "C4") => 5.0,
    ("REG2", "2020", "C1") => :eps, ("REG2", "2010", "C5") => 2.0, ("REG2", "2020", "C5") => 2.0, ("REG1", "2020", "C3") => 1.0)
const RDAM_ACOST = Dict{Any,Any}(
    ("REG1", "2010", "INV") => 1.0, ("REG2", "2000", "DAM") => 8.0, ("REG1", "2010", "DAM") => RDAM_C2 + 12, ("REG1", "2020", "DAM") => 5 * RDAM_C1,
    ("REG2", "2010", "DAM") => 2.0, ("REG2", "2020", "DAM") => 2.0)
const RDAM_PVC = Dict{Any,Any}(
    ("DAM", "REG1", "C1") => 20 * RDAM_C1, ("DAM", "REG1", "C2") => 2 * RDAM_C2, ("DAM", "REG1", "C3") => 7.0 * 2 + 1.0 * 4,   # L46 is over T, not RXX
    ("DAM", "REG1", "C4") => 9.0, ("DAM", "REG2", "C1") => :eps, ("DAM", "REG2", "C5") => 4.0)
const RDAM_X, RDAM_Y = 2 * RDAM_C1 + 14, 2 * RDAM_C2                              # REG1, EUR: L48 and L49
const RDAM_WOBJ = Dict{Any,Any}(
    ("REG1", "INV", "EUR") => 1.0,
    ("REG1", "DAM", "EUR") => RDAM_X / (RDAM_X + RDAM_Y) * 50, ("REG1", "DAS", "EUR") => 50 - RDAM_X / (RDAM_X + RDAM_Y) * 50,
    ("REG1", "DAM-EXT+", "EUR") => RDAM_X + RDAM_Y + 2 * 5 - 50,                  # C4 is in L54 only
    ("REG1", "DAM-EXT+", "USD") => 0.5 * 3 * RDAM_C1,                             # no VAR_OBJ: no 'DAM', no 'DAS'
    ("REG2", "DAM", "EUR") => :eps, ("REG2", "DAS", "EUR") => 3.0, ("REG2", "DAM-EXT+", "EUR") => 4.0 - 3.0)   # EPS/4*3 is EPS

@testset "rpt_dam.mod L13-54 on a hand-made dump" begin
    st = rpt_dam!(rdam_state())
    @test rpt_dam_on(st)
    # L16: RTC is not restricted by the loop's R: (REG2,2010,C1) is in by REG1's USD; GBP is no region's currency
    @test rpt_set(st, "RXX").members == Set([("REG1", "2010", "C1"), ("REG1", "2020", "C1"), ("REG1", "2010", "C2"), ("REG1", "2010", "C3"),
                                             ("REG1", "2010", "C4"), ("REG1", "2010", "CM"), ("REG2", "2010", "C1"), ("REG2", "2020", "C1"),
                                             ("REG2", "2010", "C5"), ("REG2", "2020", "C5")])
    @test rdam_same(rdam_vals(st, "DAM_OBJ"), RDAM_OBJ)
    @test rdam_same(rdam_vals(st, "CST_DAM"), RDAM_CST)
    @test rdam_same(rdam_vals(st, "REG_ACOST"), RDAM_ACOST)
    @test rdam_same(rdam_vals(st, "CST_PVC"), RDAM_PVC)
    @test rdam_same(rdam_vals(st, "REG_WOBJ"), RDAM_WOBJ)
    # L13: the marginals of OBJDAM in a region's own currencies only; no record is made or lost, no level changes
    @test rpt_marginal(st, "VAR_OBJ").values == Dict(("REG1", "OBJINV", "EUR") => 0.3, ("REG2", "OBJDAM", "GBP") => 0.9)
    @test rpt_level(st, "VAR_OBJ").values == rpt_level(rdam_state(), "VAR_OBJ").values
    @test length(rpt_records(st, "VAR_OBJ").keys) == 4
    # the same with every marginal NA, as in a mixed-integer run (M1.6 change 24; L13 run on GAMS 54.6.1): the others stay NA
    sn = rdam_state()
    fill!(rpt_records(sn, "VAR_OBJ").special["marginal"], TIMES.Reference.SV_NA)
    rpt_dam!(sn)
    r = rpt_records(sn, "VAR_OBJ")
    @test Set(k for (k, s) in zip(r.keys, r.special["marginal"]) if s == TIMES.Reference.SV_NA) == Set([("REG1", "OBJINV", "EUR"), ("REG2", "OBJDAM", "GBP")])
    @test rdam_vals(run_reports!(rdam_state(); steps=[RPT_DAM_STEP]), "REG_WOBJ") == rdam_vals(st, "REG_WOBJ")
end

@testset "rpt_dam.mod: not included, the form with %SWP% = S, and what stops" begin
    # DAM_COST not DEFINED (rptmain.mod L38): nothing is written, RXX keeps its members
    st = rpt_dam!(rdam_state(on=false, switches=Dict("STAGES" => "YES")))
    @test !rpt_dam_on(st) && isempty(st.written) && rpt_set(st, "RXX").members == Set([("REG1", "2010", "C5")])
    one_(d) = Dict{Any,Any}(("1", k...) => x for (k, x) in d)
    st = rpt_dam!(rdam_state(s=true); prefix="S", index2="1")
    for (n, d) in (("SDAM_OBJ", RDAM_OBJ), ("SCST_DAM", RDAM_CST), ("SREG_ACOST", RDAM_ACOST), ("SCST_PVC", RDAM_PVC), ("SREG_WOBJ", RDAM_WOBJ))
        @test rdam_same(rdam_vals(st, n), one_(d))
    end
    @test_throws "both tags" rpt_dam!(rdam_state(); prefix="S")
    # L29: a negative base of `**` is an execution error in GAMS (G13): 1*(-3) + 0.5*2 = -2
    @test_throws DomainError rpt_dam!(rdam_state(net1=-3.0))
    @test_throws "region REG1, period 2010, commodity C1 has no value for currency EUR, with emissions of -2.0" rpt_dam!(rdam_state(net1=-3.0))
    for s in ("STAGES", "SENSIS", "SPINES")
        @test_throws "STAGES" rpt_dam!(rdam_state(switches=Dict(s => "yes")))
    end
    # L19-20 `$IF %CLI%==YES`, no quotes: capitals alone, blanks dropped; "yes " is the ordinary report (M1.5 change 26, the join)
    for v in ("YES", "YES ", " YES", "YES\t", "\tYES")
        @test_throws "CLI" rpt_dam!(rdam_state(switches=Dict("CLI" => v)))
    end
    for v in ("yes ", "NO")
        @test rdam_same(rdam_vals(rpt_dam!(rdam_state(switches=Dict("CLI" => v))), "DAM_OBJ"), RDAM_OBJ)
    end
    @test RPT_DAM_STEP[2] == "rptmain.mod L38; rpt_dam.mod L10-54"
end

# L25-39 for a member without DAM_COST: (REG2,2010,C1) is in RXX by REG1's USD alone (G135), with emissions of -3.
# GAMS does not evaluate the curve there (G136), unless DAM_OBJ has an old record of the member or a parameter of the curve
# has an EPS or infinite entry anywhere.
# Each state was run with rpt_dam.mod itself on GAMS 54.6.1 in this form or on a smaller state.
@testset "rpt_dam.mod L25-39: negative emissions in a row with no cost in its region's currencies" begin
    neg = "VAR_COMNET" => Any[("REG2", "2010", "C1", "S1") => (-3.0, 0.0)]
    old = "DAM_OBJ" => Any[("REG2", "2010", "C1", "EUR") => 9.0]
    # not evaluated: the values are those of the state with emissions of 6
    st = rpt_dam!(rdam_state(more=Dict(neg)))
    @test ("REG2", "2010", "C1") in rpt_set(st, "RXX")
    for (n, d) in (("DAM_OBJ", RDAM_OBJ), ("CST_DAM", RDAM_CST), ("REG_ACOST", RDAM_ACOST), ("CST_PVC", RDAM_PVC), ("REG_WOBJ", RDAM_WOBJ))
        @test rdam_same(rdam_vals(st, n), d)
    end
    @test rdam_same(rdam_vals(rpt_dam!(rdam_state(s=true, more=Dict(neg)); prefix="S", index2="1"), "SDAM_OBJ"), Dict{Any,Any}(("1", k...) => x for (k, x) in RDAM_OBJ))
    # an old record of DAM_OBJ for the member: evaluated; for another member: not
    @test_throws "region REG2, period 2010, commodity C1" rpt_dam!(rdam_state(more=Dict(neg, old)))
    @test !haskey(rdam_vals(rpt_dam!(rdam_state(more=Dict(old))), "DAM_OBJ"), ("REG2", "2010", "C1", "EUR"))
    @test rdam_vals(rpt_dam!(rdam_state(more=Dict(neg, "DAM_OBJ" => Any[("REG2", "2020", "C1", "EUR") => 9.0]))), "DAM_OBJ") == rdam_vals(st, "DAM_OBJ")
    # an EPS or infinite entry, here at labels the statement never reads: evaluated, and an execution error
    for (n, k) in (("CST_DAM", ("REG1", "2020", "CM")), ("DAM_TVOC", ("REG1", "2000", "C1", "FX")), ("DAM_SIZE", ("REG1", "2010", "C3", "FX")),
                   ("DAM_ELAST", ("REG1", "CM", "FX")), ("DAM_TQTY", ("REG1", "2000", "CM"))), x in (:eps, Inf)
        @test_throws "region REG2, period 2010, commodity C1" rpt_dam!(rdam_state(more=Dict(neg, n => Any[k => x])))
        @test rdam_same(rdam_vals(rpt_dam!(rdam_state(more=Dict(old, n => Any[k => x]))), "DAM_OBJ"), RDAM_OBJ)        # emissions of 6: 0 times the curve
    end
    # CST_DAM as L22 leaves it: EPS emissions of another row count
    @test_throws DomainError rpt_dam!(rdam_state(more=Dict("VAR_COMNET" => Any[neg.second[1], ("REG1", "2010", "C3", "S1") => (:eps, 0.0)])))
    # a DAM_COST entry in the region's own currency is evaluated, EPS too; an EPS in DAM_COST elsewhere (the base state has one) is not enough
    @test_throws DomainError rpt_dam!(rdam_state(more=Dict(neg, "DAM_COST" => Any[("REG2", "2010", "C1", "EUR") => :eps])))
end

@testset "rpt_dam.mod L24, L49, L51: an EPS 'N' elasticity, 'N' without DAM_STEP 'FX', a negative sum" begin
    # L24: with DAM_ELAST 'N' EPS the emissions are those of VAR_COMPRD: (8^2-4^2)/20 = 2.4 in place of (6^2-4^2)/20.
    # L49: C4 has no DAM_STEP 'FX', so its 5*2.4 = 12 is in 'DAM-EXT+' alone.
    st = rpt_dam!(rdam_state(more=Dict("DAM_ELAST" => Any[("REG1", "C4", "N") => :eps], "VAR_COMPRD" => Any[("REG1", "2010", "C4", "S1") => (8.0, 0.0)])))
    @test rdam_vals(st, "DAM_OBJ")[("REG1", "2010", "C4", "EUR")] ≈ 12 rtol = 1e-12
    w = rdam_vals(st, "REG_WOBJ")
    @test w[("REG1", "DAM", "EUR")] ≈ RDAM_WOBJ[("REG1", "DAM", "EUR")] rtol = 1e-12
    @test w[("REG1", "DAS", "EUR")] ≈ RDAM_WOBJ[("REG1", "DAS", "EUR")] rtol = 1e-12
    @test w[("REG1", "DAM-EXT+", "EUR")] ≈ RDAM_X + RDAM_Y + 2 * 12 - 50 rtol = 1e-12
    # L51: REG2's C1 costs -5*(6^2-4^2)/20 = -5, 'DAS' is 4: the sum of -1 is not above 0, so 'DAM' has no record
    w = rdam_vals(rpt_dam!(rdam_state(more=Dict("DAM_COST" => Any[("REG2", "2020", "C1", "EUR") => -5.0]))), "REG_WOBJ")
    @test !haskey(w, ("REG2", "DAM", "EUR")) && w[("REG2", "DAS", "EUR")] == 3.0
    @test w[("REG2", "DAM-EXT+", "EUR")] ≈ -4 rtol = 1e-12
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rpt_dam! on postsolve/ against final/ (layer 4): $ref" begin
            fin = joinpath(ref, "final")
            f = load_dump(fin)
            st = run_reports!(postsolve_state(ref); steps=[RPTLITE_STEP, RPTLITE_FLOWS_STEP])
            # what rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt leave (as in test_rpt_rptmisc2.jl)
            l, pa = rpt_level(st, "VAR_NCAP"), rpt_param(st, "NCAP_PASTI")
            d = Dict{NTuple{3,String},Float64}()
            for k in rpt_set(st, "RTP").keys                 # rpt_obj.rpt L12
                x = gv(l, k) + gv(pa, k)
                iszero(x) || (d[k] = x.v)
            end
            rpt_put!(st, "RTP_CAPVL", GamsParam{3}("RTP_CAPVL", collect(keys(d)), d))
            rpt_put!(st, "NCAP_YES", GamsSet(read_symbol(f, "NCAP_YES")))
            rpt_put!(st, "COEF_OBJINV", GamsParam(read_symbol(f, "COEF_OBJINV")))
            rpt_put_attr!(st, "VAR_NCAP", "marginal", TIMES._column_param("VAR_NCAP", read_symbol(f, "VAR_NCAP"), "marginal"))
            rpt_put_attr!(st, "VAR_SCAP", "level", TIMES._column_param("VAR_SCAP", read_symbol(f, "VAR_SCAP"), "level"))
            run_reports!(st; steps=[RPTMISC_STEP_1, RPTMISC_STEP_2])
            # the items of the other reports (M1.6 changes 6, 7 and 11), from final/, without the damage items
            for (n, i) in (("REG_ACOST", 3), ("CST_PVC", 1), ("REG_WOBJ", 2))
                v = filter(p -> !(uppercase(p.first[i]) in ("DAM", "DAS", "DAM-EXT+")), TIMES._column_param(n, read_symbol(f, n), "value").values)   # NA in a mixed-integer run
                rpt_put!(st, n, GamsParam{3}(n, collect(keys(v)), v))
            end
            run_reports!(st; steps=[RPT_DAM_STEP])
            for rtol in (1e-6, 1e-14)                      # 1e-14: the last digits of `x**y` (G61)
                stat = Dict(x.name => x.status for x in layer4(st, fin; rtol).symbols)
                @test all(n -> stat[n] in (:pass, :unchanged), ["VAR_OBJ", "RXX", "CST_DAM", "DAM_OBJ", "REG_ACOST", "CST_PVC", "REG_WOBJ"])
            end
        end
    end
end
