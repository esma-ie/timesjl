kind: status
---
- 30 Dec 2026: M1.5 change 9: the run option DAMAGE NO (#223 d1;
  eqdamage.mod L73, L75; mod_equa.mod L209-210): the damage data are
  prepared as without it, the model has no EQ_DAMAGE, EQ_OBJDAM or VAR_DAM
  and the objective no damage component (`damage_no`,
  `src/model/eqdamage.jl`). Crafted case demo12_damno: layers 1 to 3 PASS,
  both variants, from the input dump and from the DD files. The gate from
  the input dump generated the unreduced model for an as_run variant
  under `--solve` (`scripts/m13_gate.jl`): fixed.
