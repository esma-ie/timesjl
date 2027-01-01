kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 8 as built (31 Dec 2026)

The objective coefficients of VAR_NCAP for the reports: rpt_objc.rpt L1-89
and L127-128, in `src/report/rpt_objc.jl` (listed in the hub
`src/report/report.jl`).

- **The range.** L90 is `$IFI NOT '%BENCOST%'==YES $GOTO FINISH`; the label
  is L127, and L128 (`OPTION CLEAR=RVP,CLEAR=PASTSUM`) runs on every path.
  So L127-128 are translated with L1-89. L90-126, the cost-benefit
  indicators, stay untranslated: BENCOST is refused (m16-q6), and for the
  same reason L20-21 compile to nothing. The refusal and its message are
  unchanged.
- **What it writes.** VAR_NCAP.M set to 0 for the processes and periods of
  RTP_OFF (L9); MY_ARRAY and COEF_OBJINV (L12-18), which rptmisc.rpt L44
  divides the marginal of VAR_NCAP by; with RPT_OPT('NCAP','1') not zero,
  PAR_OBJCAP, the discounted cost of one unit of new capacity (L25-62), and
  COEF_RTP, that cost less the salvage value, rounded to 7 places (L89),
  which rptmisc.rpt L216-255 read for the levelised cost; PAR_OBJSAL, the
  salvage value of one unit (L80-87), which cost_ann.rpt L205 turns into
  CST_SALV. PASTSUM (L66-75) is computed and cleared at L128: only L90-126
  read it.
- **Not a step of the reports yet.** `rpt_objc!` is not in `RPT_STEPS`;
  `RPT_OBJC_STEP` is its entry, for the managing session to list, after
  rpt_obj.rpt L1-149 (changes 6 and 7). The step holds no compile-time
  fact: the change that registers it passes `capjd` and `capwd` (%CAPJD%
  and %CAPWD% are not empty: coef_alt.lin was included, which is when
  %CTST% is not empty, initmty.mod L426-430: OBJ ALT or LIN, or %OBLONG%
  YES. With OBJ MOD, L427 sets the global OBLONG to YES; a `$SET OBLONG`
  of the run file is read before the global (G119, in M1.5 change 18), so `$SET OBLONG NO`
  keeps %CTST% empty (demo12_oblno), while a `$SETGLOBAL OBLONG NO` of the
  run file is written over by L427 (demo12_oblglob)), `tpulse`
  (the text of %TPULSE% as rpt_obj.rpt L121-125 leave it), `stages` (L30 is
  compiled) and `sow` (the members of the set SOW that L30 sums over), and
  leaves the step out for the callers that leave rpt_obj.rpt at its L148.
- **Who includes it.** Only rpt_obj.rpt L151, after L148
  (`$IFI %5==0 $EXIT`). rpt_obj.rpt is included with an empty %5 from
  rptlite.rpt L149 and rptmain.stc L85, and with 0 from rptmain.tm L38,
  rpt_ext.mlf L27 and solprep.msa L21. rptlite.rpt reaches its L149 from
  rptmain.mod L26, rptmain.stc L123, solve.stc L56, L86 and L125,
  rpt_ext.ecb L69 and solve.msa L168. The lines read none of the include's
  three arguments (they appear at L102-125 only).
- **SOW at L30.** `SUM(SW_TSW(SOW,T,WW)$OBJ_SIC(...), ...)` runs over the
  members the dynamic set SOW has then: one inside the loop of rptmain.stc
  L85, otherwise what rptmain.stc L122 or solve.stc L49, L82, L117 set.
  The caller gives them as a collection; the function does not work them
  out, and refuses `stages=true` without them.
- **What the state must hold.** RPT_OPT without EPS entries and an empty
  COEF_OBJINV (rptlite.rpt L18 and L148, change 4); NCAP_YES, RTP_CAPVL,
  RTP_ISHPR, the levels of VAR_SCAP and an empty PASTSUM (rpt_obj.rpt
  L11-14, L67, L71, L118; change 6).
