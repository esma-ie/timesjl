# TIMES.jl Translation Guide (GAMS → Julia/JuMP)

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

## Purpose
Port the TIMES model generator from GAMS to Julia/JuMP with exact numerical
parity. Phase 1 is a faithful translation: no reformulation and no
optimisation. Performance work happens in Phase 2.

## Status
Entries up to 22 Oct 2026 summarise the pre-publication work. Until 27 Oct
2026 the translation was also checked on models without an open licence;
those checks, their figures and their crafted cases are not published
(docs/test-models.md). The evidence on open models is in the entries from
27 Oct 2026 on and in docs/gams-julia-map.md.

- 18 Oct 2026: M1.0 gate PASS with the PyPI GAMS 54.6.0 demo system (HiGHS
  and demo CPLEX); U1-U4 settled (docs/discrepancies.md). Licensed-GAMS
  references for larger models still to be produced on James's machine.
- 18 Oct 2026: TIMES_Demo demo12 added to the suite. The harness hooks work on
  (GR_DEMFR; powerflo.vda L40, L107, L131), the last linear refusal of
  the power-flow main block (the PTDF candidate lines of a MIP stay
  refused until after the gate). New crafted case demo12_pfdf: layers 1 to 3
  PASS in both variants from the DD files (objective 23,960,685.74).

- 19 Nov 2026: M1.3 change 67: dynamic timeslices, the RTS(S) rows of the
  storage, dispatching, load shifting, ASHAR, CAPFLO, unit commitment,
  residual load curve, power-flow and gas grid families. Twelve crafted
  cases demo12_tsoff_*: layers 1 to 3 PASS from the DD files (layers 1
  and 2 on the one GAMS finds infeasible). D46 logged.
- 18 Nov 2026: `run_model` (James: TIMES.jl usable without cloning the
  repository). The run from a run file and DD files moves from
  `scripts/run_dd.jl` into the package (`src/run.jl`), with HiGHS as a
  package dependency and its default solver; `scripts/run_dd.jl` calls it.
  The order of the translated steps is now one list, `TIMES.PRESOLVE_STEPS`
  (maindrv.mod L55-113): `scripts/m13_probe.jl` (`M13_STEPS`) and
  `scripts/m13_gate.jl` (`M12_COEF`) take their steps from it, and keep
  what each step is compared on (`STEP_SYMBOLS`). A newly translated step
  goes into `PRESOLVE_STEPS` in GAMS's order, with its entry in
  `STEP_SYMBOLS`. No generated LP changes (#35, #54): the steps, their
  order and the functions are those of before, checked one by one, and the
  M1.3 gate passes on demo12 as before.
- 25 Nov 2026: the M1.3 and M1.4 gates passed (James: "#109 yes, #117 yes, rerun timings after"; #109,
  #117), on the audit of 22 Nov 2026 (docs/m13-plan.md). The baseline
  moves to TIMES v4.9.8 (`7064680`) next; the timing rerun follows on the
  local board.
