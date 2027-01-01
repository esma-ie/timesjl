kind: unconfirmed
---
+ | U55 | The place of the EQ_BS rows among GAMS's rows (M1.7 change 7) | TIMES.jl makes them after the gas-grid rows, in the order of equ_ext.abs. Layer 2 matches rows by name and does not see the order, so a difference from the order GAMS generates them in would not show. It can change no result but the path of the solver. | Open. Settled by reading the row order of GAMS's own matrix of demo12_abs. |
