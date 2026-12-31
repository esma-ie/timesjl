kind: request
target: docs/decisions.md
---
M1.5 change 18, third round (plan-q48, James, 31 Dec 2026): the refusals that are new or wider than at the
second reading, for James's list with change 18's PR. Each stops the run where it reaches
`$BATINCLUDE maindrv.mod` (the last one where the line is read), with a message that names the GAMS lines.

1. **Wider: a control initsys.mod or initmty.mod reads, set later inside a file that itself includes
   maindrv.mod** (`initmty.mod reads %X% (...` or `initsys.mod reads ...`). Before, only such a `$SET` in the
   run file itself was stopped. GAMS 54.6.1, compile only: a DD file with `$SET PGPRIM NRG` and the include
   of maindrv.mod has PGPRIM `NRG` with RETIRE `YES`; with `$SET ETL YES`, ETL `YES` and `%EXTEND%` `VDA`;
   and SENSIS, FIXBOH, VALIDATE, MACRO MLF and BOTIME set so have the late value there, with what
   initsys.mod or initmty.mod fixed from the earlier one.
2. **Wider: the same controls set in a DD file after initmty.mod by `$SET` and then `$SETGLOBAL`.** Before,
   the value "before" was taken as the DD file's own `$SET`, so nothing stopped. GAMS: PGPRIM `NRG` with
   RETIRE `YES`; ETL `YES` with `%EXTEND%` `VDA`; FIXBOH `2030` with STEPPED not set.
   With 1 and 2 a late TIMESTEP in these two forms now stops here too; before, the reader stopped later, at
   the `$ABORT` of solve.stp L14.
3. **Wider: a file of the run that sits in a folder holding maindrv.mod, under a name that is not one of
   the 257 file names of the TIMES source, is the run's own** (a `scen.dds`, an `opts.inc`). Its
   `$SETGLOBAL` values reach the table, and every stop on what the run sets sees it: the names the source
   sets itself (#223 d3), the late stop above, the `$DROPGLOBAL` of a global the source set, a value that
   keeps quotes of its own (these four with unit tests), and, by the code, POWERFLO and IREAUXBAL set by
   the run. Before, such a file was taken as one of TIMES's and none of these saw it. GAMS: with a
   maindrv.mod in the folder and without, the same values (TA, TB, DAMAGE, TIMESTEP set; STEPPED not).
4. **New: a global set or dropped by a file TIMES.jl cannot tell to be the run's or TIMES's**
   (`$SETGLOBAL X at f L1 (f sits in the folder of maindrv.mod, is not a file of TIMES v4.9.8 and is
   read from inside the TIMES file ...`): a file beside maindrv.mod, under a name that is not one of the
   source's, that a file of TIMES's own includes, directly or through other such files. This is the "stop
   rather than guess" of plan-q48. No file of the pinned source or of the reference harness is such a
   file. `run_switches`, which refuses nothing, takes the file as the run's own.

No known difference is introduced by this round. One older difference from GAMS is neither stopped nor
logged: a file of the run that sets a control with `$SET`, includes initmty.mod itself and then ends. It is
the open item at the end of the fragment `status-m15-change18-open.md`, for James's list with change 18's
PR. No run file of the suite newly stops: the 113 run files of the open
models (the crafted cases, TIMES_Demo, OTCGEN, OTNYC, OTUS9r, TIMES-NZ) compiled to the maindrv.mod line
alone and with their DD files, and 937 run files compiled alone, give the same outcome as before the
round. The 937 are the 935 of the status line of change 18 without `reference/templates` (1 file) and with
the three run files of TIMES_Demo's `model-ge`, two of which are refused before and after (MACRO MLF). The SOLMIP stop has a second message, for a value that is YES but for a
blank or quotes of its own; it stops the same runs as before.
