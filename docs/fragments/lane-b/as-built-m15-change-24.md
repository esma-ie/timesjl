kind: as-built
target: docs/m15-plan.md
before: ## Change 9 as built (30 and 31 Dec 2026)
---
## Change 24 as built (31 Dec 2026)

SOLVE_NOW NO in a stochastic run (m15-q1). TIMES.jl refuses the run where
TIMES v4.9.8 on GAMS 54.6.1 does not compile it with NO and does compile it
with YES. That is two kinds of run, not every stochastic run.

What GAMS does (compile-only runs, GAMS 54.6.1 on Linux, 31 Dec 2026, of
demo12_sensis, demo12_stc and demo12_spines with their SOLVE_NOW line and
their stochastic switch changed; each form with YES and with NO):

| Run | With SOLVE_NOW YES | With SOLVE_NOW NO | TIMES.jl |
| --- | --- | --- | --- |
| SENSIS YES, also with STAGES YES | compiles | 6 errors 141, first at eqobjvar.rpt L104, through rptlite.rpt L149, solve.stc L56, maindrv.mod L113 | refused (case 1) |
| SENSIS YES with STEPPED set and no TIMESTEP (FIXBOH, initmty.mod L445; or the run's own STEPPED, any value but `+`) | compiles | 4 errors 141, first at rptmisc.rpt L31, through rptlite.rpt L156, solve.stc L56, solve.stp L294, maindrv.mod L113 | refused (case 1, its own message) |
| SENSIS YES with TIMESTEP (also STAGES YES with TIMESTEP), no SPINES | error 343 at solve.stp L13 | the same | not this refusal's |
| SENSIS YES with the run's own STEPPED `+` and no TIMESTEP | errors 66, 256, 257 at the SOLVE statements (solve.mod L37) | 4 errors 141 as above | not this refusal's: it fails with YES too |
| SPINES YES with TIMESTEP, also with SENSIS YES, STAGES YES or FIXBOH | compiles | 7 errors 141 (6 with FIXBOH), pextlevs.stc L16-21 and L41, through solve.stp L316, maindrv.mod L113 | refused (case 2) |
| SPINES YES without TIMESTEP, also with SENSIS YES, FIXBOH or STEPPED YES | compiles | compiles | not refused |
| STAGES YES, also with FIXBOH or STEPPED YES | compiles | compiles | not refused |
| any of them with INTEXT_ONLY YES, in any case | compiles | compiles | not refused |
| any of them with RPOINT YES (set so that maindrv.mod sees it) | errors in the reports or in spoint.mod | the same | not this refusal's |
| a run of case 1 or case 2 with MERGE YES | errors from bndmain.mod L20 on | the same | MERGE's own refusal |
| a deterministic run, also with TIMESTEP, FIXBOH or STEPPED YES | compiles | compiles | not refused |

Case 1. maindrv.mod L34 sets %STAGES% to `Yes` under SENSIS; L35 makes it
`YES` under SPINES in any case. solve.stc L54, L85 and L124
(`$IF %STAGES%==YES $GOTO ...`, case-exact) jump over the report code where
%STAGES% is `YES`. Under SENSIS alone they do not, and L56 includes
rptlite.rpt; with NO, solve.mod L22 leaves no SOLVE statement before it, so
the equation marginals and variable levels the reports read are never
assigned. Where STEPPED is set without TIMESTEP, maindrv.mod L111 takes
solve.stp, whose L13 does not stop the run, L16 sets STEPPED NO and
L292-294 include solve.stc: the same L56.

Case 2. Under SPINES solve.stp L10-11 leave STEPPED YES, L293 takes
solve.mod, and L316 (not jumped over at L296) includes pextlevs.stc, which
reads the marginals of the stochastic equations (L16-21) and the level of
%VAR%_RCAP (L41): no SOLVE statement, no values.

`No` and `no` are not NO for solve.mod L22, and a `$SETLOCAL` of the run
file is not seen in maindrv.mod: such runs compile and are not refused. A
load point (LPOINT or SPOINT with its file present) does not change any of
the results above; in a small GAMS program `execute_loadpoint` did not
count as an assignment for error 141.

The code: `solve_now_unported` in `src/dd/controls.jl`, one of the run
options refused where the run reaches maindrv.mod (`controls_unported`).
It reads the run's own SOLVE_NOW (`run_solve_now`, change 10), %STAGES% as
maindrv.mod L33-35 leave it (`stages_at_init_ext`), and SPINES, TIMESTEP,
STEPPED, INTEXT_ONLY, RPOINT and MERGE as maindrv.mod sees them. It runs
before the refusal of the stochastic extension and before `run_model`
returns `:stepped` for a stepped run it does not solve, and depends on
neither. `run_model` stops with an `UnportedError`, as for the other
refused run options. A deterministic stepped run with NO still returns
`:stepped`.

Wider than GAMS in one case: with its own `$ONIMPLICITASSIGN`, which turns
error 141 off, a run of either kind compiles in GAMS with NO. The DD
reader keeps no record of that line, and TIMES.jl refuses the run.
`scripts/m13_gate.jl --from-dd` is not affected: the NO in the harness's
copy of a run file is not read as the run's.

Forms that get the message although GAMS fails them with YES too, so that
the failure is not NO's (left as they are; no run GAMS compiles is
refused by them):
- SENSIS or SPINES set only after `$BATINCLUDE initmty.mod` (the
  stochastic extension is then not loaded: the first error, 120, is at
  fillparm.gms L27 through prep_ext.stc L10, for SENSIS and for SPINES
  with TIMESTEP alike). Until M1.5 change 18, which settles how switches
  arrive.
- FIXBOH with an LPOINT whose gdx file is not there (spoint.mod L49,
  error 343 with YES and NO). The check does not look for the file.
- VAR_UC set by the run's own `$SET` to anything but exactly `YES` (`NO`
  or `yes`), in both kinds of run: the scoped value hides the global YES
  of stages.stc L20, and L21 aborts (error 343, maindrv.mod L65). A
  `$SETGLOBAL VAR_UC NO`, or no VAR_UC line, changes nothing: L20 sets the
  global YES, and GAMS fails with NO only.
- SPINES with an empty TIMESTEP: error 119 at solve.stp L43, which then
  has no number.
- SPINES and TIMESTEP with TIMESED YES: error 140 at eqobjels.mod L49
  (through eqobj.mod L49, eqmain.mod L34, maindrv.mod L79), with a
  base-price file (a small gdx made for the run) and without one. (Without the file, errors 510 and 576
  of readbprice.mod L18 and L48 are only warnings, L48 `$CLEARERROR`; a
  SENSIS run with TIMESED YES compiles with YES and fails with NO.)
- VDA NO, in both kinds of run: error 140 from pp_actef.vda L56 on. The
  message then also holds VDA's own refusal.

In these forms the error 141 and the include chain the message names are
not what stops GAMS first. The last four were seen in compile-only runs of
1 Jan 2027 (GAMS 54.6.1 on Linux, each with YES and with NO).

Check: unit tests (`test/unit/test_m15_solvenow_stc.jl`): rows for
the forms above against what GAMS did with it, the cited source lines, and
`run_model`'s result for each kind. No crafted case with a GAMS reference
is possible, because GAMS does not compile the runs.
