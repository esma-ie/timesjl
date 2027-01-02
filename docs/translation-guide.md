# TIMES.jl Translation Guide (GAMS → Julia/JuMP)

## Purpose
Port the TIMES model generator from GAMS to Julia/JuMP with exact numerical
parity. Phase 1 is a faithful translation: no reformulation and no
optimisation. Performance work happens in Phase 2.

## Source of truth
- Baseline: TIMES v4.9.8, etsap-TIMES/TIMES_model @ 7064680 (from 26 Nov
  2026; v4.9.7 @ d9a6a25 until the M1.3 gate). Pin this commit and never
  translate from any other version. The move: the re-pin (26 Nov 2026: the
  source download, the harness, the baseline in the documents); the diff
  translated on 28 Nov 2026, one commit per GAMS file (ppmain.mod,
  pp_qack.mod, pp_chp.mod, coef_obj.mod, prepret.dsc; initsys.mod changes
  only its title), with `TIMES_GAMS_VERSION` moved to 4.9.8 (the QA log's
  title, which GAMS takes from initsys.mod L1); the GAMS references of the
  suite models rerun with v4.9.8 into their own folder (James's
  workstation; open on 28 Nov 2026). What was checked and what was not:
  docs/m13-plan.md, "The move to v4.9.8".
  Citations: a docstring written before the move still says `v4.9.7`. The
  two versions are the same there; only the changed lines cite v4.9.8.
  v4.9.8 shifts lines in ppmain.mod (+2 after L542), pp_qack.mod (+1 at
  L199-200, +7 after L201) and pp_chp.mod (+1 after L13); the citations of
  ppmain.mod and pp_qack.mod keep their v4.9.7 line numbers, those of
  pp_chp.mod are moved.
  The scripts that run slices of ppmain.mod with GAMS (`scripts/ppmain_replay.jl`,
  `scripts/m13_replay.jl`, `scripts/make_*_unit.jl`) cut it by v4.9.7 line
  numbers and take either clone: `ppmain_lines` (scripts/gams_replay.jl)
  maps the numbers for a v4.9.8 clone.
- Equation reference: jamesglynn/TIMES_Documentation, Part II.
- If the GAMS code and the documentation disagree, the GAMS code is
  authoritative. Log every discrepancy in `docs/discrepancies.md`.

## Porting order (equations outwards)
1. M1.0 Foundations: repo, CI, GAMS reference harness (DEBUG dump,
   post-coef dump, pre-solve dump, CONVERT DumpGDX, solution, timings),
   comparison tool.
2. M1.1 Model generation: variables, core + VDA equations, bounds and
   objective, built from GAMS-dumped data.
3. M1.2 Coefficients (coefmain, coef_*).
4. M1.3 Preprocessing (ppmain, pp_*, VDA prep, REDUCE). Gate passed 25 Nov 2026;
   open: the stochastic changes and v4.9.8 (the suite references to rerun).
5. M1.4 GAMS-free DD/.run reader. Gate passed 25 Nov 2026.
6. M1.5 Run options (OBJ variants, MID_YEAR, DSCAUTO, VAR_UC, FIXBOH, ...).
7. M1.6 Reporting + Veda .vd output.
8. M1.7 Phase 1 release + baseline benchmarks.
Do not start a milestone until the previous one passes its parity gate.

## Translation rules
- Keep the GAMS names for sets, parameters, variables and equations
  (e.g. `EQ_COMBAL`, `VAR_ACT`, `COEF_CPT`) so each piece can be traced
  back to the GAMS code.
- Every Julia function or constraint block cites its GAMS file and line
  range in a docstring, e.g. `# GAMS: eqcombal.mod L45-112, v4.9.7`.
- Translate one GAMS file or equation family at a time. Make a separate PR
  for each.
- Write `$`-conditions and domain controls as explicit sparse index sets.
  Never build dense Cartesian products.
- Write each equation in the same algebraic form as in GAMS. No
  substitutions, aggregations or "equivalent" rewrites in Phase 1.
- Copy any GAMS defaults, implicit zeros or interpolation behaviour
  exactly, and document them.
- Leave the Phase 2 work (direct mode, triplets, threading, names off)
  until Phase 2.

## Validation (every PR)
| Layer      | Check                                                   | Tolerance |
|------------|---------------------------------------------------------|-----------|
| Data       | Preprocessed sets/params vs GAMS dump                   | 1e-9      |
| Matrix     | Rows, columns, coefficients, RHS, bounds vs DumpGDX     | 1e-9      |
| Solution   | Objective; check each optimum in the other model        | 1e-6      |
| Reporting  | Report parameters vs GAMS outputs                       | 1e-6      |

Test models: only models with a clearly stated open-source or open-data
licence (docs/test-models.md). TIMES_Demo demo12 (CC BY 4.0;
etsap-TIMES/TIMES_Demo @ 962db86; no discrete-capacity data, so not
DSC-dependent; joins at M1.1), TIMES-NZ (MIT; M1.4), OTAI (CC BY-SA 4.0,
Veda Excel only, via xl2times at M1.4). TIM (CC BY-NC-SA 4.0) is a named
exception: local references only, never committed. The DemoS models were
removed on 27 Oct 2026 (no stated licence). `reference/suite.toml` lists
each model's licence and the milestone at which it joins.
Any mismatch blocks the merge. Record known, justified differences in
`docs/known-differences.md`.

## Definition of done (per component)
- Matches GAMS on all test models at the tolerances above
- GAMS source referenced in docstrings
- Unit tests plus a regression fixture
- Timings logged against GAMS
- Discrepancies recorded

## Decisions (confirmed 17 Oct 2026)
- "No reformulation" = same mathematics as GAMS; sparse data structures
  allowed from day one. Confirmed.
- Extension scope: core + VDA in Phase 1; DSC next. Changed by James on
  15 Nov 2026 (docs/decisions.md): the stochastic extension, ETL, MACRO
  with MSA and damage costs are translated before the M1.3 gate, the
  smaller ones first; the other extensions (ECB, CLI, ABS, IER, MLF, MCA,
  ...) after M1.7 (ECB, CLI, ABS and IER in Phase 1 since 15 Dec 2026,
  plan-q11). Until 15 Nov 2026: MACRO, stochastic, ETL, climate,
  damage after M1.7. Narrowed by James on 17 Nov 2026: the M1.3 gate
  covers the linear features only. The stochastic extension and damage
  costs stay before the gate; ETL (a MIP: binary variables), the DSC
  lumpy investments and block retirements, the discrete unit commitment
  and TIMES-Micro (nonlinear) come after it, still in Phase 1. MACRO with
  MSA comes after the gate too, checked with IPOPT on both sides while
  CONOPT is not licensed (layer 3 at 1e-6 with IPOPT).
  James, 18 Nov 2026 (gate audit, q1 and q2): shaped availability, the rest
  of dynamic timeslices, GR_DEMFR data and %IREAUXBAL% without %POWERFLO%
  are in the M1.3 gate; %OBJANN%, %VALIDATE%, %VINTOPT% 1, %WAVER%,
  %INTEXT_ONLY%, %PREP_ANS%, VAR_UC not YES and the trade bounds of an
  earlier run (bnd_ire.vda) move to M1.5 (docs/m13-plan.md, Gate audit);
  %VINTOPT% 1 and %WAVER% are translated since (M1.5 changes 12 and 13).
  James, 27 Nov 2026 (m16-q5): %VALIDATE%, %INTEXT_ONLY% and %PREP_ANS%
  move on, after M1.7; they stay refused with their message. M1.6 may
  start before the M1.5 gate, its harness change first (m16-q1); its gate
  still waits for the M1.5 gate. Layer 4 compares `.vd` as parsed values
  at 1e-6 (m16-q3).
  James, 22 Nov 2026: the stochastic extension (changes 71-76, after the
  move to v4.9.8; #192 d2) and damage costs from a base run (DAM_ELAST
  'N'; #192 d1) leave the M1.3 gate. They and the other post-gate
  features are listed for completion before Phase 1 closes
  (docs/m13-plan.md, "After the gate, before Phase 1 closes").
- Reference solver: CPLEX via James's GAMS licence for reference runs;
  HiGHS on both sides for open-source parity and CI; Gurobi trial
  possible later for benchmarks. Confirmed.
- Repo: esma-ie/TIMESjl (from 27 Oct 2026; the earlier esma-ie/TIMES.jl is
  archived, private). Licence GPL-3.0-or-later, same as TIMES_model; to go
  public before the MVP as an open experiment in AI-assisted translation.
  Olexandr Balyk and ETSAP members consulted. Confirmed.
- Veda .vd output: in Phase 1 (M1.6). Default unless changed.
- Performance target: model generation (preprocessing to solver
  hand-off) no worse than 5x GAMS, warm. Set for M1.7 on 18 Oct 2026;
  moved to Phase 2 by James on 17 Nov 2026 (docs/phase2-notes.md, P2-6).
  Phase 1 still times each stage against GAMS and logs it, and M1.7's
  baseline benchmarks record where TIMES.jl stands, with no target to
  meet. Correctness comes first; speed is Phase 2's job.
  James, 26 Nov 2026: MACRO with MSA and the mixed-integer and nonlinear
  features move after M1.7, with the other extensions; a Phase 2 speed
  lane (LP-identical changes only) runs alongside the rest of Phase 1
  (docs/decisions.md; CLAUDE.md, How to work). James, 28 Nov 2026: the
  lane's changes stay on the branch `phase2-speed` and join `main` after
  M1.7, so the Phase 1 release holds the source as translated; the tag
  `faithful-2026-11-27` marks `main` before any speed change.

## Status
Entries up to 22 Oct 2026 summarise the pre-publication work. Until 27 Oct
2026 the translation was also checked on models without an open licence;
those checks, their figures and their crafted cases are not published
(docs/test-models.md). The evidence on open models is in the entries from
27 Oct 2026 on and in docs/gams-julia-map.md.

- 18 Oct 2026: M1.0 gate PASS with the PyPI GAMS 54.6.0 demo system (HiGHS
  and demo CPLEX); U1-U4 settled (docs/discrepancies.md). Licensed-GAMS
  references for larger models still to be produced on James's machine.
- 18 Oct 2026: TIMES_Demo demo12 added to the suite. The harness hooks work on
  it under v4.9.7 (ppm and coef dumps written), but the model is 8,695 rows x
  9,669 columns with REDUCE off and 3,233 x 4,485 with REDUCE on, above the
  2,000-row demo limit, so its references need licensed GAMS.
  `scripts/run_references.ps1` runs the whole suite on Windows.
- 20 Oct 2026: M1.1 input switched from the coef dump to a pre-solve dump
  (harness run with SOLVE_NOW=NO). pp_qack.mod runs after eqmain and before
  the solve and changes sets the equations read (RTP_VNTBYR, PRC_CG, AFS);
  the pre-solve dump is the state the SOLVE statement generates from. It
  needs no solve, so it can be produced under the demo licence for every
  model.
- 20 Oct 2026: first whole-model parity: a model generated entirely by
  TIMES.jl from the pre-solve dump (EQ_ACTFLO, EQ_CAPACT, EQ_PTRANS,
  EQ_CUMFLO, EQ_COMBAL, the objective rows, bounds) is identical to the
  CONVERT export (layer 2), and the TIMES.jl HiGHS optimum equals the GAMS
  HiGHS and CPLEX objectives, each optimum feasible and optimal in the other
  model (layer 3). Next: a generation driver that refuses data for
  untranslated equation families; `scripts/m11_probe.jl` lists, per model,
  the families still missing and checks layers 2 and 3 where none are.
- 20-21 Oct 2026: the M1.1 equation families, one GAMS file per change:
  EQ_PEAK; EQ_IRE (bilateral trade) and the non-dynamic user constraints
  (EQE_UCT/UCRT/UCTS/UCRTS with VAR_UC YES, their bounds from bnd_ucw.mod);
  EQ(l)_CPT, EQ(l)_INSHR/OUTSHR and EQE_ACTEFF (VDA); EQ(l)_ACTBND; the
  dynamic user constraints (EQE_UCSU/UCRSU/UCRSUS/UCSUS, LHS direction,
  GROWTH attribute); EQ(l)_ASHAR (standard processes); EQE/EQL_CAFLAC and
  EQL_CAPFLO (VDA commodity availabilities, with the AFS removal of
  equ_ext.vda L79, `afs_solve`, used by EQ_CAPACT too; GAMS gives x/INF = 0,
  G17); EQE_UCRS (timeslice-level user constraints, UC_DS, with the
  eqmain.mod L224 map; UC_TIME cancels in two-sided constraints, D24);
  storage (EQ_STGTSS and EQ_STSBAL, EQ_STGAUX, EQ(l)_STGIN/STGOUT,
  cal_stgn.mod in EQ_COMBAL and EQ_PEAK, the EQ_CAPACT storage term, storage
  flow costs in EQ_OBJVAR, the storage terms of EQ(l)_CAFLAC and
  EQL_CAPFLO, bnd_stg.mod; D25-D30, G18-G20); carbon budgets (EQ_CUMNET/
  EQ_CUMPRD, the COM_CUM part of bnd_cum.mod, and the multi-period user
  constraints EQE_UC/EQE_UCR, equcwrap.mod L22/L24, %8 = 2: FPD-weighted
  period sums, UC_CUMFLO and UC_CUMCOM terms). Rows with no variable left,
  after combining terms, are not generated, as in GAMS (G22). Still refused:
  storage flexibility (%STSFLX%: EQ_STSLEV and the VAR_UDP/VAR_STS terms),
  inter-period storage (EQ_STGIPS, STK) and EQ(l)_ASHAR of storage
  processes. Families that only occur above the demo licence's size limit
  were checked on crafted cases at the time; on open models, demo12 reaches
  most of them and the rest wait for crafted cases on demo12 or TIMES-NZ
  (docs/gams-julia-map.md, "no open-model check yet").
- 21 Oct 2026: first licensed references, from James's machine (GAMS 52.1.0
  with CPLEX, harness 0.2.1, both variants). TIMES_Demo-demo12 passes layers
  2 and 3 (reduce_off: objective and cross-evaluation against CPLEX). The
  licence has no GAMS/HiGHS, so above the 2,000-row demo limit the GAMS
  HiGHS solve stops with return code 3 and summary.csv shows CHECK; for
  those models HiGHS parity is the TIMES.jl HiGHS optimum against GAMS
  CPLEX. The CPLEX optimum of a reference run can miss its own GAMS LP at a
  row by more than 1e-6 (known-differences K1).
- 21 Oct 2026: **M1.1 gate PASS** (James). Layers 2 and 3 pass (reduce_off)
  on every model of the M1.1 set at the time; on open models that is
  TIMES_Demo demo12. K1 approved for Phase 1, with tighter tolerances for
  Phase 2 (docs/phase2-notes.md, P2-1); timings in docs/timings.md. REDUCE
  YES (the as_run variants) stays with M1.3. M1.2 starts.
- 21 Oct 2026: M1.2 (0) and (1). `src/coef/state.jl`: computed GAMS sets and
  parameters replace the dump's (`gput!`, `gassign!`), and `layer1` checks
  them against a dump; `scripts/m12_probe.jl` runs the translated steps on
  each reference run's ppm dump against its coef dump. coefmain.mod L11 and
  coef_cpt.mod L13-63 (with pp_shapr.mod's base assignment). With OBLONG YES
  or OBJ MOD `%CTST%` is `**0` and coef_cpt.mod computes no COEF_CPT (G23);
  L19-21 need an OBLONG NO run (harness 0.2.3 model overrides). COEF_CPT at
  the PYR_S vintages of PRC_RESID processes is overwritten later by
  coef_ext.vda L19-23. Shaped availability (NCAP_AFM/AFX/AFSM/AFSX),
  VALIDATE and STAGES are refused.
- 21 Oct 2026: M1.2 (2): coef_nio.mod for models without capacity-related
  commodity flows (NCAP_ICOM, NCAP_OCOM, RCAP_OCAP, NCAP_COM and NCAP_CLED
  are refused, as cal_cap.mod is in M1.1). The dump reader now reads a zero
  scalar as absent: GDX writes `Scalar CNT / 0 /` (unlike any indexed zero),
  which read as EPS before.
- 21 Oct 2026: M1.2 (3): coef_ptr.mod L9-54, with the FLO_FUNC paths checked
  on a crafted state run through coef_ptr.mod by GAMS (docs/m12-plan.md,
  finding 3; that state has since been removed and is to be rebuilt on
  demo12). The reduced-flow conversion (L38-40, L42) is refused until REDUCE
  (M1.3). `OPTION` projection semantics confirmed (discrepancies G26-G28).
- 21 Oct 2026: M1.1 timings on one machine (James's workstation, Julia
  1.13.2 against GAMS 52.1.0; docs/timings.md): TIMES.jl generation timed
  against GAMS's equations and hand-over on demo12 (GAMS's figures, from a
  CPLEX run: `esma-ie/timesjl-unpublished`; #184 d6).
- 21 Oct 2026: M1.2 (4): coef_obj.mod with filparam.gms and fillcost.gms,
  with a crafted state replayed through coef_obj.mod by GAMS
  (scripts/gams_replay.jl). Refused: ANNCOST LEV, VALIDATE, elastic demand
  shapes, blending, investment costs outside RDCUR.
- 22 Oct 2026: M1.2 (5): coef_alt.lin (the coefmain.mod call), with four
  crafted switch settings replayed through GAMS. COEF_CPT is now computed
  (coef_alt.lin under OBLONG) for every reference run; NCAP_CPX-shaped
  records wait for coef_shp.mod. G33.
- 27 Oct 2026: the DemoS models leave the suite, the harness and the tests
  (no licence stated by IEA-ETSAP, KanORS-EMR or E4SMA; James). Rule from now
  on: open-licence models only, TIM as a named local-only exception, and no
  learning from closed models (docs/test-models.md). On open models, the
  evidence that stands is TIMES_Demo demo12 passing layers 2 and 3 (licensed
  run, 21 Oct) and the coefficient files passing layer 1 on demo12. CI checks
  no equation family against GAMS until a demo12 fixture is added
  (test/fixtures/public_fixtures.toml).
- 27 Oct 2026: moved to a new private repository with a filtered history:
  the fixtures, crafted cases and crafted states built on the removed models
  were taken out of every commit, with no release assets and no tags
  (published as esma-ie/TIMESjl on 30 Oct 2026 with a fresh history: one
  first commit). Primary test models from here on: TIMES_Demo
  demo12 (CC BY 4.0, CI fixtures), TIM (named exception, James's machine
  only) and OTUS9r (once it is published with an open licence). The M1.0 to
  M1.2 evidence earned on the removed models is to be re-earned on these
  models.
- 28 Oct 2026: M1.2 (4) re-earned on an open model. coef_obj.mod passes layer
  1 on TIMES_Demo demo12 (42 symbols, in CI through
  test/fixtures/public_fixtures.toml) and on a crafted state built on demo12
  and replayed through coef_obj.mod by GAMS (coefobj_unit_gams regenerated;
  scripts/check_replay.jl validates the replay by reproducing demo12's own
  coef dump). The earlier crafted state went with the removed fixtures.
- 28 Oct 2026: M1.2 (5) re-earned on an open model: coef_alt.lin passes layer
  1 on TIMES_Demo demo12 (17 symbols, COEF_CPT included, in CI) and on its
  four crafted switch settings rebuilt on demo12 (coefalt_unit_gams
  regenerated).
- 28 Oct 2026: M1.2 (6): coef_shp.mod L10-37, L43-74 passes layer 1 on
  TIMES_Demo demo12 (no shaping data there: OPYEAR, Z and the cleared work
  symbols) and on two crafted demo12 states (FLO_FUNCX and NCAP_CPX shapes)
  replayed through coef_shp.mod by GAMS. Refused with coef_nio's
  capacity-related commodity flows: L39-42, L77-94, L96. G34.
- 28 Oct 2026: M1.2 (7): coef_ext.vda L12-83, the last file of the
  coefficient stage, passes layer 1 on TIMES_Demo demo12 and on two crafted
  demo12 states replayed through coef_ext.vda by GAMS (eqlducs.vda and
  eqashar.vda included). The whole stage now matches demo12's coef dump on
  126 symbols with nothing excluded (CI). Refused: WAVER (translated
  since, M1.5 change 13), the ETL/CLI/ABS/MACRO extensions (ABS and CLI translated since, M1.7 changes 7 and 8), reduced flows, unit-commitment preprocessing, FLO_ASHAR,
  COM_CSTBAL. G35. The M1.2 gate waits on James: TIM locally and the stage
  timing against GAMS.
- 29 Oct 2026: the TIM figures of 20-21 Oct (row and column counts, timings,
  objectives, record counts, which features it uses) are removed from the
  repository: they came from a TIM source that is no longer used (the
  archived esma-cgep organisation, CLAUDE.md), and TIM material is never
  committed. TIM's new export (esma-ie fork, 28 Oct) is checked on James's
  machine only. The large-model timings and memory figures are to be measured
  again on an open model (TIMES-NZ, OTUS9r or JRC-EU-TIMES).
- 30 Oct 2026: references for TIMES-NZ 3.0.8 (steady-v308, shift-v308) and
  OTUS9r (reference, tax1_wo_mou) on James's workstation (GAMS 52.1.0 +
  CPLEX). Every coefficient file passes layer 1 on all five reference runs
  of the public suite models (demo12, TIMES-NZ x2, OTUS9r x2): 35 checks,
  29.6 M records at 1e-9, no mismatch (docs/dashboard/suite-public.json).
  Layer 2 is refused on TIMES-NZ (EQ(l)_FLOMRK, EQ_SLSIFT) and OTUS9r
  (EQ(l)_UCRTP, EQN_UCRTC). The repository is published as esma-ie/TIMESjl
  with a fresh history, and OTUS9r as esma-ie/OTUS9r (the EPA original at tag
  epaus9rt-v20.4, the DD export in dd/); the suite pins OTUS9r by commit.
  The suite gets two tiers: core (one baseline case per model, the default
  batch) and milestone (policy and secondary scenarios, very large models);
  OTUS9r-tax1_wo_mou is paused in the milestone tier.
