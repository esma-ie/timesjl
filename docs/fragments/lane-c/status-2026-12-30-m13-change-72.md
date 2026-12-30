kind: status
---
- 30 Dec 2026: M1.3 change 72: stages.stc and fillsow.stc of v4.9.8, the
  event tree of a multi-stage stochastic run and the uncertain attributes
  copied down it (`stages_stc!`, `src/ext/stc/stages.jl`; `fillsow_stc!`,
  `src/ext/stc/fillsow.jl`). Layer 1 at the coef checkpoint, from GAMS's ppm
  dump, passes on the eight stochastic crafted cases, both variants: on the
  50 symbols the two files leave changed, and on every set and parameter of
  the ppm -> coef segment once `coef_cpt!` calls it in place of
  coefmain.mod L11 (a claim on `src/coef/coef_cpt.jl`, not in the lane's
  commit). A STAGES run is still refused at init_ext.vda L133 and in the
  model (change 74); demo12_stcmx still stops at ppm_ext.vda L76-83 on
  TIMES.jl's own steps (change 71b). G89 to G91, U25, U26.
