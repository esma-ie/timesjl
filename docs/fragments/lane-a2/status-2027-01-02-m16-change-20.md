kind: status
---
- 2 Jan 2027: M1.6 change 20: the user-constraint marginals of a run with
  VAR_UC not YES (par_uc.rpt L10-29, rptlite.rpt L161-164;
  `src/report/par_uc.jl`, `par_uc_rptlite!`). Translated and checked, not
  yet a step of the reports. Layer 4 at 1e-6 and exact on the 8 runs of
  demo12_ucnoslk, demo12_ucnot, demo12_ucyes and the new crafted case
  `demo12_rptucn`, with both solvers. `demo12_rptucn` passes layers 1 to 3
  from the DD files and from the input dump, both variants. No reference
  proves the order of the three includes; random states run in GAMS do.
