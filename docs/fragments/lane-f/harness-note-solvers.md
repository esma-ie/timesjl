kind: harness-note
---
- The solver of a run (harness 0.3.13, 1 Jan 2027): every GAMS run names its solver as `LP=`, `MIP=` and `RMIP=` on the command line, and the manifest records them (`runs.<run>.solvers`). `LP=` alone does not choose the solver of a MIP; harness 0.3.12 set it from a hook (`OPTION MIP`, `equ_ext.tjlref`), which stays, since an `OPTION MIP` in a run file goes before the command line. No file of the TIMES source solves an RMIP (`solve.mod` L24-33). For an LP reference the two parameters and the record are the only changes.
