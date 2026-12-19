kind: status
---
- 18 Dec 2026: harness, `scripts/m13_probe.jl`: a stepped (myopic) run's
  coef -> presolve steps are compared at the pre-solve dump less the symbols
  the loop of solve.stp assigns, as the gate does (`STEPPED_LOOP_SYMBOLS`,
  now in `scripts/stepped_loop.jl`, shared by both). The probe on
  demo12_step, step2, step3 and steplin (v4.9.8, both variants): 28 FAIL
  lines before, none after.
