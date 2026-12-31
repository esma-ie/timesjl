kind: map-row
---
+ | `maindrv.mod`, `solve.mod`, `initsys.mod` | maindrv.mod L114 (%SOLVE_NOW% NO: L115-131 skipped); solve.mod L22 (L23-45 skipped); initsys.mod L178 | `src/run.jl` (`run_solve_now`, `solve_now_copy`, `run_model`) | M1.5 (10) | done: with the run's own SOLVE_NOW NO, read as maindrv.mod sees it, `run_model` generates the model and does not solve; no solution, no base prices | unit tests (`test/unit/test_m15_solvenow.jl`) on demo12 and the crafted case demo12_solvenow; no GAMS reference yet |
