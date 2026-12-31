kind: status
---
- 31 Dec 2026: M1.6 change 10: the marginal costs of trade, PAR_IPRIC,
  REG_IREC and CST_IREC (cost_ann.rpt L124-161;
  `src/report/cost_ann_ire.jl`, `cost_ann_ire!`). Translated and checked,
  not yet a step of the reports: it reads PAR_IRE of change 5 and clears
  what changes 6 and 9 use, so it is listed after them. Checked on every
  open reference run with `postsolve/` and `final/`, the step applied by
  hand with PAR_IRE as `final/` has it: PAR_IPRIC, REG_IREC and CST_IREC
  equal `final/` (the same records in the same order, EPS in the same
  places, the values exact). 188 of 188 runs pass: 90 demo12 cases and
  OTCGEN, OTNYC, OTUS9r and TIMES-NZ, two variants each (Linux). The market
  lines (L128-133) are reached by demo12_mkt only; the prefix S with its
  first index is checked on hand-made states only (docs/m16-plan.md,
  "Change 10 as built"; G124, U37).
