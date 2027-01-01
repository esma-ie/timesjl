kind: status
---
- M1.5 change 26 (1 Jan 2027, lane B3): a repair of change 18. The table of
  controls holds the globals STAGES, ABS, CLI, SPOINT and STEPPED that the
  TIMES source sets, so a stochastic run that has no STAGES of its own where
  maindrv.mod is included (dropped after initmty.mod, or initmty.stc loaded by
  hand) is refused, where it went on as a deterministic run. `$SET STAGES
  "YES "`, with a blank, is refused too; each refusal the change touched compares its
  control as the GAMS line it stands for (`$IF` or `$IFI`, with quotes or without); and `sow_tags` keeps the deterministic
  tags for a SENSIS run. No refusal is added. Unit tests; the values equal GAMS 54.6.1's on 62 forms of demo12,
  compile only; of the run files of the open models only the SENSIS and the SPINES case get
  another table (STAGES YES, as GAMS has it).
