# M1.3 change 74e: the uncertain data that reach the equation files through a text macro, and the damage cost of a
# stochastic run (src/ext/stc/eq_ext.jl): recurrin.stc L46-49 (COEF_AFMX, RTCS_FR, COM_FRMX), setglobs.gms L353
# with stages.stc L215 (RTP_FFCS), bnd_elas.mod L20-26, eqobjels.mod L50, eqdamage.mod L29, L69, L95, L107,
# v4.9.8.
#
# In CI: demo12_stcmx from its input fixture through TIMES.jl's own steps, without its S_FLO_FUNC (ppm_ext.vda
# L76-83 stops on it until change 71b), then stages.stc and the SOW tags; RTP_FFCS, the elastic demand and the
# damage costs by hand. The damage part is demo12_dam's pre-solve state with a tree by hand.
# Against GAMS, with TIMESJL_STC_REFERENCE set (folders separated by `:`): the whole LP of demo12_stcdat, stcmx, stczfr
# (with the 32 residues of 1+RTCS_FR that GAMS's matrix has in each variant) and the four other cases in test_stc_bounds.jl (TIMESJL_STC_WHOLE_LP), which takes the data from GAMS's pre-solve dump;
# and, last testset below, what eqdamage.mod leaves in that dump, from GAMS's coef dump, on demo12_stcdat.

using TIMES: TimesModel, PRESOLVE_STEPS, stages_stc!, sow_tags, set_sow!, gvalues, gmembers, gput!, gset, gparam, gparam_opt, gv, GNum,
             GEPS, GamsSet, eq_capact!, mod_vars_stc!, coef_afmx_stc, com_frmx_stc, rtp_ffcs_stc, ffcs_at, RtcsFrStc, dam_cost_stc!, rtdam_stc, dam_nodes_stc,
             dam_prep!, eq_damage!, bnd_dam!, bnd_elas!, BoundTable
import JuMP

const EXT_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "NO", "XTQA" => "YES")
ext_tags!(tm) = (g = sow_tags(tm.data, tm.switches); foreach(f -> setfield!(tm.tags, f, getfield(g, f)), fieldnames(typeof(g))); tm)
ext_put!(tm, n, N, kv...) = (x = gvalues(tm, n, N); foreach(((k, a),) -> x[k] = a, kv); gput!(tm, n, x))
"demo12_stcmx as it stands before stages.stc."
function ext_before_stages()
    tm = TimesModel(joinpath(FIXTURES, "demo12_stcmx_input"); switches=copy(EXT_SWITCHES))
    gput!(tm, "S_FLO_FUNC", Dict{NTuple{7,String},Float64}())
    for (_, n, f) in PRESOLVE_STEPS
        n == "coef_cpt" && break
        n == "prep_ext" && (tm.switches["STAGES"] = "YES")
        f(tm)
    end
    return tm
end

@testset "the macros of the stochastic run in the equations" begin
before = ext_before_stages()
tm = ext_tags!(stages_stc!(deepcopy(before)))
@test tm.tags.stochastic && tm.tags.sows == ["1", "2", "3"]

