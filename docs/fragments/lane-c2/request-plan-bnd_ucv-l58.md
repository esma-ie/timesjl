kind: request
target: docs/m13-plan.md
---
For change 76 (the solve loops of solve.stc): bnd_ucv.mod L56 leaves the file
for the include of bndmain.mod, so L58-75 run only from solve.stc L77 and
sensis.stc L20, and L77-96 only from solve.stc L43. Change 74d did not translate them, nor the bounds solve.stc sets
itself (L45-46, L97-98). The same search found two more places with the
uncertain bounds, outside the bnd_*.mod files and not translated here:
sensis.stc L20-27 (the bounds of a SENSIS run, set for each SOW: the user
constraints L20, S_CAP_BND L21, the cumulative limits L23-27) and solve.stp L69 and
L186-191 (S_CAP_BND, S_FLO_CUM and S_COM_CUM in a stepped STAGES run).
