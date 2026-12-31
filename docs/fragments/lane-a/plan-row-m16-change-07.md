kind: plan-row
target: docs/m16-plan.md
---
- | 7 | The objective's variable costs and elastic demand costs | eqobjvar.rpt (181, as included at rpt_obj.rpt L128); rpt_obj.rpt L129-149 | layer 4; demo12_ed for the elastic part |
+ | 7 | Built, 31 Dec 2026 ("Change 7 as built", below); its step is not yet in `RPT_STEPS` and follows the step of change 6. The objective's variable costs and elastic demand costs: REG_WOBJ's VARX, INV, FIX, VAR and ELS; CST_PVP of ACT and FLO, CST_PVC of COM; PAR_ACTC, PAR_COMC, PAR_FLOC | eqobjvar.rpt L13-107 (of 182 lines; as included at rpt_obj.rpt L128, and in the form of cost_ann.rpt L167); rpt_obj.rpt L128-147 (L148 is the exit before rpt_objc.rpt) | layer 4, REDUCE off and as run, on demo12 and the crafted cases; demo12_ed and demo12_edagg for the elastic part; the core tier is still to run. PAR_ACTC, PAR_COMC and PAR_FLOC are cleared by cost_ann.rpt L198; REG_WOBJ's 'VAR' is complete only with powerflo.vda L438 |