@testset "RTCS_FR and COM_FRMX (recurrin.stc L48-49)" begin
    fr, cf = gparam(tm, "RTCS_FR"), com_frmx_stc(tm)
    @test fr isa RtcsFrStc && gparam(tm, "RTCS_FR") === fr
    rs, plain, frmx = gparam(tm, "RS_FR"), gparam(tm, "COM_FR"), gparam(tm, "RTCS_FRMX")
    k(t) = ("REG1", t, "DTCAR", "SD", "S")
    set_sow!(tm, "3")
    # 0.08727 is GAMS's RCS_SSFR of the case for SOW 3, which year '0' holds for the periods of stage 2
    @test (1 + gv(fr, k("2020"))).v ≈ 1 + gv(frmx, k("2020")).v + 0.08727272727272713 rtol = 1e-9
    @test 1 + gv(fr, k("2015")) == 1 + gv(frmx, k("2015"))                 # stage 1: SOW 3 is at node 1
    @test gv(cf, ("REG1", "2020", "DTCAR", "SD")).v ≈ gv(plain, ("REG1", "2020", "DTCAR", "SD")).v * 1.1428571428571428 rtol = 1e-9
    # the two belong together: RS_FR(S,TS)*(1+RTCS_FR(S,TS)) is the share COM_FRMX(S)/COM_FRMX(TS) of each SOW
    n = 0
    for w in tm.tags.sows
        set_sow!(tm, w)                                                    # the view reads the SOW of the row
        for (r, t, c, s, ts) in keys(frmx.values)
            c == "DTCAR" && r == "REG1" && w in tm.tags.sw_t[t] || continue
            n += 1
            @test gv(rs, (r, s, ts)).v * (1 + gv(fr, (r, t, c, s, ts))).v ≈ gv(cf, (r, t, c, s)).v / gv(cf, (r, t, c, ts)).v rtol = 1e-9
        end
    end
    @test n > 100
    # only through the model: the data keep the plain parameter, and so does a model without the tags
    @test !(gparam(tm.data, "RTCS_FRMX") isa RtcsFrStc) && TIMES.rtcs_fr_target_stc(tm.data) == "RTCS_FRMX"
    d = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict{String,String}())
    @test !d.tags.stochastic && com_frmx_stc(d) === gparam(d.data, "COM_FR")
    # no reader of RTCS_FR is without `1+`: the macro's value alone is no number
    @test_throws MethodError 2.0 * gv(fr, k("2020"))
end

@testset "(1+RTCS_FR): the 1 and RTCS_FRMX first, then the SUM (recurrin.stc L48 without brackets)" begin
    # the data of the crafted case demo12_stczfr: a share of 0 in 2020, a multiplier in a later period of stage 2
    q = deepcopy(before)
    gput!(q, "S_COM_FR", Dict{NTuple{6,String},Float64}((r, t, "DTCAR", s, "2", w) => x for (r, t, s, w, x) in (
        ("REG1", "2020", "WN", "1", 0.0), ("REG1", "2030", "WN", "1", 1.3),
        ("REG1", "2020", "WN", "2", 0.0), ("REG1", "2030", "WN", "2", 0.5), ("REG1", "2050", "WN", "2", 1.1),
        ("REG1", "2020", "SD", "3", 0.0), ("REG1", "2030", "SD", "3", 1.2),
        ("REG2", "2020", "WN", "1", 0.0), ("REG2", "2030", "WN", "1", 1.2), ("REG2", "2050", "WN", "1", 1.4),
        ("REG2", "2020", "WN", "3", 0.0), ("REG2", "2030", "WN", "3", 1.5), ("REG2", "2050", "WN", "3", 0.6))))
    ext_tags!(stages_stc!(q))
    fr = gparam(q, "RTCS_FR")
    u = 2.0^-53
    # GAMS 54.6.1, the statements of stages.stc L251-271 and the macro on these data: five residues, in units of 2^-53
    gams = Dict(("REG1", "ANNUAL", "1") => -u, ("REG1", "ANNUAL", "2") => u, ("REG1", "W", "2") => -u, ("REG2", "ANNUAL", "1") => -u, ("REG2", "ANNUAL", "3") => -u)
    zero(r, ts, w) = (set_sow!(q, w); gv(fr, (r, "2020", "DTCAR", "WN", ts)))
    for r in ("REG1", "REG2"), ts in ("ANNUAL", "W"), w in (r == "REG1" ? ("1", "2") : ("1", "3"))
        @test (1 + zero(r, ts, w)).v == get(gams, (r, ts, w), 0.0)
        @test iszero(gv(com_frmx_stc(q), (r, "2020", "DTCAR", "WN")))
    end
    # the other order, 1+(RTCS_FRMX+SUM), loses four of the five
    @test count(((r, ts, w),) -> (y = zero(r, ts, w); !iszero(1 + (y.frmx + y.sum))), keys(gams)) == 1
    # a share that is 0 for want of a COM_FR (RTCS_FRMX = -1): the two records of RCS_SSFR cancel, and the sum is exactly 0
    k = ("REG1", "2020", "DTCAR", "SD", "S")
    ext_put!(q, "RTCS_FRMX", 5, k => -1.0)
    for x in (0.084442, -0.084442)                                         # added one by one to -1 these leave a rounding error
        ext_put!(q, "RCS_SSFR", 6, ("REG1", "DTCAR", "SD", "S", "3", "0") => x, ("REG1", "DTCAR", "SD", "S", "3", "2020") => -x)
        delete!(q.cache, "RTCS_FR_STC"); set_sow!(q, "3")
        @test iszero(1 + gv(gparam(q, "RTCS_FR"), k))
    end
