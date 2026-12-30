kind: unconfirmed
---
+ | U21 | Reports, RPT_OPT (M1.6 change 4) | rptlite.rpt L18, `RPT_OPT(ITEM,J)$(RPT_OPT(ITEM,J)=0)=0;`: translated as "an EPS entry is removed" (`rptlite_opt!`), which takes `EPS = 0` to hold in a comparison. Not checked on GAMS, and no reference has an EPS entry of RPT_OPT, sets RPT_FLOTS (L17, a `$IF`, so `COM` in upper case only) or has FLO.3 (L19): L17-19 are checked on hand-made dumps only. | Settled by a small GAMS program (`p('a')=EPS; q('a')$(p('a')=0)=1;`) and by the crafted cases asked for in the handoff of 30 Dec 2026 (demo12_rptflots, demo12_rptopt). |
