kind: request
target: docs/m15-plan.md
---
For the merge of M1.5 change 18 with change 25: `switch_table`
(`src/dd/controls.jl`) must keep the form of VAR_UC as `run_switches` does
now. In its loop, after the TIMESED line:
`k == "VAR_UC" && (sw[VAR_UC_SCOPE] = scoped ? "SET" : "SETGLOBAL")`.
The test set "the form of the run file's line" in
`test/unit/test_m15_var_uc.jl` fails when the merge loses it.

The licence level is not in the run file, so `switch_table` and `run_switches`
cannot read it there: the table must carry it too. `run_model` adds it after
`run_switches` (`sw[LICENCE_LEVEL] = string(g.licencelevel)` when it is not
0), for initmty.mod L448. A `switch_table` made from the compiled run has it
in `g.licencelevel` and must write the same key, or `run_model` must keep its
line. The test set "the licence level of run_model" in the same file fails
when the merge loses it.

Four more points for change 18 (plan-q41 b), all from `run_switches` and not
coded in change 25. The last two were found by reading the source; no GAMS run
is behind them:
- The place of the line. In a stepped run without UC_TIME or UC_UCN data a
  `$SETGLOBAL VAR_UC NO` after `$BATINCLUDE initmty.mod` replaces the YES of initmty.mod L447, and GAMS
  stops at solve.stp L14 (G132); TIMES.jl reads every line as if it stood
  before the include, takes YES and runs. At licence level 2, without TIMESTEP
  and without UC_TIME or UC_UCN data, the same line replaces the YES of L448
  and GAMS has the typed rows; TIMES.jl has the slack form, with no message.
  A `$SET VAR_UC NO` has one meaning in both places, in GAMS and in TIMES.jl:
  a stop in a stepped run, the typed rows in any other.
- `$IF NOT SET VAR_UC $SET VAR_UC YES` (an assignment behind a `$IF`) is not
  read: GAMS has the slack form, TIMES.jl the typed form, until change 18.
  Before change 25 such a run with user constraints was refused; now it runs,
  with the typed rows and no message.
- Lines `run_switches` misreads (read, not run). It reads the run file alone
  and skips only lines that start with `*`. So a `$SETGLOBAL VAR_UC` in a file
  the run file includes is not seen: with YES there GAMS has the slack form,
  and TIMES.jl, which reads VAR_UC as not set, the typed rows. And a line
  inside an `$ONTEXT` ... `$OFFTEXT` block, which GAMS skips as a comment, is
  taken as a setting: a `$SET VAR_UC NO` there gives the typed rows where GAMS
  has YES from UC_TIME or UC_UCN data, or from a `$SETGLOBAL VAR_UC YES` of
  the run file. Before change 25 a run with user constraints was refused when
  the value read was not YES; now it takes the typed rows with no message.
- The place of the TIMESTEP line (read, not run). Set after
  `$BATINCLUDE initmty.mod`, it comes too late for initmty.mod L446-447, and
  maindrv.mod L38 sets STEPPED without VAR_UC. Unless the run file, licence
  level 2 or UC_TIME or UC_UCN data give YES, GAMS stops at solve.stp L14;
  TIMES.jl takes YES and runs.