end

@testset "COEF_AFMX (recurrin.stc L46)" begin
    af = coef_afmx_stc(tm)
    ext_put!(tm, "COEF_AF", 6, ("REG1", "2005", "2020", "ELCREWIN00", "SD", "UP") => 0.5, ("REG1", "2005", "2015", "ELCREWIN00", "SD", "UP") => 0.5)
    af = coef_afmx_stc(tm)
    f(w, t) = (set_sow!(tm, w); gv(af, ("REG1", "2005", t, "ELCREWIN00", "SD", "UP")).v)
    @test f("2", "2020") ≈ 0.5 * (1 - 0.21052632) && f("1", "2020") == f("3", "2020") == f("2", "2015") == 0.5   # the period T, not V
end

@testset "EQE_ and EQL_CAPACT have COEF_AFMX, EQG_CAPACT the plain COEF_AF (eqmain.mod L64-66)" begin
    r, p, t = "REG1", "ELCREWIN00", "2020"
    m = ext_tags!(TimesModel(deepcopy(tm.data); switches=copy(tm.switches)))
    gput!(m, "RTP_VINTYR", Set([(r, t, t, p)]))
    gput!(m, "COEF_CPT", Dict((r, t, t, p) => 1.0)); gput!(m, "PRC_CAPACT", Dict((r, p) => 1.0))
    gput!(m, "COEF_AF", Dict((r, t, t, p, "SD", b) => 0.5 for b in ("LO", "UP", "FX")))
    afs = GamsSet{5}("AFS", [(r, t, p, "SD", b) for b in ("LO", "UP", "FX")], Set((r, t, p, "SD", b) for b in ("LO", "UP", "FX")))
    mod_vars_stc!(m)
    cap(f, w) = (c = JuMP.constraint_object(m.eqs.families[f].refs[(r, t, t, p, "SD", t, w)]).func; abs(only(x for (v, x) in c.terms if startswith(JuMP.name(v), "VAS_NCAP("))))
    for (e, b) in (("E", "FX"), ("L", "UP"), ("G", "LO"))
        @test eq_capact!(m, e, b, afs) == 3
        f = "ES$(e)_CAPACT"
        # RTP_SAFS has a record for SOW 2 alone
        x = b == "LO" ? 1.0 : 1 - 0.21052632
        @test cap(f, "1") == cap(f, "3") > 0
        @test cap(f, "2") ≈ cap(f, "1") * x rtol = 1e-12
    end
end

@testset "RTP_FFCS: the row's SOW, or the node's beside a variable of the node (setglobs.gms L353)" begin
    q = ("REG1", "2020", "ELCREWIN00", "NRG", "ACT")
    gput!(tm, "RTP_FFCS", Dict((q..., "1") => 0.1, (q..., "3") => -0.2))
    x = rtp_ffcs_stc(tm)
    set_sow!(tm, "3")
    @test gv(x, q).v == ffcs_at(x, q, nothing).v == -0.2
    @test ffcs_at(x, q, "2020").v == -0.2 && ffcs_at(x, q, "2015").v == 0.1        # in 2015 SOW 3 is at node 1
    set_sow!(tm, "2")
    @test iszero(gv(x, q)) && ffcs_at(x, q, "2015").v == 0.1
    d = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict{String,String}())
    gput!(d, "RTP_FFCS", Dict(q => 0.3))
    @test ffcs_at(rtp_ffcs_stc(d), q, "2015").v == 0.3                              # five indexes: no SOW
end

