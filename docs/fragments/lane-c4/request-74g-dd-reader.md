kind: request
target: docs/m13-plan.md
---
For the row 74g: a fault of the DD reader that stops a STAGES run read whole
(`compile_run` with `full=true`), found with change 74f on 2 Jan 2027. It is
not repaired there.

**What is seen.** On demo12_stc, demo12_stczfr and demo12_stcgrid the reader
stops with "statement without ';'" at line 176 of the run file. The line is
not the run file's: `gams_compile!` (`src/dd/compile.jl` L405-412) closes the
last open statement under the run file's name, with the line number of the
file it began in.

**The open statement** is `rptmisc.rpt` L176 (v4.9.8),
`%1PAR_UCSM(%2UCN,R,T,ANNUAL)$UC_R_SUM(R,UCN) $= %VART%_UCT.M(UCN,T%4)*R_DF(R,T);`.
It is reached by rptmain.mod L32, rptmain.stc L24
(`$ BATINCLUDE rptlite.rpt S WW,`) and rptlite.rpt L156. Under STAGES %VART%
is `SUM(SW_TSW(SOW,T,W),VAS`, and the bracket is closed by the fourth argument,
which is empty here, so the statement never ends.

**The reason.** GAMS never compiles L176 at this include. rptmain.stc L24 wants
only the declarations of rptlite.rpt, and rptlite.rpt L134 leaves before the
label REPORT: `$IF "%3%SOLVEDA%%3"=="1" $EXIT`, with no third argument and
SOLVEDA 1. `gsubst` (`src/dd/compile.jl` L113-129) puts in the `%name%` first
and the arguments `%1`, `%2`, ... in a second pass over the result. The first
pass makes `%31%3`; the second reads `%31` as the argument 31, which is empty,
so the text compared is `""` and the `$EXIT` is not taken. GAMS 54.6.1 makes it
`1` (a small compile-only program with the same line, 2 Jan 2027: equal without
a third argument; with the third argument X the text is `X1X`).

**What repairs it.** One pass from left to right over both forms, so that the
text a `%name%` gives is not read again:
`r"%([A-Za-z_][A-Za-z0-9_.]*)%|%([1-9][0-9]*)"`. Tried outside the repository:
the three run files then compile to the end with no statement open. Not tried:
the other run files of the suite, whose compiled data must stay the same. A
value that itself holds `%1` is no longer expanded in the same pass; that GAMS
does the same is not checked. The rule needs a G number when it is built.

With the repair, `test/unit/test_stc_grid.jl` can call `gams_compile!` in the
place of its own `sgr_compile`, which skips the last step.
