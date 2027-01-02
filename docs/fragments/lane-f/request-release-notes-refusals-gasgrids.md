kind: request
target: docs/m13-plan.md
---
For docs/release-notes.md, when its tables of refusals are generated again on `main`: the two
rows of `gasgrids_unported` ("GG_PP has data: pressure points, a MIP" and "gas grids with
%SOLMIP% YES: binary VAR_GG_Y") are out of date. What is left is in the header of
`gasgrids_unported` (src/ext/vda/gasgrids.jl): three stops.
