# Phase 2 notes

Things learnt in Phase 1 that belong to Phase 2 (performance and numerical
robustness). Phase 1 changes none of them unless a parity check needs it.

## Backlog

| # | Item | Raised | Notes |
| --- | --- | --- | --- |
| P2-1 | Tighter solver and parity tolerances | 21 Oct 2026, James (with K1) | 1e-6 is loose for optimality. Run the GAMS references with tighter CPLEX tolerances (feasibility and optimality, e.g. `eprhs`/`epopt` 1e-9) and HiGHS likewise, then tighten the layer-3 cross-evaluation and retire K1's "as feasible as in its own LP" rule (scripts/m11_probe.jl `as_feasible_as`). |
| P2-2 | Coefficient-stage speed | 31 Oct 2026 (M1.2 timings) | On OTNYC (0.5 M rows) the coefficient stage takes 119 s warm against 0.79 s in GAMS on one machine (docs/timings.md); coef_ext, coef_ptr and coef_cpt lead. The same data access as the slow generators (below): string-tuple keys, per-record dictionaries; integer labels and columnar sets would serve both. |
| P2-3 | Multi-threaded equation generation | 31 Oct 2026, James | A JuMP model is built on one thread, so thread the work around it: index construction and coefficient arithmetic per equation family (or region) on separate tasks, each into its own buffer; then add the rows on one thread, or merge the buffers into one triplet matrix for a single hand-off to the solver. Needs the data fixes first (concrete types, integer labels). Details in "Multi-threaded equation generation (P2-3)" below. |
| P2-4 | GPU solving (NVIDIA cuOpt) | 9 Nov 2026, James | cuOpt 26.10 through cuOpt.jl: PDLP and barrier on the GPU, with crossover. In Phase 1 an informational lane only (`scripts/cuopt/`): layer 3 with pinned methods on the public fixtures, nightly on a GitHub T4 runner (`.github/workflows/nightly-gpu.yml`) and in WSL2 on James's workstation (Quadro RTX 4000, 8 GB). Questions for Phase 2: on which models and with which method cuOpt reaches 1e-6 parity faster than HiGHS (OTUS9r first: HiGHS does not solve it in reasonable time, docs/m13-plan.md finding 20b-4), and whether barrier's factorisation fits in GPU memory on the largest models. |
| P2-5 | Schemas for data and equations (Pandera, mathspec): **provisional** | 10 Nov 2026, James | To be confirmed by James before any work starts. Three small pilots, one PR each, none touching generation before M1.7: (a) a schema for every dump symbol, generated from the GAMS declarations `src/dd/compile.jl` parses, checked with Pandera where `gdx2arrow.py` writes the dump; (b) a format 2 dump with integer-coded labels, read without string-tuple keys (serves P2-2 and P2-3); (c) mathspec YAML for `EQ_ACTFLO` and `EQ_COMBAL`, typeset beside Part II and checked against the rows TIMES.jl generates. Details in "Schemas for data and equations (P2-5)" below. |
| P2-6 | The speed target: model generation within 5x GAMS, warm | 17 Nov 2026, James (moved from M1.7) | Preprocessing to solver hand-off no worse than 5x GAMS on one machine, warm. Where it stood when it moved (the ratios, to GAMS's CPLEX runs, are in `esma-ie/timesjl-unpublished`; #184 d6): preprocessing 13 Nov 2026 (docs/timings.md), model generation on OTCGEN (issue #116); the coefficient stage the furthest off (P2-2). P2-2 and P2-3 are the route to it. James, 26 Nov 2026: Phase 2 is complete when this target is met, aimed for Wednesday 2 Dec 2026, "while aiming for 5x faster than GAMS"; the speed work runs alongside the rest of Phase 1, limited to changes that leave the generated LP identical (CLAUDE.md, "Phase 2 lane"). James, 27 Nov 2026 (p2-q1 to p2-q4): the target holds for every open model, TIMES-NZ steady and OTCGEN first; the timed stretch ends at the finished JuMP model; where a model has no GAMS/HiGHS run, GAMS's generation time is taken from its CONVERT run plus its pre-solve run (no solver timed), the method stated; the work starts with change 0, which changes no LP: a bit-for-bit identity check of the LP and of the pre-solve state, a timing script and a warm profile. James, 27 Nov 2026 (#208 d1 to d3): the target covers preprocessing, coefficients and generation together, each stage also reported alone; it is timed on one thread, with the data already in memory (the read time recorded beside it). The first measurement (below, "Change 0") is of the generation step alone and includes the read. |
| P2-7 | Large high-resolution runs as the test bed for model generation and writing to memory | 26 Nov 2026, James | The OTAI scenarios (local only until the model is published; docs/test-models.md) are this test bed: use them to measure and speed up model generation and the build of the model in memory (P2-2, P2-3; direct mode, "Memory" below). Their figures stay on the local board until publication. |

## Model generation: where the time goes (21 Oct 2026)

Measured on a local-only model (TIM, 21 Oct 2026;
its figures are not recorded in this repository, CLAUDE.md), with GAMS on
James's machine; to be measured again on an open model
(TIMES-NZ, OTUS9r or JRC-EU-TIMES). The findings are about TIMES.jl's own
code and hold for any large model: four generators (eq_combal!,
eq_acteff!, eq_floshr!, eq_capact!) take most of the time, each makes
exactly GAMS's rows, and allocation per row is the clearest symptom.

### Profile of the slow generators (CPU samples)

Two data-handling patterns explain most of the time; neither is in the
equations themselves. Both can be fixed without touching what is generated.

1. **Untyped context caches** (most of eq_combal!'s samples). Each generator
   keeps its index maps in `tm.cache::Dict{String,Any}` (`combal_context`,
   `stg_context`, ...). The value comes back as `Any`, so every field access
   in the inner loops (`x.rs_fr`, `x.varf_of_rtpc`, ... in `cal_fflo!`,
   src/model/eqcombal.jl L121-142) is a dynamic lookup on a NamedTuple of
   about 30 fields, and every result is dynamically dispatched and boxed.
   That is where eq_combal! allocates. Fix: a function barrier or
   a concrete type for each context (a struct, or a typed
   `get!(...)::ContextType`).
2. **Sorting rows into GAMS order** (a large share of eq_acteff!,
   eq_floshr! and eq_capact!).
   `gams_sort!` (src/model/gams_data.jl L333-338) sorts string tuples with
   `by = k -> ntuple(i -> rank(k[i]))`; `sort!` calls `by` on every
   comparison, and `rank` lowercases (allocates) each label and looks it up
   in `Dict{String,Int}`: O(n log n) times N string allocations and hashes.
   Fix: map each key once to integer ranks (a `Vector{NTuple{N,Int32}}`) and
   sort that, or keep labels interned as integers throughout (below).

Smaller, everywhere:

3. **String-tuple keys.** Variables are looked up by `NTuple{6,String}` in
   `getvar!` (src/model/mod_vars.jl L159-172): each lookup hashes six
   strings; every parameter value read (`gv`) and every set test hashes
   tuples of strings too. Interning labels as integers (the GDX UEL index)
   at load would make keys bit-tuples, hashing cheap and sorting trivial.
4. **Names.** Every variable and constraint gets a string name
   (`colname`, `@variable base_name`, `addeq!`) for the parity checks; in
   production runs names can be off (`set_string_names_on_creation`), with
   a name map kept outside JuMP for parity mode.
5. **Per-row temporaries.** `gconstraint!` builds a `Dict{VariableRef,Float64}`
   for every row to apply the GAMS rule that rows whose terms cancel are not
   generated (`_all_cancel`), and `JuMP.@constraint(lhs == rhs)` builds a
   new expression from `lhs - rhs`. A single pass on a canonicalised
   expression would do both.
6. **Lazy dump reads inside generators.** The first generator to use a set
   or parameter reads it from Arrow (`read_symbol`), so read time lands in
   whichever generator comes first (usually eq_combal!). Phase 2 can load once, in columnar form, with integer labels.

## Change 0: the measuring tools and the first profile on open models (27 Nov 2026)

Three scripts, none of which changes the LP (James, 27 Nov 2026, p2-q1):

| Script | What it does |
| --- | --- |
| `scripts/p2_identity.jl` | The identity gate of every speed change. It writes a fingerprint of the generated LP (rows, columns, their order, the order of the terms, every coefficient, bound and right-hand side, bit for bit; one hash per equation family) and of the pre-solve state, and `--check` compares a new build with a stored one and names the part that differs. `test/unit/test_p2_identity.jl` proves it on demo12: one coefficient moved to the next Float64, 0.0 against -0.0, one bound, two rows swapped, each gives another fingerprint. |
| `scripts/p2_timing.jl` | Warm generation time, repeated, on a set number of threads, beside GAMS's generation time: `resGen` of the GAMS/HiGHS run where the reference has one, else of the CONVERT run (p2-q3). It opens the CONVERT, pre-solve and GAMS/HiGHS runs only; no run of CPLEX or another Restricted Solver is read. |
| `scripts/p2_profile.jl` | A warm CPU profile of one build, `generate!` statement by statement; with `--from input` (lever 3, 22 Dec 2026) also TIMES.jl's own preprocessing and coefficients, step by step, with the samples split by stage. |

**First measurement: the generation step only, one thread, provisional.**
The 5x target covers preprocessing, coefficients and generation together,
on one thread (James, 27 Nov 2026, #208 d1 and d2), so these are not P2-6
results. Conditions: `reduce_off`,
from GAMS's pre-solve dump, Julia 1.13.2 on one thread, warmed on demo12 only
(code only the large model reaches is compiled inside the first repeat), two
repeats on OTCGEN and one on TIMES-NZ, other Julia processes running on the
machine, not started through the run pool. TIMES.jl's time includes reading
the dump from Arrow; GAMS's does not (to be taken out of the timed stretch:
#208 d3). GAMS 54.6.1, TIMES v4.9.7,
reference of 30 Oct 2026, `threads=12`.

| | OTCGEN-gc_ref | TIMES-NZ-steady-v308 |
| --- | --- | --- |
| Rows / columns | 1,257,132 / 1,507,223 | 1,408,361 / 1,299,224 |
| TIMES.jl `generate!`, warm | 686 s (the lower of 709 and 686) | 627 s (one build) |
| GAMS generation (`resGen`) | 20.2 s (CONVERT run) | 11.4 s (GAMS/HiGHS run) |
| Ratio, generation step only | about 34 | about 55 |
| Allocated | 338 GiB | 384 GiB |
| Garbage collection | 207 s | 162 s |
| `eq_combal!` | 59% | 91% |
| `eq_peak!` | 25% | 1.5% |

Preprocessing and coefficients were not timed on these two models (the
script does it with `--from input`).

**Where the time goes.** One function, `cal_ire!` (`src/model/eqcombal.jl`),
holds 59% of the samples on OTCGEN and 78% on TIMES-NZ. Two causes:

1. **An untyped context.** `combal_context` is fetched from
   `tm.cache::Dict{String,Any}`, so the compiler does not know its type and
   every `x.field` in the loops is looked up at run time and allocates:
   `getproperty` alone is 42 to 45% of the samples and most of the memory.
2. **A loop that almost always misses.** For every commodity-balance row the
   auxiliary-flows loop walks every RPC_IRE entry of the region and its
   timeslices and probes IRE_FLOSUM, which has 1,248 records on OTCGEN and
   28 on TIMES-NZ. `eq_combal!` calls it twice per row, `eq_peak!` three
   times.

Smaller shares: Dict and Set lookups on string tuples 10 to 17%, reading the
dump 2 to 8%, building JuMP expressions 4 to 6%, adding columns 3 to 5%,
hashing strings 2 to 4%, row and column names under 1%, sorting under 0.1%.

**Order of the changes** (each one commit, gated by `p2_identity.jl --check`
on demo12, OTCGEN and TIMES-NZ, then timed):

1. Typed contexts (a function barrier): no arithmetic or order can change.
2. An index of IRE_FLOSUM for the auxiliary-flows loop, its hits replayed in
   the present order.
3. The term path (`getvar!` upper-cases the name and builds a key on every
   call; `addterm!` takes its labels as varargs strings).
4. Integer labels (P2-5 pilot b), family by family, if still needed.

The profile's own estimate after changes 1 and 2 is about 10 times GAMS on
both models for the generation step, so integer labels (the largest and
riskiest change) are probably needed to reach 5, and the date of 2 Dec 2026
is at risk. Names stay on for now (p2-q6): they cost under 1% today. Integer
labels are decided when changes 1 and 2 are measured (p2-q7).

Not explained yet: TIMES.jl stores fewer terms than GAMS counts non-zeros on
OTCGEN (6,732,783 against 9,082,086) and TIMES-NZ (5,026,918 against
5,066,303); they are equal on demo12, and layer 2 matched on both models on
23 Nov 2026. The explicit zeros in the CONVERT dump are still to be counted.

## Changes 1 and 2: the commodity balance (27 Nov 2026)

Both in `src/model/eqcombal.jl`, each with the LP bit for bit identical
(`p2_identity.jl --check`) on OTCGEN, TIMES-NZ steady and demo12_off, and
on demo12_mrkx and demo12_bndcst (REDUCE on; demo12_off has no IRE_FLOSUM).

1. **Typed context.** Each user of `combal_context` has an outer method
   that fetches the context and an inner method that takes it as an
   argument, so the compiler knows its type.
2. **An index of IRE_FLOSUM.** `cal_ire!` visits only the entries its row
   can reach. The index is built by walking the original loop once, so the
   order of the terms is the loop's; it was also compared entry by entry
   with the old loop.

Generation step only, one thread, warm, the lower of two repeats;
provisional as above (p2-q5, p2-q8), with other runs on the machine:

| | OTCGEN-gc_ref | TIMES-NZ-steady-v308 |
| --- | --- | --- |
| Before | 686 s, about 34 times GAMS | 627 s, about 55 |
| After change 1 | 216 s, about 10.7 | 102 s, about 8.9 |
| After change 2 | 193 s, about 9.6 | 80 s, about 7.0 |
| Allocated, before and after | 338 and 62 GiB | 384 and 28 GiB |

Nearly all of the gain is change 1. What the profile shows next: the same
untyped access in the objective (`objective_context`) and in `cal_cap!`;
the term path (`getvar!`, `addterm!`), about 30% of the samples; reading
the dump inside generation, 14 to 17%; garbage collection, about a third of
the time.

### The three stages together, after changes 1 and 2 (27 Nov 2026)

The measure of #208 d1 to d3: preprocessing, coefficients and generation,
one thread, from GAMS's input dump with the data in memory
(`p2_timing.jl --from input`), warmed on the model itself, the lower of two
repeats for each stage, through the run pool with other runs on the
machine. Provisional. GAMS's preprocessing and coefficient times are from
the profile of its pre-solve run, the harness's dumps left out.

| Seconds, TIMES.jl / GAMS | OTCGEN-gc_ref | TIMES-NZ-steady-v308 |
| --- | --- | --- |
| Preprocessing | 67.0 / 9.0 | 7.2 / 1.4 |
| Coefficients | 46.2 / 5.2 | 6.3 / 1.3 |
| Generation | 118.9 / 20.2 | 57.6 / 11.4 |
| Together | 232 / 34.4, about 6.7 times | 71 / 14.2, about 5.1 times |

On OTCGEN preprocessing (7.4 times) and the coefficients (8.9 times) are
further from the target than generation (5.9 times): P2-2 is now part of
the route. This path is not `run_model`'s (it starts from GAMS's input
dump, not from DD files).

## Changes 3 to 6: the other generators, the term path, the dump reader (27 Nov 2026)

Sixteen commits, each with the LP bit for bit identical on 65 demo12
fixtures, OTCGEN and TIMES-NZ steady (`p2_identity.jl --check`); the full
suite passes at the end. Stepped and stochastic runs and `demo12_tsoff_disp`
(which the fingerprint script cannot read) rest on the suite alone.

| Change | What |
| --- | --- |
| 3 | The function barrier of change 1 for the objective, `cal_cap!`, `cal_red!`, `eq_ptrans!`, `eq_capact!`, `eq_actflo!`, `eq_peak!`, `eq_stgaux!` and the row loop of the commodity balance |
| 4 | The term path: `addterm!` and `getvar!` specialised on the number of indices, the family looked up typed; a column name built in one allocation; `gset`/`gparam` look the name up as given before upper-casing |
| 5 | Shared empty lists as `get` defaults; the cancellation test `_all_cancel` without a Dict per row |
| 6 | The dump reader (`src/reference/dump.jl`): each Arrow column converted in its own function, and one String kept per distinct label of a symbol. Not in the change's brief; it changes no type or value of the records |

The three stages together, the measure of #208 d1 to d3 (one thread, data
in memory, the lowest of three warm repeats per stage, through the run
pool with the other model's run beside it; GAMS as in the table above):

| Seconds, TIMES.jl / GAMS | OTCGEN-gc_ref | TIMES-NZ-steady-v308 |
| --- | --- | --- |
| Preprocessing | 51.8 / 9.0 | 6.1 / 1.4 |
| Coefficients | 38.1 / 5.2 | 6.8 / 1.3 |
| Generation | 51.6 / 20.2 | 21.6 / 11.4 |
| Together | 141 / 34.4, about 4.1 times | 34 / 14.2, about 2.4 times |
| Whole builds | 144 to 152 s, 4.2 to 4.4 times | about 39 s, 2.7 to 2.8 times |

The other open models of the core tier, the same measure (OTUS9r two
repeats, the others three; `reduce_off`):

| | Rows | TIMES.jl, three stages | GAMS | Ratio | Generation alone |
| --- | --- | --- | --- | --- | --- |
| OTUS9r-reference | 2,174,010 | 253 s (whole builds 257 and 269 s) | 59.8 s | about 4.2 | 3.1 |
| OTNYC-s1_nyc_ref | 504,698 | about 39 s | 10.9 s | about 3.5 | 2.8 |
| TIMES_Demo-demo12 | 8,695 | 0.4 s | 0.17 s | about 2.4 (GAMS on a 16 ms clock) | 1.2 |

All five are inside the 5x target on this path, which starts from GAMS's
input dump and is not `run_model`'s: OTCGEN and OTUS9r with little margin.
Still to measure: the path from DD files, the REDUCE-on variants and the
milestone-tier scenarios.
On OTCGEN preprocessing (5.7 times) and the coefficients (7.3 times) are
now the stages furthest from GAMS; neither has had a speed change of its
own (P2-2).

What is left in generation, from the profile after the last change:
building the incidence maps (`indexby`, 27% on OTCGEN; the same map is
rebuilt by several generators), loading sets and parameters (18%), hashing
label strings (11%), garbage collection (a third of the time).

## Lever 2: the data in memory (18 Dec 2026)

James fixed the start point of the timed stretch on 18 Dec 2026 (plan-q7 b,
after #208 d3): the data already in memory, read from GAMS's input dump
before the timer. It had never been built. The tables above that say "with
the data in memory" measured the dump read lazily: each set or parameter was
read from its Arrow file inside the first step that used it, and that
reading was in the step's time.

What was built, in the measuring scripts only (nothing in `src/` changes):
`--data` in `scripts/p2_timing.jl`, `p2_profile.jl` and `p2_identity.jl`
(`P2_DATA`, `p2_hold!`, `p2_used` in `p2_identity.jl`). Before the first
timed step the dump's sets and parameters are read and made typed with the
same `gset`/`gparam` a step would call at first use, held under the same
names; the time is recorded beside the stages as `hold_s`, then a full
garbage collection runs. Each repeat holds a fresh copy, so no repeat sees
what an earlier one computed. Aliases, variables, equations and the
harness's `TJL_SOLVEINFO` are not held; a parameter `gparam` refuses (NA or
UNDEF) stays on disk and is named in the record.

What counts as "loaded before the timer" can be read two ways, and both are
built; which one is the start point is a question to James, not decided
here:

| `--data` | Held before the timer | For | Against |
| --- | --- | --- | --- |
| `all` (the scripts' default for timings and profiles) | every set and parameter of the dump | Like GAMS, whose timed stages start with all of the run's data read into its own tables | Also reads what the run never uses; a larger heap, which the garbage collector walks inside the timed steps |
| `used` | the sets and parameters a warm-up build of the same model read | Only what the run needs: the smallest heap | The list comes from a build of the model itself, so not with `--warm-on` |

`--data lazy` keeps the old measure (the default of `p2_identity.jl`, so the
identity gate and the order fingerprints read the dump as every other path
of TIMES.jl does). Records carry `meta.data`; one made before 18 Dec 2026
has no such key and is `lazy`.

Proof (18 Dec 2026, Linux `w1`, Julia 1.13.2; no timing): the generated LP
is the same, bit for bit, whether the data is held or read lazily. On
demo12 from the v4.9.8 reference, `reduce_off` and `as_run`, from the
pre-solve dump and from the input dump (TIMES.jl's own preprocessing and
coefficients), the state and the LP with `--data all` and `--data used`
equal those written with `--data lazy` (`p2_identity.jl --check`); and all
67 public fixtures, generated with their data held, equal
`test/fixtures/order_fingerprints.json`. The open models' identity and the
timings themselves are queued by the managing session.

## Lever 3: preprocessing and coefficients (from 22 Dec 2026)

Approved by James on 22 Dec 2026 ("start lane P on lever 3 now"); the plan
schedules it for 20 to 27 Dec 2026. `all` is the headline data mode, `used`
and `lazy` beside it, from the input dump and from the pre-solve dump
(p2-q10, p2-q11). The LP stays identical, bit for bit
(`p2_identity.jl --check` and the order fingerprints).

**Step 1: the profile of the stages before generation.**
`scripts/p2_profile.jl --from input` (scripts only, nothing in `src/`):
the warm-up and the profiled build are the same function
(`p2_profile_build!`): the steps of `TIMES.PRESOLVE_STEPS` on the input
dump, one by one as `run_model` runs them (`p2_chain!`), then `generate!`
statement by statement. Each stage runs inside its own function
(`p2_stage_prep`, `p2_stage_coef`, `p2_stage_generate`, not inlined), so
every sample's stack names its stage; the stages are those of
`scripts/p2_timing.jl` (prep: the steps after the input, init, prep and
prelv checkpoints; coef: after ppm and coef). The summary adds the samples
by stage with each stage's functions by self and by total time (frames
inside the stage only), and each step's seconds, bytes and collection
time. `--warm-on <fixture>` with `--from input` warms up on the fixture's
input dump. A first version warmed up through `p2_build` and compiled the
profiled build's own closures inside the profile: half of the samples were
compilation outside any stage. With one shared build function, a demo12
profile (input dump, `--data all`, `--delay 0.001`) puts 99.7% of its
samples in a stage.

What demo12 shows (too small to choose from: the open models' profiles
decide the order of the work): prep and coef are 0.23 s and 0.17 s against
0.12 s for generation (one build under the profiler, not a timing). Of
all 351 samples, prep holds 38.5% and coef 35.3%; `gput!` with
`gams_sort!` (src/coef/state.jl, the shared writer, which collects and
sorts the keys on every write) is on the stack in 8.8% (inside prep) and
6.8% (inside coef), about a fifth of the two stages; `eqobjinv_prep!` in
15.7% (inside coef).

**What the open models show** (profiles at `45b0477`, `--from input --data
all`, one thread; seconds under the profiler, not timings; prep / coef /
generate): TIMES-NZ steady 6.6 / 7.9 / 23.9, OTNYC 16.7 / 8.1 / 15.7,
OTCGEN 49.9 / 36.4 / 49.1, OTUS9r 87.6 / 59.1 / 85.3. The shared writer
`gput!` is on the stack in 19.7% (OTCGEN) and 21.0% (OTUS9r) of all
samples, about a third of prep and coef, and `gams_sort!` inside it in
17.5% and 18.7%; its hot form is 7-dimensional (FLO_SUM, COEF_PTRAN). Most
hot lines of the slowest steps are their `gput!` calls. The slowest steps:
OTUS9r `pp_prelv!` and `pp_qack_data!`, OTCGEN `ppmain_flofs!`,
`coef_ptr!` and `ppmain_reduce!`.

**Speed changes 7 and 8: `gams_sort!`** (`src/model/gams_data.jl`,
claimed for lane P on 22 Dec 2026; numbered by the managing session on 22
Dec: 7 is `fde48df`, committed as L3-1, and 8 is `a787b3b`, committed as
L3-2). Change 7 keeps each label's rank in `DumpData` (`rank`, keyed by
the label as written, so a label ranked before costs one lookup and no
lower case); the rank is `uelorder`'s, and every rank is forgotten when
`uelorder` changes size (it only grows: `register_uel!`, tests that add a
label). Change 8 ranks each key as one integer, its ranks side by side (UInt64
when N ranks fit in 64 bits, UInt128 in 128; 11 bits a label on demo12, 12
to 14 on the open models, so the 7-dimensional writes take UInt128), else
the tuples as before. Integers compare as the rank tuples, and `sortperm`
is stable, so the order and the ties (labels that differ only in case) are
those of before. `gams_sort!` now writes to `DumpData` (the rank cache), so
it must not run from concurrent tasks on one model; `gset` and `gparam`
already could not (P2-3).

Proof: an equivalence script, the old `gams_sort!` against the new, on
demo12's and OTCGEN's label lists, N = 1 to 12 (all three paths), with
dense ties (2 or 3 labels and their case variants) on each path, a forced
fallback and the error for an unknown label: 494 cases, 0 differences
(local, `~/git/esma/local/p2-lever3/`); the unit suite; the order check
(67 identical); `p2_identity.jl --check` on demo12 (reduce_off from input,
lazy and `--data all`, and from presolve; as_run from input) against
fingerprints written at `45b0477`: identical. The open models' identity
checks are the managing session's to queue.

demo12, `p2_timing.jl --from input --data all`, 7 warm repeats, minimum,
`45b0477` then `a787b3b` one after the other: prep 0.125 -> 0.110 s, coef
0.114 -> 0.104 s, generation unchanged (0.077 -> 0.078 s). The open
models, where the sort weighs more, are not measured yet.

Left alone on purpose: `Set(keys)` in `gput!` for sets (the members'
iteration order, which some steps follow), and the order in which a
parameter's dictionary is filled or copied (`gvalues`): `gput!` stores
that dictionary as given, and later loops over it (the float sums of
`pp_lvlfs!` among them) follow its history.

**At `a787b3b` on the open models.** The managing session's identity
checks (input and pre-solve dumps of TIMES-NZ steady, OTCGEN, OTNYC and
OTUS9r against main's fingerprints at ae93679): all 8 identical, so
changes 7 and 8 are proved on the open models. The
profiles again (under the profiler, with other jobs on the machine, so
indicative only), prep / coef seconds before and after: OTUS9r 87.6 / 59.1
-> 74.7 / 43.9; OTCGEN 49.9 / 36.4 -> 42.1 / 31.1; TIMES-NZ 6.6 / 7.9 ->
5.7 / 7.1; OTNYC 16.7 / 8.1 -> 15.9 / 8.7. Under `pp_qack_data!`'s
slowest line `gput!` fell from 968 samples to 181; building the filtered
set that `gput!` is given became the larger part (843 samples).

**Speed change 9: `pp_prelv!`, FLO_EMIS by key** (`src/ext/vda/pp_prelv.jl`,
claimed 22 Dec; `31c47e2`, committed as L3-3; numbered by the managing
session on 22 Dec). L80 and L89 of pp_prelv.vda looked
FLO_EMIS up with a 6-label key for every S of ALL_TS, almost all absent.
FLO_EMIS does not change after L78, so it is indexed once by its first
five indexes and each key's S are looked up among its own records. Loops,
order, every write and delete of FLO_SUM and every division (with the
error for a zero PRC_ACTFLO) are unchanged.

**Speed change 12, follow-up to 9** (`9a8a4fa`, `src/ext/vda/pp_prelv.jl`;
numbered by the managing session on 22 Dec). Change 9 is proved on the open
models (identity at `829a971`: 8 of 8 identical) but regressed in speed: on
OTUS9r `pp_prelv!` took 25.2 s under the profiler at `829a971`, against
17.6 s at `a787b3b`. The cause: change 9 built one dictionary per key over
every FLO_EMIS record; building them, and the garbage collections the many
small dictionaries caused afterwards (in the FLO_EMIS loop of L90, which
did not change), cost more than the lookups saved. Change 12 indexes only
the records each loop can read (L80: CG = %PGPRIM%; L89: CG_GRP(R,P,C,COM),
indexed once CG_GRP is set), each key's as a short list scanned for S, the
value read as `gv` reads it. Loops, order, writes, deletes and divisions
are as before. Proof: unit suite, order check (67 identical), demo12
identity; the open models' identity and profiles at `9a8a4fa` are queued.

**Speed changes 10 and 11: `gput_filter!`** (`src/coef/state.jl`, then
its first callers in `src/model/qack_prep.jl`, claimed 22 Dec; 10 is
`26c46e9`, committed as L3-4, and 11 is `829a971`, committed as L3-5).
`gput!(tm, name, filter(pred, gmembers(...)))` builds a filtered set only
for `gput!` to collect and sort it. `gput_filter!` collects the members
that pass and sorts them; the result is the same in any input order,
except among members of equal rank (labels that differ only in case),
where the stable sort keeps its input order: if two neighbours have equal
ranks, it builds the filtered set and calls `gput!` as before. A set's
copy keeps its layout (`Set{T}(s::Set{T})` copies the table), so
`filter(pred, copy(s))` and `filter(pred, s)` visit the same order and
the caller may pass the set itself. Proof: an equivalence script on every
set of demo12's ppm and coef dumps and on sets full of case-variant ties
(1620 cases, equal), the unit suite, the order check, demo12 identity.
Twelve more `gput!(…, filter(…, gmembers(…)))` sites in `src/` could use
it; only those the profiles show are worth the commit.

**Change 12's result, and what is undecided** (managing session, 22 Dec).
At `9a8a4fa` the open models' identity is 8 of 8 identical, but
`pp_prelv!` did not come back down: OTUS9r 27.6 s under the profiler
(17.6 s at `a787b3b`), OTCGEN 11.0 s (6.9 s), and the time outside garbage
collection rose too. In the same profiles `coef_ptr!`'s collection time on
OTUS9r rose from 0.6 s to 7.6 s with its code and allocations unchanged:
collections move between steps, so one step's time in one profile is not
evidence. Timings of `a787b3b` against `9a8a4fa` (OTUS9r and OTCGEN, from
input, `--data all`, 3 warm repeats) are queued for the quiet window. If
they confirm no gain, 9 and 12 are reverted as new commits, which restores
`a787b3b`'s `pp_prelv.jl` (already proved identical). Until then nothing
builds on `pp_prelv.jl`. Changes 13 and 15 are judged the same way: by the
whole preprocessing or coefficient time and by allocations, not by one
step's time in one profile.

**Speed change 13: `ppmain_reduce!`, RTPC's records typed**
(`src/prep/ppmain_reduce.jl`, `82c90d6`). `gset` returns the abstract
`GamsSet` (`Base.return_types(gset, (DumpData, String))`), so a loop over
`gset(...).keys` iterates with no known element type and every operation
in it is dispatched at run time. The VARA loop over RTPC's records was
OTUS9r's hottest line of `ppmain_reduce!` at `829a971` (the loop line
itself 641 samples). The loop now asserts `Vector{NTuple{4,String}}`: the
same records in the same order. Proof: unit suite, order check (67
identical), demo12 identity; the open models' identity and profiles are to
be queued.

**Speed change 14 (number unused): `coef_ptr!` on OTUS9r.** Its two hot
lines at `829a971` are allocations: L189, the copy of PRC_CG made by
`gmembers` (638 samples, all inside the allocation of the copy, that is a
garbage collection set off there), and L133, the growth of COEF_PTRAN's
dictionary (rehash). The first is a collection that would happen
elsewhere if this copy went (the step's collection time moves between
profiles, above); the second can only be cut by sizing the dictionary
first, which changes its layout and so the order of every later loop over
it (not allowed, Q2). No safe clear gain: skipped.

**Speed change 15: `pp_lvlfs!`, its reads typed**
(`src/prep/ppmain_flofs.jl`, `fdd5b1b`). As in 13: `gvalues`, `gmembers`
and `gset` return abstract types (`Dict`, `Set{E} where E`, `GamsSet`), so
every loop of `pp_lvlfs!` ran by run-time dispatch (OTCGEN at `829a971`:
the COEF_PTRAN loop, L215, 117 samples in the line itself). Each read now
asserts its concrete type (FLO_SUM, COEF_PTRAN and STOAL as dictionaries,
RPCS_VAR, RPS_PRCTS and RTP members and FSCK and FSTSL as sets, the keys of
COM, TSLVL and RPCS_VAR as vectors of tuples). Assertions only: Julia
dispatches on the run-time types either way, so every container is built
by the same method, in the same order. The larger cost of the step, the
growth of the levelling sum `acc` (L266, rehash) and the writes of
FLO_SUM, is left alone: sizing them first changes their layout and the
order of later loops. Proof as for 13.

**Second readers' notes, written into the docstrings** (`8d2cbd0`
and `e3b9652`; comments only, no number). `gams_rank`: the
cache assumes `uelorder` only grows, and the caller runs
`gams_rank_check!` (`gams_sort!` does; `gput_filter!` ranks only right
after its own `gams_sort!`). `gput_filter!`: `pred` must be pure (the tie
fallback evaluates it again); a Set's copy keeping its layout is how Julia
1.13.2 works, undocumented, to be checked on a new Julia version.

**Where the time of prep and coef goes, read by collection time (26 Dec
2026, profiles at `8b7ea56`).** The hottest lines of several steps are
the growth of a dictionary (`rehash!`, self time in `GenericMemory`):
`coef_alt.jl` L443 (COEF_CPT, OTUS9r 614 samples), `coef_ptr.jl` L133
(COEF_PTRAN, OTCGEN 634), `ppmain_reduce.jl` L348 (RTPCS_VARF, OTUS9r
577 of 752). These are garbage collections that start at that
allocation, not the line's own cost: each step's own collection time says
so (seconds under the profiler, total / collection): OTUS9r coef_alt 9.35
/ 6.17, ppmain_reduce 11.22 / 5.82; OTCGEN coef_ptr 9.25 / 4.27,
ppmain_flofs 9.70 / 4.36, ppmain_reduce 8.53 / 4.53, eqobjinv_prep 5.94 /
4.44. With `--data all` the live heap is large, so each full collection
is costly, and it lands wherever the allocation that sets it off happens.
Ranked by seconds less collection time, OTUS9r's steps are pp_prelv
19.7, pp_qack_data 7.1, ppmain_life 5.6, ppmain_reduce 5.4, coef_cpt 4.3,
ppmain_tsattr 4.1, prep_ext 3.9, coef_ptr 3.9, coef_alt 3.2; OTCGEN's
pp_prelv 9.5, ppmain_flofs 5.4, coef_ptr 5.0, pp_qack_data 4.9,
ppmain_reduce 4.0. Fewer bytes allocated anywhere means fewer
collections; sizing a dictionary first is not allowed (it changes the
layout, change 14). The copies `gvalues` makes in `src/coef` are small:
`gvalues` (src/coef/state.jl L41) is on the stack in 145 samples on OTUS9r,
spread over its callers, and the largest copies (COEF_PTRAN in coef_ext
L353) are changed and stored afterwards, so they cannot simply go.

**Speed change 16: coef_alt.lin L79 without a copy of COEF_CPT per
currency** (`src/coef/coef_alt.jl`, `53399be`). L79 deleted COEF_CPT's records below
1/512 with a loop over `collect(coef_cpt)` and `delete!`, inside the loop
over G_RCUR: a copy of every record of COEF_CPT for each G_RCUR record
(OTUS9r: 10 records and about 0.9 million COEF_CPT records in GAMS's coef
dump, so about 0.36 GB of copies, 40 bytes a record, of the step's 1.10
GiB). L65-79 run only under a non-empty %CTST% (OBLONG YES, OBJ MOD, ALT
or LIN): of the open models OTUS9r and TIMES-NZ steady (OBLONG YES; 2
records) reach L79; OTCGEN and OTNYC (OBJ AUTO without OBLONG) leave at
L59. The loop also scanned the copy (L448, 145 samples of self time on
OTUS9r). `filter!(pred, coef_cpt)` does the same
deletions without the copy; the scan stays.
`filter!` on a `Dict` (Julia 1.13.2, base/dict.jl L720) visits the filled
slots in ascending order and deletes with `_delete!` at the slot; the old
loop visited the same slots in the same order (iteration of a `Dict` is
by slot) and deleted each by its key, found at the same slot: the same
deletions in the same order, so the dictionary ends in the same state
(slots, keys, values, the count of deleted slots) and every later loop
over it sees the same order. Checked old against new on random
dictionaries that mimic L77-79 (1 to 20 regions, some regions twice for
two currencies, inserts, overwrites and deletions of zeros between the
passes, tombstones before the start): 480 trials, slot bytes, keys,
values, `ndel`, `count`, `maxprobe` and the iteration order equal after
every pass; a predicate changed on purpose is caught in 62 of them
(`~/git/esma/local/p2-lever3/coef_alt_l79_equivalence.jl`). The argument
rests on how `filter!` and iteration of a `Dict` work in Julia 1.13.2 (as
for `gput_filter!`): to be checked again on a new Julia version. demo12
runs two passes (G_RCUR REG1 and REG2) but deletes nothing at L79: with
the `filter!` line disabled, its identity check (reduce_off from input)
is still IDENTICAL, and so is `test_coef_alt.jl` (33 / 33). So demo12 and
the unit tests prove only the path without deletions; the deletions are
proved by the script above and, at scale, by the OTUS9r and TIMES-NZ
identity checks (whether L79 deletes anything on them is not known here).
No open model has a region with two currencies.
Proof: unit suite (36,997 / 36,997), order check (67 identical), demo12
identity (reduce_off from input and presolve, as_run from input, against
fingerprints written at `fdcf818`); the open models' identity and the
OTUS9r profile are to be queued (expected: coef_alt about 0.36 GiB less).

**Speed change 17: FLO_SUM handed from pp_lvlfs.mod to ppmain.mod
L837-838 without storing it in between** (`src/prep/ppmain_flofs.jl`,
`2fb0e3a`; claim granted 26 Dec). `pp_lvlfs!` stored FLO_SUM with `gput!`
(a sort of its 7-dimensional keys) and `ppmain_flofs!` copied it straight
back with `gvalues` for L837-838; at `8b7ea56` on OTCGEN the sort was 117
samples (L275) and the copy 19 (L105). Now `pp_lvlfs!` returns its
dictionary (its own copy made by `gvalues` at its start, never the dump's
object) and `ppmain_flofs!` assigns L837-838 into it and stores it once.
Nothing between pp_lvlfs.mod and L837 reads FLO_SUM (L834-836 read
PRC_ACTFLO, RPC_ACT, COM, RPC_PG, RPCS_VAR, IRE_FLOSUM, RP_IRE, RPC_IRE and
TOP), `copy` of a `Dict` copies its slots as they are (Julia 1.13.2,
base/dict.jl L82-84, L110), and L837-838 only add or overwrite records, so
the keys the skipped sort would have ranked are among those of the sort
after L838 (an unknown label still raises, there). FLO_SUM before the ppm
checkpoint: OTCGEN 0.78 M records at prelv, 2.8 M at ppm; OTUS9r 1.0 M and
1.9 M; demo12 none at prelv, 696 at ppm (so demo12 covers L837-838 adding
records to an empty FLO_SUM). Proof: unit suite (36,997 / 36,997), order
check (67 identical), demo12 identity (reduce_off from input and presolve,
as_run from input, against fingerprints written at `fdcf818`); the open
models' identity and the OTCGEN profile are to be queued.

Not changed, with the claims of 26 Dec: `pp_lvlfs!`'s own copy of FLO_SUM
(L210; it is changed and stored, and may be the dump's object: left for
"sort on first read", Q2 of 26 Dec), its growth and that of the levelling
sum (layout); `ppmain_reduce!` L348 (RTPCS_VARF: mostly a collection on the
growth of the set, 577 of 752 samples on OTUS9r) and the L364 `gput!` loop
(sorts); `pp_qack_data!` (`src/model/qack_prep.jl`): its hot line is the
RTPCS_VARF sort inside `gput_filter!` (L237, change 11), and its other
work is GAMS assignments into new dictionaries or sets (COEF_VNT, RTP),
whose layout a cheaper construction would change.

**Speed changes 9 and 12 reverted (plan-q24, James, 26 Dec 2026).**
`6fa514d` reverts 12 (`9a8a4fa`), then `70622c1` reverts 9 (`31c47e2`), one
commit each. The quiet-window timings of 23 Dec showed no gain from them
in `pp_prelv!` (`src/ext/vda/pp_prelv.jl`). The file is again as it was
before change 9: `git diff a1474a3 HEAD -- src/ext/vda/pp_prelv.jl` is
empty. Numbers 9 and 12 stay retired and are not reused. Proof: unit
suite (36,997 / 36,997), order check (67 identical), demo12 identity
(reduce_off from input and presolve, as_run from input) IDENTICAL to the `fdcf818`
fingerprints; the open models' identity is queued by the managing session.

**Candidate for January 2027 (not built; managing session, 22 Dec 2026):
sort on first read.** `gput!` sorts a symbol's keys into GAMS order on
every write, also when the symbol is written again before anyone reads it
(FLO_SUM three times inside `ppmain_flofs!`) and for every CLEAR. Sorting
only when `.keys` is first read (a `getproperty` on `GamsParam` and
`GamsSet` that sorts and remembers) would drop those sorts. The risk, as
read here: (1) `gput!` stores a parameter's dictionary as given, so the
keys sorted at first read would be those of the dictionary then, not at
the write: any caller that changes the dictionary after `gput!` would
change the stored symbol's records. About 900 call sites would have to be
shown not to (or `gput!` would copy, which costs what it saves). (2) A
`getproperty` on the two hottest types of the generators adds a branch to
every `.keys` read in generation; the speed of generation must be
measured again. (3) Errors move: a label outside the unique-element list
would raise at the first read, not at the write, so a refusal could come
from another step. (4) Ties keep the order of the dictionary at the read.
Worth it after the release, with an audit of the call sites and the
identity checks on every open model.

## Lane Q: preprocessing and coefficients (from 29 Dec 2026)

A second speed lane (plan-q14, plan-q34), on the branch `speed-q/prep-coef` cut from `phase2-speed` at
`2253d53`. Lane P's text above is left as it is.

**Speed change 21: a parameter's keys sorted at their first read** (`55e5c25`,
`src/model/gams_data.jl`; `d5b5c92`, `src/coef/state.jl`; claims of 29 Dec 2026; the "candidate for
January 2027" above, built now on James's word of 29 Dec 2026). `gput!` of a parameter collects the keys
from the dictionary at the write, as before, and no longer sorts them; `GamsParam` has a fourth field,
`pending`, that holds the `DumpData` to sort by, and reading `.keys` sorts the same vector in place, once
(`gams_settle!`). `.values`, `.name`, `length`, `isempty`, `haskey` and `p[key]` do not sort. Sets are
sorted at the write as before, because `gput!` builds their `members` from the sorted keys. Parameters of
0 or 1 keys, and every parameter built with three arguments (dump reads, tests), have nothing pending.

Why the state and the LP are the same: the dictionary is stored as given; the keys are those of the
dictionary at the write, in its iteration order then; the sort at the first read is the same stable
`gams_sort!` on that vector, and a label's rank does not change once it has one (the unique-element list
only grows, new labels after the known ones), so the sorted keys, ties included, are those of a sort at
the write. `p2_identity.jl`'s state fingerprint reads every parameter's keys, so it checks all of them.
What changes: a label outside the unique-element list raises at the first read of the keys (and at each
later read), not at the write, and not at all if the keys are never read (James, 29 Dec 2026); the first
read changes the parameter, so two tasks must not read the keys of one parameter for the first time
together (`src/` has no tasks today; `gams_sort!` had the same rule).

