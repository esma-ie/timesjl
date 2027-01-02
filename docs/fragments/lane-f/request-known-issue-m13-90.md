kind: request
target: docs/m13-plan.md
---
For docs/release-notes.md (which the fragments tool cannot name as a target), "### Known
issues", under "**The model**" (list of the tag v27.0.0; M1.3 change 90 corrects it):

- Gas grids (`GG_KGF` data): if a node has no `GG_DENS` while another node of its grid
  has one, the pressure and flow rows of that pipeline end are missing. Explicit zeros
  in `GG_*` data can also be treated differently from GAMS. The results can then be
  wrong without a message (0.17 % on the total cost of a test case). What to do: give
  `GG_DENS` for every node of the grid, and leave out zeros.
