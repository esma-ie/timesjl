kind: request
target: docs/m13-plan.md
---
For docs/release-notes.md (which the fragments tool cannot name as a target): one line for
"### Known issues", under "**The model**" (list of the tag v27.0.0; M1.3 change 86
corrects it on `main`):

- In a stepped run (`TIMESTEP`) with dispatching costs (ACT_CSTUP, ACT_CSTSD or
  ACT_CSTRMP), the objective of a step also holds start-up and load-change
  terms of plants built after that step, which GAMS leaves out (solve.stp
  L115, eqobjvar.mod L36-39). The model has more columns than GAMS's. No other constraint
  uses them, so with costs of zero or more the optimum is the same. With `OBJ LIN` and
  commodity flows tied to capacity (NCAP_COM, NCAP_ICOM, NCAP_OCOM) that
  have a flow cost, the cost of a later plant's capacity is counted too (read).
