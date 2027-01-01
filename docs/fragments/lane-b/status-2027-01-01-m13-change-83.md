kind: status
---
- 1 Jan 2027: M1.3 change 83. eqdamage.mod L30 (v4.9.8) names the tuple RTC
  inside the loop over RDCUR(R,CUR), so GAMS does not hold it to the loop's
  region (G135): a DAM_COST in a currency that any region discounts in now
  enters RXX (`dam_prep!`, `src/model/eqdamage.jl`). Crafted case
  demo12_damcur; its GAMS reference and layers 1 to 3 are still to come.
