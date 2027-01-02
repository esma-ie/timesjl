# GAMS reference harness

Produces the GAMS reference dumps that every TIMES.jl parity test compares
against. It runs the unmodified TIMES v4.9.8 source under GAMS; it never edits
TIMES files.

## What it produces

For each model and variant, under `<out>/<model>/<variant>/`:

| Path | Content | Used for |
| --- | --- | --- |
| `ppm/` | Every symbol after preprocessing (after `ppm_ext`, the point of the `DEBUG` dump) | Layer 1, M1.3 |
| `coef/` | Every symbol after coefficient calculation (after `coef_ext`) | Layer 1, M1.2 |
| `presolve/` | Every symbol just before the SOLVE statement: a third run with `SOLVE_NOW=NO`, so `solve.mod` L22 skips the solve and `maindrv.mod` L114 the reports. The state equations are generated from, after `eqmain`, `bndmain`, `pp_qack` and `pp_clean` | Input data for M1.1; layer 1 for sets the equation files compute (e.g. `AFS`) |
| `input/`, `init/`, `prep/`, `prelv/` | M1.3 checkpoints (harness 0.3.0), written by the pre-solve run: every symbol before `$BATINCLUDE maindrv.mod` (the state preprocessing starts from: DD files read, switches set), after the extensions' `init_ext` (`maindrv.mod` L55), at their `prep_ext` (`preppm.mod` L217) and at their `pp_prelv` (`ppmain.mod` L615). With `ppm/` they split preprocessing into four segments (`scripts/m13_inventory.jl`) | Input data and layer 1 for M1.3 (`docs/m13-plan.md`); `input/` is also what the M1.4 DD reader must reproduce |
| `equ/` | Stepped (myopic) runs only (TIMESTEP or FIXBOH; harness 0.3.3), written by the pre-solve run: every symbol after `eqmain.mod` and the extensions' `equ_ext` (`maindrv.mod` L79-80), before the MODEL statement, `bndmain` and `pp_qack`. In a stepped run `presolve/` is not a pre-solve state: with `SOLVE_NOW=NO` the run still goes through the loop of `solve.stp` (`maindrv.mod` L111-113), every step without a solve, so `presolve/` holds the state after the last step | Layer 1 for the preparation of a stepped run (M1.3 change 30); the state the stepped solve starts from (M1.5) |
| `postsolve/` | Every symbol just after the SOLVE and before GAMS's report code (harness 0.3.10; `solve.mod` L44): the levels and marginals of every variable and equation as the solver returned them, and every set and parameter as the reports find it. Not for a stepped, stochastic or MACRO run (below) | Layer 4, M1.6: the input of TIMES.jl's report code, whose output is compared with `final/` and the `.vd` file |
| `final/` | Every symbol at the end of the run (`gdx=`), including levels and marginals | Layers 3–4 |
| `vd/` | The files `gdx2veda` writes from the end-of-run GDX with `times2veda.vdd` of the TIMES source (harness 0.3.10): `<model>.vd` (the values), `.vde` (descriptions of the elements), `.vds` (set memberships). `vd_<solver>/` for each further solver. Not for a stochastic or MACRO run | Layer 4, M1.6: compared as parsed values at 1e-6 (`python/vdparse.py`) |
| `matrix/`, `matrix_dictmap/` | CONVERT `DumpGDX` and `DictMap` of the scalar model. A stepped run has none at this level: it has one model per step, under `steps/<k>/` | Layer 2 |
| `steps/<k>/` | Stepped (myopic) runs only (harness 0.3.4), one folder per step k = 1, 2, ... of the loop of `solve.stp`: `final/` (every symbol just after the SOLVE of step k: the data that step's model was generated from, and its levels and marginals), `matrix/` and `matrix_dictmap/` (CONVERT's export of that step's model) | Layers 1 to 3 of each step of the stepped solve (`docs/m15-plan.md`) |
| `raw/` | CONVERT dictionary and MPS file (`tjl_model.mps.gz`: CPLEX MPS, gzipped), listings, logs, GAMS profile, each run's patched run file (`tjl_<run>.run`, harness 0.2.2+), the pre-solve run's QA log (`tjl_presolve_qa_check.log`, harness 0.3.2+; `reference/python/keep_qa_log.py` copies it into earlier references from the work folder). A stepped run has them per step: `tjl_model_step<k>.mps.gz`, `tjl_dict_step<k>.txt`, and `tjl_point<k>.gdx`, GAMS's point file (levels and marginals) after the SOLVE of step k | Debugging, timings, switches for `scripts/m11_probe.jl`; the QA log for `scripts/m13_gate.jl` (M1.3 change 25b) |
| `manifest.json` | TIMES version and commit, GAMS version, solver and options, wall times, model attributes (`resGen`, `resUsd`, `numEqu`, `numVar`, `numNZ`, `objVal`, ...), input checksums. For a stepped run also `steps` (how many) and, for the first solve run and the CONVERT run, each step's rows, columns, nonzeros, statuses and objective. From harness 0.3.10: `postsolve_skipped` and `vd_skipped` (the reason a run has no `postsolve/` or `vd/`) and `vd` (the `gdx2veda` call and its files) | Provenance, benchmarks |

Variants: `reduce_off` (forces `$SET REDUCE NO`, used first for matrix
parity) and `as_run` (the model's own settings).

Symbols are stored as Arrow IPC files; the format is described at the top of
[`python/gdx2arrow.py`](python/gdx2arrow.py).

## How it hooks into TIMES

The harness passes the extension tag `TJLREF` to `$BATINCLUDE initmty.mod`.
TIMES adds it to its extension list (initmty.mod L472-473) and `main_ext.mod`
then includes [`gams/ppm_ext.tjlref`](gams/ppm_ext.tjlref) and
[`gams/coef_ext.tjlref`](gams/coef_ext.tjlref) after the standard extensions
at those two stages. A short block after `$BATINCLUDE maindrv.mod` saves the
model attributes. Each change to the run file is recorded in the manifest.

The M1.3 checkpoints use the same mechanism at three more stages TIMES
already offers its extensions: [`gams/init_ext.tjlref`](gams/init_ext.tjlref)
(`maindrv.mod` L55), [`gams/prep_ext.tjlref`](gams/prep_ext.tjlref)
(`preppm.mod` L217) and [`gams/pp_prelv.tjlref`](gams/pp_prelv.tjlref)
(`ppmain.mod` L615). `TJLREF` is the last extension in the list, so each dump
follows the standard extensions' file at that stage (`init_ext.vda`,
`prep_ext.vda`, `pp_prelv.vda`). The first checkpoint has no stage: the run-file
patch puts `execute_unload 'tjl_input.gdx'` just before `$BATINCLUDE
maindrv.mod`. All four dump only when GAMS is started with
`--TJL_CHECKPOINTS=1`, which the harness passes to the pre-solve run alone.
A stepped run has a fifth, [`gams/equ_ext.tjlref`](gams/equ_ext.tjlref)
(`maindrv.mod` L80), which dumps only when `%STEPPED%` is set as well.

### The steps of a stepped run

A stepped (myopic) run (`$SET TIMESTEP n`, or FIXBOH) has no single model:
`solve.stp` solves one model per step, a few periods at a time, and builds
each on the levels of the step before. The reference keeps every step
(harness 0.3.4), again without editing TIMES. TIMES has two hooks of its own
for a web front end, which it includes when the run is started with
`--GAMS_CGI=WWW`: `www_in.cgi` before preprocessing (`maindrv.mod` L50) and
`www_out.cgi` after every SOLVE (`solve.mod` L44), which in a stepped run is
once per step. The harness supplies both files,
[`gams/www_in.cgi`](gams/www_in.cgi) and [`gams/www_out.cgi`](gams/www_out.cgi).
For the steps both leave at once unless `%STEPPED%` is set (`www_out.cgi`
after its part for `postsolve/`, below), so GAMS itself
decides whether a run is stepped, and a run that is not stepped is unchanged
(checked on demo12: every symbol of every dump is the same as before, but
for the harness's own record of the solve, which holds run times).

- The first solve run of every model is started with `--GAMS_CGI=WWW
  --TJL_STEPS=DUMP`. After the SOLVE of step k it writes every symbol
  (`tjl_step<k>.gdx`, kept as `steps/<k>/final/`), and GAMS writes its point
  file of that solve (`OPTION SAVEPOINT=2`; kept as `raw/tjl_point<k>.gdx`).
- CONVERT returns no solution, so a plain CONVERT run would build its second
  step on nothing. The CONVERT run of a stepped reference is started with
  `--GAMS_CGI=WWW --TJL_STEPS=LOAD`: after the export of step k it loads the
  point of step k (`execute_loadpoint`), so step k+1 is generated from the
  same levels as in the solve run, and it gives step k+1 its own option file
  (`convert.op2`, ...) so that each step's export has its own file names. The
  manifest records each step's size in both runs and whether they agree
  (`runs.convert.steps_match_solve`); a difference ends the reference with
  `CHECK`.

Checked with GAMS 54.6.1 on the crafted case demo12_step (TIMESTEP 20, three
steps), both variants: the CONVERT run's three models have the solve run's
rows, columns and nonzeros, and HiGHS on each step's MPS file gives the
objective GAMS/CPLEX reports for that step.

Harness 0.3.5 (15 Nov 2026): GAMS writes "N projected" after the number of
single variables in MODEL STATISTICS when it moved N starting levels onto
their bounds, which a later step of a stepped run can do. The harness reads
the line with or without it (0.3.4 took such a step for one without
statistics and ended the reference with `CHECK`). Checked on the crafted
case demo12_step2 (TIMESTEP 20, G_OVERLAP 15), both variants. A reference
made with 0.3.4 stays valid.

### The solution before the reports, and the Veda files (M1.6)

Layer 4 checks TIMES.jl's report code on GAMS's own solution: GAMS's levels
and marginals go into TIMES.jl's reports, and the result is compared with
GAMS's report parameters (`final/`) and its `.vd` file (James, 27 Nov 2026).
Harness 0.3.10 adds the two things that needs.

**`postsolve/`.** The first solve run is started with `--TJL_POSTSOLVE=1`
(with `--GAMS_CGI=WWW`, as before), and [`gams/www_out.cgi`](gams/www_out.cgi),
which TIMES includes at `solve.mod` L44, writes every symbol to
`tjl_postsolve.gdx`. In a run with one SOLVE that point is after the SOLVE
(`solve.mod` L37) and the check of its status (L41), and nothing is executed
between it and the reports: `maindrv.mod` L114 is a compile-time `$GOTO`,
and L120 includes `rptmain.mod`, which goes to `solsetv.v3` (L19) and, with
`VDA YES` as in every run file of the suite, to `rptlite.rpt` (L17, L26).
So the dump is the state the report code starts from. The reports change
more than report parameters: on demo12 `final/` differs from `postsolve/` in
four variables (`VAR_ACT` in the `as_run` variant, `VAR_COMNET`, `VAR_UC`
and the marginals of `VAR_CAP`) and in sets and parameters the reports clear
(`AFS`, `RTPC`, `COEF_VNT`, `RTP_VNTBYR`), which is why `final/` cannot
stand in for it.
A GDX file holds no model attributes: the model status the reports read
(`rptmisc.rpt` L168) is `runs.solve_<solver>.solveinfo.modelstat` in the
manifest.

GAMS decides where that point is not the state the reports read, and then
writes the reason to `tjl_postsolve_skip.txt` in place of the dump; the
manifest records it as `postsolve_skipped`, and the reference has no
`postsolve/`:

| Reason | Run | Why |
| --- | --- | --- |
| `stepped` | `%STEPPED%` set (TIMESTEP or FIXBOH) | `solve.stp` changes levels and marginals after its last SOLVE (L299-301, L325-330) and there is no hook between that and the reports. Each step's solution is in `steps/<k>/final/` |
| `stages` | `%STAGES%` YES (stochastic, SENSIS, SPINES) | `solve.stc` has several SOLVEs, and a SENSIS run reports after each one (L56, L86) |
| `macro` | `%MACRO%` YES, MSA, CSA or MLF | its own solves and reports (`rptmain.tm`, `rpt_ext.msa`, `rpt_ext.mlf`) |
| `ecb` | `%ECB%` YES (BENCOST) | `rpt_ext.ecb` L67 solves again after the reports, which would replace the dump |

Only `stepped` and `stages` runs are in the suite; MACRO and BENCOST runs are
refused by TIMES.jl in Phase 1.

A run with elastic demand (`TIMESED YES`) has one SOLVE from `solve.mod`
like any other, and `wrtbprice.mod` (`maindrv.mod` L122) comes after the
reports, so it has its `postsolve/`.

**`vd/`.** No file of the TIMES source and no run file of the suite calls
`gdx2veda`: it is run after GAMS has ended, on the run's GDX file, with a
`.vdd` file of the TIMES source (`times2veda.vdd`, "TIMES GDX2VEDA Set
Directives"). The harness does that after each solve run, in the form of
`gdx2veda`'s own usage text (`gdx2veda gdx vdd [run]`): `gdx2veda
tjl_final.gdx <times_source>/times2veda.vdd <model>` (`tjl_final.gdx` is the
file `final/` is made from), and keeps every file it writes. With GAMS
54.6.1 those are `.vd`, `.vde` and `.vds`, the three its `--help` names; it
writes no `.vdt` file. The `.vd` file has fewer records than the "DataRecords"
`gdx2veda` prints (on demo12 `reduce_off` 9,615 of 10,637), which fits the
`not-0` line of `times2veda.vdd`, the attributes whose zero values are left
out; not checked record by record. The manifest's `vd` records the command, the return
code, the SHA-256 of the `.vdd` file and each file's size and records. A
stochastic or MACRO run has none (`vd_skipped`): `times2veda.vdd` is the
deterministic layout (`times2veda_stc.vdd` has a `Sow` dimension), and
which of them applies to a SENSIS or SPINES run is not in the TIMES source. [`python/vdparse.py`](python/vdparse.py) reads a `.vd` file
into (attribute, index, value) records for the comparison at 1e-6.

`postsolve/`, `final/` and `vd/` must come from one GAMS process: a second
solve can end at another optimum of the same LP. So there is no `--only`
pass for them, and a reference made with an earlier harness gets them by a
full rerun, with licensed solves (`scripts\run_references.ps1 -Postsolve
-Resume` reruns the references of its `-Out` folder that lack them; a folder
of v4.9.7 references is refused, harness 0.3.8, so the v4.9.8 references,
made with this harness, have both from the start). A missing dump with no
reason, or a `gdx2veda` that fails, ends the reference with `CHECK`.

Checked with GAMS 54.6.1 and TIMES v4.9.8 on TIMES_Demo demo12, both
variants (27 Nov 2026): against a reference made with harness 0.3.9 just
before, every symbol of every other dump is the same, but for the four run
times in `TJL_SOLVEINFO`; `postsolve/` has the 1,150 symbols of `final/`,
with the same equations, and its report parameters (`F_IN`, `PAR_CAPL`,
`CST_INVC`, ...) are empty.

`execute_unload` with no symbol list writes every symbol the compiled program
declares, so even the input dump holds symbols TIMES declares later in its
source with data (and empty ones); the pre-solve run skips the reports
(`maindrv.mod` L114), so its dumps lack the report-only symbols the solve run's
`ppm/` has.

### Checkpoints for references that exist: `--only presolve`

`make_reference.py --only presolve` runs only the pre-solve run and adds its
dumps (`presolve/` and the four checkpoints) to an existing reference, keeping
the manifest's other runs and dumps; the pass is recorded under
`presolve_pass`. Where a reference has no `ppm/` or `coef/` yet, the pass
writes those too, so it also makes a complete layer-1 reference for M1.2 and
M1.3. It needs no solve, so it works for every model under the PyPI GAMS demo
licence (tested with GAMS 54.6.1 on TIMES_Demo demo12, OTCGEN and OTNYC: its
demo12 `ppm/` equals the licensed reference's at 1e-9). On James's workstation:
`scripts\run_references.ps1 -Checkpoints -Resume` does it for the core tier.

### Matrix and MPS without a solve: `--only convert`

`make_reference.py --only convert` (harness 0.3.1) runs only the CONVERT run and
adds `matrix/`, `matrix_dictmap/`, `raw/tjl_dict.txt` and `raw/tjl_model.mps.gz`
to a reference, keeping the manifest's other runs and dumps (recorded under
`convert_pass`), or makes a reference with only those when there is none.
`--only presolve,convert` runs both passes. There is no solve, so it fits the
largest models (JRC-EU-TIMES); CONVERT still generates
the model, so it needs a GAMS licence for the model's size. The MPS file is
CONVERT's `CplexMPS` output (`reference/gams/convert.opt`), gzipped; tested
with GAMS 54.6.1 on TIMES_Demo demo12, where it equals the full reference's MPS
file apart from the date line. On James's workstation:
`scripts\run_references.ps1 -Models <model> -Matrix -Resume` (with
`-Checkpoints` for both passes). A stepped reference needs its solve run
first: the pass exports the steps only where `raw/tjl_point<k>.gdx` exist
(harness 0.3.4), so a stepped reference made with an earlier harness is
rerun in full.

## Requirements

- GAMS with a licence for the reference solver (CPLEX by default)
- Python 3.11 or later with `pyarrow`, `pandas` and the GAMS Python API:
  `pip install pyarrow pandas "gamsapi[transfer]==<your GAMS version>"`
- Local clones of the TIMES source and the test models:

| Root | Repository | Commit |
| --- | --- | --- |
| `times_source` | `etsap-TIMES/TIMES_model` | `7064680` (v4.9.8; checked; `run_references.ps1` clones it as `TIMES_model-v4.9.8`. References made before 26 Nov 2026 are v4.9.7, `d9a6a25`, and a `--only` pass never adds v4.9.8 runs to them) |
| `times_demo` | `etsap-TIMES/TIMES_Demo` | `962db86` |
| `times_nz_dd` | local folder `timesjl-sources/TIMES-NZ` (DD export of EECA main 8165e1d, TIMES-NZ 3.0.8) | pinned by the SHA-256 of `dd/manifest.json` |
| `otus` | `esma-ie/OTUS9r` (`dd/`: the Veda DD export of 28 Oct 2026; EPA original at tag `epaus9rt-v20.4`) | `598e179` |
| `otcgen` | `esma-ie/OTCGEN` (`dd/gc_ref`: the Veda DD export of 30 Oct 2026; EPA original, Generative COMET v0.0.0, at tag `gcomet-v0.0.0`) | `08af95f` |
| `otnyc` | `esma-ie/OTNYC` (`dd/s1_nyc_ref`: the Veda DD export of 30 Oct 2026; EPA original, COMET-NYC v16.0.1, at tag `comet-nyc-v16.0.1`) | `bc1d276` |
| `tim` | local folder `timesjl-sources/TIM` (James's export; the licence exception, local only) | pinned by the SHA-256 of `dd/manifest.json` |
| `jrc_eu_times` | local folder `timesjl-sources/JRC-EU-TIMES`: DD and run files extracted from the dumps in `gitea.psi.ch/WIMBY/JRC-EU-TIMES` @ `c18a076` | not git; pinned by the SHA-256 of `dd/manifest.json` (`reference/suite.toml` header) |

TIM returns as a research-only exception once its DD files are in an esma-ie
fork of `MaREI-EPMG/times-ireland-model`. Nothing from the `esma-cgep`
archive is used.

Only models under a clearly stated open-source or open-data licence are
used (see [`docs/test-models.md`](../docs/test-models.md)). Each model's
licence and whether material derived from it may be published with this
repository (`redistribute = public | summary | private`; `summary`: only the
summary results in `summary.csv`, never references or fixtures) is recorded in
`reference/suite.toml`, and `reference/python/test_suite.py` fails on a model
without an open licence unless its entry names an exception (TIM is the only
one). The DemoS models were removed on 27 Oct 2026 (no stated licence);
TIMES-GEO and PROTO on 22 Oct 2026; ETSAP-TIAM is never used.

## Solver option files and the reference override

A solve run reads `<solver>.opt` (for example `cplex.opt`) from the model's
own folder, `solver_opt_dir` in `suite.toml`: the option file the model's
authors ship with it. `make_reference.py` copies it into the run's work folder
(`find_solver_opts`, `prepare_workdir`), where only its `threads` line is
changed (see "Run limits"); the source is never touched.

A reference solve must be optimal (model and solve status 1 and 1) as well as
match at layer 2 (q1 of 18 Dec 2026, answered no by James on 21 Dec 2026: a
solve short of optimal is a CHECK, never a pass; `make_reference.py` ends
such a reference with CHECK and prints the raw codes, see "Running it"). Where the model's own option
file does not get there, the fix is a corrected option file for the reference,
and the model's file stays as its authors set it (James, 21 Dec 2026: "use
reference override files in the harness"). From harness 0.3.11 a suite entry
may name one:

```toml
solver_opt_override_dir = "{solver_opts}/<model>"
```

A solve run with solver `S` takes the first of these that exists:

1. `<solver_opt_override_dir>/<variant>/<s>.opt` (`<variant>` is `as_run` or
   `reduce_off`), for an option that only one variant needs;
2. `<solver_opt_override_dir>/<s>.opt`;
3. `<solver_opt_dir>/<s>.opt`, the model's own;

and none if none does. An override file for one solver leaves the other
solvers on the model's own files. The `threads` line of an override is
rewritten like any other (`limit_threads`).

Each solve run of the manifest records the text used (`solver_options`, as
before) and where it came from: `solver_options_source`, for example
`{"cplex.opt": {"override": true, "path": "{solver_opts}/<model>/cplex.opt"}}`.
The path is written with its `{root}` placeholder, never as a path on the
machine that made the reference.

TIMES.jl's own CPLEX solve of the same model (`scripts/m13_gate.jl --solver
cplex`) takes the option file the reference solve read: the text its manifest
records, or, for a reference without that record, the suite's file in the order
above (`scripts/ref_optfile.jl`). In that suite lookup a folder whose root the
gate does not know (a local root outside `scripts/m14_models.jl`'s list) is
not looked in, and the CPLEX line names it.

One exception (ref-q1, James, 27 Dec 2026): where the reference's option file
does not bring TIMES.jl's form of the same LP to a clean optimum (model status
1, solve status 1), a TIMES.jl-side file takes its place for that one run:
`reference/tjl-solver-opts/<model>/<variant>/<solver>.opt`, read before the
manifest's record. Each such file holds a `* Reason:` comment line, and
`reference/tjl-solver-opts/README.md` records the evidence for it. The GAMS
reference runs never read that folder, and the reference's manifest is not
changed. The gate's CPLEX line then names the file, the reference's file it
replaces, the options that differ from it and the reason. Layer 2 still comes
first and must pass; layer 3 is unchanged. The first such file is
TIMES-NZ-shift-v308 `reduce_off`: the reference override with `scaind -1` in
place of `scaind 0`.

Where the file lives (`reference/python/test_suite.py`, `override_problems`):
the value starts with a `{root}` placeholder. For a model with
`redistribute = "public"` that root is one of the toml's own `[roots]` and
the folder is inside this repository, `reference/solver_opts/<model>/`, so
anyone can make the same reference again. `suite.toml` has no `[roots]`
table yet: the root `solver_opts = "solver_opts"` is added to it (resolved
against `reference/`, as `crafted` is in `crafted.toml`, so it needs no
`--root`) when the first override file is written, as the fragment
`docs/fragments/harness-optover/request-suite-solver-opts-root.md` asks.
`make_reference.py` stops before any GAMS run if a `--root` would move a
public model's override folder outside the repository
(`check_override_roots`). A model that is not public may use a local root
passed with `--root`. An override file should start with a comment
that says what it changes from the model's own file and why.

## Run limits

On James's workstation runs share a pool of threads (James, 26 Nov 2026;
`reference/python/runlimits.py`), which replaced "at most 12 solver threads
per run and at most 4 runs at a time" (29 Oct 2026):

- Each model has a thread class, `threads` in `suite.toml`: 6 for the small
  models, 12 (the default) for the large ones. `make_reference.py` passes it to
  GAMS (`threads=`) and rewrites the `threads` line of the model's solver option
  file (e.g. PSI's `threads -1`) in the run's work folder, never in the source;
  the manifest records both (`limits`, `patch.solver_option_changes`).
- A solve run holds 1 thread while GAMS compiles and generates, which is one
  thread's work, with its class earmarked in the ledger (James, 2 Dec 2026;
  before, it reserved its class from its start). It takes the class when its
  GAMS log shows the solver starting ("--- Executing CPLEX"), without waiting:
  GAMS has its threads from the command line. A GAMS/HiGHS solve is charged 2
  threads instead of its class (James, 31 Dec 2026; tq-q11; `solve_hold` in
  `runlimits.py`); the thread count GAMS is given stays the class. It holds
  the 2 from its first solve to the end of the run, since its log has no
  "Barrier time" line. A timing run of the queue still waits for such a solve.
  Every other run of the pool counts earmarked threads as taken, so the solve
  starts on free threads (in the job scheduler, only a job of 1 thread that
  ends within 15 minutes may start on them). The pre-solve and CONVERT runs,
  which do not solve, reserve 1. While a run with one SOLVE goes on, the
  harness reads its GAMS log: at CPLEX's "Barrier time" it keeps 2 threads
  (crossover), and once GAMS reads the solution back, 1. A stepped run, or a
  solver log it does not recognise, keeps what it took (its class; 2 with
  GAMS/HiGHS) from its first solve to the end. The manifest records
  `pool_threads`, `pool_phases` and the run's `peak_ram_gb`.
- The peak RAM is that of GAMS and every process it starts, together, read every
  tenth of a second for the first 10 seconds and every 2 seconds after that, with
  the kernel's own record of each process's peak (Linux) for what falls between
  two readings. A process that starts and ends between two readings is not seen.
  From harness 0.3.14 `peak_ram_gb` is given to the MB, and is null
  when nothing could be read: null means "not measured". Until 0.3.13 the readings
  were 2 seconds apart from the start, the first one taken as GAMS started, so a
  run of under 2 seconds (almost every run of a demo12 case) was recorded as 0.0 or
  0.01. From 0.3.14 only a run that ends within about a tenth of a second can
  still get such a value. Both are read as "not measured", whatever the harness: GAMS alone takes
  more (the smallest peak measured is 0.033 GB). The same change makes
  `wall_s` end when GAMS ends; before, it ended at the next reading, up to 2
  seconds later, so a run of a fifth of a second was recorded as 2.0 seconds. Do
  not compare `wall_s` of short runs across the two.
- A run starts only when its threads are free (reserved threads within 48 less
  the 2 kept free; the measured load also leaving 2 CPUs idle) and its RAM is
  free: the `peak_ram_gb` of its last OK run plus 10%, and 0.5 GB at least
  (`ram_need` in `runlimits.py`). A run with no measured peak reserves its model's
  `ram_gb`, a key a suite entry may carry (GB, above 0); without the key, 4 GB for
  the `crafted` tier and 16 GB for any other model (`first_ram_gb`). The 4 GB is
  from the reference jobs of 126 crafted demo12 cases, each of which held at most
  0.45 GB, the harness included (read by the job scheduler every 5 seconds).
- A run that was not OK may have stopped before its peak, so it can raise what the
  next one reserves, never lower it: after a good run of 60 GB and any number of
  failed ones, the next reserves 66 GB, or 10% above the largest failed peak if
  that is more. OK is judged per run, by the rules that make a reference OK or
  CHECK (`runs_ok` in `make_reference.py`): the return code, the status, gap and
  solver of every solve, the dumps and Veda files it owes and, for a case made to
  abort, its abort.
  A solve cut short by its time limit is therefore not OK, though GAMS returns 0.
  The manifest carries what the runs before it showed (`ram_known`, per run:
  `ok_gb`, the peak of the last OK run, and `failed_gb`, the largest since then),
  because the folder of the old reference is removed before the first run. While
  there is no manifest the same record is in the work folder
  (`<work>/<model>/<variant>/ram_known.json`), so an interrupted pass loses only
  its own peaks; that file is not found if the next pass is given another `--work`
  or the work folder is deleted. Harness 0.3.13 and earlier carry nothing: after
  them only the manifest's own runs count.
- There is no limit on the number of runs. The ledger is one JSON file per run in
  `<temp>/timesjl-run-slots`, changed under a lock file; the wait to start is
  `slot_wait_s`, not part of `wall_s`. Runs that do not use the ledger (Veda, a
  Julia script started without the launcher below) are seen only through the
  measured load and RAM.

Change it with `--threads` (one count for every model), `--pool` (0 turns the
pool off), `--max-parallel` (an optional run limit) and `--slot-dir` (or
`TIMESJL_THREADS`, `TIMESJL_POOL`, `TIMESJL_MAX_PARALLEL`, `TIMESJL_SLOT_DIR`;
`run_references.ps1 -Threads -MaxParallel`). GAMS's own default is one solver
thread, so models without a `threads` option solve with their class.

### TIMES.jl's Julia scripts: the launcher

A Julia script joins the pool when it is started through
`reference/python/pool_run.py`. Put the launcher, the model's class and `--`
in front of the usual command (PowerShell, from the repository folder):

```
$py = "C:\git\esma\.timesjl-venv\Scripts\python.exe"
& $py reference\python\pool_run.py --threads 6 --label "demo12 from DD" -- julia --project=test scripts\run_dd.jl ..\timesjl-sources\TIMES_Demo\model\demo12.run --solve
& $py reference\python\pool_run.py --model TIMES_Demo-demo12 -- julia --project=test scripts\m13_gate.jl ..\timesjl-reference --from-dd ..\timesjl-sources --solve TIMES_Demo-demo12
```

- `--threads 6` (small model) or `--threads 12` (large) is the class; or
  `--model <name>` takes it from `suite.toml` or `crafted.toml`. `--label` is
  the run's name in the ledger. `--ram-gb N` is the RAM the run needs (16 by
  default); `--timeout-hours H` gives up (exit code 3) if the pool has no room
  in that time, otherwise the launcher waits.
- The launcher waits until the class fits, reserves it, and only then starts
  the command, so the reservation covers model generation. The command gets
  `TIMESJL_THREADS` set to the class, which the scripts give to HiGHS.
- The command's output appears as usual, and its exit code is the launcher's.
  `m13_gate.jl`, `m13_probe.jl`, `m12_probe.jl`, `m13_replay.jl` and
  `m13_cross_eval.jl` end with 0 if every comparison made passed, 1 if one
  failed or the script stopped in an error, 4 if nothing failed but TIMES.jl
  refuses a run ("not translated"), and 5 if something asked for was not
  compared: nothing at all, no run of a model named on the command line, the
  matrix or solve of an option of `m13_gate.jl`, the steps of a stepped run
  (with or without options), or a variant named for `m13_cross_eval.jl`.
  Their last line says which and why, and names every comparison of the gate
  that the reference holds nothing for, without a change of the code: a coef or
  pre-solve dump, symbols a dump lacks, a QA log, or for a stepped run GAMS's
  status codes of a step or GAMS/HiGHS's objective (`scripts/gate_exit.jl`).
  A missing dump gives 5 where something asked for depends on it: the equ, coef
  or pre-solve dump of a stepped run, the coef or pre-solve dump with
  `--from-dd` or `--solve`.
  Where a dump holds none of the symbols, the line of that comparison says "no
  symbol compared", neither PASS nor FAIL. An unknown option stops them with 1.
  To `tq` every code but 0 is a job that did not pass; its times still count
  (`tq report`, `tq spread`, a bisect, the length that orders the queue) if the
  last line shows that the script came to its own end. In `tq report` a
  job that broke off is listed with its state, never with its time (`tq list
  --all` shows the minutes of every finished job). This needs one log per job,
  the default: when two queue jobs write to one log (`--log`), a step time of a
  job that broke off is counted for the other job in `tq report`, if it was
  written while the other ran. Until 31 Dec 2026 the scripts ended with 0 also
  after a FAIL line, and `m11_probe.jl`, `m11_large.jl`, `m14_probe.jl` and
  `parity_report.jl` still do:
  read their text.
  The launcher's own lines start `[pool_run]` and go to the error output: what
  it reserved, and at the end the exit code, the phases and the peak RAM
  (`--quiet` leaves them out, `--record <file>.json` saves them). In a script
  that sends the error output to a file (`2>`), use `--quiet`: Windows
  PowerShell 5.1 shows such lines as errors.
- The reservation drops to 1 thread when the script prints
  `[timesjl-pool] phase=reporting`, which TIMES.jl does once the last solve of
  the process is over (`TIMES.pool_phase`, `src/pool.jl`): `run_dd.jl`,
  `m11_large.jl solve`, and `m11_probe.jl`, `m13_gate.jl --solve` and
  `parity_report.jl` after their last model. A stepped run in `m13_gate.jl`, or
  a run that fails before its last solve, prints nothing and keeps its class to
  its end. The launcher also knows `phase=after-barrier` (the hold after barrier, as for a GAMS run), but
  TIMES.jl does not print it: HiGHS, as the scripts call it, does not say when
  its interior point method ends, so a HiGHS run keeps its class until the
  solve returns.
- The marker lines are printed only under the launcher (it sets
  `TIMESJL_POOL_MARKERS`); a script started as before prints what it printed
  before. Ctrl-C stops the command and frees the reservation.

### The job scheduler: `tq`

From 2 Dec 2026 one queue decides what runs when on the workstation (James,
2 Dec 2026, q1 to q8; `reference/python/sched.py` for the rules, `tq.py` for
the command). It replaces the fixed reservation of the launcher above for
TIMES.jl's own runs, and the nightly batch's limit of 4 jobs.

Start it once in a terminal and leave it running; jobs run detached from it,
so closing the terminal, or `tq stop`, does not stop them, and a scheduler
started again finds them:

```
$py = "C:\git\esma\.timesjl-venv\Scripts\python.exe"
$tq = "C:\git\esma\TIMESjl\reference\python\tq.py"
& $py $tq serve
```

Then, in another terminal:

```
& $py $tq add --name dd-demo12 --model TIMES_Demo-demo12 --gate --rung 0 --stages dd,prep,coef,model,solve --commit (git rev-parse HEAD) -- julia --project=test scripts\run_dd.jl ..\timesjl-sources\TIMES_Demo\model\demo12.run --solve
& $py $tq list                     # the queue in its order, and why each job waits
& $py $tq top "chain-OTUS9r*"      # before every other waiting job
& $py $tq prio "jrc-*" 90          # lower is sooner; 50 if not given
& $py $tq hold "dash-*"            # and: release, bottom, cancel [--running]
& $py $tq report                   # where the time goes; the ratio to GAMS; slower or faster than the commit before; what fails
& $py $tq report --bisect          # and queue the runs that find the commit behind each slowdown
& $py $tq spread "noise-*"         # how much each time varies over repeated runs on one commit
& $py reference\python\tq_jobs.py timing --ref ..\timesjl-reference --model TIMES-NZ-steady-v308 --quiet
& $py reference\python\tq_jobs.py noise --ref ..\timesjl-reference --model TIMES_Demo-demo12 -n 5
& $py reference\python\tq_jobs.py timing --ref ..\timesjl-reference --model TIMES_Demo-demo12 --data all,used,lazy --quiet   # one job per data mode; all is the headline
```

- **Charged per phase.** A job that asks at the solve gate (`--gate`: the
  scripts that call `TIMES.pool_gate`, which are `run_dd.jl`, `m13_gate.jl`,
  `m11_probe.jl`, `m11_large.jl` and `parity_report.jl`) is charged 1 thread
  while it reads, preprocesses and generates. When it reaches its solve it
  asks for its threads and waits for the grant: its class (`--threads`, or
  the class of `--model`) if that is free, what is free if that is half or
  more, and after 10 minutes whatever is free. When the solve is over it is
  charged 1 again. A stepped run asks once for all its steps.
- **Measured.** After a solve's first minute its charge is what its processes
  are seen to use, plus 1, so a solver working on 2 threads does not lock 12.
  The most a solve used is kept (`history.json`) and limits its next grant; a
  solve that used nine tenths of its grant gets twice as many next time, up
  to its class. A job without `--gate` is charged its class from its start,
  and what it is seen to use after its first minute.
- **Timing runs** keep their class from start to end (`--fixed`).
  `--exclusive` is the quiet window: once its time has come (`--not-before
  02:00`) the job is at the head, the queue's own jobs are let to end, and
  nothing starts beside it. A `--light` job (a solve on the GPU) is not waited
  for. Runs outside the queue are waited for 2 hours; then the job runs
  anyway, and every result records the CPUs busy at its start.
  `tq_jobs.py timing` queues `scripts/p2_timing.jl` so (`--quiet`), and
  `tq_jobs.py noise` the same timing n times in the quiet window and n times
  beside other runs: `tq spread` then shows how much each varies, which is
  the threshold for `tq report --noise` and the answer to whether timings
  need the quiet window.
- **A solve whose time is compared** (`--full-grant`) waits at its solve for
  all its threads, however long: it is charged 1 thread until then, and its
  time is that of a solve on its class.
- **No limit on the number of jobs.** The limits are 46 threads charged, the
  measured load, and RAM: each job's last peak plus a tenth (`--ram-gb` to
  set it), within nine tenths of the machine's and what is free. Runs outside
  the queue count as they are measured, and through the run pool's ledger,
  where the scheduler also shows its own charges: `make_reference.py` and the
  cuOpt night go on as before (`--self-pooled` for a job that is such a run).
- **Order.** `--priority` first (James's order for the day), then `--rung`
  (0 for demo12 up to 3 or 4 for the largest: the cheapest proof first), then
  a job that failed last time, then `--kind profile` before `timing`, then
  the largest `--gap` to the target, then the cheapest job. A waiting job
  gains 5 priority points an hour.
- **Large jobs.** The first job that does not fit is booked for the time the
  running jobs are expected to free its room, and a job behind it starts only
  if it ends before then (or takes under 15 minutes) or leaves that room
  alone; a job never run is assumed long. A job of 100 GB or more that has
  waited 2 hours, or any job whose `--deadline` is near, goes to the head.
  While large jobs wait and none runs, the first of them is at the head.
- **Skipped when unchanged.** With `--stages` and `--commit`, a job is not
  run if no file of its stages (`reference/stages.toml`) changed since the
  commit it last passed on. `--always` runs it anyway, as the nightly does.
  The stages are `dd`, `prep`, `coef`, `model`, `solve` and `report`, and a
  changed file counts for the stage of its folder (`src/dd/`, `src/prep/`,
  `src/coef/`, `src/model/`, `src/report/`). Two kinds of file count for
  every stage:
  - a file in no stage: shared code such as `src/ext/`, `scripts/`,
    `reference/` and `test/`;
  - a file listed under `every_stage` in `stages.toml`: a file of one
    stage's folder that other stages call too. The folders follow the GAMS
    files, not who calls whom: preprocessing calls the state writer of
    `src/coef/state.jl` several hundred times, and every stage reads its
    data through `src/model/gams_data.jl`. The list holds these two and 19
    more files with shared helpers (14 Dec 2026): 12 of the 21 are called
    from the folder of another stage, and 9 from `src/ext/` only (the
    extensions run in several stages, so they count for every stage).

  A unit test helps to keep that list true (`test_sched.py`,
  `StageTableTests`): it reads the names in `src/` and fails when a file
  that counts for some stages only is used from a file in another folder,
  and says which line to add. It reads names, not Julia. So the same word
  used for something else (a local variable of that name) is reported too;
  the test has a short list for those (`SAME_WORD`). And it cannot see a
  name that is defined inside a block or by a macro or `@eval`, nor a call
  made through a name built as text: it is a help, not a proof.
- **The report stage.** `report` (`src/report/`, M1.6) is the last stage:
  the reports read the solution and the data, and today no earlier stage
  calls report code. When one does (`docs/m16-plan.md` expects it for the
  base prices that preprocessing reads and for the M1.5 options that read
  report outputs), the report file it calls goes under `every_stage`. So a
  change in `src/report/` alone re-runs only the jobs that name `report`,
  and no model proof runs again. "Alone" matters: `test/` counts for every
  stage, so a report change that also edits its unit test or
  `test/runtests.jl`, as most do, still re-runs every job. The other way
  round, a change in `src/model/` does not re-run a job that names `report`
  alone: that fits the layer 4 check, which runs the report code on GAMS's
  own solution and builds no model. A job that makes its own solution first
  names every stage it runs through
  (`--stages dd,prep,coef,model,solve,report`).
  Likewise a job that runs to the `presolve` checkpoint names `model`: the
  data steps between the coefficients and the model are in `src/model/`.
- **Not queued twice.** `tq add` refuses a job while another job with the
  same key (`--key`; the name if none is given) on the same commit is
  waiting, held or running: the same proof on the same code. It says which
  job is in the way and ends with exit code 3. `--always` does not change
  that; `--again` adds the job all the same. With a job file (`--file`) the
  other entries are added, the refused ones are named, and the exit code is
  3 if any was refused; an entry with `"again": true` is added in any case.
  A job with no `--commit` is never refused: it cannot be told what code it
  runs on. `--commit` given as a name (`HEAD`, a branch) or a short id is
  looked up in the checkout (`--repo`, else this one) when the job is added,
  and the queue keeps the full id: two jobs on `HEAD` before and after a new
  commit are different code. If git cannot tell, the text is kept as given,
  and a short and a full id of one commit still count as the same. Once the
  first job is over (done, failed, cancelled or skipped) the same key and
  commit are accepted again, so a night that follows a finished night on
  the same commit is added whole; each of the night's jobs has its own key.
  A script that adds a night's jobs and stops on any exit code but 0 must
  take 3 for what it is (some jobs were open already; the others are in the
  queue), or pass `--again`.
  `tq_jobs.py` checks in the same way against the jobs that were open
  before its call (the repeats of one call share a key on purpose) and has
  `--again` too. A daytime timing and a `--quiet` timing of one model share
  a key, so the second needs `--again` while the first is open. The runs of
  `tq report --bisect` have their own check.
- **Ladders.** `--group G --ladder`: if a job fails, the waiting jobs of its
  group on higher rungs are cancelled. `--after NAME` waits for a job.
- **The ratio to GAMS.** A job with `--record <file>` (the `--out` of
  `scripts/p2_timing.jl`) has its record read when it ends: TIMES.jl's seconds
  per stage go to the results, and the ratios to GAMS per stage (prep, coef,
  model) to `gaps.json`. A model with an `--data all` record takes its ratios
  from the last of those (the headline, p2-q10); a `used` or `lazy` record sets
  them only while there is none, and the last record of each mode is kept
  beside them (`by_data`). A later job on that model takes the largest ratio
  among its stages as its `gap`, so the work furthest from the target (5 or
  less) comes first; `tq report` lists the ratios. It also shows the data
  modes of each timing together (`all` first, marked as the headline; `used`
  and `lazy` beside it).
- **Which commit made it slower.** `tq report --bisect` queues, for each time
  that got slower than on the commit before by a quarter or more
  (`--bisect-over`; a smaller one may be noise), the same job on the commits of
  the first-parent line between the two (8 at most, `--most`), each built for
  that commit's own `scripts/p2_timing.jl`: a timing with `--data` is not run
  on a commit whose script lacks the option (the mode is never swapped), and
  the line then starts at the first commit with it; the report names that
  commit and says the change may be older (tq-q1, 22 Dec 2026). Each runs in a
  worktree of its own under the queue's `wt/`, removed at the end. The report
  then shows the time on each commit and names the first on which it is
  slower. Only a job added with `--bisectable` and `--repo` is run again so:
  one that writes nothing but its log and its `--record` (the timing jobs of
  `tq_jobs.py`; the nightly's probes and chains). A job that writes results
  elsewhere, or a GAMS reference run, is never rerun on an older commit. The
  runs go behind the day's work (priority 80) and stay there. By hand:
  `tq bisect <key> --from A --to B`.
- **What it keeps.** `results.jsonl` holds one line per finished job: its
  commit, wall and CPU time, peak RAM, phases, the CPUs busy at its start,
  and the times and verdicts of its `== ...` lines. `tq report` reads it. The queue's folder is
  `TIMESJL_QUEUE_DIR`, or `local/queue` beside the repository when `local`
  exists (James's workstation: never committed; it holds names and timings
  of models that are not public), else a folder in the temp directory.

The cuOpt night (`scripts/cuopt/wsl2/nightly_task.py`) queues itself as a
light job of 2 threads when a scheduler is running (`tq alive`), and reserves
in the run pool as before when none is.

## Running it

**Windows, licensed GAMS (recommended):** one script does all of the above
and the run itself, one model at a time, small models first:

```
powershell -ExecutionPolicy Bypass -File scripts\run_references.ps1                 # core tier
powershell -ExecutionPolicy Bypass -File scripts\run_references.ps1 -Set milestone  # milestone tier
powershell -ExecutionPolicy Bypass -File scripts\run_references.ps1 -Set all        # whole suite
powershell -ExecutionPolicy Bypass -File scripts\run_references.ps1 -Set M1.1       # M1.1 models only
```

Every reference is made with GAMS 54 (James, 30 Oct 2026). The script stops
if the GAMS it finds (PATH, then the newest install under `C:\GAMS`, or
`-Gams`) is another major version, and `-Resume` treats a run made with
another version as not done, so `-Set all -Resume` brings every reference
to GAMS 54. `-GamsMajor ''` turns the check off for experiments that are not
compared or published.

The suite has two tiers (`tier` in `suite.toml`; James, 30 Oct 2026). The
**core** tier is the everyday development loop: one baseline case per model
(BAU or Reference), so a batch stays short enough to rerun every cycle. The
**milestone** tier holds the policy and secondary scenarios and the very large
models; it runs at milestone gates, or when a change touches a feature only
those cases reach. `make_reference.py --tier core|milestone` selects the same
way.

It checks that CPLEX (and HiGHS) solve a one-row LP under your licence, clones
and pins every repository above into `..\timesjl-sources` (your own clones are
not touched), builds a venv with the GAMS Python API for your GAMS version,
using the first 64-bit Python 3.11+ it finds that has wheels for that API
(GAMS 52.1.0's `gamsapi` stops at Python 3.14, so a default Python 3.15 is
skipped and `py -3.13` used instead), runs this harness, runs the M1.0 gate if Julia is on PATH, and writes
`summary.csv` plus one zip per model in `_packed\`. `-Resume` skips finished
runs; `-Models a,b` picks models. It also runs under PowerShell 7 on Linux.

By hand, one model (both variants):

```
python reference/python/make_reference.py \
    --out ../timesjl-reference \
    --root times_source=../TIMES_model \
    --root times_demo=../TIMES_Demo \
    --model TIMES_Demo-demo12
```

Whole suite, with HiGHS as a second solver:

```
python reference/python/make_reference.py \
    --out ../timesjl-reference --solvers CPLEX,HIGHS \
    --root times_source=../TIMES_model --root times_demo=../TIMES_Demo \
    --root times_nz_dd=../timesjl-sources/TIMES-NZ
```

Each model/variant ends with `OK` or `CHECK`; `CHECK` means a GAMS run
returned an error, an expected dump is missing, the steps of a stepped run
have another size in the CONVERT run than in the solve run, or a solve run is
not optimal (harness 0.3.11; q1 of 18 Dec 2026, answered no on 21 Dec 2026):
every `solve_<solver>` run, the second solver's too, must end with model
status 1 and solve status 1 (`solveinfo`: `modelstat`, `solvestat`, from the
run's last SOLVE), and so must every SOLVE of its listing (`solves`, or a
stepped run's `steps`). A solve run with no codes recorded is CHECK as well.
The line names the run and its raw codes, e.g. `CHECK (not optimal:
solve_cplex: modelstat 7, solvestat 3)`; the codes of each such SOLVE are also
printed under it. A solve that returned no solution has no objective (GAMS
writes NA; `objective` is null in the manifest) and is CHECK (harness 0.3.12).
The pre-solve and CONVERT runs solve nothing and are not checked this way, and
neither is a crafted case made to abort (`expect_abort`), whose abort check
stands in for it. `raw/` holds the listings. A model whose `--root` is missing
stops the run before any GAMS call.

A mixed-integer solve (harness 0.3.12; James, 30 Dec 2026, plan-q38) is made
with a zero relative gap: `equ_ext.tjlref` sets `OPTION OPTCR = 0` when TIMES
will solve a MIP (solve.mod L24, L30-31); ETL keeps its own 1e-6 (initmty.etl
L9). The run's `mixed_integer` in the manifest records the rule, the gap
required, and for each SOLVE the solver GAMS ran and the gap in force, read
from the solver's log. CHECK marks a run with another gap in force, relative
or absolute; one whose log does not show the gap (the solver's own default,
e.g. an absolute 1e-6); one whose listing shows another number of solves than
its log has solver calls (`OPTION SOLPRINT=SILENT`); and a solve run without
this record in a reference that has a mixed-integer run (kept by an `--only`
pass from an earlier harness: rerun it in full). Under ETL an absolute gap is
recorded and not judged. The hook also gives the MIP to the harness's solver
(`OPTION MIP = %gams.lp%`; `LP=` alone does not), CONVERT included, and a
solve that another solver made is CHECK.

From harness 0.3.13 every run also names its solver for all three linear model
types on the command line, `LP=`, `MIP=` and `RMIP=` (left out for a type the
solver does not take, such as `MIP=` for IPOPT). The hook's `OPTION MIP` stays:
an `OPTION MIP` in a run file goes before the command line, and the hook comes
after both. TIMES itself never solves an RMIP (`solve.mod` L24-33). For an LP
run the two parameters are the only change to the command line.

The command line does not prove which solver ran, since an `OPTION` statement
goes before it. So each run in the manifest holds two records, LP runs included:

- `solvers_asked`, what was asked: `run`, the solver the run is named after
  (CONVERT in the CONVERT run), and `command_line`, the last solver named there
  for each model type, a suite entry's `gams_args` included;
- `solvers_ran`, what GAMS ran: the model type and the solver of every SOLVE, from
  the SOLVE SUMMARYs of the listing (`solves`), the number of these
  (`solve_summaries`) and the number of solver calls in the log (`solver_calls`).

The reference is CHECK (`not the solver asked for`) when a solve run or the
CONVERT run has a SOLVE made by another solver than either record of
`solvers_asked` names for it, when the two numbers differ (`OPTION
SOLPRINT=SILENT` writes no SOLVE SUMMARY), or when no SOLVE was read. Two cases
it is there for: a `MIP=` in `gams_args`, which the hook overrides, and a line
such as `option reslim=100, LP=cplex;` in a run file, which the harness does not
take out (it takes out a line that holds only `option LP=...;`).

A run made by an older harness has no `solvers_ran`. An `--only` pass keeps such a
run as it is and does not turn the reference to CHECK for this: the solver of its
LP solves is then not recorded, and only its name and its `raw/` listing tell it.
A mixed-integer run of harness 0.3.12 is still checked through `mixed_integer`.

**Indicator constraints (`DUC YES`, the discrete unit commitment; harness
0.3.13).** TIMES does not put them in the model it generates. At run time
`eqlducs.vda` writes two option file lines to `indic.txt` (L145-152), for
example `indic eq_sdind_0(...)$var_onind(...) 0`, sets the option file number
to 2 (L152; `solve.mod` L14), and makes `cplex.op2` from `cplex.opt` and those
lines, if `cplex.opt` is in the work folder (L153; L154 for Xpress; no other
solver). Without them the rows `eq_sdind_0` and `eq_sdind_1` (L158-175) hold
together, which is another model. So for a run file with `DUC YES` the
harness:

- places a `cplex.opt` with one comment line where the model has none;
- refuses to start with a solver other than CPLEX and Xpress;
- records the lines, the option file the solver read and its text in the run's
  `indicators`, keeps `raw/tjl_<run>_indic.txt`, and ends with CHECK if a solve
  run's option file lacks the lines;
- gives CONVERT its options as `convert.op2`. CONVERT has no option for an
  indicator, so `matrix/` holds both equations as ordinary rows; `indicators`
  of the CONVERT run says which column switches each row on, and at which value.

Three forms of the switch are not seen beforehand: a `DUC` set in an included
file, one in double quotes (`$SET DUC "YES"`), and one behind a condition
(`$IFI 1==1 $SET DUC YES`). No file is placed and no solver refused for them, and
the run ends with CHECK if a solve's option file lacks the lines. A stepped run
with `DUC YES` is not built (its steps use the same option file numbers).

## Probes of GAMS and its solvers

[`probes/`](probes/) holds tiny GAMS models, with no TIMES data, for what the
mixed-integer references depend on and GAMS's documentation does not settle:

```
python reference/probes/run_probes.py --out <folder>
```

| Probe | Question | Cases |
| --- | --- | --- |
| `sos1_semicontinuous` | Does the solver honour SOS1 variables, and semi-continuous ones with a finite and an infinite upper bound (`mod_vars.dsc` L14-19)? | CPLEX (the control), HiGHS |
| `default_mip_solver` | Which solver does a MIP get when `MIP=` is not given, and does `LP=` change it? | no solver named, `LP=CPLEX`, `LP=HIGHS`, all three named |
| `mip_marginals` | Which marginals does a MIP return: those of the LP with the discrete variables fixed, of the relaxation, or none? | both, each bare, with the settings of a TIMES solve, and with `requestMarginals=1` too; CPLEX also with `solvefinal 1` |
| `convert_types` | How does CONVERT record the type of a discrete column in `DumpGDX` and `DictMap`? | CONVERT, with the harness's options |

Each `.gms` file states the results it can have and what each means. The script
writes `probe_<name>.txt`: the GAMS version, the solver that ran and the result,
with no licence line, no path and no time.

The answers (GAMS 54.6.1, 1 January 2027):

- **SOS1 and semi-continuous variables.** CPLEX honours both. HiGHS honours
  semi-continuous variables, with a finite and with an infinite upper bound, but
  refuses a model with SOS1 variables (model status 14, solve status 6, no
  solution). So a case with SOS1 variables (the lumpy investments, `VAR_DNCAP`)
  has CPLEX as its only reference.
- **Default solver.** A MIP goes to CPLEX when no solver is named, and also with
  `LP=HIGHS` alone; with `MIP=HIGHS` HiGHS solves it. Hence the three
  parameters of every run.
- **Marginals.** As the harness runs a MIP, GAMS returns NA as the marginal of
  every row and column, with either solver. This is GAMS 54's default, not an
  effect of the probe: the solve of the LP with the discrete variables fixed,
  which gives the marginals, is skipped unless asked for (release notes of GAMS
  54: `requestMarginals`, and CPLEX's `solvefinal`, now 0). With
  `requestMarginals=1`, or `solvefinal 1` in `cplex.opt`, CPLEX returns those of
  the fixed LP. HiGHS has no such option and returns NA with
  `requestMarginals=1` too. NA counts as nonzero in a `$`-condition and stays NA
  in a product, so the TIMES reports taken from marginals (`PAR_COMBALEM`,
  `PAR_ACTM`, `PAR_NCAPM` and the others, `rptmisc.rpt` L21-64) read NA; those
  taken from levels do not change. The harness does not ask for marginals.
- **CONVERT.** `jb`, `ji`, `jsc` and `jsi` hold the column, `js1` and `js2` the SOS
  set and the column, and a column is in one of them only. The bounds of a
  semi-continuous column in `x` are its two limits, not 0 and the upper one. The
  label of a discrete column follows its type (`b3`, `sc5`, `s1s1('7')`) and is the
  same in `DictMap`. `canonical_from_dump` (`src/reference/lp.jl`) reads them.

## Without a licensed GAMS

The demo licence of the PyPI GAMS system runs the harness itself, but it
solves and exports only models up to 2,000 rows or columns:

```
pip install pyarrow pandas "gamsapi[transfer]==54.6.0" gamspy_base==54.6.0 gamspy_highs==54.6.0
python reference/python/register_highs.py          # one-off: add HiGHS to the PyPI GAMS system
python reference/python/make_reference.py --out ../timesjl-reference \
    --root times_source=../TIMES_model --root times_demo=../TIMES_Demo \
    --model TIMES_Demo-demo12 --solvers HIGHS,CPLEX \
    --gams "$(python -c 'import gamspy_base;print(gamspy_base.directory)')/gams"
```

No model in the suite fits that limit at present: TIMES_Demo demo12 has
8,695 rows with REDUCE off, and TIMES-NZ and TIM are larger, so their solves,
CONVERT exports and all timings need a licensed GAMS. The pre-solve dump needs
no solve and can be made under the demo licence for any model. The M1.0 gate
first passed on 18 Oct 2026 under the demo licence; see `docs/discrepancies.md` ("Settled") for
the CONVERT layouts found by the first run.
