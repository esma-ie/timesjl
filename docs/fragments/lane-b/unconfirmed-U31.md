kind: unconfirmed
---
+ | U31 | Run options: SOLVE_NOW set with quotes, `$SET SOLVE_NOW 'NO'` (M1.5 change 10) | The DD reader takes the quotes off a quoted `$SET` value (`gsetvalue`, `src/dd/compile.jl`), so `run_solve_now` (`src/run.jl`) reads NO and `run_model` does not solve. Whether GAMS's `$IF %SOLVE_NOW% == NO` (maindrv.mod L114) and `$IF '%SOLVE_NOW%'==NO` (solve.mod L22) hold for that value was not run. | A small GAMS file with both tests and `$log`, GAMS 54. |
