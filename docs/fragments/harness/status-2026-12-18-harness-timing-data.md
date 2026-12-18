kind: status
---
- 18 Dec 2026: harness, `tq_jobs.py`: `--data all|used|lazy`, the data mode
  in the timing key (`...-data-<mode>`), passed to `p2_timing.jl` only where
  the timed checkout's script takes it (phase2-speed); elsewhere lazy only.
