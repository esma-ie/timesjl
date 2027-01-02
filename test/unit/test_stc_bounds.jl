# M1.3 change 74d: the bounds of a stochastic model, the %STAGES% lines of bndmain.mod, bnd_set.mod, bnd_cum.mod,
# bnd_ucw.mod and bnd_ucv.mod, v4.9.8 (src/ext/stc/bounds.jl; the shared statements with their SOW tags in
# src/model/bndmain.jl).
#
# In CI: each statement on demo12_stc (stage 1 to 2015, SOWs 1 to 3 from 2020) and demo12_stc3, taken from their input
# fixtures to the coef checkpoint by TIMES.jl's own steps, with the limits set by hand and the bounds worked out by
# hand from the GAMS text. Most of these statements are reached by no crafted case.
# With TIMESJL_STC_REFERENCE set (one or more folders, separated by `:`, that hold the v4.9.8 references
# TIMES_Demo-demo12_stc*; each case may be in any of them, and is checked in each that has it): (1) the data statements from GAMS's coef dump against its pre-solve dump; (2) the whole
# bound table against the variable records of the pre-solve dump, both ways; (3) the bounds of every VAS_ column of
# GAMS's matrix (CONVERT export), and every term of its ES_CUMFLO rows (eqcumflo.mod L44). With TIMESJL_STC_WHOLE_LP=1 as well: the whole LP (`compare_lp`), for when the
# stochastic objective (change 74c) is in.

using TIMES: TimesModel, DumpData, PRESOLVE_STEPS, stages_stc!, sow_tags, mod_vars_stc!, gvalues, gmembers, gput!, gput_scalar!,
             GNum, GEPS, BoundTable, bounds, bndmain, bnd_act!, bnd_flo!, bnd_ncap_cap!, bnd_com!, bnd_cum!, bnd_ucw!, bnd_cap_stc!,
             bnd_cum_flo, bnd_cum_com, bnd_cum_flo_stc, bnd_cum_com_stc, bnd_cum_data_stc!, bnd_ucw_data_stc!, bnd_cum_data!, bnd_ucw_data!
import JuMP

const BST_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "NO", "XTQA" => "YES")

"demo12_<case> at the coef checkpoint by TIMES.jl's own steps, with the stochastic tags and the VAS_ variables."
function bst_state(case)
    tm = TimesModel(joinpath(FIXTURES, "demo12_" * case * "_input"); switches=copy(BST_SWITCHES))
    for (_, n, f) in PRESOLVE_STEPS
        n == "coef_cpt" && break
        n == "prep_ext" && (tm.switches["STAGES"] = "YES")
        f(tm)
    end
    stages_stc!(tm)
    tags = sow_tags(tm.data, tm.switches)
    foreach(f -> setfield!(tm.tags, f, getfield(tags, f)), fieldnames(typeof(tags)))
    mod_vars_stc!(tm)
    return tm
end
bst_put!(tm, n, kv...) = gput!(tm, n, Dict(k => Float64(v) for (k, v) in kv))
"The records of family `f` in the table, as key => (lower, upper)."
bst_recs(bt, f) = get(bt.recs, f, Dict{Tuple,Tuple{Float64,Float64}}())

@testset "stochastic bounds" begin
tm = bst_state("stc")

@testset "the shared statements: one bound per SOW of the period (bnd_act.mod L18, bnd_flo.mod L26, L35, bndmain.mod L42, L59)" begin
    @test tm.tags.sw_t["2015"] == ["1"] && sort(tm.tags.sw_t["2030"]) == ["1", "2", "3"]
    # bndmain.mod L46: a bound of 2015 for SOW 1 alone, one of 2030 for the three
    old = gvalues(tm, "NCAP_BND", 4)
    bst_put!(tm, "NCAP_BND", ("REG1", "2015", "ELCNNNUC01", "UP") => 7, ("REG1", "2030", "ELCNNNUC01", "LO") => 1)
    bt = bnd_ncap_cap!(BoundTable(), tm)
    nuc = Dict(k => v for (k, v) in bst_recs(bt, "VAS_NCAP") if k[1] == "REG1" && k[3] == "ELCNNNUC01" && k[2] in ("2015", "2030"))
    @test nuc[("REG1", "2015", "ELCNNNUC01", "1")] == (0.0, 7.0) && !haskey(nuc, ("REG1", "2015", "ELCNNNUC01", "2"))
    @test all(nuc[("REG1", "2030", "ELCNNNUC01", w)] == (1.0, Inf) for w in ("1", "2", "3"))
    @test !haskey(bt.recs, "VAR_NCAP")
    gput!(tm, "NCAP_BND", old)
    # bndmain.mod L59 has no SW_T: every SOW, also in 2005
    oc, od = gmembers(tm, "RCS_COMPRD", 5), gmembers(tm, "RHS_COMPRD", 4)
    (r, t, c, s) = first(k for k in sort!(collect(gmembers(tm, "RTCS_VARC", 4))) if k[2] == "2005")
    gput!(tm, "RCS_COMPRD", Set([(r, t, c, s, "FX")])); gput!(tm, "RHS_COMPRD", Set{NTuple{4,String}}())
    bt = bnd_com!(BoundTable(), tm)
    @test bst_recs(bt, "VAS_COMPRD") == Dict((r, t, c, s, w) => (0.0, 0.0) for w in ("1", "2", "3"))
    gput!(tm, "RCS_COMPRD", oc); gput!(tm, "RHS_COMPRD", od)
end

