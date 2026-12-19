kind: harness-note
---
- `tq_jobs.py --data all|used|lazy` (18 Dec 2026): the data mode of
  `scripts/p2_timing.jl` (phase2-speed). `all` and `used` are part of a
  timing job's key (`timing-<model>-<variant>[-from-input]-data-<mode>`;
  noise jobs alike); `lazy`, the measure of every record before 18 Dec 2026,
  keeps the key it always had, so it stays one history. The mode is passed
  only where the timed checkout's (`--repo`) `p2_timing.jl` takes `--data`;
  main's does not, measures lazy only, and a request for `all` or `used`
  there is refused.
