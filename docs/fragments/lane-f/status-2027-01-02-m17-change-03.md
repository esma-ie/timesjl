kind: status
---
- 2 Jan 2027: M1.7 change 3: gas grids with pressure points (GG_PP;
  gasgrids.vda L30-32, L62-81, L88-93, L106-108, L126, L145-206, v4.9.8), a
  mixed-integer model: the direction of flow VAR_GG_Y is binary, and a
  pipeline with points has the rows EQ_GG_WEYMTX in place of the stepped ones.
  A gas grid in a run that is mixed-integer without points (retirement
  blocks, RCAP_BLK, or GG_PP options alone) is translated too. gasgrids.vda
  itself was run by GAMS on 680 random grids: every data statement agrees at
  1e-12, and every row, column, bound and type at 1e-11 on the 656 grids
  GAMS makes a matrix for. Three faults of change 61 are corrected with it
  (M1.3 change 90). The crafted case demo12_ggpp passes layer 2 at 1e-9, both
  variants, from its DD files. The 67 order fingerprints are unchanged.
