# scripts/ref_optfile.jl: the solver option file a GAMS reference solve read, for TIMES.jl's own solve
# with the same solver (scripts/m13_gate.jl --solver cplex). Harness 0.3.11 (James, 21 Dec 2026): the
# reference may use an override option file; the manifest's record wins, the suite is read in
# make_reference.py's order (find_solver_opts) only for a reference without one. No GAMS needed.

isdefined(@__MODULE__, :RefOptfile) || @eval module RefOptfile
    include(joinpath($(@__DIR__), "..", "..", "scripts", "ref_optfile.jl"))
end
import JSON

@testset "the option file of the reference solve" begin
    t = mktempdir()
    src = joinpath(t, "src", "case"); over = joinpath(t, "opts", "toy")
    mkpath(src); mkpath(joinpath(over, "reduce_off"))
    write(joinpath(src, "cplex.opt"), "threads -1\nlpmethod 6\n")
    write(joinpath(src, "highs.opt"), "threads -1\n")
    write(joinpath(over, "cplex.opt"), "* override\nthreads 0\nlpmethod 4\n")
    write(joinpath(over, "reduce_off", "cplex.opt"), "* override, reduce_off\nthreads 0\n")
    roots = Dict("src" => joinpath(t, "src"), "solver_opts" => joinpath(t, "opts"))
    resolve(p) = (m = match(r"^\{(\w+)\}(.*)$", p); normpath(roots[m[1]] * m[2]))
    entry = Dict("name" => "toy", "solver_opt_dir" => "{src}/case", "solver_opt_override_dir" => "{solver_opts}/toy")
    plain = Dict("name" => "plain", "solver_opt_dir" => "{src}/case")

    @testset "the suite, in find_solver_opts's order" begin
        s = RefOptfile.suite_optfile(entry, "as_run", "CPLEX", resolve)
        @test s.file == joinpath(over, "cplex.opt") && s.override && s.path == "{solver_opts}/toy/cplex.opt"
        s = RefOptfile.suite_optfile(entry, "reduce_off", "CPLEX", resolve)
        @test s.file == joinpath(over, "reduce_off", "cplex.opt") && s.path == "{solver_opts}/toy/reduce_off/cplex.opt"
        s = RefOptfile.suite_optfile(entry, "as_run", "HIGHS", resolve)            # no override for HiGHS
        @test s.file == joinpath(src, "highs.opt") && !s.override && s.path == "{src}/case/highs.opt"
        @test RefOptfile.suite_optfile(plain, "as_run", "CPLEX", resolve).file == joinpath(src, "cplex.opt")
        @test RefOptfile.suite_optfile(plain, "as_run", "XPRESS", resolve) === nothing
    end

    ref(runs) = (d = mktempdir(); write(joinpath(d, "manifest.json"), JSON.json(Dict("runs" => runs))); d)

    @testset "the manifest's record wins" begin
        d = ref(Dict("solve_cplex" => Dict("solver_options" => Dict("cplex.opt" => "* as recorded\nthreads 6\n"),
                     "solver_options_source" => Dict("cplex.opt" => Dict("override" => true, "path" => "{solver_opts}/toy/cplex.opt")))))
        r = RefOptfile.reference_optfile(d, plain, "as_run", "cplex"; resolve)
        @test read(r.file, String) == "* as recorded\nthreads 6\n"
        @test r.override && r.path == "{solver_opts}/toy/cplex.opt" && r.from == "manifest"
        # an older record (before 0.3.11): the text, no source
        d = ref(Dict("solve_cplex" => Dict("solver_options" => Dict("cplex.opt" => "lpmethod 4\n"))))
        r = RefOptfile.reference_optfile(d, entry, "as_run", "cplex")
        @test read(r.file, String) == "lpmethod 4\n" && !r.override && r.path == "cplex.opt" && r.from == "manifest"
        # the reference solve read no option file: none, whatever the suite says today
        d = ref(Dict("solve_cplex" => Dict("solver_options" => Dict())))
        @test RefOptfile.reference_optfile(d, entry, "as_run", "cplex"; resolve) === nothing
    end

    @testset "no record: the suite" begin
        d = ref(Dict("solve_cplex" => Dict("returncode" => 0)))
        r = RefOptfile.reference_optfile(d, entry, "reduce_off", "cplex"; resolve)
        @test r.file == joinpath(over, "reduce_off", "cplex.opt") && r.override && r.from == "suite"
        @test RefOptfile.reference_optfile(mktempdir(), entry, "as_run", "cplex"; resolve).file == joinpath(over, "cplex.opt")
        @test RefOptfile.reference_optfile(d, entry, "as_run", "cplex") === nothing      # no sources to look in
    end

    @testset "a root the resolver does not know: not looked in, and said" begin
        # as scripts/m14_models.jl's resolve_root: error() on a root it does not know
        strict(p) = (m = match(r"^\{(\w+)\}(.*)$", p); haskey(roots, m[1]) ? normpath(roots[m[1]] * m[2]) : error("unknown root {$(m[1])}"))
        local_over = Dict("name" => "loc", "solver_opt_dir" => "{src}/case", "solver_opt_override_dir" => "{local_opts}/loc")
        d = ref(Dict("solve_cplex" => Dict("returncode" => 0)))                     # no record: the suite
        r = RefOptfile.reference_optfile(d, local_over, "as_run", "cplex"; resolve=strict)
        @test r.file == joinpath(src, "cplex.opt") && !r.override && r.from == "suite"
        @test r.note == "root not known here, not looked in: {local_opts}/loc"
        # no other file: file = nothing, with the note
        only_local = Dict("name" => "loc", "solver_opt_override_dir" => "{local_opts}/loc")
        r = RefOptfile.reference_optfile(d, only_local, "as_run", "cplex"; resolve=strict)
        @test r.file === nothing && r.note == "root not known here, not looked in: {local_opts}/loc"
        # a known root found nothing: no note, nothing
        @test RefOptfile.reference_optfile(d, Dict("name" => "x", "solver_opt_dir" => "{src}/nothing"), "as_run", "cplex";
                                           resolve=strict) === nothing
        # the manifest's record needs no resolver: no note
        d = ref(Dict("solve_cplex" => Dict("solver_options" => Dict("cplex.opt" => "lpmethod 4\n"))))
        @test RefOptfile.reference_optfile(d, local_over, "as_run", "cplex"; resolve=strict).note == ""
        # any other error still stops
        @test_throws ArgumentError RefOptfile.suite_optfile(local_over, "as_run", "cplex", p -> throw(ArgumentError("x")))
    end
end
