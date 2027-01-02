kind: plan-row
target: docs/m15-plan.md
---
- | VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqbndcst.mod L86-87 | read by the code | none found for VARCOST set by the run (OBLONG with OBJ ALT sets it, initmty.mod L431) |
+ | VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqbndcst.mod L86-87 | read by the code | TIMES-NZ and OTUS9r (their own run files; no cost bounds there, so eqbndcst.mod L86-87 is not reached) |
