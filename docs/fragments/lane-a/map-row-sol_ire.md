kind: map-row
---
+ | `sol_ire.rpt` | L8-20 with no argument | `src/report/sol_ire.jl` (`sol_ire!`) | M1.6 (5) | built, not yet in `RPT_STEPS`; the call with a SOW index (rptmain.stc L118) and L18 (RTP_FFCS) not translated | layer 4 at 1e-6 and exact on 174 run folders of demo12 and the crafted cases (the lane's count: 156 Windows-made, 18 Linux-made; run on a Linux workstation, not CI): PAR_IRE and PAR_IREM pass; F_INOUTS is cleared later by GAMS (rptmisc.rpt L108) and is checked through F_IN on demo12_mrkx (exact) and on hand-made dumps (U29) |