@testset "RTP_FFCS on an emission flow: cal_red.red has it, cal_nored.red has not (L15-19: %SHP3% is empty)" begin
    # an emission INDCO2 of a process with one source flow, both by hand, in a model of its own for each REDUCE
    r, p, v, t = "REG1", "IDM1ETOT", "2020", "2020"
    term(red, w, x) = begin
        m = ext_tags!(TimesModel(deepcopy(tm.data); switches=copy(tm.switches), reduce=red))
        for (n, e) in (("RPC_EMIS", (r, p, "INDCO2")), ("FS_EMIT", (r, p, "INDCO2", "INDCO2", "INDGAS")), ("RTPCS_VARF", (r, t, p, "INDGAS", "ANNUAL")))
            gput!(m, n, Set([e]))
        end
        gput!(m, "RPC_ACT", Set{NTuple{3,String}}()); gput!(m, "RPC_FFUNC", Set{NTuple{3,String}}())
        gput!(m, "RS_FR", Dict((r, "ANNUAL", "ANNUAL") => 1.0))
        gput!(m, "COEF_PTRAN", Dict((r, v, p, "INDCO2", "INDGAS", "INDCO2", "ANNUAL") => 2.0))
        gput!(m, "RTP_FFCS", Dict((r, v, p, "INDCO2", "INDCO2", "3") => x))
        mod_vars_stc!(m); set_sow!(m, w)
        e = JuMP.AffExpr(0.0)
        TIMES.cal_nored!(e, m, GNum(1.0), r, v, t, p, "INDCO2", "ANNUAL")
        only(values(e.terms))
    end
    @test term(true, "3", 0.25) == 2.5 && term(true, "2", 0.25) == 2.0             # cal_red.red L18-21, the row's SOW
    @test term(false, "3", 0.25) == term(false, "2", 0.25) == 2.0                  # cal_nored.red
end

@testset "bnd_elas.mod L20-26: one bound of VAS_ELAST for each SOW, with its COM_FRMX" begin
    c = ("REG1", "2020", "DTCAR")
    gput!(tm, "RTCS_VARC", Set([(c..., "SD"), ("REG1", "2015", "DTCAR", "SD")]))
    gput!(tm, "RCJ", Set([("REG1", "DTCAR", "1", "LO")]))
    gput!(tm, "DDF_QREF", Dict(c => 100.0, ("REG1", "2015", "DTCAR") => 100.0))
    gput!(tm, "COM_BQTY", Dict{NTuple{3,String},Float64}())
    gput!(tm, "COM_VOC", Dict((c..., "LO") => 0.4, ("REG1", "2015", "DTCAR", "LO") => 0.4))
    gput!(tm, "COM_STEP", Dict(("REG1", "DTCAR", "LO") => 2.0))
    gput!(tm, "MI_DOPE", Dict{NTuple{3,String},Float64}())
    fr = gv(gparam(tm, "COM_FR"), (c..., "SD")).v
    mod_vars_stc!(tm)
    b = bnd_elas!(BoundTable(), tm).recs
    @test collect(keys(b)) == ["VAS_ELAST"]
    u = Dict(k[7] => v[2] for (k, v) in b["VAS_ELAST"] if k[2] == "2020")
    @test sort!(collect(keys(u))) == ["1", "2", "3"] && u["1"] ≈ u["2"] ≈ 20 * fr && u["3"] ≈ 20 * fr * 1.1428571428571428
    @test [k[7] for k in keys(b["VAS_ELAST"]) if k[2] == "2015"] == ["1"]           # SW_T(T,SOW)
end
end

"demo12_dam's pre-solve state before eqdamage.mod, with three SOWs from 2020 and the uncertain costs `s`."
function ext_dam(s; stages=true)
    tm = TimesModel(joinpath(FIXTURES, "demo12_dam_presolve"); switches=Dict("DAMAGE" => "LP"))
    gput!(tm, "DAM_NUM", Set{NTuple{4,String}}()); gput!(tm, "RTDAM", Set{NTuple{4,String}}())
    ts = [k[1] for k in gset(tm, "MILESTONYR").keys]
    w(t, a) = t >= "2020" ? a : "1"
    gput!(tm, "SOW", Set([("1",), ("2",), ("3",)]))
    gput!(tm, "SW_T", Set((t, w(t, a)) for t in ts for a in ("1", "2", "3")))
    gput!(tm, "SW_TSW", Set((a, t, w(t, a)) for t in ts for a in ("1", "2", "3")))
    gput!(tm, "S_DAM_COST", Dict{NTuple{6,String},Float64}(s))
    stages && (tm.switches["STAGES"] = "YES"; ext_tags!(tm))
    return tm
end

