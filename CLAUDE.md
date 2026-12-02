# TIMES.jl — working rules for Claude

This repository ports the IEA-ETSAP TIMES model generator from GAMS to
Julia/JuMP. These rules apply in every Claude session (claude.ai Project,
Claude Code in the terminal, VS Code, or the desktop app).

## Baseline
- Translate only from TIMES v4.9.8, `etsap-TIMES/TIMES_model` @ `7064680`
  (Antti Lehtilä's v4.9.8 commit; James's fork holds the same commit).
  Version (James, 11 Nov 2026): v4.9.7 (`d9a6a25`) until the M1.3 gate
  closed (25 Nov 2026); then the whole baseline moves to v4.9.8: the source
  download re-pinned (26 Nov 2026), its diff translated, every GAMS reference
  rerun with it. The diff was translated on 28 Nov 2026 (ppmain.mod,
  pp_qack.mod, pp_chp.mod, coef_obj.mod, prepret.dsc; docs/m13-plan.md,
  "The move to v4.9.8"); the suite references with v4.9.8 follow
  (docs/translation-guide.md, "Source of truth").
- Equation reference: `jamesglynn/TIMES_Documentation`, Part II.
- If the GAMS code and the documentation disagree, follow the GAMS code and
  log the discrepancy in `docs/discrepancies.md`.

## Phase 1 rules (faithful translation)
- Match GAMS results exactly. Do not reformulate, aggregate, substitute or
  tune for performance; that is Phase 2.
