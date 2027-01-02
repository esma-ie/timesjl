kind: status
---
- 1 Jan 2027: M1.3 change 86. In a stepped run, solve.stp L115 (v4.9.8) takes
  the vintages after the step out of V. The dispatching costs (eqobjvar.mod
  L36-39) and the costs on flows tied to capacity (cal_caps.mod L17) in
  `eq_objvar!` did not test it and held terms of later vintages; now they do.
  Found by the gate of the crafted case demo12_absstp, which passes
  layers 1 to 3 in every step with it.
