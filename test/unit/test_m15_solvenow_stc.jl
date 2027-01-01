# M1.5 change 24 (31 Dec 2026; m15-q1, James, 31 Dec 2026): SOLVE_NOW NO in a stochastic run
# (`solve_now_unported`, src/dd/controls.jl).
# GAMS: solve.stc L54-56 (also L85-86, L124-125); solve.stp L9-13, L16, L127, L292-296, L316; pextlevs.stc L16-21, L41;
# maindrv.mod L33-35, L38, L57, L105, L110-113; initmty.mod L445-446; eqobsalv.mod L24-25; solve.mod L22, v4.9.8.
#
# What GAMS does was seen in compile-only runs (TIMES v4.9.8 on GAMS 54.6.1, a=c, 31 Dec 2026 and 1 Jan 2027) of the crafted
# cases demo12_stc, demo12_spines and demo12_sensis (TIMES_Demo demo12, CC BY 4.0) with their SOLVE_NOW line and
# their stochastic switch changed. Two kinds of run stop with error 141 under NO and compile under YES:
#   A. SENSIS without SPINES and without TIMESTEP, through solve.stc L56 (A1: from maindrv.mod L113; A2: where
#      STEPPED is set, by FIXBOH or by the run, through solve.stp L294);
#   B. SPINES with TIMESTEP, through solve.stp L316 and pextlevs.stc.
# STAGES YES alone compiles with NO, stepped or not; so does SPINES YES without TIMESTEP. The rows below hold
# the result of each form: what TIMES.jl must do, and (in the comments) what GAMS did where it is not plain.
using Test
using TIMES: compile_run, run_model, run_solve_now, solve_now_copy, times_demo_dir, times_source, UnportedError

const C24_DD = normpath(joinpath(@__DIR__, "..", "..", "reference", "dd"))
const C24_DIRS = [times_demo_dir(), joinpath(C24_DD, "demo12_stc")]
const C24_HOW = "TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141"
# the start of each message, by kind
const C24_MSG = Dict(
    :A1 => "solve.stc L56 (SOLVE_NOW NO in a SENSIS run: $C24_HOW. L56 includes the report code of rptlite.rpt",
    :A2 => "solve.stc L56, through solve.stp L292-294 (SOLVE_NOW NO in a SENSIS run with STEPPED set, by FIXBOH or by the run, " *
           "and no TIMESTEP: $C24_HOW. L56 includes the report code of rptlite.rpt",
    :B => "solve.stp L316 (SOLVE_NOW NO in a SPINES run stepped by TIMESTEP: $C24_HOW, first at pextlevs.stc L16.")

"""
The run file of a crafted case (or demo12.run) in a new folder: its SOLVE_NOW line replaced by `now` (which may
hold further lines), then `subst`, then `late` put just before the line that includes maindrv.mod.
"""
function c24_run(case, now; subst=Pair{String,String}[], late="")
    from = case == "demo12" ? joinpath(times_demo_dir(), "demo12.run") : joinpath(C24_DD, case, "$case.run")
    t = replace(read(from, String), "\r\n" => "\n")
    own = r"^\$   SET SOLVE_NOW             YES"m
    @test length(collect(eachmatch(own, t))) == 1
    t = replace(t, own => now)
    for p in subst
        occursin(first(p), t) || error("not in the run file: $(first(p))")
        t = replace(t, p)
    end
    if !isempty(late)
        main = r"^\$ ?BATINCLUDE maindrv\.mod mod"mi
        length(collect(eachmatch(main, t))) == 1 || error("no single maindrv.mod line in $case")
        t = replace(t, main => SubstitutionString(replace(late, "\\" => "\\\\") * "\n\\0"))
    end
    run = joinpath(mktempdir(), "$case.run")
    write(run, t)
    return run
end

"The message `run_model`'s compile stops with, up to maindrv.mod; nothing when it goes on."
function c24_refusal(run; copy=true)
    f = copy ? solve_now_copy(run, joinpath(dirname(run), "out")) : run
    try
        compile_run(f; dirs=C24_DIRS, full=false, globals=Dict("RUN_NAME" => "demo12"))
        return nothing
    catch e
        e isa UnportedError || rethrow()
        return e.what
    end
end