@testset "bnd_set.mod L31-33: S_CAP_BND after CAP_BND" begin
    P = "ELCNNNUC01"
    cap(bt) = Dict((k[2], k[4]) => v for (k, v) in bst_recs(bt, "VAS_CAP") if k[1] == "REG1" && k[3] == P)
    old = gvalues(tm, "CAP_BND", 4)
    gput!(tm, "CAP_BND", Dict{NTuple{4,String},Float64}())
    # stc.dd: UP 2 (2030) and 4 (2050) for SOW 3
    @test cap(bnd_ncap_cap!(BoundTable(), tm)) == Dict(("2030", "3") => (0.0, 2.0), ("2050", "3") => (0.0, 4.0))
    bst_put!(tm, "CAP_BND", ("REG1", "2030", P, "UP") => 9, ("REG1", "2050", P, "FX") => 5)
    bst_put!(tm, "S_CAP_BND",
             ("REG1", "2030", P, "UP", "1", "3") => 2, ("REG1", "2030", P, "LO", "1", "2") => 1,
             ("REG1", "2030", P, "UP", "2", "1") => 77,                       # stage 2: not read
             ("REG1", "2015", P, "UP", "1", "2") => 88,                       # SOW 2 is not alive in 2015
             ("REG1", "0", P, "UP", "1", "1") => 99,                          # the flag year is no milestone
             ("REG1", "2050", P, "UP", "1", "1") => 6,                        # an UP after the deterministic FX: lower bound stays
             ("REG1", "2050", P, "FX", "1", "2") => 3, ("REG1", "2050", P, "UP", "1", "2") => 8,   # FX last
             ("REG1", "2050", P, "UP", "1", "3") => 0)                        # an EPS record is a bound of 0
    bt = bnd_ncap_cap!(BoundTable(), tm)
    @test cap(bt) == Dict(("2030", "1") => (0.0, 9.0), ("2030", "2") => (1.0, 9.0), ("2030", "3") => (0.0, 2.0),
                          ("2050", "1") => (5.0, 6.0), ("2050", "2") => (3.0, 3.0), ("2050", "3") => (5.0, 0.0))
    @test bt.eps["VAS_CAP"][("REG1", "2050", P, "3")] == (false, true)
    # RTP controls the statement
    rtp = gmembers(tm, "RTP", 3)
    gput!(tm, "RTP", filter(!=(("REG1", "2030", P)), rtp))
    @test !any(k -> k[1] == "2030", keys(cap(bnd_ncap_cap!(BoundTable(), tm))))
    gput!(tm, "RTP", rtp); gput!(tm, "CAP_BND", old)
end

@testset "bnd_cum.mod on S_FLO_CUM: L12, L16 and the bounds L23-24" begin
    R, P, C = "REG1", "MINCOA1", "ACT"
    f(y, ll, b, j, w) = (R, P, C, y, ll, b, j, w)
    ofc, osc = gvalues(tm, "FLO_CUM", 6), gvalues(tm, "S_FLO_CUM", 8)
    # the deterministic limit gives no bound of its own; its modifier N multiplies every SOW's (N + 1 = 0.75)
    bst_put!(tm, "FLO_CUM", (R, P, C, "2010", "2050", "UP") => 500, (R, P, C, "2010", "2050", "N") => -0.25,
             (R, P, C, "2020", "2050", "FX") => 600, (R, P, C, "2030", "2050", "UP") => -4)
    bst_put!(tm, "S_FLO_CUM", f("2010", "2050", "UP", "1", "1") => 100, f("2010", "2050", "LO", "1", "1") => -5,
             f("2010", "2050", "FX", "1", "2") => 40, f("2010", "2050", "UP", "1", "2") => 70, f("2010", "2050", "UP", "1", "3") => 0,
             f("2005", "2050", "LO", "1", "3") => 30,
             f("2010", "2050", "UP", "2", "2") => 9, f("2010", "2050", "LO", "2", "2") => -9)
    s = bnd_cum_flo_stc(tm)
    @test s == Dict(f("2010", "2050", "UP", "1", "1") => 100.0,                                    # L12: the negative LO is gone
                    f("2010", "2050", "LO", "1", "2") => 40.0, f("2010", "2050", "UP", "1", "2") => 40.0,   # L16: FX gives LO and UP
                    f("2010", "2050", "UP", "1", "3") => 0.0, f("2005", "2050", "LO", "1", "3") => 30.0,
                    f("2010", "2050", "UP", "2", "2") => 9.0, f("2010", "2050", "LO", "2", "2") => -9.0)    # stage 2 untouched
    # FLO_CUM itself keeps its FX and its negative limit: L12 and L16 are not its statements here
    d = bnd_cum_flo(tm)
    @test d[(R, P, C, "2020", "2050", "FX")] == GNum(600.0) && !haskey(d, (R, P, C, "2020", "2050", "UP"))
    @test d[(R, P, C, "2030", "2050", "UP")] == GNum(-4.0)
    gput!(tm, "S_FLO_CUM", s)
    bt = bnd_cum!(BoundTable(), tm)
    v(y, w) = (R, P, C, y, "2050", w)
    @test Set(keys(bst_recs(bt, "VAS_CUMFLO"))) == Set([v("2010", "1"), v("2010", "2"), v("2010", "3"), v("2005", "3")])
    b = bst_recs(bt, "VAS_CUMFLO")
    @test b[v("2010", "1")] == (0.0, 7.5) && b[v("2010", "2")] == (3.0, 3.0) && b[v("2010", "3")] == (0.0, 0.0)   # x/10*0.75
    @test b[v("2005", "3")] == (3.0, Inf)
    @test bt.eps["VAS_CUMFLO"] == Dict(v("2010", "3") => (false, true))
    gput!(tm, "FLO_CUM", ofc); gput!(tm, "S_FLO_CUM", osc)
end

