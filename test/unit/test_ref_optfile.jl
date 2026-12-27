# scripts/ref_optfile.jl: the solver option file a GAMS reference solve read, for TIMES.jl's own solve
# with the same solver (scripts/m13_gate.jl --solver cplex). Harness 0.3.11 (James, 21 Dec 2026): the
# reference may use an override option file; the manifest's record wins, the suite is read in
# make_reference.py's order (find_solver_opts) only for a reference without one. ref-q1 (James,
# 27 Dec 2026): a TIMES.jl-side file (reference/tjl-solver-opts) comes before both. No GAMS needed;
# TIMES.read_optfile (loaded by test/runtests.jl) reads option files as the gate does.

isdefined(@__MODULE__, :RefOptfile) || @eval module RefOptfile
    include(joinpath($(@__DIR__), "..", "..", "scripts", "ref_optfile.jl"))
end
import JSON, TOML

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

    @testset "a TIMES.jl-side file wins (ref-q1)" begin
        tj = mktempdir()
        mkpath(joinpath(tj, "toy", "reduce_off"))
        write(joinpath(tj, "toy", "reduce_off", "cplex.opt"),
              "* TIMES.jl side\n* Reason: scaling off, 1/1\nscaind -1\nthreads 7\nlpmethod 4\n")
        rec = ref(Dict("solve_cplex" => Dict("solver_options" => Dict("cplex.opt" => "scaind 0\nthreads 6\nlpmethod 4\niis 1\n"),
                       "solver_options_source" => Dict("cplex.opt" => Dict("override" => true, "path" => "{solver_opts}/toy/reduce_off/cplex.opt")))))
        # over the manifest's record
        r = RefOptfile.reference_optfile(rec, entry, "reduce_off", "CPLEX"; resolve, tjl_dir=tj)
        @test r.file == joinpath(tj, "toy", "reduce_off", "cplex.opt") && r.from == "tjl_override" && !r.override
        @test r.path == "reference/tjl-solver-opts/toy/reduce_off/cplex.opt" && r.reason == "scaling off, 1/1" && r.note == ""
        @test r.replaces.from == "manifest" && r.replaces.override && r.replaces.path == "{solver_opts}/toy/reduce_off/cplex.opt"
        @test read(r.replaces.file, String) == "scaind 0\nthreads 6\nlpmethod 4\niis 1\n"
        # over the suite (no record)
        d = ref(Dict("solve_cplex" => Dict("returncode" => 0)))
        r = RefOptfile.reference_optfile(d, entry, "reduce_off", "cplex"; resolve, tjl_dir=tj)
        @test r.from == "tjl_override" && r.replaces.from == "suite" && r.replaces.file == joinpath(over, "reduce_off", "cplex.opt")
        # over a reference that read no option file
        d = ref(Dict("solve_cplex" => Dict("solver_options" => Dict())))
        r = RefOptfile.reference_optfile(d, entry, "reduce_off", "cplex"; resolve, tjl_dir=tj)
        @test r.from == "tjl_override" && r.replaces === nothing
        # only for its model, variant and solver: elsewhere, unchanged
        r = RefOptfile.reference_optfile(rec, entry, "as_run", "cplex"; resolve, tjl_dir=tj)
        @test r.from == "manifest" && r.path == "{solver_opts}/toy/reduce_off/cplex.opt" && r.reason == "" && r.replaces === nothing
        @test RefOptfile.reference_optfile(rec, plain, "reduce_off", "cplex"; resolve, tjl_dir=tj).from == "manifest"
        @test RefOptfile.reference_optfile(rec, entry, "reduce_off", "highs"; resolve, tjl_dir=tj).path == "{src}/case/highs.opt"
        @test RefOptfile.reference_optfile(rec, Dict{String,Any}(), "reduce_off", "cplex"; tjl_dir=tj).from == "manifest"   # no name
        # absent: the answer is the reference's own, field for field
        empty = mktempdir()
        for (dd, e, v) in ((rec, entry, "reduce_off"), (d, entry, "as_run"), (ref(Dict("solve_cplex" => Dict("returncode" => 0))), entry, "reduce_off"))
            a = RefOptfile.reference_optfile(dd, e, v, "cplex"; resolve, tjl_dir=empty)
            b = RefOptfile.reference_own_optfile(dd, e, v, "cplex"; resolve)
            @test (a === nothing && b === nothing) ||
                  (a.from == b.from && a.path == b.path && a.override == b.override && a.note == b.note && a.replaces === nothing &&
                   (a.file === b.file || read(a.file, String) == read(b.file, String)))
        end
        # a file without its reason stops
        mkpath(joinpath(tj, "toy", "as_run"))
        write(joinpath(tj, "toy", "as_run", "cplex.opt"), "* no reason given\nscaind -1\n")
        @test_throws ErrorException RefOptfile.reference_optfile(rec, entry, "as_run", "cplex"; resolve, tjl_dir=tj)
        @test RefOptfile.tjl_optfile(nothing, "as_run", "cplex"; dir=tj) === nothing
    end

    @testset "what changed, and the gate's words on the file" begin
        @test RefOptfile.optfile_changes(["scaind" => "0", "threads" => "6", "iis" => "1", "lpmethod" => "4"],
                                         ["scaind" => "-1", "threads" => "7", "lpmethod" => "4", "aggind" => "3"]) ==
              ["scaind 0 -> -1", "aggind (none) -> 3", "iis 1 -> (none)"]
        @test RefOptfile.optfile_changes(["a" => "1", "a" => "2"], ["a" => "2"]) == String[]     # the last line counts
        given = ["scaind" => "-1", "lpmethod" => "4", "threads" => "12"]
        # the reference's own file: the gate's text before ref-q1, unchanged
        own = (file="/x/cplex.opt", override=true, path="{solver_opts}/toy/cplex.opt", from="manifest", note="", reason="", replaces=nothing)
        @test RefOptfile.optfile_text(own, given) ==
              "cplex.opt ({solver_opts}/toy/cplex.opt, the reference override, from the manifest) scaind -1, lpmethod 4, threads 12"
        @test RefOptfile.optfile_text((; own..., override=false, from="suite", note="root not known here, not looked in: {l}/x"), given) ==
              "cplex.opt ({solver_opts}/toy/cplex.opt, from the suite) scaind -1, lpmethod 4, threads 12 (root not known here, not looked in: {l}/x)"
        @test RefOptfile.optfile_text(nothing, given) == "no cplex.opt, CPLEX's defaults"
        @test RefOptfile.optfile_text((; own..., file=nothing, note="root not known here, not looked in: {l}/x"), given) ==
              "no cplex.opt, CPLEX's defaults (root not known here, not looked in: {l}/x)"
        # a TIMES.jl-side file: its path, the file it replaces, what changed, why
        a, b = mktempdir(), mktempdir()
        write(joinpath(a, "cplex.opt"), "scaind 0\nthreads 6\nlpmethod 4\n")
        write(joinpath(b, "cplex.opt"), "* Reason: r\nscaind -1\nTHREADS=7\nlpmethod 4\n")
        tjl = (file=joinpath(b, "cplex.opt"), override=false, path="reference/tjl-solver-opts/toy/reduce_off/cplex.opt",
               from="tjl_override", note="", reason="r", replaces=(; own..., file=joinpath(a, "cplex.opt")))
        @test RefOptfile.optfile_text(tjl, given; read=TIMES.read_optfile) ==
              "cplex.opt (reference/tjl-solver-opts/toy/reduce_off/cplex.opt, TIMES.jl's own option file (ref-q1), in place of " *
              "the reference's: {solver_opts}/toy/cplex.opt, the reference override, from the manifest; changed: scaind 0 -> -1; " *
              "why: r) scaind -1, lpmethod 4, threads 12"
        @test RefOptfile.optfile_text((; tjl..., replaces=nothing), given; read=TIMES.read_optfile) ==
              "cplex.opt (reference/tjl-solver-opts/toy/reduce_off/cplex.opt, TIMES.jl's own option file (ref-q1), in place of " *
              "the reference's: none (the reference solve read no option file); changed: scaind (none) -> -1, lpmethod (none) -> 4; " *
              "why: r) scaind -1, lpmethod 4, threads 12"
    end
