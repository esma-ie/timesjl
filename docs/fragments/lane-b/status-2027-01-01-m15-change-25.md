kind: status
---
- 1 Jan 2027: M1.5 change 25: user constraints with VAR_UC not YES
  (eqmain.mod L197-232, equcwrap.mod L13, equserco.mod L112-114): the rows
  EQE_, EQG_ and EQL_UC* without slack variables. Layers 1 and 2 PASS on
  the crafted cases demo12_ucnoslk, demo12_ucnot and demo12_ucyes, both
  variants, against GAMS's pre-solve and CONVERT runs; layer 3 waits for
  their references.
