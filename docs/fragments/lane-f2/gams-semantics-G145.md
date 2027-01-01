kind: gams-semantics
---
+ | G145 | EQ_BS27 for a process with BS_MAINT but no start-up data at the timeslices (RPS_UPS empty) has no variable on the left: a process whose past capacity has an availability below 1 makes the model infeasible. Read from the source, and met in TIMES.jl with HiGHS while the crafted case demo12_abs was made; that GAMS ends such a run as infeasible was not run. (M1.7 change 7) | equ_ext.abs L197-203, eqactups.vda L12-21 (`eq_bs_maint!`, src/ext/abs/eq_bs.jl) |
