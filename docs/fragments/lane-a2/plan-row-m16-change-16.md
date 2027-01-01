kind: plan-row
target: docs/m16-plan.md
---
- | 16 | The damage report | rpt_dam.mod (56; rptmain.mod L38) | layer 4 on demo12_dam |
+ | 16 | Built, 1 Jan 2027 ("Change 16 as built", below; its step `RPT_DAM_STEP` is not yet in `RPT_STEPS`, and comes after every step of rptlite.rpt and before change 15's clean-up). The damage report: CST_DAM, DAM_OBJ, the damage items of REG_ACOST, CST_PVC and REG_WOBJ, RXX | rpt_dam.mod L10-54 (56; rptmain.mod L38) | layer 4, REDUCE off and as run, on demo12_dam, demo12_damno, demo12_damed, demo12_dambase, demo12_dameps, demo12_damepsno, demo12_damempty, demo12_damloc and demo12_damcur, and on the crafted case `demo12_rptdam` for the lines they do not reach |
