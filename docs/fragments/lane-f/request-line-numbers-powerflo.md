kind: request
target: docs/m13-plan.md
---
The line numbers of powerflo.vda in the row of change 61 ("powerflo.vda L215-219") are not those of v4.9.8
(`7064680`): the five GG_* lines of PREP are L199-203, after the exit at L198, and the main block includes
gasgrids.vda at L187, not L183. DECL (L249) and MODEL (L360) are right. M1.7 change 3 corrects them in
src/ext/vda/gasgrids.jl and, for the gas-grid lines only, in src/ext/vda/powerflo.jl. Other line numbers of PREP and
the end of the main block in powerflo.jl (L182, L206-218) look shifted in the same way and were not touched.
