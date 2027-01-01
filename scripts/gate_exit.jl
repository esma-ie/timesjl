# The exit code of the scripts that compare TIMES.jl with GAMS (1 Jan 2027): scripts/m13_gate.jl,
# m13_probe.jl, m12_probe.jl, m13_replay.jl and m13_cross_eval.jl. Until 31 Dec 2026 they ended with
# code 0 also after a FAIL line, so a caller that reads only the code took a failure for a pass.
#
# A script counts each comparison where it is made (`verdict!`), not by reading its own text, and
# ends with `gate_exit(name, tally)`: one last line with the counts, and the code:
#
#   0  every comparison asked for was made and passed
#   1  a comparison failed, a reference step is unusable (a CHECK line), or the script ended in an
#      error (Julia's own code for an uncaught error is 1 too)
#   4  nothing failed, but TIMES.jl refuses a run (UnportedError, "not translated"), so some or all of
#      its comparisons were not made
#   5  nothing failed and nothing was refused, but nothing at all was compared, or a comparison asked
#      for by option (the matrix with --from-dd, the solve with --solve) could not be made because the
#      reference does not hold its side
#
# The smallest of the rows 1, 4, 5 that applies wins. 2 and 3 are left out on purpose:
# reference/python/pool_run.py, which starts these scripts and passes their code on, uses both for
# itself (wrong arguments; no room in the pool).
#
# A run without a reference or without checkpoint dumps is skipped by design (a model with one variant
# only; the nightly's list of models): beside other comparisons it does not change the code, and the
# last line names it. When nothing else was compared, the code is 5: a mistyped model name or an empty
# folder must not read as a pass.
#
# The last line does not start with "== " and does not hold the words the log readers count (PASS,
# FAIL, "not translated"): reference/python/sched.py, scripts/run_timing.jl and others read those.

const GATE_FAILED, GATE_REFUSED, GATE_NOT_COMPARED = 1, 4, 5

"What a script compared, counted as it goes. `skipped` and `unmade` hold what the last line names."
Base.@kwdef mutable struct GateTally
    passed::Int = 0                      # comparisons that passed
    failed::Int = 0                      # comparisons that failed
    refused::Int = 0                     # refusals: a run, or a segment of it, that TIMES.jl does not translate
    faults::Int = 0                      # stepped runs stopped at a reference step GAMS did not solve to optimality
    errors::Int = 0                      # the script ended in an error
    skipped::Vector{String} = String[]   # runs without a reference or its checkpoint dumps
    unmade::Vector{String} = String[]    # asked for by option, and the reference does not hold its side
end

"Count one comparison; returns `ok`."
verdict!(t::GateTally, ok::Bool) = (ok ? (t.passed += 1) : (t.failed += 1); ok)

"Everything counted that is not a comparison that passed."
not_passed(t::GateTally) = t.failed + t.refused + t.faults + t.errors + length(t.skipped) + length(t.unmade)

"The exit code of a script that counted `t` (the table at the head of scripts/gate_exit.jl)."
function gate_exit_code(t::GateTally)
    t.failed + t.faults + t.errors > 0 && return GATE_FAILED
    t.refused > 0 && return GATE_REFUSED
    (t.passed == 0 || !isempty(t.unmade)) && return GATE_NOT_COMPARED
    return 0
end

"The last line of the script `name`: the code, why, and the counts."
function gate_exit_line(name, t::GateTally)
    code = gate_exit_code(t)
    why = code == 0 ? "every comparison made passed" :
          code == GATE_FAILED ? join(filter(!isempty, [t.failed > 0 ? "a comparison failed" : "", t.faults > 0 ? "a reference step is unusable" : "",
                                                       t.errors > 0 ? "the script ended in an error" : ""]), "; ") :
          code == GATE_REFUSED ? "nothing failed, but TIMES.jl refuses a run" :
          t.passed == 0 ? "nothing was compared" : "a comparison asked for could not be made"
    named(what, v) = isempty(v) ? "" : string("; ", length(v), " ", what, ": ", join(first(v, 10), ", "), length(v) > 10 ? ", ..." : "")
    return string(name, ": exit code ", code, " (", why, "): ", t.passed, " comparisons passed, ", t.failed, " failed, ",
                  t.refused, " refused", t.faults > 0 ? ", $(t.faults) stopped by the reference" : "", t.errors > 0 ? ", $(t.errors) error" : "",
                  named("not made", t.unmade), named("skipped", t.skipped))
end

"""
    gate_exit(f, name)

Run `f(tally)`, print the last line and end the process with its code. An error in `f` is counted, the
line printed, and the error goes on: Julia prints it ("ERROR: ...") and ends with code 1.
"""
function gate_exit(f, name)
    t = GateTally()
    try
        f(t)
    catch
        t.errors += 1
        println(gate_exit_line(name, t))
        flush(stdout)
        rethrow()
    end
    println(gate_exit_line(name, t))
    flush(stdout)
    exit(gate_exit_code(t))
end
