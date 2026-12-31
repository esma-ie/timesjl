kind: status
---
- 31 Dec 2026: M1.3 change 79. coef_ext.vda L75 (v4.9.8) reads %SENSIS%
  as maindrv.mod L33-36 leave it: RPCG_PTRAN is kept only when SENSIS is
  YES and SPINES is not (`coef_ext!`, `src/coef/coef_ext.jl`). The readings
  differed for a run file with SENSIS YES and SPINES YES; no reference has
  one, and RPCG_PTRAN is empty in every stochastic reference. U42.
