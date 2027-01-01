kind: map-row
---
+ | `mod_vars.abs` | L10-49 (maindrv.mod L78; L51-54 are macro names for the spines, refused) | `src/ext/abs/mod_vars.jl` (`abs_vars!`, `mod_vars_abs!`, `bnd_abs!`) | M1.7 (7) | translated 1 Jan 2027 | the data by hand from the statements on the crafted case demo12_abs (`test/unit/test_abs_prep.jl`, CI); layers 1 to 3 pass on demo12_abs against GAMS 54, both variants, from the dump and from the DD files; the gates of demo12_absstp and demo12_abstso are to be run again after M1.3 changes 86 and 85; the bounds in `test/unit/test_abs_rows.jl` |
