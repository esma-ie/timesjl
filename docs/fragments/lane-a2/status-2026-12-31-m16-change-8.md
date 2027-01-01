kind: status
---
- 31 Dec 2026: M1.6 change 8: the objective coefficients of VAR_NCAP for
  the reports, COEF_OBJINV, PAR_OBJSAL and, with RPT_OPT('NCAP','1'),
  PAR_OBJCAP and COEF_RTP (rpt_objc.rpt L1-89 and L127-128;
  `src/report/rpt_objc.jl`, `rpt_objc!`). Translated and checked, not yet
  a step of the reports: it follows changes 4, 6 and 7, and the change that
  registers it passes the compile-time facts. Checked on every open
  reference run with `postsolve/` and `final/`, the step applied by hand:
  COEF_OBJINV, MY_ARRAY and VAR_NCAP.M equal `final/` (the same records in
  the same order, EPS in the same places, the values exact), and PAR_OBJSAL
  gives the CST_SALV of `final/` exactly. 198 of 198 runs pass: 98 demo12
  cases and OTCGEN, OTNYC, OTUS9r and TIMES-NZ (Linux). No open reference
  sets RPT_OPT('NCAP','1'): L25-75 are checked on hand-made states only,
  until the crafted case `demo12_ncapcst`, which sets it, has a reference.
  The function divides where GAMS 54.6.1 evaluates a division, as settled
  on the lines themselves (docs/m16-plan.md, "Change 8 as built"; G110,
  G128, U46).
