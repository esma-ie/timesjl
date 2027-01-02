kind: status
---
- 2 Jan 2027: M1.7 change 3: gas grids with pressure points (GG_PP;
  gasgrids.vda L30-32, L62-81, L88-93, L106-108, L126, L145-206, v4.9.8), a
  mixed-integer model: the direction of flow VAR_GG_Y is binary, and a
  pipeline with points has the rows EQ_GG_WEYMTX in place of the stepped ones.
  gasgrids.vda itself was run by GAMS on 160 random grids: every data
  statement agrees at 1e-12 (326,493 records), and every row, column, bound
  and type at 1e-11 on the 153 grids GAMS makes a matrix for. The comparison
  showed a fault of change 61, corrected here: a grid node without a density
  (GG_DENS) takes that of another node of its grid (L35). Explicit zeros (EPS)
  in the GG_* data are now kept as GAMS keeps them. The crafted case
  demo12_ggpp solves to a zero gap with HiGHS; its GAMS reference is still to
  be made. The 67 order fingerprints are unchanged.
