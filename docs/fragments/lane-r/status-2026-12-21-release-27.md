kind: status
---
- 21 Dec 2026: the first release prepared (lane R; rel-q1 to rel-q5): 27.0.0, a
  preview of `main`, tag `v27.0.0` on 1 Jan 2027, no rename, no registration, no
  DOI. `docs/release-notes.md`, with the list of what TIMES.jl refuses generated
  from the code (`scripts/release_refusals.jl`; its `--check` runs in the new
  workflow `release-check.yml`, which also installs the tag in a clean Julia
  environment and runs demo12); Project.toml and CITATION.cff at 27.0.0; CI runs
  on tags `v*`.