- **Divisions (G110, U46).** L13, L26 and L35 are a quotient times a sum,
  with no `$` on the quotient; L82 has a quotient inside the last factor of
  the first of three terms. Which of them GAMS evaluates was looked at by
  running the lines themselves on GAMS 54.6.1 with zero divisors. The rule
  of G110 describes what was seen; GAMS's own condition is not known in
  full, and at L35 it also evaluates entries outside the rule (below).
  The rule goes by the records alone, at R, then T, then P, then CUR: a
  product needs a record of each factor, a `+` of one of the terms, and a
  symbol with an EPS record anywhere takes the other factors of its product
  out of the rule. The function follows the rule (`_OcPart`), and asks it only
  for an entry whose divisor is zero or absent. With no EPS record that is:
  - L13: where OBJ_SUMII has a record for (R,T,P), whatever its year (K_EOH
    does not filter here), OBJ_DISC has one for R and, with %CAPJD%, OBJ_JD
    has one for (R,CUR). L26: the same, and a cost record for (R,P,CUR).
  - L35: where OBJ_SUMIII has a record for (R,T,P), whatever its years,
    OBJ_DCOST has one at the period in that currency, and OBJ_DISC has one
    for R.
  - L80-87: where one of three terms has records at each of the four
    indices: OBJ_SUMS, OBJSCC and OBJ_DCEOH; OBJ_SUMS3, SALV_DEC and
    OBJ_DCEOH; or OBJ_SUMIVS, SALV_INV, OBJ_DISC and OBJ_DLAGC. The
    quotient of L82 is then evaluated where RVPRL and NCAP_YES hold, also
    for an entry outside OBJ_SUMS.
  - L17, L46 and L56 divide a sum, and that division is always evaluated
    (L46 and L56: for every member of OBJ_SUMIV with its year in K_EOH).

  Where GAMS evaluates a division by zero or EPS it logs an execution
  error, stores UNDF and goes on; for an entry inside the rule the function
  stops with an error that names the entry. For an entry outside it nothing
  is divided and there is no record. The function stops nowhere else: L1-89
  have no SMAX, SMIN, MAX or MIN. With a divisor the values do not depend on
  any of this; with a zero or absent one it decides where the function
  stops. Two things GAMS was seen to do are not followed (U46). A symbol that lost its EPS record when it was
  assigned anew as a whole still counts as one with EPS. And at L35 GAMS can
  evaluate an entry whose `$OBJ_DCOST(R,T,P,CUR)` is false, with no EPS
  record in OB_DCC: in the programs tried, a later entry of the same R, P
  and CUR, both with a member of OBJ_SUMIII. The full condition is not
  known. In both, with a divisor, both sides have no record and no value
  differs. With a zero or absent divisor GAMS logs a division by zero and
  stores UNDF, which the later lines carry on: from L13 into COEF_OBJINV
  (L18), from L26 and L35 into PAR_OBJCAP (L35 by way of L38) and COEF_RTP
  (L89). The function goes on with no record of the divided statement, so
  those three hold what their other terms give (COEF_OBJINV: the value of
  MY_ARRAY from L17), a number or no record, where GAMS has UNDF. At L82
  the UNDF would stay in PAR_OBJSAL and go on into COEF_RTP, but no run has
  a zero divisor there: rpt_obj.rpt L12-14 give NCAP_YES only where
  RTP_CAPVL is above 0.
- **Two index forms.** `RTP(R,V(TT),P)` at L66 controls TT and V together:
  the year is a milestone year and a model year, the right-hand side reads
  it as V, and its T is free (G128). `Y_EOH(LL+(ORD(AGE)-1))`
  at L49 is the year that many places after LL in ALLYEAR, kept only when
  it is in Y_EOH.

Checks (Linux, 31 Dec 2026), with `rpt_objc!` applied by hand to the state
of `postsolve/`. The inputs of changes 4, 6 and 7, which are not on the
branch: RPT_OPT with its EPS entries removed; RTP_CAPVL and NCAP_YES
computed as rpt_obj.rpt L12-14 write them; RTP_ISHPR and the levels of
VAR_SCAP from `final/`.