- 30 Oct 2026, evening: OTCGEN (from the US EPA's Generative COMET v0.0.0) and
  OTNYC (from COMET-NYC v16.0.1) are published as esma-ie/OTCGEN and
  esma-ie/OTNYC in the same way as OTUS9r, and join the core tier with one
  reference case each (OTCGEN-gc_ref, OTNYC-s1_nyc_ref), pinned by commit.
  Both preprocess under v4.9.7 (GAMS 54.6.1, no solve); references to follow
  on James's workstation.
- 30 Oct 2026: GAMS 54 is the reference GAMS for every run (James).
  run_references.ps1 0.1.17 stops on another major version and -Resume
  redoes runs made with one. On 30 Oct the core references of demo12,
  TIMES-NZ-steady-v308, OTUS9r-reference (reduce_off) and TIM were already
  GAMS 54.6.1; TIMES-NZ-shift-v308, OTUS9r-reference as_run and
  OTUS9r-tax1_wo_mou were GAMS 52.1.0, to be rerun.
- 31 Oct 2026: M1.3 change 0 (docs/m13-plan.md), alongside the M1.2
  close-out (James): harness 0.3.0 dumps four M1.3 checkpoints in the
  pre-solve run (`input/` before maindrv.mod, `init/` at init_ext, `prep/` at
  prep_ext, `prelv/` at pp_prelv), so preprocessing splits into four segments
  each checked from GAMS's own state; `--only presolve` adds them to existing
  references, under the demo licence too. demo12 checkpoint fixtures in CI;
  `scripts/m13_inventory.jl` and `scripts/m13_probe.jl`.
- 31 Oct 2026: M1.2 (3) re-earned on an open model: the FLO_FUNC and FLO_SUM
  paths of coef_ptr.mod pass layer 1 on two crafted demo12 states run
  through coef_ptr.mod by GAMS 54.6.1 (test/unit/coef_ptr_case.jl, CI), the
  check that went with the removed models on 27 Oct.
- 31 Oct 2026: references of the core tier and TIMES-NZ shift on GAMS 54.6.1
  (the weekend batch: every run PASSes the M1.0 gate, reduce_off and
  as_run). Every coefficient file passes layer 1 on all six public runs,
  with no mismatch; OTCGEN and OTNYC, after the YK1 fix (coef_alt.lin L32),
  also cover the OBLONG NO path of coef_cpt.mod (L19-21, G23)
  (docs/dashboard/suite-public-weekend.json). The coefficient stage is timed
  against GAMS on James's workstation (docs/timings.md; the ratios, to
  CPLEX runs, in `esma-ie/timesjl-unpublished`), a Phase 2 matter.
- 31 Oct 2026: **M1.2 gate PASS** (James). Every translated coefficient file
  passes layer 1 at 1e-9 on demo12 with nothing excluded and on the crafted
  states (CI), on every public reference run of the core tier and on
  TIMES-NZ shift; TIM was checked locally (its results stay on James's
  machine); the stage is timed against GAMS. Paths still refused are listed
  in docs/m12-plan.md. OTUS9r-tax1_wo_mou (paused) and JRC-EU-TIMES-cli_ll
  were not run for the gate: James defers both to later Phase 1 milestones.
  M1.3 starts.
- 31 Oct 2026: M1.3 (1): the init segment (maindrv.mod L55: init_ext.dsc,
  init_ext.vda with equcrtp.vda INIT_EXT) matches GAMS on every set and
  parameter at the init checkpoint on the five core models, reduce_off and
  as_run, and on demo12 in CI; TIM-bau checked locally. Discrete-capacity
  data is refused, and the paths no core model reaches wait for crafted
  demo12 states (change 1b). prepparm.gms moves to change 6. New GAMS
  semantics: G36 (a GDX file holds only the labels its records use).
- 1 Nov 2026: M1.3 (1b): the init_ext.vda paths no core model reaches
  (updatable OFF-ranges, peaking and storage flags, partial loads, the
  FLO_COST clean-up, VDA_CEH, FLO_EFF, IRE_FLOSUM, COM_AGG, SHELL ANSWER,
  WAVER, UC_ACTBET) pass layer 1 on two crafted demo12 states run through
  init_ext.vda by GAMS 54.6.1 (CI). Discrete-capacity data stays refused.
- 1 Nov 2026: M1.3 (2): ppmain.mod L1-137 (trade, process and commodity
  sets, primary groups, storage defaults, the NCAP_PASTI spread) matches
  GAMS at the prep checkpoint on the symbols it settles (27) on the five
  core models, reduce_off and as_run, and on demo12 in CI; TIM-bau checked
  locally. Four crafted demo12 states run through L1-137 by GAMS 54.6.1
  cover storage, guessed primary groups and NCAP_PASTY (CI). PASTYEAR is
  checked from change 3. The QA log (L35, pp_qaput) is an open item. New
  GAMS semantics: G37.
- 1 Nov 2026: M1.3 (3): ppmain.mod L138-191 with filparam.gms for G_OFFTHD
  (B/E/D/M, the alternative objective's periods, LEAD/LAGT, IPD/FPD, MINYR,
  PASTMILE, EOHYEARS, PERIODYR) matches GAMS at the prep checkpoint on the
  symbols it settles (20, PASTYEAR included) on the five core models,
  reduce_off and as_run, and on demo12 in CI; TIM-bau checked locally.
  Eight crafted demo12 states run through L1-191 by GAMS 54.6.1 cover the
  reset first and last periods and every G_OFFTHD option (CI). New GAMS
  semantics: G38.
- 1 Nov 2026: M1.3 (4): timslice.mod with pp_off.mod (timeslice levels and
  tree, year fractions, TS_OFF and dynamic timeslices, storage cycles and
  lags, the unit-commitment hour maps) matches GAMS at the prep checkpoint on
  the 24 symbols it writes on the five core models, reduce_off and as_run,
  and on demo12 in CI; TIM-bau checked locally. Six crafted demo12 states run
  through ppmain.mod L1-196 by GAMS 54.6.1 cover normalisation, zero
  fractions, TS_CYCLE, TS_OFF with and without DYNTS and unit commitment
  (CI). pp_off.mod is a function change 5 reuses. New GAMS semantics: G39.
- 2 Nov 2026: M1.3 (5): ppmain.mod L199-247 (past investments moved off the
  milestones, NCAP_START as PRC_NOFF, delayed processes, RTP_OFF, RTP, RVP)
  matches GAMS at the prep checkpoint on the symbols it settles on the five
  core models, reduce_off and as_run, and on demo12 in CI; TIM-bau checked
  locally. Three crafted demo12 states run through ppmain.mod L1-247 by GAMS
  54.6.1 cover INT_DEFAULT('PASTI'), user PRC_NOFF ranges through pp_off.mod,
  NCAP_START outside the year range or not an integer, and G_OFFTHD
  thresholds (CI). No new GAMS semantics. Next: preppm.mod (change 6).
- 2 Nov 2026: M1.3 (6a): preppm.mod L1-212 (the interpolation of user data,
  with prepparm.gms, fillparm.gms, filparam.gms, fillvint.gms and
  prepret.dsc PREP) matches GAMS at the prep checkpoint on the 109 symbols it
  settles on the five core models, reduce_off and as_run, and on demo12 in
  CI; TIM-bau checked locally. Four crafted demo12 states run through
  ppmain.mod L1-247 and preppm.mod L1-212 by GAMS 54.6.1 cover every
  interpolation option, exponential growth, write caches, the special-case
  merges, retirements and refits, and G_NOINTERP, on 125 symbols with the
  macros' scratch (CI). Currency conversion (curex.gms) is refused. New GAMS
  semantics: G40, G41. Next: prep_ext.vda (change 6b), which ends the
  init -> prep segment.
- 3 Nov 2026: M1.3 (6b): preppm.mod L213-217 (prep_ext.vda with equcrtp.vda
  PREP_EXT) completes the init -> prep segment. From GAMS's init dump, the
  translated steps reproduce the prep dump on every set and parameter (821
  or 822; the QA-log scalars PUTOUT, PUTGRP and ERRLEV left out) on the five
  core models, reduce_off and as_run, and on demo12 in CI. Three crafted
  demo12 states run by GAMS 54.6.1 cover the PRC_RESID options, the
  commodity-specific availabilities, ACT_FLO, the unit-commitment
  parameters, FLO_ASHAR, cost-neutral ILEDs and the dynamic process bounds,
  159 symbols each (CI). New GAMS semantics: G42. Next: change 7
  (preppm.mod L218-253 with preshape.gms, ppmain.mod L249-460), the start of
  the prep -> prelv segment.
- 3 Nov 2026: M1.3 (7a): preppm.mod L218-252 (preshape.gms) and ppmain.mod
  L249-328 (the horizon, the commodity groups and RC, the primary and shadow
  primary groups) match GAMS at the prelv checkpoint on the 39 symbols they
  settle on the five core models, reduce_off and as_run, and on demo12 in
  CI. Two crafted demo12 states run by GAMS 54.6.1 cover every preshape.gms
  option, the commodity-group integrity check, trade and material shadow
  groups and the capacity-related flows, 192 symbols each (CI). New GAMS
  semantics: G43. Next: change 7b (ppmain.mod L329-460, the timeslice
  levels).
- 3 Nov 2026: M1.3 (7b): ppmain.mod L329-460 (the commodity and process
  timeslice levels, peaking, storage, RPCS_VAR) matches GAMS at the prelv
  checkpoint on the 24 symbols it settles on the five core models,
  reduce_off and as_run, and on demo12 in CI. Two crafted demo12 states run
  by GAMS 54.6.1 cover levels a region lacks, user COM_TS and PRC_TS,
  COM_OFF, peak timeslices at other levels and night storage, 217 symbols
  each (CI). New GAMS semantics: G44. Next: change 8 (ppmain.mod L462-614,
  pp_prelv.vda), which ends the prep -> prelv segment.
- 3 Nov 2026: M1.3 (8a): ppmain.mod L461-611 (lifetimes, refits, capacity
  transfer, capacity bounds, activity and flow availability, PG activity
  flows) matches GAMS at the prelv checkpoint on the 30 symbols it settles
  on the five core models, reduce_off and as_run, and on demo12 in CI. Three
  crafted demo12 states run by GAMS 54.6.1 cover short lifetimes, lead-time
  rounding, refits, every capacity-bound path, PRC_AOFF, PRC_FOFF, OBJ LIN,
  %VALIDATE% and PRC_SIMV, 233 symbols each (CI). No new GAMS semantics.
  Next: change 8b (pp_prelv.vda), which ends the prep -> prelv segment.
- 3 Nov 2026: M1.3 (8b): pp_prelv.vda (with pp_lvlfc.mod for FLO_FR)
  completes the prep -> prelv segment. From GAMS's prep dump, the
  translated steps reproduce the prelv dump on every set and parameter (821;
  the QA-log scalars left out) on the five core models, reduce_off and
  as_run, and on demo12 in CI. Two crafted demo12 states run by GAMS 54.6.1
  cover FLO_FR levelling, the 'N' defaults, IRE_BND, storage shares,
  %SHELL% ANSWER and the VDA_FLOP groups, 246 symbols each (CI). TS_OFF data
  (dynslite.vda) is refused. New GAMS semantics: G45. Next: change 9
  (ppmain.mod L616-682), the start of the prelv -> ppm segment.
- 4 Nov 2026: M1.3 (9): ppmain.mod L616-682 (pp_qafs.mod, SHAPE/MULTI with
  filshape.gms and filparam.gms, the defaults, the capacity-only flows)
  starts the prelv -> ppm segment. The probe compares it at ppm on what
  nothing later changes (PASS, five core models, both variants; demo12 in
  CI). The new replay check (scripts/m13_replay.jl) runs ppmain.mod
  L616-682 in GAMS from the core models' prelv dumps and compares all 34
  symbols at L682. Three crafted demo12 states cover what the core models
  do not reach, 34 symbols each (CI). New GAMS semantics: G46, G47. Next:
  change 10 (ppmain.mod L683-799), the commodity and availability
  attributes by timeslice.
- 4 Nov 2026: M1.3 (10): ppmain.mod L683-797 (pp_lvlfc.mod for the
  commodity attributes, COM_FR, RS_FR and RTCS_FR, the elastic demand
  steps, pp_lvlbr.mod for NCAP_AF, pp_lvlpk.mod) as the probe step
  ppmain_tsattr. Compared at ppm on the 15-18 symbols nothing later
  changes (PASS, five core models, both variants; demo12 in CI); the
  replay check now runs ppmain.mod L616-797 and compares all 65 symbols at
  L797 (PASS, five core models, both variants). Three crafted demo12
  states cover the paths the core models do not reach, 65 symbols each
  (CI). TIMES-Micro (L749) and %DYNTS% with TS_OFF data (L742) refused.
  New GAMS semantics: G48. Next: change 11 (ppmain.mod L800-845), the flow
  attributes, FLO_SHAR and FLO_MARK.
- 4 Nov 2026: M1.3 (11a): ppmain.mod L800-821 (pp_lvlfc.mod for the flow
  attributes, the FLO_PKCOI default, pp_chp.mod) as the probe step
  ppmain_flo; change 11 is split into 11a and 11b. Compared at ppm on the
  13-14 symbols nothing later changes (PASS, five core models, both
  variants; demo12 in CI); the replay check now runs ppmain.mod L616-821
  and compares 82 symbols at L821 (PASS, five core models, both variants).
  Three crafted demo12 states cover what the core models do not reach (CI).
  Next: change 11b (ppmain.mod L823-845), FLO_FUNC, FLO_SUM, FLO_SHAR and
  FLO_MARK.
- 5 Nov 2026: M1.3 (11b): ppmain.mod L823-843 (pp_lvlff.mod, pp_lvlfs.mod,
  the PRC_ACTFLO sums, pp_lvlbr.mod for FLO_SHAR, eqflomrk.mod) as the probe
  step ppmain_flofs. Compared at ppm on the 8-10 symbols nothing later
  changes (PASS, five core models, both variants; demo12 in CI); the replay
  check now runs ppmain.mod L616-843 and compares 101 symbols at L843
  (PASS, five core models, both variants). Two crafted demo12 states cover
  what the core models do not reach (CI). New GAMS semantics: G49. Next:
  change 12 (ppmain.mod L846-935), trade and marketplaces.
- 5 Nov 2026: M1.3 (12): ppmain.mod L846-933 (the trade attributes
  levelled, pp_lvlif.mod, the marketplaces) as the probe step ppmain_ire.
  Compared at ppm on the 11 symbols nothing later changes (PASS, five core
  models, both variants; demo12 in CI); the replay check now runs ppmain.mod
  L616-933 and compares 112 symbols at L933 (PASS, five core models, both
  variants). Two crafted demo12 states cover the marketplace and
  distribution paths (CI). Next: change 13 (ppmain.mod L936-1056), in two
  parts like 11.
- 5 Nov 2026: M1.3 (13a): ppmain.mod L936-1001 (the commodity subsets and
  COM_LIM defaults, the trade conversions, pp_lvlbd.mod, FLO_BND and ACT_BND
  from FLO_BDLVL) as the probe step ppmain_bnd. Compared at ppm on the
  16-17 symbols nothing later changes (PASS, five core models, both
  variants; demo12 in CI); the replay check now runs ppmain.mod L616-1001
  and compares 126 symbols at L1001 (PASS, five core models, both
  variants). One crafted demo12 state covers the bound aggregation (CI).
  Next: change 13b (ppmain.mod L1003-1056), the cumulative bounds and the
  RHS commodities.
