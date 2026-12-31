kind: status
---
- 31 Dec 2026: M1.5 change 22 c: OBJANN YES in a stepped run is
  translated. No stepped code was needed: solve.stp has no line on
  OBJANN, eqobjann.tm runs once before the loop, and its rows are over
  all periods in every step. The refusal is narrowed to a stepped run
  with early retirements, refused by choice for want of a reference.
  Crafted case demo12_objannstp; the gate on its three steps is to come.
