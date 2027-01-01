kind: status
---
- 1 Jan 2027: M1.3 change 83. eqdamage.mod L30 (v4.9.8) names the tuple RTC
  inside the loop over RDCUR(R,CUR), so GAMS does not hold it to the loop's
  region (G135): a DAM_COST in a currency that any region discounts in now
  enters RXX (`dam_prep!`, `src/model/eqdamage.jl`). Crafted case
  demo12_damcur: GAMS reference made with CPLEX and HiGHS, both variants;
  layers 1 to 3 pass from the DD files and from GAMS's input dump.