The four risks listed with the January candidate: (1) a dictionary changed after `gput!`: the keys are
collected at the write, so such a change cannot reach them, as before (and on demo12 none happens: 0 of
634 parameter writes, compared by content at the end of `generate!`); (2) the `getproperty`: `.values`
and `.name` compile to the plain field load (`code_llvm`), and `.keys` of a parameter is read 50 times in
all of demo12's `generate!`; (3) the error moves, decided above; (4) ties keep the order of the
dictionary at the write, not at the read.

Evidence before the change (demo12, a census with hooks defined at run time, nothing in `src/` edited):
of 159 parameter writes of two or more records (95,520 records), 137 (72,621 records, 76%) never have
their keys read through `generate!`. In the six open-model profiles at `2253d53` the parameter sort
(`state.jl` L59) is on the stack in 7% to 26% of the samples of prep + coef, part of it collections.

Proof: unit suite 37,024 / 37,024 (27 new tests in `test_coef_state.jl`: the keys equal the sort at the
write, with ties; nothing but `.keys` sorts; the error at the first read; a deep copy), order check (67
identical), demo12 identity (reduce_off from input and presolve, as_run from input) IDENTICAL to the
`fdcf818` fingerprints, after each of the two commits. The open models' identity checks and profiles are
the managing session's to queue.

