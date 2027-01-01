kind: harness-note
---
- The relative gap of a mixed-integer solve (harness 0.3.12, 1 Jan 2027; plan-q38). In the TIMES source only
  `initmty.etl` L9 sets OPTCR (0.000001; v4.9.8); every other mixed-integer run takes GAMS's default, 1e-4 in
  GAMS 54. Order of precedence, checked with a small program on GAMS 54.6.1: GAMS command line, then
  `OPTION OPTCR`, then the model attribute, then the solver option file (`epgap`, `mip_rel_gap`), the last one
  winning. `equ_ext.tjlref` therefore sets `OPTION OPTCR = 0` after the run file's own options, in
  mixed-integer runs only and not under ETL, and the harness reads the gap in force from the solver's log
  (the model attribute reads NA unless the model sets it). `LP=<solver>` on the command line does not choose
  the solver of a MIP: GAMS ran its default MIP solver, CPLEX, with `LP=HIGHS` and with `LP=CONVERT`.