@testset "eqdamage.mod under STAGES" begin
    cur = "MEuro05"
    s = [("REG1", "2020", "TOTCO2", cur, "1", "1") => 0.1, ("REG1", "2020", "TOTCO2", cur, "1", "3") => 0.3, ("REG1", "2015", "TOTCO2", cur, "1", "1") => 0.05,
         ("REG1", "2020", "TRACO2", cur, "1", "2") => 0.2, ("REG1", "2030", "TRACO2", cur, "2", "2") => 9.0, ("REG1", "2012", "TRACO2", cur, "1", "1") => 9.0,
         ("REG1", "2030", "TRACO2", cur, "1", "7") => 9.0]
    tm = ext_dam(s)
    @testset "L29: an uncertain cost puts an EPS record into DAM_COST" begin
        x = Dict(("REG1", "2020", "TOTCO2", cur) => 5.0)
        @test dam_cost_stc!(tm, x) === x
        # not stage '2', not a year that is no milestone, not a SOW that is not in the tree
        @test x == Dict(("REG1", "2020", "TOTCO2", cur) => 5.0, ("REG1", "2015", "TOTCO2", cur) => 0.0, ("REG1", "2020", "TRACO2", cur) => 0.0)
        # SWW(SOW,WW): SOW 1 at node 1, SOW 2 and 3 at node 1 and at their own
        @test gmembers(tm, "SWW", 2) == Set([("1", "1"), ("2", "1"), ("2", "2"), ("3", "1"), ("3", "3")])
        @test isempty(dam_cost_stc!(ext_dam(s; stages=false), Dict{NTuple{4,String},Float64}()))
    end
    @testset "L69 and L95: the SOWs of the period, and every SOW for DELTA-ATM" begin
        rxx = Set([("REG1", "2015", "TOTCO2"), ("REG1", "2020", "TOTCO2"), ("REG1", "2015", "DELTA-ATM")])
        @test rtdam_stc(tm, rxx) == Set([("REG1", "2015", "TOTCO2", "1"); [("REG1", "2020", "TOTCO2", w) for w in ("1", "2", "3")]; [("REG1", "2015", "DELTA-ATM", w) for w in ("1", "2", "3")]])
        @test rtdam_stc(ext_dam(s; stages=false), rxx) == Set((k..., "1") for k in rxx)
        set_sow!(tm, "3")
        @test [(w, x.v) for (w, x) in dam_nodes_stc(tm, "REG1", "2020", "TOTCO2", cur)] == [("3", 0.3)]
        @test [(w, x.v) for (w, x) in dam_nodes_stc(tm, "REG1", "2015", "TOTCO2", cur)] == [("1", 0.05)]
        # SWW(SOW,WW)*SWW(WW,SOW): (3,3) alone, for (3,1) has no (1,3)
        @test first.(dam_nodes_stc(tm, "REG1", "2015", "DELTA-ATM", cur)) == ["3"]
    end
    @testset "dam_prep!, EQ_DAMAGE, EQ_OBJDAM and the bounds of VAS_DAM" begin
        dam_prep!(tm)
        @test ("REG1", "2020", "TRACO2", "2") in gset(tm, "RTDAM").members && !(("REG1", "2015", "TOTCO2", "2") in gset(tm, "RTDAM").members)
        mod_vars_stc!(tm); eq_damage!(tm)
        rows = tm.eqs.families["ES_DAMAGE"].keys
        @test Set((k[2], k[4]) for k in rows if k[1] == "REG1" && k[3] == "TOTCO2" && k[2] in ("2015", "2020")) == Set([("2015", "1"), ("2020", "1"), ("2020", "2"), ("2020", "3")])
        obj = tm.eqs.families["ES_OBJDAM"].refs
        cf(row, t, w) = (f = JuMP.constraint_object(obj[("REG1", cur, row)]).func; Dict(JuMP.name(v) => x for (v, x) in f.terms if startswith(JuMP.name(v), "VAS_DAM(REG1,$t,TOTCO2,") && endswith(JuMP.name(v), ",$w)")))
        a, b = cf("1", "2020", "1"), cf("3", "2020", "3")
        @test !isempty(a) && length(a) == length(b)
        @test all(b[replace(n, r",1\)$" => ",3)")] ≈ 3x for (n, x) in a)              # 0.3 against 0.1 (L107)
        @test isempty(cf("3", "2020", "1")) && cf("3", "2015", "1") == cf("1", "2015", "1") && !isempty(cf("3", "2015", "1"))
        # no record of S_DAM_COST for SOW 2: no damage term of 2020 for TOTCO2 in its row, whatever DAM_COST says (L106 is not STAGES's)
        @test haskey(gvalues(tm, "DAM_COST", 4), ("REG1", "2020", "TOTCO2", cur)) && isempty(cf("2", "2020", "2"))
        # L142-146 test RTDAM(R,T,C,SOW): SOW 3 is not in 2015, so its bound stays INF (L141)
        ub = TIMES.dam_ub(tm); k = first(sort!([k for (k, x) in ub if k[1:3] == ("REG1", "2015", "TOTCO2") && isfinite(x)]))
        @test TIMES.dam_up(tm, ub, k, "1") == TIMES.dam_up(tm, ub, k, "") == ub[k] && TIMES.dam_up(tm, ub, k, "3") == Inf
        recs = bnd_dam!(BoundTable(), tm).recs["VAS_DAM"]
        @test !isempty(recs) && Set(k[6] for k in keys(recs) if k[2] == "2020") == Set(["1", "2", "3"])
    end
    @testset "S_DAM_COST alone: DAM_COST has no record of its own" begin
        t = ext_dam(s); gput!(t, "DAM_COST", Dict{NTuple{4,String},Float64}()); gput!(t, "SUM_OBJ", Dict(("OBJDAM", "OBJDAM") => 1.0, ("OBJINV", "OBJINV") => 1.0))
        dam_prep!(t)
        @test Set(k[1:3] for k in gset(t, "RTDAM").keys) == Set([("REG1", "2020", "TOTCO2"), ("REG1", "2015", "TOTCO2"), ("REG1", "2020", "TRACO2")])
        @test haskey(gvalues(t, "SUM_OBJ", 2), ("OBJDAM", "OBJDAM"))                   # L68 after L29
    end
