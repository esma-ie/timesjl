kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 1 as built (18 Dec 2026)

Every solve `run_model` makes writes the Arrow v1 solution by default
(`write_solution=true`): the level, marginal, bounds and scale of every
variable and equation of the model it solved, in the harness's dump layout
(`reference/python/gdx2arrow.py`, format version 1). The layout, the names and
the units of every column are in `docs/arrow-v1.md` (gate criterion 6).

- One solve: `<out>/solution/`, as since #97 (`write_solution`,
  `src/model/solution.jl`).
- A stepped run: one folder per step, `<out>/steps/<k>/solution/`
  (`write_step_solution`, called from `run_model`'s step hook), with `step`
  and `periods` in each manifest; no `<out>/solution/`. Chosen over one
  folder with the step as a column: each step's folder is a complete dump of
  that step's model in exactly the single-solve layout, so the same reader
  opens it, every symbol keeps GAMS's dimension and domain, and it compares
  with the harness's `steps/<k>/final/` with no conversion. The steps have
  different models (rows over the step's periods), and a step column would be
  an index GAMS does not have; the SOW index of a stochastic run is already a
  domain column of its symbols (`VAS_*`, `ES_*`), so the layout takes it with
  no change. A step's folder holds what the SOLVE of that step leaves
  (solve.mod L37; solve.stp L294, v4.9.8), not solve.stp's statements after
  it (L299-301, L325-329) and not the run's merged point (L286), which
  `solve_stepped!` keeps in memory and which is not written.
- Three small changes to the writer: a family with no record is listed with
  its dimension (its dimension was read from its first record); an =N= row
  gets GAMS's type `nonbinding` (it was `range`; demo12_step3's EQN_BLND);
  and a solver's `-0.0` is written as `0.0`, since `-0.0` is the format's EPS
  (HiGHS gives `-0.0` for about a quarter of demo12's levels and a third of
  its duals).

Checks (`test/unit/test_rpt_solution.jl`): on demo12 REDUCE off and on, from
GAMS's pre-solve fixtures (the LP identical to GAMS's at layer 2), every
record of every variable and equation read back with the harness's reader
equals the solver's value exactly (`JuMP.value`, `JuMP.reduced_cost`,
`JuMP.dual`, the bounds, the special-value codes); the same for every step of
demo12_step, demo12_step2, demo12_step3 and demo12_steplin; `run_model` on
demo12_step from its DD files writes three step folders, each with its
step's rows, columns and objective (GAMS/CPLEX's of that step at 1e-6), and
nothing with `write_solution=false`.
