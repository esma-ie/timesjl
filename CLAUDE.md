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
  Gate overlap (James, 29 Dec 2026; plan-q30): once both are merged, the
  M1.5 and M1.6 gate evidence comes from the same runs, and the gates close
  in order, M1.5 first and M1.6 the next morning. A full daytime run on the
  same commit counts as one of a gate's two evidence runs. The checks
  themselves are unchanged. The two evidence runs (James, 1 Jan 2027;
  plan-q58) are two complete runs on one commit, at any hour; many crafted
  cases may run in one process, once a comparison has shown the same verdicts
  as one process per case.
- Approved plans (James, 3 Nov 2026): the Phase 1 plan is approved, with
  M1.3 in the order of `docs/m13-plan.md`. Work through it without waiting
  for a plan approval per change, and stop only to depart from it. James
  reviews one PR a day, at the 9:00 check-in (James, 26 Nov 2026; from
  Monday 30 Nov to Saturday 5 Dec 2026 the check-in and the review are at
  7:00 Central European Time). The PR starts with a "Decisions for you"
  list. A second, short check-in at 16:00 (James, 15 Dec 2026), on the
  days of the 9:00 review: the questions that came up during the day and
  the night's runs to approve; no PR review and no merge.
  From Wednesday 30 Dec 2026 to 31 Jan 2027 (James, 29 Dec 2026): a review
  with merges at 9:00 and at 16:00, every day, weekends included. Rule E's
  "one PR a day" reads "one PR per review" for those weeks. Exception (James,
  1 Jan 2027; plan-q62): from Monday 18 to Friday 22 Jan 2027, one review a
  day, at a time that suits him. An evening message (James, 1 Jan 2027;
  audit-8): at about 18:00, at most three questions, only when they hold up a
  chain of work.
- Release branch (James, 29 Dec 2026; plan-q29): `release-27.0` is cut at
  the merge of 28 Dec 2026 (`1fee991`). The release pass, its fixes and the
  tag v27.0.0 (1 Jan 2027) go on that branch; verified work merges to `main`
  again from the review of 30 Dec. This replaces the freeze of `main` until
  the tag.
- Parallel lanes (James, 26 Nov 2026; rules of 14 Dec 2026, plan-q9):
  several agents may work at once, each on its own branch and git worktree,
  managed by one Claude session: the managing session, also called the
  integrator. Its rules are in "Parallel lanes" below. GAMS references still
  come from James's workstation alone, within its run limits.
- Phase 1 scope (James, 15 Dec 2026; plan-q11, q11a to q11c; it replaces
  the scope of 26 and 27 Nov 2026): every feature whose GAMS solve CPLEX
  and HiGHS can make is in Phase 1, before the M1.7 release. TIMES solves
  only LP, MIP, NLP or MINLP (`solve.mod` L24-33).
  - In: the DSC block retirements (RCAP_BLK), ETL, the gas-grid pressure
    points (GG_PP), the ECB, CLI, ABS and IER extensions, and the run
    options VALIDATE, PREP_ANS and INTEXT_ONLY.
  - In if GAMS/HiGHS accepts their SOS1 and semi-continuous variables (to
    be tested; otherwise CPLEX is their only reference): the DSC lumpy
    investments and the PTDF candidate lines.
  - In, with CPLEX as the reference: the discrete unit commitment. TIMES
    writes its indicator constraints only for CPLEX and Xpress; TIMES.jl's
    open solve of it is checked at layer 3 only.
  - After the M1.7 release, as their own dated plan (plan-q18): the
    nonlinear features, MACRO (YES, MSA, CSA, MLF; their LP steps are
    ordinary TIMES), TIMES-Micro, %DAMAGE% NLP and the MINLP combinations.
    Their GAMS references are made now, with trial solvers (CONOPT first,
    IPOPT beside it) in a window before 26 Dec 2026. They stay refused with
    their message until translated.
  - Still refused: MCA (no source in v4.9.8) and BENCOST (m16-q6).
  - TIMES_Demo `model-ge` (MACRO MLF, CC BY 4.0) is used as crafted cases,
    not as a suite model (plan-q11c).
