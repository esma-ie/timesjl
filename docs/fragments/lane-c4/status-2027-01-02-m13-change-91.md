kind: status
---
- 2 Jan 2027: M1.3 change 91, `%name%` and `%1` put in as GAMS does, in one
  pass from left to right (G183). A STAGES or SPINES run file with its report
  files now compiles to the end, and a SENSIS one no longer compiles reports
  that GAMS skips (rptlite.rpt L134, v4.9.8). Every other run file under
  `reference/dd` compiles to the same data as before. A syntax error in an
  included file now names that file, not the run file.
