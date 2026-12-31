kind: request
target: docs/m15-plan.md
---
After M1.5 change 9 (DAMAGE NO, "Change 9 as built"): in "Found by the
inventory, 14 Dec 2026", take "DAMAGE NO (eqdamage.mod L73, L75;
mod_equa.mod L209-210)" out of the list "Read by GAMS, neither translated
nor refused in `src/` today"; in the table of gaps of the second pass, the
row "DAMAGE NO" is closed (its last cell: translated in change 9, crafted
case demo12_damno, layers 1 to 3 PASS), and the count of pending
lines that carry "gap:" goes down by one. In "The changes", row 9: done
(third round, 31 Dec 2026; the references of demo12_dameps and
demo12_damepsno exist and show what the source says, U39). In the M1.3 plan, change 56: eqdamage.mod L68,
`IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0)`, was left out of it and is
translated in M1.5 change 9 (`dam_prep!`). Found while reading and not in
change 9: `damage_unported` upper-cases %DAMAGE% before it tests NLP,
while eqdamage.mod L89, L138 and solve.mod L27 are `$IF` (case-exact), so
`nlp` is refused where GAMS builds the linear form (in DAMAGE's pending
line of `scripts/m15_controls.toml`); `src/model/bndmain.jl` L782 cites
eqdamage.mod L138-142 for `bnd_dam!`, the bounds are L141-146.
