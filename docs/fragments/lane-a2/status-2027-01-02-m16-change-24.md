kind: status
---
- 2 Jan 2027: M1.6 change 24: the reports of a mixed-integer run. GAMS 54 gives
  NA for every marginal of a MIP, and the reports made from them are NA; the
  report steps, which stopped there, now give the same records (`src/report/rpt_state.jl`).
  Equal at layer 4 on `demo12_rcapblk` in both variants and with both solvers, and on
  3,000 small random states run through the GAMS lines. New crafted case
  `demo12_rptmip`: its GAMS reference (both variants, both solvers) agrees at layer 4 too, in 11,676 NA
  records of as_run, and in 10,936 (CPLEX) and 10,932 (HiGHS) of reduce_off.
