kind: request
target: docs/discrepancies.md
---
The ABS extension behaves as follows in places where a reader may expect something else. TIMES.jl does as the
source says. Each needs a G number before it becomes a row of "GAMS semantics confirmed"; none is run in GAMS yet,
so they could wait for the references.

1. EQ_BS01 with BS_OMEGA 1: the deterministic demand for a reserve has no effect. L60-70 makes two rows for the demand: for `UP` the net supply is at least BS_LAMBDA times the probabilistic demand; for `LO` the net supply plus BS_LAMBDA times the deterministic demand is at least 0, which always holds, as both are positive variables. Read from the source, not run in GAMS. Where: equ_ext.abs L60-70 (`eq_bs_demand!`, src/ext/abs/eq_bs.jl).
2. EQ_BS02, the storage term: the factor RS_FR*(1+RTCS_FR) stands before the discharge only. The charging flow VAR_SIN is subtracted with coefficient 1, times the sign of GR_GENMAP. A process that is not a storage is added with a plus sign whatever the sign of GR_GENMAP. Read from the source, not run in GAMS. Where: equ_ext.abs L73-85 (`eq_bs_demand!`, src/ext/abs/eq_bs.jl).
3. BS_MAINT longer than the cycle of its timeslice means off-line all the time (EPS), and the test passes through the timeslice tree. 300 h given at ANNUAL is less than a year, but L28-30 tests the levelled values at S and W, where the cycle is a day; they are longer than 24 h, RS_TREE of S holds ANNUAL, and so the ANNUAL value becomes EPS too. Read from the source and reproduced by hand (test_abs_prep.jl), not run in GAMS. Where: equ_ext.abs L28-30 (`equ_ext_abs!`, src/ext/abs/equ_ext.jl).
4. EQ_BS27 for a process with BS_MAINT but no start-up data at the timeslices (RPS_UPS empty) has no variable on the left: a process whose past capacity has an availability below 1 makes the model infeasible. Met while the crafted case was made (HiGHS, TIMES.jl); read from the source for GAMS, not run there. Where: equ_ext.abs L197-203, eqactups.vda L12-21 (`eq_bs_maint!`, src/ext/abs/eq_bs.jl).
5. EQ_BS24 depends on REDUCE for an end-use process whose FLO_FUNC starts from its input and not from its primary group. With REDUCE YES the input has become the activity times ACT_FLO and the process can give a downward reserve; with REDUCE NO no term of L175-179 finds the input, the right side is 0 and it can give none. The two variants are then different LPs. Read from the source and seen in TIMES.jl (process RSVDRG of demo12_abs), not run in GAMS. Where: equ_ext.abs L170-179 (`eq_bs_enduse!`, src/ext/abs/eq_bs.jl).
6. EQ_BS26 with dynamic timeslices: the sum over the timeslices of the process (BS_PRS) has no RTS condition, and dynslite.vda L117-127 does not fix VAR_BSPRS. A bound given at ANNUAL therefore counts reserve columns of timeslices that are turned off in the period, which no other row holds: a lower bound can be met by them at no cost. Read from the source and seen in TIMES.jl (demo12_abstso), not run in GAMS. Where: equ_ext.abs L191-194, dynslite.vda BOUNDS (`eq_bs_bound!`, src/ext/abs/eq_bs.jl).

Not confirmed (each needs a U number if it is to be a row):

1. The place of the EQ_BS rows among GAMS's rows. They are made after the gas-grid rows; layer 2 matches by name and
   does not see the order.
2. Everything in this change against a GAMS run.
