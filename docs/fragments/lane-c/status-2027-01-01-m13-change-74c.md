kind: status
---
- 1 Jan 2027: M1.3 change 74c, the objective of a stochastic model (STAGES
  YES): the uncertain investment cost (eqobjinv.mod L296-299), the uncertain
  commodity tax (eqobjvar.mod L48) and the stochastic objective (eqobj.mod
  L76-98, L103-125, v4.9.8) in `src/ext/stc/eq_obj.jl`. With it TIMES.jl
  makes every row and column of GAMS's matrix on demo12_stc, stc3, stclam and
  stcext, both variants, at 1e-9 by name; the bounds of the columns are not
  compared yet (change 74d). A STAGES run stays refused.
