kind: gams-semantics
---
+ | G137 | A `$` after the right side of a comparison, GAMS 54.6.1 (1 Jan 2027, a small program). `IF(DONE=Z$a, ...)` reads as `DONE=(Z$a)`: with `a` 0 the right side is 0, so the test is `DONE=0`. The `$` does not switch the test off. | fillwave.gms L19, `IF(DONE=Z$%3, ...)` (`fillwave!`, src/coef/fillwave.jl; M1.5 change 13). |
