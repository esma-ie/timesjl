kind: request
target: docs/m15-plan.md
---
For `src/run.jl`, a claim (rule D) that M1.5 change 25 asked for and had
no answer to. `run_switches` should record how the run file set VAR_UC, as
`VAR_UC_SCOPE` = "SET" or "SETGLOBAL" (a later `$SETGLOBAL` does not replace a
`$SET`). Without it a run with VAR_UC not YES and UC_TIME or UC_UCN data is
refused, and the gate reports demo12_ucnot and demo12_ucyes as not
translated. The patch is in the hand-off note of the change. On the branch of
M1.5 change 18 the same record belongs in `switch_table`
(`src/dd/controls.jl`). Two smaller claims are in the note too:
`src/ext/stc/stages.jl` (the abort of stages.stc L21) and
`src/prep/preppm.jl` (U50).
