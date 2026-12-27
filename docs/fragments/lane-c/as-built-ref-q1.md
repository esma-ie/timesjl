kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## The gate's CPLEX check: a TIMES.jl-side option file (ref-q1), as built (27 Dec 2026)

A harness rule, not a translation change (ref-q1, James, 27 Dec 2026). The
gate's CPLEX check of TIMES.jl's LP (`scripts/m13_gate.jl --solver cplex`,
CPLEX inside GAMS through GAMS.jl) reads the option file the GAMS/CPLEX
reference solve read. Where that file does not bring TIMES.jl's form of the
same LP to a clean optimum (model status 1, solve status 1), a TIMES.jl-side
file takes its place for that one run.

- The file: `reference/tjl-solver-opts/<model>/<variant>/<solver>.opt`, one
  per run (no model-level file), with a `* Reason:` comment line that the
  gate prints; `reference/tjl-solver-opts/README.md` holds the rule and the
  evidence for each file. The GAMS reference runs never read that folder,
  and no reference manifest is changed.
- `scripts/ref_optfile.jl`: `reference_optfile` looks there first
  (`tjl_optfile`); when a file exists its source is `tjl_override`, with its
  reason and the reference's own file it replaces (`reference_own_optfile`,
  the lookup as before). Without one, the answer is the reference's own, as
  before.
- The CPLEX line of the gate (`optfile_text`): unchanged for the
  reference's own file. For a TIMES.jl-side file it names the file, the
  reference's file it replaces, the options that differ from it, and why.
- Layer 2 still comes first and must pass; layer 3 is unchanged (objective
  within 1e-6 of GAMS/CPLEX's).
- First use: TIMES-NZ-shift-v308 `reduce_off`, the reference override with
  `scaind 0` changed to `scaind -1`. With the reference's file CPLEX ended
  TIMES.jl's LP "optimal with unscaled infeasibilities" (model status 1,
  solve status 4); with `scaind -1`, model status 1, solve status 1 in two
  runs, objective within 1e-6 of GAMS's (local diagnostic, 26 Dec 2026).
  `as_run` keeps the reference's file.
- Unit tests: `test/unit/test_ref_optfile.jl` (no GAMS). The live check on
  TIMES-NZ-shift-v308 with `--solver cplex` is a heavy run, queued by the
  managing session.
