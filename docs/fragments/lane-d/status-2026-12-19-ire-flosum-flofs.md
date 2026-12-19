kind: status
---
- 19 Dec 2026: lane D: the probe's ppmain_flofs step no longer compares
  IRE_FLOSUM at ppm (`ppmain_flofs_symbols`, src/prep/ppmain_flofs.jl).
  ppmain.mod L852 (v4.9.8; pp_lvlfc.mod, in ppmain_ire!) levels it again to
  the process timeslices, as with the ANNUAL records gasgrids.vda L89 writes;
  the ppmain_ire step compares it at ppm. The translation was right: the M1.3
  gate passes TIMES_Demo-demo12_gg at every checkpoint and layer 2 passes,
  both variants. demo12_gg: ppmain_flofs FAIL before, PASS after, both
  variants; ppmain_ire PASS. LP order fingerprints identical (67 fixtures).
