kind: request
target: docs/m15-plan.md
---
M1.5 change 22 c as built, for the OBJANN section ("Refused with a
message" and the checks). What GAMS did in the reference of
demo12_objannstp (demo12_objann with TIMESTEP 20; GAMS 54.6.1, both
variants): the run compiles and solves in three steps (the first
over 2005 to 2020), each optimal. What is computed once: solve.stp has no
line on OBJANN, COEF_OBINV, COEF_OBFIX or VAR_ANNCST, and eqobjann.tm
L37-100 runs only at eqobj.mod L70, before the loop, where eqobsalv.mod
L23-25 has cleared SALV_INV and skipped L26-83. So COEF_OBINV is computed
without a salvage share (L53), and without decommissioning costs for any
vintage: COR_SALVD is assigned only at eqobsalv.mod L73, so it is empty
at that moment and the term of eqobjann.tm L59-60 is zero (G126). It has
444 records against 448 in demo12_objann; 120 records, of the vintages
2015 to 2050 that have a salvage share there, are higher; the four
records of the past vintages 1960 and 1980 of ELCREHYD00, which hold a
decommissioning cost only, are absent; the other 324 are equal. With
SUM_OBJ('OBJSAL','OBJSAL') = 0 (L17) no salvage is credited either.
COEF_OBFIX is equal (346 records). The two parameters are the same after
every step.

What changes per step: the contents of the rows, which read symbols of
the step when they are generated. V: solve.stp L115 takes the FORWARD
periods out, and with them the vintages of RTP_CPTYR(R,V,T,P) in
EQ_ANNINV and EQ_ANNFIX. Y_EOH: solve.stp L118-119 ends it at the step's
last year, which EQ_ANNVAR reads through %TPULSE% (eqobjvar.mod L14-17).
The fixes of the earlier (L200-220) and the pending periods (L268-281).
Under LINFLO (OBJ LIN, or OBJ ALT without OBLONG) also OBJ_PVT
(coef_alt.lin L46-47, through solve.stp L124). The reference shows it, in
nonzeros of the two regions' rows together, as run: EQ_ANNINV for 2030
has 201, 290 and 290 in the three steps, EQ_ANNVAR for 2050 has 2, 2 and
148. Every step's model holds
EQ_ANNINV, EQ_ANNFIX and EQ_ANNVAR for all six periods (12 rows each;
eqobjcst.tm L17, L32, L49 are over R,T, not %R_T%), 6 EQ_OBJANN rows and
36 VAR_ANNCST columns, none fixed. The steps have 2,235, 1,167 and 574
rows and 3,039, 2,250 and 1,983 columns as run.

The code: no stepped code changed (`src/model/solve_stp.jl` is
untouched). `eqobsalv_prep!` already clears SALV_INV in a stepped run
before `eqobjann_prep!`, and `eq_objann!` writes its rows over all
periods from the step's V, Y_EOH, OBJ_PVT and fixes, as every other row
of a step is written. Only `objann_unported` (`src/model/eqobjann.jl`) changed: a
stepped run is refused only with early retirements (VNRET defined, or a
PRC_RCAP member). The retirement term of EQ_OBJANN (eqobjann.tm L27-28)
would then read OBJ_SUMS, OBJSCC, OBJ_DCEOH (solve.stp L127, by
eqobsalv.mod L23-83) and RVPRL (solve.stp L128) as each step recomputes
them; that of EQ_ANNFIX (eqobjcst.tm L39: prepret.dsc L134-156) RVPRL,
Y_EOH and, under LINFLO, OBJ_DIVIV (coef_alt.lin L156). By the source
GAMS runs that too; the refusal is a choice for want of a reference (a
stepped demo12_objannsal would give one).

Checks: a probe on the reference, no solve, with TIMES.jl's own state
from GAMS's ppm dump and GAMS's levels between the steps: COEF_OBINV,
COEF_OBFIX, SUM_OBJ and OBVANN equal GAMS's pre-solve dump, and in each
of the three steps all 958 sets and parameters of the step's dump (layer
1) and the step's LP (layer 2) match at 1e-9, both variants.
`test/unit/test_m15_objann.jl`: from the DD files, the state before the
loop against TIMES.jl's own of demo12_objann, and the first step's model
(the three families over six periods; GAMS's 2,235 rows, 3,039 columns
and 12,744 nonzeros). The gates on demo12_objannstp, from the DD files
and from the dump, with solve, both variants, passed at 9c1dd9d.

Not tested, for want of a case; OBJANN YES in a stepped run:

- with elastic demands (TIMESED YES without MI_DMAS; each is translated,
  the pair has no case);
- with OBJ ALT or LIN (OBJ_PVT and the divisors then change per step);
- with ANNCOST LEV (eqobjann.tm L69);
- with shapes or NCAP_CPX on the fixed costs (L81-90), or with OBJ_SUMIVS,
  the decommissioning surveillance (L93);
- with past vintages of PRC_RESID (L63-64, L96-98);
- with G_OVERLAP given;
- with more than one currency.

Layer 4 (the reports) of a stepped OBJANN run is not compared.
