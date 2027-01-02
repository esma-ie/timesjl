kind: request
target: docs/m13-plan.md
---
For docs/release-notes.md (which the fragments tool cannot name as a target), "### Known
issues", under "**The model**" (list of the tag v27.0.0; M1.3 change 90 corrects it):

- Gas grids (`GG_KGF` data): if a node has no `GG_DENS` while another node of its grid
  has one, the pressure and flow rows of that pipeline end are missing. Explicit zeros in
  `GG_*` data can be treated differently from GAMS. Both can make the results wrong without
  a message (0.17 % on the total cost of a test case). If no pipeline can have a pressure drop,
  one with linepack (`GG_KLP`) keeps trade rows (`EQ_IRE`) that GAMS deletes; its flow is then
  0 in both. What to do: give `GG_DENS` for every node of the grid, leave out zeros, and give
  `GG_PRBD` bounds that allow a drop: for one pipeline at least, the highest pressure at
  its start (times `GG_GAMMA`, if above 1) is above the lowest at its end.
