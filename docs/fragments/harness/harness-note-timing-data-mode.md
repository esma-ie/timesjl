kind: harness-note
---
- `tq_jobs.py --data all|used|lazy` (18 Dec 2026): the data mode of
  `scripts/p2_timing.jl` (phase2-speed) is part of a timing job's key
  (`timing-<model>-<variant>[-from-input]-data-<mode>`; noise jobs alike).
  It is passed only where the timed checkout's (`--repo`) `p2_timing.jl`
  takes `--data`; main's does not, measures lazy only, and a request for
  `all` or `used` there is refused. Timing records made before 18 Dec 2026
  were lazy, under keys without `-data-`.
