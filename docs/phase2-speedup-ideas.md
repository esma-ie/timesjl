# Phase 2 speed-up ideas (running list)

For the managing session and the Phase 2 speed-up research session. Started
30 Dec 2026 (James); audited and corrected the same day against the branch
`phase2-speed` and its notes. **These are candidates, not approved work.**
Nothing here starts until the managing session gives it a speed-change number;
decisions are recorded in `docs/decisions.md`. The backlog and the results of
changes already made are in `docs/phase2-notes.md`.

**How to use.** Add ideas as new rows and never reuse an id. The ids (I-01 ...)
are labels for this list only, not change numbers. Status is one of: idea,
needs decision, testing, adopted, dropped (say why).

**Target** (p2-q12, `CLAUDE.md`, "Phase 2 lane"): faster than GAMS for
preprocessing, coefficients and generation together, on one thread, on Linux,
on the middle one of three repeats. From the tag v27.0.0, a `phase2-speed`
change proven identical on every open model may merge to `main` (plan-q33).

**About the figures.** "Synthetic test" means made-up data run on a 2-cpu
cloud machine on 30 Dec 2026 (Julia 1.12.0, JuMP 1.33.0, DuckDB.jl 2.0.1,
HiGHS.jl 1.29.1), by the Claude session that started this list; neither the
research session nor the managing session has rerun them. They are not
TIMES.jl timings: expect the ranking to hold, not the exact ratios. Where a
figure says "on the workstation", it is a synthetic test the plan session
made there the same day, beside other jobs. Measured TIMES.jl times against GAMS are not in this list:
they are published only from Linux runs of GAMS that call no solver
(`CLAUDE.md`, "Solver timings"), and those runs are being made.

## Where the time goes (TIMES.jl's own profiles, provisional)

Shares of TIMES.jl's own time on the open models, on `phase2-speed` before
speed change 21:

- Preprocessing and coefficients are a little over half of the time on
  OTNYC, OTCGEN and OTUS9r; generation is about three quarters on TIMES-NZ.
  Both must fall.
- EQ_COMBAL is 3 to 7% of the stretch on OTNYC, OTCGEN and OTUS9r, and about
  17% on TIMES-NZ.
- Garbage collection was 28 to 34% of the profiled time on the six profiled
  cases.

## Decisions

| Question | Answer | Status |
| --- | --- | --- |
| **p2-q14.** Start a pilot of order-keeping integer labels before M1.7 (an exception to plan-q7 c)? | Recommended yes: on its own branch, one preprocessing step and EQ_COMBAL, then stop and report before anything wider. The wide switch is not part of it. | James, 30 Dec 2026: yes. Lane Q, branch `speed-q/label-pilot`, started the same day |
| **p2-q15.** DuckDB, or plain integer arrays, on the timed path? | Plain integer arrays. DuckDB may still be used for checking and provenance. | James, 30 Dec 2026 |
| **The gate.** The order fingerprints and `p2_identity.jl` compare every coefficient bit for bit. May a later change be checked at 1e-9 instead, with the same rows, columns and order? | Not needed by the pilot, which keeps today's order and today's exact check. Any later change that moves term order, column order or last digits needs its own yes. Asked on 30 Dec 2026 whether 1e-12 should replace the exact check on the generated LP: no, it stays bit for bit. So I-01 has to keep today's term order and order of addition, or ask again with evidence. | James, 30 Dec 2026, by voice in the claude.ai project chat: keep bit for bit |
| **Tolerance for new preprocessing code** (id to come from the managing session). May preprocessing be rewritten on new data structures instead of keeping the faithful loops, and how closely must it match? | James: yes, now that the strict version is kept under a tag; hold 1e-12 everywhere, with no exceptions named in advance, and see what breaks. This is tighter than today's 1e-9 against GAMS and looser than the bit-for-bit check on speed changes. It does not cover the generated LP, which stays bit for bit (the row above). **How the two fit together** (James's choice of two options): each stage is checked separately. (1) Preprocessing: against the strict version at 1e-12. (2) Generation: bit for bit, from one fixed pre-solve state (`p2_identity.jl --from presolve`). (3) The full run from the input dump: 1e-12 on the coefficients, with the same rows, columns and order. A change that does not use the 1e-12 rule keeps today's exact check from the input dump too. The pilot (p2-q14) keeps its exact check. | James, 30 Dec 2026, by voice in the claude.ai project chat. Rule-level: to be confirmed in the managing session's chat before anything relies on it |

## Block timers: the work (I-19)

