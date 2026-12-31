kind: status
---
- 31 Dec 2026: M1.5 change 22 c: OBJANN YES in a stepped run is
  translated. No stepped code was needed. COEF_OBINV, COEF_OBFIX and
  VAR_ANNCST are set up once, before the loop (eqobj.mod L70); the rows,
  over all periods in every step, change with what solve.stp changes and
  the generation reads (V, Y_EOH, the fixes of earlier and pending
  periods, OBJ_PVT under LINFLO), which TIMES.jl's steps already had. In
  such a run GAMS leaves decommissioning costs out of COEF_OBINV (G126).
  The refusal is narrowed to a stepped run with early retirements,
  refused by choice for want of a reference. Crafted case
  demo12_objannstp: the gates, from the DD files and from the dump, with
  solve, both variants, passed at 9c1dd9d.
