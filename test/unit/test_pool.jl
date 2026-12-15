# The run pool's phase markers (src/pool.jl; James, 26 Nov 2026). No GAMS statement is translated
# here. A run started by reference/python/pool_run.py (TIMESJL_POOL_MARKERS set) prints
# `[timesjl-pool] phase=reporting` once its last solve is over, and the launcher then keeps one
# thread for it. Any other run prints nothing: its output is as before.
# run_model on TIMES_Demo demo12 (CC BY 4.0), as test_run_model.jl runs it.
using Test
using TIMES: pool_phase, POOL_MARKERS_ENV, times_demo_dir, pool_gate, pool_release, pool_gated, POOL_GATE_ENV, POOL_JOB_ENV

@testset "pool_phase: nothing without the launcher" begin
    for v in (nothing, "", "0")
        withenv(POOL_MARKERS_ENV => v) do
            io = IOBuffer()
            @test pool_phase("reporting"; io) === false
            @test pool_phase("after-barrier"; io) === false
            @test isempty(take!(io))
        end
    end
    # TIMESJL_POOL is the size of the pool (runlimits.py), not the switch
    withenv(POOL_MARKERS_ENV => nothing, "TIMESJL_POOL" => "48") do
        io = IOBuffer()
        @test pool_phase("reporting"; io) === false
        @test isempty(take!(io))
    end
end

@testset "pool_phase: one line under the launcher" begin
    withenv(POOL_MARKERS_ENV => "1") do
        io = IOBuffer()
        @test pool_phase("after-barrier"; io) === true
        @test pool_phase("reporting"; io) === true
        @test String(take!(io)) == "[timesjl-pool] phase=after-barrier\n[timesjl-pool] phase=reporting\n"
        @test_throws ArgumentError pool_phase("solving"; io)
        @test isempty(take!(io))
    end
    @test_throws ArgumentError pool_phase("solving")        # also without the launcher
end

# what run_model prints (standard output), with TIMESJL_POOL_MARKERS set to `env`
function pool_run_model_output(env; kw...)
    run = joinpath(times_demo_dir(), "demo12.run")
    file = joinpath(mktempdir(), "stdout.txt")
    r = withenv(POOL_MARKERS_ENV => env) do
        open(file, "w") do f
            redirect_stdout(() -> run_model(run; out=mktempdir(), write_solution=false, kw...), f)
        end
    end
    return r, readlines(file)
end

@testset "run_model: the marker only when asked for, under the launcher, after the solve" begin
    marker = "[timesjl-pool] phase=reporting"
    r0, plain = pool_run_model_output(nothing)                           # as any run so far
    @test r0.ok
    @test !any(startswith("[timesjl-pool]"), plain)
    # asked for, without the launcher: the same lines (less the times and the temporary folders)
    r1, asked = pool_run_model_output(nothing; pool_markers=true)
    @test !any(startswith("[timesjl-pool]"), asked)
    @test length(asked) == length(plain)
    # under the launcher, not asked for (a process that may solve again): nothing
    r2, notasked = pool_run_model_output("1")
    @test !any(startswith("[timesjl-pool]"), notasked)
    # under the launcher and asked for: one marker, after the model is generated and before the solve is reported
    r3, lines = pool_run_model_output("1"; pool_markers=true)
    @test r3.ok
    @test count(==(marker), lines) == 1
    @test length(lines) == length(plain) + 1
    k = findfirst(==(marker), lines)
    @test occursin("model generated", lines[k-1])
    @test occursin("OPTIMAL", lines[k+1])
    @test r3.objective == r0.objective == r1.objective == r2.objective   # the marker changes nothing in the run
    # not solved: no marker
    r4, gen = pool_run_model_output("1"; pool_markers=true, solve=false)
    @test r4.status == :generated
    @test !any(startswith("[timesjl-pool]"), gen)
end

# The job scheduler's solve gate (James, 2 Dec 2026; reference/python/sched.py, tq.py): under `tq` a solve
# asks for its threads and waits for the grant; any other run is as before. The scheduler's side is played
# here by a task that answers the request file.

"Answer the next request in `dir` for `job` (one other than `seen`) with `threads`, as the scheduler does; returns what was asked."
function pool_test_scheduler(dir, job, threads; seen="")
    return @async begin
        req = joinpath(dir, job * ".req")
        while !isfile(req) || read(req, String) == seen
            sleep(0.02)
        end
        text = read(req, String)
        seq = parse(Int, match(r"\"seq\": (\d+)", text)[1])
        write(joinpath(dir, job * ".grant.tmp"), "{\"seq\": $seq, \"threads\": $threads}")
        mv(joinpath(dir, job * ".grant.tmp"), joinpath(dir, job * ".grant"); force=true)
        text
    end
end

@testset "pool_gate: nothing without the job scheduler" begin
    for (d, j) in ((nothing, nothing), ("somewhere", nothing), (nothing, "j1"), ("", "j1"))
        withenv(POOL_GATE_ENV => d, POOL_JOB_ENV => j) do
            @test !pool_gated()
            @test pool_gate(12) == 12
            @test pool_release() === false
        end
    end
    @test_throws ArgumentError pool_gate(0)
end

@testset "pool_gate: asks, waits for the grant, gives back" begin
    q = mktempdir()
    dir = mkdir(joinpath(q, "gate"))
    write(joinpath(q, "status.json"), "{}")                    # the scheduler looked just now
    withenv(POOL_GATE_ENV => dir, POOL_JOB_ENV => "j00007-x") do
        @test pool_gated()
        t = pool_test_scheduler(dir, "j00007-x", 4)
        @test pool_gate(12; poll=0.02) == 4                    # fewer than asked for
        asked = fetch(t)
        @test occursin("\"want\": 12", asked)
        seq = parse(Int, match(r"\"seq\": (\d+)", asked)[1])
        @test !isfile(joinpath(dir, "j00007-x.rel"))
        @test pool_release() === true
        @test read(joinpath(dir, "j00007-x.rel"), String) == "{\"seq\": $seq}"
        @test pool_release() === false                         # once per grant
        # the next solve of the process: a new request; a grant of more than asked for is cut to it
        t = pool_test_scheduler(dir, "j00007-x", 99; seen=asked)
        @test pool_gate(6; poll=0.02) == 6
        @test occursin("\"seq\": $(seq + 1)", fetch(t))
        @test pool_release() === true
        # the scheduler was stopped: the solve does not wait for it
        io = IOBuffer()
        @test pool_gate(3; poll=0.02, stale=0.2, io) == 3
        @test occursin("no job scheduler", String(take!(io)))
        @test pool_release() === true
    end
end

@testset "run_model under the job scheduler: the same solve on the threads granted" begin
    run = joinpath(times_demo_dir(), "demo12.run")
    r0 = redirect_stdout(() -> run_model(run; out=mktempdir(), write_solution=false), devnull)
    q = mktempdir()
    dir = mkdir(joinpath(q, "gate"))
    write(joinpath(q, "status.json"), "{}")
    r1 = withenv(POOL_GATE_ENV => dir, POOL_JOB_ENV => "j1") do
        t = pool_test_scheduler(dir, "j1", 2)
        r = redirect_stdout(() -> run_model(run; out=mktempdir(), write_solution=false), devnull)
        @test occursin("\"want\": 12", fetch(t))
        r
    end
    @test r1.ok && r0.ok
    @test r1.objective == r0.objective                         # threads do not change the optimum reported
    @test isfile(joinpath(dir, "j1.rel"))                      # given back after the solve
end
