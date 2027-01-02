kind: status
---
- 2 Jan 2027: M1.6 change 20: the user-constraint marginals of a run with
  VAR_UC not YES (par_uc.rpt L10-29, rptlite.rpt L161-164;
  `src/report/par_uc.jl`, `par_uc_rptlite!`). Translated and checked, not
  yet a step of the reports. Layer 4 at 1e-6 and exact on the 6 runs of
  demo12_ucnoslk, demo12_ucnot and demo12_ucyes, with both solvers; new
  crafted case `demo12_rptucn`, its GAMS reference still to be made.
