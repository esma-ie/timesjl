# TIMES.jl-side solver option files (ref-q1)

The gate's CPLEX check of TIMES.jl's LP (`scripts/m13_gate.jl --solver cplex`,
which solves the LP with CPLEX inside GAMS through GAMS.jl, `scripts/gams_cplex.jl`)
normally reads the option file the GAMS/CPLEX reference solve read: its
manifest's record, else the suite's files (`scripts/ref_optfile.jl`). A file
here takes its place, for one model, one variant and one solver, when the
reference's file does not bring TIMES.jl's form of the same LP to a clean
optimum (model status 1, solve status 1). Rule: ref-q1 (James, 27 Dec 2026,
`docs/decisions.md`).

- Place: `reference/tjl-solver-opts/<model>/<variant>/<solver>.opt`, with
  `<variant>` `reduce_off` or `as_run` and `<solver>` in lower case
  (`cplex.opt`). There is no model-level file: each file is for the one run
  whose evidence it records.
- Each file starts with comment lines (`*` in the first column) and holds one
  line `* Reason: ...`, which the gate prints in its CPLEX line. A file
  without that line stops the gate (`tjl_optfile`).
- The GAMS reference runs never read this folder (`make_reference.py` reads
  `reference/solver_opts/` and the model's own folders), and a reference's
  manifest is never changed. Layer 2 (the LP against GAMS's CONVERT matrix,
  1e-9) is checked before the solve as for any run; layer 3 is unchanged
  (objective within 1e-6 of GAMS/CPLEX's). The file changes only how CPLEX
  solves TIMES.jl's LP.
- The gate's CPLEX line names the file used, its reason, the reference's file
  it replaces, and the options that differ from it.
- Only models with an open licence and `redistribute = "public"` have files
  here (TIMES.jl's test-model rules, CLAUDE.md).

## The files

### `TIMES-NZ-shift-v308/reduce_off/cplex.opt`

TIMES-NZ (MIT, `reference/suite.toml` and `docs/test-models.md`; EECA, through `esma-ie/TIMES-NZ-Model-Files`). The
reference override `reference/solver_opts/TIMES-NZ-shift-v308/reduce_off/cplex.opt`
with one change: `scaind 0` becomes `scaind -1` (CPLEX's scaling turned off).

Evidence (a local diagnostic of 26 Dec 2026, on James's workstation, the
nightly's check of this run on `reduce_off`): TIMES.jl's LP of the run passed
layer 2 each time and was solved by CPLEX inside GAMS through GAMS.jl. With the
reference's option file (`scaind 0`), CPLEX ended "optimal with unscaled
infeasibilities": model status 1, solve status 4, so the gate's check failed.
`numericalemphasis 1` or `barcrossalg 1`, each added alone, still ended 1/4.
With `scaind -1` in place of `scaind 0` and every other option as the
reference's, CPLEX ended model status 1, solve status 1, in two runs, with an
objective within 1e-6 of the GAMS/CPLEX reference's. GAMS's own LP of the run
solves cleanly with the reference override; TIMES.jl's LP has the same rows,
columns and coefficients but in TIMES.jl's order and with GAMS.jl's names, so
CPLEX may take another path on it.
