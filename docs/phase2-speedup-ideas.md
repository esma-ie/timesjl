# Phase 2 speed-up ideas (running list)

For the managing session and the Phase 2 speed-up research session. Started
30 Dec 2026 (James). **These are candidates, not approved work.** Nothing here
starts until the managing session gives it a speed-change number; decisions
are recorded in `docs/decisions.md`. The backlog and the results of changes
already made are in `docs/phase2-notes.md`.

**How to use.** Add ideas as new rows and never reuse an id. The ids (I-01 ...)
are labels for this list only, not change numbers. Status is one of: idea,
needs decision, testing, adopted, dropped (say why).

**Target** (p2-q12, `CLAUDE.md`, "Phase 2 lane"): faster than GAMS for
preprocessing, coefficients and generation together, on one thread, on Linux,
on the middle one of three repeats.

**About the figures.** "Synthetic test" means made-up data run on a 2-cpu
cloud machine on 30 Dec 2026 (Julia 1.12.0, JuMP 1.33.0, DuckDB.jl 2.0.1,
HiGHS.jl 1.29.1). They are not TIMES.jl timings: expect the ranking to hold,
not the exact ratios.

## Open questions for James

Not yet in `docs/decisions.md`; the managing session gives them their ids.

| Question | Recommendation | Status |
| --- | --- | --- |
| **The gate.** The order fingerprints and `p2_identity.jl` compare every coefficient bit for bit. May the integer-array change (I-01) be checked at 1e-9 instead, with the same rows, columns and order? Adding terms in another order can move the last bits. | Yes, for that change only; then new fingerprints and back to bit for bit | open |
| **DuckDB or plain Julia arrays?** | DuckDB to build and check sets and to record provenance; integer arrays to generate terms | open; James leans to DuckDB (30 Dec 2026) |

## Ideas

