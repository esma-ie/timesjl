kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 10 as built (31 Dec 2026)

The marginal costs of trade: cost_ann.rpt L124-161 (the statements are
L126-153 and L159-160), in `src/report/cost_ann_ire.jl` (listed in the hub
`src/report/report.jl`). L15-123 of the file are change 9 (its statements start at L15) and L163-209 are
change 11.

- **What it writes.** PAR_IPRIC (the price of each traded flow, from the
  marginals of EQ_IRE, in the money of its year), PRC_YMAX (the discounted
  value of a trade process's flows; change 11 reads it at L182 and clears it
  at L198), REG_IREC (the same by region) and CST_IREC (the yearly value by
  vintage, period and commodity).
- **Not a step of the reports yet.** `cost_ann_ire!` is not in `RPT_STEPS`;
  `COST_ANN_IRE_STEP` is its entry, for the managing session to list. Its
  place follows from what it reads and clears:
  - it reads PAR_IRE, which sol_ire.rpt writes (change 5, rptlite.rpt L144);
  - L126 clears OBJ_YES and CSTVNT, which cost_ann.rpt L15-123 uses
    (change 9);
  - L153 clears PAR_OBJCAP, RTP_OBJ, RTP_NPV and COEF_CRF, which rpt_obj.rpt
    writes (change 6) and cost_ann.rpt L15-123 reads (change 9), and
    COEF_RVPT.
  So it is registered after changes 5, 6, 7, 8 and 9, and before change 11.
  Registered earlier, it would empty what change 9 needs.
- **The include's arguments are arguments** of `cost_ann_ire!`: `prefix`
  (%1) and `index2` (the label %2 puts first). rptlite.rpt L153 passes its
  own %1 and %3: both empty when the run file's SOLVEDA is not 1 (G98 of change 6, not merged; the
  open references), `S` and `'1',` when it is 1 and from rptmain.stc L123,
  `S` and the loop's member of ALLSOW from solve.stc. rptmain.stc L89
  passes `S SOW,`. The other three includes are MACRO paths (rptmain.tm
  L39, rpt_ext.mlf L28, solprep.msa L22). rptlite.rpt is also reached from
  rpt_ext.ecb L68-69 and solve.msa L167-168 with empty arguments.
  `COST_ANN_IRE_STEP` as defined covers only the callers with empty %1 and
  %2; whoever registers the step must pass `prefix` and `index2` from the
  run file's SOLVEDA and the caller. No statement of L124-161 sums or loops
  over SOW, so nothing depends on which members that set has. L152, the copy to SPAR_IPRIC, is
  compiled only with the prefix S. The lines read no other compile-time control.
- **Work symbols are read as they are.** L128 adds to CG_GRP and L148 and
  L150 add to PRC_YMAX and REG_IREC without clearing them first, so the
  state's content is kept. On every open reference they are empty after the
  solve.
- **Two loops with `=`.** L129-133 (a market process) and L142-146 (a
  process whose export has the equation) assign with `=` inside a LOOP: a
  later member replaces an earlier member's value on the same entry, and a
  sum of zero removes the entry, also one that L127 wrote. The members are
  taken in GAMS's order.
- **EPS.** The values are computed with GAMS's EPS arithmetic (G6, and
  G124 for SMAX): a marginal of EPS gives a price of EPS. About one
  PAR_IPRIC record in seven of the open references is EPS (about half of
  TIMES-NZ's, a quarter of OTNYC's, a seventh of OTUS9r's).
- **Divisions.** L145 divides by IRE_FLO and L151 by COEF_PVT with no guard.
  A divisor that is zero or EPS is an execution error in GAMS, also with a
  zero numerator: GAMS logs it, stores UNDF and goes on (return code 3).
  Nothing is evaluated where the left-hand condition fails or the sum has
  no term. The function does not go on: it stops with an error that names
  the entry. No open reference reaches either.
- **SMAX over no member (G124).** L139 takes a maximum over the members of
  TOP_IRE inside the model. ppmain.mod L861-862 give an export 'IN' a
  member, but ppmain.mod L915 takes a link inside a region out again when
  its export has the equation, and RPC_IREIO stays: the export can reach
  L139 with no member. GAMS then gives -INF and `$=` assigns it, with no
  error, and so does the function. After it: L141 replaces the -INF where
  the export equation has a marginal or EPS; L151 and L152 keep it; in
  L148 and L160 it times a flow with a level is -INF or +INF, and times a
  flow that is absent or EPS it is an execution error in GAMS, where the
  function stops with an error that names the entry. In a sum, -INF and
  +INF together are 0 (L148, L150, L160). No open reference has the case.
  Not confirmed (U37): that a full TIMES run takes such a topology through
  to the reports.
- **EQ_IRE.M in the stochastic callers.** From rptmain.stc L89 it is the
  marginal of the SOW the loop is at (rptmain.stc L68); from solve.stc it
  is what the solve left. What it holds at rptmain.stc L123 is not
  confirmed.

Checks (Linux, 31 Dec 2026), with `cost_ann_ire!` applied by hand to the
state of `postsolve/` and PAR_IRE taken from `final/` (sol_ire.rpt is
change 5, on another branch; no line after it changes PAR_IRE):

- PAR_IPRIC, REG_IREC and CST_IREC equal `final/` on 188 of 188 open runs
  with report output (90 demo12 cases and OTCGEN, OTNYC, OTUS9r and
  TIMES-NZ, two variants each): the same records in the same order, EPS in
  the same places, every value exactly equal. OBJ_YES, CSTVNT, CG_GRP and
  PAR_XPRI are empty, as in `final/`.
- Every symbol the lines read is the same in `postsolve/` and `final/` on
  those runs, so no report line before L126 changes one.
- Which statements the references reach: L127 and L135-139 on every run;
  L148, L150 and L159 on every model (74 of the 188 runs: the other demo12
  cases have no flow with a price); the market loop L129-133, L141 and a value written
  by the loop of L142-146 only on demo12_mkt (both variants).
- On hand-made states only: a zero sum that removes an entry of L127; the
  order of the loop's members deciding a value; a link to a region outside
  the model left out of L139's maximum; an absent member counting as 0 in
  that maximum; a member of CG_GRP that was there before L128 taking part
  in the loop, and the earlier content of PRC_YMAX, REG_IREC, CST_IREC and
  the S symbols staying under `$=`; the loop of L142-146 with two members
  on one entry; the clears of L153 (the symbols are empty in
  `postsolve/`); the prefix S with its first index and L152; every case
  with -INF; the stops.