- 301 reference folders of the open models with `postsolve/` and `final/`
  (198 distinct runs: 98 demo12 cases and OTCGEN, OTNYC, OTUS9r and
  TIMES-NZ): on every one COEF_OBJINV, MY_ARRAY and VAR_NCAP.M equal
  `final/` (the same records in the same order, EPS in the same places, the
  values exact); PAR_OBJCAP, COEF_RTP, PASTSUM and RVP are empty, as there;
  and PAR_OBJSAL gives the CST_SALV of `final/` exactly through cost_ann.rpt
  L205 and L208 (PAR_OBJSAL itself is cleared before `final/`, solsetv.v3
  L203). No folder reaches a stop. 31 more folders have no report output
  that loads and are left out. The run over all folders was made before the
  division rule had its final form, which changes only what a zero divisor
  does; 18 of the folders (all four large models among them) were compared
  again with it on 1 Jan 2027, with the same result.
- What the references exercise: L9 with entries of RTP_OFF on 21 folders;
  L12-18 on all; L80-83 on all, the RVPRL branch of L82 with entries on 21
  and OBJ_SUMS3 on 32.
- L25-62, L86-87 and L89 have one reference, the crafted case
  `demo12_ncapcst` (demo12_bndcst with RPT_OPT('NCAP','1') = 1, a cost
  during the decommissioning lag and a lead time on two processes), made on
  1 Jan 2027 and compared in both variants (`as_run`, `reduce_off`):
  COEF_RTP equals `final/` (444 records in each variant, the same records
  in the same order, the values exact), and so do COEF_OBJINV, MY_ARRAY,
  VAR_NCAP.M and, through PAR_OBJSAL, CST_SALV. With any one of these left
  out of the function the comparison fails: the tax or the subsidy of
  L26-29, L35-36, the plain fixed costs (L44-46), the shapes (L52-54,
  all three at once), L61-62, L84 and L86-87. PAR_OBJCAP is cleared before
  `final/` (cost_ann.rpt L153) and is seen only through COEF_RTP, which is rounded to 7 places.
- Two other cases, `demo12_anncnt` and `demo12_anncst` (M1.6 change 9), have
  NCAP_DLAGC and OBJ_SUMIVS, and CST_SALV equals `final/` there too. They do
  not test the sums of L84-87: no member of their OBJ_SUMIVS has a SALV_INV
  at its K, and no entry of their OBJ_SUMS3 a SALV_DEC, so the sums are
  empty, and the comparison passes also with them left out.
- What no reference exercises: L30, because none is stochastic; the factor
  %CAPWD% (L45, L50), which `demo12_ncapcst` compiles but where the values
  are the same without it (with %CAPJD% left out they differ); and every
  stop. PASTSUM (L66-75) is cleared at L128 and read only
  by the BENCOST lines, so no reference can show it. These are checked on
  hand-made states (`test/unit/test_rpt_objc.jl`, 191 tests), each
  condition of the divisions in the rule with a row that fails when the
  condition is written wrongly.
- The divisions: 630 random states of the lines themselves on GAMS 54.6.1,
  with absent, zero and present divisors and with and without EPS: of
  48,546 records (36,222 UNDF) 3 differ, all from one entry of L35
  outside the rule (U46 (b)). In random states of a second generator the
  same kind came up at 23 entries in 1,750 states and at 32 in 3,200, and
  nothing else differed but the records that follow from those entries.
  Each state of the unit test's rows for the
  divisions was also run on GAMS: it logs an error where the function
  stops, and none where it does not.
- ROUND(x,7) at L89 takes a half away from zero (a program on GAMS
  54.6.1: ROUND(2.5e-7,7) is 3e-7, ROUND(-2.5,0) is -3; G128).
- The unit suite passes and the order check finds the 67 fingerprints
  unchanged: the step is not registered, so no fixture's reports change.
