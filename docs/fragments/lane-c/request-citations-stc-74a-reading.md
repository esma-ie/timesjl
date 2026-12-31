kind: request
target: docs/m13-plan.md
---
Three texts outside the diff of M1.3 change 74a, reported by its second
reader (31 Dec 2026). None changes what is translated.

1. `src/model/sow_tags.jl` cites v4.9.7 in its header and in ten docstrings
   (setglobs.gms L345-348 and L363-365, stages.stc L12-15, maindrv.mod
   L65-67, bnd_set.mod L23-25, bndmain.mod L42). Round 2 of 74a set v4.9.8
   on the one docstring it rewrote (`sow_tags`). The others need their line
   numbers checked against v4.9.8.
2. `src/ext/vda/powerflo.jl`, the docstring of `POWERFLO_VARS` and its
   three descriptions cite powerflo.vda L196-199 for the declarations. In
   v4.9.8 they are L208-211 (`POSITIVE VARIABLES` L208, `%VAR%_GRIDIO`
   L209, `%VAR%_XCAP` L210, `%VAR%_COMAUX` L211).
3. The header of `src/model/mod_vars.jl` says the stochastic expansions
   (stages.stc L12) are out of Phase 1 scope. They are in since change 73
   and 74a (`src/ext/stc/mod_vars.jl`); the header also cites v4.9.7.

Also for 74f (the extensions' families under the tags), named in the header
of `src/ext/stc/mod_vars.jl`: `powerflo_vars!` declares VAR_GRIDIO,
VAR_XCAP and VAR_COMAUX whatever the tags; `bnd_powerflo!` returns without
a bound when VAS_COMAUX is not declared; `gg_ire!`
(`src/ext/vda/gasgrids.jl`) names VAR_ACT and VAR_IRE with `tagged=false`.
