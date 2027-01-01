kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 16 as built (1 Jan 2027)

rpt_dam.mod L10-54 (`src/report/rpt_dam.jl`, `rpt_dam!`, step
`RPT_DAM_STEP`, not yet in `RPT_STEPS`).

- **Where it runs.** rptmain.mod L38: after every report of rptlite.rpt and
  before the clean-up of solsetv.v3 L195-210 (row 15). It reads the level of
  VAR_COMNET that rptmisc.rpt L148 leaves, so it must come after
  `RPTMISC_STEP_2`, and it replaces the members of RXX.
- **When it runs.** `$IF DEFINED DAM_COST` is read from OBJDAM in OBV, which
  eqdamage.mod L72 adds under the same test (`rpt_dam_on`).
- **The three cases of %DAMAGE%.** The file does not test it: the report
  computes the non-linear cost from the emissions in every case.
  - LP (not set): 'DAM' and 'DAS' of REG_WOBJ share the cost in the
    objective (VAR_OBJ.L of OBJDAM), 'DAM-EXT+' is the non-linear cost less
    it. Proved on demo12_dam, demo12_damed, demo12_dambase and demo12_damloc (a
    crafted case of M1.5 change 18, which merges on its own).
  - NO: there is no OBJDAM level, so 'DAM' and 'DAS' have no record and the
    whole cost is 'DAM-EXT+'. Proved on demo12_damno.
  - NLP: the same lines. The model is refused, and there is no reference.
- **An empty or EPS-only DAM_COST**: the file is included, clears RXX and
  writes nothing else. Proved on demo12_damempty, demo12_dameps and
  demo12_damepsno.
- **A run with a base run's damage data** (demo12_damed, DAM_COST and DAM_TQTY
  from readbprice.mod L43-44): no special line. Proved.
- **Refused**, where the file is included: %STAGES% YES for the report files
  (STAGES, SENSIS, SPINES; L12, L27, L41-42, L56), as in changes 7, 12 and 13;
  and %CLI% YES (L19-20), which the model refuses already.
- **Negative emissions.** L29 and L32 raise MIN(.., emissions) to a power, an
  execution error in GAMS for a negative base (G13); the code stops with a
  `DomainError` that names the region, period, commodity and currency.
  EQ_DAMAGE keeps the emissions at or above 0. Three ways around it are left:
  %DAMAGE% NO, which leaves the equation out; a DAM_STEP 'N' other than zero,
  with which the equation is there with a right-hand side of 0 (eqdamage.mod
  L87); and a row with no DAM_COST in a currency of its own region, which has
  no equation (eqdamage.mod L79) and is in RXX through another region's
  currency (G135).
- **Where GAMS evaluates the cost curve (L26-39; G136).** The curve is multiplied by
  DAM_COST. GAMS evaluates it for a member (r,t,c,cur) where DAM_COST has a
  record (EPS too), where DAM_OBJ has an old record, and for every member when
  CST_DAM, DAM_TVOC, DAM_SIZE, DAM_ELAST or DAM_TQTY has an EPS or infinite
  entry anywhere. Elsewhere the member is 0 and a curve without a value is no
  error. This matters for the third kind of negative emissions alone. The code
  does the same (`_dam_curve_everywhere`, `rpt_dam_cost!`). The rule covers
  only which members are evaluated: GAMS's own errors on infinite values
  (infinity times 0 or EPS, INF in a power) are not reproduced, and with INF in
  DAM_TQTY, DAM_TVOC or DAM_ELAST, 7 of the second reader's 1,200 random states
  ended with return code 3 in GAMS while `rpt_dam!` finished. The rule was found with rpt_dam.mod itself, included after random
  small states without TIMES data (GAMS 54.6.1, 1 Jan 2027), and compared with
  `rpt_dam!` on the same states: 2,700 states, 900 of them in the form with S
  and `'1',`. Both stop in the same 1,107; the other 1,593 finish in both, 564 of them with a
  negative row of this kind. Of the 1,593, 1,585 agree at 1e-11; in the other 8
  a sum of cancelling powers is 1e-15 or smaller where GAMS has EPS (G61).
- **Proof.** Layer 4 at 1e-6 and at 1e-14 relative: VAR_OBJ, RXX, CST_DAM,
  DAM_OBJ, REG_ACOST, CST_PVC and REG_WOBJ on the 20 runs of ten cases (REDUCE
  off and as run: the eight above, `demo12_rptdam`, and demo12_damcur, the case
  of M1.3 change 83, which merges on its own), after the steps that set VAR_COMNET, with the items of
  REG_ACOST, CST_PVC and REG_WOBJ that other reports write taken from
  `final/`: only the damage items are proved here. 1e-14 and not exact: on
  `demo12_rptdam` one record each of CST_DAM and DAM_OBJ differs from GAMS's by
  one unit in the last place, the rounding of `x**y` (G61). The as-run
  reference of demo12_dam is the one made under Windows; the Linux one is incomplete. A
  hand-made dump has a row for each statement.
- **What those runs do not reach**, and `demo12_rptdam` adds: 'DAM' beside
  'DAS' in one region (the ratio of L51), emissions below the base quantity
  without DAM_ELAST 'N', a damage without a base quantity, DAM_STEP 'N',
  DAM_ELAST 'N' of -1, a second currency. Its GAMS reference exists, and both
  variants agree (layer 4, as above).
- **A DAM_COST in a currency its region does not discount in** (G135):
  demo12_damcur has it, with REG2's rows in RXX through REG1's currency, no
  DAM_OBJ and no CST_DAM for them, and emissions that are not negative.
- **What no case reaches**: a marginal of OBJDAM other than 0 before L13;
  negative emissions, which only the small GAMS states and the hand-made dump
  have; the form of a run file's own SOLVEDA 1, run with rpt_dam.mod on small
  states only.
