kind: map-row
---
+ | `coef_ext.abs` | L10-114 (main_ext.mod coef_ext, maindrv.mod L73) | `src/ext/abs/coef_ext.jl` (`coef_ext_abs!`) | M1.7 (7) | translated 1 Jan 2027, the QA log line of BS_RMAX included | by hand from the statements on the crafted case demo12_abs (`test/unit/test_abs_prep.jl`, CI); layers 1 to 3 pass on demo12_abs against GAMS 54, both variants, from the dump and from the DD files; the gates of demo12_absstp and demo12_abstso are to be run again after M1.3 changes 86 and 85 |
