kind: request
target: docs/m13-plan.md
---
For change 75 (SPINES), found at the second reading of M1.3 change 74a.
`stp_model` (`src/model/bnd_stp.jl`), the model of one step of a TIMESTEP
run, builds its object with the inner constructor. So it does not make the
call `mod_vars_stc!(tm)` that `TimesModel(data; ...)` makes
(`src/model/equations.jl`). No run reaches it with the stochastic tags
today: `stp_init!` refuses. When SPINES with TIMESTEP is translated,
`stp_model` must call `mod_vars_stc!` after its tags are made. Without it a
term written with `tagged=false` finds the VAR_ family still declared and
makes a VAR_ column, with no error.
