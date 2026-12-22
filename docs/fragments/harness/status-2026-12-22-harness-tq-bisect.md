kind: status
---
- 22 Dec 2026: harness (tq-q1, p2-q10, p2-q11): a bisect of a timing job
  builds its command for each commit's own `scripts/p2_timing.jl` (`git show`):
  a job with `--data` is never run on a commit whose script lacks it, the line
  starts at the first commit with `--data`, and `tq report` says the change
  may be older. tq_jobs.py reads the timed commit's script, not the
  checkout's file, and `--data all,used,lazy` queues one job per mode; `tq
  report` shows the modes of a timing together, `all` first as the headline,
  and only an `all` record sets a model's ratio in `gaps.json`. Python
  harness tests: 255, OK.
