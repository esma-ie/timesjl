kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 91 as built (2 Jan 2027)

The DD reader put in the `%name%` of a line first and its arguments `%1`, `%2`,
... in a second pass. GAMS makes one pass (G183). `gsubst`
(`src/dd/compile.jl`) now does the same.

**GAMS's rule.** Small programs without TIMES data, GAMS 54.6.1, compile only.
Here A is `aa`, B is `bb`, ONE is `1`, PCT is `%`, NOPE is not set, argument 1
is `first`, argument 3 is empty, argument 10 is `tenth`, argument 11 is
`eleven`, and there is no argument 12.

| Written | GAMS, and TIMES.jl now | TIMES.jl before |
| --- | --- | --- |
| `x%1y` | `xfirsty` | the same |
| `%10`; `%12` | `tenth`; nothing | the same |
| `%01`; `%0` | `first`; the file's path | as written |
| `%3%ONE%%3` | `1` | nothing |
| `%1%ONE%` | `first1` | `eleven` |
| `%1%`; `%1A%` | `first%`; `firstA%` | the same |
| `%A%B%`; `%A%%B%`; `%%A%%` | `aaB%`; `aabb`; `%aa%` | the same |
| `%NOPE%`; `%NOPE%1%` | `%NOPE%`; `%NOPEfirst%` | the same |
| `%NOPE%A%` | `%NOPEaa` | as written |
| `%`; `% A%`; `%*` | as written | the same |
| `%$X`; `%NOPE%$X` | `$X`; `%NOPE$X` | as written |
| `%PCT%A%PCT%` | `%A%`, not read again | the same, but `aa` in code after a `$IF` and on a line that starts with `%` |
| `%PCT%1` | `%1`, not read again | `first` |

The rule is the same on every kind of line tried: data, `$SET`, `$SETGLOBAL`,
`$SETLOCAL`, `$EVAL`, `$IFE`, `$IF` with the code after it, `$BATINCLUDE`
arguments (the quotes are read after the substitution), `$GOTO` and `$LABEL`, `$ECHO`, and a line that becomes a dollar
line or a comment by it. The whole line is done first: in
`$SHIFT SET X '%1'` the `%1` is the argument before the shift, and in
`$SET A 'x' SET B '%A%'` B takes the old A. In a comment line nothing shows.

**Once for each line.** The reader substituted some lines twice: the code after
a `$IF`, and a line that starts with `%`. Now `ginclude!` does it once, where the
line is read.

**End-of-line comments.** GAMS takes the `$EOLCOM` comment off the line as
written, before the substitution, on dollar lines too, and not inside quotes.
The reader did not do so on dollar lines. Now it does. GAMS stops (error 286)
when the sign in use is set again; TIMES.jl goes on with it, as before.

**The source, v4.9.8.** All 4,193 lines with a `%` were searched. On 71 places an
argument stands right before a `%name%`. The two rules differ there only when
the name's value starts with a digit, and that is possible on two lines:

| Line | What the old rule did | What follows |
| --- | --- | --- |
| rptlite.rpt L134, `$IF "%3%SOLVEDA%%3"=="1" $EXIT` | read argument 31, so the `$EXIT` was missed when there is no third argument | STAGES and SPINES: the compile of the report files stopped. SENSIS: it went on into reports GAMS skips |
| prepxtra.mod L85, `%G2X6%%1%X2%==YESSAVE5` | read argument 15 when X2 is 5 | nothing: L84 empties X2 whenever `%G2X6%%1` is YESSAVE, so L85 is false under both rules |

The code after a name that is not set differs on coef_alt.lin L44
(`'%OBLONG%%LINFLO%'==YES1`, OBLONG not set), false under both rules. No other line
of the source gives another text in any run file of the repository.

A run with v27.0.0 does not reach rptlite.rpt: `run_model` sets SOLVE_NOW NO in
its copy of the run file, and the tag refuses STAGES and SENSIS.

**The file in an error message.** A statement still open at the end was reported
under the run file's name with the line number of another file. An error
now names the file and the line the text stands on, also when the statement
began in one file and the fault is in the next (`gstatements!`).

**Proof.**

- 75 lines of the unit test, 4,000 random lines on `$ECHO` and 895 random set
  elements were compiled by GAMS. All equal, except nine that hold `%SYSTEM.NOPE%`, a name
  GAMS does not know (its error 449). The old rule was wrong on 183 and 14 of
  the random ones.
- All 191 run files (143 under `reference/dd`, demo12 and 47 fixtures), each
  compiled whole and up to maindrv.mod. Before, 373 of the 382 compiled. Of
  these, 371 give the same globals, symbols, records, labels, include list and
  queued statements. The other two are demo12_sensis and its fixture: 14 included files
  fewer, and four report parameters no longer marked as assigned. The nine that
  stopped (demo12_stc, stc3, stcdat, stcext, stclam, stcmx, stczfr, spines and
  tradeoff) now compile to the end.
- GAMS's own input dumps and include lists (`scripts/m14_probe.jl`): for
  the 142 crafted cases that have a v4.9.8 reference, both variants, 284 of 284 agree in
  every set and parameter, the label order and the include list.
- The solve runs with GAMS/HiGHS, whose listings hold the report files too: the
  include list equals GAMS's in all 26 compared (the nine cases above, sensis, uc,
  lin and alt, both variants).

**Left as it was.** `%SYSTEM.FILESYS%`, `%gams.idir1%`, `%sysEnv.X%` and the other
names of GAMS's own tables stay as written, where GAMS has a value.
`%SYSTEM.INCPARENT%` is empty here; GAMS gives the including file. After
`$SETARGS X1 X2` with more than two arguments GAMS gives X2 all the rest; the
reader gives it the second only. In the source the names cover the
arguments, or the last one is `*` (solsysd.v3 L6). `$ONEOLCOM`, `$OFFEOLCOM`,
`$INLINECOM` and `$ONINLINE`, which the source does not use, stop with a message
as before. A comment behind a `$LABEL` line, and a second `$EOLCOM` with the sign
already in use, are accepted; GAMS stops on both.
