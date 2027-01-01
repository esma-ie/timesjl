kind: request
target: docs/discrepancies.md
---
Four rows for "GAMS semantics confirmed". The G numbers are open: the managing
session gives them. All by small programs with GAMS 54.6.1, 1 Jan 2027.

1. `$IFI EXIST gamssave\nul` (initmty.mod L416) on Linux. False with a folder
   `gamssave`, empty or with a file `nul` in it; true only when a file is named
   `gamssave\nul`, backslash included. So on Linux GDXPATH stays empty whether the
   folder is there or not. Used by: `src/dd/compile.jl`, which does not
   follow L416; `test/unit/test_m15_options.jl`.
2. MAXSOW (initsys.mod L38, L107-108). `$SET MAXSOW 3` in the run file: L38
   acts (the labels BOH, 1 to EOTIME come first after those already there) and
   the local value hides the global of L107, so ALLSOW has 3 elements.
   `$SETGLOBAL MAXSOW 3`: L38 acts, L107 replaces the value, ALLSOW has 96.
   `--MAXSOW=3` on the command line: as the `$SET`. Not set: no L38, 96.
3. `$IF SET X` is true for an X set to nothing (`$SET X` or `$SETGLOBAL X ""`):
   the title gets `(v)` (initsys.mod L19). Used by `qa_title`.
4. PUT of a text with the format `:<>43` (pp_qaput.mod L10) centres it, the odd
   blank on the right, and cuts a longer text after 43 characters. Used by
   `qcenter`.
