kind: request
target: docs/m15-plan.md
---
In the table of "The changes", add this row (a new number, which the kind
`plan-row` does not take):

| 27 | Done, 1 Jan 2027 ("Change 27 as built", below). BENCOST, DUMPSOL and SOLANS YES, and SOLVEDA YES without VDA, refused before the solve (m16-q6, m16-g4; from M1.6 change 18, audit-5) | rptmain.mod L14-15, L17-25, L47; rpt_objc.rpt L20-21, L90-126; maindrv.mod L57, L105, L114 | unit tests; the `$IF` lines on GAMS 54.6.1, compile only |

In "Report options (BENCOST, DUMPSOL, SOLANS: refused; ...) are pending on M1.6
changes 4, 12 and 18": the three are refused since M1.5 change 27.

In the list of names "classed translated or refused [that] are not named in
`src/` yet (BENCOST, DUMPSOL, ...)": BENCOST, DUMPSOL, SOLANS and SOLVEDA are
named there since change 27.

Not in the plan, but stale for the same reason in `scripts/m15_controls.toml`
(rows this lane did not own): SUPZERO's pending line (the two refusals it rests
on exist now), and the notes of VY and WHTYPE ("to be refused in M1.6 change 18").
