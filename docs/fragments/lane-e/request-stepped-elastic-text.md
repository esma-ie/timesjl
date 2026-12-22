kind: request
target: docs/m15-plan.md
---
Three texts still say that VAR_ELAST is not translated in a stepped run; since
M1.3 change 77b (22 Dec 2026) L211 and L276 are, with bndmain.mod L20-21 after
each step, and only a demand aggregate (MI_DMAS, RD_AGG) is refused.
(1) docs/m15-plan.md, the paragraph after the table of change 7 ("Not
translated: VAR_ELAST (L211, L276; elastic demand is refused) and VAR_DAM"):
take VAR_ELAST out of it, or add "(VAR_ELAST: translated by M1.3 change 77b)".
(2) src/model/solution.jl, the docstring of `write_step_solution` (about L179-180:
"TIMES.jl's step bounds do not translate these lines yet (src/model/bnd_stp.jl
L39-40)"), and (3) docs/arrow-v1.md (the same sentence, about L80-83): say that
L211 and L276 are translated (change 77b) and L212 (VAR_DAM) is not yet
(change 77c, refused).
