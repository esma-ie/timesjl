# M1.3 change 72: the event tree and the uncertain attributes copied down it, stages.stc (maindrv.mod
# L65) with fillsow.stc, v4.9.8 (src/ext/stc/stages.jl, src/ext/stc/fillsow.jl).
#
# The crafted cases start from GAMS's input dump (the demo12_*_input fixtures of change 70) and run
# TIMES.jl's own steps to the ppm checkpoint: without STAGES to the end of preppm.mod L212 (init_ext
# refuses a STAGES run until change 74), with it from prep_ext on, as test_stc_prep_ext.jl does. Then
# `stages_stc!` is called directly (in a run, `coef_cpt!` calls it in the place of coefmain.mod L11).
# The values checked are those of GAMS's coef dump (v4.9.8 references, timesjl-ref-v498-crafted).
# demo12_stcmx cannot reach ppm that way (ppm_ext.vda L76-83, change 71b): it runs here without its
# S_FLO_FUNC record, which the availability and fraction multipliers checked do not read; with it,
# it is checked from GAMS's ppm dump in the last testset (TIMESJL_STC_REFERENCE set). The branches no
# crafted case reaches are checked on states set by hand, against the GAMS text as read (U25).

using TIMES: TimesModel, DumpData, layer1, gset, gparam, gvalues, gmembers, gput!, gswitch, GNum, PRESOLVE_STEPS,
             stages_stc!, stages_stc_writes, sw_tree_stc!, suc_l_stc!, sensis_stc, fillsow_stc!, coef_cpt!, VAR_UC_SCOPE
using TIMES.Reference: ispass

const STG_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "NO",
                          "XTQA" => "YES")

"demo12_<case> after TIMES.jl's steps to `upto` (a step's name, not run), the stochastic switch `sw` set from prep_ext on."
function stg_state(case; sw="STAGES", upto="coef_cpt", before=tm -> nothing)
    tm = TimesModel(joinpath(FIXTURES, "demo12_" * case * "_input"); switches=copy(STG_SWITCHES))
    before(tm)
    for (_, n, f) in PRESOLVE_STEPS
        n == upto && break
        n == "prep_ext" && (tm.switches[sw] = "YES")
        f(tm)
    end
    upto == "prep_ext" && (tm.switches[sw] = "YES")
    return tm
end
stg_v(tm, n) = gparam(tm, n).values
stg_m(tm, n) = gset(tm, n).members
stg_put!(tm, n, N, kv...) = (x = gvalues(tm, n, N); foreach(((k, a),) -> x[k] = a, kv); gput!(tm, n, x))
stg_add!(tm, n, N, ks...) = (x = gmembers(tm, n, N); foreach(k -> push!(x, k), ks); gput!(tm, n, x))
stg_scratch() = Dict{String,GNum}(n => GNum(0.0) for n in ("F", "Z", "CNT", "MY_F", "MY_FYEAR", "LAST_VAL", "FIRST_VAL"))

