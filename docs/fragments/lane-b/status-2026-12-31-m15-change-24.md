kind: status
---
- 31 Dec 2026: M1.5 change 24 (m15-q1): a sensitivity run (SENSIS YES) that
  sets SOLVE_NOW NO is refused with a message naming solve.stc L56, since
  GAMS v4.9.8 does not compile it (error 141). STAGES YES and SPINES YES
  with SOLVE_NOW NO compile in GAMS and are not refused for it. Unit tests
  only: GAMS makes no reference of a run it does not compile.
