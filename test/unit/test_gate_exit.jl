# The exit code of the scripts that compare with GAMS (scripts/gate_exit.jl, 1 Jan 2027): until 31 Dec 2026
# scripts/m13_gate.jl ended with 0 also after a FAIL line. No reference needed: the rule, the last line, and
# the code a process ends with.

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
@test isempty(intersect((GATE_FAILED, GATE_REFUSED, GATE_NOT_COMPARED), (0, 2, 3)))   # 2, 3: reference/python/pool_run.py's own

t = GateTally()
@test verdict!(t, true) && !verdict!(t, false)
@test (t.passed, t.failed, not_passed(t)) == (1, 1, 1)

# the last line: what the log readers count is not in it, whatever happened
for t in (GateTally(passed=2), GateTally(), GateTally(passed=1, failed=1, refused=1, faults=1, errors=1, skipped=["M/a"], unmade=["M/b matrix"]))
    line = gate_exit_line("m13_gate.jl", t)
    @test startswith(line, "m13_gate.jl: exit code $(gate_exit_code(t)) (")
    @test !occursin(r"PASS|FAIL|ERROR|CHECK|REFUSED|not translated|no reference|no checkpoint dump|^== ", line)
end
@test gate_exit_line("g", GateTally(passed=2, skipped=["M/as_run"])) ==
      "g: exit code 0 (every comparison made passed): 2 comparisons passed, 0 failed, 0 refused; 1 skipped: M/as_run"
@test endswith(gate_exit_line("g", GateTally(skipped=string.(1:12))), "12 skipped: 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, ...")

# the code of a process, by what its body did
function gate_process(body)
    file = joinpath(@__DIR__, "..", "..", "scripts", "gate_exit.jl")
    out, err = IOBuffer(), IOBuffer()
    p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --startup-file=no -e "include(ARGS[1]); gate_exit(t -> ($body), \"g\")" $file`);
                     stdout=out, stderr=err))
    return p.exitcode, String(take!(out)), String(take!(err))
end
for (body, want) in (("verdict!(t, true)", 0), ("verdict!(t, false)", 1), ("t.refused += 1", 4), ("nothing", 5))
    c, out, _ = gate_process(body)
    @test c == want && startswith(last(split(chomp(out), '\n')), "g: exit code $want (")
end
c, out, err = gate_process("(verdict!(t, true); error(\"boom\"))")
@test c == 1 && occursin("g: exit code 1 (the script ended in an error)", out) && occursin("ERROR: boom", err)
