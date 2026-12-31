kind: crafted-case
---
+ | `demo12_edglob/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_edglob.run`: `demo12.run` with the line `$SETGLOBAL TIMESED YES` before the include of maindrv.mod. No DD file of its own | M1.5 change 18, 31 Dec 2026: setglobs.gms L339 sets the global TIMESED to 0 again, so GAMS builds no elastic demand and the model is demo12's (G94). Reference to make |
