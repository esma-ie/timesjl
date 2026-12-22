kind: harness-note
---
- A bisect of a timing job and the data modes (22 Dec 2026; tq-q1, p2-q10,
  p2-q11). `tq bisect` and `tq report --bisect` build the job's command for
  each commit from that commit's own `scripts/p2_timing.jl`
  (`sched.cmd_at`): a command with `--data` (any mode, `lazy` included) is
  not run on a commit whose script has no `--data`; a command without it
  gets `--data lazy` on a commit whose script has it (that script's default
  is `all`); a commit without the script is not run. The commits that cannot
  run the job are left out before the `--most` are chosen; where the commit
  before the slowdown is among them, the line starts at the first commit
  that can (`bound` in the bisect record) and the report says "the first
  commit with --data in scripts/p2_timing.jl is <c> ...; the change may be
  older". tq_jobs.py decides `--data` from the timed commit's script (HEAD
  of `--repo`), and refuses a checkout whose file and HEAD disagree on it.
  `--data all,used,lazy` queues one job per mode (own key and history; the
  whole list is refused where the script has no `--data`). `tq report` has
  a table "the data modes of each timing": per model, variant and start, the
  last run of each mode, `all` first, marked "(headline)". `gaps.json`
  takes its ratios from the last `all` record once a model has one, and
  keeps the last of each mode under `by_data`. No job field was added: old
  queue records and results read as before.
