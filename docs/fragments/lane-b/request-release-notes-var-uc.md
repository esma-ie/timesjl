kind: request
target: docs/m15-plan.md
---
For `docs/release-notes.md`: M1.5 change 25 removes the refusals `uc_unported`
and `eqmain_prep_unported` (user constraints with VAR_UC not YES) and adds
none. Regenerate the refusal list with `scripts/release_refusals.jl`.
