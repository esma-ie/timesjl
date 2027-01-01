kind: request
target: docs/m15-plan.md
---
After M1.5 change 24: in "The changes", add row 24, done: SOLVE_NOW NO is
refused in the two kinds of stochastic run that GAMS does not compile with
it and compiles with YES: a SENSIS run without SPINES and without TIMESTEP
(solve.stc L56) and a SPINES run with TIMESTEP (solve.stp L316,
pextlevs.stc); m15-q1; unit tests only. In "Change 10 as built", "Left as
it was", the item "A run with SOLVE_NOW NO whose STAGES is not exactly YES
(SENSIS sets `Yes`): GAMS stops at compile time, TIMES.jl generates the
model (U32)" now reads: "... GAMS stops at compile time; refused since
change 24 (U32)". In `docs/decisions.md`, the record of m15-q1: the refusal
covers a SENSIS run (without SPINES, without TIMESTEP) and a SPINES run
with TIMESTEP, because GAMS compiles the other stochastic runs with
SOLVE_NOW NO: STAGES YES alone, and SPINES YES without TIMESTEP.