end

@testset "the TIMES.jl-side option files in this repository (reference/tjl-solver-opts)" begin
    root = RefOptfile.TJL_SOLVER_OPTS
    readme = read(joinpath(root, "README.md"), String)
    files = [joinpath(d, f) for (d, _, fs) in walkdir(root) for f in fs if endswith(f, ".opt")]
    @test !isempty(files)
    for f in files
        model, variant, name = splitpath(relpath(f, root))[end-2:end]
        @test variant in ("reduce_off", "as_run") && name == lowercase(name)
        t = RefOptfile.tjl_optfile(model, variant, first(splitext(name)))                 # has its reason
        @test t.file == f && !isempty(t.reason)
        @test occursin(string("### `", model, "/", variant, "/", name, "`"), readme)       # and its evidence
    end
    # only models of the suite with redistribute = "public" (the README's rule; this folder is in the
    # public repository, as reference/solver_opts is for the reference overrides)
    suite = Dict(e["name"] => e for e in TOML.parsefile(joinpath(root, "..", "suite.toml"))["model"])
    for m in filter(d -> isdir(joinpath(root, d)), readdir(root))
        @test haskey(suite, m) && get(suite[m], "redistribute", "") == "public"
    end
    # TIMES-NZ-shift-v308 reduce_off (ref-q1): the reference override with scaind 0 -> -1, nothing else
    nz = joinpath(root, "TIMES-NZ-shift-v308", "reduce_off", "cplex.opt")
    over = joinpath(root, "..", "solver_opts", "TIMES-NZ-shift-v308", "reduce_off", "cplex.opt")
    @test RefOptfile.optfile_changes(TIMES.read_optfile(over), TIMES.read_optfile(nz)) == ["scaind 0 -> -1"]
    @test RefOptfile.optfile_changes(TIMES.read_optfile(over), TIMES.read_optfile(nz); skip=()) == ["scaind 0 -> -1"]
end
