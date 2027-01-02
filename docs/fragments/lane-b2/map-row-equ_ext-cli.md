kind: map-row
---
+ | `mod_vars.cli`, `equ_ext.cli`, `mod_ext.cli` | mod_vars.cli L10-26 (maindrv.mod L78), equ_ext.cli L13-110 (L80, before equ_ext.vda), mod_ext.cli L9-13 (L84); the %STAGES% texts refused | `src/ext/cli/equ_ext.jl` (`mod_vars_cli!`, `bnd_cli!`, `eq_cli!`, `eq_climax!`) | M1.7 (8) | done, 2 Jan 2027 | rows by hand (`test/unit/test_m17_cli_model.jl`, CI); demo12_cli, demo12_clifor and demo12_cliuc to the optimum with HiGHS; layers 1 to 3 pass on the three against GAMS, `as_run` and `reduce_off`, from the dump and the DD files |
