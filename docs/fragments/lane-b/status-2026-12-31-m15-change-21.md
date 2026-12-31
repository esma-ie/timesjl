kind: status
---
- 31 Dec 2026: M1.5 change 21: %OBLONG% under OBJ MOD (initmty.mod L427,
  L429; G85, G111). A run file's own `$SET OBLONG NO` keeps OBLONG NO and %CTST%
  empty under OBJ MOD, where TIMES.jl took OBJ MOD as OBLONG YES whatever
  the run file said. One function, `oblong_yes` (`src/coef/coef_cpt.jl`),
  now serves `ctst`, `varcost`, `objective_switches`, `linacc`,
  `coef_alt!` and `ppmain_years!` (ppmain.mod L159). Crafted case
  demo12_oblno: its GAMS reference is made (both variants) and the gate
  from the DD files passed layers 1 to 3 on both; from the input dump
  reduce_off passes and as_run waits for the gate script's fix (M1.5
  change 9).
