kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 21 as built (31 Dec 2026)

%OBLONG% under OBJ MOD when the run file sets OBLONG itself. The lines
(initmty.mod L426-432, TIMES v4.9.8):

    $SETGLOBAL CTST
    $IFI %OBJ%==MOD $SETGLOBAL OBLONG YES
    $IFI %OBJ%==ALT $SETGLOBAL CTST **EPS
    $IFI %OBLONG%==YES $SETGLOBAL CTST **0
    $IFI %OBJ%==LIN $SETGLOBAL CTST **EPS
    $IFI '%OBLONG%%OBJ%'==YESALT $SETGLOBAL VARCOST LIN
    $IFI '%OBLONG%%OBJ%'==YESALT ALTOBJ = -2;

L427 sets the global OBLONG. A run file's own `$SET OBLONG NO` is a
scoped value: a `$SETGLOBAL` does not replace it and it is read before the
global (G62). So with `$SET OBJ MOD` and `$SET OBLONG NO`, %OBLONG% is NO
at L429 and in every file read later, and %CTST% stays empty (G111).
TIMES.jl took OBJ MOD as OBLONG YES whatever the run file said, in six
places.

One function now holds the rule, `oblong_yes` (`src/coef/coef_cpt.jl`):
the run file's own OBLONG if it has one (YES in any case, as `$IFI`),
else YES under OBJ MOD. It serves:

| Julia | GAMS lines it stands for |
| --- | --- |
| `ctst` (`src/coef/coef_cpt.jl`) | initmty.mod L426-430 |
| `varcost` (`src/coef/coef_obj.jl`) | initmty.mod L431 |
| `objective_switches` (`src/model/eqobj.jl`) | initmty.mod L426-431; eqobj.mod L59 |
| `linacc` (`src/coef/coef_alt.jl`) | coef_alt.lin L41, L43 |
| `coef_alt!` (`src/coef/coef_alt.jl`) | coef_alt.lin L80 |
| `ppmain_years!` (`src/prep/ppmain.jl`) | ppmain.mod L159 |

`oblong_yes` and `ctst` also have a method on a switch table, for code
that has the run's switches and no model (the report code's own copy of
L426-430 follows the same rule and can call it).

Left as they were, because they cannot differ: the `%ILED%` test of
`coef_alt!` (coef_alt.lin L44, `'%OBLONG%%LINFLO%'==YES1`) and
`coef_alt_stp!` (L148) read the run's own OBLONG alone. Both act only
under LINFLO: L44 by its own test, L148 behind the guard of L136
(`$IF NOT %LINFLO%==1 $GOTO DONE`; in `coef_alt!`, `lf && coef_alt_stp!(tm)`).
LINFLO means %CTST% `**EPS`, so OBJ ALT or LIN, where L427 does not set
OBLONG. The docstring of `oblong_yes` says the same.

Every GAMS test of %OBLONG% is an `$IFI`: initmty.mod L429, L431, L432;
ppmain.mod L159; eqobj.mod L59; coef_alt.lin L43, L44, L80, L148. L427 is
the only line that sets it.

`ppmain_years!` (`src/prep/ppmain.jl`) calls it too, for the check of
ppmain.mod L159 ("Inconsistent periods - cannot use OBLONG."): with OBJ
MOD and `$SET OBLONG NO` GAMS makes no check, and now neither does
TIMES.jl. By reading: under OBJ MOD the check can stop a run only when ALTOBJ is 0
(VALIDATE, initmty.mod L425): with ALTOBJ 1, L150-155 rebuild the periods
and they are contiguous. The unit test uses a state with ALTOBJ 0 and a
one-year gap; no GAMS run is behind it.

What OBJ MOD without OBLONG means in GAMS, by reading: as with OBLONG,
ppmain.mod L145 sets M(T) to 0, so ALTOBJ stays 1 (L146) and L150-155 set
B, E, D and M from the milestone years. What differs comes from the empty
%CTST%: coefmain.mod L26 includes coef_alt.lin with `VAR`, which ends at
L59, and eqobjinv.mod L239 and eqobjfix.mod L164 do not include it.

Limits, all of `run_switches` (change 18; U38). Run on GAMS 54.6.1:
`$SETLOCAL OBLONG NO` under OBJ MOD (the included files read YES; here
NO) and `$SETLOCAL OBLONG YES` under OBJ AUTO (not set there; here YES);
double quotes (`$SET OBLONG "YES"` is YES in GAMS, not here); `$SET
OBLONG` with nothing after the name, not even a space (GAMS: set and
empty, so %CTST% empty under OBJ MOD; here absent, and OBJ MOD reads YES;
with a space after the name the value is empty here too, as in GAMS); `$SETGLOBAL OBLONG NO`
before initmty.mod under OBJ MOD (GAMS: L427 replaces it, YES; here NO).
By reading only: an OBJ or OBLONG line after `$BATINCLUDE initmty.mod` is
read as if it stood before it.

The crafted case is `demo12_oblno`: demo12.run with `$SET OBLONG NO` after
`$SET OBJ MOD`.

Check: unit tests (`test/unit/test_m15_oblong.jl`): the switch logic for
OBJ MOD, ALT, LIN and none with OBLONG YES, NO and unset, on a model and
on a switch table; the crafted case from its DD files to the generated
model; the forms of the value through `run_switches` (single quotes,
case, a `$SET OBLONG ` with no value); the check of ppmain.mod L159.

Against GAMS (31 Dec 2026, Linux): the reference of demo12_oblno is made,
both variants. The gate from the DD files passed layers 1 to 3 on both
(the model against GAMS's matrix; the HiGHS objective against GAMS/CPLEX's).
From the input dump reduce_off passes; as_run fails there for the gate
script's known fault (the as-run build without the reduction, fixed with
M1.5 change 9). The rule of `oblong_yes` was also run on GAMS 54.6.1 with
27 small run files and a copy of initmty.mod L426-431: it holds in every
combination (G111).
