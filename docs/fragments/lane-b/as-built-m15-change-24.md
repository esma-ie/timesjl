kind: as-built
target: docs/m15-plan.md
before: ## Change 9 as built (30 and 31 Dec 2026)
---
## Change 24 as built (31 Dec 2026)

SOLVE_NOW NO in a stochastic run (m15-q1). The decision speaks of a
stochastic run; GAMS stops on one of the three kinds only, so only that
one is refused.

What GAMS does (TIMES v4.9.8, GAMS 54.6.1 on Linux, compile-only runs of
the crafted cases with their SOLVE_NOW line changed):

| Run | %STAGES% after maindrv.mod L33-35 | With SOLVE_NOW NO |
| --- | --- | --- |
| STAGES YES (demo12_stc, demo12_stc3, demo12_stclam, demo12_stcmx, demo12_stcext, demo12_tradeoff) | `YES` | compiles |
| SPINES YES (demo12_spines), also with SENSIS YES | `YES` | compiles |
| SENSIS YES (demo12_sensis), also with STAGES YES | `Yes` | error 141, first at eqobjvar.rpt L104, through solve.stc L56 |

maindrv.mod L110 takes solve.stc for all three. Its L54, L85 and L124
(`$IF %STAGES%==YES $GOTO ...`, case-exact) jump over the report code
where %STAGES% is `YES`. Under SENSIS they do not, and L56 includes
rptlite.rpt; with NO, solve.mod L22 leaves no SOLVE statement before it, so
the solution levels the reports read are never assigned. `No` and `no` are
not NO for solve.mod L22, and such a run compiles.

The code: `solve_now_unported` in `src/dd/controls.jl`, one of the run
options refused where the run reaches maindrv.mod (`controls_unported`).
It reads the run's own SOLVE_NOW (`run_solve_now`, change 10) and
%STAGES% as maindrv.mod L33-35 leave it (`stages_at_init_ext`). It runs
before the refusal of the stochastic extension and does not depend on it,
so it stays when that extension is translated. `run_model` stops with an
`UnportedError`, as for the other refused run options.

Not refused by this check, since solve.stc is not the file GAMS takes:
MERGE YES (refused on its own), RPOINT, and a stepped SENSIS run (GAMS
stops at solve.stp L13).

Wider than GAMS in one case: with its own `$ONIMPLICITASSIGN`, which turns
error 141 off, a SENSIS run with NO compiles in GAMS. The DD reader keeps
no record of that line, and TIMES.jl refuses the run.
`scripts/m13_gate.jl --from-dd` is not affected: the NO in the harness's
copy of a run file is not read as the run's.

Check: unit tests (`test/unit/test_m15_solvenow_stc.jl`): each form above
against what GAMS did with it, and `run_model`'s message. No crafted case
with a GAMS reference is possible, because GAMS does not compile the run.
