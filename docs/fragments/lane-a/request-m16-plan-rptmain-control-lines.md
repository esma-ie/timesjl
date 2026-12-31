kind: request
target: docs/m16-plan.md
---
In "The changes": name who owns five compile-time control lines of TIMES v4.9.8 that no row
covers as code. They decide whether and how the report steps run; none assigns a symbol.

- rptmain.mod L21 (`$IF DEFINED VAR_NTX $GOTO FINISH`) and L22 (`$IF %STAGES% == YES $GOTO
  OTHER_REP`). Row 3 cites rptmain.mod L10-23, but its code (the sets of solsetv.v3) does not
  act on them.
- rptmain.mod L26 (`$IFI %SOLVEDA% == '1' $BATINCLUDE rptlite.rpt S WW, "'1',"`): the include
  itself. Row 4 starts at rptlite.rpt L10.
- rptlite.rpt L11 (`$IF '%4'=='NO' $GOTO REPORT`) and L134 (`$IF "%3%SOLVEDA%%3"=="1" $EXIT`).
  Row 4 cites L10-134; `rptlite!` has no guard for either (the head of src/report/rptlite.jl).

Suggested: the managing session owns them with the registration of the report steps
(`RPT_STEPS`, src/report/rpt_state.jl), and the wiring of M1.6 change 18 decides for a run
whether the steps run. The lane of change 4 translated none of them.
