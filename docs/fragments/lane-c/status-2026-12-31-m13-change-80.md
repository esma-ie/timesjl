kind: status
---
- 31 Dec 2026: M1.3 change 80. prep_ext.stc L26-27 (v4.9.8) now write the
  records of S_COM_CUMNET and S_COM_CUMPRD that land on one S_COM_CUM
  record in GAMS's order (G118), not in the order of a Dict (`cum_stc!`,
  `src/ext/stc/prep_ext.jl`). Checked against a GAMS run of the two lines.
  No reference has such a pair. U43 (closed).
