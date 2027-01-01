kind: request
target: docs/m15-plan.md
---
Under "Flagged", from M1.5 change 25: HOLDFIXED with typed user constraints.
`holdfixed!` (`src/ext/vda/dynslite.jl`) takes out a row whose variables are
all fixed without looking at its constant. GAMS 54.6.1 stops the SOLVE when
that constant is infeasible ("Equation infeasible due to rhs value", a small
program; a violation of 1e-10 is enough). A user-constraint row in the slack
form always has its free slack; a typed row (VAR_UC not YES) has none, so
TIMES.jl can drop an infeasible constraint there. No case shows it. Not
changed in change 25.
