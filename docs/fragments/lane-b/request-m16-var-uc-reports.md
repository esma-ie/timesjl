kind: request
target: docs/m16-plan.md
---
From M1.5 change 25, for the reports of a run with VAR_UC not YES:
- Change 13 (rptmisc.rpt L164-192): L166, `$IF NOT %VAR_UC%==YES $GOTO
  UC_DONE`, skips L167-190, so PAR_UCSL, PAR_UCSM and PAR_UCMAX have no
  record from there when VAR_UC is not YES. The `$LABEL UC_DONE` and the line
  after it (the RPT_OPT UCN.9 filter of PAR_UCSL) still run.
- Change 20 (par_uc.rpt): rptmain.rpt L253 and rptlite.rpt L161 include it
  when VAR_UC is not YES.
- Both need the value the model was built with (`var_uc`,
  `src/model/equserco.jl`), not the run file's line: a stepped run, UC_TIME or
  UC_UCN data and licence level 2 set YES. The report state takes its switches
  from the run file alone (`src/report/rpt_state.jl`), so it has neither the
  data's note (`UC_CARD`) nor the level.
