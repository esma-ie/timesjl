kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 7 as built (31 Dec 2026)

eqobjvar.rpt L13-107 and rpt_obj.rpt L128-147 (`src/report/eqobjvar_rpt.jl`,
`src/report/rpt_obj_var.jl`).

- **The call.** `rpt_obj_var!` runs `eqobjvar_rpt!` in the form of
  rpt_obj.rpt L128 (`PAR J(UNCD1), "J('2')," Y_EOH SUM`), then L129-136
  (with MY_F above 0: CST_PVP of `ACT` and `FLO`, CST_PVC of `COM`),
  L137-138 (REG_WOBJ's 'VARX') and L140-147 (REG_WOBJ's 'INV', 'FIX', 'VAR'
  and 'ELS'). It is a step of its own, `RPT_OBJ_VAR_STEP`, to be listed
  right after the step of change 6 (rpt_obj.rpt L11-127). It is not in
  `RPT_STEPS` yet.
- **Where it meets change 6.** Only through the state. It reads, and does
  not set, four things rpt_obj.rpt L11-127 leave: the scalar MY_F (L15),
  the set UNCD1 (L127), REG_WOBJ's 'INVX' and 'FIXX' (L75, L112) and
  CST_PVP (L81, L117). The dump after the solve holds other values of MY_F
  and UNCD1, so the step is wrong when it runs without change 6's. It also
  reads OBJ_VFLO as rptlite.rpt L126-127 (change 4) leave it: restricted to
  RDCUR, with 'TAX' having taken in 'SUB'; eqobjvar.rpt L80-97 depend on it.
  %TPULSE% (rpt_obj.rpt L121-125, text only) is read by this change's own
  `eqobjvar_tpulse`, from the switches OBJ, OBLONG and VARCOST.
- **What a reference shows (G109).** cost_ann.rpt L198 clears PAR_ACTC,
  PAR_COMC and PAR_FLOC, so layer 4 reports them as a mismatch on every run
  where the step leaves an entry, until cost_ann.rpt is translated. The
  statements of eqobjvar.rpt are confirmed through the second include,
  cost_ann.rpt L167 (`PAR J('1'), J('2'), T`): `eqobjvar_rpt!` takes that
  form too (`:one`, `:none`), and the proof script puts its entries through
  cost_ann.rpt L168-173 and compares them with CST_ACTC, CST_FLOC,
  CST_FLOX, CST_COMC and CST_COMX of `final/`. That form is called by no
  step yet: it is the start of the change that translates cost_ann.rpt.
- **Two items are not final after this change.** powerflo.vda L438 adds
  VAR_OBJ.L(R,'OBJBAL',CUR) to REG_WOBJ's 'VAR' (and L440 adds entries to
  CST_COMC) on a run with costs of commodity balances (demo12_cstbal,
  demo12_pfcst), and rpt_dam.mod adds the damage items to REG_WOBJ (8 runs).
- **%TIMESED% at L146.** `rpt_timesed`: YES after maindrv.mod L25-26; NO
  and 0 stay; any other value becomes YES when readbprice.mod loaded the
  base prices (its L23), read here from SOL_BPRICE in the state. That is
  wrong for a price file that loads with no record (GAMS says YES there):
  the wiring of the reports (change 18) is to pass the compile's %TIMESED%
  (U36).
- **Not translated.** The calls with a SOW index (rptmain.stc L85) and the
  lines of eqobjvar.rpt under `$IFI %STAGES%==YES` (L15, L39-40): both
  functions stop on a run with STAGES, SENSIS or SPINES; the stochastic
  form also changes cal_caps.mod's %VARV%, %VARM% and %SWS% (L21, L26) and
  rpt_obj.rpt's %VAR% and `%3` (L141-146). The form of a run file's own
  SOLVEDA 1 (`%1` = `S`, `%2` = `'1',`) has no guard. The legacy report
  (eqobjvar.rpt L108-182, from rptmain.rpt L74). rpt_obj.rpt L148
  (`$IFI %5==0 $EXIT`) is compile-time control flow: whether rpt_objc.rpt
  (L151) follows is the registration of the steps.
- **Proof.** Unit tests on a hand-made dump (`test/unit/test_rpt_eqobjvar.jl`).
  On the 174 runs of demo12 and its crafted cases, both variants: REG_WOBJ's
  INV, FIX, VAR, VARX and ELS exact (with powerflo.vda L438 applied on 4
  runs, and with change 6's 'INVX' and 'FIXX' taken from `final/`); the five CST parameters exact; the sum of all entries against
  VAR_OBJ to 1e-13. On the 2 runs of demo12_rptobj (RPT_OPT('OBJ','1')):
  CST_PVP of `ACT` and `FLO` exact. U36 lists the lines no run exercises.
