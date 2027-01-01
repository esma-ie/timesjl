kind: plan-row
target: docs/m15-plan.md
---
- | User constraints with VAR_UC not YES | eqmain.mod L204-207, L229-232; equcwrap.mod L13 (v4.9.7) | refused with its message | to make |
+ | User constraints with VAR_UC not YES | eqmain.mod L197, L204-207, L229-232; equcwrap.mod L13; equserco.mod L112-114 (v4.9.8) | translated, change 25 (`src/model/equserco.jl`; "Change 25 as built") | demo12_ucnoslk, demo12_ucnot, demo12_ucyes; references made, gate from the DD files with a solve: PASS, both variants |
