kind: status
---
- 1 Jan 2027: M1.3 change 85. Under dynamic timeslices, dynslite.vda L85-86
  (v4.9.8) clear RCS_COMBAL and RCS_COMPRD over BD, so the 'N' records of a
  timeslice turned off stay; `dynslite_reduce!` removed them. A difference in
  layer 1 only: no row, column or right side reads them. Found by the gate of
  the crafted case demo12_abstso, which passes
  layers 1 to 3 with it.
