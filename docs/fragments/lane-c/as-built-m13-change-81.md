kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 81 as built (1 Jan 2027)

dynslite.vda L114 (v4.9.8), `%MODEL_NAME%.HOLDFIXED=1`: a row whose
variables are all fixed is now checked before `holdfixed!`
(`src/ext/vda/dynslite.jl`) removes it, and the run stops where the row's
constant misses by more than 1e-6. Before, the row was removed unseen and
the run could end `OPTIMAL` with a constraint broken: on demo12_tsoff, a
user constraint with an FX right-hand side (bnd_ucv.mod fixes its slack) on
a capacity that is fixed too.

- What GAMS 54.6.1 does is G134: an absolute limit on its own sum, 1e-15 by
  default (the model attribute `tolInfeas` not set; TIMES v4.9.8 never sets
  it), and the end of the job at that SOLVE, in a stepped run at that step.
- The limit here is TIMES.jl's own: above 1e-6, absolute, the run stops;
  above 1e-15 and up to 1e-6 the row is removed with a warning that names
  it. 1e-6 is where CPLEX would have refused the row had it stayed; HiGHS
  would at 1e-7. The larger is taken: CPLEX is the reference solver, and a
  run that it accepts must not stop here.
- **Limit 1, not GAMS's behaviour: by default GAMS stops from 1e-15 on,
  TIMES.jl goes on with a warning up to 1e-6.** TIMES.jl cannot repeat
  GAMS's sum: the constants of both sides are one number before the row reaches
  `holdfixed!`. In EQL_CPT and EQG_CPT (eqcpt.mod L18-27) CAP_BND 2838.5,
  NCAP_PASTI 2831.2 and a VAR_NCAP fixed at 7.3 miss by 1.8e-13 here and
  hold in GAMS. An allowance computed from the row that is left (the first
  version of this change) stopped such runs, so the limit is fixed.
- **Limit 2, not GAMS's behaviour: a row whose only free variable has an EPS
  coefficient is checked too.** Its JuMP row has no such term. Above 1e-6
  TIMES.jl stops with its own message, where GAMS keeps the row and the
  solver reports the model infeasible; up to 1e-6 the row is removed.
- No feasible row stops below very large numbers. 3000 constructed capacity
  rows (constants on both sides, one to two past and one to two new
  vintages, capacities up to 500,000), run in GAMS and here: of the 1705
  that GAMS passes, 1365 are removed silently, 340 with a warning and none
  stops. Of the 1295 that GAMS stops, 397 stop here (every row that misses
  by more than 1e-6), 822 are warned of and 76 removed silently.
- Rounding stays below 1e-6 while the absolute values of a row's n constants
  and terms add up to less than 9e9/(n + 2): 7.5e8 for ten numbers. Made-up
  rows of two and of five capacities that hold on paper missed by up to 7.7e-7
  with capacities up to 1e9, and by more than 1e-6 with capacities up to
  1e10. A run that GAMS solves can still stop beyond that size, on a row of
  limit 2 when the solver's feasibility tolerance is set wider than 1e-6, and
  on any all-fixed row when a run sets `tolInfeas` above 1e-6, which TIMES.jl
  does not read.
- The message names the rows, the first 20 and the number of the rest. All
  rows are checked before anything is changed: a stop leaves the model as it
  was, its right-hand sides too.
- A free row (=N=) with a fixed variable not at 0 stopped with a MethodError
  here (it has no right-hand side to move the term to). It passes now, as in
  GAMS.

Check (Linux): `test/unit/test_holdfixed_rhs.jl`, on the public fixture
demo12_tsoff with its state changed: the slack-form user constraint and an
ordinary row (EQE_CPT with CAP_BND and NCAP_BND fixed), each and both, and
the same rows with constants that hold; EQL_CPT and EQG_CPT with CAP_BND and
NCAP_PASTI, through `generate!`; then rows made by hand for each sense, the
two limits, rounding, the infinities, a free row, EPS bounds, an EPS
coefficient, more than 20 rows, a second call after a stop and a row that
keeps a column. The LP of every public fixture is unchanged (the order
fingerprints), and the 14 rows of EQ_ACTRMPC on demo12_tsoff_disp still
pass.

Left as it was: `gconstraint!` tests a row that never had a variable
exactly, where GAMS by default allows 1e-15.
