kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 9 as built (30 and 31 Dec 2026)

The run option DAMAGE NO (#223 d1), in `src/model/eqdamage.jl`. The source
tests %DAMAGE% in six places (TIMES v4.9.8), and NO in three of them; L68
is the same assignment as L73 under another condition:

| GAMS line | Test | With NO | TIMES.jl |
| --- | --- | --- | --- |
| eqdamage.mod L73 | `$IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;` | the OBJDAM records of SUM_OBJ go, so EQ_OBJ (eqobj.mod L86) has no VAR_OBJ(R,'OBJDAM',CUR) | `dam_prep!`, once, whatever L28 leaves of DAM_COST; `sum_obj` (`src/model/eqobj.jl`) takes the OBJDAM record for EQ_OBJ from the stored SUM_OBJ |
| eqdamage.mod L68 | `IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0);` (no %DAMAGE% test) | the same with or without NO: when L28 leaves DAM_COST no record (every record EPS), the OBJDAM records of SUM_OBJ go | `dam_prep!`, the same statement as L73 (left out of M1.3 change 56; translated on 31 Dec 2026) |
| eqdamage.mod L75 | `$IF %DAMAGE%==NO $GOTO FINISH` | EQ_DAMAGE (L79-87), EQ_OBJDAM (L93-110), DAM_NUM (L140) and the bounds of VAR_DAM (L141-146) are jumped over | `eq_damage!` and `bnd_dam!` return at once; `dam_prep!` leaves DAM_NUM as declared |
| mod_equa.mod L209-210 | `$IF NOT %DAMAGE%==NO  %EQ%_DAMAGE, %EQ%_OBJDAM` | the two equations are not in the model | `eq_damage!` |
| eqdamage.mod L89, L138 | `$IF %DAMAGE%==NLP` | not reached (behind L75) | NLP stays refused (`damage_unported`, after M1.7) |
| solve.mod L27 | `$IF '%DAMAGE%'==NLP $SETLOCAL NONLP NL` | false | nothing to do |

What NO does not change: eqdamage.mod is included whenever DAM_COST is
DEFINED (eqmain.mod L262). `damage_on` (DAM_COST has records) stands for
that test only until `dam_prep!` has run L28 (third round, below), and a
new test, `damage_no`, reads the switch. The data statements of L11-69 and
FINISH (L158-161) run as without NO: the commodities with damage data keep
their balance as an equality with VAR_COMNET (L34-35), and RTDAM, DAM_SIZE,
DAM_STEP and DAM_TVOC 'N' are set. `SET OBV / OBJDAM /` (L72) is compiled
before L75, so OBV holds OBJDAM. The tests are `$IF`, not `$IFI`: `No` and
`no` are not NO and build the linear form; an unset DAMAGE leaves the text
`%DAMAGE%`.

Not reached with NO in an ordinary run: eqobjcst.tm L56 includes
eqdamage.mod with `E` as its first argument, which L10 sends to LPDAM,
past L73 and L75; that is MACRO's objective (refused). rpt_dam.mod
(rptmain.mod L38) runs with NO as without: the damage costs are reported
from the levels, which is M1.6 change 16.

Left as it was: a stepped run with DAM_COST data is refused whatever DAMAGE
is (`stp_unported`, solve.stp L212), wider than GAMS with NO (U18).

The crafted case is `demo12_damno`: demo12_dam's run file with
`$SET DAMAGE NO`, with `demo12_dam/dam.dd`.

Third round (31 Dec 2026), after the second reading. L73 was translated
twice under two conditions: in `dam_prep!` when DAM_COST had records
before L28, and in `sum_obj` only while DAM_COST still had records when
the model was generated. With a DAM_COST of EPS records only, which L28
removes, and DAMAGE NO, EQ_OBJ kept two VAR_OBJ(R,'OBJDAM',CUR) columns.
L73 has no condition but the file being included (eqmain.mod L262), and
L68 makes the same assignment when no DAM_COST record is left. Both are
now one statement in `dam_prep!`, which writes the stored SUM_OBJ (the
symbol layer 1 compares); `sum_obj` no longer reads the switch and takes
the OBJDAM record from the stored SUM_OBJ, as EQ_OBJ reads SUM_OBJ as it
stands (eqobj.mod L86). After L28, `damage_on` (DAM_COST has records) no
longer says whether the file was included, so nothing after `dam_prep!`
may use it for that. L28 is an assignment over R, T, C and CUR, and `dam_prep!` now
removes only the EPS records inside those sets, so that L68 counts what
GAMS counts (an EPS record at a year that is not a milestone stays).
L29 (STAGES YES: an EPS record where S_DAM_COST has
one at stage '1') is not translated (change 74); L68 counts such a record
as it would stand. Two crafted cases: `demo12_dameps` (dam.dd with every
DAM_COST value EPS) and `demo12_damepsno` (the same with
`$SET DAMAGE NO`). TIMES.jl generates the same model for both
(unit test, from their DD files): plain demo12's rows and columns and
the EQE_COMPRD rows and VAR_COMPRD columns of REG2's TOTCO2, which
ppmain.mod L1039 gives a commodity with a DAM_ELAST 'N' record whatever
DAM_COST holds. GAMS's references of both cases (made on Linux, 31 Dec
2026) show the same: 8 VAR_OBJ columns, none of OBJDAM; no VAR_DAM,
EQ_DAMAGE or EQ_OBJDAM; the six EQE_COMPRD rows and VAR_COMPRD columns;
DAM_COST with 2 EPS records in the input, 12 after the interpolation and
none before the solve; SUM_OBJ with 4 records. Small GAMS 54.6.1 programs
(G112) confirm that CARD counts EPS records and that L28's form removes
them only inside its index sets.

