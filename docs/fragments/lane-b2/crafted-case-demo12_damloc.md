kind: crafted-case
---
+ | `demo12_damloc/` | `demo12_dam/` | `demo12_damloc.run`: `demo12_dam.run` with the line `$SETLOCAL DAMAGE NO` before the include of maindrv.mod. It reads `dam.dd` from `demo12_dam/` | M1.5 change 18, 31 Dec 2026: the files maindrv.mod includes do not see the run file's `$SETLOCAL` (G62), so the damage costs stay in the objective: the model of demo12_dam. Reference to make once M1.5 change 9 (DAMAGE NO) is merged |
