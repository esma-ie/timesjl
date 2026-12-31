kind: status
---
- 31 Dec 2026: M1.5 change 9, third round: eqdamage.mod L73
  (`SUM_OBJ('OBJDAM',ITEM)=0` under DAMAGE NO) is translated once, in
  `dam_prep!`, with L68 (the same assignment when L28 leaves DAM_COST no
  record), which M1.3 change 56 had left out; `sum_obj` takes the OBJDAM
  record from the stored SUM_OBJ. Crafted cases demo12_dameps and
  demo12_damepsno (a DAM_COST of EPS records only, without and with NO):
  neither TIMES.jl nor GAMS's reference (made 31 Dec 2026) has a row or
  column of the damage costs. Open as M1.5 change 23: a DAM_COST DEFINED
  with no record at all (U39).