@testset "stages.stc on demo12_stc (GAMS's coef values): two stages, three SOWs from 2020" begin
    tm = stg_state("stc")
    @test stages_stc!(tm) === tm
    @test gswitch(tm, "VAR_UC", "") == "YES"                              # L20
    T = ("2005", "2010", "2015", "2020", "2030", "2050")
    @test stg_m(tm, "SOW") == Set([("1",), ("2",), ("3",)])
    @test stg_m(tm, "SW_CHILD") == Set([("1", "1", "1"), ("1", "1", "2"), ("1", "1", "3")])
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2020.0)
    @test stg_m(tm, "SW_TSTG") == Set(vcat([(t, "1") for t in T], [(t, "2") for t in T[4:6]]))
    @test stg_m(tm, "SW_STAGE") == Set([("1", "1"), ("2", "1"), ("2", "2"), ("2", "3")])
    @test stg_v(tm, "SW_DESC") == Dict(("1", "1") => 3.0)
    @test stg_v(tm, "SW_PROB") == Dict(("1",) => 0.3, ("2",) => 0.5, ("3",) => 0.2)
    @test stg_m(tm, "SW_T") == Set(vcat([(t, "1") for t in T], [(t, w) for t in T[4:6] for w in ("2", "3")]))
    # every SOW shares SOW 1 before 2020, and is itself from 2020
    @test stg_m(tm, "SW_TSW") == Set(vcat([(w, t, "1") for w in ("1", "2", "3") for t in T[1:3]],
                                          [(w, t, w) for w in ("1", "2", "3") for t in T[4:6]]))
    @test stg_v(tm, "SW_TPROB")[("2015", "1")] == 1.0 && stg_v(tm, "SW_TPROB")[("2020", "2")] == 0.5 && length(stg_v(tm, "SW_TPROB")) == 12
    @test length(stg_m(tm, "SW_MAP")) == 21 && ("2020", "3", "2", "3") in stg_m(tm, "SW_MAP") && ("2015", "1", "1", "1") in stg_m(tm, "SW_MAP") &&
          !(("2015", "1", "2", "1") in stg_m(tm, "SW_MAP"))
    @test ("3", "2", "3") in stg_m(tm, "SW_REV") && ("3", "1", "1") in stg_m(tm, "SW_REV") && length(stg_m(tm, "SW_REV")) == 6
    @test stg_v(tm, "SW_PARM") == Dict(() => 20.0) && isempty(stg_v(tm, "SW_PHASE")) && isempty(stg_v(tm, "SW_LAMBDA"))
    # fillsow.stc: a multiplier keeps its stage and gets a flag at year '0' with the value of its last year (L27, L33)
    p = stg_v(tm, "S_COM_PROJ")
    @test length(p) == 21 && p[("REG1", "0", "DTCAR", "2", "1")] == 1.2 && p[("REG1", "2030", "DTCAR", "2", "1")] == 1.1 &&
          p[("REG1", "0", "DTCAR", "2", "3")] == 0.92 && p[("REG1", "0", "DRSH", "2", "1")] == 1.15
    # an absolute attribute is merged to stage 1 for the SOWs alive in the period (L43); L211 has nothing to add from 2020
    x = stg_v(tm, "S_COM_TAX")
    tax(t, j, w) = ("REG1", t, "TRACO2", "ANNUAL", "NET", "MEuro05", j, w)
    @test length(x) == 10 && all(x[tax(t, "1", "2")] == 0.05 for t in T[4:6]) && !haskey(x, tax("2015", "1", "2")) && x[tax("0", "2", "2")] == 0.05
    @test stg_v(tm, "S_CAP_BND") == Dict(("REG1", "2030", "ELCNNNUC01", "UP", "1", "3") => 2.0, ("REG1", "2030", "ELCNNNUC01", "UP", "2", "3") => 2.0,
                                         ("REG1", "2050", "ELCNNNUC01", "UP", "1", "3") => 4.0, ("REG1", "2050", "ELCNNNUC01", "UP", "2", "3") => 4.0,
                                         ("REG1", "0", "ELCNNNUC01", "UP", "2", "3") => 4.0)
    @test stg_v(tm, "S_UC_RHSRT") == Dict(("REG1", "AU_NUC_MaxCAP", "2030", "UP", "1", "1") => 60.0, ("REG1", "AU_NUC_MaxCAP", "2030", "UP", "2", "1") => 60.0,
                                          ("REG1", "AU_NUC_MaxCAP", "0", "UP", "2", "1") => 60.0)
    # the deterministic cumulative limits become stage 1 of every SOW (L39 with %7 YES, L44); an EPS limit stays EPS
    f = stg_v(tm, "S_FLO_CUM")
    @test length(f) == 54 && all(f[("REG1", "MINCOA1", "ACT", "2005", "2200", "UP", "1", w)] == 80000.0 for w in ("1", "2", "3")) &&
          f[("REG1", "MINGAS3", "ACT", "2005", "2200", "UP", "1", "2")] == 0.0
    @test !any(k -> k[4] == "0" || k[5] == "0", keys(f))                 # L47: the flags of the LL form are removed
    # L234-236: OBJ_SIC, the multiplier less 1; S_NCAP_COST cleared
    s = stg_v(tm, "OBJ_SIC")
    @test length(s) == 6 && s[("REG1", "2020", "ELCNNNUC01", "2")] ≈ 0.3 && s[("REG1", "2050", "ELCRNBIO01", "3")] ≈ -0.2
    @test isempty(stg_v(tm, "S_NCAP_COST")) && isempty(stg_m(tm, "SUPERYR")) && isempty(stg_m(tm, "TRACKP"))
    # in a run: coef_cpt! calls stages_stc! in the place of coefmain.mod L11 (maindrv.mod L65), and the same tree comes out
    t2 = coef_cpt!(stg_state("stc"))
    @test stg_m(t2, "SOW") == stg_m(tm, "SOW") && stg_m(t2, "SW_T") == stg_m(tm, "SW_T") && stg_v(t2, "SW_PROB") == stg_v(tm, "SW_PROB") &&
          stg_v(t2, "OBJ_SIC") == stg_v(tm, "OBJ_SIC") && gswitch(t2, "VAR_UC", "") == "YES"
end

# L20-21 through stages_stc!: a `$SET` of the run file hides the `$SETGLOBAL VAR_UC YES` of L20, so a value other than YES
# stops the run; a `$SETGLOBAL` of the run file is replaced (G132; `var_uc_stages!`, M1.5 change 25)
@testset "stages.stc L20-21: VAR_UC $var by \$$scope" for (var, scope, stops) in
        (("NO", "SET", true), ("yes", "SET", true), ("YES", "SET", false), ("NO", "SETGLOBAL", false))
    tm = stg_state("stc")
    tm.switches["VAR_UC"] = var
    tm.switches[VAR_UC_SCOPE] = scope
    if stops
        @test_throws "stages.stc L21" stages_stc!(tm)
    else
        @test stages_stc!(tm) === tm && gswitch(tm, "VAR_UC", "") == "YES"
    end
end

