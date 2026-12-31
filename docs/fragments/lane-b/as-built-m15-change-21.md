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

Left as they were, because they cannot differ: `coef_alt_stp!` and the
`%ILED%` test of `coef_alt!` read the run's OBLONG alone
(`'%OBLONG%%LINFLO%'==YES1`, coef_alt.lin L44; L148). They run only under
LINFLO, that is with %CTST% `**EPS`, which OBJ MOD never gives.

`ppmain_years!` (`src/prep/ppmain.jl`) calls it too, for the check of
ppmain.mod L159 ("Inconsistent periods - cannot use OBLONG."): with OBJ
MOD and `$SET OBLONG NO` GAMS makes no check, and now neither does
TIMES.jl. Under OBJ MOD the check can stop a run only when ALTOBJ is 0
(VALIDATE, initmty.mod L425): with ALTOBJ 1, L150-155 rebuild the periods
and they are contiguous. The unit test uses a state with ALTOBJ 0 and a
one-year gap; no GAMS run is behind it.

What OBJ MOD without OBLONG means in GAMS, by reading: as with OBLONG,
ppmain.mod L145 sets M(T) to 0, so ALTOBJ stays 1 (L146) and L150-155 set
B, E, D and M from the milestone years. What differs comes from the empty
%CTST%: coefmain.mod L26 includes coef_alt.lin with `VAR`, which ends at
L59, and eqobjinv.mod L239 and eqobjfix.mod L164 do not include it.

Limits, both of `run_switches` (change 18): a `$SETGLOBAL OBLONG NO`
before initmty.mod is read as a `$SET` (GAMS: L427 replaces it, OBLONG
YES); an OBJ or OBLONG line after `$BATINCLUDE initmty.mod` is read as if
it stood before it (U38).

The crafted case is `demo12_oblno`: demo12.run with `$SET OBLONG NO` after
`$SET OBJ MOD`.

Check: unit tests (`test/unit/test_m15_oblong.jl`): the switch logic for
OBJ MOD, ALT, LIN and none with OBLONG YES, NO and unset, on a model and
on a switch table; the crafted case from its DD files to the generated
model. No GAMS reference of the case exists yet.
