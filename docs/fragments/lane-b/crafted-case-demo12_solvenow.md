kind: crafted-case
---
+ | `demo12_solvenow/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_solvenow.run`: `demo12.run` with `$SET SOLVE_NOW NO` in place of `$SET SOLVE_NOW YES`. No DD file of its own | M1.5 change 10, 31 Dec 2026: a run with no solve and no reports (solve.mod L22, maindrv.mod L114). The harness's solve and CONVERT runs keep the run's own SOLVE_NOW, so they solve nothing and give no matrix or solution; its pre-solve run is demo12's. Reference still to make |
