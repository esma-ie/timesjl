# The exit code of the scripts that compare TIMES.jl with GAMS (1 Jan 2027): scripts/m13_gate.jl,
# m13_probe.jl, m12_probe.jl, m13_replay.jl and m13_cross_eval.jl. Until 31 Dec 2026 they ended with
# code 0 also after a FAIL line, so a caller that reads only the code took a failure for a pass.
#
# A script counts each comparison where it is made (`verdict!`), not by reading its own text, and
# ends with `gate_exit(name, tally)`: one last line with the counts, and the code:
#
#   0  every comparison made passed, and nothing of the rows below applies. A comparison the reference
#      holds nothing for (a dump, the symbols of one, a QA log, GAMS/HiGHS's objective of a stepped run)
#      does not change the code; the last line names it ("not compared")
#   1  a comparison failed, a reference step is unusable (a CHECK line), or the script ended in an
#      error (Julia's own code for an uncaught error is 1 too)
#   4  nothing failed, but TIMES.jl refuses a run (UnportedError, "not translated"), so some or all of
#      its comparisons were not made; the script goes on with the next run
#   5  nothing failed and nothing was refused, but something asked for was not compared:
#      - nothing at all was compared, or no run of a model named on the command line;
#      - the steps of a stepped run (scripts/m13_gate.jl, with or without options);
#      - the matrix with --from-dd or --solve, the objective with --solve, a variant named for
#        scripts/m13_cross_eval.jl.
#
# The smallest of the rows 1, 4, 5 that applies wins. 2 and 3 are left out on purpose:
# reference/python/pool_run.py, which starts these scripts and passes their code on, uses both for
# itself (wrong arguments; no room in the pool).
#
# A run without a reference or without checkpoint dumps is skipped by design (a model with one variant
# only; a folder of models read whole): beside another run of the same model, or when the model was not
# named, it does not change the code, and the last line names it. An argument that begins with '-' and is
# no option of the script is an error, not a model name (`named_models`).
#
# What the counts count: a stepped run counts each of its steps, and then the run as a whole, so one step
# that fails shows as two failures. A step of a probe that compares no symbol is not counted.
#
# The last line does not start with "== " and does not hold the words the log readers count (PASS,
# FAIL, "not translated"): reference/python/sched.py, scripts/run_timing.jl and others read those.
# sched.py reads the line itself too (`EXIT_LINE`): a job without it did not come to its own end. Under `tq`
# the line ends with the job's id, so that it is not taken for another job's where two jobs write to one log. Only
# this line is told apart so, not the step times and FAIL lines above it: give each job a log of its own (`tq` does,
# unless the job names one, `--log`; each gate and probe job of the full check has its own).

const GATE_FAILED, GATE_REFUSED, GATE_NOT_COMPARED = 1, 4, 5

"What a script compared, counted as it goes. `skipped`, `unmade` and `absent` hold what the last line names."
Base.@kwdef mutable struct GateTally
    passed::Int = 0                      # comparisons that passed
    failed::Int = 0                      # comparisons that failed
    refused::Int = 0                     # refusals: a run, or a segment of it, that TIMES.jl does not translate
    faults::Int = 0                      # stepped runs stopped at a reference step GAMS did not solve to optimality
    errors::Int = 0                      # the script ended in an error
    skipped::Vector{String} = String[]   # runs without a reference or its checkpoint dumps
    unmade::Vector{String} = String[]    # asked for, and not compared: code 5
    absent::Vector{String} = String[]    # comparisons the reference holds nothing for: named, no change of the code
end

"Count one comparison; returns `ok`."
verdict!(t::GateTally, ok::Bool) = (ok ? (t.passed += 1) : (t.failed += 1); ok)

"Everything counted that is not a comparison that passed, less `absent`, which is no reason for a run not to pass."
not_passed(t::GateTally) = t.failed + t.refused + t.faults + t.errors + length(t.skipped) + length(t.unmade)

"The exit code of a script that counted `t` (the table at the head of scripts/gate_exit.jl)."
function gate_exit_code(t::GateTally)
    t.failed + t.faults + t.errors > 0 && return GATE_FAILED
    t.refused > 0 && return GATE_REFUSED
    (t.passed == 0 || !isempty(t.unmade)) && return GATE_NOT_COMPARED
    return 0
