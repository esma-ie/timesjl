kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 20 as built (2 Jan 2027)

par_uc.rpt L10-29 and rptlite.rpt L161-164 (`src/report/par_uc.jl`,
`par_uc!`, `par_uc_rptlite!`, step `PAR_UC_STEP`, not yet in `RPT_STEPS`; it
runs after every step of rptmisc.rpt and before rptlite.rpt L168).

- **What it does.** With %VAR_UC% not YES the user constraints are rows
  without slack variables, and PAR_UCSM takes their marginals: EQE_UC* (FX),
  then EQG_UC* (LO), then EQL_UC* (UP), each later one over the earlier
  where its marginal is a value or EPS. The rows with a region and a period
  are undiscounted with `1/COEF_PVT`, not with R_DF; the others are not.
- **How the state learns %VAR_UC%.** Through `rptmisc_var_uc`, as change 13:
  UC_RHSMAP has five indices under YES and six otherwise (eqmain.mod
  L206-208, after the last line that sets %VAR_UC%). The run file's line is
  not asked. In a reference folder it is GAMS's own symbol in `postsolve/`;
  in a run of TIMES.jl it is `uc_setup`'s, which follows `var_uc` (M1.5
  change 25), also when the set is empty. The state from a TIMES.jl solve
  (row 18) does not exist yet. It has to carry UC_RHSMAP with its dimension,
  and to declare all 33 rows EQE_UC\*, EQG_UC\* and EQL_UC\*, PAR_UCSM,
  PAR_RTUS and PAR_URTS, also where they are empty: a solution written by
  TIMES.jl today leaves out a row family without a member. A state without one
  of these stops (`KeyError`), as change 13 does for UC_RHSMAP.
- **Exactly one writer of PAR_UCSM**: change 13 under YES, this one otherwise.
  Stepped and stochastic runs are YES.
- **An absent or EPS COEF_PVT** is GAMS's division by zero, and stops with a
  `DomainError` in the same states as GAMS: absent where there is an entry to
  undiscount, EPS anywhere. COEF_PVT is a sum of discount factors
  (coef_obj.mod L64), and no reference has either.
- **The arguments.** S and `'1',` (a run file with SOLVEDA 1) are translated.
  The legacy report's FXM, LOM and UPM (rptmain.rpt L255-257; refused,
  m16-q6) are the argument `suffix`; nothing calls them.
- **Proof.** Layer 4 at 1e-6 and exact: PAR_UCSM, PAR_RTUS and PAR_URTS on the
  6 runs of demo12_ucnoslk, demo12_ucnot and demo12_ucyes, from `postsolve/`
  (CPLEX). HiGHS has no `postsolve/`: there the state is `final_highs/`
  without its PAR_UCSM, since the reports change none of the symbols the step
  reads (checked on the CPLEX runs); exact as well. On 16 runs with
  %VAR_UC% YES the step writes nothing. par_uc.rpt itself, included in a
  small GAMS program after 300 random small states, in the forms with SM, with
  S and `'1',`, and with FXM, LOM and UPM: equal exactly (88,048 records, 25,871
  of them EPS). With absent or EPS divisors, 400 states: the same 339 stop, and the
  other 61 are equal. The rule for EPS was found on an earlier set of 300 such
  states (4 differed); the 400 were drawn after the correction. INF, NA and
  UNDF marginals were not tried.
- **Line by line.** Lines are numbered as in par_uc.rpt.

  | Line | A marginal (value or EPS) in a reference | Otherwise |
  | --- | --- | --- |
  | L12, L14, L18 with L22 | EQE: demo12_ucnoslk | EQG, EQL: random states; demo12_rptucn |
  | L13 | EQE: all three | the same |
  | L15, L16 | none | random states; demo12_rptucn for EQG, EQL |
  | L19 with L23 | EQE: demo12_ucnoslk; EQL: all three | EQG: the same |
  | L20 with L23 | EQE: demo12_ucnoslk; EQL: demo12_ucnot, and EPS in demo12_ucyes | EQG: the same |
  | L24 with L28 | EQE: demo12_ucnoslk; EQG: all three | EQL: the same |
  | L25, L26 with L28 | EQE: demo12_ucnoslk | EQG, EQL: the same |
  | L21, L27, L29 | all three (the scratch symbols end empty) | |
  | L10-11 | declarations | |

  Two rows at one entry (static and dynamic, two levels of TSL, or a LO and a UP
  row both with a marginal) are in no reference: random states and the
  hand-made dump only. The first does not come from TIMES data (ppmain.mod
  L1177).
- **The crafted case** `demo12_rptucn`: one LO and one UP row that bind in each
  of the eleven families (all 22 have a marginal in TIMES.jl's own solve from
  the DD files with HiGHS), and one constraint with LO and UP of the same value,
  of which only the LO row has a marginal there: it does not prove the order of
  the includes. Its GAMS reference is still to be made.
- rptlite.rpt L158, just before these lines, is row 15's.
