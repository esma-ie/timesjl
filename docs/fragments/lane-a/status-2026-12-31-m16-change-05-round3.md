kind: status
---
- 31 Dec 2026: M1.6 change 5, third round: the divisions by PRC_ACTFLO of
  sol_flo.red L22, L25 and L26 follow the known difference K5 James approved
  (plan-q45): `sol_flo!` stops, naming the line and the entry, whenever
  PRC_ACTFLO is absent or EPS for a member of the statement's domain. What
  GAMS does there was run with sol_flo.red itself on a small model (G113).
  No stop on the lane's 174 run folders of demo12 and the crafted cases (156
  Windows-made, 18 Linux-made), and their layer 4 table is unchanged, line
  for line; none in the second reader's runs either (149 folders that load of
  180, demo12 and the Linux-made crafted set; 156 of 156, demo12 and the
  Windows-made set). The third reading found nothing on meaning; the
  tests it asked for at the edges of the domains of sol_ire.rpt L15 and
  sol_flo.red L26 are added. The core tier is still to run on this commit;
  the step is not yet in `RPT_STEPS`.
