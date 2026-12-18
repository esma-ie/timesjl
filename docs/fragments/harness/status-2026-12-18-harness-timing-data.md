kind: status
---
- 18 Dec 2026: harness, `tq_jobs.py`: `--data all|used|lazy`; `all` and
  `used` in the timing key (`...-data-<mode>`), lazy under the key it always
  had; passed to `p2_timing.jl` only where the timed checkout's script takes
  it (phase2-speed); elsewhere lazy only.
