kind: request
target: docs/m15-plan.md
---
After M1.5 change 23 ("Change 23 as built"): in "The changes", add row
23, done but for the gates: a DAM_COST that is DEFINED with no record
(eqmain.mod L262; eqdamage.mod L68, L72); crafted case demo12_damempty;
layers 1 and 2 on it once its GAMS reference exists. In "Change 9 as
built", the paragraph "Still open after the third reading, as M1.5 change
23 (U39)": its first two sentences are closed by change 23 (the stand-in
for L29 and `sum_obj` without a stored SUM_OBJ stay open as written).
In `docs/gams-julia-map.md`, the row of eqdamage.mod: add `dam_included`
(eqmain.mod L262 read from eqdamage.mod L72) and M1.5 change 23.
