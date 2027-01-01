kind: status
---
- 1 Jan 2027: M1.3 change 81: a row whose variables are all fixed and whose
  constant misses by more than 1e-6 stops the run (dynslite.vda L114,
  HOLDFIXED, dynamic timeslices only). GAMS 54.6.1 by default
  (`tolInfeas` not set) stops from 1e-15 on (G134); between the
  two TIMES.jl goes on with a warning that names the row.
  The LP of every public fixture is unchanged.
