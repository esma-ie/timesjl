# M1.3 change 71: the stochastic preprocessing, prep_ext.stc (preppm.mod L216) with recurrin.stc
# MXPAR (the MX macros), v4.9.8 (src/ext/stc/prep_ext.jl, src/ext/stc/recurrin.jl).
#
# The crafted STAGES cases start from GAMS's input dump (the demo12_stc*_input fixtures of change 70)
# and run TIMES.jl's own steps to the end of preppm.mod L212 without STAGES (init_ext refuses a STAGES
# run until change 74), then prep_ext! with STAGES YES. The values checked on demo12_stc, stc3 and
# stcmx are those of GAMS's prep dump (v4.9.8 references, timesjl-ref-v498-crafted; layer 1 on every
# symbol is scripts/m13_probe.jl, and the last testset below with TIMESJL_STC_REFERENCE set). The
# branches no crafted case reaches are checked on states set by hand: S_DAM_COST (L18), S_COM_CUMPRD
# and the BOH/EOH labels (L27), an EPS lower limit (L29), an 'N' limit already set (L45), and the
# INF upper limits of L50-55 (no crafted case writes one; L53 is reached only where the limit exists).

using TIMES: TimesModel, DumpData, layer1, gset, gparam, gvalues, gmembers, gput!, InterpState, prep_ext!,
             prep_ext_stc!, prep_ext_unported, stages_stc, stages_on_stc, mxpar_stc, rtcs_fr_target_stc, PRESOLVE_STEPS
using TIMES.Reference: ispass

const STC_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "YES",
                          "XTQA" => "YES")

"demo12_stc* after TIMES.jl's steps through preppm! (no STAGES, so init_ext! runs), then STAGES YES."
function stc_state(prefix)
    tm = TimesModel(joinpath(FIXTURES, prefix * "_input"); switches=copy(STC_SWITCHES))
    for (_, n, f) in PRESOLVE_STEPS
        n == "prep_ext" && break
        f(tm)
    end
    tm.switches["STAGES"] = "YES"
    return tm
end

@testset "%STAGES% (maindrv.mod L33-35) and recurrin.stc MXPAR" begin
    d = joinpath(FIXTURES, "demo12_stc_input")
    st(sw) = TimesModel(d; switches=sw)
    @test stages_stc(st(Dict{String,String}())) == "" && !stages_on_stc(st(Dict{String,String}()))
    # one copy of L33-35: stages_stc(tm) is stages_switch on the model's switches, and the tags follow it (L66)
    for sw in (Dict{String,String}(), Dict("STAGES" => "YES"), Dict("STAGES" => "yes"), Dict("STAGES" => "'Yes'"),
               Dict("STAGES" => "NO"), Dict("SENSIS" => "YES"), Dict("SPINES" => "yes"), Dict("STAGES" => "YES", "SENSIS" => "YES"),
               Dict("SENSIS" => "YES", "SPINES" => "YES"), Dict("STAGES" => "NO", "SPINES" => "YES"))
        t = st(sw)
        @test stages_stc(t) == TIMES.stages_switch(sw) && t.tags.stochastic == (stages_stc(t) == "YES")
    end
    @test stages_stc(st(Dict("STAGES" => "yes"))) == "YES" && stages_on_stc(st(Dict("STAGES" => "yes")))
    # SENSIS: %STAGES% is `Yes` (L34): prep_ext.stc runs ($IFI), VARMAC is not set ($IF, recurrin.stc L19)
    t = st(Dict("SENSIS" => "YES"))
    @test stages_stc(t) == "Yes" && stages_on_stc(t) && !mxpar_stc(t).varmac
    @test stages_stc(st(Dict("SENSIS" => "YES", "SPINES" => "YES"))) == "YES"        # L35 after L34
    t = st(Dict("SPINES" => "YES"))
    @test mxpar_stc(t).varmac && mxpar_stc(t).need && mxpar_stc(t).prc_dynucmx && !mxpar_stc(t).coef_afmx
    # demo12_stc: no S_NCAP_AFS or S_COM_FR, so no macro (L25); %MX% stays empty
    m = mxpar_stc(st(Dict("STAGES" => "YES")))
    @test m.varmac && !m.need && !m.mx && !m.rtcs_frmx
    @test rtcs_fr_target_stc(st(Dict("STAGES" => "YES")).data) == "RTCS_FR"
    # demo12_stcmx: both, so COEF_AFMX, COM_FRMX and the RTCS_FR macro over RTCS_FRMX (L46-49)
    t = TimesModel(joinpath(FIXTURES, "demo12_stcmx_input"); switches=Dict("STAGES" => "YES"))
    m = mxpar_stc(t)
    @test m.need && m.mx && m.coef_afmx && m.com_frmx && m.rtcs_frmx && !m.prc_dynucmx
    @test rtcs_fr_target_stc(t.data) == "RTCS_FRMX"
    @test rtcs_fr_target_stc(DumpData(joinpath(FIXTURES, "demo12_off_init"))) == "RTCS_FR"
    @test !mxpar_stc(TimesModel(joinpath(FIXTURES, "demo12_stcmx_input"); switches=Dict{String,String}())).need
