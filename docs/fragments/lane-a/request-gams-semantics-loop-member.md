kind: request
target: docs/discrepancies.md
---
A row for the table "GAMS semantics confirmed", for M1.6 change 12, part 2. The lane has no G
number for it: please replace G-next. (The `gams-semantics` kind takes a number only, so the row
stands here.)

| G-next | The set of a loop, used by its own name inside the body, is the loop's current member: inside `LOOP(NRG_TYPE(U2)$RPT_OPT(U2,'1'), ...)`, `NRG_TMAP(R,NRG_TYPE,C)` is read for the member the loop is at. With two types and two options each commodity gets the value of its own type; a type without the option writes nothing. Run as a small GAMS program (GAMS 54.6.1, the first reading of M1.6 change 12, part 2, 31 Dec 2026). | rptmisc.rpt L130-132 (`rptmisc_pout!`, src/report/rptmisc.jl). |
