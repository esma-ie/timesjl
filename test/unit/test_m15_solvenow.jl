# M1.5 change 10 (31 Dec 2026; #223 d1): the run option SOLVE_NOW NO (src/run.jl).
# GAMS: maindrv.mod L114 (`$IF %SOLVE_NOW% == NO $GOTO SKIPTOEND`), solve.mod L22
# (`$IF '%SOLVE_NOW%'==NO $GOTO NO_SOLVE`), initsys.mod L178 (`$ SET SOLVE_NOW YES`), v4.9.8.
#
# No GAMS run is behind this file: it shows what TIMES.jl does, on TIMES_Demo demo12 (CC BY 4.0).
# 1. `run_solve_now`: the run's own SOLVE_NOW as maindrv.mod would see it, for each form a run can
#    set it in (compiled up to `$BATINCLUDE maindrv.mod`, no model); empty when the run sets none.
# 2. `run_model` on the crafted case demo12_solvenow (demo12.run with SOLVE_NOW NO): no solve, no
#    solution, the model of plain demo12 (fixture demo12_red: demo12.run as run, REDUCE YES).
# 3. `SOLVE_NOW No` is not NO for GAMS's case-exact `$IF`: the run is solved.
using Test, TOML, JSON
import JuMP
using TIMES: times_demo_dir, compile_run, run_solve_now, solve_now_copy, SOLVE_NOW_INC