end

@testset "prep_ext.stc on the crafted STAGES cases (GAMS's prep values)" begin
    v(tm, n) = gparam(tm, n).values
    m(tm, n) = gset(tm, n).members
    # demo12_stc: L10-13 interpolated on the milestones, L31, L37, L43-44, L47, L56
    tm = stc_state("demo12_stc")
    @test isempty(prep_ext_unported(tm))                                 # STAGES is no longer refused here
    prep_ext!(tm)
    @test length(v(tm, "S_COM_PROJ")) == 18 && v(tm, "S_COM_PROJ")[("REG1", "2020", "DTCAR", "2", "3")] == 0.92
    @test v(tm, "S_COM_PROJ")[("REG1", "2015", "DTCAR", "2", "1")] == 1.1
    @test length(v(tm, "S_COM_TAX")) == 6 && v(tm, "S_COM_TAX")[("REG1", "2005", "TRACO2", "ANNUAL", "NET", "MEuro05", "2", "2")] == 0.05
    @test length(v(tm, "S_NCAP_COST")) == 12 && v(tm, "S_NCAP_COST")[("REG1", "2005", "ELCNNNUC01", "2", "2")] == 1.3
    @test length(v(tm, "S_CAP_BND")) == 2
    @test v(tm, "SW_PARM") == Dict(() => 20.0)
    @test ("REG1", "2030", "ELCNNNUC01") in m(tm, "RTP_VARP") && ("REG1", "2050", "ELCNNNUC01") in m(tm, "RTP_VARP")
    @test v(tm, "UC_COM")[("OBJ1", "NET", "LHS", "REG1", "0", "TRACO2", "ANNUAL", "UCN")] == 1.0
    @test issubset([(r, u) for r in ("REG1", "REG2") for u in ("OBJZ", "OBJ1")], m(tm, "UC_R_SUM"))
    @test ("REG1", "OBJZ") in m(tm, "UC_R_EACH") && !(("REG1", "OBJ1") in m(tm, "UC_R_EACH"))
    @test count(k -> k[2] == "OBJZ", m(tm, "UC_T_SUM")) == 12 && Set(k for k in m(tm, "UC_T_SUM") if k[2] == "OBJ1") ==
          Set([("REG1", "OBJ1", "2005"), ("REG2", "OBJ1", "2005")])
    @test ("OBJ1", "N") in m(tm, "UC_DYNBND")
    # L53: AU_NUC_MaxCAP has a deterministic UP limit in 2030: no INF
    @test v(tm, "UC_RHSRT")[("REG1", "AU_NUC_MaxCAP", "2030", "UP")] ≈ 51.7979452054795
    # demo12_stc3: L26, BOH/EOH-free years moved as they are; RC_CUMCOM (L30); SW_PARM without the cleared limits
    tm = stc_state("demo12_stc3")
    prep_ext!(tm)
    @test v(tm, "S_COM_CUM") == Dict(("REG1", "NET", "2015", "2050", "TRACO2", "UP", "3", "1") => 2.4e7)
    @test isempty(v(tm, "S_COM_CUMNET")) && ("REG1", "NET", "2015", "2050", "TRACO2") in m(tm, "RC_CUMCOM")
    @test v(tm, "SW_PARM") == Dict(() => 18.0)
    # demo12_stcmx: L19-21 and the projection of L34
    tm = stc_state("demo12_stcmx")
    prep_ext!(tm)
    @test length(v(tm, "S_FLO_FUNC")) == 6 && v(tm, "S_FLO_FUNC")[("REG1", "2005", "FTE-INDGAS", "ACT", "GAS", "2", "1")] == 1.1
    @test length(v(tm, "S_NCAP_AFS")) == 6 && v(tm, "S_NCAP_AFS")[("REG1", "2050", "ELCREWIN00", "SD", "2", "2")] == 0.3
    @test length(v(tm, "S_COM_FR")) == 6 && v(tm, "S_COM_FR")[("REG1", "2010", "DTCAR", "SD", "2", "3")] == 1.2
    @test m(tm, "RP_FFSGG") == Set([("REG1", "FTE-INDGAS", "ACT", "GAS")])
