kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## The gate on stepped runs: flush, time limit, reference faults, as built (19 Dec 2026)

A gate job could hang inside the HiGHS solve of a step, and a killed
job lost its output. Three changes:

- `scripts/m13_gate.jl` and `scripts/m13_probe.jl` print every line through
  `say` (print, then flush): stdout to a file is block-buffered, and a
  killed job lost what it had printed.
- When a step comes back infeasible, HiGHS.jl asks HiGHS for a
  dual ray, which HiGHS builds with a second dual simplex solve on one
  thread, with no limit. `stepped_check` now solves each step with
  `HiGHS.ComputeInfeasibilityCertificate() => false` (no ray asked for) and
  `time_limit` from `TIMESJL_GATE_TIME_LIMIT` (default 14400 s), beside
  `threads` (`scripts/gate_highs.jl`). A step not optimal, the limit
  included, is a FAIL with its status, as before.
- A step of the reference GAMS/CPLEX run that did not end model status 1,
  solve status 1 (its raw codes in the manifest) is compared, but its point
  is not loaded as the start of the next step: the run on GAMS's levels
  stops with a CHECK line ("a reference fault, not a mismatch"), which is
  not a pass. The run on TIMES.jl's own levels is unchanged.

Check: `test/unit/test_gate_highs.jl`, `test/unit/test_gams_status.jl`; the
gate on demo12_step, step2, step3 and steplin; the gate on a copy of
demo12_step's reference with step 2 marked solve status 4, model status 7.
