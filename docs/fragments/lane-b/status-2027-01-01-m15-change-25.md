kind: status
---
- 1 Jan 2027: M1.5 change 25: user constraints with VAR_UC not YES
  (eqmain.mod L197-232, equcwrap.mod L13, equserco.mod L112-114): the rows
  EQE_, EQG_ and EQL_UC* without slack variables. Layers 1 to 3 PASS on
  the crafted cases demo12_ucnoslk, demo12_ucnot and demo12_ucyes, both
  variants, from the DD files against their references (24 PASS lines per
  case, no FAIL).