A cost in generation, for lane P: `GamsParam` is 8 bytes larger, and the generators that box a
`NamedTuple` or closure holding parameters once per row (`cal_stgn!` in `eqcombal.jl` L361, `tpulse` in
`eqobj.jl` L407-408, `uc_flo!` and `uc_com!` in `equserco.jl`) allocate that much more each time: demo12's
`generate!` from the pre-solve dump allocates 113.87 MB against 113.28 MB (0.5%), with 152 more
allocations of 1.39 million (the 16-byte mark of each parameter read from the dump). Sorts of keys first read in `generate!` now happen there, not in prep or coef.

demo12 on `w1` (Ubuntu), one thread, warm, 30 or 40 builds a run, minimum, the commit before (`2253d53`)
and `d5b5c92` run one after the other three times, with other work on the machine (a light measurement,
not a timing of record): prep + coef from the input dump 234.9, 235.7, 233.9 ms before and 219.4, 225.9,
218.7 ms after (about 6% less); `generate!` after them 79.8, 80.7, 79.7 ms before and 82.1, 83.3, 82.9 ms
after (about 3 ms more: the sorts of the keys first read there); the three together about 12 ms of 315
less (4%). `generate!` from the pre-solve dump, where no parameter is pending, so only the `getproperty`
and the larger struct show: 116.1, 116.4, 115.0 ms before and 116.5, 123.8, 114.7 ms after (no
difference beyond the spread; the 123.8 came with the nightly batch starting).

