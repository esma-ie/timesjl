kind: request
target: docs/discrepancies.md
---
Closing text after M1.5 change 23, for U9, U11 and U39 (the corrections
of 31 Dec 2026 are already in U9 and U11).

U39, its last part: fixed in TIMES.jl by M1.5 change 23. `dam_prep!` runs
whenever eqdamage.mod was included, read from OBJDAM in OBV (eqdamage.mod
L72, `dam_included`), so L68 removes the OBJDAM records of SUM_OBJ and
EQ_OBJ has no VAR_OBJ(R,'OBJDAM',CUR) column. From the DD files of the
crafted case demo12_damempty (an empty DAM_COST data statement) TIMES.jl
generates demo12_dameps's rows, columns and damage data (unit test).
GAMS's reference of demo12_damempty (made on Linux, 31 Dec 2026, both
variants) confirms the reading: the empty data statement makes DAM_COST
DEFINED in the TIMES run (G125), OBV holds OBJDAM from the input on, and
every symbol at every checkpoint, the matrix included, equals
demo12_dameps's but for DAM_COST itself (3,239 rows and 4,491 columns as
run; 8,701 and 9,675 with the reduction off). Settled by: layers 1 and 2
of TIMES.jl on demo12_damempty (the gate).

U9: add "M1.5 change 23 fixes the data-statement route (demo12_damempty).
The route of this row, DAM_COST made DEFINED by the assignment of
readbprice.mod L43 with no record assigned, is fixed only if TIMES.jl's
state then holds OBJDAM in OBV, which rests on the DD reader compiling
eqdamage.mod under the same test; no case reaches it, so it stays
unconfirmed."

U11: add "M1.5 change 23 does not change this row: under STAGES YES
`dam_prep!` is entered only when DAM_COST has records, as before, because
eqdamage.mod L29 is not translated (M1.3 change 74)."
