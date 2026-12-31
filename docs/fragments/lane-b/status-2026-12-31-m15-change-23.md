kind: status
---
- 31 Dec 2026: M1.5 change 23: a DAM_COST that is DEFINED with no record
  (eqmain.mod L262; eqdamage.mod L68, L72). `dam_prep!` now runs whenever
  eqdamage.mod was included, read from OBJDAM in OBV, so L68 takes OBJDAM
  out of SUM_OBJ and the two unused VAR_OBJ(R,'OBJDAM',CUR) columns are
  gone. Crafted case demo12_damempty; unit tests against demo12_dameps.
  GAMS's reference of the case equals demo12_dameps's but for DAM_COST;
  the gate on it is to come.
