kind: status
---
- 31 Dec 2026: M1.5 change 10: the run option SOLVE_NOW NO (#223 d1;
  solve.mod L22, maindrv.mod L114): `run_model` reads the run's own value
  as maindrv.mod would see it (`run_solve_now`, `src/run.jl`) and, with NO,
  ends after the model is generated, with no solve, no solution and no
  base prices. Crafted case demo12_solvenow; unit tests only, its GAMS
  reference is still to make.
