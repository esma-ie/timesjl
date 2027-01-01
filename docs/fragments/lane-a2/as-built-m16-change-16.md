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
  `DomainError`. EQ_DAMAGE keeps the emissions at or above 0, so it takes a
  damage kept out of the model (a DAM_STEP 'N', or %DAMAGE% NO).
- **Proof.** Layer 4 at 1e-6 and exact: VAR_OBJ, RXX, CST_DAM, DAM_OBJ,
  REG_ACOST, CST_PVC and REG_WOBJ on the 16 runs of the eight cases (REDUCE off
  and as run), after the steps that set VAR_COMNET, with the items of
  REG_ACOST, CST_PVC and REG_WOBJ that other reports write taken from
  `final/`: only the damage items are proved here. The as-run reference of
  demo12_dam is the one made under Windows; the Linux one is incomplete. A
  hand-made dump has a row for each statement.
- **What those runs do not reach**, and `demo12_rptdam` adds: 'DAM' beside
  'DAS' in one region (the ratio of L51), emissions below the base quantity
  without DAM_ELAST 'N', a damage without a base quantity, DAM_STEP 'N',
  DAM_ELAST 'N' of -1, a second currency. Its GAMS reference is to be made;
  until then these rest on the hand-made dump.
- **What no case reaches**: a marginal of OBJDAM other than 0 before L13; a
  DAM_COST in a currency its region does not discount in (L16 puts the row
  in RXX when any region discounts in that currency: G135, a small GAMS
  program); the form of a run file's own SOLVEDA 1.
