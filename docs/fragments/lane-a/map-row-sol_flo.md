kind: map-row
---
+ | `sol_flo.red` | L11-43 with `%4` to `%6` empty (the calls `PAR_FLO '' .L` and `PAR_FLO M .M`); rptlite.rpt L141-144 for the call | `src/report/sol_flo.jl` (`sol_flo!`); `src/report/rptlite.jl` (`rptlite_flows!`, `RPTLITE_FLOWS_STEP`) | M1.6 (5) | built, not yet in `RPT_STEPS`; the call with a SOW index (rptmain.stc L117) and L13-14 (RTP_FFCS) not translated | layer 4 at 1e-6 and exact on 174 runs of demo12 and the crafted cases (a Linux workstation, not CI): PAR_FLOM and VAR_ACT pass; PAR_FLO passes on 162 and, with rptmisc.rpt L84 applied, on all; hand-made dumps (CI) |
