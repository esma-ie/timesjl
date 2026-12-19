kind: harness-note
---
- With dynamic timeslices, dynslite.vda changes symbols late in the prelv -> ppm segment: REDUCE (L80-89, pp_reduce.red L188) and POSTLEV, which ends in the CLEAR block (L92-107, L40-77, ppm_ext.vda L169). The m13 probe leaves those symbols out of every step before the one that settles them (`TIMES.dynslite_deferred_symbols`), one rule in place of a symbol-by-symbol exclusion in each step's list (lane D, 19 Dec 2026).
