kind: request
target: docs/m15-plan.md
---
After M1.5 change 24: in "The changes", add row 24, done: SOLVE_NOW NO in
a SENSIS run is refused (solve.stc L56; m15-q1); unit tests only. In
"Change 10 as built", "Left as it was", the item "A run with SOLVE_NOW NO
whose STAGES is not exactly YES (SENSIS sets `Yes`): GAMS stops at compile
time, TIMES.jl generates the model (U32)" now reads: "... GAMS stops at
compile time; refused since change 24 (U32)". In `docs/decisions.md`, the
record of m15-q1: the refusal covers SENSIS only, because GAMS compiles
STAGES YES and SPINES YES with SOLVE_NOW NO.