@testset "stages.stc on demo12_stc3 (GAMS's coef values): three stages, children copied from the first parent" begin
    tm = stages_stc!(stg_state("stc3"))
    @test stg_v(tm, "SW_SUBS") == Dict(("1", "1") => 2.0, ("2", "1") => 2.0, ("2", "2") => 2.0)       # L33-36
    @test stg_m(tm, "SW_COPY") == Set([("2", "2")])
    @test stg_m(tm, "SW_CHILD") == Set([("1", "1", "1"), ("1", "1", "2"), ("2", "1", "1"), ("2", "1", "2"), ("2", "2", "3"), ("2", "2", "4")])
    @test stg_m(tm, "SW_CPMAP") == Set([("3", "3", "1"), ("3", "4", "2")])                              # L128
    sp = stg_v(tm, "SW_SPROB")                                           # L124 (copied), L125 (filled), L131
    @test length(sp) == 7 && sp[("1", "1")] == 1.0 && sp[("3", "2")] ≈ 0.3 && sp[("3", "3")] == 0.7 && sp[("3", "4")] ≈ 0.3
    pr = stg_v(tm, "SW_PROB")
    @test length(pr) == 4 && pr[("1",)] ≈ 0.42 && pr[("2",)] ≈ 0.18 && pr[("3",)] ≈ 0.28 && pr[("4",)] ≈ 0.12
    @test stg_m(tm, "SW_STAGE") == Set([("1", "1"), ("2", "1"), ("2", "3"), ("3", "1"), ("3", "2"), ("3", "3"), ("3", "4")])
    @test stg_m(tm, "SW_T") == Set(vcat([(t, "1") for t in ("2005", "2010", "2015", "2020", "2030", "2050")], [("2015", "3"), ("2020", "3")],
                                        [(t, w) for t in ("2030", "2050") for w in ("2", "3", "4")]))
    @test ("2", "2015", "1") in stg_m(tm, "SW_TSW") && ("4", "2020", "3") in stg_m(tm, "SW_TSW") && ("4", "2030", "4") in stg_m(tm, "SW_TSW")
    @test length(stg_m(tm, "SW_REV")) == 12
    # fillsow.stc L31: SOWs 3 and 4 take the stage-3 multipliers of SOWs 1 and 2, in the periods of stage 3 only
    p = stg_v(tm, "S_COM_PROJ")
    @test length(p) == 25 && p[("REG1", "2030", "DTCAR", "3", "3")] == 1.1 && p[("REG1", "2050", "DTCAR", "3", "4")] == 0.95 &&
          !haskey(p, ("REG1", "2020", "DTCAR", "3", "3")) && !haskey(p, ("REG1", "0", "DTCAR", "3", "3"))
    # the cumulative limits: copied to SOW 3 (L31), merged to stage 1 of the SOWs alive at the end year (L44, SUPERYR)
    cum(j, w) = ("REG1", "NET", "2015", "2050", "TRACO2", "UP", j, w)
    @test stg_v(tm, "S_COM_CUM") == Dict(cum("1", "1") => 2.4e7, cum("1", "3") => 2.4e7, cum("3", "1") => 2.4e7, cum("3", "3") => 2.4e7)
    f = stg_v(tm, "S_FLO_CUM")
    gas(j, w) = ("REG1", "FTE-INDGAS", "GAS", "2015", "2050", "UP", j, w)
    @test length(f) == 75 && f[gas("2", "2")] == 65000.0 && f[gas("1", "3")] == 65000.0 && f[gas("1", "4")] == 65000.0 && !haskey(f, gas("1", "1"))
    @test ("REG1", "FTE-INDGAS", "GAS", "2015", "2050") in stg_m(tm, "RPC_CUMFLO") && length(stg_m(tm, "RPC_CUMFLO")) == 19      # L183
end

