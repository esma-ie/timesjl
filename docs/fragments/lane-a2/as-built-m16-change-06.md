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
  rpt_obj.rpt is included at rptlite.rpt L149, after four statements of
  change 4 that it relies on: L18 (the EPS entries of RPT_OPT are removed;
  L13 reads RPT_OPT('CAP','9') as "has an entry"), L124 (SALV_INV of the
  past investments), L128 (`SYSINV(SYSUC)$=SYSONE(SYSUC)`, read at L81) and
  L132 (`OPTION CLEAR=COEF_RTP`; L29 assigns COEF_RTP only for processes of
  PRC_CAP). They are not repeated here. On the open references L124
  changes nothing (SALV_INV is the same in `postsolve/` and `final/`), L132
  finds COEF_RTP empty, and L128 only shows in SYSINV. The step
  is registered once change 4 is merged, after its step.
- **The run's compile-time facts are arguments** of `rpt_obj!`: `discshift`
  (%DISCSHIFT%: 0, or 0.5 with MID_YEAR YES), `stages`, `etl`, `vnret`
  (VNRET is defined: early retirements), `capjd` and `capwd` (the OBJ_JD and
  OBJ_WD factors of coef_alt.lin, compiled when OBJ is ALT, LIN or MOD or
  OBLONG is YES), `sysprefix`, and the include's own `prefix` (%1),
  `index2` (%2), `index3` (%3), `label_prefix` (%4) and `var`, with `sow`
  for the members of the set SOW that L18 reads (next point but one).
  MID_YEAR YES gives 0.5 whatever
  DISCSHIFT the run file set (maindrv.mod L71 is a `$SET`), and `etl` is
  for exactly YES (L37 is `$IF`, not `$IFI`). The file reads no run file. How a run's controls are read as GAMS
  compiles them is M1.5 change 18; the caller that registers the step gives
  the facts.
- **The include's arguments are empty when the run file's SOLVEDA is not
  1** (G98; the open references set YES): CAP_NEW, REG_WOBJ and CST_PVP
  have no S prefix and no first index, and L78 and L115 display OBJVAL_1
  and OBJVAL_2. %2 and %3 are independent: rptlite.rpt L149 passes its own
  third argument as %2 and the control variable %SOW% as %3. A run file
  with `$SET SOLVEDA 1` gives %1 = S and %2 = `'1',` with an empty %3
  (SCAP_NEW('1',...), `VAR_OBJ.L` with no SOW index, no display);
  rptmain.stc L85 gives the loop's SOW to both; rptmain.stc L123 gives
  `'1',` and no %3; solve.stc L56, L86 and L125 give the member of ALLSOW
  their loop is at as %2; rpt_ext.ecb L69 and solve.msa L168 give an empty
  %1 and %2. Each has
  its call of `rpt_obj!`; only the first is checked on references, the
  others on hand-made states at most. rpt_obj.rpt has five includes: also
  rptmain.tm L38, rpt_ext.mlf L27 and solprep.msa L21 (the MACRO paths,
  with %5 = 0); at rptmain.tm L38 %4 is empty while L27 reads
  %SYSPREFIX%, hence the two arguments. `rpt_obj!` returns the two pairs through
  its `display` argument, so the proof compares them with GAMS's listing.
- **L18 reads the set SOW as the caller has it** (%STAGES% YES in any case):
  `SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW))` runs over the current members of
  SOW, a dynamic subset of ALLSOW (initsys.mod L109), or over the one member
  a loop over SOW is at. `sow` is that collection of labels. What it must
  hold: at rptmain.stc L85 the loop's member; at rptmain.stc L123 the
  members of SOW that are also in AUXSOW (L122 runs over SOW's own members,
  so it only takes out; AUXSOW is /1/ from stages.stc L17 unless solve.stc
  L47, L73 or L99 changed it); at solve.stc L56 and L86 every WW with
  SW_TSW(WW,t,ALLSOW) for the year t of MIYR_1 (L49, L82), which can differ
  from %2's one label; at solve.stc L125 the loop's ALLSOW alone (L117); at
  rpt_ext.ecb L69 and solve.msa L168 what the statements before left in SOW.
  The solve.stc calls are compiled for the `Yes` of a sensitivity run, so
  they need `stages=true`. `nothing` is only for a run without stages. A GAMS
  54.6.1 program with L18 and these assignments gives the expected values of
  the unit tests (two members with the same WW count its OBJ_SIC twice).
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
  whole cost for each. The side with the option set is shown by the
  crafted case `demo12_rptobj` (reference made on Linux, 31 Dec 2026):
  CAP_NEW with its INV+, INVX+ and LUMPIX records equals `final/` exactly
  on both variants.
- **GAMS's own check of the fixed costs does not always agree.** L113-114
  compute the fixed costs twice, from the report's sums and from VAR_OBJ.
  On runs with early retirements, and on demo12_objann, GAMS displays two
  different values. TIMES.jl gives the same two values.
- **Checked on hand-made states only** (no open reference reaches them):
  RPT_OPT('NCAP','7') with a past investment inside a period and
  ('NCAP','9'), %STAGES% YES with its EPS in MY_F (G117), %ETL% YES, and
  the S prefix with a first index. RPT_OPT('OBJ','1') (CST_PVP, the label
  INV+, the hurdle share in LUMPINV) is on the crafted case
  `demo12_rptobj`. The references do
  reach the hurdle rates (with the option at 0), the lead times, the
  DISCSHIFT of MID_YEAR (OTUS9r, TIMES-NZ), the investment taxes and
  subsidies (three crafted cases), the early retirements, and both forms of
  the OBJ_JD and OBJ_WD factors.
- L121-125 only set the text %TPULSE% for eqobjvar.rpt (change 7):
  `rpt_obj_tpulse` returns which of the four texts applies.
