kind: request
target: docs/m15-plan.md
---
For the merge of M1.5 change 18 with change 25: `switch_table`
(`src/dd/controls.jl`) must keep the form of VAR_UC as `run_switches` does
now. In its loop, after the TIMESED line:
`k == "VAR_UC" && (sw[VAR_UC_SCOPE] = scoped ? "SET" : "SETGLOBAL")`.
The test set "the form of the run file's line" in
`test/unit/test_m15_var_uc.jl` fails when the merge loses it.