end

@testset "prep_ext.stc on states set by hand (branches no crafted case reaches)" begin
    tm = stc_state("demo12_stc")
    put!(n, N, kv...) = (x = gvalues(tm, n, N); foreach(((k, a),) -> x[k] = a, kv); gput!(tm, n, x))
    EPS = 0.0                                                    # a stored 0.0 is EPS
    au, rnw = "AU_NUC_MaxCAP", "UC_RNW-PP_LOW"
    # L18: S_DAM_COST, option 3 by default (%8): one point extrapolated both ways
    put!("S_DAM_COST", 6, ("REG1", "2030", "TRACO2", "MEuro05", "2", "1") => 7.0)
    # L26-27: BOH and EOH become the first and last years; L29: an EPS lower limit is dropped, a nonzero one kept
    put!("S_COM_CUMPRD", 7, ("REG1", "BOH", "EOH", "TRACO2", "UP", "2", "1") => 5.0,
         ("REG1", "2010", "2030", "TRACO2", "LO", "2", "1") => EPS)
    put!("S_COM_CUMNET", 7, ("REG1", "2010", "2030", "TRACO2", "LO", "2", "2") => 3.0)
    # L45: OBJ1 has an 'N' limit (EPS): kept; OBJZ has none: -1
    put!("UC_RHS", 2, ("OBJ1", "N") => EPS, (rnw, "UP") => EPS)
    put!("S_UCOBJ", 2, ("OBJ1", "2") => 0.5, ("OBJZ", "1") => 1.0)
    # L50-55: an UP limit of INF where the deterministic one is absent and a SOW limits the constraint; an EPS one stays
    put!("S_UC_RHS", 4, (au, "LO", "2", "1") => 1.0, (rnw, "UP", "2", "1") => 3.0)
    put!("S_UC_RHSR", 5, ("REG2", au, "UP", "2", "2") => 1.0)
    put!("S_UC_RHST", 5, (au, "2030", "LO", "2", "1") => 4.0)
    put!("S_UC_RHSTS", 6, (au, "2030", "SD", "UP", "2", "1") => 2.0)
    put!("S_UC_RHSRTS", 7, ("REG1", au, "2030", "WD", "LO", "2", "1") => 1.0)
    put!("S_UC_RHSRT", 6, ("REG1", rnw, "2030", "LO", "2", "1") => 1.0)
    prep_ext_stc!(InterpState(tm))
    v(n) = gparam(tm, n).values
    @test all(v("S_DAM_COST")[("REG1", t, "TRACO2", "MEuro05", "2", "1")] == 7.0 for t in ("2005", "2010", "2015", "2020", "2030", "2050"))
    bfirst, elast = gset(tm, "BOHYEAR").keys[2][1], gset(tm, "EOHYEAR").keys[end-1][1]
    @test (bfirst, elast) == ("1960", "2200")
    @test v("S_COM_CUM") == Dict(("REG1", "PRD", bfirst, elast, "TRACO2", "UP", "2", "1") => 5.0,
                                 ("REG1", "NET", "2010", "2030", "TRACO2", "LO", "2", "2") => 3.0)
    @test isempty(v("S_COM_CUMPRD")) && isempty(v("S_COM_CUMNET"))
    rc = gset(tm, "RC_CUMCOM").members
    @test ("REG1", "PRD", bfirst, elast, "TRACO2") in rc && !(("REG1", "PRD", "2010", "2030", "TRACO2") in rc)
    @test v("SW_PARM") == Dict(() => 20.0)                               # the cumulative limits are cleared first (L28)
    @test v("UC_RHS")[("OBJ1", "N")] == EPS && v("UC_RHS")[("OBJZ", "N")] == -1.0
    @test v("UC_RHS")[(au, "UP")] == Inf && v("UC_RHS")[(rnw, "UP")] == EPS
    @test v("UC_RHSR")[("REG2", au, "UP")] == Inf
    @test v("S_UC_RHST")[(au, "2030", "LO", "2", "1")] == 4.0 && v("UC_RHST")[(au, "2030", "UP")] == Inf
    @test v("UC_RHSTS")[(au, "2030", "SD", "UP")] == Inf
    @test v("UC_RHSRTS")[("REG1", au, "2030", "WD", "UP")] == Inf
    @test v("UC_RHSRT")[("REG1", rnw, "2030", "UP")] == Inf
    @test v("UC_RHSRT")[("REG1", au, "2030", "UP")] ≈ 51.7979452054795
