kind: status
---
- 1 Jan 2027: M1.7 change 2: early retirement in blocks (RCAP_BLK; init_ext.dsc
  L19, prepret.dsc L45-47, L70, L72, L92-95, L120-128), the first
  mixed-integer feature. `run_model` solves such a model with HiGHS to a zero
  relative gap. The crafted case demo12_rcapblk passes layers 1 to 3 against
  its GAMS reference, from the pre-solve dump and from DD files, both variants
  (3,313 rows and 4,626 columns; 8,775 and 9,810), with the same optimum in
  GAMS/CPLEX, GAMS/HiGHS and TIMES.jl.
