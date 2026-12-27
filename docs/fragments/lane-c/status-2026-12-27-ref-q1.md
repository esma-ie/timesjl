kind: status
---
- 27 Dec 2026: ref-q1, a harness rule: the gate's CPLEX check of TIMES.jl's
  LP may read a TIMES.jl-side option file
  (`reference/tjl-solver-opts/<model>/<variant>/cplex.opt`, with its reason)
  where the reference's does not bring TIMES.jl's LP to status 1/1; its log
  line names the file, what it replaces, what changed and why. First use
  TIMES-NZ-shift-v308 `reduce_off` (`scaind -1`). Unit tests pass; the live
  check waits for its run.