@testset "stages.stc on demo12_tradeoff and demo12_sensis (GAMS's coef values)" begin
    # S_UCOBJ: L53-81 with OBJ1 not weighted (FIRST_VAL 0); SW_START('1') 9999 makes every SOW start in 2005 (L109)
    tm = stages_stc!(stg_state("tradeoff"))
    u = stg_v(tm, "S_UCOBJ")
    @test length(u) == 9 && all(u[("OBJ1", w)] == 2.0 for w in ("1", "2", "3")) && u[("UCEXT", "2")] == 0.2
    @test stg_v(tm, "SW_PHASE") == Dict(() => -9.0) && isempty(stg_v(tm, "SW_PARM")) && isempty(stg_v(tm, "SW_LAMBDA"))
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2005.0)
    @test length(stg_m(tm, "SW_TSTG")) == 11 && !(("2005", "2") in stg_m(tm, "SW_TSTG"))               # L107 comes before L109
    @test length(stg_m(tm, "SW_T")) == 18 && all(x -> x ≈ 1 / 3, values(stg_v(tm, "SW_PROB")))
    @test !any(k -> k[2] == "OBJ1", stg_m(tm, "UC_T_SUM")) && count(k -> k[2] == "OBJZ", stg_m(tm, "UC_T_SUM")) == 12     # L60
    @test stg_m(tm, "UC_TS_SUM") == Set([("REG1", "AU_NUC_MaxCAP", "ANNUAL"), ("REG1", "UCEXT", "ANNUAL"), ("REG2", "AU_NUC_MaxCAP", "ANNUAL")])
    # fillsow.stc without a year (L204): the deterministic limits to every SOW; OBJ1's 'N' limit of EPS stays EPS
    r = stg_v(tm, "S_UC_RHS")
    @test length(r) == 9 && all(r[("OBJ1", "N", "1", w)] == 0.0 && r[("UCEXT", "N", "1", w)] == -1.0 for w in ("1", "2", "3"))
    # SENSIS: %STAGES% is `Yes`, so L85 runs (every SOW from 2005, SW_PARM 0); OBJ_SIC as under STAGES
    tm = stg_state("sensis"; sw="SENSIS")
    @test sensis_stc(tm) && !sensis_stc(stg_state("stc"; upto="prep_ext"))
    stages_stc!(tm)
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2005.0) && length(stg_m(tm, "SW_T")) == 18
    @test isempty(stg_v(tm, "SW_PARM")) && isempty(stg_v(tm, "SW_LAMBDA")) && length(stg_m(tm, "SW_TSTG")) == 9
    @test length(stg_v(tm, "OBJ_SIC")) == 6 && stg_v(tm, "OBJ_SIC")[("REG1", "2030", "ELCNNNUC01", "2")] ≈ 0.3
    # maindrv.mod L36: SENSIS is 'NO' once %STAGES% is exactly YES; a lower-case `yes` is not YES for stages.stc L16 and L220
    t = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict("SENSIS" => "YES", "SPINES" => "YES"))
    @test !sensis_stc(t)
    t = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict("SENSIS" => "yes"))
    @test !sensis_stc(t) && TIMES.stages_on_stc(t)
    # a run without the stochastic switches is left alone
    t = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict{String,String}())
    n = (length(t.data.sets), length(t.data.params))
    @test stages_stc!(t) === t && (length(t.data.sets), length(t.data.params)) == n && !haskey(t.switches, "VAR_UC") && !haskey(t.data.sets, "SOW")
end

