kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 81 as built (1 Jan 2027)

dynslite.vda L114 (v4.9.8), `%MODEL_NAME%.HOLDFIXED=1`: a row whose
variables are all fixed is now checked before `holdfixed!`
(`src/ext/vda/dynslite.jl`) removes it, and the run stops where the row's
constant cannot hold. Before, the row was removed unseen and the run could
end `OPTIMAL` with a constraint broken: on demo12_tsoff, a user constraint
with an FX right-hand side (bnd_ucv.mod fixes its slack) on a capacity that
is fixed too. This is GAMS's own stop, not a new refusal.

- What GAMS 54.6.1 does is G134: an absolute limit of 1e-15 on its own sum,
  and the end of the job at that SOLVE, in a stepped run at that step.
- The limit here is 1e-15 plus the rounding of the row's own terms,
  (n + 16)*eps*(abs(rhs) + sum of abs(term)) for n fixed terms. TIMES.jl
  cannot repeat GAMS's sum: by the time the row exists the constants of a
  side are one number and the order is JuMP's. Of 600 made-up rows of three
  terms and three constants, 300 in each of two written orders, a bare 1e-15
  would have stopped 93 that GAMS lets pass and passed 172 that GAMS stops.
- n*eps*(the sum) is the bound for adding n + 1 numbers in two orders. The
  16 is a choice, not derived: an allowance for the last digits of the
  coefficients and the right-hand side.
- A row beyond 1e-15 and within the rounding is removed with a warning that
  names it. That is the price: GAMS may stop there. The other way round, 2
  of the 600 rows (one case, in both orders) stop here and pass in GAMS: two
  constants of 480,000 had cancelled before the row was made, and their
  rounding cannot be seen any more.
- The message names the rows, the first 20 and the number of the rest, and
  nothing has been removed from the model when it is thrown.
- A free row (=N=) with a fixed variable not at 0 stopped with a MethodError
  here (it has no right-hand side to move the term to). It passes now, as in
  GAMS.

Check (Linux): `test/unit/test_holdfixed_rhs.jl`, on the public fixture
demo12_tsoff with its state changed: the slack-form user constraint and an
ordinary row (EQE_CPT with CAP_BND and NCAP_BND fixed), each and both, and
the same rows with constants that hold; then rows made by hand for each
sense, the limit, rounding, the infinities, a free row, EPS bounds and a
row that keeps a column. The LP of every public fixture is unchanged (the
order fingerprints), and the 14 rows of EQ_ACTRMPC on demo12_tsoff_disp
still pass.

Left as they were: `gconstraint!` tests a row that never had a variable
exactly, where GAMS allows 1e-15; and a variable that is not fixed and whose
terms cancel keeps its row here, where GAMS drops the row (and checks it).