1. **Rank first, with no source change.** Run `p2_profile.jl --from input
   --data all` on `phase2-speed` as it is now, on OTUS9r, OTCGEN and TIMES-NZ,
   and add its samples up by GAMS block from the line comments. The ranking
   must come from `phase2-speed`, not from the release branch, which has none
   of the speed changes; the 1e-12 baseline (I-18) runs on the release branch.
2. **Time the blocks of the top steps only.** From the profiles in
   `phase2-notes.md` of 26 Dec 2026, by seconds less collection: `pp_prelv`,
   `pp_qack_data`, `ppmain_life`, `ppmain_reduce` and `coef_cpt` on OTUS9r;
   `pp_prelv`, `ppmain_flofs`, `coef_ptr`, `pp_qack_data` and `ppmain_reduce`
   on OTCGEN. These are older than speed change 21, so step 1 may reorder them.
3. **A switch, off by default**, on for development runs. The headline timing
   (p2-q12) runs with the timers off, or their cost is measured and stated.
4. **Checks:** the LP and the state bit for bit with the timers on and off.
5. **31 Jan 2027:** James decides whether they stay.

`coef_ext` led in October (413 s of a 1,163 s coefficient stage on OTUS9r,
`docs/timings.md`, 31 Oct 2026), before the speed changes. The whole
coefficient stage was 43.9 s there under the profiler on 22 Dec 2026, so the
October figure must not set the order of work.

## Ideas