@testset "stages.stc L238-271 on demo12_stcmx without its S_FLO_FUNC (GAMS's coef values)" begin
    tm = stages_stc!(stg_state("stcmx"; before=tm -> gput!(tm, "S_FLO_FUNC", Dict{NTuple{7,String},Float64}())))
    @test isempty(stg_v(tm, "S_NCAP_AFS")) && !haskey(tm.data.params, "RTP_FFCS")
    # L239-246: 0.3 over the deterministic availability, less 1, to 8 decimals; for SOW 2 in the periods of stage 2
    @test stg_v(tm, "RTP_SAFS") == Dict(("REG1", t, "ELCREWIN00", "SD", "2") => -0.21052632 for t in ("2020", "2030", "2050"))
    # L251: the periods and year '0'; '0' for the periods of stage 2
    @test stg_m(tm, "T0") == Set([(t,) for t in ("2005", "2010", "2015", "2020", "2030", "2050", "0")])
    w2 = stg_m(tm, "SW_T2W")
    @test length(w2) == 27 && ("3", "2015", "1", "2015") in w2 && ("3", "2020", "3", "0") in w2 && !(("3", "2015", "1", "0") in w2)
    # L252-265: the multiplier of 1.2 on summer days, as each timeslice's share over the year's
    c = stg_v(tm, "S_COM_FR")
    @test length(c) == 18 && all(c[("REG1", t, "DTCAR", "SD", "1", "3")] ≈ 0.1428571428571428 && c[("REG1", t, "DTCAR", "S", "1", "3")] ≈ 0.04761904761904767 &&
                                 c[("REG1", t, "DTCAR", "WN", "1", "3")] ≈ -0.04761904761904767 for t in ("2020", "2030", "2050"))
    # L267-271: the change of RTCS_FRMX; the same in every period of stage 2, so only year '0' keeps a record
    @test all(isapprox(stg_v(tm, "RCS_SSFR")[k], x; rtol=1e-9) for (k, x) in
              Dict(("REG1", "DTCAR", "S", "ANNUAL", "3", "0") => 0.04965986394557834, ("REG1", "DTCAR", "W", "ANNUAL", "3", "0") => -0.04573934837092741,
                   ("REG1", "DTCAR", "SD", "ANNUAL", "3", "0") => 0.1430204081632653, ("REG1", "DTCAR", "SD", "S", "3", "0") => 0.08727272727272713,
                   ("REG1", "DTCAR", "SN", "ANNUAL", "3", "0") => -0.05181898846495135, ("REG1", "DTCAR", "SN", "S", "3", "0") => -0.09486166007905161,
                   ("REG1", "DTCAR", "WD", "ANNUAL", "3", "0") => -0.04772801569140252, ("REG1", "DTCAR", "WN", "ANNUAL", "3", "0") => -0.043909774436090315))
    @test length(stg_v(tm, "RCS_SSFR")) == 8 && isempty(stg_m(tm, "RTCSW")) && isempty(stg_v(tm, "RTCS_SFR"))
    # L269-270 with multipliers that differ by period (2020: 1.2, 2030: 1.3, 2050: 1.4): year '0' takes the value of
    # the last period of stage 2 (G91), which is what a run with 1.4 in every period leaves there; the periods before
    # keep their difference from it (2020: the 1.2 run's value less the 1.4 run's) and 2050 keeps no record.
    base = stg_state("stcmx"; before=tm -> gput!(tm, "S_FLO_FUNC", Dict{NTuple{7,String},Float64}()))
    function ssfr(vals)
        t = deepcopy(base)
        gput!(t, "S_COM_FR", Dict(k => get(vals, k[2], v) for (k, v) in stg_v(t, "S_COM_FR")))
        return stg_v(stages_stc!(t), "RCS_SSFR")
    end
    u12, u14 = ssfr(Dict{String,Float64}()), ssfr(Dict("2020" => 1.4, "2030" => 1.4, "2050" => 1.4))
    mx = ssfr(Dict("2020" => 1.2, "2030" => 1.3, "2050" => 1.4))
    @test u12 == stg_v(tm, "RCS_SSFR") && length(u14) == 8 && all(k -> k[6] == "0", keys(u14)) && length(mx) == 24
    @test all(mx[k] == v for (k, v) in u14) && u14[("REG1", "DTCAR", "SD", "S", "3", "0")] ≈ 0.16 && !any(k -> k[6] == "2050", keys(mx))
    @test all(isapprox(mx[(k[1:5]..., "2020")], u12[k] - u14[k]; rtol=1e-9) for k in keys(u14)) &&
          all(abs(mx[(k[1:5]..., "2030")]) < abs(mx[(k[1:5]..., "2020")]) for k in keys(u14))
    # L214-232 on an assembled state: the chain above (it reaches ppm), with S_FLO_FUNC and RP_FFSGG put back as
    # prep_ext.stc leaves them on the full case (the state just before ppm_ext, which stops on RP_FFSGG until
    # change 71b). GAMS's RTP_FFCS: the activity side moved to the primary group, 1.1 less 1, for SOW 1 in the
    # periods of stage 2.
    a = stg_state("stcmx"; upto="ppm_ext")
    @test stg_m(a, "RP_FFSGG") == Set([("REG1", "FTE-INDGAS", "ACT", "GAS")]) && length(stg_v(a, "S_FLO_FUNC")) == 6
    b = stg_state("stcmx"; before=tm -> gput!(tm, "S_FLO_FUNC", Dict{NTuple{7,String},Float64}()))
    gput!(b, "S_FLO_FUNC", copy(stg_v(a, "S_FLO_FUNC")))
    gput!(b, "RP_FFSGG", copy(stg_m(a, "RP_FFSGG")))
    stages_stc!(b)
    @test stg_v(b, "RTP_FFCS") == Dict(("REG1", t, "FTE-INDGAS", "INDGAS", "GAS", "1") => 0.10000000000000009 for t in ("2020", "2030", "2050"))
    @test isempty(stg_v(b, "S_FLO_FUNC")) && isempty(stg_m(b, "RP_FFSGG")) && isempty(stg_m(b, "RP_FFSGGM")) && isempty(stg_m(b, "TRACKP")) &&
          isempty(stg_m(b, "RTPW")) && stg_v(b, "RTP_SAFS") == stg_v(tm, "RTP_SAFS") && stg_v(b, "RCS_SSFR") == stg_v(tm, "RCS_SSFR")
end

