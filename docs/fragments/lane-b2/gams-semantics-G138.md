kind: gams-semantics
---
+ | G138 | The value a `FOR` loop leaves in its scalar, GAMS 54.6.1 (1 Jan 2027, a small program). `FOR(CNT=a TO -1, ...)` leaves CNT one step past the last value it used, so 0. When the loop makes no pass, CNT keeps the start value: 0 for `0 TO -1`, 1 for `1 TO -1`. | fillwave.gms L18 (`fillwave!`, src/coef/fillwave.jl; M1.5 change 13). |
