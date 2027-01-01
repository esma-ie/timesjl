kind: request
target: docs/m15-plan.md
---
For the list of refusals wider than GAMS (the project lead's list). In
docs/m15-plan.md they are kept in "Change 8 as built", the paragraph "Four
cases are not exact", and in "Change 10 as built", "Left as it was"; add
this one to "Change 10 as built", "Left as it was", beside the MIXLP,
NONLP and SOLMIP item:

- A run that sets SOLVE_NOW NO and also has its own `$ONIMPLICITASSIGN`
  line, in the two kinds of stochastic run change 24 refuses (SENSIS
  without SPINES and without TIMESTEP; SPINES with TIMESTEP): GAMS compiles
  it, because that line turns error 141 off (seen in compile-only runs,
  GAMS 54.6.1, 31 Dec 2026: 0 errors for demo12_sensis with NO, for
  demo12_sensis with FIXBOH and NO, and for demo12_spines with TIMESTEP
  and NO). TIMES.jl refuses it all the same, wider than GAMS
  (`solve_now_unported`, `src/dd/controls.jl`): the DD reader keeps no
  record of `$ONIMPLICITASSIGN` (`G_NOEFFECT`, `src/dd/compile.jl`). No file
  under `reference/dd` (the crafted cases) has that line; the suite
  models' own run files were not searched. The harness writes it into its
  own pre-solve copy of a SENSIS run, which `run_model` does not read.
