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
  cases and OTCGEN, OTNYC, OTUS9r and TIMES-NZ (Linux). The crafted
  case `demo12_ncapcst` (reference made 1 Jan 2027) is the one that sets
  RPT_OPT('NCAP','1'): there COEF_RTP equals `final/` exactly, which checks
  L25-62. L30, L66-75 and the stops are checked on hand-made states only.
  The function divides by the rule seen on the lines themselves in GAMS
  54.6.1; at L35 GAMS also evaluates entries outside it, and its full
  condition is not known. For an entry outside the rule no value differs
  where it has a divisor; with a zero or absent one (L13, L26, L35) GAMS's
  UNDF goes on into PAR_OBJCAP, COEF_RTP and COEF_OBJINV, where the function has a number or
  no record (docs/m16-plan.md, "Change 8 as built"; G110, G128, U46).
