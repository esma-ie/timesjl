kind: harness-note
---
- `ppmain_flofs_symbols` leaves IRE_FLOSUM out at ppm: ppmain.mod L852 (v4.9.8; pp_lvlfc.mod) levels it again in the later ppmain_ire step whenever a record lies above the process timeslices, so the earlier condition (no record at the %PGPRIM% label, L926-928) was not enough; on TIMES_Demo-demo12_gg the ANNUAL records of gasgrids.vda L89 are spread to the four seasonal timeslices there. The ppmain_ire step and the L843 replay still check it (lane D, 19 Dec 2026).
