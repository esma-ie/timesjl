# The exit code of the scripts that compare with GAMS (scripts/gate_exit.jl, 1 Jan 2027): until 31 Dec 2026
# scripts/m13_gate.jl ended with 0 also after a FAIL line. No GAMS reference needed: the rule, the last line, the
# code a process ends with, the runs of a command line, and the gate on the demo12 fixtures with a part left out.

import TOML, JSON
include(joinpath(@__DIR__, "..", "..", "scripts", "gate_exit.jl"))

gate_code(; kw...) = gate_exit_code(GateTally(; kw...))
@test gate_code(passed=3) == 0
@test gate_code(passed=3, skipped=["M/as_run"]) == 0                       # a model with one variant only
@test gate_code(passed=3, failed=1) == 1
@test gate_code(passed=3, faults=1) == 1 && gate_code(passed=3, errors=1) == 1
@test gate_code(refused=1) == 4 && gate_code(passed=3, refused=1) == 4
@test gate_code(passed=3, failed=1, refused=1, unmade=["M/reduce_off matrix"]) == 1       # a failure wins
@test gate_code(passed=3, refused=1, unmade=["M/reduce_off matrix"]) == 4
@test gate_code() == 5 && gate_code(skipped=["M/reduce_off", "M/as_run"]) == 5  # nothing compared: a mistyped name
@test gate_code(passed=3, unmade=["M/reduce_off objective"]) == 5
@test gate_code(passed=3, absent=["M/reduce_off coef"]) == 0 && gate_code(absent=["M/reduce_off coef"]) == 5
@test isempty(intersect((GATE_FAILED, GATE_REFUSED, GATE_NOT_COMPARED), (0, 2, 3)))   # 2, 3: reference/python/pool_run.py's own

t = GateTally()
@test verdict!(t, true) && !verdict!(t, false)
@test (t.passed, t.failed, not_passed(t)) == (1, 1, 1)
# each class is a reason for a run not to pass, and is counted once; what the reference lacks is none: with it, a
# run that says no without a reason would end with 0 (scripts/m13_gate.jl, the fallback of its main block)
for kw in ((; failed=1), (; refused=1), (; faults=1), (; errors=1), (; skipped=["M/a"]), (; unmade=["M/a steps"]))
    @test not_passed(GateTally(; passed=2, kw...)) == 1
end
@test not_passed(GateTally(passed=2, absent=["M/a coef"])) == 0

# the last line: what the log readers count is not in it, whatever happened
for t in (GateTally(passed=2), GateTally(), GateTally(passed=1, failed=1, refused=1, faults=1, errors=1, skipped=["M/a"], unmade=["M/b matrix"], absent=["M/c coef"]))
    line = gate_exit_line("m13_gate.jl", t)
    @test startswith(line, "m13_gate.jl: exit code $(gate_exit_code(t)) (")
    @test !occursin(r"PASS|FAIL|ERROR|CHECK|REFUSED|not translated|no reference|no checkpoint dump|^== ", line)
end
@test gate_exit_line("g", GateTally(passed=2, skipped=["M/as_run"])) ==
      "g: exit code 0 (every comparison made passed): 2 comparisons passed, 0 failed, 0 refused; 1 skipped: M/as_run"
@test gate_exit_line("g", GateTally(passed=2, absent=["M/a coef", "M/a presolve"])) ==      # named, all of them
      "g: exit code 0 (every comparison made passed): 2 comparisons passed, 0 failed, 0 refused; 2 not compared (absent in the reference): M/a coef, M/a presolve"
# reference/python/sched.py reads the line (EXIT_LINE): the same two lines are in reference/python/test_sched.py
@test gate_exit_line("g.jl", GateTally(passed=2, failed=1)) == "g.jl: exit code 1 (a comparison failed): 2 comparisons passed, 1 failed, 0 refused"
@test gate_exit_line("g.jl", GateTally(passed=2, failed=1); job="j1") == "g.jl: exit code 1 (a comparison failed): 2 comparisons passed, 1 failed, 0 refused [job j1]"
@test gate_exit_line("g.jl", GateTally(passed=2, failed=1, errors=1)) ==
      "g.jl: exit code 1 (a comparison failed; the script ended in an error): 2 comparisons passed, 1 failed, 0 refused, 1 error"
@test endswith(gate_exit_line("g", GateTally(skipped=string.(1:12))), "12 skipped: 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, ...")