@testset "bnd_cum.mod on S_COM_CUM: L30, L31, L38 and the bounds L39-40" begin
    c(v, y, ll, b, j, w) = ("REG1", v, y, ll, "TRACO2", b, j, w)
    names = (("COM_CUM", 6), ("S_COM_CUM", 8), ("COM_BNDNET", 5))
    old = [(n, gvalues(tm, n, k)) for (n, k) in names]; orc = gmembers(tm, "RC_CUMCOM", 5)
    rc(v, y, ll) = ("REG1", v, y, ll, "TRACO2")
    gput!(tm, "RC_CUMCOM", Set([rc("NET", "2010", "2050"), rc("PRD", "2010", "2050"), rc("NET", "2060", "2070")]))
    bst_put!(tm, "COM_CUM", (rc("NET", "2010", "2050")..., "FX") => 3e6)
    bst_put!(tm, "COM_BNDNET", ("REG1", "2030", "TRACO2", "ANNUAL", "LO") => -1)     # only NET may be negative
    bst_put!(tm, "S_COM_CUM", c("NET", "2010", "2050", "UP", "1", "1") => 2e6, c("NET", "2010", "2050", "FX", "1", "2") => 4e6,
             c("NET", "2010", "2050", "UP", "3", "3") => 5e6, c("PRD", "2010", "2050", "UP", "1", "3") => 6e6,
             c("NET", "2060", "2070", "UP", "1", "1") => 7e6)
    s = bnd_cum_com_stc(tm)
    @test s[c("NET", "2010", "2050", "LO", "1", "2")] == 4e6 == s[c("NET", "2010", "2050", "UP", "1", "2")]     # L30
    @test !haskey(s, c("NET", "2010", "2050", "FX", "1", "2"))
    # L31: EPS for the three bound types and the three SOWs of a range that starts after the horizon (MIYR_VL, 2052)
    @test all(s[c("NET", "2060", "2070", b, "1", w)] == 0.0 for b in ("LO", "UP", "FX"), w in ("1", "2", "3"))
    # L38: -INF for the SOWs without a LO, for NET and not for PRD
    @test s[c("NET", "2010", "2050", "LO", "1", "1")] == -Inf == s[c("NET", "2010", "2050", "LO", "1", "3")]
    @test !any(k -> k[2] == "PRD" && k[6] == "LO", keys(s))
    @test s[c("NET", "2010", "2050", "UP", "3", "3")] == 5e6 && length(s) == 2 + 9 + 2 + 1 + 1 + 1
    # COM_CUM keeps its FX (L30), gets no EPS (L31) and no -INF (L38); the range still leaves RC_CUMCOM
    d, rcc = bnd_cum_com(tm)
    @test d == Dict((rc("NET", "2010", "2050")..., "FX") => GNum(3e6)) && rcc == Set([rc("NET", "2010", "2050"), rc("PRD", "2010", "2050")])
    gput!(tm, "S_COM_CUM", s)
    bst_put!(tm, "COM_CUM", (rc("NET", "2010", "2050")..., "N") => -0.5, (rc("PRD", "2010", "2050")..., "LO") => 1e6)   # this LO: no bound
    bt = bnd_cum!(BoundTable(), tm)
    @test !haskey(bt.recs, "VAR_CUMCOM")
    b = bst_recs(bt, "VAS_CUMCOM")
    v(k, y, ll, w) = ("REG1", "TRACO2", k, y, ll, w)
    @test b == Dict(v("NET", "2010", "2050", "1") => (-Inf, 1000.0), v("NET", "2010", "2050", "2") => (2000.0, 2000.0),   # x/1000*0.5
                    v("NET", "2010", "2050", "3") => (-Inf, Inf), v("PRD", "2010", "2050", "3") => (0.0, 6000.0),
                    (v("NET", "2060", "2070", w) => (0.0, 0.0) for w in ("1", "2", "3"))...)
    foreach(((n, x),) -> gput!(tm, n, x), old); gput!(tm, "RC_CUMCOM", orc)
    # both tables through the one call, twice: the second changes nothing while RC_CUMCOM is unchanged
    bnd_cum_data_stc!(tm); a = gvalues(tm, "S_FLO_CUM", 8), gvalues(tm, "S_COM_CUM", 8)
    bnd_cum_data_stc!(tm)
    @test a == (gvalues(tm, "S_FLO_CUM", 8), gvalues(tm, "S_COM_CUM", 8))
    # L31 is `YEARVAL(LL)>MIYR_VL`: a range that starts in the year MIYR_VL itself stays, the next year's does not
    @test TIMES.gscalar(tm, "MIYR_VL") == 2052
    gput!(tm, "RC_CUMCOM", Set([rc("PRD", "2052", "2070"), rc("PRD", "2053", "2070")]))
    bst_put!(tm, "S_COM_CUM", c("PRD", "2052", "2070", "UP", "1", "1") => 3e6, c("PRD", "2053", "2070", "UP", "1", "1") => 4e6)
    gone = Dict(c("PRD", "2053", "2070", b, "1", w) => 0.0 for b in ("LO", "UP", "FX"), w in ("1", "2", "3"))
    @test bnd_cum_com_stc(tm) == merge(gone, Dict(c("PRD", "2052", "2070", "UP", "1", "1") => 3e6))
    @test bnd_cum_com(tm)[2] == Set([rc("PRD", "2052", "2070")])
    # once L31 has taken the range out of RC_CUMCOM, a second pass finds its EPS under FX and clears it (L30)
    bnd_cum_data_stc!(tm); gput!(tm, "RC_CUMCOM", bnd_cum_com(tm)[2]); bnd_cum_data_stc!(tm)
    @test !any(k -> k[6] == "FX", keys(gvalues(tm, "S_COM_CUM", 8)))
    @test all(gvalues(tm, "S_COM_CUM", 8)[c("PRD", "2053", "2070", b, "1", w)] == 0.0 for b in ("LO", "UP"), w in ("1", "2", "3"))
    foreach(((n, x),) -> gput!(tm, n, x), old); gput!(tm, "RC_CUMCOM", orc)
end

