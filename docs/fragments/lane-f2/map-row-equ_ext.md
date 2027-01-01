kind: map-row
---
+ | `equ_ext.abs` | L11-31 (data statements before the SOLVE, maindrv.mod L80); L35-208 (EQ_BS00 to EQ_BS28, 19 equations); `mod_ext.abs` L9-28 (all of them in the MODEL) | `src/ext/abs/equ_ext.jl` (`equ_ext_abs!`, `abs_afs_off`), `src/ext/abs/eq_bs.jl` (`eq_bs!`) | M1.7 (7) | translated 1 Jan 2027; STAGES YES stays refused by its switch | by hand from the statements on the crafted cases demo12_abs, demo12_abstso and demo12_absstp, as rows and as solves with HiGHS (`test/unit/test_abs_rows.jl`, CI); GAMS reference and gates still to run |
