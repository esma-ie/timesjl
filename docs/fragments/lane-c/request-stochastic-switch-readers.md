kind: request
target: docs/m13-plan.md
---
Six more places read STAGES, SPINES or SENSIS in their own way, found in
round 3 of M1.3 change 74a and in its reading. They were outside that
round's files. None of them lets the rows or bounds of a stochastic model
through: the run is refused elsewhere. Items 3 and 5 are about data, where
that does not hold: OBVANN is written (3) and RPCG_PTRAN kept (5) where GAMS
does not. Items 1 to 5 could read `switch_yes`, `stages_switch` or
`stages_yes` (`src/model/sow_tags.jl`).

1. `stp_unported` (`src/model/solve_stp.jl`): a stepped run with STAGES
   'YES' in quotes is not listed there. `stp_init!` still stops, at
   `bounds_unported`, but with "stochastic bounds (STAGES)" and not with
   the message for solve.stp L10-13.
2. `eqobjinv_prep_unported` (`src/model/eqobjinv_prep.jl`): STAGES in quotes
   is not listed, nor SPINES or SENSIS alone in any form, though eqobjinv.mod
   L296 is `$IFI NOT %STAGES%==YES`. In a run from the DD files `init_ext!`
   refuses first; from a coef dump the step runs and `generate!` refuses.
3. `objann_on` (`src/model/eqobjann.jl`): a third copy of maindrv.mod L33-36.
   A quoted STAGES or SPINES leaves OBJANN on, where GAMS turns it off (L36).
   In a run from the DD files `init_ext!` refuses first, and `generate!`
   refuses a model from a dump. But `eqobjann_prep!` called on a coef dump
   is not refused: with OBJANN YES it writes annualised data (OBVANN) that
   GAMS does not make.
4. `objann_unported` (`src/model/eqobjann.jl`): its test of OBJANN with
   SENSIS reads SENSIS without dropping quotes. `init_ext!` and `generate!`
   refuse such a run.
5. `coef_ext.vda` L75 in `src/coef/coef_ext.jl`: SENSIS is read as the run
   file wrote it, without dropping quotes, and not as maindrv.mod L36 leaves
   it ('NO' when %STAGES% is exactly YES). With SPINES YES and SENSIS YES,
   GAMS clears RPCG_PTRAN and TIMES.jl keeps it. `init_ext!` and `generate!`
   refuse such a run. This is the open request of
   `request-coef-ext-sensis.md`, which has the details and the check.
6. `stages_at_init_ext` (`src/dd/controls.jl`): a copy of maindrv.mod L33-35
   on the values of the DD reader, for init_ext.vda L133. It compares
   without dropping quotes or blanks. It was not compared with GAMS.