@testset "bnd_ucw.mod L12, bnd_ucv.mod L29-31 and L48-54: the slacks of the user constraints" begin
    N, M = "AU_NUC_MaxCAP", "OBJ1"                          # two members of UC_N; every set that reads them is by hand
    par = (("UC_RHS", 2), ("UC_RHSR", 3), ("UC_RHST", 3), ("UC_RHSRT", 4), ("UC_RHSTS", 4), ("UC_RHSRTS", 5))
    for (n, k) in par
        gput!(tm, n, Dict{NTuple{k,String},Float64}()); gput!(tm, "S_" * n, Dict{NTuple{k + 2,String},Float64}())
    end
    clear!() = foreach(((n, k),) -> (gput!(tm, n, Dict{NTuple{k,String},Float64}()); gput!(tm, "S_" * n, Dict{NTuple{k + 2,String},Float64}())), par)
    T = ("2005", "2010", "2015", "2020", "2030", "2050")
    gput!(tm, "UC_ON", Set([("REG1", N), ("REG2", N)]))
    gput!(tm, "UC_T_EACH", Set((r, N, t) for r in ("REG1", "REG2"), t in T)); gput!(tm, "UC_T_SUCC", Set{NTuple{3,String}}())
    gput!(tm, "SUC_L", Dict{NTuple{2,String},Float64}()); gput_scalar!(tm, "SW_PHASE", 0.0)
    b(f) = bst_recs(bnd_ucw!(BoundTable(), tm), f)
    W = ("1", "2", "3")
    # no period: every SOW; the uncertain values second, `\$=` leaves a SOW without one its deterministic bound
    bst_put!(tm, "UC_RHS", (N, "UP") => 5, (M, "UP") => 6)                     # M is not in UC_ON
    bst_put!(tm, "S_UC_RHS", (N, "UP", "1", "2") => 8, (N, "LO", "1", "3") => 2, (N, "UP", "2", "1") => 66)
    @test b("VAS_UC") == Dict((N, "1") => (-Inf, 5.0), (N, "2") => (-Inf, 8.0), (N, "3") => (2.0, 5.0))
    clear!()
    bst_put!(tm, "UC_RHSR", ("REG1", N, "LO") => 1, ("REG1", M, "LO") => 1)
    bst_put!(tm, "S_UC_RHSR", ("REG1", N, "FX", "1", "1") => 4, ("REG2", N, "UP", "1", "3") => 0)
    @test b("VAS_UCR") == Dict((N, "REG1", "1") => (4.0, 4.0), (N, "REG1", "2") => (1.0, Inf), (N, "REG1", "3") => (1.0, Inf),
                               (N, "REG2", "3") => (-Inf, 0.0))
    clear!()
    # a period: the SOWs of the period
    bst_put!(tm, "UC_RHSRT", ("REG1", N, "2015", "UP") => 7, ("REG1", N, "2020", "UP") => 9)
    bst_put!(tm, "S_UC_RHSRT", ("REG1", N, "2020", "UP", "1", "1") => 60, ("REG1", N, "2015", "UP", "1", "2") => 61)
    @test b("VAS_UCRT") == Dict((N, "REG1", "2015", "1") => (-Inf, 7.0), (N, "REG1", "2020", "1") => (-Inf, 60.0),
                                (N, "REG1", "2020", "2") => (-Inf, 9.0), (N, "REG1", "2020", "3") => (-Inf, 9.0))
    # SUC_L 1 (a dynamic constraint of the LHS type): the SOWs of the next period, the variable and the value at their own.
    # 2015 takes the three SOWs of 2020, and the uncertain value of SOW 2 with them; 2050 has no next period
    bst_put!(tm, "SUC_L", ("REG1", N) => 1)
    bst_put!(tm, "UC_RHSRT", ("REG1", N, "2010", "UP") => 6, ("REG1", N, "2015", "UP") => 7, ("REG1", N, "2050", "UP") => 9)
    @test b("VAS_UCRT") == Dict((N, "REG1", "2010", "1") => (-Inf, 6.0), (N, "REG1", "2015", "1") => (-Inf, 7.0),
                                (N, "REG1", "2015", "2") => (-Inf, 61.0), (N, "REG1", "2015", "3") => (-Inf, 7.0),
                                (N, "REG1", "2020", "1") => (-Inf, 60.0))
    # a period only UC_T_SUCC has (bnd_ucw.mod L14), and one neither has
    gput!(tm, "UC_T_EACH", Set{NTuple{3,String}}()); gput!(tm, "UC_T_SUCC", Set([("REG1", N, "2010")]))
    @test b("VAS_UCRT") == Dict((N, "REG1", "2010", "1") => (-Inf, 6.0))
    gput!(tm, "UC_T_EACH", Set((r, N, t) for r in ("REG1", "REG2"), t in T)); gput!(tm, "UC_T_SUCC", Set{NTuple{3,String}}())
    clear!()
    # LOOP(R, ..): REG1 (SUC_L 1) gives 2015 the SOWs of 2020, REG2 (SUC_L 0) SOW 1; a SOW from either region has the bound
    bst_put!(tm, "UC_RHST", (N, "2015", "LO") => 3, (N, "2050", "LO") => 4)
    bst_put!(tm, "S_UC_RHST", (N, "2015", "UP", "1", "3") => 5)
    @test b("VAS_UCT") == Dict((N, "2015", "1") => (3.0, Inf), (N, "2015", "2") => (3.0, Inf), (N, "2015", "3") => (3.0, 5.0),
                               ((N, "2050", w) => (4.0, Inf) for w in W)...)
    gput!(tm, "UC_ON", Set([("REG1", N)]))                  # without REG2: no bound in the last period
    @test Set(keys(b("VAS_UCT"))) == Set((N, "2015", w) for w in W)
    gput!(tm, "UC_ON", Set([("REG2", N)]))                  # without REG1: the SOWs of the period itself
    @test Set(keys(b("VAS_UCT"))) == Set([(N, "2015", "1"), ((N, "2050", w) for w in W)...])
    gput!(tm, "UC_ON", Set([("REG1", N), ("REG2", N)])); gput!(tm, "SUC_L", Dict{NTuple{2,String},Float64}())
    clear!()
    bst_put!(tm, "UC_RHSTS", (N, "2020", "ANNUAL", "FX") => 2)
    bst_put!(tm, "S_UC_RHSTS", (N, "2020", "ANNUAL", "FX", "1", "2") => 3)
    bst_put!(tm, "UC_RHSRTS", ("REG2", N, "2020", "ANNUAL", "LO") => 1)
    bst_put!(tm, "S_UC_RHSRTS", ("REG2", N, "2020", "ANNUAL", "UP", "1", "3") => 9)
    @test b("VAS_UCTS") == Dict((N, "2020", "ANNUAL", "1") => (2.0, 2.0), (N, "2020", "ANNUAL", "2") => (3.0, 3.0), (N, "2020", "ANNUAL", "3") => (2.0, 2.0))
    @test b("VAS_UCRTS") == Dict((N, "REG2", "2020", "ANNUAL", "1") => (1.0, Inf), (N, "REG2", "2020", "ANNUAL", "2") => (1.0, Inf),
                                 (N, "REG2", "2020", "ANNUAL", "3") => (1.0, 9.0))
    # the order of the statements: LO, UP, FX of UC_RHS* (bnd_ucv.mod L29-31), then LO, UP, FX of S_UC_RHS* (L50-52). So FX
    # wins over LO and UP of its own table, and an uncertain LO or UP comes after a deterministic FX; for each of the six
    for (par, var, x, y) in (("UC_RHS", "VAS_UC", (N,), (N,)), ("UC_RHSR", "VAS_UCR", ("REG1", N), (N, "REG1")),
                             ("UC_RHST", "VAS_UCT", (N, "2020"), (N, "2020")), ("UC_RHSRT", "VAS_UCRT", ("REG1", N, "2020"), (N, "REG1", "2020")),
                             ("UC_RHSTS", "VAS_UCTS", (N, "2020", "ANNUAL"), (N, "2020", "ANNUAL")),
                             ("UC_RHSRTS", "VAS_UCRTS", ("REG1", N, "2020", "ANNUAL"), (N, "REG1", "2020", "ANNUAL")))
        clear!()
        bst_put!(tm, par, (x..., "LO") => 1, (x..., "UP") => 9, (x..., "FX") => 5)
        bst_put!(tm, "S_" * par, (x..., "LO", "1", "2") => 2, (x..., "UP", "1", "2") => 8, (x..., "FX", "1", "2") => 6,
                 (x..., "UP", "1", "3") => 7)
        @test b(var) == Dict((y..., "1") => (5.0, 5.0), (y..., "2") => (6.0, 6.0), (y..., "3") => (5.0, 7.0))
    end
    clear!()
    bst_put!(tm, "UC_RHSTS", (N, "2020", "ANNUAL", "FX") => 2)
    bst_put!(tm, "S_UC_RHSTS", (N, "2020", "ANNUAL", "FX", "1", "2") => 3)
    # L48: no uncertain value in phase -2
    gput_scalar!(tm, "SW_PHASE", -2.0)
    @test b("VAS_UCTS")[(N, "2020", "ANNUAL", "2")] == (2.0, 2.0)
    gput_scalar!(tm, "SW_PHASE", 0.0)

    @testset "the count of the deviation bounds (bnd_ucv.mod L40-43, bnd_ucw.mod L23-25)" begin
        sc(n) = get(gvalues(tm, n, 0), (), nothing)
        function phase(parm; phase0=-9.0, rhs=(), srhs=())
            clear!(); bst_put!(tm, "UC_RHSRT", (("REG1", N, "2020", "UP") => 1), rhs...)
            bst_put!(tm, "S_UC_RHSRT", ("REG1", N, "2020", "UP", "1", "1") => 1, srhs...)
            foreach(((n, x),) -> gput_scalar!(tm, n, x), (("SW_PARM", parm), ("SW_PHASE", phase0), ("CNT", 0.0)))
            bnd_ucw_data_stc!(tm)
            return sc("CNT"), sc("SW_PHASE"), sc("SW_PARM")
        end
        D(t, x) = ("REG1", N, t, "N") => x
        S(t, j, w, x) = ("REG1", N, t, "N", j, w) => x
        @test phase(0.0) == (nothing, -1.0, nothing)                                          # none: SW_PARM 0
        @test phase(0.0; rhs=(D("2020", 0.1), D("2030", -1), D("2015", 0))) == (2.0, -1.0, 2.0)   # not the negative one; EPS counts
        @test phase(0.0; srhs=(S("2020", "1", "2", 0.1), S("2020", "2", "2", 0.1), S("2020", "1", "3", -1), S("0", "1", "1", 1))) == (1.0, -1.0, 2.0)
        @test phase(0.0; srhs=(S("2020", "1", "9", 0.1),)) == (nothing, -1.0, nothing)        # W is the set SOW: 9 is no member
        @test phase(3.0; rhs=(D("2020", 0.1),)) == (0.0, -1.0, -2.0)                          # L24: CNT is EPS, SW_PARM -2
        @test phase(3.0) == (nothing, -1.0, nothing)
        @test phase(3.0; phase0=0.0, rhs=(D("2020", 0.1),)) == (nothing, nothing, 3.0)        # only in phase -9
        # L41 and L42 for each of the six families alone, then all together
        fams = (("UC_RHS", (N, "N")), ("UC_RHSR", ("REG1", N, "N")), ("UC_RHST", (N, "2020", "N")), ("UC_RHSRT", ("REG1", N, "2020", "N")),
                ("UC_RHSTS", (N, "2020", "ANNUAL", "N")), ("UC_RHSRTS", ("REG1", N, "2020", "ANNUAL", "N")))
        function counted(det, unc)
            clear!()
            foreach(((n, k),) -> bst_put!(tm, n, k => 0.1), det)
            foreach(((n, k),) -> bst_put!(tm, "S_" * n, (k..., "1", "2") => 0.1, (k..., "1", "3") => 0), unc)
            foreach(((n, x),) -> gput_scalar!(tm, n, x), (("SW_PARM", 0.0), ("SW_PHASE", -9.0), ("CNT", 0.0)))
            bnd_ucw_data_stc!(tm)
            return sc("CNT"), sc("SW_PARM")
        end
        for f in fams
            @test counted((f,), ()) == (1.0, 2.0)                                             # L41
            @test counted((), (f,)) == (2.0, 2.0)                                             # L42: two SOWs, one of them EPS
        end
        @test counted(fams, fams) == (18.0, 2.0)
        # a SENSIS run: the same, without L24 (case-exact)
        tm.switches["STAGES"] = "NO"; tm.switches["SENSIS"] = "YES"; tm.tags.stochastic = false
        @test phase(3.0; rhs=(D("2020", 0.1),)) == (1.0, -1.0, 2.0)
        # a deterministic run: nothing
        tm.switches["SENSIS"] = "NO"
        @test phase(3.0; rhs=(D("2020", 0.1),)) == (nothing, -9.0, 3.0)
        tm.switches["STAGES"] = "YES"; tm.tags.stochastic = true
    end
