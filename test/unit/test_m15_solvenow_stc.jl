# M1.5 change 24 (31 Dec 2026; m15-q1, James, 31 Dec 2026): SOLVE_NOW NO in a stochastic run
# (`solve_now_unported`, src/dd/controls.jl).
# GAMS: solve.stc L54-56 (also L85-86, L124-125), maindrv.mod L33-35, L105, L110-113, solve.mod L22, v4.9.8.
#
# What GAMS does was seen in compile-only runs (GAMS 54.6.1, a=c, 31 Dec 2026) of the crafted cases
# demo12_stc, demo12_spines and demo12_sensis (TIMES_Demo demo12, CC BY 4.0) with their SOLVE_NOW line
# changed. Only SENSIS with NO, and no SPINES, stops: error 141, through solve.stc L56. STAGES YES and
# SPINES YES compile with NO. `GAMS_STOPS` below holds the result of each form.
using Test
using TIMES: compile_run, run_solve_now, solve_now_copy, times_demo_dir, times_source, UnportedError

const C24_DD = normpath(joinpath(@__DIR__, "..", "..", "reference", "dd"))
const C24_DIRS = [times_demo_dir(), joinpath(C24_DD, "demo12_stc")]
const C24_MSG = "solve.stc L56 (SOLVE_NOW NO in a SENSIS run: GAMS v4.9.8 does not compile it, error 141."

"The run file of a crafted case (or demo12.run) in a new folder, its SOLVE_NOW line replaced by `now`, then `subst`."
function c24_run(case, now; subst=Pair{String,String}[])
    from = case == "demo12" ? joinpath(times_demo_dir(), "demo12.run") : joinpath(C24_DD, case, "$case.run")
    t = replace(read(from, String), "\r\n" => "\n")
    own = r"^\$   SET SOLVE_NOW             YES"m
    @test length(collect(eachmatch(own, t))) == 1
    t = replace(t, own => now)
    for p in subst
        occursin(first(p), t) || error("not in the run file: $(first(p))")
        t = replace(t, p)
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

const C24_SENSIS = "\$   SET SENSIS                YES"
const NO, YES = "\$SET SOLVE_NOW NO", "\$SET SOLVE_NOW YES"

@testset "the cited lines of the TIMES source" begin
    line(f, l) = readlines(joinpath(times_source(), f))[l]
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDPHASE1", line("solve.stc", 54))
    @test occursin("BATINCLUDE rptlite.rpt S WW, ALLSOW, NO", line("solve.stc", 56))
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDPHASE2", line("solve.stc", 85))
    @test occursin("\$IF %STAGES%==YES \$GOTO ENDLD", line("solve.stc", 124))
    @test occursin("%SENSIS% == YES \$SET STAGES Yes", line("maindrv.mod", 34))
    @test occursin("\$SETLOCAL EXT stc", line("maindrv.mod", 110))
    @test occursin("'%SOLVE_NOW%'==NO  \$GOTO NO_SOLVE", line("solve.mod", 22))
end

@testset "each form as GAMS takes it" begin
    # (case, SOLVE_NOW line, replacements, GAMS stops with error 141)
    GAMS_STOPS = [
        # SENSIS
        ("demo12_sensis", NO, [], true),
        ("demo12_sensis", "\$SET SOLVE_NOW 'NO'", [], true),
        ("demo12_sensis", "\$SETGLOBAL SOLVE_NOW NO", [], true),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS yes"], true),                   # maindrv.mod L34: $IFI
        ("demo12_sensis", NO, [C24_SENSIS => "\$SETGLOBAL SENSIS YES"], true),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET STAGES YES"], true), # L34 comes after L33
        ("demo12_sensis", YES, [], false),
        ("demo12_sensis", "", [], false),
        ("demo12_sensis", "\$SET SOLVE_NOW No", [], false),                                # solve.mod L22: $IF, case-exact
        ("demo12_sensis", "\$SET SOLVE_NOW no", [], false),
        ("demo12_sensis", "\$SETLOCAL SOLVE_NOW NO", [], false),                           # not seen in maindrv.mod (G62)
        ("demo12_sensis", NO, [C24_SENSIS => "\$SETLOCAL SENSIS YES"], false),
        ("demo12_sensis", NO, [C24_SENSIS => "\$SET SENSIS YES\n\$SET SPINES YES"], false), # L35 comes after L34
        # STAGES and SPINES: GAMS compiles them with NO, so they are not refused here
        [("demo12_stc", now, [], false) for now in (NO, YES, "", "\$SET SOLVE_NOW No")]...,
        [("demo12_spines", now, [], false) for now in (NO, YES, "", "\$SET SOLVE_NOW No")]...,
        # a deterministic run
        ("demo12", NO, [], false),
        ("demo12", YES, [], false),
    ]
    for (case, now, subst, stops) in GAMS_STOPS
        m = c24_refusal(c24_run(case, now; subst=Pair{String,String}[subst...]))
        @test stops ? m !== nothing && startswith(m, C24_MSG) : m === nothing
    end
end

@testset "where solve.stc is not the file GAMS takes, or the NO is not the run's" begin
    # a stepped SENSIS run: GAMS stops at solve.stp L13 instead (maindrv.mod L111)
    @test c24_refusal(c24_run("demo12_sensis", NO * "\n\$SET TIMESTEP 20")) === nothing
    # MERGE YES keeps its own refusal alone (maindrv.mod L112)
    m = c24_refusal(c24_run("demo12_sensis", NO * "\n\$SET MERGE YES"))
    @test startswith(m, "maindrv.mod L83, L112-113 (MERGE YES") && !occursin("solve.stc", m)
    # compiled without run_model's copy, as m13_gate.jl --from-dd does with the harness's file: not refused
    @test c24_refusal(c24_run("demo12_sensis", NO); copy=false) === nothing
end

@testset "run_model: this message, before the stochastic extension's own refusal" begin
    e = try
        run_model(c24_run("demo12_sensis", NO); dd=C24_DIRS, out=mktempdir(), verbose=false)
    catch err
        err
    end
    @test e isa UnportedError && startswith(e.what, C24_MSG)
    # the other runs go on as before: today to the refusal of the stochastic extension
    # (`init_ext_vda_unported`); once it is translated, to a generated model
    for (case, now, why) in (("demo12_sensis", YES, "maindrv.mod L33-36 (SENSIS YES"), ("demo12_stc", NO, "init_ext.vda L133 (STAGES YES)"),
                             ("demo12_spines", NO, "maindrv.mod L33-36 (SPINES YES"))
        r = run_model(c24_run(case, now); dd=C24_DIRS, out=mktempdir(), solve=false, verbose=false)
        @test r.ok || (r.status == :not_translated && occursin(why, sprint(showerror, r.error)))
    end
end