- Exception (James, 11 Nov 2026; #35, #54): a change to internal code or data
  structures, such as a speed-up of shared code, is allowed when the
  generated LP stays identical: layer 2 at 1e-9, with the same rows, columns
  and order. The equations and GAMS semantics are still translated as written.
- Keep the GAMS names (`EQ_COMBAL`, `VAR_ACT`, `COEF_CPT`, ...).
- Cite the GAMS source in every docstring: `# GAMS: <file> L<start>-<end>, v4.9.7`.
- Write `$`-conditions as explicit sparse index sets. Never build dense
  Cartesian products.
- Copy GAMS defaults, implicit zeros and interpolation exactly, and document them.
- Translate one GAMS file or equation family per change: one commit each,
  with its own parity check. The verified changes of a day go to James in
  one PR (James, 26 Nov 2026; before: one PR each).

## How to work
- Before writing code, name the GAMS files and line ranges being translated.
- If you have not seen the relevant GAMS source, read it from the
  `TIMES_model` clone; never reconstruct it from memory.
- Flag any behaviour you cannot confirm from the source instead of guessing.
- For each change, say how GAMS parity will be checked.
- Milestone order, tolerances and definition of done: `docs/translation-guide.md`
  (M1.0 foundations → M1.1 model generation on GAMS dumps → M1.2 coefficients
  → M1.3 preprocessing → M1.4 DD reader → M1.5 run options → M1.6 reporting
  → M1.7 release). Do not start a milestone until the previous gate passes.
  One exception (James, 3 Nov 2026): M1.4 is developed alongside M1.3, in a
  second Claude tab working in its own git worktree (`../TIMESjl-m14`). It is
  checked against the `input/` dumps, which do not depend on M1.3. Its gate
  still waits for the M1.3 gate.
  A second exception (James, 27 Nov 2026; m16-q1): M1.6 may start before
  the M1.5 gate, its harness change first; three M1.5 options read report
  outputs. The M1.6 gate still waits for the M1.5 gate.
- Approved plans (James, 3 Nov 2026): the Phase 1 plan is approved, with
  M1.3 in the order of `docs/m13-plan.md`. Work through it without waiting
  for a plan approval per change, and stop only to depart from it. James
  reviews one PR a day, at the 9:00 check-in (James, 26 Nov 2026; from
  Monday 30 Nov to Saturday 5 Dec 2026 the check-in and the review are at
  7:00 Central European Time). The PR starts with a "Decisions for you"
  list.
- Parallel lanes (James, 26 Nov 2026): several agents may work at once, each
  on its own branch and git worktree, managed by one Claude session that
  briefs them, checks each change at the validation layers and combines the
  verified ones into the daily PR. Only the managing session writes
  `docs/decisions.md`. GAMS references still come from James's workstation
  alone, within its run limits.
- Phase 1 scope (James, 26 Nov 2026): MACRO with MSA and the mixed-integer
  and nonlinear features (the DSC lumpy investments and block retirements,
  the discrete unit commitment, ETL, TIMES-Micro, %DAMAGE% NLP, the gas-grid
  pressure points and %SOLMIP%, the PTDF candidate lines) move after M1.7,
  with the ECB, CLI, ABS, MCA and IER extensions. They stay refused with
  their message. The run options VALIDATE, PREP_ANS and INTEXT_ONLY move
  with them (James, 27 Nov 2026; m16-q5).
- Phase 2 lane (James, 26 Nov 2026): Phase 2 speed work runs alongside the
  rest of Phase 1, before M1.7, limited to changes that leave the generated
  LP identical (the exception above: layer 2 at 1e-9, same rows, columns and
  order). Target: Phase 2 complete by Wednesday 2 Dec 2026, which means
  model generation within 5x GAMS, warm (P2-6), while aiming for 5x faster
  than GAMS. The target covers preprocessing, coefficients and generation
  together, on one thread, with the data in memory (James, 27 Nov 2026;
  #208 d1 to d3).
- Speed work stays off `main` until the Phase 1 release (James, 28 Nov
  2026): it is developed and gated on the branch `phase2-speed`, which
  takes `main` in by merge and joins `main` after M1.7. No PR to `main`
  carries a change made for speed. The tag `faithful-2026-11-27` (`main`
  after #208) marks the source before any speed change.
- Decision log (James, 11 Nov 2026): every question in a PR's "Decisions for
  you" list or at a check-in goes into `docs/decisions.md` with its outcome.
  A merge accepts a recommendation the PR already builds in. A question with
  no built-in default, or a choice the PR made for him, stays on the log's
  "Open decisions" list and is asked again at each 9:00 check-in until James
  answers; nothing that depends on it starts. Rule-level decisions (known
  differences, licences and test data, departures from these rules or the
  plan) need James's explicit yes; a merge never counts. Update the log in
  each PR, and record the outcome when it merges or James answers.

## Validation (every PR)
| Layer | Check | Tolerance |
| --- | --- | --- |
| Data | preprocessed sets/params vs GAMS dump | 1e-9 |
| Matrix | rows, columns, coefficients, RHS, bounds vs CONVERT DumpGDX | 1e-9 |
| Solution | objective; each optimum cross-evaluated in the other model | 1e-6 |
| Reporting | report parameters and `.vd` vs GAMS | 1e-6 |

OTUS9r at the M1.3 gate (James, 11 Nov 2026; #61): layer 3 is checked one
way, CPLEX's GAMS optimum cross-evaluated in TIMES.jl; HiGHS on OTUS9r is
looked at separately.

Any mismatch blocks the merge. Justified differences go in
`docs/known-differences.md`.

## Reference runs
- `reference/README.md` describes the GAMS harness. Reference solver is CPLEX
  on a licensed GAMS; HiGHS is run on both sides for open-source parity and CI.
- The PyPI GAMS demo licence solves only models under 2,000 rows and columns;
  no suite model fits (TIMES_Demo demo12 has 8,695 rows with REDUCE off), so
  solves, CONVERT exports and all timings come from a licensed GAMS on one
  machine. Pre-solve dumps need no solve and work under the demo licence, and
  so do the M1.3 checkpoint dumps (`input/`, `init/`, `prep/`, `prelv/`,
  harness 0.3.0): `make_reference.py --only presolve` adds them, with `ppm/`
  and `coef/` where missing, to any reference (`run_references.ps1
  -Checkpoints` on James's workstation, which stays the reference of record).
- Full batch on Windows with GAMS and CPLEX: `scripts/run_references.ps1`
  (clones and pins every model repo, runs the suite, then the M1.0 gate).
  It runs the **core** tier by default: one baseline case per model, for fast
  development cycles (James, 30 Oct 2026). Policy and secondary scenarios and
  the very large models are in the **milestone** tier (`-Set milestone`),
  run at milestone gates or when a change reaches a feature only they have.
  `tier` is set per model in `reference/suite.toml`.
- Reference GAMS (James, 30 Oct 2026): every reference run is made with GAMS 54
  (54.6.1 on James's workstation), so solves, dumps and timings compare across
  the suite. `run_references.ps1` stops if the GAMS it finds is another major
  version (`-GamsMajor`, default 54), and `-Resume` redoes any run made with
  another version. References made with GAMS 52.1.0 are rerun.
- cuOpt lane (James, 10 Nov 2026; `scripts/cuopt/README.md`): informational
  layer 3 with NVIDIA cuOpt on the GPU, never a merge gate. Nightly on a
  GitHub T4 runner for the public fixtures (GPU-share sweep 25/50/100% with
  MPS), and in WSL2 on James's workstation for local runs (TIM allowed, results
  stay there). A cuOpt run on the GPU has no limit on its CPU threads and reserves 2 in
  the run pool; a cuOpt run that solves on the CPU keeps the 12-thread limit
  (James, 27 Nov 2026). The local WSL2 nightly runs until 8 Dec 2026, then is
  stopped and reassessed (James, 11 Nov 2026; `register_nightly.ps1 -Until`).
- Single model by hand, from the repo root: pass a `--root` for every
  placeholder that model uses (see `reference/suite.toml`), e.g.
  `python reference/python/make_reference.py --out ../timesjl-reference --solvers CPLEX,HIGHS --root times_source=../TIMES_model --root times_demo=../TIMES_Demo --model TIMES_Demo-demo12`
  (clone `etsap-TIMES/TIMES_model` at the baseline commit and `etsap-TIMES/TIMES_Demo`)
  then `julia --project=. scripts/m10_gate.jl ../timesjl-reference/<model>/<variant>`.
  On James's workstation `timesjl-reference` and `timesjl-sources\TIMES_model`
  hold v4.9.7; v4.9.8 references go to their own folder, made with
  `timesjl-sources\TIMES_model-v4.9.8` (make_reference.py refuses to mix them).
- Local run limits on James's Windows workstation: a run pool (James, 26 Nov
  2026; it replaced "12 threads per run, at most 4 runs at a time" of 29 Oct
  2026), for load management and comparable, fair resources across tests.
  Each model has a thread class (`threads` in `reference/suite.toml`): 6 for
  the small models, 12 for the large. A run reserves its class from its start
  until its barrier ends, then fewer (2 during crossover, then 1); a run with
  several solves keeps its class to the end; nothing is re-acquired. A run
  starts only when its threads are free (of 48, 2 kept free, also by measured
  load) and the RAM of its last peak is free; there is no limit on the number
  of runs. Timing runs follow the same rule. `make_reference.py` and the cuOpt
  nightly task enforce it (`reference/python/runlimits.py`); the Julia scripts
  join it when started through `reference/python/pool_run.py`, which
  reserves the class, passes it as `TIMESJL_THREADS` and keeps 1 thread once
  the script's last solve is over (a HiGHS run holds its class until then;
  James, 27 Nov 2026, #207 d9); started without it, they set HiGHS `threads`
  from `TIMESJL_THREADS` (default 12) and are seen only through the measured
  load. Any other script
  started on that machine keeps to the same rule. Compare timings only
  between runs made under the same rule and class.
- The job scheduler (James, 2 Dec 2026, q1 to q8; `reference/python/tq.py`,
  `sched.py`; `reference/README.md`, "The job scheduler"): TIMES.jl's own runs
  go through one queue, `tq`, which replaces the launcher's fixed reservation
  and the nightly batch's limit of 4 jobs. A job is charged 1 thread while it
  generates and asks for its threads when its solve starts (they may rise:
  this replaces "nothing is re-acquired" for these runs); the class 6 or 12
  is the upper limit, and the grant follows what the solve was measured to
  use. A timing run keeps a fixed class from start to end and runs in a quiet
  window. Runs outside the queue (Veda, GAMS references, cuOpt) count as they
  are measured and through the ledger. Order: James's priority for the day,
  then the cheapest proof, with large jobs booked so that they do not starve.
  In the daytime a job whose stages did not change is skipped; the night runs
  everything. A GAMS reference run holds 1 thread while GAMS generates, with
  its class earmarked (other runs count it as taken, but for a queue job of 1
  thread that ends within 15 minutes), and takes the class when its solver
  starts; GAMS's own thread count is unchanged. Timings: `tq_jobs.py` queues them, in the quiet
  window (the machine to itself, from 02:00) until the noise measurement
  (`tq spread`) says otherwise; a solve whose time is compared waits for all
  its threads. The queue's folder (`local\queue`) is never committed.

## Test-model licences
- Translate, test, debug, profile and improve TIMES.jl only on models with a
  clearly stated open-source or open-data licence that allows redistribution
  and derivative works (OSI-approved, or Open Definition data licences such
  as CC0, CC BY, CC BY-SA). No licence stated, NC, ND, closed or proprietary:
  never used, not even locally or "just to check". Details and the current
  list: `docs/test-models.md`.
- Users may run TIMES.jl on proprietary models; the translation does not
  learn from them. Nothing derived from a closed model (data, results,
  timings, error reports carrying its data) enters this repository, its
  issues or its pull requests, and no design decision rests on one.
- `reference/suite.toml` records each model's `licence` (SPDX) and
  `redistribute`; `reference/python/test_suite.py` enforces it. CI fixtures
  come only from models with `redistribute = "public"`, listed in
  `test/fixtures/public_fixtures.toml`.
- Primary test models (27 Oct 2026): TIMES_Demo demo12 (CC BY 4.0; CI
  fixtures), TIM (exception, below) and OTUS9r (ESMA, from EPA's public-domain
  EPAUS9rT; `esma-ie/OTUS9r`, CC BY-SA 4.0, public from 30 Oct 2026).
  OTCGEN and OTNYC (ESMA, from EPA's public-domain Generative COMET and
  COMET-NYC; `esma-ie/OTCGEN`, `esma-ie/OTNYC`, CC BY-SA 4.0) joined the
  suite's core tier on 30 Oct 2026.
- One named exception: TIM (CC BY-NC-SA 4.0; public source, non-commercial
  licence), kept by James on 27 Oct 2026 for research use only, never for
  commercial work. Its source is an esma-ie fork of
  MaREI-EPMG/times-ireland-model with DD files James generates. It runs on
  James's machine only; nothing derived from it is committed, published or
  made a fixture.
- OTAI (ESMA; `esma-ie/otai`, CC BY-SA 4.0) joins the suite from James's DD
  scenarios, which stay off GitHub until the paper and model are published
  (James, 26 Nov 2026). Until then they are handled like TIM: a local source
  (`timesjl-sources/OTAI`), `redistribute = "private"`, neutral scenario
  names, results on the local board only, and nothing derived from them
  (sizes, objectives, timings, logs, fixtures) in this repository, its
  issues or its pull requests. On publication it becomes `public`, pinned to
  the repository commit.
- Never use anything from the `esma-cgep` GitHub organisation (an archived
  Columbia institution kept for transparency only), including
  `esma-cgep/tim-gams`: no models, DD files, licences or code.
- Removed and never to be re-added without a stated open licence: the DemoS
  models (removed 27 Oct 2026; DemoS_012 stays as TIMES_Demo demo12, CC BY
  4.0), TIMES-GEO, ETSAP-TIAM. PROTO is not a test model.
- Every suite model records `source_repo`, `licence_url` and
  `licence_checked`; ESMA model repositories keep GAMS-ready files in
  `dd/<scenario>/` with provenance in `dd/README.md`.
- If you have not seen a model's licence at its source, ask; do not assume.

## Repository
- Licence GPL-3.0-or-later (derivative of TIMES); keep the ETSAP notice and
  `AUTHORS.md` current. If IEA-ETSAP releases TIMES under the AGPL, TIMES.jl
  intends to relicense to AGPL-3.0-or-later; contributions are accepted under
  both licences (`CONTRIBUTING.md`).
- Repository `esma-ie/TIMESjl`, public from 30 Oct 2026, before the MVP, as
  an open experiment in AI-assisted translation (James, 27 and 30 Oct 2026).
  Its history starts with one commit holding the pre-publication work
  (17-30 Oct 2026), which was developed in private repositories
  (`esma-ie/TIMES.jl`, then `esma-ie/TIMESjl`, now `esma-ie/TIMESjl-private`)
  and is not published: it held material from models without an open
  licence. Keep the public repository so: no branch, commit, pull request,
  issue, release asset or tag may hold anything derived from a model without
  an open licence, and TIM material never enters it.
- Solver timings (James, 20 and 22 Nov 2026; #182 d6, #184 d6): no timing of
  CPLEX or another Restricted Solver of the GAMS EULA ("Publication of
  Benchmarks": COPT, Gurobi, KNITRO, LINDO, Xpress, ODHCPLEX), GAMS's or
  TIMES.jl's, nor any figure taken from such a run or a ratio to one, goes
  into the public repository, its issues or its pull requests. They go to
  the local board and the private repository `esma-ie/timesjl-unpublished`
  (open models only). GAMS's timings with other solvers (GAMS/HiGHS) and
  from runs that call no solver may be published, with the method stated.
- Commit messages end with the session attribution lines Claude Code
  supplies. Keep them: the README points readers to the `Co-Authored-By`
  line to see which model wrote each commit.
