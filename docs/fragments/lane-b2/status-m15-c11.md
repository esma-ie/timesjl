kind: status
---
- 30 Dec 2026: M1.5 change 11: the run option OBJANN YES, the annualised objective (eqobjann.tm, eqobjcst.tm; eqobj.mod L70, mod_equa.mod L31 and L49): `src/model/eqobjann.jl`. Layers 1 to 3 on the crafted cases demo12_objann and demo12_objannret (workstation, reduce_off and as_run; HiGHS against GAMS/CPLEX's objective). Still refused with a message: OBJANN with DAM_COST data, with elastic demand aggregates, in a stepped run, with SENSIS.
