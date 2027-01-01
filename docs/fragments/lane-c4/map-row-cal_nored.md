kind: map-row
---
- | `cal_nored.red` | L15-30 | `src/model/cal_red.jl` | M1.1 | done (modes '', T, V; the %8/%9 SUM wrapper of cal_fflo.mod not supported) | through EQ_PTRANS on demo12 reduce_off (CI) |
+ | `cal_nored.red` | L15-30 | `src/model/cal_red.jl` | M1.1 | done (modes '', T, V; the %8/%9 SUM wrapper of cal_fflo.mod not supported). No RTP_FFCS factor: %SHP3% is empty in this file (L15 `$SETLOCAL`; M1.3 change 74e); the RTP_FFCX factor is still there and GAMS has none | through EQ_PTRANS on demo12 reduce_off (CI); no RTP_FFCS: demo12_stcdat reduce_off, the whole LP |
