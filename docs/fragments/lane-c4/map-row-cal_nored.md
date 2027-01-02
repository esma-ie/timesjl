kind: map-row
---
- | `cal_nored.red` | L15-30 | `src/model/cal_red.jl` | M1.1 | done (modes '', T, V; the %8/%9 SUM wrapper of cal_fflo.mod not supported) | through EQ_PTRANS on demo12 reduce_off (CI) |
+ | `cal_nored.red` | L15-30 | `src/model/cal_red.jl` | M1.1 | done (modes '', T, V; the %8/%9 SUM wrapper of cal_fflo.mod not supported). No shape factor, neither RTP_FFCS (M1.3 change 74e) nor RTP_FFCX (change 88): %SHP3% is empty in this file (L15 `$SETLOCAL`; D87) | through EQ_PTRANS on demo12 reduce_off (CI); no RTP_FFCS: demo12_stcdat reduce_off, the whole LP; no RTP_FFCX: demo12_ffcx, both variants, the whole LP (objective of GAMS/HiGHS 23,968,513.4585 with REDUCE off, 23,969,562.5056 with REDUCE YES), a small GAMS program and `test_cal_nored_shp3.jl` |
