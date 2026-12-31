kind: status
---
- 31 Dec 2026: M1.6 change 5, third round: the divisions by PRC_ACTFLO of
  sol_flo.red L22, L25 and L26 follow the known difference James approved
  (plan-q45): `sol_flo!` stops, naming the line and the entry, whenever
  PRC_ACTFLO is absent or EPS for a member of the statement's domain. What
  GAMS does there was run with sol_flo.red itself on a small model (G113).
  No stop on the 174 runs of demo12 and the crafted cases, and their
  layer 4 table is unchanged, line for line. The core tier is still to run
  on this commit; the step is not yet in `RPT_STEPS`.
