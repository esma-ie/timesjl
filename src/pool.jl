# The run pool's phase markers (James, 26 Nov 2026; reference/python/pool_run.py, runlimits.py).
# This file holds no translated GAMS statement and touches no model: it prints one line.
#
# On James's workstation a run reserves its thread class in a machine-wide pool from its start and
# keeps fewer threads once its solve is over. A Julia run joins the pool through the launcher
# `reference/python/pool_run.py`, which reserves the class, starts Julia with TIMESJL_POOL_MARKERS
# set, and lowers the hold when it reads a marker line on Julia's standard output:
#
#     [timesjl-pool] phase=<name>
#
# The phases: `after-barrier` (the interior point method is over, crossover runs) and `reporting`
# (every solve of the process is over). The launcher never raises a hold, so a marker is printed
# only when no solve follows it in the process: after the last solve, or not at all. Without a
# marker the run keeps its class to its end.
#
# Without TIMESJL_POOL_MARKERS (any run not started by the launcher) nothing is printed.

"The environment variable `pool_run.py` sets for the run it starts; unset, empty or 0: no marker."
const POOL_MARKERS_ENV = "TIMESJL_POOL_MARKERS"

"The phases of a run that `pool_run.py` knows."
const POOL_PHASES = ("after-barrier", "reporting")

"""
    pool_phase(phase; io=stdout) -> Bool

Tell the run pool's launcher (`reference/python/pool_run.py`) that the run has reached `phase`
(`"after-barrier"` or `"reporting"`): print the line `[timesjl-pool] phase=<phase>` to `io` and
flush it. Nothing is printed, and `false` returned, unless the launcher started the run
(`TIMESJL_POOL_MARKERS` set and not 0).

Call it with `"reporting"` only after the last solve of the process: the launcher then keeps one
thread for the run, and nothing is re-acquired. `run_model` calls it with `pool_markers=true`.
"""
function pool_phase(phase::AbstractString; io::IO=stdout)
    phase in POOL_PHASES || throw(ArgumentError("pool phase $phase: the phases are " * join(POOL_PHASES, ", ")))
    get(ENV, POOL_MARKERS_ENV, "") in ("", "0") && return false
    print(io, "[timesjl-pool] phase=" * phase * "\n")       # one write: one line
    flush(io)
    return true
end

# ---------------------------------------------------------------- the job scheduler's solve gate
#
# The TIMES job scheduler (James, 2 Dec 2026; reference/python/sched.py, tq.py) charges a job one thread
# while it reads, preprocesses and generates, and the threads of its solve only while it solves. A solver
# takes its thread count when the solve starts, so the job asks then: `pool_gate(want)` writes the request
# `<job>.req` into the scheduler's gate folder, waits for `<job>.grant` and returns the threads granted
# (`want` at most); `pool_release()` writes `<job>.rel` when the solve is over. A process may do this once
# per solve. This file still translates no GAMS statement and touches no model: the same LP is solved, on
# the threads the scheduler has free.
#
# Without the scheduler (TIMESJL_GATE_DIR or TIMESJL_JOB_ID unset) `pool_gate(want)` returns `want` at
# once and `pool_release()` does nothing: every other run is as before.

"The environment variables the job scheduler sets for a job: the gate folder and the job's id."
const POOL_GATE_ENV = "TIMESJL_GATE_DIR"
const POOL_JOB_ENV = "TIMESJL_JOB_ID"

const POOL_GATE_SEQ = Ref(0)          # the requests of this process, counted
const POOL_GATE_OPEN = Ref(false)     # between a grant and its release

"`true` if the job scheduler started this process (`tq`): `pool_gate` then asks it for the solve's threads."
pool_gated() = !isempty(get(ENV, POOL_GATE_ENV, "")) && !isempty(get(ENV, POOL_JOB_ENV, ""))

function pool_gate_write(ext::AbstractString, text::AbstractString)
    dir, job = ENV[POOL_GATE_ENV], ENV[POOL_JOB_ENV]
    tmp = joinpath(dir, string(job, ".", ext, ".", getpid(), ".tmp"))
    write(tmp, text)
    mv(tmp, joinpath(dir, string(job, ".", ext)); force=true)      # whole or not at all
    return nothing
end

"""
    pool_gate(want; poll=0.5, stale=600.0, io=stderr) -> Int

Ask the job scheduler for the threads of the solve that follows, and wait for its grant: between 1 and
`want`. Outside the scheduler (`pool_gated()` false) it returns `want` at once.

Under the scheduler it also resets HiGHS's thread scheduler, which a process keeps at the size of its
first solve (see `run_model`), so that the grant applies to this solve.

If the scheduler has not looked at its queue for `stale` seconds (its `status.json`; it was stopped), the
solve does not wait for it: `want` is returned, with one line on `io`. A scheduler started again sees the
job by what its processes use.
"""
function pool_gate(want::Integer; poll::Real=0.5, stale::Real=600.0, io::IO=stderr)
    want >= 1 || throw(ArgumentError("pool_gate: want = $want threads"))
    pool_gated() || return Int(want)
    dir, job = ENV[POOL_GATE_ENV], ENV[POOL_JOB_ENV]
    seq = (POOL_GATE_SEQ[] += 1)
    granted = Int(want)
    try
        pool_gate_write("req", string("{\"seq\": ", seq, ", \"want\": ", Int(want), "}"))
        file, status = joinpath(dir, job * ".grant"), joinpath(dirname(dir), "status.json")
        t0 = time()
        while true
            text = try
                isfile(file) ? read(file, String) : ""
            catch
                ""                                       # being replaced
            end
            s = match(r"\"seq\"\s*:\s*(\d+)", text)
            n = match(r"\"threads\"\s*:\s*(\d+)", text)
            if s !== nothing && n !== nothing && parse(Int, s[1]) == seq
                granted = clamp(parse(Int, n[1]), 1, Int(want))
                break
            end
            if time() - max(t0, mtime(status)) > stale
                println(io, "pool_gate: no job scheduler for ", round(Int, stale), " s; solving on ", want, " threads")
                break
            end
            sleep(poll)
        end
    catch e
        e isa Union{SystemError,Base.IOError} || rethrow()
        println(io, "pool_gate: ", sprint(showerror, e), "; solving on ", want, " threads")
    end
    POOL_GATE_OPEN[] = true
    HiGHS.Highs_resetGlobalScheduler(1)
    return granted
end

"""
    pool_release() -> Bool

Tell the job scheduler that the solve `pool_gate` asked for is over: the job is charged one thread
again. `false`, and nothing done, without a grant to give back.
"""
function pool_release()
    POOL_GATE_OPEN[] || return false
    POOL_GATE_OPEN[] = false
    HiGHS.Highs_resetGlobalScheduler(1)
    try
        pool_gate_write("rel", string("{\"seq\": ", POOL_GATE_SEQ[], "}"))
    catch e
        e isa Union{SystemError,Base.IOError} || rethrow()
    end
    return true
end