- 5 Nov 2026: M1.3 (13b): ppmain.mod L1003-1056 (the cumulative bounds,
  the RHS commodities) as the probe step ppmain_cum. Compared at ppm on the
  15 symbols nothing later changes (PASS, five core models, both variants;
  demo12 in CI); the replay check now runs ppmain.mod L616-1056 and compares
  140 symbols at L1056 (PASS, five core models, both variants). Two crafted
  demo12 states cover the rest (CI). Next: change 14 (ppmain.mod
  L1058-1101), storage.
- 5 Nov 2026: M1.3 (14): ppmain.mod L1058-1099 (the storage processes) as
  the probe step ppmain_stg. Compared at ppm on the 12-13 symbols nothing
  later changes (PASS, five core models, both variants; demo12 in CI); the
  replay check now runs ppmain.mod L616-1099 and compares 151 symbols at
  L1099 (PASS, five core models, both variants). A crafted demo12 state
  covers a flexible stockpile storage (CI). Next: change 15 (ppmain.mod
  L1101-1226), user constraints, in two parts.
- 5 Nov 2026: M1.3 (15a): ppmain.mod L1101-1179 with prepxtra.mod UCINT
  (the user-constraint defaults) as the probe step ppmain_uc. Compared at
  ppm on the 13-15 symbols nothing later changes (PASS, five core models,
  both variants; demo12 in CI); the replay check now runs ppmain.mod
  L616-1179 and compares 172 symbols at L1179 (PASS, five core models, both
  variants). A crafted demo12 state covers the paths the core models do not
  reach (CI). Next: change 15b (ppmain.mod L1181-1226, pp_lvlus.mod).
- 5 Nov 2026: M1.3 (15b): ppmain.mod L1181-1226 with pp_lvlus.mod (the UC
  group maps, the UC attributes levelled to the process and commodity
  timeslices, RCS_COMBAL/RCS_COMPRD) as the probe step ppmain_ucmap.
  Compared at ppm on the 10-17 symbols nothing later changes (PASS, five
  core models, both variants; demo12 in CI); the replay check now runs
  ppmain.mod L616-1226 and compares 185 symbols at L1226 (PASS, five core
  models, both variants). A crafted demo12 state covers the levelling paths
  (CI). Next: change 16 (ppmain.mod L1228-1336), blending.
- 5 Nov 2026: M1.3 (16): ppmain.mod L1228-1333 (the blending block) as the
  probe step ppmain_blend. Blending data (BL_TYPE, OPR) is refused; no
  suite model has any, and without it only the REFUNIT default acts.
  Compared at ppm on the 13 symbols the block writes (PASS, five core
  models, both variants; demo12 in CI); the replay check now runs
  ppmain.mod L616-1333 and compares 198 symbols at L1333 (PASS, five core
  models, both variants). Next: change 17 (pp_reduce.red, dynslite.vda,
  ppmain.mod L1336-1357; cal_red.red).
- 5 Nov 2026: M1.3 (17a): ppmain.mod L1336-1357 with pp_reduce.red (the
  reduction of model size, RTPCS_VARF, RTP_VINTYR) as the probe step
  ppmain_reduce. Compared at ppm on the 18 symbols nothing later changes
  (PASS, five core models, %REDUCE% NO and YES; demo12 in CI); the replay
  check now runs ppmain.mod L616-1350 and compares 216 symbols at L1350
  (PASS, five core models, both variants). Two crafted demo12 states cover
  %REDUCE% YES and unset (CI). Next: change 17b (cal_red.red, layer 2) and
  change 18 (ppm_ext).
