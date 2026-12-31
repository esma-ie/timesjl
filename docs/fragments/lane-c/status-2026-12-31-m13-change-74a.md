kind: status
---
- 31 Dec 2026: M1.3 change 74a, the first part of the stochastic model:
  the variables. Under %STAGES% exactly YES at maindrv.mod L66 (as L33-35
  leave it: STAGES YES in any case, or SPINES YES), mod_vars.mod L15-87 (v4.9.8)
  declares VAS_X(..., WW) where a deterministic run declares VAR_X
  (`mod_vars_stc!`, `src/ext/stc/mod_vars.jl`, called when the model object
  is made). With these declarations and
  the SOW tags of change 73, the model generated from GAMS's pre-solve dump
  has GAMS's rows, right-hand sides, coefficients and column names in every
  equation family of demo12_stc, stc3, stclam and stcext, both variants,
  but three things: the objective (eqobj.mod), the bounds, and the
  right-hand side of ESG_COMBAL where the demand is uncertain (S_COM_PROJ,
  eqcombal.mod L109). Those and the uncertain data of demo12_stcmx are the
  next parts. The order of rows and columns is not compared with GAMS. A
  STAGES run is still refused, also when the value keeps its quotes, and
  `generate!` refuses a SENSIS run started from a dump. U33.
