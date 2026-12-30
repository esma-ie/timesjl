kind: status
---
- 30 Dec 2026: M1.6 change 4: rptlite.rpt L10-134, what is held for all
  reports (`src/report/rptlite.jl`: RPT_OPT, RNGLIM, SALV_INV, OBJ_VFLO,
  SYSINV, F_IOSET, COEF_RTP). Layer 4 at 1e-6 on 156 runs of demo12 and the
  crafted cases, both variants: no mismatch, RNGLIM and SYSINV off the
  work list everywhere. The declarations of L12-120 are `compile_run`'s and
  equal `postsolve/`. L17-19 pass on the two crafted cases made for them
  (demo12_rptflots, demo12_rptopt). The step is not yet in `RPT_STEPS`;
  L124 is checked on hand-made dumps only (U22).