end

if haskey(ENV, "TIMESJL_STC_REFERENCE")
    ext_roots = filter(r -> isdir(joinpath(r, "TIMES_Demo-demo12_stcdat")), split(ENV["TIMESJL_STC_REFERENCE"], ':'; keepempty=false))
    @test !isempty(ext_roots)
    @testset "the data statements of eqdamage.mod, GAMS's coef -> pre-solve dump, stcdat/$var" for root in ext_roots, var in ("reduce_off", "as_run")
        dir = joinpath(root, "TIMES_Demo-demo12_stcdat", var)
        ref = TIMES.DumpData(joinpath(dir, "presolve"))
        tm = TimesModel(joinpath(dir, "coef"); switches=TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run")))
        for (a, n, f) in PRESOLVE_STEPS
            a == "coef" || continue
            # eqobjinv_prep! stops on STAGES for eqobjinv.mod L296, a term of the equation (change 74g takes the stop out)
            st = n == "eqobjinv_prep" ? pop!(tm.switches, "STAGES") : nothing
            f(tm)
            st === nothing || (tm.switches["STAGES"] = st)
            n == "eqmain_prep" && break                                    # dam_prep! is its last part
        end
        names = ["SWW", "DAM_COST", "S_DAM_COST", "RTDAM", "DAM_BQTY", "DAM_TQTY", "DAM_VOC", "DAM_TVOC", "DAM_ELAST", "DAM_STEP", "DAM_SIZE",
                 "DAM_COEF", "DAM_NUM", "JSUBJ", "SUM_OBJ", "RHS_COMBAL", "RCS_COMBAL"]
        r = TIMES.layer1(tm, ref, filter(n -> haskey(ref.dump.symbols, n), names))
        foreach(d -> TIMES.Reference.ispass(d) || println("stcdat/", var, ": ", d, " ", d.examples), r)
        @test length(r) == length(names) && all(TIMES.Reference.ispass, r)
        # the costs without a DAM_COST of their own are there as EPS (L29)
        @test get(gvalues(tm, "DAM_COST", 4), ("REG1", "2020", "TRACO2", "MEuro05"), nothing) === 0.0
        @test length(Set(k[4] for k in gset(tm, "RTDAM").keys)) == 3
    end
end