| Id | Idea | Evidence | Changes the LP? | Status |
| --- | --- | --- | --- | --- |
| I-01 | **Scatter terms from sorted integer columns.** Walk each variable family once and push its terms into rows, instead of searching per row. Start with EQ_COMBAL. | Synthetic test, 7.5 million EQ_COMBAL-shaped terms: 0.12 s, against 4.2 s for typed Dicts keyed by string tuples and 4.2 s for a sorted DuckDB join on one thread. GenX and Temoa work in this direction. Hellemo (JuMP-dev 2022, captions) found adding terms to rows step by step the fastest of the ways he compared. | Possibly: last digits, term order and column order | after the pilot; needs the gate question |
| I-02 | **Integer labels in GAMS order, made once at load.** | Alone about 1.5x in the same test (2.8 s), but I-01, I-03 and I-06 depend on it. On the workstation (synthetic): 1.3x to build with labels hashed as their text, which keeps table order; 3.2x with plain integer hashing, which does not. | **Not if table order is kept.** Otherwise last digits can move: `pp_lvlfs!` sums floats in the order of a set | the pilot (p2-q14), started 30 Dec 2026; the wide switch stays after the Phase 1 release (plan-q7) |
| I-03 | **Build index sets with packed-integer sorts** (DuckDB not on the timed path, p2-q15). | Synthetic test, filter, distinct and sort of 4.0 million records: Sets of string tuples 6.8 s, DuckDB 0.46 s on one thread, keys packed in one UInt64 0.13 s. | Only if a set's stored order changes (as I-02) | after the pilot |
| I-04 | **Every DuckDB query that feeds a check has an explicit ORDER BY on label ids.** Never rely on `nextval` for row order; compute ids with a window function. | Tulipa's developer guide gives the same warning. | No | a rule for checking and provenance queries only. ORDER BY does not fix the order in which SQL adds numbers up |
| I-05 | **Join on equality keys only; expand timeslices from a small lookup afterwards.** Range or overlap joins can explode. | Forum 107615: Tulipa's developer saw join versions crash at about 100,000 rows a table, because most joined rows were then discarded. These were DataFrames joins, not DuckDB. | No | idea (a rule) |
| I-06 | **Give every column its id before rows are built, with its coefficients stored alongside.** | Needed for I-01 and P2-3. Watch: `getvar!` creates a column only when first used. | No, if columns no row uses are left out **and** columns keep today's first-use order. An EPS coefficient creates its column; an exact zero does not | idea |
| I-07 | **Cut what the garbage collector must scan.** Strings and Dicts are walked at every full collection; plain integer columns are not. | Synthetic test, 3 million six-label records: a string-tuple Dict added about 0.1 s to each full collection and held 478 MB; integer columns added nothing measurable and held 96 MB. `phase2-notes.md` puts collection at about a third of generation time. | No | comes with I-01 and I-02 |
| I-08 | **Try controlled garbage collection:** settings first (no source change), then off within a family with a quick collection between families. | Forum 72619 and 72715: large gains reported, but also out-of-memory failures at the largest size. Old Julia versions. | No | measure early (p2-q18): collection is a large share of the profiled time. Bound memory on small machines. A run with extra collector threads is reported apart from the one-thread headline |
| I-09 | **Add rows as MOI functions, skipping JuMP's expression layer.** | Synthetic test, random LP with OTCGEN's row, column and term counts: 2.0 s against 3.2 s. So adding the rows to JuMP is a small part of today's time. | No | idea; small gain |
| I-10 | **Hand the whole matrix to the solver in one call.** | Same LP: 0.32 s. Outside the timed stretch, which ends at the finished JuMP model. | No | idea, for production runs |
| I-11 | **Do not use direct mode for speed.** | Same LP: 7.2 s against 3.2 s, because rows go to HiGHS one by one. Forum results with other solvers are mixed (72619). | No | idea (a rule); keep direct mode as a memory option |
| I-12 | **One generic regroup function** for any set by any columns, built once and shared, to replace repeated `indexby` maps. | `phase2-notes.md` on `phase2-speed`: `indexby` was 27% of the generation samples on OTCGEN; about a third in the profile of 29 Dec 2026, collection included. The same maps are written out up to 14 times in the source. EIA's BlueSky has one such function. | No | started 30 Dec 2026 (p2-q17, lane P) |
| I-13 | **Prepare families on several threads, add rows serially in GAMS order** (P2-3). | SpineOpt builds constraints on threads and locks only the add. | No | idea; outside the one-thread headline measure. Since speed change 21 a parameter's keys are sorted at their first read: sort them all before threads start |
| I-14 | **Lift filters out of the loops.** A `$` condition checked innermost still costs work for every rejected combination. | Forum 3034 (a model ported from GAMS) and 107333 (Oscar Dowson's advice to Tulipa). | No | already the rule; audit the remaining cases |
| I-15 | **Update instead of rebuild** when scenarios differ only in costs, bounds or right-hand sides. | Sienna and BlueSky both do this. | No | idea |
| I-16 | **Drop technologies with no path to a demand.** | Temoa's source trace. Compare with REDUCE. | **Yes** | outside the Phase 2 lane, which keeps the LP identical |
| I-17 | **Measure with row and column names off.** | Strömer (JuMP-dev 2023, captions): garbage collection from text names was a real problem. `phase2-notes.md` puts names under 1%, but without their share of collection. | Names only | idea (added 30 Dec 2026); a measurement with a trial change that is not kept. Parity checks need the names |
| I-18 | **Report the size of every miss, not only pass or fail:** for each symbol, the worst relative and the worst absolute difference, with its key. A rounding wobble (about 1e-13) then looks different from a logic error (about 1e-3). | `compare_symbol` (`src/reference/compare.jl`) already takes `rtol` and `atol`; the defaults are 1e-9 and 0. Run today's strict code against GAMS at 1e-12 first: whatever fails there is not caused by new code. Values that cancel to near zero may need a small `atol` (1e-15 suggested, not decided); EPS against absent stays exact. | No | idea (James, 30 Dec 2026); a change to the checking tools only |
| I-19 | **Block timers inside the slow steps**, one level below today's step timings: seconds, bytes and collection time for each GAMS block, named by the line range already in the code's comments (`# L27-33: ...`). Never inside a per-row loop. | `p2_timing.jl --from input` already times each step of `PRESOLVE_STEPS` and each statement of `generate!`, and `p2_profile.jl` samples line by line. What is missing is time and bytes per block within a step. GAMS's side comes from the profile of its pre-solve run, which calls no solver. | No | wanted by James (30 Dec 2026): on for development runs until 31 Jan 2027, then decide whether to remove them. Needs a change number and file claims from the managing session |

## Suggested order

0. Before any preprocessing rewrite that changes the order of sums: the
   baseline at 1e-12 (I-18). For the strict version use `release-27.0`, then the
   tag v27.0.0; `faithful-2026-11-27` is older than the move to TIMES v4.9.8.
1. Measurements: garbage collection settings (I-08, no source change); names
   off (I-17, a small trial change in `getvar!` and `addeq!`, not kept).
2. I-12, shared lookup maps.
3. The pilot (p2-q14): I-02 with table order kept, on one preprocessing step
   and EQ_COMBAL, timed on OTCGEN, TIMES-NZ and OTUS9r. Suggested step:
   `ppmain_flofs`, which is slow on OTCGEN and holds the order-sensitive sum.
   Stop and report.
4. If it pays: the other slow steps before generation (`ppm_ext_actef`,
   `pp_qack_data`, `coef_ptr`, `coef_ext`) alongside I-01, I-03 and I-06.
   `pp_prelv` stays off limits (speed changes 9 and 12 were reverted,
   plan-q24).
5. I-13.

## Sources

Code read on 30 Dec 2026, in the parts that hold and move data:
[Tulipa](https://github.com/TulipaEnergy/TulipaEnergyModel.jl),
[Sienna](https://github.com/NREL-Sienna/PowerSimulations.jl),
[GenX](https://github.com/GenXProject/GenX.jl),
[Calliope](https://github.com/calliope-project/calliope),
[Temoa](https://github.com/TemoaProject/temoa),
[BlueSky](https://github.com/EIAgov/BlueSky),
[NEMS](https://github.com/EIAgov/NEMS),
[NEMO](https://github.com/sei-international/NemoMod.jl); more lightly,
[SpineOpt](https://github.com/spine-tools/SpineOpt.jl),
[GENeSYS-MOD](https://github.com/GENeSYS-MOD/GENeSYS_MOD.jl) and
[SparseVariables](https://github.com/sintefore/SparseVariables.jl).
**C-NEMS**, the community continuation of EIA's BlueSky: no public code
repository was found on 30 Dec 2026.

JuMP forum threads (2017 to 2023, so their timings are old; a search found
nothing newer on data handling):

- [107333](https://discourse.julialang.org/t/speeding-up-jump-model-creation-with-sets-that-depend-on-other-indexes/107333), 2023:
  move filtering out of the JuMP code and into tables.
- [107615](https://discourse.julialang.org/t/help-improving-the-speed-of-a-dataframes-operation/107615), 2023:
  a dictionary of indices was about 10 times faster than the DataFrame
  version; Tulipa's present method comes from a later reply.
- [103717](https://discourse.julialang.org/t/conditional-constraint-construction-based-on-input-data-presence-absence-of-set-combinations-in-julia-jump/103717), 2023:
  from GAMS to JuMP: long tables, one row per nonzero, grouped to make constraints.
- [72619](https://discourse.julialang.org/t/optimal-model-creation-and-garbage-collection/72619)
  and [72715](https://discourse.julialang.org/t/reducing-time-spent-in-garbage-collection/72715), 2021:
  garbage collection during large builds.
- [3034](https://discourse.julialang.org/t/slow-generation-of-a-large-lp-model-in-jump/3034), 2017:
  an early energy model ported from GAMS.

JuMP-dev talks 2021 to 2026, from the JuMP team's summary
(<https://jump.dev/open-energy-modeling/2024/09/19/open-energy-models/>),
the slides, and the auto-generated captions of 12 talks read or searched on
30 Dec 2026 (the slides of those 12 were not all seen):

- 2021, James Foster: sparse parameters for Australia's electricity market
  model were transformed in SQLite, then passed to JuMP as tables.
- 2021, Leonard Goeke: AnyMOD uses DataFrames and SQL-style joins.
- 2022, Lars Hellemo: SparseVariables, for large sparse industrial models.
- 2023, Stefan Strömer (captions): the performance problem was garbage
  collection from text names.
- 2024, Diego Tejada: a further gain after index tables, against Tulipa's own
  earlier version.
- 2026, Abel Siqueira, "DuckDB as backend to build optimization models in
  JuMP.jl" (captions;
  [slides](https://jump.dev/assets/jump-dev-workshops/2026/slides_abel.pdf),
  [video](https://youtu.be/8mmYRna_c-U)): DuckDB and DataFrames build models
  at much the same speed; DuckDB uses less memory; its Julia support is
  limited.
- 2025, Joaquim Dias Garcia on profiling open energy models
  ([slides](https://jump.dev/assets/jump-dev-workshops/2025/talk-joaquim-garcia-energy.pdf),
  [video](https://youtu.be/QgPXOZ3SPUY); captions searched, slides not
  seen): he reports faster model building in Tulipa, GenX and Sienna after
  the JuMP team's work with them, and names `set_string_names_on_creation`
  among the fixes, which supports I-17.

Transcripts and captions stay out of this repository: findings are written
in our own words, with the talk named.

## Log

- 30 Dec 2026: list started (I-01 to I-16, two open questions).
- 30 Dec 2026: audited and corrected; I-17 added; p2-q15 answered; I-12
  started (p2-q17); four lines corrected after the research session's reading.
- 30 Dec 2026, later: James's 1e-12 answer for preprocessing and I-18 added
  from the claude.ai project chat, on top of the version on `daily-2026-12-30`
  (6ec991d).
- 30 Dec 2026, 12:45: James keeps the bit-for-bit check on the generated LP; its
  effect on the 1e-12 rule for preprocessing noted.
- 30 Dec 2026, 12:46: James chose to check each stage separately (1e-12 for
  preprocessing and the full run, bit for bit for generation).
- 30 Dec 2026, 13:03: I-19 added (block timers, on for development runs until
  31 Jan 2027).
