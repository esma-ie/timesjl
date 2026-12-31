kind: request
target: docs/m13-plan.md
---
Three more places read STAGES, SPINES or SENSIS without dropping quotes,
found in round 3 of M1.3 change 74a. They were outside that round's files.
None of them lets a stochastic model through: with a quoted value the run is
refused elsewhere. Each could read `switch_yes` or `stages_yes`
(`src/model/sow_tags.jl`).

1. `stp_unported` (`src/model/solve_stp.jl`): a stepped run with STAGES
   'YES' in quotes is not listed there. `stp_init!` still stops, at
   `bounds_unported`, but with "stochastic bounds (STAGES)" and not with
   the message for solve.stp L10-13.
2. `eqobjinv_prep_unported` (`src/model/eqobjinv_prep.jl`): STAGES in quotes
   is not listed, nor SPINES or SENSIS alone in any form, though eqobjinv.mod
   L296 is `$IFI NOT %STAGES%==YES`. In a run from the DD files `init_ext!`
   refuses first; from a coef dump the step runs and `generate!` refuses.
3. `objann_on` (`src/model/eqobjann.jl`): a third copy of maindrv.mod L33-36.
   A quoted STAGES or SPINES leaves OBJANN on. `generate!` refuses first.