"The kind of this change's refusal in a message (`:A1`, `:A2`, `:B`), or nothing."
function c24_kind(m)
    m === nothing && return nothing
    k = [k for (k, s) in C24_MSG if startswith(m, s)]
    @test length(k) <= 1
    isempty(k) && @test !occursin("SOLVE_NOW NO in a", m)
    return isempty(k) ? nothing : only(k)
end

const C24_SENSIS = "\$   SET SENSIS                YES"
const C24_SPINES = "\$   SET SPINES                YES"
const C24_STAGES = "\$   SET STAGES                YES"
# lines the crafted run files set after their SOLVE_NOW line: a form that changes one replaces the line itself
const C24_VARUC = "\$   SET VAR_UC                YES \n"
const C24_SOLVEDA = "\$   SET SOLVEDA               YES\n"
const C24_VDA = "\$   SET VDA                   YES \n"
const NO, YES = "\$SET SOLVE_NOW NO", "\$SET SOLVE_NOW YES"
const TS, FB = "\n\$SET TIMESTEP 20", "\n\$SET FIXBOH 2010"

@testset "the cited lines of the TIMES source" begin
    line(f, l) = readlines(joinpath(times_source(), f))[l]
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDPHASE1", line("solve.stc", 54))
    @test occursin("BATINCLUDE rptlite.rpt S WW, ALLSOW, NO", line("solve.stc", 56))
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDPHASE2", line("solve.stc", 85))
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDLD", line("solve.stc", 124))
    @test occursin("%STAGES% == YES \$SET STAGES YES", line("maindrv.mod", 33))
    @test occursin("%SENSIS% == YES \$SET STAGES Yes", line("maindrv.mod", 34))
    @test occursin("IFI %SPINES% == YES \$SET STAGES YES", line("maindrv.mod", 35))
    @test occursin("IF SET TIMESTEP \$SETGLOBAL STEPPED +", line("maindrv.mod", 38))
    @test occursin("IFI %INTEXT_ONLY% ==YES \$GOTO SKIPTOEND", line("maindrv.mod", 57))
    @test occursin("IF NOT %RPOINT%==NO \$GOTO REPORT", line("maindrv.mod", 105))
    @test occursin("\$SETLOCAL EXT stc", line("maindrv.mod", 110))
    @test occursin(r"IF SET STEPPED +\$SETLOCAL EXT stp", line("maindrv.mod", 111))
    @test occursin(r"IFI %MERGE% == YES +\$SETLOCAL EXT mrg", line("maindrv.mod", 112))
    @test occursin("BATINCLUDE solve.%EXT% %1", line("maindrv.mod", 113))
    @test occursin("'%SOLVE_NOW%'==NO  \$GOTO NO_SOLVE", line("solve.mod", 22))
    @test occursin("\$IF SET FIXBOH \$SETGLOBAL STEPPED -", line("initmty.mod", 445))
    @test occursin("\$IF SET TIMESTEP \$SETGLOBAL STEPPED +", line("initmty.mod", 446))
    @test line("solve.stp", 9) == "\$SET STEPPED YES"
    @test line("solve.stp", 10) == "\$IFI NOT %SPINES%==YES"
    @test line("solve.stp", 11) == "\$IFI %STAGES%==YES \$SET STEPPED NO"
    @test line("solve.stp", 12) == "\$IF %STEPPED%==NO"
    @test startswith(line("solve.stp", 13), "\$IF SET TIMESTEP \$ABORT")
    @test line("solve.stp", 16) == "\$IF NOT SET TIMESTEP \$SET TIMESTEP '999' SET STEPPED NO"
    @test line("solve.stp", 127) == "\$IF %STEPPED%==YES \$BATINCLUDE eqobsalv.%1 STP EXIT"
    @test line("solve.stp", 292) == "\$ IFI %STAGES%==YES \$SET EXT stc"
    @test line("solve.stp", 293) == "\$ IFI %SPINES%==YES \$SET EXT mod"
    @test line("solve.stp", 294) == "\$ BATINCLUDE solve.%EXT%"
    @test startswith(line("solve.stp", 296), "\$IF NOT %STEPPED%==YES  \$GOTO ENDSTEP")
    @test startswith(line("solve.stp", 316), "\$ IFI %SPINES%==YES \$BATINCLUDE pextlevs.stc")
    @test occursin("%EQ%E_COMPRD.M(", line("pextlevs.stc", 16))
    @test occursin("%EQ%N_UCRTP.M(", line("pextlevs.stc", 21))
    @test occursin("%VAR%_RCAP.L(", line("pextlevs.stc", 41))
    @test line("eqobsalv.mod", 24) == "\$IF %STEPPED%==+"
    @test occursin("%1==mod \$GOTO EQUA", line("eqobsalv.mod", 25))
    @test occursin("EQE_CPT.M(RTP)", line("rptmisc.rpt", 31))
    # the six lines in error in a SENSIS run: four read equation marginals, two read variable levels
    @test occursin("VAR_BLND.L(", line("eqobjvar.rpt", 104)) && occursin("EQ_IRE.M(", line("cost_ann.rpt", 127))
    @test occursin("EQ_PEAK.M(", line("rptmisc.rpt", 64)) && occursin("%VAR%_RCAP.L(", line("rptmisc.rpt", 73))
    @test occursin("EQN_UCRTP.M(", line("rptmisc.rpt", 157))
    @test occursin("\$IF SET FIXBOH \$ABORT Could not load gdx file", line("spoint.mod", 49))