end

@testset "eqcumflo.mod L15-16, L44: every SOW's row has the variable unless FLO_CUM UP itself is EPS" begin
    # L15 `$SETLOCAL SW1 '' SETLOCAL SW2 ""` hides the `$SET SW1 'S_'` of L16 from the file's own L44 (G62), so L44 tests
    # FLO_CUM under STAGES too, while %SOW% and %SWT% do change: one row and one VAS_CUMFLO per SOW
    cf = bst_state("stc")
    k, q = ("REG1", "MINCOA1", "ACT", "2010", "2050"), ("REG1", "MINCOA1", "ACT", "2020", "2050")
    gput!(cf, "RPC_CUMFLO", Set([k, q]))
    bst_put!(cf, "FLO_CUM", (k..., "UP") => 5, (q..., "UP") => 0)
    bst_put!(cf, "S_FLO_CUM", (k..., "UP", "1", "2") => 0, ((q..., "UP", "1", w) => 5 for w in ("1", "2", "3"))...)
    @test TIMES.eq_cumflo!(cf) == 6
    lp = TIMES.Reference.canonical_from_jump(cf.model)
    key(f, x, w) = TIMES.Reference.canonical_key(f, (x..., w))
    @test all(haskey(lp.rows, key("ES_CUMFLO", x, w)) for x in (k, q), w in ("1", "2", "3"))
    cum = Set(rc for rc in keys(lp.coefs) if startswith(rc[2], "VAS_CUMFLO("))
    @test cum == Set((key("ES_CUMFLO", k, w), key("VAS_CUMFLO", k, w)) for w in ("1", "2", "3"))
