kind: request
target: docs/discrepancies.md
---
D58 (OBJANN YES with DAM_COST data: the damage costs counted twice),
after M1.5 change 22 a: the row says "To settle with a crafted case
(demo12_dam with OBJANN YES) when the combination is translated". The
case now exists (`demo12_objanndam`), and the reading of U35 says GAMS
may not compile the combination at all: eqobjcst.tm L56 includes
eqdamage.mod from its label LPDAM, where L96-104 name JSUBJ, DAM_NUM and
DAM_SIZE, declared only at eqdamage.mod L14-18, which GAMS first reads at
eqmain.mod L262, after eqobj.mod (L34). Once the GAMS run of the case is
in: if GAMS stops at compile time, rewrite D58 as that finding (the
include of eqobjcst.tm L56 cannot compile in v4.9.8; a likely fault of
the source, to report with the others) and drop the double count, which
then never arises; if it runs, judge the double count on its matrix and
its objective. Until the run, add "see U35" to the row.
