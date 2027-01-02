kind: request
target: docs/m16-plan.md
---
M1.5 change 27 took four refusals out of change 18 (audit-5). In row 18 of the
table of changes, "the refusals (rptmain.rpt, DUMPSOL, SOLANS, BENCOST, the
MACRO, ETL and extension reports) raised before the solve" becomes "the
refusals of the MACRO, ETL and extension reports, raised before the solve
(rptmain.rpt, DUMPSOL, SOLANS and BENCOST: M1.5 change 27)", and L15, L25 and
L47 of rptmain.mod go out of its source column.

In "Two smaller points. Change 18: BENCOST, DUMPSOL and SOLANS are named
nowhere in `src/` today, so a run file that sets one runs without a word until
that change is in": they are refused since M1.5 change 27. "Change 18 covers
SOLVEDA YES without VDA, not this value": M1.5 change 27 covers it. SOLVEDA 1
set by the run file stays open.
