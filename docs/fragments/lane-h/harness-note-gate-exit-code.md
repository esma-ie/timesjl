kind: harness-note
---
- The exit code of the gate and probe scripts (1 Jan 2027, `scripts/gate_exit.jl`). Until 31 Dec 2026 `scripts/m13_gate.jl`, `m13_probe.jl`, `m12_probe.jl`, `m13_replay.jl` and `m13_cross_eval.jl` ended with code 0 also when a comparison failed: the FAIL line was in the output only.
  They now end with 0 (every comparison passed), 1 (one failed, or the script stopped in an error), 4 (nothing failed, but TIMES.jl refuses a run) or 5 (nothing was compared, or the matrix or solve asked for is not in the reference), and a last line says which and why. The comparisons, their text and their tolerances are unchanged.
  Codes 2 and 3 are `pool_run.py`'s own. A log made before this date is judged by its text, never by its code; so are those of `m11_probe.jl`, `m11_large.jl`, `m14_probe.jl` and `parity_report.jl`, which still end with 0.
