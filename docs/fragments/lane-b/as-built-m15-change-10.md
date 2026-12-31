kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 10 as built (31 Dec 2026)

The run option SOLVE_NOW NO (#223 d1), in `src/run.jl`. The source names
SOLVE_NOW in four lines (TIMES v4.9.8):

| GAMS line | Text | What it does | TIMES.jl |
| --- | --- | --- | --- |
| initsys.mod L178 | `$ SET SOLVE_NOW     YES` | a `$SET` inside initsys.mod: gone when that file ends (G62), so maindrv.mod sees no SOLVE_NOW unless the run sets one | nothing to do: a run that sets none is solved |
| solve.mod L22 | `$  IF '%SOLVE_NOW%'==NO  $GOTO NO_SOLVE` | with NO, L23-45 are not compiled: no SOLVE statement (L34, L37), no check of the solve (L41), no www_out.cgi (L44). L12-18 run: pp_clean.mod, the option file number, MODELSTAT 0 | `run_model` does not solve |
| maindrv.mod L114 | `$   IF %SOLVE_NOW% == NO     $GOTO SKIPTOEND` | with NO, L115-131 are not compiled: the reports (rptmain.mod, L120), the base prices (wrtbprice.mod, L121-122), the renaming of the saved point (spoint.mod with 0, L123), the error checks after the reports (L128-129) | `run_model` ends after the model is generated: no `solution/`, no base price folder |
| solve.stp L15 | `$IF NOT %RPOINT%==NO $SET SOLVE_NOW NO` | under RPOINT, maindrv.mod L105 jumps to the reports past L113 and L114, so solve.stp is then reached only from rpt_ext.msa L23 (MACRO MSA) | RPOINT and MACRO are refused |

Both tests are `$IF`, case-exact: `No` and `no` are not NO, and the run is
solved. Everything before L114 runs with NO as without: the
preprocessing, the coefficients, the equation declarations, the MODEL
statement, the bounds, the QA checks and their log (pp_qack.mod, L97), the
error checks of L102-103 and spoint.mod with 1 (L104).

The other solve files reach solve.mod L22 too. solve.stp L294 includes it
once per step, so a stepped run with NO goes through its loop without a
solve; solve.stc includes it at L52, L84, L101 and L106. rpt_ext.ecb L67
includes solve.mod again and rpt_ext.msa L23 includes solve.stp: both are
report extensions, included from rptmain.mod L43, inside the reports that
L114 skips.

How TIMES.jl reads the run's value. `run_model` has always compiled a
copy of the run file with its own `$SET SOLVE_NOW NO` before maindrv.mod,
which hides the run's own. The copy (`solve_now_copy`) now includes a
small file first, `tjl_solve_now.inc`, written to the output folder. It
sets the global TJL_RUN_SOLVE_NOW empty, then:
`$IF SET SOLVE_NOW $SETGLOBAL TJL_RUN_SOLVE_NOW '%SOLVE_NOW%'`. An included
file sees what maindrv.mod, included from the same place, sees: the run
file's `$SET`, else a global, and not the run file's `$SETLOCAL` (G62).
`run_solve_now` reads that global after the compile, and `run_model`
solves only when it is not exactly `NO`. It does not use `run_switches`,
so the forms `run_switches` reads otherwise than GAMS (change 18) are
right here: a `$SETLOCAL`, a line behind a false `$IF`, a `$SETGLOBAL` in
a DD file. The input dump does not hold the new global.

With NO, `run_model` returns `status = :generated` and `ok = true`
whatever its `solve` keyword says; a stepped run returns `:stepped`, as
with `solve=false`. TIMES.jl generates the model under NO. GAMS does not:
it generates a model only at a SOLVE statement. The model is the one a
solve would get.

Left as it was:
- MIXLP, NONLP and SOLMIP YES stay refused under the run's own SOLVE_NOW
  NO, wider than GAMS, which jumps over the lines that read them
  (`controls_unported`, `src/dd/controls.jl`). Only the docstring changed.
- `scripts/m13_gate.jl --from-dd` compiles the harness's copy of the run
  file, in which the harness has replaced the run's SOLVE_NOW line. It does
  not read the run's own value.
- A run with SOLVE_NOW NO whose STAGES is not exactly YES (SENSIS sets
  `Yes`): GAMS stops at compile time, TIMES.jl generates the model (U32).
- Under NO the option file is still looked for and read, and a stop raised
  while the model is generated still ends the run; GAMS under NO does
  neither. A stepped run returns before any model is generated.

The documentation (Part III, Table 11, "Debug Switches") says of SOLVE_NOW
NO: "Only check the input data and compile the source code, but do not
solve the model." The code agrees. The text does not say that the reports
are skipped as well. No D row.

The crafted case is `demo12_solvenow`: demo12.run with `SOLVE_NOW NO` in
place of `SOLVE_NOW YES`.

Check: unit tests (`test/unit/test_m15_solvenow.jl`). They read the run's
value in nineteen forms; run the crafted case (generated, not solved, no
solution folder, the rows and columns of fixture demo12_red, the same row
and column names and the same QA log as demo12 run with `solve=false`);
run demo12 with `SOLVE_NOW No` (solved, to demo12's optimum); and run a
stepped case with NO (no step solved). Against GAMS's reference of plain
demo12 (v4.9.8, as run), which is the same model: the crafted case's input
dump (823 sets and parameters), its model (layer 2, 1e-9) and its QA log
are equal. No GAMS run of the crafted case itself exists yet.
