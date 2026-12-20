kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
### Change 77 as built, step 1 (19 Dec 2026)

In a stepped run solve.stp fixes VAR_ELAST at its level in the periods
already solved (L211) and at zero in the pending ones (L276), and VAR_DAM at
its level in the periods already solved (L212, under `$IF DEFINED %VAR%_DAM`).
`stp_step_bounds!` (`src/model/bnd_stp.jl`) translates none of them, and its
comment said the features were refused when they were not: a stepped run with
either feature ran and differed from GAMS without a message.

Step 1 refuses them: `stp_unported` (`src/model/solve_stp.jl`) lists
"solve.stp L211, L276" when `timesed_on(tm)` and "solve.stp L212" when
`damage_on(tm)`, the two tests the model code uses to create and bound those
columns (eqcombal.jl, eqpeak.jl, eqobjels.jl, `bndmain`; `eq_damage!`,
`bnd_dam!`). `stp_init!` then stops with an UnportedError and
`untranslated_families` names the lines. The header of `bnd_stp.jl` now cites
v4.9.8 (solve.stp is the same file as in v4.9.7) and L266-282 for the pending
periods. No crafted case or fixture is stepped with either feature, so no
reference changes.

Check: `test/unit/test_stepped.jl` (demo12_step with %TIMESED% YES, and
demo12_dam with TIMESTEP 20, both refused; demo12_dam unstepped is not); the
unit suite; the 67 order fingerprints identical.

Step 2, the translation, waits. Besides L211, L212 and L276 it needs:
bndmain.mod L20-21 (`%VAR%_ELAST.UP = INF` and bnd_elas.mod) in
`stp_bndmain!`, since solve.stp L319 runs them after every step (otherwise
L276's fix at zero would stay when a pending period becomes the step's own;
the LO bound of L211 stays, as in GAMS); bnd_elas.mod's data statements run
again (L13-19: with a demand aggregate, RD_SHAR is taken from a COM_AGG the
first run set to zero); VAR_ELAST and VAR_DAM in `STP_POINT_VARS`; and, for
L212, the translation of that line, now known to be live whenever DAM_COST
has data and %DAMAGE% is not NO (G64). The refusal by `damage_on` also
refuses a stepped run with %DAMAGE%==NO, where L212 does nothing: safe, and
broader than needed until L212 is translated.
