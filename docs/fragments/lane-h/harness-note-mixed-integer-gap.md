kind: harness-note
---
- The relative gap of a mixed-integer solve (harness 0.3.12, 1 Jan 2027; plan-q38). In the TIMES source only
  `initmty.etl` L9 sets OPTCR (0.000001; v4.9.8); every other mixed-integer run takes GAMS's default, 1e-4 in
  GAMS 54. Order of precedence, checked with a small program on GAMS 54.6.1: GAMS command line, then
  `OPTION OPTCR`, then the model attribute, then the solver option file (`epgap`, `mip_rel_gap`), the last one
  winning. `equ_ext.tjlref` therefore sets `OPTION OPTCR = 0` after the run file's own options, in
  mixed-integer runs only and not under ETL, and the harness reads the gap in force from the solver's log
  (the model attribute reads NA unless the model sets it). CPLEX and GAMS/HiGHS print a gap there only when it is
  not their own default, 1e-4 relative and 1e-6 absolute for both. With OPTCR and OPTCA at 0 both lines are
  there, at every SOLVE of a loop too; an absolute gap of 1e-6 (`epagap`, `mip_abs_gap`, `OPTION OPTCA`) leaves no
  line, so a gap that is not shown is CHECK. `OPTION SOLPRINT=SILENT` leaves the SOLVE SUMMARY out of the
  listing, so a mixed-integer run whose SOLVE SUMMARYs are not as many as the solver calls of its log is CHECK.
  In a mixed-integer reference a solve run without the record of its gap and solver (kept by a `--only` pass from
  harness 0.3.11 or earlier) is CHECK. Under ETL an absolute gap above 0 is recorded and not judged.
  `LP=<solver>` on the command line does not choose the solver of a MIP: GAMS ran its default MIP solver, CPLEX, with `LP=HIGHS` and with `LP=CONVERT` (then no
  matrix is written). `equ_ext.tjlref` therefore also sets `OPTION MIP = %gams.lp%`, under ETL too, where
  solve.mod L24-33 gives the type MIP. An MINLP or NLP run keeps GAMS's own choice of solver; an MINLP run is
  then CHECK, because the harness compares the solver that ran with the one asked for.
