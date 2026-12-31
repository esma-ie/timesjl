kind: status
---
- 31 Dec 2026: M1.5 change 24 (m15-q1): a stochastic run that sets
  SOLVE_NOW NO is refused where TIMES v4.9.8 on GAMS 54.6.1 does not
  compile it (error 141) and compiles it with YES: a sensitivity run
  (SENSIS YES without SPINES YES and without TIMESTEP; solve.stc L56) and a
  SPINES run stepped by TIMESTEP (solve.stp L316, pextlevs.stc). STAGES YES
  alone, and SPINES YES without TIMESTEP, compile in GAMS with SOLVE_NOW NO
  and are not refused for it. Unit tests only: GAMS makes no reference of
  a run it does not compile.
