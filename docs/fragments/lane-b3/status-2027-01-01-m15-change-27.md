kind: status
---
- M1.5 change 27 (1 Jan 2027, lane B3): a run file that sets BENCOST YES, DUMPSOL
  YES or SOLANS YES, or SOLVEDA YES without VDA YES, is refused with a message
  before the solve (m16-q6, m16-g4); until now TIMES.jl went on without one,
  but for the last, which the refusal of VDA already stopped. Each is compared as the GAMS line that reads it, and none
  is refused where GAMS does not read it (a run with no reports; DUMPSOL and
  BENCOST with STAGES YES). Unit tests; the comparisons on GAMS 54.6.1, compile
  only.
