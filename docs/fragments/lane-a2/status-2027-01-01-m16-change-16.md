kind: status
---
- 1 Jan 2027: M1.6 change 16: the damage report (rpt_dam.mod L10-54;
  CST_DAM, DAM_OBJ and the damage items of REG_ACOST, CST_PVC and REG_WOBJ;
  `src/report/rpt_dam.jl`, `rpt_dam!`). Translated and checked, not yet a step
  of the reports. Layer 4 at 1e-6 and at 1e-14 relative on the 20 runs
  of ten damage cases of demo12, %DAMAGE% NO, an empty and an EPS-only DAM_COST
  and a base run's damage data among them, and the new crafted case
  `demo12_rptdam` for the parts of the cost curve the others do not reach.
