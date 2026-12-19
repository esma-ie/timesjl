kind: status
---
- 19 Dec 2026: lane D: the probe's preppm_shape step no longer compares the
  scratch scalar DFUNC at prelv when %POWERFLO% is YES (`preppm_shape_symbols`,
  src/prep/preppm.jl). powerflo.vda, included at pp_prelv.vda L114, assigns
  DFUNC again (L45 `DFUNC=CARD(RP_PRC)`, L181, gasgrids.vda L68-76), as it
  does MY_F, which was already left out; the pp_prelv step compares both.
  The translation itself was right. TIMES_Demo-demo12_gg: preppm_shape FAIL
  before, PASS after, both variants; pp_prelv PASS. LP order fingerprints
  identical (67 fixtures).
