kind: crafted-case
---
+ | `demo12_damno/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) and `demo12_dam/dam.dd` | `demo12_damno.run`: `demo12.run` with `$SET DAMAGE NO` after `$SET OBJ MOD` and the include of `dam.dd` (demo12_dam's run file with that one line added) | M1.5 change 9, 30 Dec 2026: the damage data with %DAMAGE% NO. eqdamage.mod runs its data statements, L73 takes OBJDAM out of SUM_OBJ, L75 jumps over EQ_DAMAGE, EQ_OBJDAM, DAM_NUM and the bounds of VAR_DAM. Reference still to make |