# the code of a process, by what its body did
function gate_process(body)
    file = joinpath(@__DIR__, "..", "..", "scripts", "gate_exit.jl")
    out, err = IOBuffer(), IOBuffer()
    p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --startup-file=no --color=no -e "include(ARGS[1]); gate_exit(t -> ($body), \"g\")" $file`);
                     stdout=out, stderr=err))
    return p.exitcode, String(take!(out)), String(take!(err))
end
for (body, want) in (("verdict!(t, true)", 0), ("verdict!(t, false)", 1), ("t.refused += 1", 4), ("nothing", 5))
    c, out, _ = gate_process(body)
    @test c == want && startswith(last(split(chomp(out), '\n')), "g: exit code $want (")
end
c, out, err = gate_process("(verdict!(t, true); error(\"boom\"))")
@test c == 1 && occursin("g: exit code 1 (the script ended in an error)", out) && occursin("ERROR: boom", err)
withenv("TIMESJL_JOB_ID" => "j7") do                      # under tq the line names the job, broken off or not
    @test endswith(chomp(gate_process("verdict!(t, true)")[2]), " [job j7]")
    @test endswith(chomp(gate_process("error(\"boom\")")[2]), " [job j7]")
end

# the runs of a command line: each model with each variant. `said` is what the made-up check does for a run
function runs_of(said, models, variants=("a", "b"); named=true)
    t, seen = GateTally(), String[]
    redirect_stdout(devnull) do
        gate_runs(t, models, variants; named, after=(m, v) -> push!(seen, "$m/$v")) do m, v
            what = get(said, "$m/$v", :skip)
            what === :refuse && throw(TIMES.UnportedError("a made-up feature"))
            what === :skip ? push!(t.skipped, "$m/$v") : verdict!(t, what === :pass)
        end
    end
    return t, seen
end
t, _ = runs_of(Dict("M/a" => :pass), ["M", "typo"])                       # a mistyped name beside a model that passes
@test gate_exit_code(t) == 5 && t.unmade == ["typo (no run of it compared)"]
t, _ = runs_of(Dict("M/a" => :pass), ["M", "typo"]; named=false)          # a folder of models read whole: a skip
@test gate_exit_code(t) == 0 && length(t.skipped) == 3
t, _ = runs_of(Dict("M/b" => :pass), ["M"])                               # one variant missing: a skip
@test gate_exit_code(t) == 0 && t.skipped == ["M/a"]
t, seen = runs_of(Dict("M/a" => :refuse, "M/b" => :pass, "N/a" => :refuse), ["M", "N"])     # a refusal: counted, and the next run follows
@test gate_exit_code(t) == 4 && (t.refused, t.passed) == (2, 1) && isempty(t.unmade) && seen == ["M/a", "M/b", "N/a", "N/b"]
@test_throws ErrorException gate_runs((m, v) -> error("boom"), GateTally(), ["M"], ("a",); named=true)    # any other error goes on

# the command line: what begins with '-' and is no option is not a model name
@test named_models(["ref"]) == [] && named_models(["ref", "--root", "a=b", "M", "--root", "c=d=e", "N"]) == ["M", "N"]
for args in (["ref", "M", "--slove"], ["ref", "-M"], ["--slove", "ref", "M"], ["ref", "--root"], ["ref", "--root", "M"], String[])
    @test_throws ErrorException named_models(args)
end
args = ["ref", "--solver", "cplex", "M"]
@test take_option!(args, "--solver") == "cplex" && args == ["ref", "M"] && take_option!(args, "--solver") === nothing
@test_throws ErrorException take_option!(["ref", "--from-dd", "--slove"], "--from-dd")
@test_throws ErrorException take_option!(["ref", "--from-dd"], "--from-dd")

# the scripts themselves, each in a module of its own (included, they run nothing)
script(name) = joinpath(@__DIR__, "..", "..", "scripts", name)
for (mod, file) in ((:GateScript, "m13_gate.jl"), (:CrossScript, "m13_cross_eval.jl"), (:ReplayScript, "m13_replay.jl"))
    isdefined(@__MODULE__, mod) || @eval module $mod
        include($(script(file)))
    end
end
quiet(f) = redirect_stdout(f, devnull)
refuse_first(first) = (model, variant, tally) -> variant == first ? throw(TIMES.UnportedError("a made-up feature")) : tally.passed += 1

@testset "m13_cross_eval.jl and m13_replay.jl: a refusal is counted and the next variant follows" begin
    t = CrossScript.GateTally()
    quiet(() -> CrossScript.cross_runs(["M", "a", "b"], t; check=refuse_first("a")))
    @test (t.refused, t.passed, CrossScript.gate_exit_code(t)) == (1, 1, 4)
    t = CrossScript.GateTally()
    quiet(() -> CrossScript.cross_runs(["no such model", "reduce_off"], t))
    @test CrossScript.gate_exit_code(t) == 5 && length(t.unmade) == 1 && startswith(t.unmade[1], "no such model/reduce_off (manifest.json, ")
    @test_throws ErrorException CrossScript.cross_runs(["M", "--as_run"], t)
    t = ReplayScript.GateTally()
    check = refuse_first("reduce_off")
    quiet(() -> ReplayScript.replay13_runs(["ref", "M"], t; replay=(ref, m; roots, variant, tally) -> check(m, variant, tally)))
    @test (t.refused, t.passed, ReplayScript.gate_exit_code(t)) == (1, 1, 4)
    @test_throws ErrorException ReplayScript.replay13_runs(["ref", "M", "--slove"], t)
end

# what a script prints, and a dump (of links) without the sets and parameters that `drop` names
function printed(f)
    file = tempname()
    r = open(io -> redirect_stdout(f, io), file, "w")
    return r, read(file, String)
end
function cut_dump(from, to, drop)
    mkpath(to)
    foreach(f -> f == "manifest.json" || symlink(joinpath(abspath(from), f), joinpath(to, f)), readdir(from))
    m = JSON.parsefile(joinpath(from, "manifest.json"))
    filter!(s -> !(s["kind"] in ("set", "parameter") && drop(s["name"])), m["symbols"])
    write(joinpath(to, "manifest.json"), JSON.json(m))
    return to
end

# the gate on a reference made of links to the demo12 fixtures; `timestep`: the same dumps read as a stepped run
# (GAMS's own state differs then, so only what was not made is looked at)
@testset "m13_gate.jl: what the reference lacks is named, and the steps of a stepped run are asked for" begin
    said = Ref("")                                                                # what the last run printed
    function gate(parts; qa=true, lst=true, timestep=false, kw...)
        mktempdir() do ref
            dir = joinpath(ref, "M", "reduce_off")
            mkpath(joinpath(dir, "raw"))
            write(joinpath(dir, "manifest.json"), "{}")
            write(joinpath(dir, "raw", "tjl_convert.run"), RUN * (timestep ? "\$SET TIMESTEP 20\n" : ""))
            lst && write(joinpath(dir, "raw", "tjl_presolve.lst"), "")
            qa && cp(joinpath(FIXTURES, "demo12_off_qa_check.log"), joinpath(dir, "raw", "tjl_presolve_qa_check.log"))
            for (name, from) in parts
                symlink(isabspath(from) ? from : joinpath(abspath(FIXTURES), "demo12_off_" * from), joinpath(dir, name))
            end
            t = GateScript.GateTally()
            _, said[] = printed(() -> GateScript.gate13(ref, "M"; tally=t, kw...))
            return t
        end
    end
    fx = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))
    RUN = join("\$SET $k $v\n" for (k, v) in fx["switches"])
    all_ = [n => n for n in ("input", "init", "prep", "prelv", "ppm", "coef", "presolve")]
    but(names...) = filter(p -> !(p[1] in names), all_)
    code(t) = GateScript.gate_exit_code(t)

    t = gate(all_)
    @test code(t) == 0 && t.passed == 8 && isempty(t.absent)
    t = gate(but("coef"))
    @test code(t) == 0 && t.absent == ["M/reduce_off coef", "M/reduce_off presolve", "M/reduce_off QA log at presolve"]
    t = gate(but("presolve"))
    @test code(t) == 0 && t.absent == ["M/reduce_off presolve", "M/reduce_off QA log at presolve"]
    t = gate(all_; qa=false)
    @test code(t) == 0 && t.passed == 6 && t.absent == ["M/reduce_off QA log at ppm", "M/reduce_off QA log at presolve"]
    t = gate(all_; lst=false)
    @test code(t) == 0 && t.absent == ["M/reduce_off count of compile warnings (no listing of the pre-solve run: taken as 0)"]
    t = gate(but("presolve"); solve=true)
    @test code(t) == 5 && t.unmade == ["M/reduce_off model"]
    # a stepped run without its steps, or without the equ checkpoint they start from
    t = gate([all_; "equ" => "presolve"]; timestep=true)
    @test t.unmade == ["M/reduce_off steps (no steps folder)"]
    t = gate([all_; "steps" => "presolve"]; timestep=true)
    @test t.unmade == ["M/reduce_off steps (no equ dump)"] && t.absent == ["M/reduce_off equ"]
    t = gate([but("presolve"); "equ" => "presolve"; "steps" => "presolve"]; timestep=true)
    @test t.unmade == ["M/reduce_off steps (no presolve dump)"]

    # a dump that lacks symbols GAMS had declared: named. The reports' symbols, which only the dumps of the solve run
    # (ppm, coef) declare, are counted in the line of the checkpoint. A dump without any symbol: no verdict in its line
    cut(name, drop) = [but(name); name => cut_dump(joinpath(FIXTURES, "demo12_off_" * name), mktempdir(), drop)]
    gate(all_)
    @test occursin(r"input -> presolve: PASS \(\d+ symbols, 126 of the start dump are not in this one, ", said[])
    @test count("of the start dump", said[]) == 1
    t = gate(cut("presolve", in(("COEF_CPT", "G_YRFR"))))
    @test code(t) == 0 && t.passed == 8 && t.absent == ["M/reduce_off presolve: 2 symbols not in its dump (COEF_CPT, G_YRFR)"]
    t = gate(cut("coef", ==("COEF_CPT")))
    @test code(t) == 0 && t.absent == ["M/reduce_off coef: 1 symbol not in its dump (COEF_CPT)"]
    t = gate(cut("presolve", n -> true))
    @test code(t) == 0 && t.passed == 7 && t.absent == ["M/reduce_off presolve (its dump holds none of the symbols)"]
    @test occursin(r"^== M/reduce_off input -> presolve: no symbol compared \(0 symbols, .* coef -> presolve in [\d.]+ s\)$"m, said[])
    @test occursin(r"M1\.3 chain PASS to presolve \(TIMES\.jl [\d.]+ s; no symbol compared at presolve\)", said[])
    @test !occursin(r"PASS \(0 symbols|FAIL", said[])
end

# the steps of a stepped run, on the demo12_step fixtures. Their step dumps hold only what differs from the equ dump and
# the variables solve.stp reads, so not every check can pass here: what is looked at is which ones are named as not made
@testset "m13_gate.jl: a stepped run names each check its reference holds nothing for" begin
    fixture(name) = joinpath(FIXTURES, "demo12_step_" * name)
    vx = only(filter(v -> v["prefix"] == "demo12_step", TOML.parsefile(joinpath(FIXTURES, "variant_fixtures.toml"))["variant"]))
    solves = [JSON.parsefile(joinpath(fixture("step$k"), "manifest.json"))["tjl_step_solve"] for k in 1:3]
    function steps(; highs=true, codes=(1, 2, 3), none=())
        mktempdir() do dir
            for k in 1:3
                d = mkpath(joinpath(dir, "steps", string(k)))
                cut_dump(fixture("step$k"), joinpath(d, "final"), n -> k in none)
                symlink(abspath(fixture("step$(k)_matrix/matrix")), joinpath(d, "matrix"))
                symlink(abspath(fixture("step$(k)_matrix/dictmap")), joinpath(d, "matrix_dictmap"))
            end
            gsteps = [filter(p -> k in codes || !(p[1] in ("model_status", "solver_status")), solves[k]) for k in 1:3]
            runs = Dict{String,Any}("solve_cplex" => Dict("steps" => gsteps))
            highs && (runs["solve_highs"] = Dict("solveinfo" => Dict("objval" => solves[3]["objective"])))
            write(joinpath(dir, "manifest.json"), JSON.json(Dict("runs" => runs)))
            snap = GateScript.TimesModel(fixture("equ"); switches=Dict{String,String}(vx["switches"]))
            t = GateScript.GateTally()
            # HiGHS fixes its thread count at the first solve of a process, and the gate sets `threads`: start it
            # anew for these solves, and again for the tests that come after
            GateScript.HiGHS.Highs_resetGlobalScheduler(1)
            _, text = withenv("TIMESJL_THREADS" => "2") do
                printed(() -> GateScript.stepped_check(snap, dir, "M", "reduce_off"; tally=t))
            end
            GateScript.HiGHS.Highs_resetGlobalScheduler(1)
            return t, text
        end
    end
    lacking(t) = filter(a -> !occursin("not in its dump (", a), t.absent)        # the fixtures' own gaps left out
    t, text = steps()
    @test isempty(lacking(t)) && length(t.absent) == 3                           # each step's dump holds a part of the symbols
    @test occursin("(3 steps, GAMS 3; last objective vs GAMS/HiGHS PASS (", text)
    t, text = steps(; highs=false, codes=(1, 3), none=(1,))
    @test lacking(t) == ["M/reduce_off last objective of the steps against GAMS/HiGHS",
                         "M/reduce_off step 1 (its dump holds none of the symbols)", "M/reduce_off GAMS's status codes of step 2"]
    @test occursin("(3 steps, GAMS 3; no GAMS/HiGHS objective to compare the last one with)", text)
    @test occursin("layer 1 not compared (no symbol)", text) && !occursin("PASS (0 symbols", text)
end