- 5 Nov 2026: M1.3 (18a): ppm_ext.dsc and ppm_ext.vda L11-58 with
  pp_actef.vda (the ACT_EFF preparation) as the probe step ppm_ext_actef.
  Compared at ppm on the 20 symbols nothing later changes (PASS, five core
  models, both variants; demo12 in CI); the replay check now runs
  ppmain.mod L616-1357 and ppm_ext.vda L11-58 and compares 229 symbols at
  L58 (PASS, five core models, both variants). Two crafted demo12 states
  cover ACT_EFF below the process level, on primary-group commodities and
  EPS, ramping, partial loads and NORTS (CI). Next: change 18b (ppm_ext.vda
  L59-169, the segment's all-symbols check), then 17b (cal_red.red).
- 5 Nov 2026: M1.3 (18b): ppm_ext.vda L59-169 with equcrtp.vda PPM_EXT as
  the probe step ppm_ext, the end of the prelv -> ppm segment, compared on
  every set and parameter at ppm (PASS, five core models, both variants;
  demo12 in CI). All four preprocessing segments now match GAMS from their
  own start. Five crafted demo12 states against GAMS to the end of
  ppm_ext.vda (CI). Next: change 17b (cal_red.red, layer 2), then the M1.3
  gate (the chain from the input dump, CI on demo12, timings).
- 5 Nov 2026: M1.3 (17b): cal_red.red, cal_fflo.mod L35-50 and
  bnd_flo.mod L34-39, the model under %REDUCE% YES. demo12 as_run PASS on
  layers 2 and 3 (now in CI as `demo12_red`); the other core models wait for
  M1.1's untranslated equation families in both variants. Next: the M1.3
  gate.
- 5 Nov 2026: M1.3 gate checks (docs/m13-plan.md, "Gate checks"): the
  chain from the input dump PASS at every checkpoint on the five core
  models, both variants (`scripts/m13_gate.jl`); in CI the demo12 chain
  through the coefficients (`test/unit/test_m13_chain.jl`) and the model
  with REDUCE off and on; preprocessing timed against GAMS
  (`scripts/m13_timing.jl`, docs/timings.md; the ratios in
  `esma-ie/timesjl-unpublished`).
  Outstanding for the gate: TIM-bau on James's machine, and the merge of
  #44-#47.
- 5 Nov 2026: M1.3 (17c): the two REDUCE paths demo12 does not reach (an
  emission whose source flow is the activity flow, cal_red.red L37-38;
  FLO_BND on that flow, bnd_flo.mod L37-39), on a crafted case,
  TIMES_Demo-demo12_red17b (demo12 + red17b.dd; `reference/crafted.toml`,
  a crafted-case suite next to the model suite). Layers 2 and 3 PASS on
  both variants (GAMS 54.6.1, CPLEX and HiGHS), the M1.3 chain PASS; two
  CI fixtures. It also found and fixed an undefined variable in the
  EQ(l)_FLOBND completeness check (M1.1 code, first reached by FLO_BND
  data).
- 5 Nov 2026: the equation families M1.1 left untranslated become M1.3
  changes 19-25 (James), with demo12 variants for advanced features
  (docs/m13-plan.md). M1.3 (19): eqstgips.mod, EQ_STGIPS. OTNYC passes
  layers 2 and 3 on both variants, the first large core model to do so;
  EQ_STGIPS rows match on OTCGEN.
- 5 Nov 2026: M1.3 (19b): eqstgaux.mod L25-32, the inter-period storage
  terms of EQ_STGAUX (rows match on OTCGEN), and the crafted case
  TIMES_Demo-demo12_ips that brings inter-period storage into CI (layers
  2-3 and the M1.3 chain PASS on both variants).
- 5 Nov 2026: demo12 variants for advanced features (docs/demo12-variants.md;
  James approved the list and the release order). Variant 2, dispatching and
  unit commitment (TIMES_Demo-demo12_uc): GAMS generates all 14 families;
  TIMES.jl's preprocessing passes from the input dump, and model generation
  refuses the untranslated families. New CI check for variants
  (test/unit/test_variants.jl): preprocessing input -> ppm, and the exact
  list of refused families.
- 5 Nov 2026: demo12 variant 5, retrofits and lifetime extensions
  (TIMES_Demo-demo12_refit). It found a silent gap: the early-retirement
  checks looked for VNRET, a $MACRO never in a dump, so a model with
  retirements was built without its retirement rows; now keyed on RP_RTF.
  OTUS9r uses early retirement and refits, so M1.3 gains change 20b
  (prepret.dsc equations).
- 6 Nov 2026: M1.3 (20): equcrtp.vda L73-121, the dynamic process and
  commodity bounds (EQN_UCRTP, EQE_UCRTP, EQN_UCRTC). Rows match GAMS on
  OTUS9r (15,962, both variants); the crafted case TIMES_Demo-demo12_ucrt
  reaches the other branches and passes layers 2-3 and the M1.3 chain.
  OTUS9r's whole model now needs only change 20b.
- 6 Nov 2026: M1.3 (20b-1): prepret.dsc L89-117, the retirement and refit
  rows (EQ_CUMRET, EQL_SCAP, EQL_REFIT) match GAMS on demo12_refit and
  OTUS9r. Change 20b is done in four parts (equations, the -VAR_SCAP
  capacity terms, the bounds, the objective); the family stays refused
  until the last.
- 6 Nov 2026: M1.3 (20b-2): prepret.dsc L87-88, the -VAR_SCAP terms of
  early retirement in the capacity equations (EQ_CPT, EQ_CAPACT, EQ_PEAK,
  EQ_CAFLAC, EQL_CAPFLO); rows match GAMS on OTUS9r, demo12_refit and the
  new crafted case demo12_refit_afc. Discrepancy D1 withdrawn (the
  documentation's VAR_SCAP term is in GAMS after all); new GAMS semantics
  note G48.
- 6 Nov 2026: M1.3 (20b-3): prepret.dsc L66-80, the VAR_RCAP and VAR_SCAP
  bounds; every retirement column's bounds match GAMS on OTUS9r,
  demo12_refit and demo12_refit_afc (now with RCAP_BND LO, FX and a
  negative 'N' option).
- 6 Nov 2026: M1.3 (20b-4): prepret.dsc L134-162, the objective terms of
  early retirement; `generate!` now builds models with early retirement.
  demo12_refit and demo12_refit_afc pass layers 2-3 (CI fixtures, whole
  model). OTUS9r's whole model is generated for the first time and passes
  layer 2 on both variants (2,174,010 rows reduce_off).
- 8 Nov 2026: M1.3 (26): curex.gms, currency conversion (preppm.mod
  L27-28), moved ahead of changes 21-25b (James). A crafted demo12 state
  checked against GAMS's own run of curex.gms, and the crafted case
  TIMES_Demo-demo12_curex: the M1.3 chain and the whole model (layers 1-3)
  PASS on both variants; CI fixtures. New GAMS semantics: G51.
- 8 Nov 2026: pp_off.mod's scratch (FIL, STARTOFF, ENDOFF) is kept as GAMS
  leaves it, so a model with OFF ranges passes the all-symbols checks at
  the checkpoints; the crafted OFF-range states compare it.
- 8 Nov 2026: M1.3 (21): equserco.mod L80-106 and uc_pasti.mod, dynamic
  user constraints in the RHS direction, with the UC_DYNT attributes (N,
  CUMSUM, CUM+, SYNC). OTCGEN's whole model is generated for the first time
  and passes layers 2-3 on both variants; every TIMES-NZ user-constraint
  row matches CONVERT; crafted case TIMES_Demo-demo12_ucdyn (CI fixtures)
  passes the M1.3 chain and layers 1-3.
- 8 Nov 2026: M1.3 (22): the user-constraint attribute factors of uc_*.mod
  (PERDISC, PERIOD, NEWFLO, EFF, CAPACT, BUILDUP, COST, DELIV, TAX, SUB);
  ANNUL and ONLINE stay refused. Crafted case TIMES_Demo-demo12_ucattr (CI
  fixtures) passes the M1.3 chain and layers 1-3; the core models' UC rows
  are unchanged.
- 8 Nov 2026: M1.3 (23): eqflomrk.mod L56-105, EQ(l)_FLOMRK. Every TIMES-NZ
  market-share row matches CONVERT; crafted case TIMES_Demo-demo12_flomrk
  (CI fixtures) reaches the exchange and storage branches and all three
  bound types.
- 8 Nov 2026: M1.3 (24): eqactups.vda L127-158, EQ_SLSIFT (load shifting),
  with demo12 variant 1 (crafted cases demo12_ls and demo12_lst, CI
  fixtures, layers 1-3). TIMES-NZ is generated whole for the first time:
  layer 2 PASS on steady reduce_off.
- 8 Nov 2026: M1.3 (25-1): the start of the coef -> pre-solve step, in four
  parts: prepret.dsc DECL and EQOBJ data, eqobj.mod L14-39 and
  eqobjinv.mod L18-274 (with coef_alt.lin INV). The probe gains a coef ->
  presolve segment; every core model and the demo12 cases pass; new crafted
  case TIMES_Demo-demo12_objinv (case 2b, decommissioning; CI fixtures).
- 9 Nov 2026: M1.3 (25-2): eqobjfix.mod (with coef_alt.lin FIX) and
  eqobsalv.mod data statements. New GAMS semantics: G52 (`OPTION <` and
  `<=` match repeated domains from opposite ends).
- 9 Nov 2026: M1.3 (25-3): eqmain.mod's and equ_ext.vda's own data
  statements (AFS, SUPERYR, RVPT, RTP_OFF, the user-constraint maps,
  RP_UPR). Only bndmain.mod, pp_qack.mod, pp_clean.mod and scratch remain
  for 25-4.
- 9 Nov 2026: M1.3 (25-4): bndmain.mod, pp_qack.mod (data) and pp_clean.mod,
  with the step's scratch. From GAMS's coef dump every set and parameter of
  the pre-solve dump matches on the core models and twelve demo12 cases;
  the CI chain runs end to end on demo12 (input dump to the model, layers
  1-3). Change 25 is complete; 25b (the QA log) is next.
- 9 Nov 2026: M1.3 (25-5): the coefficient stage leaves filparam.gms's,
  fillcost.gms's and coef_ext.vda L23's scratch scalars as GAMS does, so
  the CI chain checks every symbol at coef and presolve, and
  scripts/m13_gate.jl chains on from ppm to presolve (reduce_off; the
  as_run variants stop at the coefficient stage's reduced flows).
- 9 Nov 2026: M1.3 (25b-1): the QA log (`src/prep/qalog.jl`, GAMS's PUT
  rules G53, the compile-warnings line G54) and every pp_qaput call of
  preprocessing. The harness keeps QA_CHECK.LOG (0.3.2); the gate and the
  CI chain compare the log at ppm and the QA scalars at every checkpoint.
- 9 Nov 2026: M1.3 (25b-2): pp_qack.mod's checks, extended ones included,
  'ALL QUALITY CHECKS PASSED' and the ERRLEV abort. The whole QA log is
  compared at presolve (gate, CI chain).
- 9 Nov 2026: M1.3 (25b-3): crafted cases demo12_qa (QA warnings) and
  demo12_qa99 (a FATAL error and the abort), from their input dumps in CI.
  Change 25b is complete.
- 9 Nov 2026: M1.3 (27a): powerflo.vda PREP and main block, phase-angle
  grids; crafted case demo12_pf (CI variant fixture). PTDF and node
  allocation data stay refused (27a-2).
- 9 Nov 2026: M1.3 (27b): powerflo.vda DECL and EQ_GR_POWFLO, phase-angle
  grids; demo12_pf passes layers 2-3 in both variants (CI public fixture).
- 9 Nov 2026: M1.3 (25c): the reduced flows of the coefficient stage
  (coef_ptr.mod L38-42, coef_ext.vda L62-75), approved by James (#81). The
  gate chains every core run and the demo12 cases, both variants, from the
  input dump to presolve on every symbol.
- 9 Nov 2026: M1.4 starts (James), alongside the end of M1.3, as CLAUDE.md
  allows; its gate waits for the M1.3 gate. Plan: docs/m14-plan.md (five
  changes, each checked against the `input/` dumps).
- 9 Nov 2026: M1.4 (1): the DD and run-file parser (`src/dd/ddparse.jl`):
  the GAMS syntax of the open suite's DD files, scalar parameters, and
  GAMS's label list; anything else stops with its file and line. Every DD
  and run file of the five open models parses (OTUS9r: 49 MB, 1.15 million
  records, 2.5 s).
- 9 Nov 2026: M1.4 (2-4, 2b): GAMS's compile phase without GAMS
  (`src/dd/compile.jl`). The whole TIMES program compiles from the run file
  and the DD files: on every open suite model, both variants, the files
  included equal GAMS's listing, and every set, parameter and label of the
  input dump is identical (`scripts/m14_probe.jl`). New GAMS rules G55-G58.
- 10 Nov 2026: M1.4 (2c): the TIMES v4.9.7 source is a pinned download
  (`Artifacts.toml`, `times_source()`), and so is TIMES_Demo. CI now compiles
  demo12 from its own DD files, with no GAMS, and checks it against the input
  dump. A CI check found the rule for which variables and equations GAMS writes
  (G57) was incomplete; it is corrected, with a GAMS experiment.
- 10 Nov 2026: M1.4 (5): from DD files to the solved model with no GAMS
  state. `write_dump` writes the compile as an input dump;
  `scripts/m13_gate.jl --from-dd` runs the chain on TIMES.jl's state alone,
  then the matrix against GAMS's CONVERT export and, with `--solve`, the HiGHS
  objective against GAMS/CPLEX's. CI does it on demo12.
- 10 Nov 2026: M1.3 (27a-2): powerflo.vda's allocation of generation and
  sectoral demand to the grid nodes (L40-47, L109-162), which JRC-EU-TIMES
  needs. Crafted case demo12_pfa (demo12_pf with GR_GENLEV, GR_GENMAP,
  GR_GENFR, GR_ENDFR data): the M1.3 chain PASS to coef, both variants; the
  model waits for EQ_GR_GENALL and EQ_GR_DEMALL (27b-2).
- 10 Nov 2026: M1.4 (6): the DD folders of every suite and crafted model
  from `reference/suite.toml` and `reference/crafted.toml` (`--local` for TIM
  and JRC-EU-TIMES); CI compiles demo12 and 11 variants from their DD files;
  the licence level as a run option (K3); `scripts/run_dd.jl` runs any run
  file from its DD files to the HiGHS solve.
- 13 Nov 2026: M1.3 (27b-2): powerflo.vda's rows that use the node
  allocation, EQ_GR_GENALL and EQ_GR_DEMALL (L290-340), and the IREAUX terms
  of EQ_COMBAL and EQ_PEAK (L363-370 through cal_ire.mod L30). New crafted
  case demo12_pfd (a second grid node in REG1), since demo12 has one node per
  region and so no EQ_GR_DEMALL row. demo12_pfa and demo12_pfd pass layers
  2-3 in both variants and the M1.3 chain to presolve; demo12_pfd joins the
  public fixtures. The last translation change of the M1.3 plan (27c, the
  grid's reporting, comes with M1.6); the trade case of #68 and the gate
  follow.
- 13 Nov 2026: M1.3 change 23 follow-up (#68): crafted case demo12_mrkx,
  market shares of exchange processes that export, reaches the export term
  of EQ(l)_FLOMRK (eqflomrk.mod L83-88). Layers 2-3 PASS in both variants
  with no code change; a public fixture.
- 14 Nov 2026: M1.3 change 25-4 follow-up: bnd_cum.mod L12-20 and L27-38,
  the statements that change FLO_CUM, COM_CUM and RC_CUMCOM before the
  cumulative bounds are set, are applied once in `bnd_data!` and written
  back (FX, N with a MULTI row, negative and after-horizon records, the
  -INF default of L38); the refusal is lifted and `bnd_cum!` reads the
  bounds from the stored tables. New crafted case demo12_cumc: the step
  probe, the chain from the DD files and layers 2-3 PASS in both variants; a
  public fixture.
- 14 Nov 2026: M1.3 change 28: eqashar.vda L16-33 with pp_lvlfc.mod
  (`eqashar_prep!`: RPCG_ASHAR and the levelling of FLO_ASHAR, called by
  `coef_ext!`) and EQ(l)_ASHAR's exchange branch (L56-65) and storage terms
  (L51, L75-76). The refusals of FLO_ASHAR data and of ASHAR rows of
  exchange and storage processes are lifted. New crafted case demo12_ashar:
  the step probe, the chain from the DD files and layers 2-3 PASS in both
  variants; a public fixture.
- 14 Nov 2026: M1.3 change 29: coef_obj.mod L31-32, the control switch
  ANNCOST LEV (ACL, MINYR, RPT_OPT('OBJ','2')), no longer refused. New
  crafted cases demo12_lev (OBJ MOD: MINYR stays MIYR_V1) and demo12_levstd
  (OBJ AUTO: MINYR restored): the step probe, the chain from the DD files
  and layers 2-3 PASS in both variants of both; public fixtures.
- 14 Nov 2026: M1.4 (7): initmty.mod L442-444, the checks of the controls
  SPOINT, TIMESTEP and FIXBOH, run by the DD reader (`INIT_EXEC`): a run file
  of a restart or stepped (myopic) run compiles. New crafted case demo12_step
  (TIMESTEP 20): DD files to `ppm/` PASS in both variants; an input fixture
  in CI. The stepped solve (solve.stp) is M1.5.
- 14 Nov 2026: M1.3 gate close-out (docs/m13-plan.md, "Gate close-out"):
  with changes 0-29 the chain from the input dump PASS at every checkpoint
  to presolve on the five core models, both variants, with the QA log;
  JRC-EU-TIMES-cli_ll PASS to ppm in both variants; OTUS9r layer 3 by
  cross-evaluation PASS; preprocessing timed against GAMS (13 Nov,
  docs/timings.md; the ratios in `esma-ie/timesjl-unpublished`), accepted for the gate
  by James on 14 Nov. The gate is passed when James says so (#109).
  Refused features are translated after it, one PR each.
- 14 Nov 2026: M1.3 change 30: stepped (myopic) runs before solve.stp:
  coef_alt.lin L81 (no RTP_CAPVL) and eqobsalv.mod L23-25 (the salvage
  preparation left to the steps). Harness 0.3.3: `equ/`, a checkpoint after
  eqmain.mod for stepped runs, whose pre-solve dump is the state after the
  loop of solve.stp. demo12_step PASS at every checkpoint to `equ/` and at
  the pre-solve dump less the 27 symbols that loop assigns, both variants,
  from the input dump and from the DD files. Model generation refuses the
  run: the stepped solve (solve.stp) is M1.5.
- 14 Nov 2026: M1.3 change 31: EQ(l)_BNDNET and EQ(l)_BNDPRD (eqbndcom.mod
  L16-24, eqmain.mod L54-59), the first of the equation families refused
  since M1.1: commodity bounds above the tracked timeslice level, as rows.
  New crafted case demo12_bndc: layers 1 to 3 PASS in both variants from the
  DD files. The other bound equations still refused follow one by one:
  EQ(l)_FLOBND, EQ(l)_FLOFR, EQ(l)_IREBND, EQ(l)_XBND.
- 14 Nov 2026: M1.3 change 32: EQ(l)_FLOBND (eqflobnd.mod L15-43,
  eqmain.mod L111-113): bounds on process flows that cannot be bounds of
  one flow variable, as rows. New crafted case demo12_flobnd: layers 1 to 3
  PASS in both variants from the DD files. The case showed two faults in
  `bnd_data!` (bnd_flo.mod L16 applied to commodity groups; L31, the clear
  of TRACKPC, missing), both corrected. Still refused among the bound
  equations: EQ(l)_FLOFR, EQ(l)_IREBND, EQ(l)_XBND.
- 14 Nov 2026: M1.3 change 33: EQ(l)_FLOFR (eqflofr.mod L15-27,
  eqmain.mod L118-120): the share of a process flow in a timeslice, as
  rows, with the variables of aggregate flows that the records 'N' define.
  New crafted case demo12_flofr: layers 1 to 3 PASS in both variants from
  the DD files; no earlier code needed a change. Still refused among the
  bound equations: EQ(l)_IREBND, EQ(l)_XBND.
- 14 Nov 2026: M1.3 change 34: EQ(l)_IREBND (eqirebnd.mod L18-69,
  eqmain.mod L152-154): limits on the trade of a commodity between a
  region and one partner region, as rows. New crafted case demo12_irebnd:
  layers 1 to 3 PASS in both variants from the DD files; no earlier code
  needed a change. The marketplace branch (L46-51) stays refused with
  RPC_MARKET. Still refused among the bound equations: EQ(l)_XBND.
- 14 Nov 2026: M1.3 change 35: EQ(l)_XBND (eqxbnd.mod L17-56, eqmain.mod
  L241-243): limits on the total exchange of a commodity of a region,
  internal or external, as rows. New crafted case demo12_xbnd: layers 1
  to 3 PASS in both variants from the DD files; no earlier code needed a
  change. The bound equations of eqmain.mod are now all translated.
- 14 Nov 2026: M1.4 (8): the DD reader counts compile warnings as GAMS
  (one for each label outside its domain set: 88 on TIMES-NZ, not 84) and
  follows TIMES's GDX filter (setglobs.gms L13-24, gdxfilter.gms L4-19):
  GAMS keeps a record outside its domain until that filter, which removes
  only records of symbols with two or more dimensions. The three cases
  where GAMS keeps such a record stop the run with a message (G56). A key
  given twice in one data statement stops as GAMS error 172 (G59).
- 14 Nov 2026: M1.4 gate close-out (docs/m14-plan.md, "Gate close-out"):
  from the DD files, with no GAMS state, the five open core models PASS in
  both variants to `input/`, through the chain to presolve, and against
  GAMS's matrix; HiGHS reaches GAMS/CPLEX's objective on demo12,
  TIMES-NZ-steady, OTCGEN and OTNYC. CI runs the chain from DD files on
  demo12, and on the crafted cases in pieces that meet at GAMS's dumps
  (a decision for James). The gate waits for the M1.3 gate and for James's yes.
- 14 Nov 2026: M1.4 (9): CI runs every crafted case that has a run file
  and a matrix fixture (20 cases) from its DD files to the model in one
  run, with no GAMS state: the compile, the pre-solve state, the matrix
  and the HiGHS objective each against GAMS (`test/unit/test_m13_chain.jl`,
  `dd_chain`). demo12_uc compiles and stops at the refusal of unit
  commitment (eqlducs.vda), which the test checks.
- 14 Nov 2026: M1.4 (9b): a run file and an input fixture for
  demo12_red17b, demo12_ips, demo12_ucrt and demo12_objinv, so 24 crafted
  cases go from their DD files to the model in CI.
- 14 Nov 2026: James: the M1.3 gate is not passed until every remaining
  refused feature is translated, unit commitment first; a feature with no
  model to verify it is flagged and listed, with a demo12 variant where
  one can be made, otherwise a TODO for a later release.
- 14 Nov 2026: M1.3 change 36: dispatching in the linear formulation
  (eqactups.vda L9-117): the preparation and EQ_CAPLOAD, EQ_ACTRAMP,
  EQ(l)_ACTUPS, EQL_ACTUPC, EQ_ACTPL and EQ_ACTRMPC with VAR_UPS and
  VAR_UDP; their terms in EQ_OBJVAR (eqobjvar.mod L36-37, L39), EQE_ACTEFF
  (pp_actef.vda L78-80) and EQ(l)_CAPACT. New crafted case demo12_disp:
  layers 1 to 3 PASS in both variants from the DD files (25 crafted cases
  in the chain from DD files). The unit commitment by start-up type
  (eqlducs.vda L12-124) is next. Not translated, for a later release:
  the discrete unit commitment (DUC = YES, a MIP).
- 14 Nov 2026: M1.3 change 37: EQ(l)_BLND (eqblnd.mod L67-71, eqmain.mod
  L249-252): refinery blending, refused since M1.1. With it the blending
  preparation (ppmain.mod L1246-1333), the blending variable's terms in
  EQ(l)_COMBAL (eqcombal.mod L30-35, L75-80), EQ_PEAK (eqpeak.mod L78) and
  EQ_OBJVAR (coef_obj.mod L93-94, eqobjvar.mod L105-107), and the blending
  costs in curex.gms L59-60. New crafted case demo12_blnd: layers 1 to 3
  PASS in both variants from the DD files; 35 rows and 54 VAR_BLND columns
  in each (26 crafted cases in the chain from DD files). Type 4 (=N=) is a
  free row (`gconstraint!` with "N"). REFUNIT 3 and the costs in another
  currency are translated and reached by no case in the repository
  (docs/m13-plan.md, change 37).
- 14 Nov 2026: M1.3 change 38: EQ(l)_CAPVAC (coef_csv.mod L11-77,
  eqcapvac.mod L14-28, eqmain.mod L67): the capacity-activity equation of
  processes with simulated vintages (PRC_SIMV), refused since M1.1. New
  crafted case demo12_capvac: layers 1 to 3 PASS in both variants from the
  DD files (27 crafted cases in the chain from DD files). GAMS 54.6.1 runs
  `OPTION FIL < T` (coef_csv.mod L48) as an empty assignment, so no
  capacity is shared between simulated vintages; the translation follows
  GAMS as it runs (discrepancies.md G60, D36; an open decision of #122).
  The branches no case reaches are listed in docs/m13-plan.md, change 38.
- 14 Nov 2026: M1.3 change 39: EQ_BNDCST and VAR_CUMCST (eqbndcst.mod L42-77
  and L81-213, eqmain.mod L192, bnd_cum.mod L44-48): bounds on the costs of
  a region by cost type, in one period (REG_BNDCST) or over a range of
  years (REG_CUMCST), refused since change 25-3. New crafted case
  demo12_bndcst: layers 1 to 3 PASS in both variants from the DD files (79
  rows, 79 columns; 28 crafted cases in the chain from DD files). The
  refusals in `eqmain_prep!`, `generate!` and the bounds are removed. Not
  reached by a case: OBJ LIN / VARCOST LIN, and CST_ANNC for user
  constraints (uc_ncap.mod L39 stays refused; docs/m13-plan.md, change 39).
  Three differences from Part II §6.3.13: discrepancies.md D37 to D39.
- 14 Nov 2026: M1.3 change 40: unit commitment by start-up type in the linear
  formulation (eqlducs.vda L12-41, L46-51 and L53-124; eqobjvar.mod L38),
  refused since M1.1: the seven equations eq_sdlogic, eq_sudupt, eq_sdslant,
  eq_sdminon, eq_sudload, eq_sudtime and eq_sudpll with the variable VAR_UPT.
  Checked on demo12_uc and the new crafted case demo12_ucv (a vintaged plant
  whose phases reach the neighbouring timeslice, and a plant at SEASON):
  layers 1 to 3 PASS in both variants from the DD files (200 and 800 rows of
  the seven families; 30 crafted cases in the chain from DD files, demo12_uc
  among them). The refusals in `coef_ext!`, `generate!` and the objective are
  removed. The discrete form (DUC = YES, a MIP) stays refused, a TODO for a
  later release. Branches no case reaches: docs/m13-plan.md, change 40.
  Part II has no formulation of these equations: discrepancies.md D40.
- 14 Nov 2026: M1.5 change 1, started before the M1.3 and M1.4 gates close
  (James, 14 Nov 2026: the stepped solve is second in the order of the
  refused features, and its tests may start before the gates): the plan of
  the stepped (myopic) solve, docs/m15-plan.md, and harness 0.3.4, which
  keeps every step of a stepped GAMS run: `steps/<k>/final` (every symbol
  after the SOLVE of step k), `steps/<k>/matrix` and `matrix_dictmap`
  (CONVERT's export of that step's model, generated from the solve run's
  levels). TIMES is not edited: the harness supplies the two files TIMES
  includes for a web front end (maindrv.mod L50, solve.mod L44). demo12_step
  (TIMESTEP 20, three steps), both variants: the CONVERT run's models have
  the solve run's sizes, and HiGHS on each step's MPS file gives the step's
  objective. No Julia source changes; a stepped run is still refused at
  model generation until changes 2 to 4 of the plan.
- 14 Nov 2026: M1.5 change 2, the partition and the preparation of each step
  of a stepped run: solve.stp L9-26, L43-57, L69-107, L111-196, L217,
  L222-227, L288-289 and L295-319, clearsol.stp L8-10, the STP calls of
  coef_alt.lin and eqobsalv.mod, and the data statements of bnd_ucw.mod,
  bnd_cum.mod and bndmain.mod (second argument 1) that run in each step
  (`src/model/solve_stp.jl`: `stp_init!`, `stp_step_prep!`, `stp_next!`). The
  levels and marginals GAMS reads between two steps are kept in a point
  store (`StpPoint`). Layer 1 per step on demo12_step, both variants, in
  GAMS's order and on GAMS's own point of the step before: 957 sets and
  parameters in each of the three steps, none differs. CI: test_solve_stp.jl
  on three step fixtures (what differs from the `equ` fixture, about 1 MB).
  VAR_UC is YES in a stepped run (initmty.mod L446-447). Refused in a stepped
  run: FIXBOH, STAGES, SPINES, SENSIS, CLI, TM_HSX, and the divisors of
  coef_alt.lin STP under OBJ ALT or LIN (L137-157) until a crafted case
  reaches them. Branches demo12_step does not reach are listed in
  docs/m15-plan.md, "Change 2 as built". Model generation still refuses a
  stepped run until changes 3 and 4.
- 15 Nov 2026: M1.5 change 3, the equations and the bounds of one step of a
  stepped run. The macros `%R_T%`, `%TX%` and `%R_V_T%` (maindrv.mod L38-40)
  are `eq_periods(tm)`: SUBT in a stepped run, every period otherwise; the
  control period of each equation and bound statement written with them
  takes it. The bounds (`src/model/bnd_stp.jl`): one bound table for the
  run, as GAMS's bounds live through the run; `stp_bounds_init!`
  (maindrv.mod L92), `stp_step_bounds!` (solve.stp L193-233, L267-281: the
  periods already solved fixed at their levels, the pending ones at zero,
  bnd_ucw.mod and bnd_cum.mod again), `stp_bndmain!` (L319, bndmain.mod with
  its second argument 1, which resets some families and keeps others);
  `stp_model` gives the model of one step, which `generate!` builds. Layer 2
  per step on demo12_step, both variants, on GAMS's levels of the step
  before: the LP of each of the three steps equals the one GAMS solved
  (CONVERT) at 1e-9, sizes included; without the levels, steps 2 and 3 fail
  on their column bounds, as they should. CI: test_solve_stp.jl with three
  matrix fixtures. Every model that is not stepped keeps its LP (the whole
  suite). Branches demo12_step does not reach, and the fix of blending at
  zero that GAMS never lifts (solve.stp L281; discrepancies.md U7), are
  listed in docs/m15-plan.md, "Change 3 as built". The run as a whole stays
  refused until the loop with the SOLVE (change 4).
- 15 Nov 2026: M1.5 change 4, the stepped run solved to its end.
  `solve_stepped!(tm, optimizer)` (`src/model/solve_stp.jl`) is the loop of
  solve.stp L109-321: for each step `stp_step_prep!`, `pp_clean!` (solve.mod
  L12), the model of the step (`stp_model`, `generate!`), the solve (a step
  that does not end optimal stops the run, err_stat.mod L63-69),
  `stp_merge_point!` (SOLVEOPT=MERGE, L286: the step's variables take their
  new levels and reduced costs, the others keep theirs), `stp_next!`; then
  `stp_finish!` (L325-329). A stepped run is no longer refused:
  `generate!` on the run as a whole names `solve_stepped!`, and
  `stp_unported` lists what a stepped run still cannot have (FIXBOH, STAGES,
  SPINES, SENSIS, CLI, TM_HSX, OBJ ALT or LIN). Layer 3 on demo12_step, both
  variants, HiGHS: with GAMS's levels between the steps, layers 1 and 2 per
  step again, each objective against GAMS/CPLEX's (under 3e-12) and each
  optimum evaluated in the other LP; on TIMES.jl's own levels, each
  objective against GAMS/CPLEX's and the last against GAMS/HiGHS's.
  `scripts/m13_gate.jl` runs a stepped case to the end, `scripts/run_dd.jl
  --solve` solves one from its DD files, CI runs it on the step fixtures
  (test_solve_stp.jl, 181 tests). Flagged in docs/m15-plan.md, "Change 4 as
  built": a later step depends on which optimum an earlier step took; a
  step must end optimal; EPS marginals; equations' levels and marginals not
  kept (M1.6).
- 15 Nov 2026: M1.5 change 5, a second stepped case. demo12_step2
  (`reference/dd/demo12_step2/`: TIMESTEP 20 with G_OVERLAP 15, CAP_BND,
  user constraints summed over the periods and the regions, dynamic ones,
  COM_CUM, FLO_CUM, REG_CUMCST) reaches most of the branches of solve.stp
  that demo12_step does not: L44, L69-98, L132-196, L217-230, L279. Layers
  1 to 3 per step pass on both variants, from GAMS's input dump and from
  the DD files (`scripts/m13_gate.jl`); CI: test_solve_stp2.jl (90 tests)
  on the fixtures of the case. One statement corrected: a second pass of
  bnd_cum.mod (solve.stp L227 includes it in every step) reads the first
  pass's modifier as a lead that is not an integer; GAMS rounds it (G29)
  and sets no modifier, TIMES.jl stopped. So a stepped run applies a
  cumulative bound to EOH without the modifier of the flexible horizon
  (discrepancies.md D41, followed). Harness 0.3.5 reads MODEL STATISTICS
  with "N projected". OBJ ALT or LIN in a stepped run stays refused and
  becomes change 6; what no open stepped case reaches yet is listed in
  docs/m15-plan.md, "Change 5 as built".
- 15 Nov 2026: M1.5 change 6, OBJ LIN and OBJ ALT in a stepped run.
  coef_alt.lin L137-157 (`coef_alt_stp!`): in each step the divisors of the
  investment, fixed and decommissioning costs are the ones saved before the
  loop (STP_DIV, solve.stp L104-107) times 1+RTP_CAPVL, the correction for
  the period that the end of the step's horizon cuts. Five crafted cases on
  the run file of demo12_objinv: demo12_steplin (OBJ LIN, TIMESTEP 20; CI
  fixtures, test_solve_stplin.jl, 91 tests), demo12_steplino (with OBLONG),
  demo12_stepalt1 (OBJ ALT, one step), demo12_lin and demo12_alt (not
  stepped). Layers 1 to 3 pass on all five, both variants, from GAMS's
  input dump and from the DD files (`scripts/m13_gate.jl`). Three findings.
  GAMS rounds `x**y` as `exp(y*log(x))` and POWER as a product by repeated
  squaring (discrepancies.md G61); `gpow` and `gpower` now do the same,
  which RTP_CAPVL needs (values of 1e-10 left by cancellation). OBJ ALT
  with several steps fails in GAMS itself: a division by zero at
  coef_alt.lin L51 or L52, the solve of the step skipped, the run ending
  normally (D42); TIMES.jl stops with a `DomainError`. The DD reader did
  not translate the statements that set ALTOBJ (initmty.mod L421-423,
  L432), so no run with OBJ STD, ALT or LIN started from DD files; it does
  now. Not checked yet under OBJ LIN: the weights of EQ_CUMFLO, EQ_CUMNET
  and EQ_CUMPRD; EQ_STGIPS stays refused there.
- 15 Nov 2026: the cumulative equations under OBJ LIN. The crafted case
  demo12_cumlin (the run file of demo12_cumc with OBJ LIN) reaches the LIN
  weights of EQ_CUMFLO (eqcumflo.mod L21, L24, L35) and of EQ_CUMNET and
  EQ_CUMPRD (eqcumcom.mod L20, L23), translated in M1.1 and never checked
  against GAMS: TPULSE summed over the years of the range in place of the
  years of the period. Nothing was to correct; layers 1 to 3 pass on both
  variants, from GAMS's input dump and from the DD files. CI:
  test_cum_lin.jl compares the rows built from the fixture of demo12_cumc,
  with OBJ set to LIN, with GAMS's rows of demo12_cumlin (a JSON file of
  18 KB, `scripts/make_rows_fixture.jl`).
- 15 Nov 2026: M1.5 change 7, a third stepped case. demo12_step3 is demo12
  with TIMESTEP 20 and the DD files of the unit commitment, blending,
  inter-period store, load shifting and refit cases, with costs on the
  storage flows. It reaches the statements of solve.stp that the first two
  cases do not: RVPRL (L128) and the fixes of VAR_SIN, VAR_SOUT, VAR_UPS,
  VAR_UPT, VAR_UDP, VAR_SCAP and VAR_BLND (L203-207, L220, L233, L281).
  Nothing was to correct; layers 1 to 3 pass per step on both variants,
  from GAMS's input dump and from the DD files. Each of those fixes,
  switched off in TIMES.jl, makes layer 2 of steps 2 and 3 fail, so the
  case does check them. GAMS's own LPs show that blending stays fixed at
  zero after the first step (L281, never lifted): D43, followed as GAMS
  has it. CI: test_solve_stp3.jl. Not checked: L271-272 (no LP shows
  them), L177-181 and L186-189 with REG_FIXT or UC_CAP, EQE_UCRS.
- 15 Nov 2026: M1.3 change 41: EQ_GR_XBND (powerflo.vda L341-359), refused
  since 27b: the bound on a region's net imports into and exports from its
  power-flow grid, as a share GR_XBND of the capacity of its lines to other
  regions. New crafted case demo12_pfx (demo12_pfd with GR_XBND in both
  regions and a past investment in the REG1-REG2 line in REG2 only): layers
  1 to 3 PASS in both variants from the DD files (96 rows each; objective
  23,941,260.27 with CPLEX and HiGHS). As run (REDUCE), the line has a
  capacity variable in REG2 only, so REG1's rows take its capacity in REG2
  (L352-353, L357-358), which the grid note does not describe
  (discrepancies.md D44). In a stepped run the rows take the periods of the
  step (`eq_periods`); no stepped grid case checks that. The refusal in
  `generate!` is removed.
- 15 Nov 2026: M1.3 change 42: the user-constraint attributes ANNUL,
  INVCOST, INVTAX and INVSUB (uc_ncap.mod L39), refused since change 22
  (James, 15 Nov 2026: yes to #123, decision 4). The term reads CST_ANNC
  (eqbndcst.mod L49-77, translated in change 39) and is compiled in only
  in the RHS direction of a dynamic constraint (equserco.mod L87: %3 TT,
  %6 LL); ppmain.mod L1156 and L1161 make every such constraint one.
  New crafted case demo12_ucann: layers 1 to 3 PASS in both variants
  from the DD files (objective 24,088,144.66 with CPLEX and HiGHS).
  ONLINE (uc_cap.mod L36-42) stays refused.
- 17 Nov 2026: M1.3 change 43: EQL_STGCCL (eqactups.vda L121-125), the
  lifetime cycle limit of a storage process (STG_MAXCYC), refused since
  M1.1. New crafted case demo12_stgccl. Developed in the cloud workspace:
  layer 1 at every checkpoint from the DD files with the PyPI GAMS
  54.6.0 (pre-solve and checkpoint dumps need no licence); the matrix
  and the objective (layers 2-3) need the licensed GAMS on James's
  workstation, before merge.
- 17 Nov 2026: M1.3 change 45: the PRC_STGIPS charging terms of EQ_STSBAL
  at ANNUAL (eqstgtss.mod L78-83). Unreachable in v4.9.7 (RP_STL never has
  ANNUAL: ppmain.mod L23 and L1089), so they are checked on a constructed
  state only, with no GAMS reference; the refusal is removed.
- 17 Nov 2026: M1.3 change 48: the IN rows of EQL_SCAP, salvage limited
  by activity (prepret.dsc L105-107, NCAP_OLIFE), refused since change
  20b-1. New crafted case demo12_scapin: layers 1 to 3 PASS in both
  variants from the DD files (12 IN rows, 8 binding; objective
  23,972,884.01 with CPLEX and HiGHS). %IREAUXBAL% set by the run itself
  (cal_ire.mod L30) stays refused: it is the run's own GAMS text (#149 d1).
- 17 Nov 2026: M1.3 change 49: inter-period storage under OBJ LIN
  (eqstgips.lin L12-66, eqstgaux.lin L25-31), refused since change 19.
  New crafted case demo12_ipslin (demo12_ips under OBJ LIN): layers 1 to
  3 PASS in both variants from the DD files (objective 24,227,978.35 with
  CPLEX and HiGHS); demo12_lin unchanged.
- 17 Nov 2026: M1.3 change 50: costs on the components of a commodity's
  balance, COM_CSTBAL (powerflo.vda CSTBAL and OBJBAL: OBJ_COMBAL and
  EQ_OBJBAL), refused since change 27b, with and without a power-flow grid.
  New crafted cases demo12_cstbal (no grid) and demo12_pfcst (grid nodes):
  layers 1 to 3 PASS in both variants of both from the DD files.
- 17 Nov 2026: M1.3 change 51: market-based trade (eqire.mod L23-38,
  eqirebnd.mod L46-51), refused since M1.1. New crafted case demo12_mkt,
  demo12 with a third internal region REG3 (a gas hub and a fan-out
  exporter, both marketplaces): layers 1 to 3 PASS in both variants from
  the DD files (objective 23,960,686.52 with CPLEX and HiGHS).
- 17 Nov 2026: M1.3 change 52: storage flexibility, %STSFLX% YES
  (eqstgtss.mod L53-93 with EQ_STSLEV, and the VAR_STS macro of
  coef_ext.vda L31 in EQ(l)_CAPACT and EQL_CAPFLO), refused since M1.1.
  New crafted case demo12_stsflx: layers 1 to 3 PASS in both variants
  from the DD files (objective 23,960,741.42 with CPLEX and HiGHS).
- 17 Nov 2026: M1.3 change 53: commodity flows tied to investment and to
  decommissioning (NCAP_ICOM, NCAP_CLED, NCAP_OCOM: coef_nio.mod, the
  second term of cal_cap.mod, cal_caps.mod L18-21). New crafted case
  demo12_capflo: layers 1 to 3 PASS in both variants from the DD files
  (objective 23,960,613.42 with CPLEX and HiGHS). The flows over the
  lifetime (NCAP_COM) and of early retirements (RCAP_OCAP) stay refused.
- 17 Nov 2026: M1.3 change 54: commodity flows over the lifetime of
  capacity (NCAP_COM, COEF_CIO from shapes and NCAP_CLAG) and of early
  retirements (RCAP_OCAP). New crafted case demo12_capcom: layers 1 to 3
  PASS in both variants from the DD files (objective 23,961,596.62).
  COEF_RCOM is empty outside the capacity transfer, as in GAMS (coef_nio.mod
  L58 runs before coef_alt.lin L77 fills COEF_CPT).
- 17 Nov 2026: M1.3 change 55: the residual load curve constraints of the
  VDA extension (resloadc.vda, GR_VARGEN). New crafted case demo12_rldc:
  layers 1 to 3 PASS in both variants from the DD files (objective
  23,960,706.31). The DD reader reads `(SET.R)` in a record key and lists
  the dump's labels dimension by dimension (G55); D45 logs GAMS's
  'RL_THMIN' spelling.
- 17 Nov 2026: M1.3 change 56: damage costs in their linear form
  (eqdamage.mod: EQ_DAMAGE, EQ_OBJDAM, the VAR_DAM steps). New crafted
  case demo12_dam: layers 1 to 3 PASS in both variants from the DD files
  (objective 24,391,292.52). %DAMAGE% NLP stays refused.
- 17 Nov 2026: James's answers (docs/decisions.md): the M1.3 gate covers
  the linear features only (ETL, the DSC lumpy investments and block
  retirements, the discrete unit commitment and TIMES-Micro after it);
  MACRO after the gate, checked with IPOPT on both sides; the 5x speed
  target moves to Phase 2.
- 17 Nov 2026: M1.3 change 44: the UC_ATTR attribute ONLINE (uc_cap.mod
  L36-43), the last refused attribute, in the RS family. New crafted case
  demo12_uconl. Layer 1 checked in the cloud with the PyPI GAMS; layers
  2-3 need the workstation, before merge.
- 17 Nov 2026: M1.3 change 46: nested user constraints (UC_UCN;
  equserco.mod L75-76, L98-99) in both directions of a dynamic
  constraint. New crafted case demo12_ucn. Layer 1 checked in the cloud
  with the PyPI GAMS; layers 2-3 need the workstation, before merge.
- 17 Nov 2026: M1.3 change 47: the VDA betting constraints EQG_UCMAX and
  EQG_UCSUMAX (ucbet.vda L11-125), refused since M1.1, translated on the
  workstation (James, 17 Nov 2026, q6: all work back on the workstation).
  The preparation L11-40 runs at the end of `eqmain_prep!`; the equations
  follow EQ(l)_ASHAR. UC_ACTBET data is no longer refused at prep_ext.vda
  L35. New crafted case demo12_ucbet: layers 1 to 3 PASS in both variants
  from the DD files (objective 24,004,875.70 with CPLEX and HiGHS).
- 17 Nov 2026: M1.3 change 57: the PTDF formulation of powerflo.vda
  (GR_PTDF data): the main-block statements, the candidate lines of
  DECL, EQ_GR_PTDFLO, EQ_GR_VIRTCAP and EQ_GR_VIRTBND. New crafted case
  demo12_ptdf: layers 1 to 3 PASS in both variants from the DD files
  (objective 23,941,260.27). The discrete candidate lines (%DSC% and
  %SOLMIP% YES) stay refused.
- 17 Nov 2026: M1.3 change 58: capacity-related flows in user constraints
  (UC_CAPFLO: uc_flo.mod L50-59 with cal_caps.mod), the last refused term
  of the UC families. New crafted case demo12_uccf: layers 1 to 3 PASS in
  both variants from the DD files (objective 24,020,747.77).
- 18 Nov 2026: M1.3 change 59: the capacity transfer of decommissioning
  flows (coef_shp.mod L77-94: COEF_OCOM and COEF_RCOM from the capacity
  shape NCAP_CPX). New crafted case demo12_ctrn: layers 1 to 3 PASS in
  both variants from the DD files (objective 23,969,134.31).
- 18 Nov 2026: M1.3 change 61: the gas grids (gasgrids.vda) in the LP
  formulation, for one-way pipelines. New crafted case demo12_gg: layers
  1 to 3 PASS in both variants from the DD files (objective 23,960,685.74).
  Pressure points (GG_PP), %SOLMIP% YES and two-way pipelines stay
  refused.
- 18 Nov 2026: M1.3 change 62: two-way gas pipelines (EQ_GG_PDIF1,
  EQ_GG_PDIF2, EQ_GG_STEP, EQ_GG_MBND FX). New crafted case demo12_gg2:
  layers 1 to 3 PASS in both variants from the DD files (objective
  23,960,157.73). Only the MIP paths of the gas grids stay refused.
- 18 Nov 2026: M1.3 change 63: dynamic timeslice trees (dynslite.vda:
  PRELEV, REDUCE, POSTLEV, BOUNDS with HOLDFIXED; the RTS(S) rows of
  EQ_PEAK, EQ_PTRANS, EQE_ACTEFF). New crafted case demo12_tsoff: layers
  1 to 3 PASS in both variants from the DD files (objective 23,960,685.74).
- 18 Nov 2026: M1.3 change 64: two fixes from the nightly (prepret.dsc L49,
  PRC_RCAP outside RP kept; eqobjinv.mod L219-229, an EPS COEF_ILED gives
  interest during construction). New crafted case demo12_iled: layers 1
  to 3 PASS in both variants from the DD files (objective 23,961,179.22).
- 20 Nov 2026: M1.3 change 70, the first of the stochastic extension's plan
  (approved by James, 20 Nov 2026): the DD reader reads initmty.stc and the
  stochastic data, and under SENSIS the report writer that solve.stc L7
  compiles (G62, G63). Eight crafted cases (demo12_stc, _stc3, _stcmx,
  _stclam, _stcext, _spines, _sensis, _tradeoff): layer 1 at the input dump
  in both variants from the DD files. Harness 0.3.7.
- 19 Nov 2026: M1.3 change 69: elastic demand, the linear form (%TIMESED%
  YES), with the base prices read from and written to TIMES.jl's own Arrow
  folder (q1). New crafted cases demo12_edbase, demo12_ed and demo12_edagg:
  layers 1 to 3 PASS in both variants from the DD files.
- 19 Nov 2026: M1.3 change 68: dynamic timeslices, the re-interpolation
  of dynslite.vda POSTLEV (L91-103). New crafted case demo12_tsoff_rint:
  layers 1 to 3 PASS in both variants from the DD files.
- 19 Nov 2026: M1.3 change 66: shaped availability factors (NCAP_AFX,
  NCAP_AFM, NCAP_AFSX, NCAP_AFSM; coef_cpt.mod L42-58, pp_shapr.mod
  L19-40). New crafted case demo12_afshp: layers 1 to 3 PASS in both
  variants from the DD files (objective 23,962,468.09).
- 19 Nov 2026: M1.3 change 65: total demand fractions given as data
  (GR_DEMFR; powerflo.vda L40, L107, L131), the last linear refusal of
  the power-flow main block (the PTDF candidate lines of a MIP stay
  refused until after the gate). New crafted case demo12_pfdf: layers 1 to 3
  PASS in both variants from the DD files (objective 23,960,685.74).

- 19 Nov 2026: M1.3 change 67: dynamic timeslices, the RTS(S) rows of the
  storage, dispatching, load shifting, ASHAR, CAPFLO, unit commitment,
  residual load curve, power-flow and gas grid families. Twelve crafted
  cases demo12_tsoff_*: layers 1 to 3 PASS from the DD files (layers 1
  and 2 on the one GAMS finds infeasible). D46 logged.
- 18 Nov 2026: `run_model` (James: TIMES.jl usable without cloning the
  repository). The run from a run file and DD files moves from
  `scripts/run_dd.jl` into the package (`src/run.jl`), with HiGHS as a
  package dependency and its default solver; `scripts/run_dd.jl` calls it.
  The order of the translated steps is now one list, `TIMES.PRESOLVE_STEPS`
  (maindrv.mod L55-113): `scripts/m13_probe.jl` (`M13_STEPS`) and
  `scripts/m13_gate.jl` (`M12_COEF`) take their steps from it, and keep
  what each step is compared on (`STEP_SYMBOLS`). A newly translated step
  goes into `PRESOLVE_STEPS` in GAMS's order, with its entry in
  `STEP_SYMBOLS`. No generated LP changes (#35, #54): the steps, their
  order and the functions are those of before, checked one by one, and the
  M1.3 gate passes on demo12 as before.
- 25 Nov 2026: the M1.3 and M1.4 gates passed (James: "#109 yes, #117 yes, rerun timings after"; #109,
  #117), on the audit of 22 Nov 2026 (docs/m13-plan.md). The baseline
  moves to TIMES v4.9.8 (`7064680`) next; the timing rerun follows on the
  local board.
- 14 Dec 2026: M1.5 gate criterion 1, the second pass of the inventory:
  every one of the 235 control variables of TIMES v4.9.8 has a class in
  `scripts/m15_controls.toml` (internal 138, translated 43, outside 32,
  refused 20, none 2), each read in the source and in `src/`, not run.
  `scripts/m15_inventory.jl --check` still fails: 75 have something
  pending. 35 of them are gaps, where GAMS reads something that TIMES.jl
  neither translates nor refuses today, and 2 are still to confirm
  (docs/m15-plan.md, "The inventory (criterion 1): second pass").
- 18 Dec 2026: harness, `make_reference.py`: a crafted case made to abort
  says so in `reference/crafted.toml` (`expect_abort`, return code and
  message); a matching abort ends OK, another end CHECK. demo12_v498q is
  marked. Its v4.9.8 reference: CHECK before, OK after (finish on a copy).
- 18 Dec 2026: harness, `scripts/m13_probe.jl`: a stepped (myopic) run's
  coef -> presolve steps are compared at the pre-solve dump less the symbols
  the loop of solve.stp assigns, as the gate does (`STEPPED_LOOP_SYMBOLS`,
  now in `scripts/stepped_loop.jl`, shared by both). The probe on
  demo12_step, step2, step3 and steplin (v4.9.8, both variants): 28 FAIL
  lines before, none after.
- 18 Dec 2026: harness, `qa_compare` (`src/prep/qalog.jl`): "\r\n" and "\n"
  end a line alike, so the QA log of a reference made on Linux compares.
  `scripts/m13_gate.jl` on the Linux-made reference of demo12_dambase: QA
  log PASS (identical) at ppm and presolve, both variants. Order
  fingerprints unchanged (67 fixtures IDENTICAL).
- 18 Dec 2026: harness: GAMS's raw solver and model status of every SOLVE
  in the reference manifest (`runs.<run>.solves`), and on the gate's solve
  lines (the CPLEX solve through GAMS.jl and the reference's). Printed
  only: no pass or fail changes.
- 18 Dec 2026: harness, `tq_jobs.py`: `--data all|used|lazy`; `all` and
  `used` in the timing key (`...-data-<mode>`), lazy under the key it always
  had; passed to `p2_timing.jl` only where the timed checkout's script takes
  it (phase2-speed); elsewhere lazy only.
- 18 Dec 2026: M1.3 change 69b: damage costs as elastic supply curves
  from a base run (DAM_ELAST 'N'; wrtbprice.mod L21-25, readbprice.mod
  L24-25 and L37-45, v4.9.8), carried in the base-price Arrow folder; the
  two refusals removed. Crafted cases demo12_dambase and demo12_damed;
  unit tests and the chain of the two runs from their DD files with
  TIMES.jl alone pass (`test/unit/test_elastic_dam.jl`). The GAMS
  references of both cases, and layers 1 to 3 on demo12_damed, follow.
- 18 Dec 2026: M1.6 change 1: the Arrow v1 solution written by every solve,
  stepped runs included (one folder per step, `<out>/steps/<k>/solution/`),
  its layout documented in `docs/arrow-v1.md`. Round trip exact on demo12
  (REDUCE off and on) and on every step of the four stepped crafted cases.
- 19 Dec 2026: lane D: the probe's preppm_shape step no longer compares the
  scratch scalar DFUNC at prelv when %POWERFLO% is YES (`preppm_shape_symbols`,
  src/prep/preppm.jl). powerflo.vda, included at pp_prelv.vda L114, assigns
  DFUNC again (L45 `DFUNC=CARD(RP_PRC)`, L181, gasgrids.vda L68-76), as it
  does MY_F, which was already left out; the pp_prelv step compares both.
  The translation itself was right. TIMES_Demo-demo12_gg: preppm_shape FAIL
  before, PASS after, both variants; pp_prelv PASS. LP order fingerprints
  identical (67 fixtures).
- 19 Dec 2026: lane D: under dynamic timeslices (%RTS% not S, NORTS with
  records) the m13 probe compares what dynslite.vda changes later in the
  prelv -> ppm segment only from the step that settles it: the REDUCE block
  (L80-89, pp_reduce.red L188) from ppmain_reduce on, the POSTLEV and CLEAR
  blocks (L92-107, L40-77, ppm_ext.vda L169) from ppm_ext on
  (`dynslite_deferred_symbols`, src/ext/vda/dynslite.jl; scripts/m13_probe.jl).
  The translation was right: the M1.3 gate passes TIMES_Demo-demo12_tsoff_gg2
  at every checkpoint, and layers 2 and 3 pass, both variants. The 14 tsoff
  crafted cases: 204 FAIL step lines before, 8 after; the 8 are POWERFLO
  prep -> prelv lines, not dynslite. LP order fingerprints identical.
- 19 Dec 2026: harness, `scripts/m13_gate.jl` on stepped runs: every line
  of the gate and the probe is flushed as printed; each step's HiGHS solve
  has a time limit (`TIMESJL_GATE_TIME_LIMIT`, default 24 hours, as #173) and no
  infeasibility certificate; a reference step GAMS/CPLEX did not solve to
  optimality ends the run on GAMS's levels with a CHECK line, not a pass.
- 19 Dec 2026: lane D: the probe's ppmain_flofs step compares IRE_FLOSUM at
  ppm only when ppmain.mod L852 and L926-928 (v4.9.8) cannot change it: no
  record at the %PGPRIM% label, and every record at a PRC_TS timeslice of its
  process (pp_lvlfc.mod L29 marks the others). Else the ppmain_ire step
  compares it (`ppmain_flofs_symbols`, src/prep/ppmain_flofs.jl, whose
  citations now follow v4.9.8). The translation was right: the M1.3 gate
  passes TIMES_Demo-demo12_gg at every checkpoint, and layers 2 and 3 pass,
  both variants. demo12_gg: ppmain_flofs FAIL before, PASS after, both
  variants; ppmain_ire PASS. LP order fingerprints identical (67 fixtures).
- 19 Dec 2026: M1.3 change 77, step 1: a stepped run with elastic demand
  (%TIMESED% YES) or damage costs (DAM_COST data) is refused (`stp_unported`,
  solve.stp L211, L276 and L212 not translated), where it used to run and
  differ from GAMS silently. Step 2 (translating those lines) is not started:
  it is larger than the three lines (bndmain.mod L20-21 again after each
  step, the point store); G64 confirms that L212 is live with DAM_COST
  data and %DAMAGE% not NO.
- 21 Dec 2026: the first release prepared (lane R; rel-q1 to rel-q5): 27.0.0, a
  preview of `main`, tag `v27.0.0` on 1 Jan 2027, no rename, no registration, no
  DOI. `docs/release-notes.md`, with the list of what TIMES.jl refuses generated
  from the code (`scripts/release_refusals.jl`; its `--check` runs in the new
  workflow `release-check.yml`, which also installs the tag in a clean Julia
  environment and runs demo12); Project.toml and CITATION.cff at 27.0.0; CI runs
  on tags `v*`.
- 22 Dec 2026: harness (tq-q1, p2-q10, p2-q11): a bisect of a timing job
  builds its command for each commit's own `scripts/p2_timing.jl` (`git show`):
  a job with `--data` is never run on a commit whose script lacks it, the line
  starts at the first commit with `--data`, and `tq report` says the change
  may be older. tq_jobs.py reads the timed commit's script, not the
  checkout's file, and `--data all,used,lazy` queues one job per mode; `tq
  report` shows the modes of a timing together, `all` first as the headline,
  and only an `all` record sets a model's ratio in `gaps.json`. Python
  harness tests: 255, OK.
- 22 Dec 2026: M1.3 change 77b: elastic demand (%TIMESED% YES) in a stepped
  run is translated and no longer refused: VAR_ELAST of the periods already
  solved fixed at their levels (solve.stp L211), of the pending ones at zero
  (L276), and bndmain.mod L20-21 again after each step (L319). Still refused:
  a stepped run with a demand aggregate (MI_DMAS) and one with damage
  costs (change 77c). New crafted case demo12_steped; its GAMS reference and
  per-step gate are to come.
- 26 Dec 2026: TIMES.Reference's comparison (`compare_symbol`, `compare_dumps`;
  src/reference/compare.jl) no longer skips a value column it cannot compare.
  The columns checked are every value column of the symbol's kind and any
  other column either side has, or those `columns` names; a column a side
  with records lacks is a difference, by name (`:column_missing_left` /
  `:column_missing_right`, or `:column_missing` when both sides lack it). A
  parameter compared with a variable of the same name used to pass and now
  fails. `columns=()` compares the keys alone, for every kind. No stored open
  dump or fixture lacks a value column (schema scan), so nothing was hidden.
- 26 Dec 2026: M1.3 change 71: the stochastic preprocessing, prep_ext.stc
  L1-56 (preppm.mod L216) and recurrin.stc MXPAR (L13-50, the MX macros),
  v4.9.8 (`src/ext/stc/prep_ext.jl`, `src/ext/stc/recurrin.jl`), with the
  UC_DYNBND filter of equcrtp.vda L61 and L66-69 (G65) and RTCS_FRMX at
  ppmain.mod L742. Layer 1 from GAMS's init dump on the eight stochastic
  crafted cases, both variants: PASS at prep; PASS at ppm for seven,
  demo12_stcmx refused at ppm_ext.vda L76-83 until change 71b (after 72).
  A STAGES run is still refused at init_ext.vda L133 and in the model until
  change 74.
- 26 Dec 2026: lane C (harness item pfts-lists): with %POWERFLO% YES the
  probe's ppmain_tslvl step no longer compares PRC_MAP at prelv, and with
  %POWERFLO% YES and GR_PTDF data its ppmain_life step no longer compares
  NCAP_BND (`ppmain_tslvl_symbols`, src/prep/ppmain_prelv.jl;
  `ppmain_life_symbols`, src/prep/ppmain_life.jl). powerflo.vda, included at
  pp_prelv.vda L114, adds PRC_MAP(R,'DISTR',P) at L55 for a line within a
  region and sets NCAP_BND(GR_CANDID,'UP') = MAX(EPS,...) at L180 (inside
  `IF(DFUNC`, L172; DFUNC from GR_PTDF, L44-45); the pp_prelv step compares
  both at prelv. The translation was right and is unchanged. Probe on the
  crafted v4.9.8 references, the nightly's 18 pf-ts cases plus demo12_pfd,
  demo12_pfdf and demo12_pfx, both variants: 0 FAIL (1470 step lines, all
  PASS); the 12 FAIL lines of probe-crafted-pf-ts (22-25 Dec) are gone.
- 27 Dec 2026: ref-q1, a harness rule: the gate's CPLEX check of TIMES.jl's
  LP may read a TIMES.jl-side option file
  (`reference/tjl-solver-opts/<model>/<variant>/cplex.opt`, with its reason)
  where the reference's does not bring TIMES.jl's LP to status 1/1; its log
  line names the file, what it replaces, what changed and why. First use
  TIMES-NZ-shift-v308 `reduce_off` (`scaind -1`). Unit tests pass; the live
  check waits for its run.
- 26 Dec 2026: M1.6 change 2: the layer 4 tool. `postsolve/` loaded as the
  state the reports start from (`postsolve_state`, without loss), the
  translated reports run on it, the result compared with `final/` at 1e-6
  (`layer4`), the record order included, in GAMS's label order from the
  reference's pre-solve GDX file (m16-q13 (b), G71); the Veda files parsed and compared (`read_veda`,
  `compare_veda`); the command `scripts/layer4.jl`. With no report
  translated, the work list on demo12 is 70 symbols (`reduce_off`) and 72
  (`as_run`).
- 27 Dec 2026 (split 28 Dec 2026): M1.5 change 8: the DD reader refuses the run options of
  #223 d1 to d4 (`src/dd/controls.jl`): the 17 names the source sets with
  `$SETGLOBAL` and leaves open to the run, set by the run (d3); MERGE YES (d4);
  ERR_ABORT NO (d2); a solve method other than LP, SOLMIP YES, GAMS_CGI WWW,
  DATAGDXI YES with DATAGDX YES, the data loaded from a GDX file, POWERFLO and
  IREAUXBAL set by the run, VDA not YES, an extension argument of initmty.mod
  with stage files (d1). Each is exact where GAMS reads its switch, but four
  cases the lane's switch table names (SOLMIP after a run file's `$SET DSC YES`;
  MIXLP, NONLP, SOLMIP under SOLVE_NOW NO; VDA `Yes`; d3). An option set
  in a form `run_switches` reads otherwise than GAMS moved to M1.5 change 18 (James,
  28 Dec 2026). Unit tests on demo12 (CI). The M1.5 inventory has 56 lines to
  settle, from 88.
- 30 Dec 2026: M1.3 change 72: stages.stc and fillsow.stc of v4.9.8, the
  event tree of a multi-stage stochastic run and the uncertain attributes
  copied down it (`stages_stc!`, `src/ext/stc/stages.jl`; `fillsow_stc!`,
  `src/ext/stc/fillsow.jl`). Layer 1 at the coef checkpoint, from GAMS's ppm
  dump, passes on the eight stochastic crafted cases, both variants: on the
  52 symbols of `stages_stc_writes`, and on every set and parameter of
  the ppm -> coef segment: `coef_cpt!` calls it in the place of
  coefmain.mod L11 (maindrv.mod L65), and its refusal of STAGES is gone. A STAGES run is still refused at init_ext.vda L133 and in the
  model (change 74); demo12_stcmx still stops at ppm_ext.vda L76-83 on
  TIMES.jl's own steps (change 71b). G89 to G92, D64, D65, U25, U26.
- 30 Dec 2026: M1.5 change 11: the run option OBJANN YES, the annualised objective (eqobjann.tm, eqobjcst.tm; eqobj.mod L70, mod_equa.mod L31 and L49): `src/model/eqobjann.jl`. Layers 1 to 3 on the crafted cases demo12_objann and demo12_objannret (workstation, reduce_off and as_run; HiGHS against GAMS/CPLEX's objective). Still refused with a message: OBJANN with DAM_COST data, with elastic demand aggregates, in a stepped run, with SENSIS.
- 30 Dec 2026: M1.6 change 4: rptlite.rpt L10-134, what is held for all
  reports (`src/report/rptlite.jl`: RPT_OPT, RNGLIM, SALV_INV, OBJ_VFLO,
  SYSINV, F_IOSET, COEF_RTP). Layer 4 at 1e-6 on 156 runs of demo12 and the
  crafted cases, both variants: no mismatch, RNGLIM and SYSINV off the
  work list everywhere. The declarations of L12-120 are `compile_run`'s and
  equal `postsolve/`. L17-19 pass on the two crafted cases made for them
  (demo12_rptflots, demo12_rptopt). The step is not yet in `RPT_STEPS`;
  L124 is checked on hand-made dumps only (U22).
- 31 Dec 2026: M1.5 change 10: the run option SOLVE_NOW NO (#223 d1;
  solve.mod L22, maindrv.mod L114): `run_model` reads the run's own value
  as maindrv.mod would see it (`run_solve_now`, `src/run.jl`) and, with NO,
  ends after the model is generated, with no solve, no solution and no
  base prices. Crafted case demo12_solvenow; unit tests only. Its GAMS
  reference holds pre-solve dumps only; layer 1 passes on it, both
  variants, from the DD files (run on the integration branch of M1.5
  change 18).
- 30 Dec 2026: M1.5 change 9: the run option DAMAGE NO (#223 d1;
  eqdamage.mod L73, L75; mod_equa.mod L209-210): the damage data are
  prepared as without it, the model has no EQ_DAMAGE, EQ_OBJDAM or VAR_DAM
  and the objective no damage component (`damage_no`,
  `src/model/eqdamage.jl`). Crafted case demo12_damno: layers 1 to 3 PASS,
  both variants, from the input dump and from the DD files. The gate from
  the input dump generated the unreduced model for an as_run variant
  under `--solve` (`scripts/m13_gate.jl`): fixed.
- 31 Dec 2026: M1.5 change 9, third round: eqdamage.mod L73
  (`SUM_OBJ('OBJDAM',ITEM)=0` under DAMAGE NO) is translated once, in
  `dam_prep!`, with L68 (the same assignment when L28 leaves DAM_COST no
  record), which M1.3 change 56 had left out; `sum_obj` takes the OBJDAM
  record from the stored SUM_OBJ. Crafted cases demo12_dameps and
  demo12_damepsno (a DAM_COST of EPS records only, without and with NO):
  neither TIMES.jl nor GAMS's reference (made 31 Dec 2026) has a row or
  column of the damage costs. Open as M1.5 change 23: a DAM_COST DEFINED
  with no record at all (U39).
- 31 Dec 2026: M1.5 change 21: %OBLONG% under OBJ MOD (initmty.mod L427,
  L429; G85, G111). A run file's own `$SET OBLONG NO` keeps OBLONG NO and %CTST%
  empty under OBJ MOD, where TIMES.jl took OBJ MOD as OBLONG YES whatever
  the run file said. One function, `oblong_yes` (`src/coef/coef_cpt.jl`),
  now serves `ctst`, `varcost`, `objective_switches`, `linacc`,
  `coef_alt!` and `ppmain_years!` (ppmain.mod L159). Crafted case
  demo12_oblno: its GAMS reference is made (both variants) and the gate
  from the DD files passed layers 1 to 3 on both; from the input dump
  reduce_off passes and as_run waits for the gate script's fix (M1.5
  change 9).
- 31 Dec 2026: M1.3 change 78. The BOH and EOH statements of ppmain.mod
  (v4.9.8 L1009-1025) now write records that land on one target in GAMS's
  order (G92), not in the order of a Dict (`shift!`,
  `src/prep/ppmain_cum.jl`). No reference has such a pair, so no result of
  record changes. U41.
- 31 Dec 2026: M1.3 change 79. coef_ext.vda L75 (v4.9.8) reads %SENSIS%
  as maindrv.mod L33-36 leave it: RPCG_PTRAN is kept only when SENSIS is
  YES and SPINES is not (`coef_ext!`, `src/coef/coef_ext.jl`). The readings
  differed for a run file with SENSIS YES and SPINES YES; no reference has
  one, and RPCG_PTRAN is empty in every stochastic reference. U42.
- 31 Dec 2026: M1.3 change 80. prep_ext.stc L26-27 (v4.9.8) now write the
  records of S_COM_CUMNET and S_COM_CUMPRD that land on one S_COM_CUM
  record in GAMS's order (G118), not in the order of a Dict (`cum_stc!`,
  `src/ext/stc/prep_ext.jl`). Checked against a GAMS run of the two lines.
  No reference has such a pair. U43 (closed).
- 31 Dec 2026: M1.5 change 22, first part: three crafted cases for the
  OBJANN YES combinations that change 11 refuses (demo12_objanndam,
  demo12_objannagg, demo12_objannstp), each an existing case plus one
  switch. With DAM_COST data GAMS stops at compile time (eqobjcst.tm L56
  reaches eqdamage.mod L96-104 before its declarations; read first, then
  run on demo12_objanndam: G107, U35), so D58's double count never
  arises and the refusal stays; that run file is kept outside the crafted
  list.
- 31 Dec 2026: M1.5 change 22 b: the term of the demand aggregates in
  EQ_ANNVAR (eqobjcst.tm L57-61, OBJANN YES with TIMESED YES) is
  translated (`annvar_dmas!`), and the refusal of OBJANN YES with MI_DMAS
  is narrowed to an aggregate with no MI_ESUB record (EPS is a record),
  which GAMS would generate with an empty term: refused by choice, for
  want of a reference. CI checks the term on demo12_edagg's fixture; layers 1
  to 3 pass on demo12_objannagg, both variants, from the input dump and
  from the DD files. The term seems to count
  a cost that EQ_OBJELS already holds (D73, a candidate).
- 31 Dec 2026: M1.5 change 23: a DAM_COST that is DEFINED with no record
  (eqmain.mod L262; eqdamage.mod L68, L72). `dam_prep!` now runs whenever
  eqdamage.mod was included, read from OBJDAM in OBV, so L68 takes OBJDAM
  out of SUM_OBJ and the two unused VAR_OBJ(R,'OBJDAM',CUR) columns are
  gone. Crafted case demo12_damempty; unit tests against demo12_dameps.
  GAMS's reference of the case equals demo12_dameps's but for DAM_COST;
  layers 1 to 3 pass on it, both variants, from the input dump and from
  the DD files.
- 31 Dec 2026: M1.6 change 6: the objective by component for investment
  and fixed costs, and the lump-sum investments with DISCSHIFT (rpt_obj.rpt
  L1-127; `src/report/rpt_obj.jl`, `rpt_obj!`). Translated and checked, not
  yet a step of the reports: it waits for four lines of change 4
  (rptlite.rpt L18, L124, L128, L132). Checked on every open reference run with
  `postsolve/` and `final/`, the step applied by hand: CAP_NEW equal to
  `final/` (the same records in the same order, exact), OBJVAL_1, OBJVAL_2
  and the INVX and FIXX rows of REG_WOBJ at 1e-6, and the two pairs GAMS
  displays against its listing. 180 of 180 runs pass: 86 demo12 cases
  and OTCGEN, OTNYC, OTUS9r and TIMES-NZ, two variants each (Linux).
  The values use GAMS's EPS
  arithmetic (EPS records of CAP_NEW in OTCGEN, OTNYC, OTUS9r and TIMES-NZ).
  RPT_OPT('OBJ','1') is checked on the crafted case demo12_rptobj (CAP_NEW
  exact, both variants); RPT_OPT('NCAP','7') and ('NCAP','9'), STAGES, ETL
  and every call with the prefix S on hand-made states only
  (docs/m16-plan.md, "Change 6 as built").
- 31 Dec 2026: M1.6 change 10: the marginal costs of trade, PAR_IPRIC,
  REG_IREC and CST_IREC (cost_ann.rpt L124-161;
  `src/report/cost_ann_ire.jl`, `cost_ann_ire!`). Translated and checked,
  not yet a step of the reports: it reads PAR_IRE of change 5 and clears
  what changes 6 and 9 use, so it is listed after them. Checked on every
  open reference run with `postsolve/` and `final/`, the step applied by
  hand with PAR_IRE as `final/` has it: PAR_IPRIC, REG_IREC and CST_IREC
  equal `final/` (the same records in the same order, EPS in the same
  places, the values exact). 188 of 188 runs pass: 90 demo12 cases and
  OTCGEN, OTNYC, OTUS9r and TIMES-NZ, two variants each (Linux). The market
  lines (L128-133) are reached by demo12_mkt only; the prefix S with its
  first index is checked on hand-made states only (docs/m16-plan.md,
  "Change 10 as built"; G124, U37).
- 31 Dec 2026: M1.5 change 22 c: OBJANN YES in a stepped run is
  translated. No stepped code was needed. COEF_OBINV, COEF_OBFIX and
  VAR_ANNCST are set up once, before the loop (eqobj.mod L70); the rows,
  over all periods in every step, change with what solve.stp changes and
  the generation reads (V, Y_EOH, the fixes of earlier and pending
  periods, OBJ_PVT under LINFLO), which TIMES.jl's steps already had. In
  such a run GAMS leaves decommissioning costs out of COEF_OBINV (G126).
  The refusal is narrowed to a stepped run with early retirements,
  refused by choice for want of a reference. Crafted case
  demo12_objannstp: the gates, from the DD files and from the dump, with
  solve, both variants, passed at 9c1dd9d.
- 31 Dec 2026: M1.6 change 5, third round: the divisions by PRC_ACTFLO of
  sol_flo.red L22, L25 and L26 follow the known difference K5 James approved
  (plan-q45): `sol_flo!` stops, naming the line and the entry, whenever
  PRC_ACTFLO is absent or EPS for a member of the statement's domain. What
  GAMS does there was run with sol_flo.red itself on a small model (G113).
  No stop on the lane's 174 run folders of demo12 and the crafted cases (156
  Windows-made, 18 Linux-made), and their layer 4 table is unchanged, line
  for line; none in the second reader's runs either (149 folders that load of
  180, demo12 and the Linux-made crafted set; 156 of 156, demo12 and the
  Windows-made set). The third reading found nothing on meaning; the
  tests it asked for at the edges of the domains of sol_ire.rpt L15 and
  sol_flo.red L26 are added. The core tier is still to run on this commit;
  the step is not yet in `RPT_STEPS`.
- 31 Dec 2026: M1.6 change 5: rptlite.rpt L141-144 with sol_flo.red and
  sol_ire.rpt (`src/report/sol_flo.jl`, `src/report/sol_ire.jl`): PAR_FLO,
  PAR_FLOM, PAR_IRE, PAR_IREM, F_INOUTS, and VAR_ACT of the processes
  without an activity variable. Layer 4 at 1e-6 and exact on 174 run
  folders of demo12 and the crafted cases, both variants (156 Windows-made,
  18 Linux-made; the lane's count): PAR_FLOM, PAR_IRE, PAR_IREM
  and VAR_ACT pass everywhere; PAR_FLO passes on 162 runs and on all 174
  once rptmisc.rpt L84 (storage output) is applied; F_INOUTS cannot be
  seen in `final/` (cleared by rptmisc.rpt L108) and is confirmed through
  F_IN on demo12_mrkx. The step is not yet in
  `RPT_STEPS`; the core tier is still to run; U29 lists the lines no run
  exercises.
- 31 Dec 2026: M1.6 change 7: eqobjvar.rpt L13-107 and rpt_obj.rpt
  L128-147 (`src/report/eqobjvar_rpt.jl`, `src/report/rpt_obj_var.jl`): the
  objective's variable costs by process and commodity (PAR_ACTC, PAR_COMC,
  PAR_FLOC; CST_PVP and CST_PVC with RPT_OPT('OBJ','1')) and REG_WOBJ's
  VARX, INV, FIX, VAR and ELS. Exact on 174 runs of demo12 and the crafted
  cases, both variants: REG_WOBJ's five items (with powerflo.vda L438
  applied on the 4 runs with costs of commodity balances, and with
  change 6's 'INVX' and 'FIXX' taken from `final/`), and the
  statements of eqobjvar.rpt through CST_ACTC, CST_FLOC, CST_FLOX, CST_COMC
  and CST_COMX (G109); CST_PVP of `ACT` and `FLO` exact on the 2 runs of
  demo12_rptobj. The step is not yet in `RPT_STEPS` and needs the
  step of change 6 before it; the core tier is still to run; U36 lists the
  lines no run exercises.
- 31 Dec 2026: M1.6 change 12, part 2: rptmisc.rpt L109-153 and L159-162
  (`src/report/rptmisc.jl`, `rptmisc_part2!`): the unused commodity
  variables, the flows at the requested timeslices, P_OUT, VAL_FLO,
  PAR_COMPRDL and PAR_COMNETL finished, VAR_COMNET, the cumulative flows
  and costs, PAR_UCMRK. L155-158 (PAR_UCRTP, the marginal of EQN_UCRTP)
  are not translated: they wait for plan-q45. Layer 4 at 1e-6 and exact
  on 182 runs of demo12 and the crafted cases, both variants, after part
  1 and with the symbols of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt
  supplied: every symbol passes but RTTC on 172 runs (solsetv.v3 L203
  clears it after the reports: change 15), RXX on the 8 runs with damage
  costs (rpt_dam.mod L16 writes it again) and the two untranslated
  symbols on the 2 runs of `demo12_ucrt`. The step is not yet in
  `RPT_STEPS`. The four new crafted references (`demo12_rptmisc`,
  `demo12_rptret`, `demo12_rptannual`, `demo12_rptmrk`) are among the
  182 and pass in the same way: L114 and L130-132 (980 P_OUT records)
  are exercised now. On `demo12_rptmrk` PAR_UCMRK stays empty, so the
  division of L162 is still not made on a record.
- 31 Dec 2026: M1.6 change 12, part 1, round 2 after its first reading:
  L18 with no timeslice below a storage timeslice is translated as GAMS
  does it (+INF where NCAP_YES holds, nothing elsewhere: G121) and no
  longer stops; an EPS COEF_PVT gives an EPS R_DF (G122). G123 records
  where GAMS evaluates a division: L17, L18 and L44 are divided exactly
  where GAMS divides. G114 and G115 are now run in GAMS. The crafted case
  `demo12_rptmisc` has its activity bound at 0.02 (was 0.05), so that the
  capacity falls below the filter's threshold too.
- 31 Dec 2026: M1.6 change 12, part 1: rptmisc.rpt L11-108
  (`src/report/rptmisc.jl`): R_DF, activity and capacity levels and
  marginals, commodity levels and marginals, the process flows (PAR_FLO
  finished at L84, F_IN, F_OUT, F_INOUTS cleared at L108), the filter of
  small values. Layer 4 at 1e-6 and exact on 174 runs of demo12 and the
  crafted cases, both variants, with the symbols of rpt_obj.rpt,
  rpt_objc.rpt and cost_ann.rpt supplied (changes 6 to 11 are not built):
  every symbol passes but those part 2 finishes, PAR_COMNETL
  on 170 runs and F_IN and F_OUT on the 4 runs with a timeslice option.
  PAR_FLO and F_INOUTS pass on all 174. The step is not yet in
  `RPT_STEPS`. Four crafted cases written, references to make:
  `demo12_rptmisc`, `demo12_rptret`, `demo12_rptannual`, `demo12_rptmrk`.
  U40 lists the lines no run exercises.
- 31 Dec 2026: M1.5 change 24 (m15-q1): a stochastic run that sets
  SOLVE_NOW NO is refused where TIMES v4.9.8 on GAMS 54.6.1 does not
  compile it (error 141) and compiles it with YES: a sensitivity run
  (SENSIS YES without SPINES YES and without TIMESTEP; solve.stc L56) and a
  SPINES run stepped by TIMESTEP (solve.stp L316, pextlevs.stc). STAGES YES
  alone, and SPINES YES without TIMESTEP, compile in GAMS with SOLVE_NOW NO
  and are not refused for it. Unit tests only: GAMS makes no reference of
  a run it does not compile.
- 31 Dec 2026: M1.6 change 9: the annual investment, decommissioning and
  fixed costs of the reports, CST_INVC, CST_INVX, CST_DECC, CST_FIXC and
  CST_FIXX (cost_ann.rpt L15-123; `src/report/cost_ann.jl`, `cost_ann!`),
  with the levelized form of RPT_OPT('OBJ','2') and ANNCOST LEV; the ETL
  lines (L65-73) are refused. Translated and checked, not yet a step of the
  reports. On every open reference run with report output, the step applied
  by hand, the five costs and NCAP_YES equal `final/` exactly: 208 of 208
  runs, the demo12 cases and OTCGEN, OTNYC, OTUS9r and TIMES-NZ (Linux).
  Against GAMS's own lines on 1,700 random small states: equal, or both
  stop. The crafted cases `demo12_anncst` (NCAP_DLAGC) and `demo12_anncnt`
  (RPT_OPT('OBJ','2') without ANNCOST LEV) are added, and on their four
  reference runs the costs equal `final/` too (1 Jan 2027). No reference
  reaches STAGES (docs/m16-plan.md, "Change 9 as built"; G129).
- 31 Dec 2026: M1.6 change 13: the user-constraint levels and marginals of
  the reports (rptmisc.rpt L164-192; PAR_UCSL, PAR_UCSM, PAR_UCMAX and the
  filter RPT_OPT UCN.9). Layer 4 at 1e-6 and exact on the 311 loadable open
  v4.9.8 reference runs: demo12 and its crafted cases, OTCGEN, OTNYC, OTUS9r
  and TIMES-NZ. The crafted case `demo12_rptuc`, its reference made the same
  day, passes and proves the filter (L192). No reference proves L190: it
  rests on a hand-made dump and random GAMS states (U49).
- M1.5 change 18, left as it is after the second reading (31 Dec 2026), for James's list with change 18's PR (he accepted the stops on 1 Jan 2027, plan-q50; the open difference at the end is not decided). The second reader ran each form named in GAMS 54.6.1, compile only, up to the maindrv.mod line; what is said of a line after it is read from the source. **A value with a blank that nothing stops:** `$SET DSC "YES "` (initmty.mod L467, written `'%DSC%'`, is false: `%EXTEND%` is `VDA` and the DSC extension is not loaded; prepret.dsc L39, written `%DSC%`, would read YES and set SOLMIP; TIMES.jl reads not YES and compiles the run), and `$SET DAMAGE "NO "` (eqdamage.mod L73, L75 and mod_equa.mod L210, written `%DAMAGE%`, read NO). **Stops wider than GAMS needs**, where GAMS compiles the run file and the difference is harmless there: (1) `$SET OBLONG Yes` after initmty.mod under OBJ MOD (a spelling only: every read is `$IFI`); (2) `$SET RUNTIMES 498` after initsys.mod (initsys.mod L19 is a title); (3) `$SET SHELL ANSWER` after initsys.mod without MAXSOW (L37 only guards L38); (4) a switch that loads an extension set to a value that is not YES after initmty.mod, where it was not set (`$SET ABS NO`, `$SET SENSIS NO`, `$SETGLOBAL DSC NO`; by the code also ETL, ECB, CLI, MCA, SPINES and STAGES); (5) `$SET MACRO NO` after initmty.mod (N to NO: neither is YES, CSA, MSA or MLF); (6) `$SET DEBUG '"YES"'` (pp_qack.mod L212, written `'%DEBUG%'`, compiles and is false; TIMES.jl reads not YES too); (7) `$SET SENSIS "'YES'"` (all 11 tests of SENSIS in the source are unquoted; GAMS runs it as SENSIS YES); (8) `$SET SOLMIP "YES "` (solve.mod L31, written `'%SOLMIP%'`, is false, so GAMS solves an LP; the message now says so). Not settled by the second reader: `$SET BOTIME 1960` between initsys.mod and initmty.mod, and a late `$SET TIMESTEP n` in a run that sets VAR_UC YES itself; both are stopped. **Open difference, for James to decide: not stopped and not the same as GAMS.** A file of the run sets a control with `$SET`, includes initmty.mod itself and then ends. initmty.mod reads the control and fixes what follows from it; the `$SET` goes with the file (G62, G119), so the control is not set where the run reaches maindrv.mod. No line of the run changes it after initmty.mod, so the late stop has nothing to note. The third round did not bring this form in: TIMES.jl before the round does the same. The third reader ran six controls in GAMS 54.6.1, compile only, on 31 Dec 2026, one per run, and compiled the same files with TIMES.jl. Four compile with no stop and differ, the control being absent from TIMES.jl's table: (1) `$SET ETL YES`: GAMS has `%EXTEND%` `ETL VDA`, so it loads the ETL extension, with ETL not set; (2) `$SET TIMESTEP 5`: GAMS has STEPPED `+` with TIMESTEP not set (VAR_UC is `YES` in both); (3) `$SET SENSIS YES`: GAMS has the global STAGES `YES` (initmty.stc L10) with SENSIS not set, and TIMES.jl's table has neither; (4) `$SET PGPRIM NRG`: GAMS has PGPRIM and RETIRE not set there, NRG being the group initmty.mod L139-141 put in COM_GRP, ACTCG and COM, while the translated steps take a PGPRIM that is not set as `'ACT'`. The other two show no such gap at that line: (5) `$SET DSC YES`: GAMS has `%EXTEND%` `DSC VDA` and DSC `YES`, and TIMES.jl's table has DSC `YES` too, because initmty.dsc L8 sets it as a global; (6) `$SET OBJ ALT`: GAMS has `%CTST%` `**EPS` with OBJ not set, and the stop on `%CTST%` catches it. The other names of `INIT_READ` that initmty.mod reads were not run in this form. To decide: stop the form (a wider refusal) or log it as a known difference. No code is changed for it.
- M1.5 change 18 (31 Dec 2026, lane B2): the run's control variables are read as GAMS compiles them. The DD reader keeps the table of controls where the run reaches `$BATINCLUDE maindrv.mod` (`maindrv_switches`, `src/dd/controls.jl`); `run_model` gives it to the model and `run_switches` compiles the run file with the same reader in place of its one-line pattern. `report_controls` gives the report code the seven controls of rptmain.mod L14-22 and solsetv.v3 after maindrv.mod L25-36. The refusal on pp_qack.mod L212-213 (#223 d1) goes; new checks stop the runs in which the table at that line does not give the translated code what GAMS reads elsewhere: a control that initsys.mod or initmty.mod reads (`INIT_READ`, 25 names) given another value after that file, in the run file or in any file it includes; OBLONG as the translated code reads it against GAMS's value; `%CTST%` (fixed inside initmty.mod L426-430); RETIRE under PGPRIM ACT; DSC twice; a value that keeps quotes of its own; a `$DROPGLOBAL` of a global the source set; and a global set by a file beside maindrv.mod that TIMES.jl cannot tell to be the run's or TIMES's. `$DROP`, `$DROPGLOBAL` and `$DROPLOCAL` are translated (G120: `$DROP` takes only the scoped value of the file that holds the line), and `$IF a==b` is one function for the reader and the checks (G119). A file of the run that sits beside maindrv.mod under a name that is not one of the 257 of the TIMES source is the run's own. Proof so far: unit tests; the table equal to GAMS 54.6.1 at the maindrv.mod line on 62 run files (the second reader's runs), and the forms of the third round against 14 more compile-only runs; the same table as the one-line reader on 935 run files of the open models (the v4.9.8 reference sets, `reference/dd`, `reference/templates`, `test/fixtures`, and TIMES_Demo's demo12.run) but for the source's own globals; four crafted run files (demo12_edglob, demo12_oblglob, demo12_qavda, demo12_damloc), which pass layers 1 to 3 from the DD files, both variants, on the integration branch. Merged on 1 Jan 2027; James accepted its new and wider stops (plan-q50).
- 31 Dec 2026: M1.3 change 74a, the first part of the stochastic model:
  the variables. Under %STAGES% exactly YES at maindrv.mod L66 (as L33-35
  leave it: STAGES YES in any case, or SPINES YES), mod_vars.mod L15-87 (v4.9.8)
  declares VAS_X(..., WW) where a deterministic run declares VAR_X
  (`mod_vars_stc!`, `src/ext/stc/mod_vars.jl`, called when the model object
  is made). With these declarations and
  the SOW tags of change 73, the model generated from GAMS's pre-solve dump
  has GAMS's rows, right-hand sides, coefficients and column names in every
  equation family of demo12_stc, stc3, stclam and stcext, both variants,
  but three things: the objective (eqobj.mod), the bounds, and the
  right-hand side of ESG_COMBAL where the demand is uncertain (S_COM_PROJ,
  eqcombal.mod L109). Those and the uncertain data of demo12_stcmx are the
  next parts. The order of rows and columns is not compared with GAMS. A
  STAGES run is still refused, also when the value keeps its quotes, and
  `generate!` refuses a SENSIS run started from a dump. U33.
- 31 Dec 2026: M1.3 change 74b, the uncertain demand S_COM_PROJ in the
  commodity balance and the peak equation (eqcombal.mod L109-110,
  eqpeak.mod L81-82, v4.9.8; `com_proj_stc`, `src/ext/stc/eq_data.jl`).
  With it every equation family but the objective's has GAMS's rows,
  right-hand sides and coefficients on demo12_stc, stc3, stclam and stcext,
  both variants, from GAMS's pre-solve dump. The objective and the bounds
  are the next parts. A STAGES, SPINES or SENSIS run is still refused; for a
  SENSIS model the two builders called one by one give the demand without the
  factor, which is not GAMS's. The peak line has a unit test and no comparison
  with GAMS. U34.
- 1 Jan 2027: M1.3 change 81: a row whose variables are all fixed and whose
  constant misses by more than 1e-6 stops the run (dynslite.vda L114,
  HOLDFIXED, dynamic timeslices only). GAMS 54.6.1 by default
  (`tolInfeas` not set) stops from 1e-15 on (G134); between the
  two TIMES.jl goes on with a warning that names the row.
  The LP of every public fixture is unchanged.
- 1 Jan 2027: M1.5 change 25: user constraints with VAR_UC not YES
  (eqmain.mod L197-232, equcwrap.mod L13, equserco.mod L112-114): the rows
  EQE_, EQG_ and EQL_UC* without slack variables. Layers 1 to 3 PASS on
  the crafted cases demo12_ucnoslk, demo12_ucnot and demo12_ucyes, both
  variants, from the DD files against their references (24 PASS lines per
  case, no FAIL).
- M1.5 change 26 (1 Jan 2027, lane B3): a repair of change 18. The table of
  controls holds the globals STAGES, ABS, CLI, SPOINT and STEPPED that the
  TIMES source sets, so a stochastic run that has no STAGES of its own where
  maindrv.mod is included (dropped after initmty.mod, or initmty.stc loaded by
  hand) is refused, where it went on as a deterministic run. `$SET STAGES
  "YES "`, with a blank, is refused too; each refusal the change touched compares its
  control as the GAMS line it stands for (`$IF` or `$IFI`, with quotes or without); and `sow_tags` keeps the deterministic
  tags for a SENSIS run. No refusal is added. Unit tests; the values equal GAMS 54.6.1's on 62 forms of demo12,
  compile only; of the run files of the open models only the SENSIS and the SPINES case get
  another table (STAGES YES, as GAMS has it).
- 31 Dec 2026: M1.6 change 8: the objective coefficients of VAR_NCAP for
  the reports, COEF_OBJINV, PAR_OBJSAL and, with RPT_OPT('NCAP','1'),
  PAR_OBJCAP and COEF_RTP (rpt_objc.rpt L1-89 and L127-128;
  `src/report/rpt_objc.jl`, `rpt_objc!`). Translated and checked, not yet
  a step of the reports: it follows changes 4, 6 and 7, and the change that
  registers it passes the compile-time facts. Checked on every open
  reference run with `postsolve/` and `final/`, the step applied by hand:
  COEF_OBJINV, MY_ARRAY and VAR_NCAP.M equal `final/` (the same records in
  the same order, EPS in the same places, the values exact), and PAR_OBJSAL
  gives the CST_SALV of `final/` exactly. 198 of 198 runs pass: 98 demo12
  cases and OTCGEN, OTNYC, OTUS9r and TIMES-NZ (Linux). The crafted
  case `demo12_ncapcst` (reference made 1 Jan 2027) is the one that sets
  RPT_OPT('NCAP','1'): there COEF_RTP equals `final/` exactly, which checks
  L25-62. L30, L66-75 and the stops are checked on hand-made states only.
  The function divides by the rule seen on the lines themselves in GAMS
  54.6.1; at L35 GAMS also evaluates entries outside it, and its full
  condition is not known. For an entry outside the rule no value differs
  where it has a divisor; with a zero or absent one (L13, L26, L35) GAMS's
  UNDF goes on into PAR_OBJCAP, COEF_RTP and COEF_OBJINV, where the function has a number or
  no record (docs/m16-plan.md, "Change 8 as built"; G110, G128, U46).
- 1 Jan 2027: M1.3 change 74c, the objective of a stochastic model (STAGES
  YES): the uncertain investment cost (eqobjinv.mod L296-299), the uncertain
  commodity tax (eqobjvar.mod L48) and the stochastic objective (eqobj.mod
  L76-98, L103-125, v4.9.8) in `src/ext/stc/eq_obj.jl`. With it TIMES.jl
  makes every row and column of GAMS's matrix on demo12_stc, stc3, stclam and
  stcext, both variants, at 1e-9 by name; the bounds of the columns are not
  compared yet (change 74d). A STAGES run stays refused.
- 1 Jan 2027: M1.3 change 74d, the bounds of a stochastic model (STAGES
  YES): the uncertain capacity bounds (bnd_set.mod L29-33), the uncertain
  cumulative limits (bnd_cum.mod L9) and the slack variables of the user
  constraints with their uncertain right-hand sides (bnd_ucw.mod L12,
  bnd_ucv.mod L37-54, v4.9.8) in `src/ext/stc/bounds.jl`. The bounds of every
  column of GAMS's matrix match at 1e-9 on demo12_stc, stc3, stcext and
  stclam, both variants. A deterministic model is unchanged: the 67 order
  fingerprints are the same. A STAGES run stays refused.
- 1 Jan 2027: M1.3 change 83. eqdamage.mod L30 (v4.9.8) names the tuple RTC
  inside the loop over RDCUR(R,CUR), so GAMS does not hold it to the loop's
  region (G135): a DAM_COST in a currency that any region discounts in now
  enters RXX (`dam_prep!`, `src/model/eqdamage.jl`). Crafted case
  demo12_damcur: GAMS reference made with CPLEX and HiGHS, both variants;
  layers 1 to 3 pass from the DD files and from GAMS's input dump.
- 1 Jan 2027: M1.3 change 85. Under dynamic timeslices, dynslite.vda L85-86
  (v4.9.8) clear RCS_COMBAL and RCS_COMPRD over BD, so the 'N' records of a
  timeslice turned off stay; `dynslite_reduce!` removed them. A difference in
  layer 1 only: no row, column or right side reads them. Found by the gate of
  the crafted case demo12_abstso, which passes
  layers 1 to 3 with it.
- 1 Jan 2027: M1.3 change 86. In a stepped run, solve.stp L115 (v4.9.8) takes
  the vintages after the step out of V. The dispatching costs (eqobjvar.mod
  L36-39) and the costs on flows tied to capacity (cal_caps.mod L17) in
  `eq_objvar!` did not test it and held terms of later vintages; now they do.
  Found by the gate of the crafted case demo12_absstp, which passes
  layers 1 to 3 in every step with it.
- M1.5 change 27 (1 Jan 2027, lane B3): a run file that sets BENCOST YES, DUMPSOL
  YES or SOLANS YES, or SOLVEDA YES without VDA YES, is refused with a message
  before the solve (m16-q6, m16-g4); until now TIMES.jl went on without one,
  but for the last, which the refusal of VDA already stopped. Each is compared as the GAMS line that reads it, and none
  is refused where GAMS does not read it (a run with no reports; DUMPSOL and
  BENCOST with STAGES YES). Unit tests; the comparisons on GAMS 54.6.1, compile
  only.
- 1 Jan 2027: M1.6 change 16: the damage report (rpt_dam.mod L10-54;
  CST_DAM, DAM_OBJ and the damage items of REG_ACOST, CST_PVC and REG_WOBJ;
  `src/report/rpt_dam.jl`, `rpt_dam!`). Translated and checked, not yet a step
  of the reports. Layer 4 at 1e-6 and at 1e-14 relative on the 20 runs
  of ten damage cases of demo12, %DAMAGE% NO, an empty and an EPS-only DAM_COST
  and a base run's damage data among them, and the new crafted case
  `demo12_rptdam` for the parts of the cost curve the others do not reach.
- 1 Jan 2027: M1.6 change 17: the Veda writer (times2veda.vdd L1-163;
  `src/report/vdwrite.jl`, `write_veda`). Fed with GAMS's own report
  parameters it gives `gdx2veda`'s `.vd`, `.vde` and `.vds` files on the 495
  sets of the crafted cases and the open models there on 1 Jan 2027, without a
  difference; not yet an output of `run_model` (change 18).
- 1 Jan 2027: M1.7 change 2: early retirement in blocks (RCAP_BLK; init_ext.dsc
  L19, prepret.dsc L45-47, L70, L72, L92-95, L120-128), the first
  mixed-integer feature. `run_model` solves such a model with HiGHS to a zero
  relative gap. The crafted case demo12_rcapblk passes layers 1 to 3 against
  its GAMS reference, from the pre-solve dump and from DD files, both variants
  (3,313 rows and 4,626 columns; 8,775 and 9,810), with the same optimum in
  GAMS/CPLEX, GAMS/HiGHS and TIMES.jl.
- 1 Jan 2027: M1.7 change 7: the ABS extension, ancillary balancing services
  (init_ext.abs, prep_ext.abs, coef_ext.abs, mod_vars.abs, equ_ext.abs,
  mod_ext.abs, uc_cap.mod L44-50, eqlducs.vda L60-61; `src/ext/abs/`). A run with
  `$SET ABS YES` is no longer refused. Checked by hand-worked rows and values and
  by solves with HiGHS on three crafted cases, `demo12_abs`, `demo12_abstso` and
  `demo12_absstp`; with no reserve data the LP is that of the run without ABS.
  Against GAMS 54, layers 1 to 3 pass on `demo12_abs` in both variants, from the
  dump and from the DD files. The first gates of the other two failed on faults
  older than the change (M1.3 change 86: `demo12_absstp`, layer 2; M1.3 change 85:
  `demo12_abstso`, layer 1); with the two changes both pass layers 1 to 3. ABS with STAGES YES, DUC YES or
  another VDA value than YES stays refused. The reserve lines of rptlite.rpt
  L172-173 belong to M1.6.
- 2 Jan 2027: M1.6 change 20: the user-constraint marginals of a run with
  VAR_UC not YES (par_uc.rpt L10-29, rptlite.rpt L161-164;
  `src/report/par_uc.jl`, `par_uc_rptlite!`). Translated and checked, not
  yet a step of the reports. Layer 4 at 1e-6 and exact on the 8 runs of
  demo12_ucnoslk, demo12_ucnot, demo12_ucyes and the new crafted case
  `demo12_rptucn`, with both solvers. `demo12_rptucn` passes layers 1 to 3
  from the DD files and from the input dump, both variants. No reference
  proves the order of the three includes; random states run in GAMS do.
- M1.5 change 12 (1 Jan 2027, lane B2): the run option VINTOPT 1, refused
  before. The seven calls of fillvint.gms with arguments (prep_ext.vda L42-43,
  preppm.mod L245-251) are `fillvint!` (`src/prep/fillvint.jl`): each attribute
  of a vintaged process becomes the average of its values at the period and at
  the model year LEAD(T) before it. Both refusals are gone. Checked by unit
  tests worked out by hand, and by layers 1 to 3 against GAMS on the crafted
  case demo12_vintopt1, in both variants.
- M1.5 change 13 (1 Jan 2027, lane B2): the run option WAVER YES, refused
  before. PRC_RESID and COM_PROJ become averages over the years of each period,
  weighted by the discount factors (fillwave.gms, called at coef_ext.vda
  L15-16: `fillwave!`, `src/coef/fillwave.jl`), after prep_ext.vda L63 has
  ended the residual capacities. Both refusals are gone. Checked by unit tests
  worked out by hand, by running the GAMS statements themselves on 400 made-up
  states, and by layers 1 to 3 against GAMS on the crafted case demo12_waver, in
  both variants.
- M1.5 change 17 (1 Jan 2027, lane B2): crafted cases for the twelve run
  options no GAMS reference had set (demo12_optstd, _optscal, _optprep,
  _optsow, _optpath). Every one generates from its DD files and solves with
  HiGHS, with REDUCE as in the case and NO. Three things corrected on the way:
  `SHARELAX no` leaves the relaxation on (`$IF` is case-exact), the words of
  the run title with RUNTIMES, and the cut of the title at 43 places.
  MID_YEAR and VARCOST LIN were compared already, by TIMES-NZ and OTUS9r.
  Against their GAMS references (v4.9.8, made on Linux) layers 1 to 3 pass on
  all five, in both variants, from the DD files and from the dump, and the QA
  logs are equal.
- 1 Jan 2027: M1.3 change 74e, the uncertain data of the equation files in a
  stochastic model (STAGES YES): the macros COEF_AFMX, COM_FRMX and RTCS_FR
  (recurrin.stc L46-49), the SOW index of the shape factor RTP_FFCS, and the
  uncertain damage cost (eqdamage.mod L29, L69, L95, L107, v4.9.8), in
  `src/ext/stc/eq_ext.jl`. The whole LP of demo12_stcmx and
  of the new crafted case demo12_stcdat equals GAMS's in both variants, as those of demo12_stc, stc3, stcext and stclam did before; a random comparison
  of the statements with GAMS 54 has no difference. The second reader found the
  order of addition in 1+RTCS_FR wrong where a share is 0 in one period and not in
  a later one; corrected on 2 Jan 2027, bit for bit equal to GAMS 54 on 352,800
  random values, with a new crafted case, demo12_stczfr: its whole LP equals GAMS's
  in both variants, with the 32 coefficients below 1E-16 that the order leaves in each. demo12_stcdat found
  that cal_nored.red (REDUCE not YES) applies no shape factor to an emission
  flow. A STAGES run stays refused.
- 2 Jan 2027: M1.3 change 74f, the grids in a stochastic model (STAGES YES):
  the variables of powerflo.vda are declared with the SOW index (L209-211,
  v4.9.8), which the rows, the bounds and the costs of the power-flow grid
  needed. The gas grid of gasgrids.vda has no rows in such a run: GAMS clears
  GG_KGF (init_ext.vda L133), confirmed with GAMS 54. New crafted
  cases: demo12_stcgrid (the phase-angle rows) and demo12_stcptdf (the PTDF
  rows); the whole LP of each equals GAMS's in both variants at 1e-9. Some terms
  are in no case (U60). A STAGES run stays refused.
- 2 Jan 2027: M1.3 change 88, no shape factor on an emission flow with REDUCE
  not YES (cal_nored.red L15-19, v4.9.8; D87). `cal_nored!` multiplied by
  1+RTP_FFCX, which GAMS's own text leaves out. New crafted case demo12_ffcx:
  from the DD files and from GAMS's input dump, every step and the whole LP
  equal GAMS's in both variants. GAMS/HiGHS gives 23,968,513.4585 with REDUCE
  off and 23,969,562.5056 with REDUCE YES, and TIMES.jl the same.
- 2 Jan 2027: M1.3 change 91, `%name%` and `%1` put in as GAMS does, in one
  pass from left to right (G183). A STAGES or SPINES run file with its report
  files now compiles to the end, and a SENSIS one no longer compiles reports
  that GAMS skips (rptlite.rpt L134, v4.9.8). Every other run file under
  `reference/dd` compiles to the same data as before. A syntax error in an
  included file now names that file, not the run file.
- 2 Jan 2027: M1.6 change 24: the reports of a mixed-integer run. GAMS 54 gives
  NA for every marginal of a MIP, and the reports made from them are NA; the
  report steps, which stopped there, now give the same records (`src/report/rpt_state.jl`).
  Equal at layer 4 on `demo12_rcapblk` in both variants and with both solvers, and on
  3,000 small random states run through the GAMS lines. New crafted case
  `demo12_rptmip`: its GAMS reference (both variants, both solvers) agrees at layer 4 too, in 11,676 NA
  records of as_run, and in 10,936 (CPLEX) and 10,932 (HiGHS) of reduce_off.
- 2 Jan 2027: M1.7 change 3: gas grids with pressure points (GG_PP;
  gasgrids.vda L30-32, L62-81, L88-93, L106-108, L126, L145-206, v4.9.8), a
  mixed-integer model: the direction of flow VAR_GG_Y is binary, and a
  pipeline with points has the rows EQ_GG_WEYMTX in place of the stepped ones.
  A gas grid in a run that is mixed-integer without points (retirement
  blocks, RCAP_BLK, or GG_PP options alone) is translated too. gasgrids.vda
  itself was run by GAMS on 680 random grids: every data statement agrees at
  1e-12, and every row, column, bound and type at 1e-11 on the 656 grids
  GAMS makes a matrix for. Three faults of change 61 are corrected with it
  (M1.3 change 90). The crafted case demo12_ggpp passes layer 2 at 1e-9, both
  variants, from its DD files. The 67 order fingerprints are unchanged.
- M1.7 change 8 (2 Jan 2027, lane B2): the climate extension, run option CLI
  YES, refused before: its data (ppm_ext.cli, coef_ext.cli), variables, bounds and
  equations (mod_vars.cli, equ_ext.cli) and the climate terms of user constraints
  (uc_cli.mod), v4.9.8, in `src/ext/cli/`. The DD reader now reads a two-index
  TABLE. Checked by running the GAMS statements themselves on 320 made-up states
  (1,359,184 records) and, after the first reading, on 300 more with values that cancel
  (638,104 records), no difference at 1e-12, by rows worked out by hand, and by
  a year-by-year simulation of the climate beside the optimum of demo12_cli.
  demo12_cli, demo12_clifor and demo12_cliuc passed layers 1 to 3 against GAMS in both
  variants, from the dump and from the DD files, before the join with the ABS
  extension and M1.5 changes 26 and 27. On the joined code the six gates give the same result. Still
  refused: CLI with a stochastic or a stepped run, and a damage
  quantity of a climate variable in a run with a damage cost; the climate reports belong to M1.6.
