kind: request
target: docs/m13-plan.md
---
For change 76 (the solve loops of solve.stc): bnd_ucv.mod L56 leaves the file
for the include of bndmain.mod, so L58-75 and L77-96 run only from solve.stc
L77 and L43. Change 74d did not translate them, nor the bounds solve.stc sets
itself (L45-46, L97-98). The same search found two more places with the
uncertain bounds, outside the bnd_*.mod files and not translated here:
sensis.stc L23-27 (the cumulative bounds of a SENSIS run) and solve.stp L69 and
L186-191 (S_CAP_BND, S_FLO_CUM and S_COM_CUM in a stepped STAGES run).