let demo = times_demo_dir(), base = read(joinpath(demo, "demo12.run"), String),
    crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_solvenow", "demo12_solvenow.run"),
    fx = only(filter(f -> f["prefix"] == "demo12_red",
                     TOML.parsefile(joinpath(@__DIR__, "..", "fixtures", "public_fixtures.toml"))["fixture"])),
    objz = JSON.parsefile(joinpath(@__DIR__, "..", "fixtures", "demo12_off_solution.json"))["levels_CPLEX"]["OBJZ"]

    own = r"^\$   SET SOLVE_NOW             YES"m            # demo12.run L22 (the file has CRLF line ends)
    @test length(collect(eachmatch(own, base))) == 1
    with(line) = replace(base, own => line)
    # the crafted case is demo12.run with that one line changed, under a three-line header
    @test split(read(crafted, String), '\n')[4:end] == split(replace(with("\$   SET SOLVE_NOW             NO"), "\r" => ""), '\n')

    # 1. the value maindrv.mod would see, compiled up to `$BATINCLUDE maindrv.mod`
    function seen(text; dd=nothing)
        d = mktempdir()
        run = joinpath(d, "demo12.run")
        write(run, text)
        dd === nothing || write(joinpath(d, "tjl_extra.dd"), dd)
        out = joinpath(d, "out")
        run2 = solve_now_copy(run, out)
        @test read(run, String) == text                         # the run file itself is untouched
        @test isfile(joinpath(out, SOLVE_NOW_INC))
        g = compile_run(run2; dirs=[d, demo], full=false, globals=Dict("RUN_NAME" => "demo12"))
        return run_solve_now(g)
    end
    extra(text) = replace(text, "\$BATINCLUDE base.dd" => "\$BATINCLUDE tjl_extra.dd\n\$BATINCLUDE base.dd")
    @test seen(base) == "YES"
    @test seen(with("\$   SET SOLVE_NOW             NO")) == "NO"
    @test seen(with("")) == ""                                  # not set: initsys.mod L178 is gone with its file
    @test seen(with("\$   SET SOLVE_NOW             No")) == "No"   # `$IF`, case-exact: not NO
    @test seen(with("\$   SET SOLVE_NOW             no")) == "no"
    @test seen(with("\$SETGLOBAL SOLVE_NOW NO")) == "NO"
    @test seen(with("\$SETLOCAL SOLVE_NOW NO")) == ""           # a local of the run file: maindrv.mod does not see it (G62)
    @test seen(with("\$SET SOLVE_NOW YES\n\$SETLOCAL SOLVE_NOW NO")) == "YES"
    @test seen(with("\$SETGLOBAL SOLVE_NOW NO\n\$SET SOLVE_NOW YES")) == "YES"   # the scoped value hides the global (G62)
    @test seen(with("\$SET SOLVE_NOW NO\n\$SETGLOBAL SOLVE_NOW YES")) == "NO"
    @test seen(with("\$IF SET TJL_NO_SUCH_NAME \$SET SOLVE_NOW NO")) == ""         # behind a false $IF: never made
    @test seen(with("\$IF NOT SET TJL_NO_SUCH_NAME \$SET SOLVE_NOW NO")) == "NO"
    @test seen(extra(with("")); dd="\$SET SOLVE_NOW NO\n") == ""             # a $SET in a DD file ends with that file
    @test seen(extra(with("")); dd="\$SETGLOBAL SOLVE_NOW NO\n") == "NO"
    @test seen(extra(base); dd="\$SETGLOBAL SOLVE_NOW NO\n") == "YES"        # demo12.run's own $SET YES hides it
    # the DD reader takes the quotes off a quoted value, as GAMS's `$SET` does by reading: solve.stp L16
    # (`$SET TIMESTEP '999'`) with L43 (`YR_VL = %TIMESTEP%;`), maindrv.mod L36 (`$SET SENSIS 'NO'`) and
    # L39 (`$SET R_T 'R,T'`). Not run in GAMS for this name (U31)
    @test seen(with("\$SET SOLVE_NOW 'NO'")) == "NO"
    # a TJL_RUN_SOLVE_NOW of the run's own is not followed: the included file sets the name empty first
    @test seen(replace(base, "\$SET BOTIME 1960" => "\$SETGLOBAL TJL_RUN_SOLVE_NOW NO\n\$SET BOTIME 1960")) == "YES"
    @test seen(replace(with(""), "\$SET BOTIME 1960" => "\$SETGLOBAL TJL_RUN_SOLVE_NOW NO\n\$SET BOTIME 1960")) == ""
    @test seen(with("\$SET SOLVE_NOW ''")) == ""                # set, and empty: not NO

    # 2. the crafted case: generated, not solved, although solve=true
    out = mktempdir()
    r = run_model(crafted; dd=[demo], out=out, verbose=false)
    @test r.ok && r.status == :generated
    @test r.objective === nothing && r.termination_status === nothing && r.steps === nothing
    @test JuMP.num_constraints(r.model.model; count_variable_in_set_constraints=false) == fx["rows"]
    @test JuMP.num_variables(r.model.model) == fx["cols"]
    @test JuMP.termination_status(r.model.model) == JuMP.OPTIMIZE_NOT_CALLED
    @test isfile(joinpath(out, "QA_CHECK.LOG"))                 # pp_qack.mod (maindrv.mod L97) is before L114
    @test !isdir(joinpath(out, "solution"))
    @test !isdir(joinpath(out, "com_bprice"))                   # wrtbprice.mod (L121-122) is inside the skip
    @test !occursin("SOLVE_NOW             YES", read(joinpath(out, "demo12_solvenow.run"), String))
    # the same run without NO, not solved by the keyword: the same model and the same QA log
    out0 = mktempdir()
    r0 = run_model(joinpath(demo, "demo12.run"); out=out0, solve=false, verbose=false)
    @test r0.ok && r0.status == :generated
    @test read(joinpath(out0, "QA_CHECK.LOG"), String) == read(joinpath(out, "QA_CHECK.LOG"), String)
    name(m) = sort!([JuMP.name(c) for (F, S) in JuMP.list_of_constraint_types(m) if F != JuMP.VariableRef
                     for c in JuMP.all_constraints(m, F, S)])
    @test name(r.model.model) == name(r0.model.model)
    @test JuMP.name.(JuMP.all_variables(r.model.model)) == JuMP.name.(JuMP.all_variables(r0.model.model))

    # 3. `No` is not NO: solved, to demo12's optimum (GAMS/CPLEX's OBJZ, as test_run_model.jl)
    d = mktempdir()
    write(joinpath(d, "demo12.run"), with("\$   SET SOLVE_NOW             No"))
    out2 = joinpath(d, "out")
    r2 = run_model(joinpath(d, "demo12.run"); dd=[demo], out=out2, verbose=false)
    @test r2.ok && r2.status == :solved
    @test isapprox(r2.objective, objz; rtol=1e-6)
    @test isdir(joinpath(out2, "solution"))

    # a stepped run with SOLVE_NOW NO: no step is solved (solve.stp L294 reaches solve.mod L22 in every step)
    d3 = mktempdir()
    write(joinpath(d3, "demo12.run"),
          replace(with("\$   SET SOLVE_NOW             NO"), "\$   SET OBJ                   MOD" => "\$   SET OBJ                   MOD\n\$   SET TIMESTEP              20"))
    r3 = run_model(joinpath(d3, "demo12.run"); dd=[demo], verbose=false)
    @test r3.ok && r3.status == :stepped && r3.steps === nothing && r3.objective === nothing
    @test !isdir(joinpath(r3.out, "steps"))
end
