kind: status
---
- 1 Jan 2027: M1.3 change 74e, the uncertain data of the equation files in a
  stochastic model (STAGES YES): the macros COEF_AFMX, COM_FRMX and RTCS_FR
  (recurrin.stc L46-49), the SOW index of the shape factor RTP_FFCS, and the
  uncertain damage cost (eqdamage.mod L29, L69, L95, L107, v4.9.8), in
  `src/ext/stc/eq_ext.jl`. The whole LP of demo12_stcmx and
  of the new crafted case demo12_stcdat equals GAMS's in both variants, as those of demo12_stc, stc3, stcext and stclam did before; a random comparison
  of the statements with GAMS 54 has no difference. The new case found
  that cal_nored.red (REDUCE not YES) applies no shape factor to an emission
  flow. A STAGES run stays refused.
