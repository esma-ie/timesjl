kind: status
---
- 2 Jan 2027: M1.3 change 88, no shape factor on an emission flow with REDUCE
  not YES (cal_nored.red L15-19, v4.9.8; D87). `cal_nored!` multiplied by
  1+RTP_FFCX, which GAMS's own text leaves out. New crafted case demo12_ffcx:
  from the DD files and from GAMS's input dump, every step and the whole LP
  equal GAMS's in both variants. GAMS/HiGHS gives 23,968,513.4585 with REDUCE
  off and 23,969,562.5056 with REDUCE YES, and TIMES.jl the same.
