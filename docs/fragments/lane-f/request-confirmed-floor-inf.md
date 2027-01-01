kind: request
target: docs/discrepancies.md
---
A row in "GAMS semantics confirmed" (G number to be given), from the CONVERT
export of demo12_rcapblk, both variants:
| G? | `MIN(10,FLOOR(x.UP/b+1E-8))` is 10 when the upper bound x.UP is INF, with no execution error; an integer variable whose bounds are never assigned has 0 and INF in the CONVERT export, and one with the assigned bounds 0 and 1 stays integer, not binary (GAMS 54.6.1, 1 Jan 2027). | prepret.dsc L125, L127 (`drcap_bounds!`, M1.7 change 2): VAR_DRCAP(...,'2') of ELCTNGAS01 in REG1 and ELCTEOIL00 in REG2; VAR_DRCAP(...,'1') of ELCTEOIL00, which is not in PRC_RCAP. |