## Lane P: one shared lookup map (I-12, speed change 31, 30 Dec 2026)

`indexby(set, dims)` (src/model/gams_data.jl) now returns the map built at the first call with that
keys vector and those index positions; before, every call built its own. No call site changes.

How often the same map was asked for (a counting copy of `indexby`, one warm build from the input
dump, `--data all`, one thread, `w1`, other work on the machine): demo12, 126 calls in `generate!`
for 84 different maps (42 repeats), 50 calls in preprocessing and coefficients for 39 (11 repeats);
OTCGEN-gc_ref, 156 calls in `generate!` for 92 different maps (64 repeats), 44 before it for 35. The
repeats that weigh are few: RTPCS_VARF by (r,t,p,c) is built five times in one generation (3.6 M
records on OTCGEN), AFS by (r,t,p,bd) five times, RPCS_VAR by (r,p,c) ten times, RTP_VINTYR by
(r,t,p) eight times. The largest single builds, COEF_PTRAN's three maps (3.4 M records), are asked
for once each and gain nothing.

The design, and why. The cache sits behind `indexby` itself, keyed by the keys vector as an object
(its `objectid`, used only when a weak reference in the entry is that very vector) and `dims`:
- not by name: `eq_capact!` builds several different sets named AFS;
- not on the model (`tm.cache`): `indexby` has no model, and every call site would change;
- not a field of the set or parameter: `GamsParam` is closed to this change;
- not `WeakKeyDict`: it hashes a vector by its contents, millions of keys at every lookup;
- the vector's finalizer takes the entry out, so the maps go with the set or parameter (a full
  collection finds the vector dead, the next frees the maps); the finalizer never waits for the lock.
