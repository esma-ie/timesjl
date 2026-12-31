kind: status
---
- 31 Dec 2026: M1.6 change 7: eqobjvar.rpt L13-107 and rpt_obj.rpt
  L128-147 (`src/report/eqobjvar_rpt.jl`, `src/report/rpt_obj_var.jl`): the
  objective's variable costs by process and commodity (PAR_ACTC, PAR_COMC,
  PAR_FLOC; CST_PVP and CST_PVC with RPT_OPT('OBJ','1')) and REG_WOBJ's
  VARX, INV, FIX, VAR and ELS. Exact on 174 runs of demo12 and the crafted
  cases, both variants: REG_WOBJ's five items (with powerflo.vda L438
  applied on the 4 runs with costs of commodity balances, and with
  change 6's 'INVX' and 'FIXX' taken from `final/`), and the
  statements of eqobjvar.rpt through CST_ACTC, CST_FLOC, CST_FLOX, CST_COMC
  and CST_COMX (G109); CST_PVP of `ACT` and `FLO` exact on the 2 runs of
  demo12_rptobj. The step is not yet in `RPT_STEPS` and needs the
  step of change 6 before it; the core tier is still to run; U36 lists the
  lines no run exercises.
