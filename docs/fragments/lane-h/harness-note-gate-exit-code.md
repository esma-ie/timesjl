kind: harness-note
---
- The exit code of the gate and probe scripts (1 Jan 2027, `scripts/gate_exit.jl`). Until 31 Dec 2026 `scripts/m13_gate.jl`, `m13_probe.jl`, `m12_probe.jl`, `m13_replay.jl` and `m13_cross_eval.jl` ended with code 0 also when a comparison failed: the FAIL line was in the output only.
  They now end with 0 (every comparison made passed), 1 (one failed, or the script stopped in an error), 4 (nothing failed, but TIMES.jl refuses a run) or 5 (something asked for was not compared: nothing at all, no run of a model named on the command line, the matrix or solve of an option, the steps of a stepped run, or a variant named for `m13_cross_eval.jl`), and a last line says which and why.
  A coef or pre-solve dump or a QA log that the reference lacks leaves the code of a plain gate at 0, and the last line names it. An argument that begins with `-` and is no option of the script is an error. The comparisons, their text and their tolerances are unchanged.
  `tq` keeps the times of a job that ended with 1, 4 or 5 only if its log holds that last line, with the id of the job and without an error, and the job ended with the code it gives.
  Codes 2 and 3 are `pool_run.py`'s own. A log made before this date is judged by its text, never by its code; so are those of `m11_probe.jl`, `m11_large.jl`, `m14_probe.jl` and `parity_report.jl`, which still end with 0.
