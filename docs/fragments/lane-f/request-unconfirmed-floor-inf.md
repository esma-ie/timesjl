kind: request
target: docs/discrepancies.md
---
A row in "Unconfirmed behaviour" (number to be given), if the reference of
demo12_rcapblk does not settle it first:
| U? | prepret.dsc L127, `MIN(10,FLOOR(VAR_SCAP.UP/RCAP_BLK+1E-8))` with VAR_SCAP.UP = INF | The GAMS source does not say what FLOOR(INF) gives. TIMES.jl takes INF, so the bound of VAR_DRCAP(...,'2') is 10. | The CONVERT export of demo12_rcapblk: the upper bounds of VAR_DRCAP for REG1's ELCTNGAS01 and REG2's ELCTEOIL00. |
The same export shows the bound of VAR_DRCAP(...,'1') of ELCTEOIL00, a process
with a block that is not in PRC_RCAP: TIMES.jl leaves an integer variable's own
bounds, 0 and INF (GAMS 54 User's Guide, "Variables").
