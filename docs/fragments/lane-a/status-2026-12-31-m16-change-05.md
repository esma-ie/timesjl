kind: status
---
- 31 Dec 2026: M1.6 change 5: rptlite.rpt L141-144 with sol_flo.red and
  sol_ire.rpt (`src/report/sol_flo.jl`, `src/report/sol_ire.jl`): PAR_FLO,
  PAR_FLOM, PAR_IRE, PAR_IREM, F_INOUTS, and VAR_ACT of the processes
  without an activity variable. Layer 4 at 1e-6 and exact on 174 run
  folders of demo12 and the crafted cases, both variants (156 Windows-made,
  18 Linux-made; the lane's count): PAR_FLOM, PAR_IRE, PAR_IREM
  and VAR_ACT pass everywhere; PAR_FLO passes on 162 runs and on all 174
  once rptmisc.rpt L84 (storage output) is applied; F_INOUTS cannot be
  seen in `final/` (cleared by rptmisc.rpt L108) and is confirmed through
  F_IN on demo12_mrkx. The step is not yet in
  `RPT_STEPS`; the core tier is still to run; U29 lists the lines no run
  exercises.
