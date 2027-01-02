kind: request
target: docs/m16-plan.md
---
"Change 13 as built", the item "%VAR_UC% (L166)", says "TIMES.jl's own UC_RHSMAP always has five
indices, so a state from a TIMES.jl solve (row 18) must carry the switch (U49)." This is out of date
since M1.5 change 25: `uc_setup` (src/model/equserco.jl) gives UC_RHSMAP the sixth index when %VAR_UC%
is not YES. Proposed text: "TIMES.jl's own UC_RHSMAP has the same number of indices (`uc_setup`,
src/model/equserco.jl), so the test also serves a state from a TIMES.jl solve (row 18)."

The head of src/report/rptmisc_uc.jl (L31-33) said the same and is corrected with M1.6 change 20.
