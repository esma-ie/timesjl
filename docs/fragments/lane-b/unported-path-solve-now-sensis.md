kind: unported-path
---
+ | `solve.stc` L56 (the report code of rptlite.rpt in a SENSIS run; also through `solve.stp` L292-294 where STEPPED is set without TIMESTEP), with `solve.mod` L22 | SOLVE_NOW NO in a run with SENSIS YES, not SPINES YES, and no TIMESTEP (`solve_now_unported`) | nothing to translate: TIMES v4.9.8 on GAMS 54.6.1 does not compile the run (error 141; U32) |