@testset "the event tree on states set by hand (branches no crafted case reaches)" begin
    T = ("2005", "2010", "2015", "2020", "2030", "2050")
    base = stg_state("stc"; upto="prep_ext")
    # a fresh state with the tree parameters given
    full = stg_state("stc")                                              # the state at the ppm checkpoint
    function tree(; from=base, subs=(), sprob=(), prob=(), start=(), more=tm -> nothing)
        tm = deepcopy(from)
        P(n, N, kv) = gput!(tm, n, Dict{NTuple{N,String},Float64}(kv...))
        P("SW_SUBS", 2, subs); P("SW_SPROB", 2, sprob); P("SW_PROB", 1, prob); P("SW_START", 1, start)
        more(tm)
        return tm, sw_tree_stc!(tm, stg_scratch())
    end
    # L28: no SW_SUBS and no SW_SPROB: the children of stage 1 are the SOWs with a SW_PROB; stage 2 starts in the second
    # period (L100); the missing SW_SPROB are equal shares (L125); the given SW_PROB are kept and scaled (L141, L148)
    tm, tr = tree(prob=(("1",) => 2.0, ("2",) => 1.0, ("3",) => 1.0))
    @test stg_v(tm, "SW_SUBS") == Dict(("1", "1") => 3.0) && tr.sow == ["1", "2", "3"]
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2010.0)
    @test all(stg_v(tm, "SW_SPROB")[("2", w)] ≈ 1 / 3 for w in ("1", "2", "3"))
    @test stg_v(tm, "SW_PROB") == Dict(("1",) => 0.5, ("2",) => 0.25, ("3",) => 0.25)
    @test length(stg_m(tm, "SW_T")) == 16 && !(("2005", "2") in stg_m(tm, "SW_T")) && length(stg_m(tm, "SW_MAP")) == 31
    @test stg_v(tm, "SW_TPROB")[("2005", "1")] == 1.0 && stg_v(tm, "SW_TPROB")[("2010", "1")] == 0.5
    # L29: no SW_SUBS, but SW_SPROB at stage 2; a start year not after stage 1's takes stage 1's (L103); the
    # probabilities under a parent are scaled to 1 (L134)
    tm, tr = tree(sprob=(("2", "1") => 0.6, ("2", "2") => 0.6), start=(("2",) => 2004.0,))
    @test stg_v(tm, "SW_SUBS") == Dict(("1", "1") => 2.0) && tr.sow == ["1", "2"]
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2005.0) && length(stg_m(tm, "SW_TSTG")) == 12
    @test stg_v(tm, "SW_SPROB")[("2", "1")] ≈ 0.5 && stg_v(tm, "SW_PROB")[("2",)] ≈ 0.5 && length(stg_m(tm, "SW_T")) == 12
    # L125, L145, L167-168: a child left with no probability stays a SOW but is alive in no period
    tm, tr = tree(subs=(("1", "1") => 3.0,), sprob=(("2", "1") => 0.5, ("2", "2") => 0.5))
    @test tr.sow == ["1", "2", "3"] && Set(keys(stg_v(tm, "SW_PROB"))) == Set([("1",), ("2",)])
    @test !any(k -> k[2] == "3", stg_m(tm, "SW_T")) && ("3", "2005", "1") in stg_m(tm, "SW_TSW") && !any(k -> k[3] == "3", stg_m(tm, "SW_TSW"))
    @test length(stg_m(tm, "SW_T")) == 11
    # L70-81: OBJ1 weighted with EPS for SOW 1 (FIRST_VAL EPS: IF(EPS) holds, G31); every OBJ1 flag becomes 2 (0 GE 0);
    # a SOW with no other S_UCOBJ takes those of the SOW before it, flagged 6 with uncertain parameters (demo12_stc has
    # S_UC_RHSRT) and 4 without; no SW_PARM: SW_PARM 1 (L79)
    obj = tm -> stg_put!(tm, "S_UCOBJ", 2, ("OBJZ", "1") => 1.0, ("AU_NUC_MaxCAP", "1") => 0.1, ("OBJ1", "1") => 0.0)
    tm, tr = tree(subs=(("1", "1") => 3.0,), more=obj)
    u = stg_v(tm, "S_UCOBJ")
    @test u[("OBJ1", "1")] == 2.0 && u[("OBJ1", "2")] == 6.0 && u[("OBJ1", "3")] == 6.0 && u[("AU_NUC_MaxCAP", "3")] == 0.1 && u[("OBJZ", "2")] == 1.0
    @test stg_v(tm, "SW_PARM") == Dict(() => 1.0) && stg_v(tm, "SW_PHASE") == Dict(() => -9.0)
    @test stg_v(tm, "SW_START") == Dict(("1",) => 2005.0, ("2",) => 2005.0) && length(stg_m(tm, "SW_T")) == 18
    tm, tr = tree(subs=(("1", "1") => 3.0,), more=tm -> (obj(tm); gput!(tm, "S_UC_RHSRT", Dict{NTuple{6,String},Float64}())))
    @test stg_v(tm, "S_UCOBJ")[("OBJ1", "2")] == 4.0 && stg_v(tm, "S_UCOBJ")[("OBJ1", "3")] == 4.0 && stg_v(tm, "SW_PARM") == Dict(() => 1.0)
    # with SW_PARM given (L80): the flags go to x-|x-4| (2 becomes 0, 6 becomes 4) and SW_PARM to -1
    tm, tr = tree(subs=(("1", "1") => 3.0,), more=tm -> (obj(tm); gput!(tm, "SW_PARM", Dict(() => 20.0))))
    u = stg_v(tm, "S_UCOBJ")
    @test !haskey(u, ("OBJ1", "1")) && u[("OBJ1", "2")] == 4.0 && u[("OBJ1", "3")] == 4.0 && stg_v(tm, "SW_PARM") == Dict(() => -1.0)
    # under SENSIS (%STAGES% `Yes`) L79-80 are not compiled and L85 resets SW_PARM
    tm = deepcopy(base); delete!(tm.switches, "STAGES"); tm.switches["SENSIS"] = "YES"
    gput!(tm, "SW_SUBS", Dict(("1", "1") => 3.0)); obj(tm)
    sw_tree_stc!(tm, stg_scratch())
    @test stg_v(tm, "S_UCOBJ")[("OBJ1", "1")] == 2.0 && stg_v(tm, "S_UCOBJ")[("OBJ1", "2")] == 6.0 && isempty(stg_v(tm, "SW_PARM"))
    # L83: no S_UCOBJ, a fixed limit on OBJ1 by SOW: the minimax regret set-up
    tm, tr = tree(from=full, subs=(("1", "1") => 2.0,), more=tm -> stg_put!(tm, "S_UC_RHS", 4, ("OBJ1", "FX", "2", "1") => 1.0))
    @test stg_v(tm, "SW_LAMBDA") == Dict(() => -1.0) && !any(k -> k[2] == "OBJ1", stg_m(tm, "UC_T_SUM")) && isempty(stg_v(tm, "SW_PHASE"))
    @test any(k -> k[2] == "OBJ1", stg_m(full, "UC_T_SUM"))