Still open after the third reading, as M1.5 change 23 (U39): a DAM_COST
that is DEFINED with no record at all. GAMS, by reading, includes the
file and L68 removes OBJDAM; TIMES.jl does not run `dam_prep!` and keeps
two VAR_OBJ(R,'OBJDAM',CUR) columns in EQ_OBJ. Also: the stand-in for L29
in L68's count tests the stage '1' and the SOW only, not R, T, C and CUR
(change 74 replaces it); and `sum_obj` on a state with no stored SUM_OBJ,
which no run reaches, keeps OBJDAM whatever %DAMAGE% is.

Check: unit tests (`test/unit/test_m15_damage_no.jl`), which compare
TIMES.jl with NO against TIMES.jl without it on demo12_dam's pre-solve
fixture: the model is the one without NO less the rows of EQ_DAMAGE and
EQ_OBJDAM and the columns of VAR_DAM, every other row but EQ_OBJ the same;
and the chain from demo12_dam's input dump with DAMAGE NO differs from
demo12_dam's own dumps in DAM_NUM and SUM_OBJ('OBJDAM','OBJDAM') alone,
both variants. Against GAMS, on demo12_damno (reference made on `w1`,
30 Dec 2026): layers 1 to 3 PASS, REDUCE off and as run, from the input
dump and from the DD files (`scripts/m13_gate.jl --solve`).

The switch is the one `run_switches` reads from the run file, with a
matched pair of either kind of quote taken off (`'NO"` is not NO). That
describes TIMES.jl only: GAMS 54.6.1 stops with a compile error on
`'NO"`, `"NO` and `''NO''` (G112). Two forms differ from GAMS and are
change 18's: `$SET DAMAGE "'NO'"` is NO in GAMS and not here; `$SET
DAMAGE NO'` is not NO in GAMS and is NO here. A run file's own `$SETLOCAL DAMAGE NO`, which
GAMS's included files do not see (G62), is read as NO: change 18's gap
for every switch (U17).

Found on the way, a harness fault: from the input dump `scripts/m13_gate.jl`
built its model without `reduce`, so under `--solve` an as_run variant was
generated unreduced and failed layers 2 and 3 (seen on `main` 594f6e1 with
demo12_dam). Fixed in its own commit; the chain and `--from-dd` were not
affected.
