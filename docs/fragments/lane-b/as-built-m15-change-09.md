kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 9 as built (30 Dec 2026)

The run option DAMAGE NO (#223 d1), in `src/model/eqdamage.jl`. The source
tests %DAMAGE% in six places (TIMES v4.9.8), and NO in three of them:

| GAMS line | Test | With NO | TIMES.jl |
| --- | --- | --- | --- |
| eqdamage.mod L73 | `$IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;` | the OBJDAM records of SUM_OBJ go, so EQ_OBJ (eqobj.mod L86) has no VAR_OBJ(R,'OBJDAM',CUR) | the data: `dam_prep!`; the model: `sum_obj` (`src/model/eqobj.jl`) |
| eqdamage.mod L75 | `$IF %DAMAGE%==NO $GOTO FINISH` | EQ_DAMAGE (L79-87), EQ_OBJDAM (L93-110), DAM_NUM (L140) and the bounds of VAR_DAM (L141-146) are jumped over | `eq_damage!` and `bnd_dam!` return at once; `dam_prep!` leaves DAM_NUM as declared |
| mod_equa.mod L209-210 | `$IF NOT %DAMAGE%==NO  %EQ%_DAMAGE, %EQ%_OBJDAM` | the two equations are not in the model | `eq_damage!` |
| eqdamage.mod L89, L138 | `$IF %DAMAGE%==NLP` | not reached (behind L75) | NLP stays refused (`damage_unported`, after M1.7) |
| solve.mod L27 | `$IF '%DAMAGE%'==NLP $SETLOCAL NONLP NL` | false | nothing to do |

What NO does not change: eqdamage.mod is included whenever DAM_COST is
DEFINED (eqmain.mod L262), so `damage_on` keeps that meaning and a new
test, `damage_no`, reads the switch. The data statements of L11-69 and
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

Check: unit tests (`test/unit/test_m15_damage_no.jl`), which compare
TIMES.jl with NO against TIMES.jl without it on demo12_dam's pre-solve
fixture: the model is the one without NO less the rows of EQ_DAMAGE and
EQ_OBJDAM and the columns of VAR_DAM, every other row but EQ_OBJ the same;
and the chain from demo12_dam's input dump with DAMAGE NO differs from
demo12_dam's own dumps in DAM_NUM and SUM_OBJ('OBJDAM','OBJDAM') alone,
both variants. Against GAMS, on demo12_damno (reference made on `w1`,
30 Dec 2026): layers 1 to 3 PASS, REDUCE off and as run, from the input
dump and from the DD files (`scripts/m13_gate.jl --solve`).

The switch is the one `run_switches` reads from the run file, with either
kind of quote taken off. A run file's own `$SETLOCAL DAMAGE NO`, which
GAMS's included files do not see (G62), is read as NO: change 18's gap
for every switch (U17).

Found on the way, a harness fault: from the input dump `scripts/m13_gate.jl`
built its model without `reduce`, so under `--solve` an as_run variant was
generated unreduced and failed layers 2 and 3 (seen on `main` 594f6e1 with
demo12_dam). Fixed in its own commit; the chain and `--from-dd` were not
affected.
