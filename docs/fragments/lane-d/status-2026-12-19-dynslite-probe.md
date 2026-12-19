kind: status
---
- 19 Dec 2026: lane D: under dynamic timeslices (%RTS% not S, NORTS with
  records) the m13 probe compares what dynslite.vda changes later in the
  prelv -> ppm segment only from the step that settles it: the REDUCE block
  (L80-89, pp_reduce.red L188) from ppmain_reduce on, the POSTLEV and CLEAR
  blocks (L92-107, L40-77, ppm_ext.vda L169) from ppm_ext on
  (`dynslite_deferred_symbols`, src/ext/vda/dynslite.jl; scripts/m13_probe.jl).
  The translation was right: the M1.3 gate passes TIMES_Demo-demo12_tsoff_gg2
  at every checkpoint, and layers 2 and 3 pass, both variants. The 14 tsoff
  crafted cases: 204 FAIL step lines before, 8 after; the 8 are POWERFLO
  prep -> prelv lines, not dynslite. LP order fingerprints identical.
