kind: gams-semantics
---
+ | G142 | In EQ_BS01 with BS_OMEGA 1 the deterministic demand for a reserve has no effect. equ_ext.abs L60-70 makes two rows for the demand: for `UP` the net supply is at least BS_LAMBDA times the probabilistic demand; for `LO` the net supply plus BS_LAMBDA times the deterministic demand is at least 0, which always holds, as both are positive variables. Read from the source; the rows are GAMS's own in the crafted case demo12_abs (FCRP of REG1; GAMS 54, layer 2, both variants). (M1.7 change 7) | equ_ext.abs L60-70 (`eq_bs_demand!`, src/ext/abs/eq_bs.jl) |
