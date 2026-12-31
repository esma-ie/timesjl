kind: status
---
- 31 Dec 2026: M1.3 change 78. The BOH and EOH statements of ppmain.mod
  (v4.9.8 L1009-1025) now write records that land on one target in GAMS's
  order (G92), not in the order of a Dict (`shift!`,
  `src/prep/ppmain_cum.jl`). No reference has such a pair, so no result of
  record changes. U41.
