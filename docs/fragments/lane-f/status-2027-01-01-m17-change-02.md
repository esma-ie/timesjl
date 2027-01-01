kind: status
---
- 1 Jan 2027: M1.7 change 2: early retirement in blocks (RCAP_BLK; init_ext.dsc
  L19, prepret.dsc L45-47, L70, L72, L92-95, L120-128), the first
  mixed-integer feature. `run_model` solves such a model with HiGHS to a zero
  relative gap. Unit tests by hand on the crafted case demo12_rcapblk; its GAMS
  reference and the gate are to be run.