A set or parameter written again (`gput!`, `gput_filter!`) or copied (`deepcopy`, as
scripts/m13_gate.jl copies the data) has a new vector, so a new map; the stepped run's
re-preparation writes through `gput!` (src/model/solve_stp.jl L251-712; the only writes into the
model's tables in `src/` are those of `gput!` and `gput_filter!`, src/coef/state.jl L73, L80, L111),
and the stepped tests (test_stepped.jl, test_solve_stp.jl, test_solve_stp2.jl, test_solve_stplin.jl,
test_solve_stp3.jl) ran under the `check` mode below. A parameter whose sort is pending (speed change 21) is sorted
by the read of `.keys` at the top of `indexby`, before the vector is looked up. The map itself is
built by the loop `indexby` had (`indexby_build`), with no size hint, so its layout and the order of
every list are those of a map built at the call.

What the sharing rests on, and how it was checked:
- No caller changes a map or one of its lists. A scan of all 426 calls in 57 files (the name
  each map is bound to, then every changing call on that name, on a list taken from it, or on the
  name in another file; seven planted changes were all caught by the scan; its hits in other files
  are sets of the same name from `gmembers`), and the two calls with no name (`ire_flosum_index`,
  `uc_nested`) read by hand. No test or script calls `indexby`.
- No keys vector is changed in place once wrapped: the places in `src/` that wrap a vector
  (`GamsSet(r)`, `GamsParam(r)`, `gput!` twice, `gput_filter!`, `afs_capact`, `afs_solve` twice,
  `afsv_solve`, equserco.jl L77, the report state) build, sort, then wrap. The report state's
  records are changed in place by one test; no report code calls `indexby`.
- `TIMESJL_INDEXBY=check` builds a second map at every call that finds one and stops if the two
  differ in content or order (so it sees a change only at a later call for the same map): the whole
  unit suite passes under it (37,540 of 37,540), and so does
  an OTCGEN build from the input dump, whose LP and state are bit for bit those of a build with
  `TIMESJL_INDEXBY=off`.
As a backstop only, a vector whose length, first or last key has changed gets new maps.

Measured (`w1`, Ubuntu, one thread, `p2_timing.jl --from input --data all`, other work on the
machine: light measurements, not timings of record; off is `TIMESJL_INDEXBY=off` on the same commit):

| | off | shared |
| --- | --- | --- |
| demo12 `generate!`, median of 7 warm repeats, two runs each | 86 and 109 ms | 80 and 77 ms |
| demo12 `generate!`, bytes allocated | 74.9 MB | 59.8 MB |
| OTCGEN `generate!`, 1 repeat | 50.1 s (collection 21.1 s) | 46.9 s (21.0 s) |
| OTCGEN `generate!`, 3 repeats | 42.0, 45.3, 53.7 s (14.2, 17.3, 25.3 s) | 46.0, 44.5, 48.3 s (20.2, 17.4, 21.3 s) |
| OTCGEN `generate!`, bytes allocated | 15.42 GiB | 11.65 GiB |
| OTCGEN peak memory of the process, warm-up build and 1 repeat | 13.6 GB | 16.5 GB |
| OTCGEN peak memory of the process, warm-up build and 3 repeats | 19.6 GB | 24.1 GB |
| OTCGEN peak memory, one build and its fingerprint (`p2_identity.jl`, no warm-up build) | 9.5 GB | 9.4 GB (`check`: 10.0 GB) |

Preprocessing and coefficients do not move (their repeats are small). On OTCGEN the time outside
collection falls by about 1.5 s of 28 (27.7 to 29.0 s off, 25.8 to 27.1 s shared), a quarter less
is allocated, and the collection time does not fall. The wall-clock gain on OTCGEN is inside the
spread of these runs; the quiet-window timings decide whether the change pays. The 10 s the counting
run charged to OTCGEN's repeated builds was mostly collections landing on them.

Memory: about 2.9 GB more at the peak (a fifth) in the timing runs, which build the model once to
warm up and then again; none in a process that builds it once (the last row; its peak may sit in the
fingerprinting). The cause is not established. What is known: the maps of a build are now alive
together until the build's sets go, where each generator's maps went with it; and a dropped model's
maps are freed one full collection after the collection that finds the model dead (the finalizer
runs first), so a second build can overlap the first one's maps. Four demo12 builds in one process:
after each model is dropped, one full collection leaves no entry in the table and the model is gone,
with the sharing on as with it off, so the table neither piles up nor keeps a model alive.

## Multi-threaded equation generation (P2-3, 31 Oct 2026)

What can run in parallel:

- **The JuMP model: no.** JuMP models are not thread-safe, and one model
  must be built sequentially on a single thread (JuMP's parallelism
  tutorial, https://jump.dev/JuMP.jl/stable/tutorials/algorithms/parallelism/).
- **Everything before the JuMP call: yes.** Reading sets and parameters,
  building each equation's row domain and term lists, and computing
  coefficients are plain Julia. They can run as separate tasks per equation
  family (eq_combal!, eq_acteff!, eq_floshr!, eq_capact!, ...) or per
  region.
- **The solve: separately.** The solver's own `threads` attribute is set per
  run and is independent of Julia's threads.

Two designs to try:

1. **Parallel prepare, serial add.** Each family fills a typed row buffer
   (row key, column ids, coefficients, sense, right-hand side) on its own
   task. One thread then adds the rows to JuMP in GAMS order. This keeps
   JuMP references and names. The serial add is the floor on the speed-up.
2. **Parallel triplets, one hand-off.** Each task writes (I, J, V) and row
   bounds into its own buffers, using row-id ranges reserved per family.
   The buffers are merged and the whole LP goes to the solver in one call
   (as scripts/m11_large.jl already does with `Highs_passLp`), or is loaded
   through MOI. This removes the serial JuMP add, at the cost of JuMP-level
   modification unless references are rebuilt. It goes with the direct
   mode and triplets items already planned for Phase 2.

Prerequisites:

- Concrete types in the generator contexts and integer labels (above).
  Without them, threads mostly contend on allocation and garbage
  collection.
- Stable column ids before rows are built in parallel. Today `getvar!`
  creates a column on first reference, so column order follows generator
  order. Create all columns first, or reserve id ranges per family, and
  keep the resulting column order identical to today's.
- No shared mutable state across tasks. `tm.cache` and the EPS set
  (`_eps_exprs`) are shared today and would need to become per-task, then
  merged.

Parity and determinism:

- The generated LP must stay identical, so layer-2 matrix parity is the
  gate. The comparison is by name, so row order does not affect it.
  Keep rows in GAMS order (`gams_sort!`) anyway, so solves stay
  reproducible.
- Each coefficient must be computed by the same arithmetic as now. Threads
  change which task computes a coefficient, never the order of operations
  within it: no parallel reductions inside one coefficient.

Measurement:

- Per-stage wall time and allocations at 1, 4, 8 and 12 Julia threads
  (`julia -t N`) on demo12, TIMES-NZ, OTUS9r and JRC-EU-TIMES. The serial
  fraction shows which design pays. Consider `--gcthreads` for the
  allocation-heavy stages.
- Run limits apply (CLAUDE.md): at most 12 threads per run, at most 4 heavy
  runs at a time. Generation and solve run one after the other, so each
  stage can use up to 12.
- Unconfirmed, to check: GAMS appears to generate on one thread. If so, this
  is where TIMES.jl could beat GAMS's generation time rather than only
  match it.

## Schemas for data and equations (P2-5, provisional, 10 Nov 2026)

Provisional: raised by James on 10 Nov 2026 for assessment. No work starts
until he confirms it.

The tools:

- **Pandera** (https://pypi.org/project/pandera/; MIT; Python 3.10+;
  0.35.0, 25 Oct 2026): dataframe schemas (dtypes, value checks, unique
  keys) for pandas, polars and other backends; schemas save to YAML or JSON.
  On polars a LazyFrame gets schema-level checks only, unless
  `PANDERA_VALIDATION_DEPTH=SCHEMA_AND_DATA` is set.
- **mathspec** (https://github.com/energy-models/mathspec; MIT code;
  Python 3.12+; 0.4.0, 22 Oct 2026; alpha, one maintainer, breaking changes
  without deprecation): an LP's dimensions, parameters, variables,
  constraints and objective as YAML, checked for names and dimensions without
  data, and typeset to LaTeX, Typst or Markdown. Fragments compose with
  `merge` and `override` (`adds_to:` adds a term to another fragment's sum).
  It builds no models. Not to be confused with BlockScience's MSML, a
  dynamical-systems tool.
- **Legolas.jl** (https://beacon-biosignals.github.io/Legolas.jl/dev):
  versioned Arrow table schemas in Julia (`name@version` in the file's
  metadata), the Julia counterpart for reading dumps. Licence still to check.

What they are for here:

- **Documentation that fails CI when it drifts.** A generated data
  dictionary of every TIMES set and parameter, and an equation reference per
  family beside Part II, with differences logged in `docs/discrepancies.md`.
- **Speed, indirectly.** Declared types let the loader build concrete,
  columnar containers once, with integer labels: the prerequisites of P2-2
  and P2-3. Production runs will start from DD files (M1.4), not dumps, so
  the gain comes from Julia types generated from the same declarations;
  Pandera guards the reference and parity path only.
- **TIMES-Verify.** A language-neutral contract (data schema plus equation
  spec) that Rust and Python ports, and partners' donated models, can be
  checked against without Julia.

Pilots, one PR each:

1. **Data schemas.** Generate one schema per symbol from the declarations
   (`GSym` in `src/dd/compile.jl`: kind, domain, dimension). Check dumps in
   `gdx2arrow.py` when written and in `src/reference/dump.jl` when read:
   column types; `__sv` codes 0-3, with -0.0 for EPS and NaN for NA/UNDEF;
   every label in `uels.arrow`; domain membership; unique keys; record counts
   against the manifest. CI on public fixtures only. Measure validation time
   on OTUS9r.
2. **Format 2 dump.** `d1`..`dN` as Arrow dictionary-encoded int32 indices
   into `uels.arrow`; the reader keeps the codes and builds no
   `NTuple{N,String}` keys. First check whether UEL index order is the rank
   `gams_sort!` uses. LP-identical: layer 2 at 1e-9 is the gate.
3. **Equation specs.** mathspec YAML for `EQ_ACTFLO` (simple) and
   `EQ_COMBAL` (hard), GAMS names kept; typeset and compared with Part II; a
   CI check that every generated row carries the spec's dimensions and only
   the variables its expression names. Record what mathspec cannot express
   (sets computed in preprocessing, `%VAR%` macros, REDUCE paths, EPS terms).

Rules: every schema is generated from the declarations, never written by
hand, so they stay the single source. No generator reads a schema or spec
before M1.7. Pandera and mathspec are MIT, compatible with
GPL-3.0-or-later. After the pilots: keep, narrow to the data schemas, or
drop.

## Memory

- A large model's memory is mostly the JuMP model with named rows and
  columns, plus the dump caches and index contexts.
- JuMP's cache and the solver's own copy hold the model twice. Direct mode
  (Phase 2) builds the model in the solver once instead of in JuMP's cache
  and again in the solver.
- The parity tools hold whole LPs keyed by name strings
  (`Dict{Tuple{String,String},Float64}`, one entry per coefficient on each
  side); scripts/m11_large.jl splits the check into processes to fit a
  small machine. Interned integer ids would let a large parity check run as
  a single process.

## Solving

- James's GAMS licence has no GAMS/HiGHS; GAMS-side HiGHS references stop at
  the 2,000-row demo limit.
