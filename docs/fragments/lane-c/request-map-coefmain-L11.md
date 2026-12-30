kind: request
target: docs/gams-julia-map.md
---
When the call of `stages_stc!` goes into `coef_cpt!` (the lane's claim on
`src/coef/coef_cpt.jl`, handoff of 30 Dec 2026), two rows of the main table
change with it. Not before: until then they are right as they stand.

- The row `coefmain.mod` L11 (`src/coef/coef_cpt.jl`, `coef_cpt!`): its
  status "done (STAGES refused)" becomes "done; under %STAGES% YES in any
  case L11 is not compiled (`$IFI NOT %STAGES%==YES`) and `coef_cpt!` calls
  `stages_stc!` in its place (maindrv.mod L65; M1.3 change 72)".
- The row `maindrv.mod` L62-73 (coefficient stage): add "stages.stc L65
  (`stages_stc!`, M1.3 change 72)" to its line list.

And in "Untranslated paths that stop generation", the entry of
`coef_cpt_unported` for "coefmain.mod L11 (STAGES YES)" goes, if the table
has one.
