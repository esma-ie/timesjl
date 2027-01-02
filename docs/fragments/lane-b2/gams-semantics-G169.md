kind: gams-semantics
---
+ | G169 | How GAMS scopes MAXSOW, GAMS 54.6.1 (1 Jan 2027, small programs). `$SET MAXSOW 3` in the run file: L38 acts (the labels BOH and 1 to EOTIME come first after those already there) and the local value hides the global of L107, so ALLSOW has 3 elements. `$SETGLOBAL MAXSOW 3`: L38 acts, L107 replaces the value, ALLSOW has 96. `--MAXSOW=3` on the command line: as the `$SET`. Not set: no L38, 96. | initsys.mod L38, L107-108 (`src/dd/compile.jl`; `test/unit/test_m15_options.jl`; crafted case demo12_optsow; M1.5 change 17). |
