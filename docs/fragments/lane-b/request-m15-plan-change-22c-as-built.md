kind: request
target: docs/m15-plan.md
---
M1.5 change 22 c as built, for the OBJANN section ("Refused with a
message" and the checks). What GAMS did in the reference of
demo12_objannstp (demo12_objann with TIMESTEP 20; GAMS 54.6.1, both
variants): the run compiles and solves in three steps (the first
over 2005 to 2020), each optimal. solve.stp has no line on OBJANN,
COEF_OBINV, COEF_OBFIX or VAR_ANNCST. eqobjann.tm L37-100 runs once, at
eqobj.mod L70, before the loop, where eqobsalv.mod L23-25 has cleared
SALV_INV and skipped L26-83. So COEF_OBINV is computed without a salvage
share (L53): 444 records against 448 in demo12_objann; 120 records, of
the vintages 2015 to 2050 that have a salvage share there, are higher,
and the four records of the past vintages 1960 and 1980 of ELCREHYD00
are absent; the other 324 are equal. COEF_OBFIX is equal (346 records).
The coefficients are the same after every step. Every step's model holds
EQ_ANNINV, EQ_ANNFIX and EQ_ANNVAR for all six periods (12 rows each;
eqobjcst.tm L17, L32, L49 are over R,T, not %R_T%), 6 EQ_OBJANN rows and
36 VAR_ANNCST columns, none fixed. The steps have 2,235, 1,167 and 574
rows and 3,039, 2,250 and 1,983 columns as run.

The code: no stepped code changed (`src/model/solve_stp.jl` is
untouched). `eqobsalv_prep!` already clears SALV_INV in a stepped run
before `eqobjann_prep!`, and `eq_objann!` writes its rows over all
periods. Only `objann_unported` (`src/model/eqobjann.jl`) changed: a
stepped run is refused only with early retirements (VNRET defined, or a
PRC_RCAP member), where the retirement terms of EQ_OBJANN (eqobjann.tm
L27-28) and EQ_ANNFIX (eqobjcst.tm L39) would read the OBJ_SUMS, OBJSCC
and RVPRL that solve.stp L127-128 recompute in each step. By the source
GAMS runs that too; the refusal is a choice for want of a reference (a
stepped demo12_objannsal would give one).

Checks: a probe on the reference, no solve, with TIMES.jl's own state
from GAMS's ppm dump and GAMS's levels between the steps: COEF_OBINV,
COEF_OBFIX, SUM_OBJ and OBVANN equal GAMS's pre-solve dump, and in each
of the three steps all 958 sets and parameters of the step's dump (layer
1) and the step's LP (layer 2) match at 1e-9, both variants.
`test/unit/test_m15_objann.jl`: from the DD files, the state before the
loop against demo12_objann's and the first step's model (the three
families over six periods; GAMS's 2,235 rows, 3,039 columns and 12,744
nonzeros). Owed: the gate on demo12_objannstp (layers 1 to 3 in each
step, from the dump and from DD files, on GAMS's and on TIMES.jl's own
levels). Not tested: OBJANN YES in a stepped run with elastic demands
(TIMESED YES without MI_DMAS; each is translated, the pair has no case),
and with OBJ ALT or LIN.
