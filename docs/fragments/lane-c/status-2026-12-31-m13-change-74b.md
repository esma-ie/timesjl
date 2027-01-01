kind: status
---
- 31 Dec 2026: M1.3 change 74b, the uncertain demand S_COM_PROJ in the
  commodity balance and the peak equation (eqcombal.mod L109-110,
  eqpeak.mod L81-82, v4.9.8; `com_proj_stc`, `src/ext/stc/eq_data.jl`).
  With it every equation family but the objective's has GAMS's rows,
  right-hand sides and coefficients on demo12_stc, stc3, stclam and stcext,
  both variants, from GAMS's pre-solve dump. The objective and the bounds
  are the next parts. A STAGES, SPINES or SENSIS run is still refused; for a
  SENSIS model the two builders called one by one give the demand without the
  factor, which is not GAMS's. The peak line has a unit test and no comparison
  with GAMS. U34.
