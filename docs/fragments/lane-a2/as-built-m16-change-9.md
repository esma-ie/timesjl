kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 9 as built (31 Dec 2026)

The annual investment, decommissioning and fixed costs: cost_ann.rpt
L15-123 (the statements are L15-121), in `src/report/cost_ann.jl` (listed
in the hub `src/report/report.jl`).

- **What it writes.** CST_INVC and CST_INVX (investment costs; taxes less
  subsidies), split into 'INV' and, for what a hurdle rate adds, 'INV+';
  CST_DECC (decommissioning and surveillance); CST_FIXC and CST_FIXX (fixed
  costs; taxes less subsidies); and NCAP_YES with OBJ_YES added (L121).
  The work symbols are left as L121 leaves them.
- **Two ways.** With RPT_OPT('OBJ','2') rounded to 0 (the default) the
  investment costs are annuities over the economic life (L44-63), CST_DECC
  is made (L78-85), and the fixed costs are those of each year (L93-119).
  Otherwise (CNT 1) the investment costs are levelized over the periods
  (L19-25) and there is no CST_DECC; the fixed costs are levelized too when
  ACL is not 0 (ANNCOST LEV, L26-31), and else those of each year with the
  terms under CNT (L91, L96, L98).
- **Not a step of the reports yet.** `cost_ann!` is not in `RPT_STEPS`;
  `COST_ANN_STEP` is its entry, for the managing session to list after
  rpt_obj.rpt (changes 6 to 8) and before `COST_ANN_IRE_STEP` (change 10).
  The entry as written holds `stages=false, etl=false`; whoever registers
  it passes the run's own facts: `stages` (%STAGES% is YES in any case),
  `sow` (the members of the set SOW that L39 sums over) and `etl`.
- **%1 and %2** are the arguments `prefix` and `index2`, as in change 10.
- **Refused.** L65-73, the investment costs of endogenous technology
  learning (%ETL% is exactly YES), as the plan row says. Nothing else.
- **Where the state comes from.** Nothing L15-121 read comes from
  rpt_objc.rpt (change 8): it writes CNT, PAR_OBJCAP and PASTSUM, and
  L16, L19 and L39 set or clear each of them before it is read (with CNT 0
  PAR_OBJCAP is not read). RTP_OBJ, RTP_NPV, RTP_CAPVL, NCAP_YES, COEF_CRF
  and the levels of VAR_SCAP come from rpt_obj.rpt L1-127 (change 6),
  RPT_OPT, SYSINV and SYSONE from rptlite.rpt (change 4), the rest from
  the model. CSTVPJ and CSTVNT, which L54-56 read as they are found, are
  written in cost_ann.rpt alone and cleared at L105 and L126, so they are
  empty on entry in every run; the function follows the lines all the same.
- **State that passes from one block to the next.** FIL holds model years
  at L47, the past year of the residual capacities at L54 or L91; COEF_CAP
  is the retired share up to L31 and the remaining share from L117;
  COEF_RVPT at L111 still is COEF_CPT, because L42 takes the residuals out
  of NCAP_YES before L92; CSTVPJ has no index for the currency, so with
  costs in two currencies the later one overwrites. The header of the file
  lists them with their lines.
- **Divisions (G129).** L17, L46, L81 and L84 have no `$` on the divisor,
  L21 and L28 keep an EPS divisor. Where GAMS logs a division by zero the
  function stops with an error that names the entry, and nowhere else.

Checks (Linux, 31 Dec 2026):

- Against the reference runs, with `cost_ann!` applied by hand to the state
  of `postsolve/` after `rptlite!`, `rpt_obj!` and `rpt_obj_var!`: 309
  reference folders of the open models (208 distinct runs: the demo12 cases
  and OTCGEN, OTNYC, OTUS9r and TIMES-NZ). On every one the five costs and
  NCAP_YES equal `final/`: the same records in the same order, EPS in the
  same places, the values exact. 31 more folders do not load (no manifest,
  or no label order) and are left out.
- Against GAMS 54.6.1 with L15-123 taken verbatim: 1,700 random small
  states (every fourth with STAGES YES), 1,418 equal in every symbol the
  lines write and 282 on which both stop; and 2,750 states with zeros or
  EPS put in the divisors, on which GAMS logs an error exactly where the
  function stops.
- Unit tests (`test/unit/test_rpt_cost_ann.jl`): one hand-made case and
  over 100 changes to it, a row for each statement and condition, with the
  values GAMS gives for them. Of 154 wrong forms of the function 151 make a
  row fail, one (no refusal of ETL) fails the refusal test, and two mean
  the same as the right one.
- What no reference reaches: L39 (STAGES); L91 and the terms under CNT at
  L96 and L98 (RPT_OPT('OBJ','2') without ANNCOST LEV); OBJ_SUMIVS and
  OBJ_DLAGC at L83-84 (no case has NCAP_DLAGC); costs in two currencies; a
  call with %1 and %2; and every stop. Reached by few runs: L20-30 by the 4
  runs of demo12_lev and demo12_levstd, L101 and L107 by the 2 runs of
  demo12_bndcst.
- Two crafted cases are added for the reachable ones, their references
  still to be made: `demo12_anncst` (NCAP_DLAGC; costs, taxes, subsidies
  and multipliers of a residual capacity) and `demo12_anncnt` (the same
  with RPT_OPT OBJ.2 = 1). L39 needs a reference of a stochastic case with
  report output.