end

"The last line of the script `name`: the code, why, and the counts; `job`: the id of the `tq` job that runs it."
function gate_exit_line(name, t::GateTally; job="")
    code = gate_exit_code(t)
    why = code == 0 ? "every comparison made passed" :
          code == GATE_FAILED ? join(filter(!isempty, [t.failed > 0 ? "a comparison failed" : "", t.faults > 0 ? "a reference step is unusable" : "",
                                                       t.errors > 0 ? "the script ended in an error" : ""]), "; ") :
          code == GATE_REFUSED ? "nothing failed, but TIMES.jl refuses a run" :
          t.passed == 0 ? "nothing was compared" : "a comparison asked for could not be made"
    named(what, v; most=length(v)) = isempty(v) ? "" :
        string("; ", length(v), " ", what, ": ", join(first(v, most), ", "), length(v) > most ? ", ..." : "")
    return string(name, ": exit code ", code, " (", why, "): ", t.passed, " comparisons passed, ", t.failed, " failed, ",
                  t.refused, " refused", t.faults > 0 ? ", $(t.faults) stopped by the reference" : "", t.errors > 0 ? ", $(t.errors) error" : "",
                  named("not made", t.unmade), named("not compared (absent in the reference)", t.absent), named("skipped", t.skipped; most=10),
                  isempty(job) ? "" : " [job $job]")
end

"""
    gate_exit(f, name)

Run `f(tally)`, print the last line and end the process with its code. An error in `f` is counted, the
line printed, and the error goes on: Julia prints it ("ERROR: ...") and ends with code 1.
"""
function gate_exit(f, name)
    t = GateTally()
    job = get(ENV, "TIMESJL_JOB_ID", "")         # TIMES.POOL_JOB_ENV, set by tq
    try
        f(t)
    catch
        t.errors += 1
        println(gate_exit_line(name, t; job))
        flush(stdout)
        rethrow()
    end
    println(gate_exit_line(name, t; job))
    flush(stdout)
    exit(gate_exit_code(t))
end

"""
    gate_runs(f, tally, models, variants; named, after=(model, variant) -> nothing)

Call `f(model, variant)` for every run. A refusal (`TIMES.UnportedError`) that `f` does not count itself is
counted and printed here, and the next run follows; any other error goes on. `named`: the models come from the
command line, so one of which nothing was compared and nothing refused was asked for and not compared (code 5).
`after` is called after each run, refused or not.
"""
function gate_runs(f, t::GateTally, models, variants; named::Bool, after=(model, variant) -> nothing)
    reached() = t.passed + t.failed + t.faults + t.refused + length(t.unmade)     # unmade: `f` said why itself
    for model in models
        before = reached()
        for variant in variants
            try
                f(model, variant)
            catch e
                e isa TIMES.UnportedError || rethrow()
                t.refused += 1
                println("== ", model, "/", variant, ": not translated: ", sprint(showerror, e))
                flush(stdout)
            end
            after(model, variant)
        end
        named && reached() == before && push!(t.unmade, "$model (no run of it compared)")
    end
end

"Take the option `name` and its value out of `args`; `nothing` when it is not there."
function take_option!(args, name)
    i = findfirst(==(name), args)
    i === nothing && return nothing
    i < length(args) && !startswith(args[i+1], "-") || error("$name needs a value")
    value = args[i+1]
    deleteat!(args, i:i+1)
    return value
end

"""
    named_models(args) -> Vector{String}

The models named in `<reference dir> [--root name=path ...] [<model> ...]`, what is left of a command line once
the script has taken its own options out. Anything else that begins with '-' stops the script: read as a model
name it would only be skipped, and what the option asks for would not be done.
"""
function named_models(args)
    rest, i = String[], 1
    while i <= length(args)
        if args[i] == "--root" && !isempty(rest)
            i < length(args) && occursin(r"^[^-=][^=]*=", args[i+1]) || error("--root needs name=path")
            i += 2
        else
            startswith(args[i], "-") && error(isempty(rest) ? "the reference folder comes first, not $(args[i])" : "unknown option $(args[i])")
            push!(rest, args[i])
            i += 1
        end
    end
    isempty(rest) && error("no reference folder given")
    return rest[2:end]
end
