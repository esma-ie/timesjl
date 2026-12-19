kind: status
---
- 19 Dec 2026: harness, `scripts/m13_gate.jl` on stepped runs: every line
  of the gate and the probe is flushed as printed; each step's HiGHS solve
  has a time limit (`TIMESJL_GATE_TIME_LIMIT`, default 4 hours) and no
  infeasibility certificate; a reference step GAMS/CPLEX did not solve to
  optimality ends the run on GAMS's levels with a CHECK line, not a pass.
