kind: status
---
- 31 Dec 2026: M1.6 change 6: the objective by component for investment
  and fixed costs, and the lump-sum investments with DISCSHIFT (rpt_obj.rpt
  L1-127; `src/report/rpt_obj.jl`, `rpt_obj!`). Translated and checked, not
  yet a step of the reports: it waits for four lines of change 4
  (rptlite.rpt L18, L124, L128, L132). Checked on every open reference run with
  `postsolve/` and `final/`, the step applied by hand: CAP_NEW equal to
  `final/` (the same records in the same order, exact), OBJVAL_1, OBJVAL_2
  and the INVX and FIXX rows of REG_WOBJ at 1e-6, and the two pairs GAMS
  displays against its listing. 180 of 180 runs pass: 86 demo12 cases
  and OTCGEN, OTNYC, OTUS9r and TIMES-NZ, two variants each (Linux).
  The values use GAMS's EPS
  arithmetic (EPS records of CAP_NEW in OTCGEN, OTNYC, OTUS9r and TIMES-NZ).
  RPT_OPT('OBJ','1') is checked on the crafted case demo12_rptobj (CAP_NEW
  exact, both variants); RPT_OPT('NCAP','7') and ('NCAP','9'), STAGES, ETL
  and every call with the prefix S on hand-made states only
  (docs/m16-plan.md, "Change 6 as built").
