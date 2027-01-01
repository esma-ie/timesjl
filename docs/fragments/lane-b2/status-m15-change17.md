kind: status
---
- M1.5 change 17 (1 Jan 2027, lane B2): crafted cases for the twelve run
  options no GAMS reference had set (demo12_optstd, _optscal, _optprep,
  _optsow, _optpath). Every one generates from its DD files and solves with
  HiGHS, with REDUCE as in the case and NO. Three things corrected on the way:
  `SHARELAX no` leaves the relaxation on (`$IF` is case-exact), the words of
  the run title with RUNTIMES, and the cut of the title at 43 places.
  MID_YEAR and VARCOST LIN were compared already, by TIMES-NZ and OTUS9r.
  The GAMS references and gates of the five cases are still to run.
