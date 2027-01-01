kind: request
target: docs/m13-plan.md
---
For change 76 (the solve loops of solve.stc): bnd_ucv.mod L56 leaves the file
for the include of bndmain.mod, so L58-75 and L77-96 run only from solve.stc
L77 and L43. Change 74d did not translate them, nor the bounds solve.stc sets
itself (L45-46, L97-98).
