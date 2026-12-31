kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 6 as built (31 Dec 2026)

The objective by component, investment and fixed costs, and the lump-sum
investments with DISCSHIFT: rpt_obj.rpt L1-127, in `src/report/rpt_obj.jl`
(listed in the hub `src/report/report.jl`). L128-149 are change 7 and L151
is change 8.

- **Not a step of the reports yet.** `rpt_obj!` is not in `RPT_STEPS`.
  rpt_obj.rpt is included at rptlite.rpt L149, after three statements of
  change 4 that it relies on: L124 (SALV_INV of the past investments), L128
  (`SYSINV(SYSUC)$=SYSONE(SYSUC)`, read at L81) and L132
  (`OPTION CLEAR=COEF_RTP`; L29 assigns COEF_RTP only for processes of
  PRC_CAP). They are not repeated here. On the open references the first
  changes nothing (SALV_INV is the same in `postsolve/` and `final/`), the
  third finds COEF_RTP empty, and the second only shows in SYSINV. The step
  is registered once change 4 is merged, after its step.
- **The run's compile-time facts are arguments** of `rpt_obj!`: `discshift`
  (%DISCSHIFT%: 0, or 0.5 with MID_YEAR YES), `stages`, `etl`, `vnret`
  (VNRET is defined: early retirements), `capjd` and `capwd` (the OBJ_JD and
  OBJ_WD factors of coef_alt.lin, compiled when OBJ is ALT, LIN or MOD or
  OBLONG is YES), `sysprefix`, and the include's own `prefix`, `sow` and
  `var`. The file reads no run file. How a run's controls are read as GAMS
  compiles them is M1.5 change 18; the caller that registers the step gives
  the facts.
- **The include's arguments are empty in a standard run** (G98): CAP_NEW,
  REG_WOBJ and CST_PVP have no S prefix and no SOW index, and L78 and L115
  display OBJVAL_1 and OBJVAL_2. `rpt_obj!` returns the two pairs through
  its `display` argument, so the proof compares them with GAMS's listing.
- **What `final/` can prove.** Later report lines write over most of what
  this file writes: NCAP_YES, RTP_OBJ, RTP_NPV, COEF_CRF and PAR_OBJCAP
  (cost_ann.rpt), RTP_CAPVL, UNCD1 and TRACKP (rptmisc.rpt), SYSPLIT, Z, F
  and MY_F, and REG_WOBJ gets its other rows at L137-146. Left as this file
  writes them: CAP_NEW (whole), OBJVAL_1 and OBJVAL_2 (the pair of L113-114),
  and the INVX and FIXX rows of REG_WOBJ. The pair of L76-77 is only in the
  listing. So the proof is: CAP_NEW, OBJVAL_1, OBJVAL_2 and the two REG_WOBJ
  rows against `final/` at 1e-6 (CAP_NEW also exactly, with the same
  records in the same order), and the two displayed pairs against the
  listing at its 7 digits. RTP_OBJ and RTP_NPV are checked only through
  those sums.
- **EPS.** The values are computed with GAMS's EPS arithmetic (`GNum`, G6):
  an investment cost given as EPS gives a LUMPINV record of EPS, and
  INSTCAP can hold EPS too (87 records in each TIMES-NZ run). The first proof run, made without it,
  showed it: 7 to 461 records of CAP_NEW were missing in seven of the eight
  runs of OTCGEN, OTNYC, OTUS9r and TIMES-NZ, none in demo12.
- **The hurdle-rate split depends on RPT_OPT('OBJ','1')** (D68): with the
  option at 0 the hurdle shares are cleared after the first pass of the loop
  of L43-44, so LUMPINV holds the whole cost and INV+ is never written.
  The references confirm that side: in OTCGEN `as_run` 5,096 of the 6,256
  LUMPINV records have a hurdle share above 0, and `final/` holds the
  whole cost for each. The side with the option set waits for the
  reference of the crafted case `demo12_rptobj`.
- **GAMS's own check of the fixed costs does not always agree.** L113-114
  compute the fixed costs twice, from the report's sums and from VAR_OBJ.
  On runs with early retirements, and on demo12_objann, GAMS displays two
  different values. TIMES.jl gives the same two values.
- **Checked on hand-made states only** (no open reference reaches them):
  RPT_OPT('OBJ','1') (CST_PVP, the label INV+, the hurdle share in LUMPINV),
  RPT_OPT('NCAP','7') and ('NCAP','9'), %STAGES% YES with its EPS in MY_F
  (U30), %ETL% YES, and the S prefix with a SOW index. The references do
  reach the hurdle rates (with the option at 0), the lead times, the
  DISCSHIFT of MID_YEAR (OTUS9r, TIMES-NZ), the investment taxes and
  subsidies (three crafted cases), the early retirements, and both forms of
  the OBJ_JD and OBJ_WD factors.
- L121-125 only set the text %TPULSE% for eqobjvar.rpt (change 7):
  `rpt_obj_tpulse` returns which of the four texts applies.
