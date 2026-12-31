kind: request
target: docs/m13-plan.md
---
Two places in `src/model/sow_tags.jl`, outside lane C's paths (found while
building M1.3 change 74a; the managing session numbers the change or gives
it to change 75).

1. `sow_tags` (L96-97) tests the STAGES switch as the run file wrote it:
   `get(switches, "STAGES", "") == "YES"`. GAMS tests it at maindrv.mod L66
   (v4.9.8), after L33-35 have set it: L33 gives YES for STAGES YES in any
   case (`$IFI`), L35 gives YES for SPINES YES, L34 gives `Yes` for SENSIS
   YES. So a run file with `$SET SPINES YES` and no STAGES line has the
   stochastic tags in GAMS and the deterministic ones in TIMES.jl: from
   GAMS's pre-solve dump of demo12_spines, both variants, the builders make
   EQ_ rows and VAR_ columns where GAMS's matrix has ES_ and VAS_. The same
   holds for a run file that writes `$SET STAGES yes`. `stages_stc(tm)`
   (`src/ext/stc/recurrin.jl`) is %STAGES% after L33-35; the test should be
   `stages_stc(tm) == "YES"`. No deterministic run changes: without one of
   the three switches `stages_stc` gives the run's own value.
2. The tags are built once, when the model object is made, from SW_T, SW_TSW
   and SOW as the data then holds them. In a run from the DD files or from
   an early checkpoint these are empty until `stages_stc!` has built them
   (maindrv.mod L65, then the tags at L66). The tags need filling again
   after `stages_stc!`, before the model is generated. This matters when
   the refusal of a STAGES run at init_ext goes (the last part of change
   74); from GAMS's pre-solve dump, as in the check of 74a, the data is
   there when the object is made.
