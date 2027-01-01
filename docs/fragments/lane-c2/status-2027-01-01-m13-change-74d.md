kind: status
---
- 1 Jan 2027: M1.3 change 74d, the bounds of a stochastic model (STAGES
  YES): the uncertain capacity bounds (bnd_set.mod L29-33), the uncertain
  cumulative limits (bnd_cum.mod L9) and the slack variables of the user
  constraints with their uncertain right-hand sides (bnd_ucw.mod L12,
  bnd_ucv.mod L37-54, v4.9.8) in `src/ext/stc/bounds.jl`. The bounds of every
  column of GAMS's matrix match at 1e-9 on demo12_stc, stc3, stcext and
  stclam, both variants. A deterministic model is unchanged: the 67 order
  fingerprints are the same. A STAGES run stays refused.
