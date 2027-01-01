kind: request
target: docs/discrepancies.md
---
A U number is needed for the branches of the stochastic objective that no
GAMS reference reaches (M1.3 change 74c): SW_LAMBDA below zero (minimax
regret: eqobj.mod L115-116, L122), SW_PHASE 1 (L123) and below zero
(L109-110), S_COM_TAX on PRD or in the first stage (eqobjvar.mod L48), and
S_NCAP_COST in the first stage (eqobjinv.mod L297-299). They are translated
from the v4.9.8 text and have unit tests only. Settled by crafted cases with
S_UC_RHS('OBJ1','FX',..) and with a PRD tax, and by the matrix of each solve
of demo12_tradeoff (change 76).
