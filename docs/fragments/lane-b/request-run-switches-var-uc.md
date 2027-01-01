kind: request
target: docs/m15-plan.md
---
For the merge of M1.5 change 18 with change 25: `switch_table`
(`src/dd/controls.jl`) must keep the form of VAR_UC as `run_switches` does
now. In its loop, after the TIMESED line:
`k == "VAR_UC" && (sw[VAR_UC_SCOPE] = scoped ? "SET" : "SETGLOBAL")`.
The test set "the form of the run file's line" in
`test/unit/test_m15_var_uc.jl` fails when the merge loses it.

Two more points for change 18 (plan-q41 b), both from `run_switches` and not
coded in change 25:
- The place of the line. In a stepped run a `$SETGLOBAL VAR_UC NO` after
  `$BATINCLUDE initmty.mod` replaces the YES of initmty.mod L447, and GAMS
  stops at solve.stp L14 (G132); TIMES.jl reads every line as if it stood
  before the include, takes YES and runs. A `$SET VAR_UC NO` stops in both
  places, in GAMS and in TIMES.jl.
- `$IF NOT SET VAR_UC $SET VAR_UC YES` (an assignment behind a `$IF`) is not
  read: GAMS has the slack form, TIMES.jl the typed form, until change 18.
  Before change 25 such a run with user constraints was refused; now it runs,
  with the typed rows and no message.
