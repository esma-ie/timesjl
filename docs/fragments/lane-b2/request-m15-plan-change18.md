kind: request
target: docs/m15-plan.md
---
Row 18 of "The changes" ("run switches read as GAMS compiles them", the split of change 8): built on
31 Dec 2026 by lane B2. As built, in short, for an "as built" section if the managing session wants one:

- The DD reader keeps the table of controls where the run reaches `$BATINCLUDE maindrv.mod`
  (`ControlSnap`, `maindrv_switches`, `src/dd/controls.jl`): each name the run set, with the value the
  files included from there see (G62, G93), and six globals the source sets itself (`SOURCE_GLOBALS`:
  VDA, OBLONG, VARCOST, VAR_UC, DSC, DATAGDX). TIMESED is the run file's own `$SET`, else 0 (setglobs.gms
  L339, G94).
- `run_model` gives that table to `TimesModel`. `run_switches(runfile)` makes the same table by compiling
  the run file with the DD reader up to that line, for a state built from a GAMS dump; without the DD
  files it compiles the run file alone (U28).
- `maindrv_controls` applies maindrv.mod L25-26 and L33-36 to a table; `report_controls` gives the report
  code the seven controls of rptmain.mod L14-22 and solsetv.v3 (plan-q42).
- The refusal on pp_qack.mod L212-213 (#223 d1) is gone: GAMS and TIMES.jl read the same VDA, XTQA and
  DEBUG. New checks stop a run where it reaches maindrv.mod: OBLONG as the translated code reads it
  (`oblong_yes`) against the value GAMS has there (initmty.mod L427); `%CTST%`, which GAMS fixes inside
  initmty.mod (L426-430), against what OBJ and OBLONG of the table give (`ctst`); RETIRE other than YES
  under PGPRIM ACT (L454); a DSC extension GAMS loads and TIMES.jl does not or the other way round (L453,
  L467); a run file's own `$SET DSC YES` on a model without PRC_DSCNCAP (init_ext.dsc L15-23; G95); a
  value that keeps quotes of its own for a name the source tests in a `$IF` (G119); the run's
  `$DROPGLOBAL` of a global the source set (G120); and a control that initsys.mod or initmty.mod reads
  (`INIT_READ`: the years, `%CTST%`, STEPPED and VAR_UC, the extensions loaded) given another value by the
  run after that file, in the run file or in any file it includes (G119).
- `$DROP`, `$DROPGLOBAL` and `$DROPLOCAL` are translated in the DD reader (G120: `$DROP` takes only the
  scoped value of the file that holds the line); the comparison of
  `$IF a==b` is one function, `gcompare`, used by the reader, `maindrv_controls` and the checks (G119).
- The run file given to the reader is the run's own whatever its name (a `.gms` beside maindrv.mod), and
  so is any other file beside maindrv.mod whose name is not one of the 257 of the TIMES source
  (`TIMES_SOURCE_FILES`). Where such a file is included by a file of TIMES's own and sets a global, the
  reader stops and does not guess whose it is.
- The translated steps still apply maindrv.mod L25-26, L33-36 and L71 themselves, on the table as it is
  at the include; no reader file changed.

In docs/release-notes.md, the known issue on `$SETGLOBAL TIMESED YES` (setglobs.gms L339) is closed by
this change once it is merged to the release branch, and the generated refusal list changes (one row
out; the new checks in): `julia scripts/release_refusals.jl --write docs/release-notes.md`.
