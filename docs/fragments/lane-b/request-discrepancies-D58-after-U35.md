kind: request
target: docs/discrepancies.md
---
D58, after the GAMS run of M1.5 change 22 a (G107, U35): rewrite the
row. It is no longer "the damage costs counted twice under OBJANN YES":
that can never arise, because the combination does not compile. New
text: under OBJANN YES with DAM_COST data, eqobjcst.tm L56
(`$IF DEFINED DAM_COST $BATINCLUDE eqdamage.mod E * $EXIT`) cannot
compile in v4.9.8. It includes eqdamage.mod from its label LPDAM, where
L96-104 name JSUBJ, DAM_NUM and DAM_SIZE, which only eqdamage.mod L14-18
declare, and GAMS first reads those lines at eqmain.mod L262, after
eqobj.mod (L34). GAMS 54.6.1 stops with "Compilation error(s)" ($120,
$340, $140 at eqdamage.mod L96 and L98; then $318 at L14, L15 and L18 at
the later full include), seen on the crafted run file demo12_objanndam
(31 Dec 2026). Had it compiled, EQ_ANNVAR and EQ_OBJDAM would both have
carried the damage costs into EQ_OBJ (the earlier candidate). A likely
fault of the source: a candidate for the upstream list. Part II cell: not
compared. TIMES.jl refuses the combination with a message
(`objann_unported`); whether that refusal is lasting, and its wording,
is James's (m15-q3). Change cell: M1.5 changes 11 and 22 a. Reported: no.
