kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## GAMS's raw solve status, as built (18 Dec 2026)

GAMS.jl maps a GAMS solve status other than 1 to a JuMP termination
status; solve status 4 ("terminated by solver", e.g. CPLEX's "optimal
with unscaled infeasibilities", model status 1 or 7) becomes OTHER_LIMIT,
whatever the model status. The raw codes are now kept:
`make_reference.py` records GAMS's solver and model status of each SOLVE
of every solve run, from its listing (`runs.<run>.solves`), and prints
those not 1/1; `solve_cplex_in_gams!` returns GAMS's modelStat and
solveStat, and `scripts/m13_gate.jl` prints them on its solve lines with
the reference GAMS/CPLEX run's (`scripts/gams_status.jl`). They are printed
only: nothing that counts as a pass or a fail changed.

Check: `reference/python/test_solve_status.py`,
`test/unit/test_gams_status.jl`; the gate with `--solve` on demo12 (HiGHS):
PASS, the reference's codes on the solve lines. The CPLEX path was not run.
