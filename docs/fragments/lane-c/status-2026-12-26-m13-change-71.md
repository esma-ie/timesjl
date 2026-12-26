kind: status
---
- 26 Dec 2026: M1.3 change 71: the stochastic preprocessing, prep_ext.stc
  L1-56 (preppm.mod L216) and recurrin.stc MXPAR (L13-50, the MX macros),
  v4.9.8 (`src/ext/stc/prep_ext.jl`, `src/ext/stc/recurrin.jl`), with the
  UC_DYNBND filter of equcrtp.vda L61 and L66-69 (G65) and RTCS_FRMX at
  ppmain.mod L742. Layer 1 from GAMS's init dump on the eight stochastic
  crafted cases, both variants: PASS at prep; PASS at ppm for seven,
  demo12_stcmx refused at ppm_ext.vda L76-83 until change 71b (after 72).
  A STAGES run is still refused at init_ext.vda L133 and in the model until
  change 74.
