kind: as-built
target: docs/m15-plan.md
before: ## Change 21 as built (31 Dec 2026)
---
## Change 23 as built (31 Dec 2026)

The state: DAM_COST is DEFINED and has no record at all. Change 9 left it
open (U39): TIMES.jl did not run `dam_prep!` there and kept two
VAR_OBJ(R,'OBJDAM',CUR) columns in EQ_OBJ.

What GAMS's references show for the OBJDAM rows and columns, by state of
DAM_COST (v4.9.8 references of the crafted cases; as run, and the same
pattern with the reduction off):

| DAM_COST | Case | OBJDAM in OBV | OBJDAM in SUM_OBJ before the solve | VAR_OBJ columns (of OBJDAM) | VAR_DAM, EQ_DAMAGE, EQ_OBJDAM |
| --- | --- | --- | --- | --- | --- |
| not DEFINED | demo12 | no | no (4 records) | 8 (0) | none |
| records | demo12_dam | yes | yes (5 records) | 10 (2) | 90 columns, 12 rows, 2 rows |
| records, DAMAGE NO | demo12_damno | yes | no (4 records) | 8 (0) | none |
| EPS records only | demo12_dameps, demo12_damepsno | yes | no (4 records) | 8 (0) | none |
| DEFINED, no record | demo12_damempty | yes | no (4 records) | 8 (0) | none |

The last state is reachable from a run file: a data statement that
holds no record (`DAM_COST ' '/` and, on the next line, `/`, after the
declaration) makes DAM_COST DEFINED (G125), so eqmain.mod L262 includes
eqdamage.mod. The crafted case demo12_damempty is demo12_dameps with
such a statement in place of the two EPS records. Its GAMS reference
(GAMS 54.6.1, made on Linux, 31 Dec 2026, both variants) shows it: OBV
holds OBJDAM at the input and before the solve; there is no DAM_COST
symbol at any checkpoint; SUM_OBJ has 4 records, DAM_TQTY 12 and JSUBJ
5,050; the matrix has 3,239 rows and 4,491 columns as run and 8,701 and
9,675 with the reduction off, with 8 VAR_OBJ columns, none of OBJDAM,
and no VAR_DAM, EQ_DAMAGE or EQ_OBJDAM. Every symbol at every checkpoint
equals demo12_dameps's, but for DAM_COST itself.

The GAMS lines. `$IF DEFINED DAM_COST $BATINCLUDE eqdamage.%1`
(eqmain.mod L262, with %1 = mod) includes the file. `SET OBV / OBJDAM /` (eqdamage.mod
L72) adds the label at compile time; no other file adds OBJDAM to OBV
(mod_vars.mod L12 declares the set, powerflo.vda L374 adds OBJBAL).
`SUM_OBJ(OBV,ITEM) = DIAG(OBV,ITEM)` (eqobj.mod L26) gives SUM_OBJ its
OBJDAM record. `IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0)`
(eqdamage.mod L68) removes it, and L73 does so with %DAMAGE% NO. The
other data statements of the file (L20-65) run as well, on an empty RXX.
VAR_OBJ(R,'OBJDAM',CUR) appears in EQ_OBJ through SUM_OBJ (eqobj.mod
L86 reads the record L26 gives) and in EQ_OBJDAM (eqdamage.mod L110, declared at eqdeclr.mod L27,
in the model at mod_equa.mod L209-210); nothing bounds it.

The code, in `src/model/eqdamage.jl` only. `dam_included(tm)` is new:
OBJDAM is in OBV. That is what the include leaves in every state, in
GAMS's dumps from the input on and in TIMES.jl's state from DD files.
`dam_prep!` is entered when `damage_on` holds, as before, or when
`dam_included` holds outside STAGES YES. The function then runs whole, as
it already did for EPS records after L28. `damage_on`, `damage_unported`,
`eq_damage!` and `bnd_dam!` are unchanged, and so is every refusal. Under
STAGES YES the entry stays `damage_on` alone: prep_ext.stc L39 makes
DAM_COST DEFINED from S_DAM_COST, and eqdamage.mod L29, which is not
translated, could then give it records (U11; M1.3 change 74).

Before the change, TIMES.jl from the DD files of demo12_damempty: 3,239
rows and 4,493 columns, two of them VAR_OBJ(REG1,OBJDAM,MEuro05) and
VAR_OBJ(REG2,OBJDAM,MEuro05), and DAM_TQTY and JSUBJ empty. After it:
demo12_dameps's 3,239 rows and 4,491 columns, and its damage data. So
the difference was at layer 1 too (DAM_TQTY, JSUBJ, DAM_STEP, SUM_OBJ),
not only two columns.

Not changed and not confirmed. Only the data-statement route is tested.
The two other routes to a DAM_COST that is DEFINED with no record,
readbprice.mod L43 (U9) and prep_ext.stc L39 (U11), rest on OBV holding
OBJDAM in their state, which no case shows. preppm.mod L105 and curex.gms
L67 test `DEFINED DAM_COST` too and were read as doing nothing without a
record. For preppm.mod L105 the reference of demo12_damempty agrees:
against plain demo12 it differs, from the input to the pre-solve dump,
only in the damage symbols, OBV and what ppmain.mod L1039 writes.
curex.gms L67 stays unchecked: demo12 has no currency conversion.
rptmain.mod L38 (rpt_dam) is the reports'.

%DAMAGE% NLP with no DAM_COST record, by reading and not run with GAMS.
solve.mod L27 (`$IF '%DAMAGE%'==NLP $SETLOCAL NONLP NL`) tests the switch
alone, not DAM_COST, so the method of L32 is NLP and GAMS solves USING
NLP (with MI in front under ETL or SOLMIP). The model itself has no
nonlinear term: EQ_DAMAGE has no instance (eqdamage.mod L79 asks for a
DAM_COST record), the NLPDAM form of EQ_OBJDAM (L116-135) sums over
DAM_COST records on its left and has SUM_OBJ('OBJDAM',OBV), emptied by
L68, on its right, so no row is generated (G22), and BDNLP (L149-156)
assigns over TRACKC and RTDAM, which are empty, but for L153, which sets
the upper bound of VAR_DAM to INF over its whole domain (no bound, and
no VAR_DAM is in the model). So GAMS hands a linear
model to its NLP solver. TIMES.jl accepts such a run and solves it as an
LP: `damage_unported` refuses NLP only when DAM_COST has records, and
no other test of DAMAGE NLP is in `src/` (read, not run; the DD reader's
check of the solve type, `src/dd/controls.jl`, refuses a NONLP the run
file sets itself and says in a comment that DAMAGE NLP is refused on its
own, which holds only with DAM_COST records). The
same holds, and is older than this change, when DAM_COST is not DEFINED
at all and the run file sets DAMAGE NLP: eqdamage.mod is not included and
solve.mod L27 still makes the solve USING NLP. No refusal is changed
here; whether these runs are to be refused is a question for the managing
session (the rows and columns are the linear run's by reading; the
solver GAMS calls is not).

Check: unit tests (`test/unit/test_m15_damage_no.jl`): demo12_dam's
pre-solve state with DAM_COST emptied gives the data and the model of the
same state with EPS records, without OBJDAM, with and without NO; under
STAGES YES and in a state without OBJDAM in OBV nothing is written; from
DD files, demo12_damempty's rows, columns, column order and damage data
equal demo12_dameps's. Layers 1 and 2 at 1e-9 on demo12_damempty,
against its GAMS reference, are the gate's.
