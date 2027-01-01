kind: gams-semantics
---
+ | G146 | EQ_BS24 depends on REDUCE for an end-use process whose FLO_FUNC starts from its input and not from its primary group. With REDUCE YES the input has become the activity times ACT_FLO and the process can give a downward reserve; with REDUCE NO no term of L175-179 finds the input, the right side is 0 and it can give none. The two variants are then different LPs, in GAMS too: the crafted case demo12_abs passes layer 2 with both (process RSVDRG; GAMS 54, 1 Jan 2027). (M1.7 change 7) | equ_ext.abs L170-179 (`eq_bs_enduse!`, src/ext/abs/eq_bs.jl) |