end

@testset "bnd_cum_data! and bnd_ucw_data! alone make the stochastic data statements too" begin
    # only the two functions bnd_data! calls (src/model/qack_prep.jl): red when either leaves out its stochastic part
    dt = bst_state("stc")
    N = "AU_NUC_MaxCAP"
    f(b, w) = ("REG1", "MINCOA1", "ACT", "2010", "2050", b, "1", w)
    c(b, w) = ("REG1", "PRD", "2053", "2070", "TRACO2", b, "1", w)
    gput!(dt, "RC_CUMCOM", Set([c("UP", "1")[1:5]]))
    bst_put!(dt, "S_FLO_CUM", f("FX", "2") => 40)
    bst_put!(dt, "S_COM_CUM", c("UP", "1") => 4e6)
    bnd_cum_data!(dt)
    @test gvalues(dt, "S_FLO_CUM", 8) == Dict(f("LO", "2") => 40.0, f("UP", "2") => 40.0)              # bnd_cum.mod L16
    # L31: the EPS of a range after the horizon, set before the range leaves RC_CUMCOM
    @test gvalues(dt, "S_COM_CUM", 8) == Dict(c(b, w) => 0.0 for b in ("LO", "UP", "FX"), w in ("1", "2", "3"))
    @test isempty(gmembers(dt, "RC_CUMCOM", 5))
    for (n, k) in (("UC_RHS", 2), ("UC_RHSR", 3), ("UC_RHST", 3), ("UC_RHSRT", 4), ("UC_RHSTS", 4), ("UC_RHSRTS", 5))
        gput!(dt, n, Dict{NTuple{k,String},Float64}()); gput!(dt, "S_" * n, Dict{NTuple{k + 2,String},Float64}())
    end
    bst_put!(dt, "UC_RHSRT", ("REG1", N, "2020", "N") => 0.1)
    bst_put!(dt, "S_UC_RHSRT", ("REG1", N, "2020", "N", "1", "2") => 0.1)
    foreach(((n, x),) -> gput_scalar!(dt, n, x), (("SW_PARM", 0.0), ("SW_PHASE", -9.0), ("CNT", 7.0)))
    bnd_ucw_data!(dt)
    # bnd_ucw.mod L13 (CNT=0), bnd_ucv.mod L41-42 (one record each), bnd_ucw.mod L25
    @test [get(gvalues(dt, n, 0), (), 0.0) for n in ("CNT", "SW_PHASE", "SW_PARM")] == [2.0, -1.0, 2.0]
end

@testset "refused, and nothing without the stochastic tags" begin
    @test_throws TIMES.UnportedError bndmain(tm)
    det = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=copy(BST_SWITCHES))
    @test isempty(bnd_cap_stc!(BoundTable(), det).recs) && isempty(TIMES.bnd_cum_stc!(BoundTable(), det).recs)
    @test isempty(TIMES.bnd_ucw_stc!(BoundTable(), det).recs)
    x = det.data.params["S_FLO_CUM"] = TIMES.gparam_opt(det.data, "S_FLO_CUM", 8)
    bnd_cum_data_stc!(det); bnd_ucw_data_stc!(det)
    @test det.data.params["S_FLO_CUM"] === x
end
end

