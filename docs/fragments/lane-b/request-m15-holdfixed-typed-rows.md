kind: request
target: docs/m15-plan.md
---
Under "Flagged", from M1.5 change 25: HOLDFIXED and user constraints whose
variables are all fixed. `holdfixed!` (`src/ext/vda/dynslite.jl`) takes out
such a row without looking at its constant; GAMS 54.6.1 stops the SOLVE when
that constant is infeasible ("Equation infeasible due to rhs value", a small
program with HOLDFIXED=1, in all three senses). The gap is older than change
25: in the slack form (VAR_UC YES) an FX right-hand side fixes the slack too
(bnd_ucv.mod), so that row can be dropped, while an LO or UP row keeps a slack
that is not fixed. In the typed form (VAR_UC not YES) there is no slack, so LO
and UP rows are reached as well. Shown on demo12_tsoff without VAR_UC, with
CAP_BND FX on both capacities of AU_NUC_MaxCAP in 2015 and an UP right-hand
side of 50: the row is dropped and the solve says optimal. M1.3 change 81
settles it for every row; change 25 does not touch `holdfixed!` and merges
after change 81.
