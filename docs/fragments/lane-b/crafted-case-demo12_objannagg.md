kind: crafted-case
---
+ | `demo12_objannagg/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0), `demo12_edagg/agg.dd`, `demo12_edbase/` and `demo12_ed/` | `demo12_objannagg.run`: `demo12_edagg.run` with `$SET OBJANN YES` after `$SET OBJ MOD`. No DD file of its own; the base prices are those of `demo12_ed/` | M1.5 change 22 b, 31 Dec 2026: elastic demand with a demand aggregate under the annualised objective (eqobjcst.tm L57-61, the MI_DMAS term of EQ_ANNVAR with MI_AGC of bnd_elas.mod L30-31). TIMES.jl refuses it until the term is translated. No reference yet |
