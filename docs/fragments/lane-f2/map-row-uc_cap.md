kind: map-row
---
+ | `uc_cap.mod`, `eqlducs.vda` | uc_cap.mod L44-50 (reserve flows in the RS family of user constraints); eqlducs.vda L60-61 (the macro SPRSV of eq_sudload) | `src/ext/abs/uc_cap.jl` (`uc_cap_reserve!`, `sprsv!`), called from `equserco.jl` and `eqlducs.jl` | M1.7 (7) | translated 1 Jan 2027 | by hand from the statements on the crafted cases demo12_abs, demo12_abstso and demo12_absstp, as rows and as solves with HiGHS (`test/unit/test_abs_rows.jl`, CI); GAMS reference and gates still to run |
