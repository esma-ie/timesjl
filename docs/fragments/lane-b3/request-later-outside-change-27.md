kind: request
target: docs/m15-plan.md
---
Seen while M1.5 change 27 was built and read, outside that change; for later.

1. `scripts/m15_controls.toml`, SUPZERO: its pending line ("the two refusals it
   rests on are not in src/ yet: M1.6 change 18") is out of date. They are in
   `src/` since change 27.
2. `scripts/m15_controls.toml`, VY and WHTYPE: their notes say "to be refused in
   M1.6 change 18". DUMPSOL YES is refused since change 27.
3. `$SET SOLVE_NOW "NO "`, with a blank: GAMS solves (solve.mod L22 has quotes)
   and then skips the reports (maindrv.mod L114 has none). `run_model` compares
   the value exactly, so it solves too; M1.6 change 18 has to skip the reports
   for this value. Read from the source, not run to a solve.
4. `$SET INTEXT_ONLY "YES "`, with a blank: `run_model` ends with a KeyError
   (AGEJ) in place of a message. The refusal in `src/prep/preppm.jl` compares the
   value without dropping the blank, which GAMS's `$IFI` drops (preppm.mod L10,
   maindrv.mod L57). Found by the second reader; not checked on the commit
   before change 27.
5. SOLVEDA 1 set by the run file: not decided. It goes on with no message. To
   refuse it, or to translate it with the stochastic report (m16-q10). It acts in
   the reports (rptlite.rpt L10) and, under SPINES, in the model (recurrin.stc
   L96, L163).
