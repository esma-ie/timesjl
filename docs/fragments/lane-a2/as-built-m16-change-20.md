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
  (coef_obj.mod L64), and no reference has either (G34, G166).
- **The arguments.** S and `'1',` (a run file with SOLVEDA 1) are translated.
  The legacy report's FXM, LOM and UPM (rptmain.rpt L255-257; refused,
  m16-q6) are the argument `suffix`; nothing calls them.
- **Proof.** Layer 4 at 1e-6 and exact: PAR_UCSM, PAR_RTUS and PAR_URTS on the
  8 runs of demo12_ucnoslk, demo12_ucnot, demo12_ucyes and demo12_rptucn (REDUCE
  off and as run), from `postsolve/` (CPLEX). HiGHS has no `postsolve/`: there the state is `final_highs/`
  without its PAR_UCSM, since the reports change none of the symbols the step
  reads (checked on the CPLEX runs); exact as well. On 16 runs with
  %VAR_UC% YES the step writes nothing. par_uc.rpt itself, included in a
  small GAMS program after 300 random small states, in the forms with SM, with
  S and `'1',`, and with FXM, LOM and UPM: equal exactly (88,048 records, 25,871
  of them EPS). With absent or EPS divisors, 400 states: the same 339 stop, and the
  other 61 are equal. The rule for EPS was found on an earlier set of 300 such
  states (4 differed); the 400 were drawn after the correction. INF, NA and
  UNDF marginals were not tried.
- **Line by line.** Lines are numbered as in par_uc.rpt; "the three" are
  demo12_ucnoslk, demo12_ucnot and demo12_ucyes. demo12_rptucn has a marginal
  that is a value in all eleven EQG_UC\* and all eleven EQL_UC\*, in both
  variants and with both solvers, and none in an EQE_UC\*.

  | Line | EQE: a marginal (value or EPS) in | EQG in | EQL in |
  | --- | --- | --- | --- |
  | L12, L14, L18 with L22 | demo12_ucnoslk | demo12_rptucn | demo12_rptucn |
  | L13 | the three | demo12_rptucn | demo12_rptucn |
  | L15, L16 | no reference: random states | demo12_rptucn | demo12_rptucn |
  | L19 with L23 | demo12_ucnoslk | demo12_rptucn | the three, demo12_rptucn |
  | L20 with L23 | demo12_ucnoslk | demo12_rptucn | demo12_ucnot, demo12_ucyes (EPS), demo12_rptucn |
  | L24 with L28 | demo12_ucnoslk | the three, demo12_rptucn | demo12_rptucn |
  | L25, L26 with L28 | demo12_ucnoslk | demo12_rptucn | demo12_rptucn |

  L10-11 are declarations. L21, L27 and L29 run in all four cases: the scratch
  symbols end empty.
- **What no reference proves.** The order of the three includes (EQE, EQG,
  EQL), and with it which of a LO and a UP row at one entry is kept: no
  reference has a marginal in both. Nor two rows of one include at one entry:
  static and dynamic (which does not come from TIMES data, ppmain.mod L1177),
  or two levels of TSL. These rest on GAMS's own par_uc.rpt on the random
  states and on the hand-made dump.
- **The crafted case** `demo12_rptucn`: one LO and one UP row that bind in each
  of the eleven families, and the constraint LU_UCRT with LO and UP of the same
  value. In the GAMS reference, as in TIMES.jl's own solve, only the LO row of
  LU_UCRT has a marginal (EQG_UCRT; none in EQL_UCRT), in both variants and with
  both solvers, so it does not prove the order of the includes. The reference
  (GAMS 54.6.1, 2 Jan 2027, REDUCE off and as run) passes layers 1 to 3 from
  the DD files and from the input dump.
- rptlite.rpt L158, just before these lines, is row 15's.