| Id | Idea | Evidence | Changes the LP? | Status |
| --- | --- | --- | --- | --- |
| I-01 | **Scatter terms from sorted integer columns.** Walk each variable family once and push its terms into rows, instead of searching per row. Start with EQ_COMBAL. | Synthetic test, 7.5 million EQ_COMBAL-shaped terms: 0.12 s, against 4.2 s for typed Dicts keyed by string tuples and 4.2 s for a sorted DuckDB join on one thread. GenX and Temoa work in this direction. | No (last bits may move) | needs decision (the gate) |
| I-02 | **Integer labels in GAMS order, made once at load.** | Alone about 1.5x in the same test (2.8 s), but I-01, I-03 and I-06 depend on it. | No | planned: starts after the Phase 1 release (plan-q7) |
| I-03 | **Build index sets with DuckDB or packed-integer sorts.** | Synthetic test, filter, distinct and sort of 4.0 million records: Sets of string tuples 6.8 s, DuckDB 0.46 s on one thread, keys packed in one UInt64 0.13 s. | No | needs decision (DuckDB) |
| I-04 | **Every DuckDB query that feeds the model has an explicit ORDER BY on label ids.** Never rely on `nextval` for row order; compute ids with a window function. Set one DuckDB thread for the headline timings. | Tulipa's developer guide gives the same warning. | No | idea (a rule, if DuckDB is chosen) |
| I-05 | **Join on equality keys only; expand timeslices from a small lookup afterwards.** Range or overlap joins can explode. | Forum 107615: Tulipa's developer saw join versions crash at about 100,000 rows a table, because most joined rows were then discarded. | No | idea (a rule) |
| I-06 | **Give every column its id before rows are built, with its coefficients stored alongside.** | Needed for I-01 and P2-3. Watch: `getvar!` creates a column only when first used, so columns no row uses must be left out and today's column order kept, or parity breaks. | No, if so | idea |
| I-07 | **Cut what the garbage collector must scan.** Strings and Dicts are walked at every full collection; plain integer columns are not. | Synthetic test, 3 million six-label records: a string-tuple Dict added about 0.1 s to each full collection and held 478 MB; integer columns added nothing measurable and held 96 MB. | No | comes with I-01 and I-02 |
| I-08 | **Try controlled garbage collection:** off within a family, a quick collection between families. | Forum 72619 and 72715: large gains reported, but also out-of-memory failures at the largest size. Old Julia versions. | No | idea; low priority after I-07 |
| I-09 | **Add rows as MOI functions, skipping JuMP's expression layer.** | Synthetic test, random LP with OTCGEN's row, column and term counts: 2.0 s against 3.2 s. So adding the rows to JuMP is a small part of today's time. | No | idea; small gain |
| I-10 | **Hand the whole matrix to HiGHS in one call.** | Same LP: 0.32 s. Outside the timed stretch, which ends at the finished JuMP model. | No | idea, for production runs |
| I-11 | **Do not use direct mode for speed.** | Same LP: 7.2 s against 3.2 s, because rows go to HiGHS one by one. Forum results with other solvers are mixed (72619). | No | idea (a rule); keep direct mode as a memory option |
| I-12 | **One generic regroup function** for any set by any columns, built once and shared, to replace repeated `indexby` maps. | `phase2-notes.md` on `phase2-speed`: `indexby` was 27% of the generation samples on OTCGEN. EIA's BlueSky has one such function. | No | idea |
| I-13 | **Prepare families on several threads, add rows serially in GAMS order** (P2-3). | SpineOpt builds constraints on threads and locks only the add. | No | idea; outside the one-thread headline measure |
| I-14 | **Lift filters out of the loops.** A `$` condition checked innermost still costs work for every rejected combination. | Forum 3034 (a model ported from GAMS) and 107333 (Oscar Dowson's advice to Tulipa). | No | already the rule; audit the remaining cases |
| I-15 | **Update instead of rebuild** when scenarios differ only in costs, bounds or right-hand sides. | Sienna and BlueSky both do this. | No | idea |
| I-16 | **Drop technologies with no path to a demand.** | Temoa's source trace. Compare with REDUCE. | **Yes** | idea; needs solution parity, so outside the present Phase 2 lane |

## Suggested order

1. Answer the two open questions.
2. Prototype I-01 with I-02 and I-06 on EQ_COMBAL, on OTCGEN and TIMES-NZ,
   with I-03 done both ways.
3. If it holds, take the slow steps before generation: `pp_prelv!`,
   `ppmain_flofs!`, `coef_ptr!`.
4. I-12, then I-13.

## Research still to do

- **JuMP-dev videos.** Auckland 2025 and Edinburgh 2026 were reviewed from the
  slides only. Pull the transcripts on a machine that can reach YouTube, and
  keep them out of this repository: commit findings in our own words, with
  talk and time. First, Abel Siqueira, "DuckDB as backend to build
  optimization models in JuMP.jl" (2026), whose slides give no timings:
  [slides](https://jump.dev/assets/jump-dev-workshops/2026/slides_abel.pdf),
  [video](https://youtu.be/8mmYRna_c-U). Then Joaquim Dias Garcia on
  profiling open energy models (2025):
  [slides](https://jump.dev/assets/jump-dev-workshops/2025/talk-joaquim-garcia-energy.pdf),
  [video](https://youtu.be/QgPXOZ3SPUY).
- **C-NEMS**, the community continuation of EIA's BlueSky: no public code
  repository was found on 30 Dec 2026.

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

JuMP forum threads (2017 to 2023, so their timings are old):

- [107333](https://discourse.julialang.org/t/speeding-up-jump-model-creation-with-sets-that-depend-on-other-indexes/107333):
  move filtering out of the JuMP code and into tables.
- [107615](https://discourse.julialang.org/t/help-improving-the-speed-of-a-dataframes-operation/107615):
  a dictionary of indices was about 10 times faster than the DataFrame version.
- [103717](https://discourse.julialang.org/t/conditional-constraint-construction-based-on-input-data-presence-absence-of-set-combinations-in-julia-jump/103717):
  from GAMS to JuMP: long tables, one row per nonzero, grouped to make constraints.
- [72619](https://discourse.julialang.org/t/optimal-model-creation-and-garbage-collection/72619)
  and [72715](https://discourse.julialang.org/t/reducing-time-spent-in-garbage-collection/72715):
  garbage collection during large builds.
- [3034](https://discourse.julialang.org/t/slow-generation-of-a-large-lp-model-in-jump/3034):
  an early energy model ported from GAMS.

JuMP-dev talks 2021 to 2026, the JuMP team's summary:
<https://jump.dev/open-energy-modeling/2024/09/19/open-energy-models/>.

## Log

- 30 Dec 2026: list started (I-01 to I-16, two open questions).
