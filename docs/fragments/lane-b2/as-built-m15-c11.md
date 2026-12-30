kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 11 as built (30 Dec 2026)

The run option OBJANN YES, the annualised objective: `src/model/eqobjann.jl`,
from eqobjann.tm L9-100 and eqobjcst.tm L17-63 (TIMES v4.9.8), which
eqobj.mod L70 includes under `$IFI %OBJANN%==YES`, without arguments (so
the `$IF %1==N $GOTO COEF` of L14 is false: G80).

- **The switch** (`objann_on`): any case of YES, after maindrv.mod L33-36:
  STAGES or SPINES YES set OBJANN to NO; SENSIS YES sets STAGES to `Yes`,
  which the case-exact L36 does not read, so OBJANN stays on (G82).
- **The data** (`eqobjann_prep!`, pre-solve step `eqobjann_prep` in
  `PRESOLVE_STEPS`, after `eqobsalv_prep`): OBVANN and
  SUM_OBJ('OBJSAL','OBJSAL') = 0 (L16-17); COEF_OBINV and COEF_OBFIX
  (L37-98), statement by statement; OBJ_SUMSI and COEF_CRF cleared (L100).
  Under OBJANN the step owns SUM_OBJ and OBJ_SUMSI in the probe: the symbol
  lists of `eqobjinv_prep` and `eqobsalv_prep` leave them out then, and
  only then.
- **The rows** (`eq_objann!`, called by `eq_obj!` in the place of
  `eq_objinv!`, `eq_objfix!`, `eq_objvar!` and `eq_objsalv!`: mod_equa.mod
  L31 takes EQ_OBJINV, EQ_OBJFIX, EQ_OBJVAR and EQ_OBJSALV out of the model
  and L49 adds the four families): EQ_OBJANN(OBVANN,R,CUR) (eqobjann.tm
  L25-29), EQ_ANNINV, EQ_ANNFIX and EQ_ANNVAR(R,T,CUR) (eqobjcst.tm L17-26,
  L32-43, L49-63), with the variable VAR_ANNCST(OBV,R,ALLYEAR,CUR), positive
  (eqobjann.tm L18).
- **The two included bodies.** EQ_ANNVAR is the body of eqobjvar.mod with
  T controlled by the row (`$BATINCLUDE eqobjvar.mod mod *`, L51; G81), and
  EQ_ANNFIX includes prepret.dsc OBJFIX the same way (L39). Both are the
  existing translations with one new keyword argument each:
  `eq_objvar!(tm; rows=...)` hands its body to the caller, which calls it
  once per period, and `objfix_ret!(...; period=t)` keeps the terms of one
  period. `eq_objann!` is the only caller that passes either; without the
  argument both run as before (the order check: 67 fixtures identical).
- **Refused with a message** (`objann_unported`, read by `eqobjann_prep!`
  and by `objective_unported`): OBJANN YES with DAM_COST data (eqobjcst.tm
  L55-56; D58), with TIMESED YES and a demand aggregate MI_DMAS (L57-61),
  in a stepped run, and with SENSIS YES (U20). GAMS runs the first three as
  read from the source: each is owed as its own change, with a crafted case.
- **Every `%OBJANN%` in the v4.9.8 source**: maindrv.mod L36 (set to NO
  under STAGES: `objann_on`); eqobj.mod L70 and mod_equa.mod L31 and L49
  (this change); eqobj.tm L42, mod_equa.tm L32,
  mod_vars.msa L33, equ_ext.msa L11-12, solprep.msa L38 and L42 and
  solve.msa L70: MACRO's, outside Phase 1. No report file tests it;
  rptmain.tm L58-61 and rpt_ext.mlf L55 read VAR_ANNCST, in MACRO runs only
  (M1.6's or later, not translated here).

Checks, on the crafted cases demo12_objann (demo12_objinv with OBJANN YES)
and demo12_objannret (the same with refit.dd, early retirement), references
made on w1 on 30 Dec 2026 (GAMS 54.6.1, CPLEX and HiGHS, TIMES v4.9.8),
reduce_off and as_run: layer 1 on every checkpoint from the input dump
(`m13_gate.jl`) and on the step's 6 symbols (`m13_probe.jl`: 800 and 840
GAMS records); layer 2 from the DD files (8,729 rows, 9,703 columns, 32,294
coefficients and 3,267, 4,519, 19,278 on demo12_objann; 8,927, 9,925,
33,379 and 3,385, 4,661, 20,203 on demo12_objannret); layer 3 with HiGHS
against GAMS/CPLEX's objective (relative difference below 1e-14 on all
four). CI: `test/unit/test_m15_objann.jl`, on the rows of demo12_objann as
run kept in `test/fixtures/demo12_objann_annrows.json` (43 rows, 2,787
coefficients), built from the pre-solve fixture of demo12_objinv.

A third case, demo12_objannsal (demo12_scapin with OBJANN YES), reaches the retirement
salvage term of EQ_OBJANN (eqobjann.tm L27-28), which demo12_objannret does not: layers 1
to 3 pass on it too (8,775 rows, 9,789 columns, 32,815 coefficients and 3,313, 4,605,
19,799).

The MI_DMAS refusal is wider than the term of eqobjcst.tm L59-61 (a run with MI_DMAS and
no MI_ESUB has no such term and is refused all the same).

What no case reaches is in U19.
