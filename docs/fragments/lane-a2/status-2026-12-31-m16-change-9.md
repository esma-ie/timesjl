kind: status
---
- 31 Dec 2026: M1.6 change 9: the annual investment, decommissioning and
  fixed costs of the reports, CST_INVC, CST_INVX, CST_DECC, CST_FIXC and
  CST_FIXX (cost_ann.rpt L15-123; `src/report/cost_ann.jl`, `cost_ann!`),
  with the levelized form of RPT_OPT('OBJ','2') and ANNCOST LEV; the ETL
  lines (L65-73) are refused. Translated and checked, not yet a step of the
  reports. On every open reference run with report output, the step applied
  by hand, the five costs and NCAP_YES equal `final/` exactly: 208 of 208
  runs, the demo12 cases and OTCGEN, OTNYC, OTUS9r and TIMES-NZ (Linux).
  Against GAMS's own lines on 1,700 random small states: equal, or both
  stop. The crafted cases `demo12_anncst` (NCAP_DLAGC) and `demo12_anncnt`
  (RPT_OPT('OBJ','2') without ANNCOST LEV) are added, and on their four
  reference runs the costs equal `final/` too (1 Jan 2027). No reference
  reaches STAGES (docs/m16-plan.md, "Change 9 as built"; G129).
