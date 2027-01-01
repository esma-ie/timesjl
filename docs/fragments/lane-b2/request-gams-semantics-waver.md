kind: request
target: docs/discrepancies.md
---
Two points of the GAMS language that M1.5 change 13 rests on. Both were checked
with a small program, GAMS 54.6.1, 1 Jan 2027. No number is given here: the
managing session decides whether each gets one.

1. `DONE=Z$a` inside an IF reads as `DONE=(Z$a)`: with `a` 0 the right side is
   0, so the test is `DONE=0`, and not "no test". Used at fillwave.gms L19.
2. `FOR(CNT=a TO -1, ...)` leaves CNT one step past the last one it used (0
   here). When the loop has no step, CNT keeps the start value: 0 for `0 TO -1`,
   1 for `1 TO -1`. Used at fillwave.gms L18.
