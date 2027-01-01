kind: crafted-case
---
+ | `demo12_optpath/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_optpath.run`: `demo12.run` with `$SET TIMESED NO` and `$SET GDXPATH opt_`. No DD file of its own | M1.5 change 17, 1 Jan 2027: the prefix of the base-price file (`wrtbprice.mod` L34): `opt_demo12_optpath_DP`. The model and the QA log are demo12's, so the gates do not show GDXPATH: the file's name is to be looked at in the run's work folder. In TIMES.jl (HiGHS, REDUCE YES) 3233 rows, 4485 columns, objective 23,960,685.74. Its GAMS reference and gates are to run |
