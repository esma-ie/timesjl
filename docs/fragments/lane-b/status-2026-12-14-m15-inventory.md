kind: status
---
- 14 Dec 2026: M1.5 gate criterion 1, the second pass of the inventory:
  every one of the 235 control variables of TIMES v4.9.8 has a class in
  `scripts/m15_controls.toml` (internal 138, translated 43, outside 32,
  refused 20, none 2), each read in the source and in `src/`, not run.
  `scripts/m15_inventory.jl --check` still fails: 75 have something
  pending. 35 of them are gaps, where GAMS reads something that TIMES.jl
  neither translates nor refuses today, and 2 are still to confirm
  (docs/m15-plan.md, "The inventory (criterion 1): second pass").
