kind: request
target: docs/m15-plan.md
---
After M1.5 change 9 (DAMAGE NO, "Change 9 as built"): in "Found by the
inventory, 14 Dec 2026", take "DAMAGE NO (eqdamage.mod L73, L75;
mod_equa.mod L209-210)" out of the list "Read by GAMS, neither translated
nor refused in `src/` today"; in the table of gaps of the second pass, the
row "DAMAGE NO" is closed (its last cell: translated in change 9, crafted
case demo12_damno; the reference is to make), and the count of pending
lines that carry "gap:" goes down by one. In "The changes", row 9: done but for the
GAMS reference and the gate runs of demo12_damno. Found while reading and
not in change 9: eqdamage.mod L68, `IF(CARD(DAM_COST)=0,
SUM_OBJ('OBJDAM',ITEM)=0)`, is not translated (a DAM_COST whose records
are all removed by L28 leaves VAR_OBJ(R,'OBJDAM',CUR) in TIMES.jl's EQ_OBJ
and not in GAMS's); `damage_unported` upper-cases %DAMAGE% before it tests
NLP, while eqdamage.mod L89, L138 and solve.mod L27 are `$IF`
(case-exact), so `nlp` is refused where GAMS builds the linear form. Both
are in DAMAGE's pending line of `scripts/m15_controls.toml`.