end

# Layer 1 at the prep checkpoint, every set and parameter, against GAMS's v4.9.8 references (local:
# TIMESJL_STC_REFERENCE is the folder that holds the TIMES_Demo-demo12_stc* references): the init ->
# prep segment from GAMS's init dump, as scripts/m13_probe.jl runs it. UC_T_SUCC is checked on its own:
# with UC_DYNBND('OBJ1','N') (prep_ext.stc L56), equcrtp.vda L61 loops over BD, which leaves 'N' out (G65;
# `equcrtp_prep_ext!`, src/ext/vda/equcrtp.jl).
if haskey(ENV, "TIMESJL_STC_REFERENCE")
    @testset "init -> prep layer 1, $c/$var" for c in ("stc", "stc3", "stcmx", "stclam", "stcext", "tradeoff", "spines", "sensis"),
                                                  var in ("reduce_off", "as_run")
        dir = joinpath(ENV["TIMESJL_STC_REFERENCE"], "TIMES_Demo-demo12_" * c, var)
        tm = TimesModel(joinpath(dir, "init"); switches=TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run")))
        TIMES.qa_warnings!(tm, TIMES.gams_warnings(joinpath(dir, "raw", "tjl_presolve.lst")))
        for (a, n, f) in PRESOLVE_STEPS
            a == "init" && f(tm)
        end
        ref = DumpData(joinpath(dir, "prep"))
        names = filter(n -> haskey(ref.dump.symbols, n) && n != "UC_T_SUCC", TIMES.prep_ext_symbols(tm))
        r = layer1(tm, ref, names)
        foreach(d -> ispass(d) || println(c, "/", var, ": ", d, " ", d.examples), r)
        @test length(names) > 880 && all(ispass, r)
        @test ispass(only(layer1(tm, ref, ["UC_T_SUCC"])))
    end
end
