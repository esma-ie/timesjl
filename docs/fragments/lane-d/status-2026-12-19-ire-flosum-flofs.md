kind: status
---
- 19 Dec 2026: lane D: the probe's ppmain_flofs step compares IRE_FLOSUM at
  ppm only when ppmain.mod L852 and L926-928 (v4.9.8) cannot change it: no
  record at the %PGPRIM% label, and every record at a PRC_TS timeslice of its
  process (pp_lvlfc.mod L29 marks the others). Else the ppmain_ire step
  compares it (`ppmain_flofs_symbols`, src/prep/ppmain_flofs.jl, whose
  citations now follow v4.9.8). The translation was right: the M1.3 gate
  passes TIMES_Demo-demo12_gg at every checkpoint, and layers 2 and 3 pass,
  both variants. demo12_gg: ppmain_flofs FAIL before, PASS after, both
  variants; ppmain_ire PASS. LP order fingerprints identical (67 fixtures).
