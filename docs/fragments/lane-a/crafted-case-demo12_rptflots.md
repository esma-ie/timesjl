kind: crafted-case
---
+ | `demo12_rptflots/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_rptflots.run`: `demo12.run` with `$SET RPT_FLOTS COM` and the include of `rptflots.dd`. `rptflots.dd`: `$ONEPS` and two report options entered as 0, RPT_OPT ACT.9 and FLO.1, which are stored as EPS records | M1.6 change 4, 30 Dec 2026: rptlite.rpt L17 (RPT_FLOTS COM sets FLO.1 to 1) and L18 (the EPS entries of RPT_OPT are removed). After the reports RPT_OPT is FLO.1 = 1 alone |
