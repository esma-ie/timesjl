kind: map-row
---
+ | `ppm_ext.cli` | L10-71 (maindrv.mod L58, before ppm_ext.dsc and ppm_ext.vda) | `src/ext/cli/ppm_ext.jl` (`ppm_ext_cli!`; `cli_unported`: what stays refused) | M1.7 (8) | done, 2 Jan 2027 | the verbatim statements run by GAMS 54.6.1 on 320 and 300 made-up states, no difference at 1e-12; unit tests by hand (`test/unit/test_m17_cli_data.jl`, CI) |
