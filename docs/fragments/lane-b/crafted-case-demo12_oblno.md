kind: crafted-case
---
+ | `demo12_oblno/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_oblno.run`: `demo12.run` with `$SET OBLONG NO` after `$SET OBJ MOD`. No DD file of its own | M1.5 change 21, 31 Dec 2026: OBJ MOD without OBLONG. initmty.mod L427 sets only the global OBLONG YES, the run file's `$SET` hides it (G111), so %CTST% is empty: coef_alt.lin runs its VAR part only (coefmain.mod L26), eqobjinv.mod and eqobjfix.mod do not include it, and ppmain.mod L145 still sets M(T) to 0. Reference still to make |
