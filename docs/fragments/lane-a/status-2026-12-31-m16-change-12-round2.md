kind: status
---
- 31 Dec 2026: M1.6 change 12, part 1, round 2 after its first reading:
  L18 with no timeslice below a storage timeslice is translated as GAMS
  does it (+INF where NCAP_YES holds, nothing elsewhere: G121) and no
  longer stops; an EPS COEF_PVT gives an EPS R_DF (G122). G123 records
  where GAMS evaluates a division: L17, L18 and L44 are divided exactly
  where GAMS divides. G114 and G115 are now run in GAMS. The crafted case
  `demo12_rptmisc` has its activity bound at 0.02 (was 0.05), so that the
  capacity falls below the filter's threshold too.