if haskey(ENV, "TIMESJL_STC_REFERENCE")
    # the builders of generate! in its order, without the objective
    bst_builders() = (TIMES.eq_actflo!, TIMES.eq_actbnd!, TIMES.eq_bndcom!, TIMES.eq_capact!, TIMES.eq_capvac!, TIMES.eq_cpt!,
                      TIMES.eq_cumcom!, TIMES.eq_cumflo!, TIMES.eq_combal!, TIMES.eq_flobnd!, TIMES.eq_flofr!, TIMES.eq_floshr!,
                      TIMES.eq_flomrk!, TIMES.eq_ire!, TIMES.eq_irebnd!, TIMES.eq_peak!, TIMES.eq_ptrans!, TIMES.eq_stgips!,
                      TIMES.eq_stgaux!, TIMES.eq_stgtss!, TIMES.eq_stgflo!, TIMES.eq_bndcst!, TIMES.eq_uc!, TIMES.eq_xbnd!,
                      TIMES.eq_blnd!, TIMES.eq_acteff!, TIMES.eq_caflac!, TIMES.eq_actups!, TIMES.eql_stgccl!, TIMES.eq_slsift!,
                      TIMES.eq_lducs!, TIMES.eq_damage!, TIMES.eq_ashar!, TIMES.eq_ucbet!, TIMES.eq_objbal!, TIMES.eq_rl!,
                      TIMES.eq_ucrtp!, TIMES.eq_gr_powflo!, TIMES.eq_gr_ptdflo!, TIMES.eq_gr_virtcap!, TIMES.eq_gr_virtbnd!,
                      TIMES.eq_gr_genall!, TIMES.eq_gr_demall!, TIMES.eq_gr_xbnd!, TIMES.eq_gg!, TIMES.eq_ret!)
    bst_eq(x, y) = x == y || isapprox(x, y; rtol=1e-9, atol=0.0)
    bst_eq2(a, b) = bst_eq(a[1], b[1]) && bst_eq(a[2], b[2])
    "`bndmain` itself, past its refusal of STAGES (`bounds_unported`, which change 74g takes out): the tags stay stochastic."
    function bst_bndmain(tm)
        sw = Dict(k => v for (k, v) in tm.switches if k in ("STAGES", "SPINES"))
        foreach(k -> delete!(tm.switches, k), keys(sw))
        bt = try bndmain(tm) finally merge!(tm.switches, sw) end
        return bt
    end
    bst_model(dir, stage) = (sw = TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run"));
                             TimesModel(joinpath(dir, stage); reduce=strip(get(sw, "REDUCE", "")) == "YES", switches=sw))
    bst_params(d) = Dict(n => (TIMES.Reference.has_symbol(d.dump, n) ? TIMES.gparam_opt(d, n, k).values : nothing)
                         for (n, k) in (("S_FLO_CUM", 8), ("S_COM_CUM", 8), ("FLO_CUM", 6), ("COM_CUM", 6)))
    bst_same(a, b) = (a === nothing || b === nothing) ? a === b : (keys(a) == keys(b) && all(k -> bst_eq(a[k], b[k]), keys(a)))

    roots = split(ENV["TIMESJL_STC_REFERENCE"], ':'; keepempty=false)
    bst_dir(root, c, var) = joinpath(root, "TIMES_Demo-demo12_" * c, var)
    bst_cases = [(c, var) for c in ("stc", "stc3", "stcext", "stclam", "stcmx", "stcdat", "stczfr", "stcgrid", "stcptdf", "spines", "tradeoff") for var in ("reduce_off", "as_run")]
    @testset "a root holds GAMS's matrix of $c/$var" for (c, var) in bst_cases
        found = any(r -> isdir(joinpath(bst_dir(r, c, var), "presolve")) && isdir(joinpath(bst_dir(r, c, var), "matrix")), roots)
        # demo12_stczfr (change 74e): its reference was made on 2 Jan 2027, and the whole LP is equal in both variants; where no root given has it, it shows as broken.
        # demo12_stcgrid and demo12_stcptdf (change 74f): the references of both were made on 2 Jan 2027, and the whole LP is equal in both variants
        if c in ("stczfr", "stcgrid", "stcptdf") && !found
            println("   NOT CHECKED, no reference yet: ", c, "/", var); @test_skip found
        else
            @test found
        end
    end
    # every reference found is checked: a case may be in one root only, or in several
    for (i, root) in enumerate(roots), (c, var) in bst_cases
        dir = bst_dir(root, c, var)
        matrix = isdir(joinpath(dir, "matrix"))             # a root may hold dumps without the CONVERT export
        isdir(joinpath(dir, "presolve")) || continue
        @testset "root $i, $c/$var" begin
            ref = DumpData(joinpath(dir, "presolve"))
            if isdir(joinpath(dir, "coef"))
                @testset "the data statements, coef -> pre-solve" begin
                    tm = bst_model(dir, "coef")
                    @test tm.tags.stochastic
                    bnd_cum_data!(tm); bnd_ucw_data!(tm)      # they call the stochastic statements themselves
                    a, b = bst_params(tm.data), bst_params(ref)
                    foreach(n -> bst_same(a[n], b[n]) || println(c, "/", var, ": ", n, " differs"), keys(a))
                    @test all(n -> bst_same(a[n], b[n]), keys(a))
                    @test issetequal(gmembers(tm, "RC_CUMCOM", 5), TIMES.gset_opt(ref, "RC_CUMCOM", 5).members)
                    # solve.stc L76 has made SW_PHASE equal to SW_PARM when the tradeoff run's dump is written
                    @test TIMES.gscalar(tm, "SW_PARM") == TIMES.gv(TIMES.gparam_opt(ref, "SW_PARM", 0), ()).v
                    @test TIMES.gscalar(tm, "SW_PHASE") == (c == "tradeoff" ? -1.0 : 0.0)
                end
            end
            tm = bst_model(dir, "presolve")
            @test tm.tags.stochastic
            foreach(f -> f(tm), bst_builders())
            bt = bst_bndmain(tm)
            # (2) the table against every variable record of the dump, both ways
            nrec, bad = 0, 0
            for info in values(ref.dump.symbols)
                info.kind == :variable || continue
                fam = uppercase(info.name)
                r = TIMES.Reference.read_symbol(ref.dump, info.name)
                mine = bst_recs(bt, fam)
                # bnd_dam! gives bounds to the columns the equations made; GAMS also records the FX '2' of a commodity
                # with one FX step, which no row has (eqdamage.mod L67, L140, L146): these from the statements themselves
                if fam == "VAS_DAM" && !isempty(r.keys)
                    ub = TIMES.dam_ub(tm)
                    mine = merge(Dict{Tuple,Tuple{Float64,Float64}}(k => (0.0, TIMES.dam_up(tm, ub, k[1:5], k[6])) for k in Tuple.(r.keys)), mine)
                end
                # powerflo.vda L224 fixes the phase angle of each grid's reference node at every T, S and SOW, also where no
                # row has the column; `bnd_powerflo!` gives it to the columns the rows made
                if fam == "VAS_COMAUX" && !isempty(r.keys)
                    mine = merge(Dict{Tuple,Tuple{Float64,Float64}}((rr, t, cc, s, w) => (0.0, 0.0) for (rr, cc) in TIMES.powerflo_reference_nodes(tm),
                                     (t,) in TIMES.gset(tm, "MILESTONYR").keys, (s,) in TIMES.gset(tm, "S").keys, (w,) in TIMES.gset(tm, "SOW").keys), mine)
                end
                # powerflo.vda L247 frees the virtual flow of a candidate line below at every SOW, in a stage-1 period too, where
                # the rows have the columns of SOW 1 alone; `bnd_powerflo!` gives it to the columns the rows made
                if fam == "VAS_IRE" && !isempty(r.keys)
                    ts = TIMES.gset(tm, "PRC_TS").keys
                    mine = merge(Dict{Tuple,Tuple{Float64,Float64}}((rr, t, t, p, "ACT", s, "EXP", w) => (-Inf, Inf)
                                     for (rr, t, p) in TIMES.gset_opt(tm.data, "GR_CANDID", 3).members for (r1, p1, s) in ts if (r1, p1) == (rr, p)
                                     for (w,) in TIMES.gset(tm, "SOW").keys), mine)
                end
                # clearsol.stc L9-10 (spoint.mod L22) includes powerflo.vda DECL once more without the tags: L224 runs on
                # VAR_COMAUX, which no row of a stochastic model has
                fam == "VAR_COMAUX" && tm.tags.stochastic && continue
                gams = Dict{Tuple,Tuple{Float64,Float64}}(Tuple(k) => (r.values["lower"][i], r.values["upper"][i]) for (i, k) in enumerate(r.keys))
                # solve.stc sets bounds of VAS_UC between the solves of a tradeoff run (L94-98), before the dump
                c == "tradeoff" && fam == "VAS_UC" && continue
                isempty(gams) && isempty(mine) && continue       # also the extensions' families TIMES.jl does not declare yet
                dflt = TIMES.default_bounds(tm, fam)
                for k in union(keys(gams), keys(mine))
                    nrec += 1
                    a, b = get(mine, k, dflt), get(gams, k, dflt)
                    bst_eq2(a, b) || (bad += 1; bad <= 5 && println(c, "/", var, ": ", fam, k, " TIMES.jl ", a, " GAMS ", b))
                end
            end
            @test nrec > 1500 && bad == 0
            # every family of the table is a variable of the dump
            @test all(f -> TIMES.Reference.has_symbol(ref.dump, f), keys(bt.recs))
            if matrix && c in ("stc", "stc3", "stcext", "stclam", "stcmx", "stcdat", "stczfr", "stcgrid", "stcptdf")
                # (3) the columns of GAMS's matrix; a column without a record has its family's declared bounds
                lp = TIMES.Reference.canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "matrix_dictmap"))
                tab = Dict(TIMES.Reference.canonical_key(f, k) => v for (f, m) in bt.recs for (k, v) in m)
                ncol, bad, fams, set = 0, 0, Set{String}(), Dict{String,Int}()
                for (name, col) in lp.cols
                    f = TIMES.Reference.family(name)
                    ncol += 1; push!(fams, f); haskey(tab, name) && (set[f] = get(set, f, 0) + 1)
                    a = get(tab, name, TIMES.default_bounds(tm, f))
                    bst_eq2(a, (col.lb, col.ub)) || (bad += 1; bad <= 5 && println(c, "/", var, ": ", name, " TIMES.jl ", a, " GAMS ", (col.lb, col.ub)))
                end
                @test ncol == length(lp.cols) && bad == 0
                # the same through apply_bounds! on the columns TIMES.jl has made
                TIMES.apply_bounds!(tm)
                mine = TIMES.Reference.canonical_from_jump(tm.model)
                @test all(((n, x),) -> haskey(lp.cols, n) && bst_eq2((x.lb, x.ub), (lp.cols[n].lb, lp.cols[n].ub)), mine.cols)
                # the cumulative rows, all terms (eqcumflo.mod L14-44): with VAS_CUMFLO in the rows GAMS has it in
                cumrows(l) = Dict(rc => x for (rc, x) in l.coefs if startswith(rc[1], "ES_CUMFLO("))
                g, m = cumrows(lp), cumrows(mine)
                @test !isempty(g) && keys(g) == keys(m) && all(rc -> bst_eq(m[rc], g[rc]), keys(g))
                println("   root ", i, " ", c, "/", var, ": ", nrec, " variable records; ", ncol, " columns (", sum(values(set)), " with a bound set: ",
                        join((string(f, " ", n) for (f, n) in sort!(collect(set))), ", "), "; ",
                        length(mine.cols), " made by TIMES.jl); families ", join(sort!(collect(fams)), " "))
                if get(ENV, "TIMESJL_STC_WHOLE_LP", "") == "1"
                    @testset "the whole LP" begin
                        # past the refusal of the objective while it stands (change 74g takes it out); this switch is for
                        # a process that runs this file alone
                        @eval TIMES objective_unported(tm::TimesModel) = nothing
                        whole = bst_model(dir, "presolve")
                        Base.invokelatest(TIMES.eq_obj!, whole)
                        foreach(f -> f(whole), bst_builders())
                        bst_bndmain(whole); TIMES.apply_bounds!(whole)
                        JuMP.@objective(whole.model, Min, TIMES.getvar!(whole, "OBJZ"))
                        cmp = TIMES.Reference.compare_lp(TIMES.Reference.canonical_from_jump(whole.model), lp; max_examples=1000)
                        TIMES.Reference.ispass(cmp) || println(c, "/", var, ": ", cmp, "\n      ", join(sort(cmp.examples), "\n      "))
                        @test TIMES.Reference.ispass(cmp)
                    end
                end
            else
                println("   root ", i, " ", c, "/", var, ": ", nrec, " variable records", matrix ? "" : "; no matrix in this root")
            end
        end
    end
end