end

@testset "stages.stc and fillsow.stc on a demo12_stc state with data set by hand" begin
    tm = stg_state("stc")
    au, rnw = "AU_NUC_MaxCAP", "UC_RNW-PP_LOW"
    # L22, L177-178: a dynamic constraint of the LHS type in REG1, of the RHS type in REG2, and one that is not active
    stg_add!(tm, "UC_T_SUCC", 3, ("REG1", au, "2015"), ("REG1", au, "2030"), ("REG2", au, "2010"), ("REG1", rnw, "2010"), ("REG1", rnw, "2020"))
    gput!(tm, "UC_ON", Set([("REG1", au), ("REG2", au)]))
    stg_add!(tm, "UC_DYNDIR", 3, ("REG2", au, "RHS"))
    # L181-182: a cumulative flow limit by SOW from BOH to EOH
    stg_put!(tm, "S_FLO_CUM", 8, ("REG1", "MINCOA1", "ACT", "BOH", "EOH", "LO", "2", "2") => 5.0)
    # L181 (G92): two records that land on one target; the later one in the order of BOHYEAR, then EOHYEAR, gives the
    # value (BOH is the first start, EOH the last end). Each for the three SOWs, so that a hash order cannot pass.
    by, ey = gset(tm, "BOHYEAR").keys[2][1], gset(tm, "EOHYEAR").keys[end-1][1]
    cf(p, b, e, bd, w) = ("REG1", p, "ACT", b, e, bd, "2", w)
    for w in ("1", "2", "3")
        stg_put!(tm, "S_FLO_CUM", 8, cf("MINCOA1", "BOH", "EOH", "FX", w) => 5.0, cf("MINCOA1", by, ey, "FX", w) => 7.0,       # the year record is later
                 cf("MINGAS3", "BOH", "2030", "LO", w) => 5.0, cf("MINGAS3", by, "2030", "LO", w) => 7.0,                        # the year record is later
                 cf("MINGAS3", "2010", ey, "FX", w) => 7.0, cf("MINGAS3", "2010", "EOH", "FX", w) => 5.0)                        # the EOH record is later
    end
    # fillsow.stc without a year index, with data by SOW and a deterministic limit (L204)
    stg_put!(tm, "UC_RHS", 2, (au, "UP") => 3.0)
    stg_put!(tm, "S_UC_RHS", 4, (au, "UP", "2", "2") => 7.0, (au, "LO", "1", "3") => 9.0, (rnw, "LO", "2", "3") => 1.0)
    # L202: damage costs, by SOW in 2030 and deterministic
    stg_put!(tm, "DAM_COST", 4, ("REG1", "2030", "TRACO2", "MEuro05") => 2.0, ("REG1", "2050", "TRACO2", "MEuro05") => 2.0,
             ("REG1", "2015", "TRACO2", "MEuro05") => 2.0)
    stg_put!(tm, "S_DAM_COST", 6, ("REG1", "2030", "TRACO2", "MEuro05", "2", "1") => 7.0)
    # L211: a tax at stage 1 in a period where only SOW 1 is alive
    tx(t, w) = ("REG1", t, "TRACO2", "ANNUAL", "NET", "MEuro05", "1", w)
    stg_put!(tm, "S_COM_TAX", 8, tx("2015", "1") => 0.01)
    stages_stc!(tm)
    # S_COM_TAX: SOWs 2 and 3 share SOW 1 in 2015 (SW_TSW) and take its tax there; from 2020 each has its own
    x = stg_v(tm, "S_COM_TAX")
    @test x[tx("2015", "1")] == 0.01 && x[tx("2015", "2")] == 0.01 && x[tx("2015", "3")] == 0.01 && x[tx("2020", "2")] == 0.05 &&
          !haskey(x, tx("2020", "1")) && !haskey(x, tx("2010", "2"))
    # SUC_L: 1 for the active LHS constraint, none for the RHS one, the count of periods for the one not in UC_ON (G34)
    @test stg_v(tm, "SUC_L") == Dict(("REG1", au) => 1.0, ("REG1", rnw) => 2.0)
    # SW_UCT (UC_ON is not asked): REG2's RHS constraint in its period for the SOW alive there (2010: SOW 1); an LHS one
    # for the SOWs alive in the next period (2010: SOW 1, alive in 2015; 2015, 2020, 2030: all three)
    @test stg_m(tm, "SW_UCT") == Set(vcat([(au, "2010", "1"), (rnw, "2010", "1")], [(au, t, w) for t in ("2015", "2030") for w in ("1", "2", "3")],
                                          [(rnw, "2020", w) for w in ("1", "2", "3")]))
    bfirst, elast = gset(tm, "BOHYEAR").keys[2][1], gset(tm, "EOHYEAR").keys[end-1][1]
    f = stg_v(tm, "S_FLO_CUM")
    @test f[("REG1", "MINCOA1", "ACT", bfirst, elast, "LO", "2", "2")] == 5.0 && !any(k -> k[4] == "BOH", keys(f))
    @test f[("REG1", "MINCOA1", "ACT", bfirst, elast, "LO", "1", "2")] == 5.0 && !haskey(f, ("REG1", "MINCOA1", "ACT", bfirst, elast, "LO", "1", "1"))
    @test ("REG1", "MINCOA1", "ACT", bfirst, elast) in stg_m(tm, "RPC_CUMFLO")
    @test all(f[cf("MINCOA1", by, ey, "FX", w)] == 7.0 && f[cf("MINGAS3", by, "2030", "LO", w)] == 7.0 && f[cf("MINGAS3", "2010", ey, "FX", w)] == 5.0
              for w in ("1", "2", "3"))
    @test !any(k -> k[4] == "BOH" || k[5] == "EOH", keys(f))
    # S_UC_RHS: the stage-1 record of SOW 3 is removed (L24); the deterministic limit to stage 1, SOW 1 (L39), then to every
    # SOW (L43, stage 1), then SOW 2's own (stage 2); a limit only SOW 3 has stays SOW 3's
    r = stg_v(tm, "S_UC_RHS")
    @test r[(au, "UP", "1", "1")] == 3.0 && r[(au, "UP", "1", "2")] == 7.0 && r[(au, "UP", "1", "3")] == 3.0 && r[(au, "UP", "2", "2")] == 7.0
    @test !any(k -> k[1] == au && k[2] == "LO", keys(r)) && r[(rnw, "LO", "1", "3")] == 1.0 && !haskey(r, (rnw, "LO", "1", "1"))
    # S_DAM_COST: the series has data at stage 2, SOW 1, not at stage 1: the deterministic costs become stage 1 (L39), go to
    # the SOWs alive in each period (L43) and SOW 1 takes its own in 2030
    dm(t, j, w) = ("REG1", t, "TRACO2", "MEuro05", j, w)
    x = stg_v(tm, "S_DAM_COST")
    @test x[dm("2015", "1", "1")] == 2.0 && !haskey(x, dm("2015", "1", "2")) && x[dm("2030", "1", "1")] == 7.0 && x[dm("2030", "1", "2")] == 2.0 &&
          x[dm("2050", "1", "3")] == 2.0 && x[dm("0", "2", "1")] == 7.0 && !haskey(x, dm("0", "1", "1"))