- Phase 2 lane (James, 26 Nov 2026): Phase 2 speed work runs alongside the
  rest of Phase 1, before M1.7, limited to changes that leave the generated
  LP identical (the exception above: layer 2 at 1e-9, same rows, columns and
  order). Target: Phase 2 complete by Wednesday 2 Dec 2026, which means
  model generation within 5x GAMS, warm (P2-6), while aiming for 5x faster
  than GAMS. The target covers preprocessing, coefficients and generation
  together, on one thread, with the data in memory (James, 27 Nov 2026;
  #208 d1 to d3). "Complete" (James, 18 Dec 2026; plan-q7): on every open
  model of the suite, not only the core tier; timed from the data in
  memory (GAMS's input dump), with the run from DD files reported beside it
  once a tool for it exists; integer labels start right after the Phase 1
  release.
  New target (James, 29 Dec 2026; p2-q12; it replaces "within 5x GAMS"):
  faster than GAMS. Measured on Linux, on the middle one of the three
  repeats, for preprocessing, coefficients and generation together, with
  each stage reported beside it; no solve time on either side. GAMS's time
  is its generation time on Linux. A figure taken from a CPLEX run stays
  off the public repository (Solver timings, below); the public figure
  uses GAMS's generation time from a run that calls no solver. The
  declaration of Thursday 31 Dec 2026 is a progress report against this
  target. Phase 2 is complete (James, 1 Jan 2027; p2-q21) when all eight open
  models of the suite meet this target, with REDUCE on and with it off; James
  declares it. Before M1.7 (James, 1 Jan 2027; p2-q20, an exception to
  plan-q7): once the proven speed changes are on `main`, a test of plain number
  arrays on OTCGEN's data, in scripts only, compared at 1e-9; under three times
  faster, conversion included, the idea is dropped.
- Speed work stays off `main` until the Phase 1 release (James, 28 Nov
  2026): it is developed and gated on the branch `phase2-speed`, which
  takes `main` in by merge after each daily merge (rule G; James, 14 Dec
  2026) and joins `main` after M1.7. No PR to `main`
  carries a change made for speed. The tag `faithful-2026-11-27` (`main`
  after #208) marks the source before any speed change.
  From the tag v27.0.0 (James, 29 Dec 2026; plan-q33; it replaces "off
  `main` until M1.7"): a `phase2-speed` change proven identical on every
  open model (the order fingerprints of rule F, and layer 2 at 1e-9: the
  exception of 11 Nov 2026) merges to `main`. The tag `faithful-2026-11-27`
  stays.
- Decision log (James, 11 Nov 2026): every question in a PR's "Decisions for
  you" list or at a check-in goes into `docs/decisions.md` with its outcome.
  A merge accepts a recommendation the PR already builds in. A question with
  no built-in default, or a choice the PR made for him, stays on the log's
  "Open decisions" list and is asked again at each check-in until James
  answers; nothing that depends on it starts, and after two days
  without an answer the lane that depends on it stops (rule J; James,
  14 Dec 2026; days, not check-ins, from 15 Dec 2026). Rule-level decisions (known
  differences, licences and test data, departures from these rules or the
  plan) need James's explicit yes; a merge never counts. Update the log in
  each PR, and record the outcome when it merges or James answers.

## Parallel lanes
Rules A to K and the roles (James, 14 Dec 2026; plan-q9). November's merge
conflicts were in shared documents and lists, not in source code: these
rules take those out of the lanes' hands. A **lane** is one agent on one
named piece of work, on its own branch and in its own git worktree (a
second working copy of the repository). The **managing session** is the one
Claude session that runs the lanes; it is also called the integrator.

- The managing session (James, 26 Nov and 14 Dec 2026): one, in the main
  checkout. It briefs the lanes, gives out numbers, queues the proofs in
  `tq`, checks each change at the validation layers, merges the verified
  lanes in a fixed order into the day's combined branch, assembles the
  fragments, opens the daily PR, and creates and removes worktrees. It
  writes no translation code.
- A lane (James, 14 Dec 2026): one change at a time, in its own worktree. It
  edits the files it owns, runs its own unit tests, and writes fragments and
  a handoff note. It never edits a shared document, queues a heavy run
  (a GAMS run, a gate, a solve, a timing) or merges.
- Briefs and handoff notes (James, 14 Dec 2026): a brief holds the goal in
  one sentence; the change number and ids; the GAMS files and line ranges;
  the files the lane owns and the shared lines it may touch; the proof and
  its tolerance; the crafted case; the fragments to write; when to stop and
  ask. A handoff note holds the commit ids; what was proved, with the
  result; the proofs the managing session is asked to queue; the fragments;
  open questions; anything not confirmed from the GAMS source.
- Rule A, shared documents (James, 14 Dec 2026): `docs/decisions.md`,
  `docs/translation-guide.md`, the milestone plans (`docs/m*-plan.md`),
  `docs/gams-julia-map.md`, `docs/discrepancies.md`,
  `docs/known-differences.md`, `reference/dd/README.md`, `README.md`,
  `CLAUDE.md`, `docs/dashboard/**` and `reference/suite.toml` belong to the
  managing session. A lane never edits them. It writes fragments instead:
  one small file per decision, status line, map row or "as built" note, in
  `docs/fragments/`. The managing session assembles them with
  `reference/python/fragments.py`, and generates the dashboard and the
  README status rows once a day.
- Rule B, shared code lists (James, 14 Dec 2026): a lane cannot test a new
  file without its line in `src/TIMES.jl`, `src/model/generate.jl`,
  `test/runtests.jl`, the fixture lists (`test/fixtures/*.toml`) or
  `reference/crafted.toml`, so lanes do edit these, on their own branch.
  Three things keep that safe. (1) A lane with new files gets a hub file (a
  short file that only lists that lane's new files): `src/report/report.jl`
  for the reports and `src/ext/stc/stc.jl` for the stochastic files, created
  on `main` by the managing session before the lane starts, so new files are listed in the
  hub and not in `src/TIMES.jl`. (2) The managing session merges the lanes
  in a fixed order, resolves these lists by hand and runs
  `reference/python/test_suite.py` after each merge. (3) The known shared
  lines are named in the briefs, with the order in which they merge.
- Rule C, numbers (James, 14 Dec 2026): the managing session gives out every
  number when it briefs a lane: change numbers, decision ids, and the G, D
  and K numbers (GAMS behaviour confirmed and discrepancies, both in
  `docs/discrepancies.md`; known differences). A lane invents none.
- Rule D, owned paths and claims (James, 14 Dec 2026): each lane owns named
  paths, written in its brief. A file outside them is claimed from the
  managing session, one lane per file at a time.
- Rule E, no stacked PRs (James, 14 Dec 2026; a stacked PR is built on top
  of another PR that is not merged yet): a lane branches from `main`. A lane
  that needs another lane's unmerged work branches from the day's combined
  branch, `daily-YYYY-MM-DD`, never from the other lane. The managing
  session opens one PR a day; dashboard, suite and decision-log changes go
  into it, not into side PRs. One exception: the speed lane, which lives on
  `phase2-speed` (rule G).
- Rule F, the order check (James, 14 Dec 2026): two lanes that each add a
  call in `src/model/generate.jl` can merge cleanly and still change the
  order of the LP's rows and columns; layer 2 matches by name and cannot see
  that. So every public fixture has a fingerprint (a short code computed
  from the generated LP: its rows, columns, their order and every
  coefficient) in `test/fixtures/order_fingerprints.json`, checked by the CI
  job `order` (`scripts/order_fingerprints.jl`) on the one Julia version
  that file records (1.13.2 when it was first written); the fingerprints
  compare only within one Julia version. Only the managing session writes
  them, on the daily branch.
- Rule G, the speed branch (James, 14 Dec 2026): `phase2-speed` takes `main`
  in every day. The speed lane merges `main` into it after each daily merge
  and resolves the conflicts itself, since it knows its code; the managing
  session then runs its gate checks again.
- Rule H, worktrees (James, 14 Dec 2026): named `<repo>-wt-<lane>`, beside
  the clone. One per lane, created by the managing session and removed by it
  when the lane's work is merged. Long-lived: only the nightly batch's
  worktree and one for `phase2-speed`.
- Rule I, a second reader (James, 14 Dec 2026): every change is read by a
  second reader (below) before it is combined.
- Rule J, limits (James, 14 Dec 2026): at most five lanes at once; groups of
  one lane that work side by side count as lanes. From 28 Dec 2026
  (plan-q14): four lanes feeding the daily PR and two on `phase2-speed`
  (lane P for generation, a second for preprocessing and coefficients).
  Until 31 Jan 2027 (James, 29 Dec 2026; plan-q36): at most eight lanes at
  once. Each Monday (4, 11, 18 and 25 Jan), at the 16:00 check-in, James
  and the managing session review whether more lanes or a second managing
  session would speed up the plan's completion. The eight places until the
  code of M1.5 is done (James, 1 Jan 2027; plan-q56): A, A2, B, B2, C, F, F2
  and P; F2 takes ABS, then IER. Each lane has three briefs waiting, and a check
  at 22:00 that every lane has work.
  From 17 Dec 2026, at most
  five new questions in a day's "Decisions for you" list, each with a
  recommendation. An unanswered question stays on the Open decisions list
  and is asked at each check-in; after two days without an answer (James,
  15 Dec 2026: days, not check-ins, now that there are two check-ins a
  day), the lane that depends on it stops. Silence never decides a question.
- Rule K, until the M1.7 release (James, 14 Dec 2026; until the release,
  not 1 Jan 2027: James, 24 Dec 2026, plan-q13 b): no new suite model
  beyond the OTAI ladder already decided; no redesign of the dashboard; no
  new compute rule beyond what the first measured night decides; no rename;
  no splitting of large source files; no change to how tests or fixture
  lists are registered.
- Second reader (James, 14 Dec 2026): one fresh agent per change, read-only.
  It checks the change against the GAMS lines it cites (line ranges,
  defaults, sparse sets) without having seen the lane's reasoning. It never
  fixes the code itself. A change that fails its second reading twice is
  parked as blocked, with a note, and the lane takes its next item; if it
  needs a decision, it goes on James's list.
  Findings in two classes (James, 29 Dec 2026; plan-q31): a finding on
  meaning (GAMS semantics, sets, defaults, a line range that changes what is
  translated) needs a new full reading, as before; a finding on text
  (citations, wording) is fixed by the lane and checked by the managing
  session, without a new reading. A change is parked only after two
  failures on meaning.
  A third round without asking (James, 31 Dec 2026; plan-q47): after a
  second failure on meaning, the lane goes on to a third round, with a
  reading of it, without James's decision, when the reader says the fault
  is confined to named lines and the fix needs no new refusal and no known
  difference; otherwise the change is parked and goes on James's list, as
  before. A third failure on meaning always parks the change. Every change
  still passes a reading before it is combined.
- Morning triage (James, 14 Dec 2026): one agent after each night,
  read-only. It sorts the night's failures into harness fault, reference
  fault or real mismatch, for the managing session. It changes nothing.
- Measurement role (James, 14 Dec 2026; plan-q17), from 16 Dec 2026: one
  agent, read-only; a role, not a lane. It gathers evidence while CPUs are
  idle: profiles (where a run spends its time) of preprocessing,
  coefficients and generation; the time to hand the finished model to the
  solver; the noise measurement (`tq spread`); and the identity check (the
  same fingerprint before and after) of each speed commit on every open
  model. It asks the managing session to queue these runs and writes its
  results to the local board. It never edits a tracked file, queues a run
  itself or publishes a timing.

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
  and `coef/` where missing, to any reference. James's workstation stays the
  reference of record.
- Full batch with GAMS and CPLEX: `scripts/run_references.ps1` (clones and
  pins every model repo, runs the suite, then the M1.0 gate) is a Windows
  script. The workstation runs Linux since 13 Dec 2026 and the script has no
  Linux version yet; until it has, run `make_reference.py` by tier
  (`--tier core` or `--tier milestone`, with a `--root` for each model's
  source), then the M1.0 gate. The **core** tier is the everyday one: one
  baseline case per model, for fast development cycles (James, 30 Oct 2026).
  Policy and secondary scenarios and the very large models are in the
  **milestone** tier, run at milestone gates or when a change reaches a
  feature only they have. `tier` is set per model in `reference/suite.toml`.
- Reference GAMS (James, 30 Oct 2026): every reference run is made with GAMS 54
  (54.6.1 on James's workstation), so solves, dumps and timings compare across
  the suite. The Windows batch script stopped if the GAMS it found was
  another major version and redid any run made with another
  (`run_references.ps1 -GamsMajor`, `-Resume`). `make_reference.py` has no
  such check: until the Linux batch script has it, confirm that `gams` is
  GAMS 54 before a reference run (each run's `gams_version` is recorded in
  the reference). References made with GAMS 52.1.0 are rerun.
- Mixed-integer references (James, 30 Dec 2026; plan-q38): every mixed-integer GAMS reference is solved to
  a zero gap (`optcr=0`), and the setting is recorded in the reference; ETL keeps its own 1e-6. Without it,
  a comparison of objectives at 1e-6 means little. `make_reference.py` sets it, records the gap in force and
  the solver GAMS ran at each solve, and ends the reference with CHECK if either is another than asked for or
  was not read (harness 0.3.12, 1 Jan 2027). A mixed-integer reference made with an earlier harness is not a
  reference of record.
- cuOpt lane (James, 10 Nov 2026; `scripts/cuopt/README.md`): informational
  layer 3 with NVIDIA cuOpt on the GPU, never a merge gate. Nightly on a
  GitHub T4 runner for the public fixtures (GPU-share sweep 25/50/100% with
  MPS), and on James's workstation for local runs (TIM allowed, results
  stay there). A cuOpt run on the GPU has no limit on its CPU threads and
  reserves 2 in the run pool; a cuOpt run that solves on the CPU keeps the
  12-thread limit (James, 27 Nov 2026). The local nightly ran in WSL2 under
  Windows until 8 Dec 2026 and stopped then, as decided (James, 11 Nov
  2026). The workstation runs Linux since 13 Dec 2026: WSL2 is gone, cuOpt
  is not installed there yet, and the local nightly does not restart before
  James has reassessed it.
- Single model by hand, from the repo root: pass a `--root` for every
  placeholder that model uses (see `reference/suite.toml`), e.g.
  `python reference/python/make_reference.py --out ../timesjl-reference --solvers CPLEX,HIGHS --root times_source=../TIMES_model --root times_demo=../TIMES_Demo --model TIMES_Demo-demo12`
  (clone `etsap-TIMES/TIMES_model` at the baseline commit and `etsap-TIMES/TIMES_Demo`)
  then `julia --project=. scripts/m10_gate.jl ../timesjl-reference/<model>/<variant>`.
  On James's workstation `timesjl-reference` and `timesjl-sources/TIMES_model`
  hold v4.9.7; v4.9.8 references go to their own folder, made with
  `timesjl-sources/TIMES_model-v4.9.8` (make_reference.py refuses to mix them).
- Local run limits on James's workstation: a run pool (James, 26 Nov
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
  between runs made under the same rule and class, and on the same
  operating system: timings made under Windows (to 13 Dec 2026) do not
  compare with timings made under Linux (James, 14 Dec 2026; #221 d1).
- The job scheduler (James, 2 Dec 2026, q1 to q8; `reference/python/tq.py`,
  `sched.py`; `reference/README.md`, "The job scheduler"): TIMES.jl's own runs
  go through one queue, `tq`, which replaces the launcher's fixed reservation
  and the nightly batch's limit of 4 jobs. A job is charged 1 thread while it
  generates and asks for its threads when its solve starts (they may rise:
  this replaces "nothing is re-acquired" for these runs); the class 6 or 12
  is the upper limit, and the grant follows what the solve was measured to
  use. A timing run keeps a fixed class from start to end and runs in a quiet
  window. Runs outside the queue (GAMS by hand, GAMS references, cuOpt) count as they
  are measured and through the ledger. Order: James's priority for the day,
  then the cheapest proof, with large jobs booked so that they do not starve.
  In the daytime a job whose stages did not change is skipped; the night runs
  everything. A GAMS reference run holds 1 thread while GAMS generates, with
  its class earmarked (other runs count it as taken, but for a queue job of 1
  thread that ends within 15 minutes), and takes the class when its solver
  starts; GAMS's own thread count is unchanged. A GAMS/HiGHS reference solve is charged 2 threads, not its
  class (James, 31 Dec 2026; tq-q11); so is the CPLEX solve of a small crafted case (James, 1 Jan 2027;
  plan-q59). Timings: `tq_jobs.py` queues them, in the quiet
  window (the machine to itself, from 02:00) until the noise measurement
  (`tq spread`) says otherwise; a solve whose time is compared waits for all
  its threads. The queue's folder (`local/queue`) is never committed.
  Pinned timings (James, 29 Dec 2026; plan-q32): a timing run may get a
  fixed set of cores and memory and run beside other queue work, but only
  once the noise measurement (`tq_jobs.py noise`: runs in the quiet window
  and runs beside load on pinned cores, on open models) shows its spread
  stays within the quiet spread plus a margin James has agreed. Until then
  the quiet window stands, with one exception (James, 1 Jan 2027; p2-q19): to
  decide whether a speed change stays, both versions may be timed in turn on the
  same pinned cores beside other work, three runs each, judged on the total and
  only where the difference exceeds the spread; such a figure is never one of
  record and is not published. Gate evidence and timings may also run in the
  daytime, at day-rate electricity (James, 29 Dec 2026; plan-q35 a).
  Around the clock (James, 30 Dec 2026; tq-q9; it replaces the nightly start at 23:01 of plan-q12 and lifts
  rule K's "no new compute rule" for this change): the queue runs jobs day and night, TIMES.jl's and
  James's other model runs, on the workstation and, for open models without GAMS, on the second machine.
  The full check of `main` (the former nightly batch) is queued when `main` gets a new commit, with a daily
  backstop at 23:01 for a commit that has had none; a job still open from an earlier check is skipped, not
  a reason to stop. A merge that changes documents only gets no full check, and the
  JRC probe runs at most once a day (James, 31 Dec 2026; tq-q10). Night-rate electricity is no longer a reason in scheduling. Priority classes, highest
  first: James's priority for the day; short proofs for lanes; the full check of `main`; long record runs
  (reference runs and his other models' runs); timings, which run pinned to one socket once the split
  test has passed (plan-q32) and until then wait for the machine to themselves. Until the M1.6 gate the
  checks of TIMES.jl go before waiting jobs of his other models, which run at most two GAMS solves at once
  on the workstation (James, 1 Jan 2027; plan-q54).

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