end

@testset "each form as GAMS takes it" begin
    sub(p...) = Pair{String,String}[p...]
    # (case, the SOLVE_NOW line and lines after it, replacements, lines before maindrv.mod, this change's refusal)
    # The refusal is nothing where GAMS compiles the form with NO, and where it fails with YES as well.
    FORMS = [
        # --- A1: SENSIS, not stepped; the spellings of SOLVE_NOW and SENSIS
        ("demo12_sensis", NO, [], "", :A1),
        ("demo12_sensis", "\$SET SOLVE_NOW 'NO'", [], "", :A1),
        ("demo12_sensis", "\$SETGLOBAL SOLVE_NOW NO", [], "", :A1),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS yes"], "", :A1),                   # maindrv.mod L34: $IFI
        ("demo12_sensis", NO, [C24_SENSIS => "\$SETGLOBAL SENSIS YES"], "", :A1),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET STAGES YES"], "", :A1), # L34 comes after L33
        ("demo12_sensis", YES, [], "", nothing),
        ("demo12_sensis", "", [], "", nothing),
        ("demo12_sensis", "\$SET SOLVE_NOW No", [], "", nothing),                             # solve.mod L22: $IF, case-exact
        ("demo12_sensis", "\$SET SOLVE_NOW no", [], "", nothing),
        ("demo12_sensis", "\$SETLOCAL SOLVE_NOW NO", [], "", nothing),                        # not seen in maindrv.mod (G62)
        ("demo12_sensis", NO, [C24_SENSIS => "\$SETLOCAL SENSIS YES"], "", nothing),
        # SPINES beside SENSIS, in any case (L35, $IFI, after L34): GAMS compiles
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES YES"], "", nothing),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES yes"], "", nothing),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES Yes"], "", nothing),
        # --- INTEXT_ONLY YES in any case (L57, $IFI): GAMS compiles; not seen as a $SETLOCAL, and NO is not YES
        ("demo12_sensis", NO * "\n\$SET INTEXT_ONLY YES", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SET INTEXT_ONLY yes", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SETGLOBAL INTEXT_ONLY Yes", [], "", nothing),
        ("demo12_sensis", NO, [], "\$SET INTEXT_ONLY YES", nothing),
        ("demo12_sensis", NO * FB * "\n\$SET INTEXT_ONLY YES", [], "", nothing),
        ("demo12_spines", NO * TS * "\n\$SET INTEXT_ONLY YES", [], "", nothing),
        ("demo12_spines", NO * TS * "\n\$SET INTEXT_ONLY yes", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SETLOCAL INTEXT_ONLY YES", [], "", :A1),
        ("demo12_sensis", NO * "\n\$SET INTEXT_ONLY NO", [], "", :A1),
        # --- RPOINT (L105): initmty.mod L441 sets the global NO, so only a scoped value or one set after it counts.
        # With RPOINT YES GAMS fails with YES and NO alike, in the reports or in spoint.mod; and with `no`, which is
        # not NO for L105 ($IF, case-exact)
        ("demo12_sensis", NO * "\n\$SET RPOINT YES", [], "", nothing),
        ("demo12_sensis", NO, [], "\$SET RPOINT YES", nothing),
        ("demo12_sensis", NO * FB * "\n\$SET RPOINT YES", [], "", nothing),
        ("demo12_spines", NO * TS * "\n\$SET RPOINT YES", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SET RPOINT no", [], "", nothing),
        ("demo12_sensis", NO * FB * "\n\$SET RPOINT no", [], "", nothing),
        ("demo12_spines", NO * TS * "\n\$SET RPOINT no", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SETGLOBAL RPOINT YES", [], "", :A1),                      # set NO again at L441
        ("demo12_sensis", NO * "\n\$SET RPOINT NO", [], "", :A1),
        ("demo12_spines", NO * TS * "\n\$SETGLOBAL RPOINT YES", [], "", :B),
        # --- A2: SENSIS with STEPPED set and no TIMESTEP (maindrv.mod L111, solve.stp L16, L292-294)
        ("demo12_sensis", NO * FB, [], "", :A2),                                              # initmty.mod L445
        ("demo12_sensis", "\$SET SOLVE_NOW 'NO'" * FB, [], "", :A2),
        ("demo12_sensis", "\$SETGLOBAL SOLVE_NOW NO" * FB, [], "", :A2),
        ("demo12_sensis", NO * FB, [C24_SENSIS => "\$SET SENSIS yes"], "", :A2),
        ("demo12_sensis", NO * FB, [C24_SENSIS => "\$SET SENSIS YES\n\$SET STAGES YES"], "", :A2),
        ("demo12_sensis", NO * "\n\$SET STEPPED YES", [], "", :A2),
        ("demo12_sensis", NO * "\n\$SET STEPPED NO", [], "", :A2),                            # L111: $IF SET
        ("demo12_sensis", NO * "\n\$SET STEPPED -", [], "", :A2),
        ("demo12_sensis", NO * "\n\$SET STEPPED ''", [], "", :A2),
        ("demo12_sensis", NO * "\n\$SETGLOBAL STEPPED YES", [], "", :A2),
        ("demo12_sensis", NO * "\n\$SETGLOBAL STEPPED -", [], "", :A2),
        ("demo12_sensis", NO, [], "\$SET STEPPED YES", :A2),
        ("demo12_sensis", YES * FB, [], "", nothing),
        ("demo12_sensis", "\$SET SOLVE_NOW No" * FB, [], "", nothing),
        ("demo12_sensis", "\$SETLOCAL SOLVE_NOW NO" * FB, [], "", nothing),
        ("demo12_sensis", FB, [], "", nothing),
        ("demo12_sensis", NO * FB, [C24_SENSIS => "\$SETLOCAL SENSIS YES"], "", nothing),
        # FIXBOH that initmty.mod does not see sets no STEPPED: the run is not stepped, A1
        ("demo12_sensis", NO, [], "\$SET FIXBOH 2010", :A1),
        ("demo12_sensis", NO * "\n\$SETLOCAL FIXBOH 2010", [], "", :A1),
        # STEPPED `+` without TIMESTEP: GAMS fails with YES as well (eqobsalv.mod L24-25; error 66 at the SOLVE)
        ("demo12_sensis", NO * "\n\$SET STEPPED +", [], "", nothing),
        ("demo12_sensis", NO * "\n\$SETGLOBAL STEPPED +", [], "", nothing),
        ("demo12_sensis", NO * FB * "\n\$SET STEPPED +", [], "", nothing),
        # SENSIS (or STAGES) with TIMESTEP and no SPINES: GAMS stops at solve.stp L13, error 343, with YES and NO alike
        ("demo12_sensis", NO * TS, [], "", nothing),
        ("demo12_sensis", NO * TS * FB, [], "", nothing),
        ("demo12_sensis", NO * TS, [C24_SENSIS => "\$SET SENSIS YES\n\$SET STAGES YES"], "", nothing),
        ("demo12_stc", NO * TS, [], "", nothing),
        # the same with TIMESTEP set only after initmty.mod, where no STEPPED is set yet (maindrv.mod L38 sets it)
        ("demo12_sensis", NO, [], "\$SET TIMESTEP 20", :late),
        ("demo12_sensis", NO * FB, [], "\$SET TIMESTEP 20", :late),
        ("demo12_sensis", NO * "\n\$SET STEPPED YES", [], "\$SET TIMESTEP 20", :late),
        ("demo12_stc", NO, [], "\$SET TIMESTEP 20", :late),
        # SPINES beside SENSIS with STEPPED set and no TIMESTEP: GAMS compiles (solve.stp L293, L296)
        ("demo12_sensis", NO * FB, [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES YES"], "", nothing),
        ("demo12_sensis", NO * "\n\$SET STEPPED YES", [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES yes"], "", nothing),
        # --- B: SPINES with TIMESTEP (solve.stp L10-11, L293, L296, L316), with or without the others
        ("demo12_spines", NO * TS, [], "", :B),
        ("demo12_spines", "\$SET SOLVE_NOW 'NO'" * TS, [], "", :B),
        ("demo12_spines", "\$SETGLOBAL SOLVE_NOW NO" * TS, [], "", :B),
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SET SPINES yes"], "", :B),               # solve.stp L10, L293, L316: $IFI
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SETGLOBAL SPINES YES"], "", :B),
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SET SPINES YES\n\$SET SENSIS YES"], "", :B),
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SET SPINES Yes\n\$SET SENSIS YES"], "", :B),
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SET SPINES YES\n\$SET STAGES YES"], "", :B),
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SET SPINES YES\n\$SET STAGES YES\n\$SET SENSIS YES"], "", :B),
        ("demo12_spines", NO * TS * FB, [], "", :B),
        ("demo12_spines", NO * "\n\$SETGLOBAL TIMESTEP 20", [], "", :B),
        ("demo12_spines", NO, [], "\$SET TIMESTEP 20", :B),                                   # maindrv.mod L38
        ("demo12_spines", NO * TS * "\n\$SET STEPPED NO", [], "", :B),                        # solve.stp L9 sets it again
        ("demo12_spines", NO * TS * "\n\$SET STEPPED +", [], "", :B),
        ("demo12_spines", YES * TS, [], "", nothing),
        ("demo12_spines", TS, [], "", nothing),
        ("demo12_spines", "\$SET SOLVE_NOW No" * TS, [], "", nothing),
        ("demo12_spines", "\$SET SOLVE_NOW no" * TS, [], "", nothing),
        ("demo12_spines", "\$SETLOCAL SOLVE_NOW NO" * TS, [], "", nothing),
        ("demo12_spines", NO * "\n\$SETLOCAL TIMESTEP 20", [], "", nothing),                  # not seen in maindrv.mod
        ("demo12_spines", NO * TS, [C24_SPINES => "\$SETLOCAL SPINES YES"], "", nothing),     # a deterministic stepped run
        # SPINES without TIMESTEP: GAMS compiles with NO, with STEPPED set or not
        [("demo12_spines", now, [], "", nothing) for now in (NO, YES, "", "\$SET SOLVE_NOW No")]...,
        ("demo12_spines", NO * FB, [], "", nothing),
        ("demo12_spines", NO * "\n\$SET STEPPED YES", [], "", nothing),
        ("demo12_spines", NO * "\n\$SET STEPPED +", [], "", nothing),
        ("demo12_spines", NO, [C24_SPINES => "\$SET SPINES YES\n\$SET STAGES YES"], "", nothing),
        # --- STAGES alone: GAMS compiles with NO, stepped by FIXBOH or STEPPED or not (with TIMESTEP: above)
        [("demo12_stc", now, [], "", nothing) for now in (NO, YES, "", "\$SET SOLVE_NOW No")]...,
        ("demo12_stc", NO, [C24_STAGES => "\$SET STAGES Yes"], "", nothing),                  # L33 makes it YES
        ("demo12_stc", NO * FB, [], "", nothing),
        ("demo12_stc", NO * FB, [C24_STAGES => "\$SET STAGES Yes"], "", nothing),
        ("demo12_stc", NO * "\n\$SET STEPPED YES", [], "", nothing),
        # --- a deterministic run, stepped or not: GAMS compiles with NO
        ("demo12", NO, [], "", nothing),
        ("demo12", YES, [], "", nothing),
        ("demo12", NO * TS, [], "", nothing),
        ("demo12", NO * FB, [], "", nothing),
        ("demo12", NO * TS * FB, [], "", nothing),
        ("demo12", NO * "\n\$SET STEPPED YES", [], "", nothing),
        ("demo12", NO * "\n\$SET INTEXT_ONLY YES", [], "", nothing),
    ]
    for (case, now, subst, late, want) in FORMS
        m = c24_refusal(c24_run(case, now; subst=sub(subst...), late=late))
        @test c24_kind(m) === (want === :late ? nothing : want)
        # nothing else stops these compiles: where this change does not refuse, the compile goes on
        want === nothing && @test m === nothing
        # :late, a TIMESTEP set only after initmty.mod: M1.5 change 18 stops it (GAMS stops too, solve.stp L13)
        want === :late && @test m !== nothing && occursin("initmty.mod reads %TIMESTEP%", m)
    end
end

@testset "other settings beside the two kinds: GAMS still stops with NO and compiles with YES" begin
    # VAR_UC as a global, or not set by the run: stages.stc L20 sets the global YES (a scoped VAR_UC: next testset)
    for (case, now, kind) in (("demo12_sensis", NO, :A1), ("demo12_sensis", NO * FB, :A2), ("demo12_spines", NO * TS, :B)),
        line in ("\$SETGLOBAL VAR_UC NO\n", "* none\n")
        @test c24_kind(c24_refusal(c24_run(case, now; subst=[C24_VARUC => line]))) === kind
    end
    @test c24_kind(c24_refusal(c24_run("demo12_spines", NO * TS; subst=[C24_SOLVEDA => "\$SET SOLVEDA 1\n"]))) === :B
    for (case, now, want) in (
        ("demo12_sensis", NO * "\n\$SET RETIRE YES", :A1),
        ("demo12_sensis", NO * FB * "\n\$SET RETIRE YES", :A2),
        ("demo12_sensis", NO * "\n\$SET LPOINT lp", :A1),            # no such gdx file: spoint.mod L42-48 load nothing
        ("demo12_sensis", NO * "\n\$SET SPOINT 3", :A1),             # GAMS run with the gdx file present: a load point is no assignment
        ("demo12_spines", NO * TS * "\n\$SET SPOINT 3", :B),
        ("demo12_spines", NO * TS * "\n\$SET REDUCE NO", :B),
        ("demo12_spines", NO * TS * "\n\$SET RETIRE YES", :B))
        @test c24_kind(c24_refusal(c24_run(case, now))) === want
    end
end

@testset "forms that get the message although GAMS fails them with YES too (left: no run GAMS compiles is refused)" begin
    # the stochastic switch set only after initmty.mod (the extension is not loaded: first error 120 at fillparm.gms L27
    # through prep_ext.stc L10, with YES and NO alike); the stop of M1.5 change 18 on a late control is in the same message
    for (case, now, sw, late, want) in (
        ("demo12_sensis", NO, C24_SENSIS, "\$SET SENSIS YES", :A1),
        ("demo12_sensis", NO * FB, C24_SENSIS, "\$SET SENSIS YES", :A2),
        ("demo12_spines", NO * TS, C24_SPINES, "\$SET SPINES YES", :B),
        ("demo12_spines", NO * TS, C24_SPINES, "\$SETGLOBAL SPINES YES", :B))
        @test c24_kind(c24_refusal(c24_run(case, now; subst=[sw => "* none"], late=late))) === want
    end
    # FIXBOH with an LPOINT whose gdx file is not there: spoint.mod L49 aborts (error 343) with YES and NO alike;
    # the check does not look for the file
    @test c24_kind(c24_refusal(c24_run("demo12_sensis", NO * FB * "\n\$SET LPOINT lp"))) === :A2
    @test c24_kind(c24_refusal(c24_run("demo12_spines", NO * TS * FB * "\n\$SET LPOINT lp"))) === :B
    # VAR_UC not exactly YES by the run's own $SET, which hides the global YES of stages.stc L20: L21 aborts (error 343)
    for (case, now, kind) in (("demo12_sensis", NO, :A1), ("demo12_sensis", NO * FB, :A2), ("demo12_spines", NO * TS, :B))
        for v in ("NO", "yes")
            @test c24_kind(c24_refusal(c24_run(case, now; subst=[C24_VARUC => "\$SET VAR_UC $v\n"]))) === kind
        end
        @test c24_kind(c24_refusal(c24_run(case, now; late="\$SET VAR_UC NO"))) === kind
        # VDA NO: error 140 from pp_actef.vda L56 on; VDA's own refusal follows in the same message
        m = c24_refusal(c24_run(case, now; subst=[C24_VDA => "\$SET VDA NO\n"]))
        @test c24_kind(m) === kind && occursin("eqmain.mod L23, uc_cap.mod L36 (VDA is", m)
    end
    # an empty TIMESTEP is set for `$IF SET`, and solve.stp L43 then has no number (error 119)
    @test c24_kind(c24_refusal(c24_run("demo12_spines", NO * "\n\$SET TIMESTEP ''"))) === :B
    # TIMESED YES in a SPINES run: error 140 at eqobjels.mod L49, with a base-price file or without one
    @test c24_kind(c24_refusal(c24_run("demo12_spines", NO * TS * "\n\$SET TIMESED YES"))) === :B
end

@testset "wider than GAMS, or another refusal's" begin
    # `$ONIMPLICITASSIGN` turns error 141 off: GAMS compiles both kinds with it; the DD reader keeps no record
    # of the line and TIMES.jl refuses all the same (wider than GAMS, recorded in docs/m15-plan.md)
    @test c24_kind(c24_refusal(c24_run("demo12_sensis", NO * "\n\$ONIMPLICITASSIGN"))) === :A1
    @test c24_kind(c24_refusal(c24_run("demo12_sensis", NO * FB * "\n\$ONIMPLICITASSIGN"))) === :A2
    @test c24_kind(c24_refusal(c24_run("demo12_spines", NO * TS * "\n\$ONIMPLICITASSIGN"))) === :B
    # MERGE YES keeps its own refusal alone (maindrv.mod L112); GAMS fails it with YES and NO alike
    # (L83 and L112 are $IFI: `yes` is YES)
    for (case, now) in (("demo12_sensis", NO), ("demo12_sensis", NO * FB), ("demo12_spines", NO * TS)), v in ("YES", "yes")
        m = c24_refusal(c24_run(case, now * "\n\$SET MERGE $v"))
        @test startswith(m, "maindrv.mod L83, L112-113 (MERGE YES") && c24_kind(m) === nothing
    end
    # compiled without run_model's copy, as m13_gate.jl --from-dd does with the harness's file: not refused
    @test c24_refusal(c24_run("demo12_sensis", NO); copy=false) === nothing
    @test c24_refusal(c24_run("demo12_spines", NO * TS); copy=false) === nothing
end

@testset "run_model: this message, before the stochastic extension's own refusal and before :stepped" begin
    thrown(run) = try
        run_model(run; dd=C24_DIRS, out=mktempdir(), solve=false, verbose=false)
    catch err
        err
    end
    for (case, now, kind) in (("demo12_sensis", NO, :A1), ("demo12_sensis", NO * FB, :A2), ("demo12_spines", NO * TS, :B))
        e = thrown(c24_run(case, now))
        @test e isa UnportedError && c24_kind(e.what) === kind
    end
    # the other runs go on as before: today to the refusal of the stochastic extension
    # (`init_ext_vda_unported`); once it is translated, to a generated model
    for (case, now, why) in (("demo12_sensis", YES, "maindrv.mod L33-36 (SENSIS YES"), ("demo12_stc", NO, "init_ext.vda L133 (STAGES YES)"),
                             ("demo12_spines", NO, "maindrv.mod L33-36 (SPINES YES"), ("demo12_spines", YES * TS, "maindrv.mod L33-36 (SPINES YES"),
                             ("demo12_sensis", NO * "\n\$SET INTEXT_ONLY YES", ""))
        r = thrown(c24_run(case, now))
        @test !(r isa Exception) && (r.ok || (r.status == :not_translated && occursin(why, sprint(showerror, r.error))))
    end
    # a deterministic stepped run with NO is unchanged: not solved, `:stepped`
    r = thrown(c24_run("demo12", NO * TS))
    @test !(r isa Exception) && r.ok && r.status == :stepped
end
