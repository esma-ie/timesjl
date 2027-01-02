kind: status
---
- 2 Jan 2027: M1.3 change 74f, the grids in a stochastic model (STAGES YES):
  the variables of powerflo.vda are declared with the SOW index (L209-211,
  v4.9.8), which the rows, the bounds and the costs of the power-flow grid
  needed. The gas grid of gasgrids.vda has no rows in such a run: GAMS clears
  GG_KGF (init_ext.vda L133), confirmed with GAMS 54. New crafted
  cases: demo12_stcgrid (the phase-angle rows), whose whole LP equals GAMS's in
  both variants at 1e-9, and demo12_stcptdf (the PTDF rows), whose GAMS
  reference is to be made (U60). A STAGES run stays refused.
