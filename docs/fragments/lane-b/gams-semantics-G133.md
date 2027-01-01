kind: gams-semantics
---
+ | G133 | A row with an infinite right-hand side, GAMS 54.6.1 (1 Jan 2027, small programs, CONVERT): `=L= +INF` and `=G= -INF` are generated as a free row (`=N= 0`), without a message; `=G= +INF`, `=L= -INF` and `=E= +INF` stop the SOLVE ("RHS value ... in equation below will cause infeasibility", EXECERROR 1). | `equserco.mod` L114 with an INF in the UC_RHS* data and VAR_UC not YES (`uc_row!`, M1.5 change 25). |
