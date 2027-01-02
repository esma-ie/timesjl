kind: request
target: docs/m13-plan.md
---
The line numbers of powerflo.vda in the row of change 61 ("powerflo.vda L215-219") are not those of v4.9.8
(`7064680`): the five GG_* lines of PREP are L199-203, after the exit at L198, and the main block includes
gasgrids.vda at L187, not L183. DECL (L249) and MODEL (L360) are right. M1.7 change 3 corrects them in
src/ext/vda/gasgrids.jl. In src/ext/vda/powerflo.jl M1.3 change 74f moved every line number to v4.9.8 (PREP L190-204,
the end of the main block L186), and the join of the two corrected the two refusal messages of `powerflo_main_unported`
and `powerflo_model_unported` (GR_PTDF with discrete candidate lines: L164-169, L181; L228-230, L232-248, L282-288).
