kind: request
target: docs/discrepancies.md
---
After the third reading of M1.5 change 9 (U39): correct U9 and U11, which
describe a DAM_COST that is DEFINED with no record and guess the
difference the wrong way round. U9 says GAMS's LP may then have an
EQ_OBJDAM row with no term and the column VAR_OBJ(R,'OBJDAM',CUR), and
TIMES.jl leaves them out. By reading (eqmain.mod L262, eqdamage.mod L72,
eqobj.mod L26, eqdamage.mod L68) GAMS has neither: L68 removes the OBJDAM
records of SUM_OBJ when CARD(DAM_COST) is 0, so EQ_OBJ has no such column
and EQ_OBJDAM no term (G22). It is TIMES.jl that keeps two
VAR_OBJ(R,'OBJDAM',CUR) columns at lower bound 0 in EQ_OBJ, because
`dam_prep!` does not run when DAM_COST has no record (seen on demo12 with
an empty DAM_COST data statement under `$ONEMPTY`). Layer 2 would differ
by two columns, the optimum not. In U11 (STAGES: DAM_COST made DEFINED by
prep_ext.stc L39) the same holds unless eqdamage.mod L29 gives DAM_COST
an EPS record from S_DAM_COST. And in `docs/m15-plan.md`, "The changes":
open the fix as M1.5 change 23 (L68 reached when DAM_COST is DEFINED with
no record; a crafted demo12 case with an empty DAM_COST and its GAMS
reference; layer 2). It is not part of change 9.