end

# Layer 1 at the coef checkpoint against GAMS's v4.9.8 references (local: TIMESJL_STC_REFERENCE is the folder that
# holds the TIMES_Demo-demo12_stc* references), from GAMS's ppm dump: first the symbols stages.stc and fillsow.stc
# leave changed, straight after `stages_stc!`; then the whole ppm -> coef segment on every set and parameter
# (`coef_cpt!` calls `stages_stc!` in the place of coefmain.mod L11).
if haskey(ENV, "TIMESJL_STC_REFERENCE")
    @testset "ppm -> coef layer 1, $c/$var" for c in ("stc", "stc3", "stcmx", "stclam", "stcext", "tradeoff", "spines", "sensis"),
                                                  var in ("reduce_off", "as_run")
        dir = joinpath(ENV["TIMESJL_STC_REFERENCE"], "TIMES_Demo-demo12_" * c, var)
        sw = TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run"))
        ref = DumpData(joinpath(dir, "coef"))
        tm = stages_stc!(TimesModel(joinpath(dir, "ppm"); switches=copy(sw)))
        r = layer1(tm, ref, filter(n -> haskey(ref.dump.symbols, n), stages_stc_writes()))
        foreach(d -> ispass(d) || println(c, "/", var, ": ", d, " ", d.examples), r)
        @test length(r) >= 47 && all(ispass, r)
        # the whole segment: coef_cpt! calls stages_stc! in the place of coefmain.mod L11 (maindrv.mod L65)
        tm = TimesModel(joinpath(dir, "ppm"); switches=copy(sw))
        for (a, _, f) in PRESOLVE_STEPS
            a == "ppm" && f(tm)
        end
        names = sort([i.name for i in values(ref.dump.symbols) if i.kind in (:set, :parameter) && i.name != "TJL_SOLVEINFO"])
        r = layer1(tm, ref, names)
        foreach(d -> ispass(d) || println(c, "/", var, ": ", d, " ", d.examples), r)
        @test length(names) > 1000 && all(ispass, r)
    end
end
