kind: status
---
- 26 Dec 2026: M1.3 change 71: the stochastic preprocessing, prep_ext.stc
  L1-56 (preppm.mod L216) and recurrin.stc MXPAR (L13-50, the MX macros),
  v4.9.8 (`src/ext/stc/prep_ext.jl`, `src/ext/stc/recurrin.jl`). Layer 1 at
  the prep checkpoint on every set and parameter, from GAMS's init dump:
  the eight stochastic crafted cases, both variants, PASS but UC_T_SUCC
  (a fix to `equcrtp_prep_ext!` is claimed). At ppm the cases pass once
  that fix, the same one in `ppm_ext!` and RTCS_FRMX in `ppmain_tsattr!`
  are in (shown on scratch patches); demo12_stcmx also waits for
  ppm_ext.vda L76-83 (RP_FFSGG). A STAGES run is still refused at
  init_ext.vda L133 and in the model until change 74.
