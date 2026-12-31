# M1.6 reporting and Veda `.vd` output: scope and gate (2 Dec 2026)

Source: TIMES v4.9.8, etsap-TIMES/TIMES_model @ `7064680`. This file holds
what is decided about M1.6 and its gate. The list of changes, one
GAMS file or family each, is under "The changes"; no report code is written
yet. M1.6 started on 27 Nov 2026 with the reference harness
(harness 0.3.10, #208), before the M1.5 gate (James, 27 Nov 2026, m16-q1).

## Decided so far

| When | What | Where |
| --- | --- | --- |
| 12 Nov 2026 | Results for downstream tools come first, in Arrow format v1 (#97): the solution (levels and marginals), then the report parameters, as the default output of every solve. Veda `.vd` files second. | `docs/decisions.md` |
| 27 Nov 2026, m16-q1 | M1.6 may start before the M1.5 gate; its gate still waits for it. | `CLAUDE.md` |
| m16-q2 | The harness change first: a dump of GAMS's solution before its report (`postsolve/`), and the `gdx2veda` output (`vd/`). Built, #208. | `reference/README.md` |
| m16-q3 | `.vd` is compared as parsed values at 1e-6, not as text. | |
| m16-q4 | About four crafted demo12 cases for the report options. | |
| m16-q5 | VALIDATE, PREP_ANS and INTEXT_ONLY move after M1.7. | |
| m16-q6 | BENCOST and the legacy report (`rptmain.rpt`) stay refused. | |
| m16-q7 | An Arrow dump folder is the restart-point format. | `docs/m15-plan.md`, Gate |
| m16-q8 | `.vd`, `.vde` and `.vds` are compared; no `.vdt` is written. | |
| m16-q9 | Stepped, staged stochastic, MACRO and ECB runs have no `postsolve/` dump. | `reference/README.md` |
| m16-q10 | Open: the stochastic `.vd` (`times2veda_stc.vdd`), when the stochastic changes are in. | Open decisions |

## The GAMS code

`maindrv.mod` L120 includes `rptmain.mod` after the solve. Every suite run
file has `VDA YES`, so `rptmain.mod` L17 sets SOLVEDA to 1 and L26 includes
`rptlite.rpt`. Line counts are of v4.9.8.

| File | Lines | Reached by |
| --- | --- | --- |
| rptmain.mod | 47 | every run (the dispatch) |
| solsetv.v3 | 210 | every run (L19) |
| rptlite.rpt, with solsysd.v3 | 173 | every run with VDA YES |
| sol_flo.red | 43 | rptlite.rpt L142-143 |
| sol_ire.rpt | 20 | rptlite.rpt L144 |
| rpt_obj.rpt | 151 | rptlite.rpt L149 |
| cost_ann.rpt | 209 | rptlite.rpt L153 |
| rptmisc.rpt | 279 | rptlite.rpt L156 |
| par_uc.rpt | 29 | rptlite.rpt L161-164, only with VAR_UC not YES |
| rpt_dam.mod | 56 | rptmain.mod L38, when DAM_COST is defined |
| the `rpt_ext` files of the loaded extensions | | rptmain.mod L43 |
| solsetv.v3 FINISHUP | | rptmain.mod L48, with VDA YES |
| wrtbprice.mod | 35 | maindrv.mod L121-122 (%TIMESED%). Translated in M1.3 changes 69 and 69b (L21-25, the damage coefficients; 18 Dec 2026) (`src/prep/elastic.jl`), except L30: SOL_ACFR under ANNCOST LEV reads the report parameter REG_ACOST, refused until M1.6 |
| times2veda.vdd | 163 | `gdx2veda`: what goes into the `.vd` files |

Included by the files above: eqobjvar.rpt (181 lines; rpt_obj.rpt L128, and
cost_ann.rpt L167 unless ANNCOST is LEV), eqobjels.rpt (36; cost_ann.rpt
L179) and rpt_objc.rpt (128; rpt_obj.rpt L151). eqobjinv.rpt, eqobjfix.rpt
and eqobsalv.rpt are included only by the legacy `rptmain.rpt` (L71-73),
which stays refused. The source has no `rpt_ext.vda` or
`rpt_ext.dsc`, so rptmain.mod L43 adds nothing for a Phase 1 run.

Not translated in Phase 1, refused with a message: `rptmain.rpt` (SOLVEDA
YES without VDA; m16-q6), `rpt_ext.ecb` (BENCOST), `rptmain.tm`,
`rpt_ext.msa` and `rpt_ext.mlf` (MACRO), `rpt_ext.cli`, `rpt_ext.ier`,
`atlearn.etl` (ETL). `rptmain.stc` comes with the stochastic changes
(`docs/m13-plan.md`, changes 71 to 76). `dumpsol.mod` (DUMPSOL YES) and
`solputta.ans` (SOLANS YES): refused with a message (m16-g4).

## The changes

One GAMS file or family per commit, each with its own parity check, in the
order GAMS runs them (rptmain.mod, then rptlite.rpt top to bottom), after
the output format and the comparison tool. The line ranges come from the
section comments of the v4.9.8 files; each is fixed when its change reads
the file, before any code is written. "Layer 4" in the last column means:
TIMES.jl's code run on GAMS's `postsolve/`, the symbols named compared with
GAMS's `final/` at 1e-6, on demo12 (fixtures, CI), the crafted cases and the
core tier, REDUCE off and as run.

| # | Change | GAMS (v4.9.8) | Parity check |
| --- | --- | --- | --- |
| 0 | Done, 27 Nov 2026 (#208). The reference: `postsolve/` and `vd/`, harness 0.3.10 | the hook at solve.mod L44; `gdx2veda` with times2veda.vdd (`reference/README.md`) | as checked in #208 |
| 1 | The Arrow v1 solution: levels and marginals of every variable and equation, written by default by every solve (12 Nov 2026; #97), with its layout documented | none (TIMES.jl's own format) | round-trip test; on GAMS's LP the values read back equal the solver's; gate criterion 6 |
| 2 | The layer 4 tool: load `postsolve/` as the state the reports start from (levels, marginals, sets and parameters), run the report code, compare with `final/`; a parser of `.vd`, `.vde`, `.vds` and their comparison at 1e-6 (m16-q3, q8); demo12 fixtures | none | the tool reports every symbol of `final/` that differs from `postsolve/` as "not yet translated": that list is the work list of changes 3 to 14, and it is empty at the gate |
| 3 | The flat sets and descriptions for Veda | rptmain.mod L10-23; solsetv.v3 L9-194 | layer 4: the sets solsetv.v3 fills |
| 4 | Built, 30 Dec 2026 ("Change 4 as built", below); its step is not yet in `RPT_STEPS`. Declarations and what is held for all reports (costs, auxiliary flows, past investments); RPT_OPT and RPT_FLOTS read | rptlite.rpt L10-134; solsysd.v3 | layer 4: the symbols L17-19, L57 and L124-132 assign (RPT_OPT, RNGLIM, SALV_INV, OBJ_VFLO, SYSINV, F_IOSET, COEF_RTP); the declarations against `postsolve/` |
| 5 | Flow levels and marginals, flows substituted by REDUCE put back; trade flows and their auxiliaries: PAR_FLO, PAR_FLOM, PAR_IRE, PAR_IREM | sol_flo.red (43 lines, included twice, rptlite.rpt L142-143); sol_ire.rpt (20) | layer 4; REDUCE off against as run on every model. Needed by change 22 (GDX_IREBND, criterion 11) |
| 6 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 6 as built", below): it waits for four lines of change 4. The objective by component, investment and fixed costs, lump-sum investments with DISCSHIFT | rpt_obj.rpt L1-127 | layer 4 |
| 7 | The objective's variable costs and elastic demand costs | eqobjvar.rpt (181, as included at rpt_obj.rpt L128); rpt_obj.rpt L129-149 | layer 4; demo12_ed for the elastic part |
| 8 | The objective coefficients of VAR_NCAP. The BENCOST part (L90-126) refused (m16-q6) | rpt_objc.rpt L1-89 (rpt_obj.rpt L151) | layer 4 |
| 9 | Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L18-123 | layer 4; demo12_lev and demo12_levstd for ANNCOST LEV |
| 10 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 10 as built", below): it runs after changes 5 to 9. Marginal costs of trade: PAR_IPRIC | cost_ann.rpt L124-161 | layer 4; demo12_mkt (a market process) beside demo12_mrkx (trade between regions). Needed by change 23 (GDX_IPRIC, criterion 11) |
| 11 | Annual variable costs, elastic demand costs by year, regional annual costs (REG_ACOST), salvage values | cost_ann.rpt L163-209; eqobjvar.rpt as included at L167; eqobjels.rpt (36) | layer 4. With it, wrtbprice.mod L30 (SOL_ACFR from REG_ACOST, the base prices under ANNCOST LEV) is translated in `src/prep/elastic.jl` and its refusal removed: a crafted elastic-demand base run with ANNCOST LEV, its base prices against GAMS's |
| 12 | Activities, commodities, process flows, the timeslice options of RPT_OPT, cumulative flows, marginals of dynamic bounds | rptmisc.rpt L13-163 | layer 4; a crafted case with RPT_OPT set |
| 13 | User-constraint levels and marginals, UCMAX | rptmisc.rpt L164-192 | layer 4; the demo12 cases with user constraints |
| 14 | Electricity supply by source, levelized costs, the fall-back of flows to ANNUAL | rptmisc.rpt L194-279 | layer 4 |
| 15 | Aggregation levels, REG_WOBJ, and the clean-up after the reports | rptlite.rpt L157-173; solsetv.v3 L195-210 (rptmain.mod L48) | layer 4: the work list of change 2 is empty for a run without damage costs |
| 16 | The damage report | rpt_dam.mod (56; rptmain.mod L38) | layer 4 on demo12_dam |
| 17 | The Veda writer: `.vd`, `.vde`, `.vds` from the report parameters as times2veda.vdd lists them | times2veda.vdd (163) | gate criterion 2, with the parser of change 2 |
| 18 | The reports as default output of `run_model`: Arrow v1 report parameters and the Veda files; the refusals (rptmain.rpt, DUMPSOL, SOLANS, BENCOST, the MACRO, ETL and extension reports) raised before the solve | rptmain.mod L15, L25, L29-36, L47 | gate criteria 5 and 7 |
| 19 | The report of a stepped run (m16-g2, a) | solve.stp, the statements after its last solve (v4.9.7: L299-301, L325-330), then the reports | demo12_step, step2, step3 against `final/` and `vd/` at 1e-6 |
| 20 | par_uc.rpt, with VAR_UC not YES; after M1.5 translates that option | par_uc.rpt (29; rptlite.rpt L161-164) | layer 4 on M1.5's crafted case |
| 22 | GDX_IREBND: an earlier run's PAR_IRE loaded as trade bounds (moved from M1.5, plan-q26) | init_ext.vda L137-152 (the PAR_IRE part); bnd_ire.vda (39) | criterion 11 (a) and (b) on a crafted base run and follow-up run |
| 23 | GDX_IPRIC: an earlier run's PAR_IPRIC loaded as trade prices (moved from M1.5, plan-q26) | init_ext.vda L137-152 (the PAR_IPRIC part); equ_ext.vda L67 | criterion 11 (a) and (b) on the same pair or its own |
| 21 | Gate close-out: the core and milestone tiers, timings, the evidence table | | the criteria below |

About four crafted cases for the report options (m16-q4) are made with the
changes that need them (4, 12, 14, 20), each with a GAMS reference from the
workstation. Changes 5, 10 and 11 come early in practice if M1.5 waits on
them (m15-g4): they depend on changes 2 and 4 only.

References: layer 4 needs `postsolve/` and `vd/` of a v4.9.8 reference.
On 2 Dec 2026 the workstation's v4.9.8 folder has them for 6 models (12
variants); the v4.9.7 folder has none. The crafted cases and the rest of
the core tier need theirs before changes 3 to 16 can be checked on them.

Report options found by the M1.5 inventory (second pass, 14 Dec 2026,
`scripts/m15_controls.toml`). GAMS reads them and the list above did not
name them. None changes the model or the solve of a deterministic run.
Each is named in the change that holds its lines, translated with a
crafted case or refused with a message:

- PUNITS YES: solsetv.v3 L183-192 fill the set PRC_UNITS and add default
  entries to G_UNCA; change 3 (solsetv.v3 L9-194). No `.vdd` file lists
  either symbol, so they show only in `final/`.
- RPT_TOP YES: solsetv.v3 L204-210 add the attribute PAR_Top and fill
  PAR_TOP (times2veda.vdd L60); change 15 (solsetv.v3 L195-210). If
  translated, it can join the crafted report-options case of criterion 3.
- SOLVEDA 1 set by the run file: rptlite.rpt L10 then keeps its three SOW
  arguments, and a deterministic run writes the SOW-indexed report
  parameters (rpt_dam.mod L11; solsetv.v3 L15-16). rptmain.mod L17 sets
  its own 1 with `$SETLOCAL`, which the files it includes do not see (G62).
  Change 18 covers SOLVEDA YES without VDA, not this value. With SPINES it
  also changes the model (recurrin.stc L96, L163): the stochastic changes
  71 to 76.

Two smaller points. Change 18: BENCOST, DUMPSOL and SOLANS are named
nowhere in `src/` today, so a run file that sets one runs without a word
until that change is in; SUPZERO's class (`none`) rests on the refusals of
SOLANS and of SOLVEDA YES without VDA. Change 4: `run_model` compiles with
SOLVE_NOW NO (`src/run.jl` L211-217), so its compile never reaches the
RPT_OPT data statement of rptlite.rpt L16; and a non-empty SYSPREFIX
(initmty.mod L417, not guarded by GAMS) would change the system labels of
changes 4, 6, 11, 13 and 14.

Flagged, not confirmed from the source yet: whether `final/` shows every
effect of the reports (a symbol the reports fill and clear again leaves no
trace there), and which report statements read the model status that a GDX
file does not hold (`reference/README.md`, "The solution before the
reports"). Both are settled in change 2.

## Change 1 as built (18 Dec 2026)

Every solve `run_model` makes writes the Arrow v1 solution by default
(`write_solution=true`): the level, marginal, bounds and scale of every
variable and equation of the model it solved, in the harness's dump layout
(`reference/python/gdx2arrow.py`, format version 1). The layout, the names and
the units of every column are in `docs/arrow-v1.md` (gate criterion 6).

- One solve: `<out>/solution/`, as since #97 (`write_solution`,
  `src/model/solution.jl`).
- A stepped run: one folder per step, `<out>/steps/<k>/solution/`
  (`write_step_solution`, called from `run_model`'s step hook), with `step`
  and `periods` in each manifest; no `<out>/solution/`. Chosen over one
  folder with the step as a column: each step's folder is a complete dump of
  that step's model in exactly the single-solve layout, so the same reader
  opens it, every symbol keeps GAMS's dimension and domain, and it compares
  with the harness's `steps/<k>/final/` with no conversion. The steps have
  different models (rows over the step's periods), and a step column would be
  an index GAMS does not have; the SOW index of a stochastic run is already a
  domain column of its symbols (`VAS_*`, `ES_*`), so the layout takes it with
  no change. A step's folder holds what the SOLVE of that step leaves
  (solve.mod L37; solve.stp L294, v4.9.8), not solve.stp's statements after
  it (L299-301, L325-330) and not the run's merged point (L286), which
  `solve_stepped!` keeps in memory and which is not written.
- Three small changes to the writer: a family with no record is listed with
  its dimension (its dimension was read from its first record); an =N= row
  gets GAMS's type `nonbinding` (it was `range`; demo12_step3's EQN_BLND);
  and a solver's `-0.0` is written as `0.0`, since `-0.0` is the format's EPS
  (HiGHS gives `-0.0` for about a quarter of demo12's levels and a third of
  its duals).

Checks (`test/unit/test_rpt_solution.jl`): on demo12 REDUCE off and on, from
GAMS's pre-solve fixtures (the LP identical to GAMS's at layer 2), every
record of every variable and equation read back with the harness's reader
equals the solver's value exactly (`JuMP.value`, `JuMP.reduced_cost`,
`JuMP.dual`, the bounds, the special-value codes); the same for every step of
demo12_step, demo12_step2, demo12_step3 and demo12_steplin; `run_model` on
demo12_step from its DD files writes three step folders, each with its
step's rows, columns and objective (GAMS/CPLEX's of that step at 1e-6), and
nothing with `write_solution=false`.

## Change 2 as built (26 Dec 2026)

The layer 4 tool. It translates no GAMS code.

- **The state the reports start from** (`src/report/rpt_state.jl`).
  `postsolve_state(refdir)` reads every symbol of a reference's
  `postsolve/` into a `ReportState`, without loss: each set, parameter,
  variable and equation with its records in GAMS's order, every value column
  with its special-value code, a set's element text, and the manifest entry
  of each symbol, aliases included. It adds what a GDX file does not hold:
  the model and solve status of the run that wrote `postsolve/` (the manifest
  run whose command has `--TJL_POSTSOLVE=1`, its `solveinfo`), which
  rptmisc.rpt L168 reads (`%MODEL_NAME%.MODELSTAT`, the only model attribute
  the report files read), and the `$SET` values of that run's run file
  (`raw/tjl_<run>.run`). The report code reads the state with `rpt_set`,
  `rpt_text`, `rpt_param` and `rpt_attr` (`.L`, `.M`, `.LO`, `.UP`,
  `.SCALE`), with GAMS semantics (`GamsSet`, `GamsParam`), and writes it with
  `rpt_put!`, `rpt_put_attr!` and `rpt_clear!`, which sort the records and
  mark the symbol written. They sort in GAMS's label order (m16-q13 (b)),
  which the dump does not hold (G68): the label table of the reference's
  `raw/tjl_presolve.gdx`, read with GAMS's GDX library (`gdx_label_table`),
  then the 84 labels the report files add, in the order `postsolve/`'s
  records first use them, then the harness's 11 labels (`gams_label_rank`,
  G71): the order as built, the harness's labels last in it. A label of
  `postsolve/`'s label list (`uels.arrow`) in none of these, and a label the
  report code adds (`rpt_label!`), rank after the order as built, outside
  GAMS's order. A reference without that file, or a machine without GAMS, is
  refused. A
  symbol keeps its dimension and domain, so a SOW index (rptmain.stc) is one
  more key column. `RPT_STEPS` lists the translated report code in GAMS's
  order and `run_reports!` runs it; it is empty until change 3.
- **The comparison** (`src/report/layer4.jl`). `layer4(st, finaldir)`
  compares the state after the reports with `final/`, every symbol, and gives
  each a status: `unchanged` (not written, equal), `not_translated` (not
  written, different: the work list of changes 3 to 14, plan row 2), `pass` (written,
  equal), `mismatch` (written, different) or `harness` (`TJL_SOLVEINFO`,
  which the harness sets after the reports; not compared). Equal: the same
  records, the same special values, numbers within 1e-6 relative
  (|x - y| <= rtol * max(|x|, |y|), as layer 1 and the gate scripts; `rtol`
  and `atol` are keywords); an absent parameter entry equal to 0, not to EPS;
  a variable or equation record missing on one side equal to one at its
  type's defaults (G70); every value column of the kind on each side with
  records (a column one side or both lack is a difference); set element
  text equal; an alias aliasing the same set; the records in the same
  order (m16-q13 (b)): each pair of records next to each other in `final/`
  that the state has the other way round is a difference (`:order`), and so
  is a written symbol in another order than `final/`'s that is not sorted in
  the state's label order. Apart from the
  symbols, every pair of records next to each other in `final/` is checked
  against the label order; a pair against it fails the run (`rank_against`),
  and so does a record of `final/` (but `TJL_SOLVEINFO`'s) with a label the
  order as built by `postsolve_state` lacks (`rank_unranked`, `new_labels`),
  a label of `uels.arrow` that no record of `postsolve/` uses and one the
  report code added with `rpt_label!` included, even one at its
  defaults in a symbol that compares equal: GAMS's place for it is not
  known.
  `TJL_SOLVEINFO` alone is the harness's.
- **The Veda files** (`src/report/vdfiles.jl`). `read_veda(dir)` parses the
  `.vd`, `.vde` and `.vds` files `gdx2veda` writes (separator and delimiter
  from the `.vd` header; text as UTF-8, else Latin-1: demo12's `.vde` holds
  the byte 0xA4). `compare_veda(a, b)` compares two runs' files (m16-q3,
  m16-q8): the `.vd` header lines but `ImportID`, its records by attribute and
  every index label (a record on one side only is a difference, whatever its
  value), the values at 1e-6 relative; the `.vde` descriptions and the `.vds`
  memberships as text.
- **The command** (`scripts/layer4.jl`):
  `julia --project=test scripts/layer4.jl <ref>/<model>/<variant> ...`
  loads `postsolve/` (`--check-load`: without loss), runs the reports,
  prints the work list and the mismatches (also with an exact comparison),
  reads `vd/`, and with `--worklist FILE` writes the work list; `--veda
  <dir>` compares TIMES.jl's Veda files with `vd/` (from change 17), and
  `--veda-compare A B` two folders; `--order-proof` measures the label
  order against every symbol of `final/` (`order_proof`). Exit status 1 on
  a mismatch (record order included), a pair of `final/` against the label
  order or a label of `final/` it lacks, a load that is not lossless, Veda files that differ, `--veda` on a
  run without `vd/`, or (`--order-proof`) a pair against the label order, a
  label it lacks or a symbol `rpt_sort!` would not leave in `final/`'s order; with `--gate` also on a work list that is not
  empty.

The work list on demo12 with no report translated: 70 symbols in
`reduce_off`, 72 in `as_run` (also `PAR_FLOM` and `VAR_ACT`), the same at
1e-6 and exact. They are the report parameters (`PAR_*`, `CST_*`, `REG_*`,
`CAP_NEW`, `F_IN`, `F_OUT`, `AGG_OUT`, ...), the sets the reports fill
(`ELE`, `DMD`, `PRE`, `RS`, `NCAP_YES`, ...), what they clear (`AFS`,
`RTPC`, `COEF_VNT`, `RTP_VNTBYR`, `OBJ_YES`, `UNCD1`), four variables
(`VAR_CAP` marginals, `VAR_COMNET`, `VAR_UC` SOLVE_STATUS, `VAR_ACT` in
`as_run`) and the scratch symbols the reports change (`F`, `Z`, `MY_F`,
`FIL`, `FIL2`, `MY_ARRAY`, `MY_TS`, `R_DF`, `OBJVAL_1`, `OBJVAL_2`, ...),
which criterion 1 counts too (m16-g3). The two points flagged above are
settled: `final/` does not show a symbol the reports fill and clear again
(G69: 39 of the 58 symbols the report files on demo12's path clear with
`OPTION CLEAR`, 38 in `as_run`, are empty in both `postsolve/` and `final/`;
the other 19, 20 in `as_run`, are on the work list), so those are checked
only through what they feed; and the model status is the one statement that
reads a model attribute (rptmisc.rpt L168), taken from the manifest.

Checks (`test/unit/test_rpt_layer4.jl`, on hand-made dumps; with
`TIMESJL_LAYER4_REFERENCE` also on GAMS's dumps, w1, 26 Dec 2026):
`postsolve/` of demo12 `reduce_off` and `as_run` read back exactly (1,150
symbols, 128,211 and 108,498 records), directly from the files and through
the report functions, but for 12 scalars whose plain 0 reads as absent (the
same value); a copy of `final/` with one value changed by 1e-5 is reported
(on the work list for a symbol not written, a mismatch for one written), by
1e-7 it is not; the same for a copy of a `.vd` file; GAMS's Veda files
compared with themselves have no difference, and their records equal those
`reference/python/vdparse.py` reads. The label order: the GDX table equals
`gdxdump`'s listing; on the ten core runs (`scripts/layer4.jl --check-load
--order-proof`) every record of `postsolve/` and `final/` is in it and
`rpt_sort!` leaves every symbol of `final/` in its order, so the report
code, which writes through `rpt_sort!`, writes GAMS's order; OTHCOM written
from `final/`'s members passes on OTCGEN gc_ref (CUR before CELC), OTNYC
s1_nyc_ref (CUR before ELC) and OTUS9r reference (USD05 before RNWELC), and
fails (`:order`, and a pair against the label order, for each pair of
records) against a copy of `final/` with its records in reverse order. `scripts/layer4.jl`'s `main`
is tested for its exit status.

## Change 4 as built (30 Dec 2026)

rptlite.rpt L10-134 and solsysd.v3 (`src/report/rptlite.jl`). The lines are
of two kinds, and only one needed new code.

- **Compile time: nothing new.** GAMS compiles the whole run before it runs
  a statement, so what L12-120 declare and the data of their data
  statements are in GAMS's memory before the solve, and `postsolve/` has
  them: SYSUC (27 labels) and SYSUCMAP (16: the first solsysd.v3 call only,
  G83), the alias WW, the data of `$SET RPT_OPT` (L16), PASTCV, RPM, SUCMAP,
  RNGMAP, OBJVAL_1, OBJVAL_2, SYSONE: 97 symbols declared in all (G84).
  TIMES.jl's compile phase (`compile_run`) already reads these lines as GAMS
  does when a compile reaches them (M1.4; M1.3 change 70 for solsysd.v3).
  `run_model` compiles with SOLVE_NOW NO, which skips the report files:
  giving its compile these lines is change 18's.
- **Execution: `rptlite!`**, one function per statement, in GAMS's order:
  `rptlite_opt!` (L17-19: RPT_FLOTS COM sets RPT_OPT FLO.1, the EPS entries
  are removed, FLO.3 gives FLO.1), `rptlite_rnglim!` (L57: RNGLIM, the
  projection of RNGMAP), `rptlite_salv!` (L124: SALV_INV of the past
  investments, with `rpt_ctst` for `(1-0%CTST%)`: initmty.mod L426-430 as
  GAMS resolves them, a run file's own `$SET OBLONG` read before the global
  that L427 sets under OBJ MOD, G85; `ctst(tm)` of the coefficients still
  takes OBJ MOD as OBLONG YES, to be corrected by its own change),
  `rptlite_vflo!`
  (L126-127: OBJ_VFLO), `rptlite_sysinv!` (L128), `rptlite_ioset!` (L130:
  F_IOSET) and L132 (COEF_RTP cleared). None of them reads the SOW arguments
  L10 shifts away, so they are the same for a SOW-indexed report (L10 tests
  the %SOLVEDA% seen inside rptlite.rpt: rptmain.mod L17's `$SETLOCAL` is
  not seen there, G7 and G62; the callers that keep their arguments set it
  with `$SET`). L131 (solsetv.v3 under SENSIS) is not translated:
  `rptlite!` stops when the %SENSIS% seen there is YES (SENSIS YES and
  SPINES not YES, maindrv.mod L33-36; a SENSIS run has no `postsolve/`: the
  reference's `postsolve_skipped`). `rptlite!` has no guard for the callers
  that jump over L12-134 (a fourth argument NO, L11) or for rptmain.mod
  L20-26: that is change 18's wiring.
- **Not registered.** `RPTLITE_STEP` is the entry for `RPT_STEPS`; the file
  does not push it, because `rpt_state.jl` and `test/unit/test_rpt_layer4.jl`
  (which tests that `RPT_STEPS` is empty and runs it on a hand-made dump)
  are not the lane's. It goes after the step of solsetv.v3 (change 3).

Checks. Layer 4 at 1e-6 and exact, with the step registered for the run, on
156 runs with `postsolve/` and `final/`: TIMES_Demo demo12 `reduce_off` and
`as_run` of the v4.9.8 suite reference, and the 77 cases of the crafted
reference set (demo12 itself among them), both variants (a Linux workstation, 30 Dec 2026): 0
mismatches; the 7 symbols written pass on every run; RNGLIM and SYSINV leave
the work list on every run, OBJ_VFLO on demo12_bndcst and demo12_ucattr,
F_IOSET on demo12_bndcst and demo12_mrkx; no symbol joins it. Compile time
(`test/unit/test_rpt_rptlite.jl`, with `TIMESJL_LAYER4_REFERENCE`): the 97
symbols of L12-120, and RPT_OPT's declaration, compiled by TIMES.jl from the
solve run's run file have the kind, dimension, domain and records of
`postsolve/`, on six runs (demo12 both variants, demo12_bndcst, demo12_gg,
demo12_levstd, demo12_alt).
Hand-made dumps (CI): every branch of the seven statements.

L17-19 have two crafted cases of their own, made for this change
(`reference/dd/demo12_rptflots/`: RPT_FLOTS COM and two RPT_OPT entries
entered as 0 under `$ONEPS`; `reference/dd/demo12_rptopt/`:
`$SET RPT_OPT 'FLO.3 1'`), references made on a Linux workstation, 30 Dec 2026.
On both variants of each, `postsolve/` holds RPT_OPT as the data statements
leave it (ACT.9 and FLO.1 EPS; FLO.3 = 1), `rptlite_opt!` gives FLO.1 = 1
alone and FLO.1 = 1 with FLO.3 = 1, and both equal `final/` exactly: L17
and L18 (an EPS entry is removed, G12) on the first, L16 and L19 on the
second. Layer 4 on the four runs: no mismatch, RPT_OPT leaves the work list.

Not exercised by any demo12 reference, so proved by the hand-made dumps
only: L124 (OBJ_SUMS has no PASTMILE year in demo12,
so the statement assigns nothing there; U22), the removals of L126 and L130,
L132 on a COEF_RTP that is not empty, and `rpt_ctst` with a run file that
sets OBLONG (no reference run file does; G85 is from a small GAMS program).

## Change 6 as built (31 Dec 2026)

The objective by component, investment and fixed costs, and the lump-sum
investments with DISCSHIFT: rpt_obj.rpt L1-127, in `src/report/rpt_obj.jl`
(listed in the hub `src/report/report.jl`). L128-149 are change 7 and L151
is change 8.

- **Not a step of the reports yet.** `rpt_obj!` is not in `RPT_STEPS`.
  rpt_obj.rpt is included at rptlite.rpt L149, after four statements of
  change 4 that it relies on: L18 (the EPS entries of RPT_OPT are removed;
  L13 reads RPT_OPT('CAP','9') as "has an entry"), L124 (SALV_INV of the
  past investments), L128 (`SYSINV(SYSUC)$=SYSONE(SYSUC)`, read at L81) and
  L132 (`OPTION CLEAR=COEF_RTP`; L29 assigns COEF_RTP only for processes of
  PRC_CAP). They are not repeated here. On the open references L124
  changes nothing (SALV_INV is the same in `postsolve/` and `final/`), L132
  finds COEF_RTP empty, and L128 only shows in SYSINV. The step
  is registered once change 4 is merged, after its step.
- **The run's compile-time facts are arguments** of `rpt_obj!`: `discshift`
  (%DISCSHIFT%: 0, or 0.5 with MID_YEAR YES), `stages`, `etl`, `vnret`
  (VNRET is defined: early retirements), `capjd` and `capwd` (the OBJ_JD and
  OBJ_WD factors of coef_alt.lin, compiled when OBJ is ALT, LIN or MOD or
  OBLONG is YES), `sysprefix`, and the include's own `prefix` (%1),
  `index2` (%2), `index3` (%3), `label_prefix` (%4) and `var`, with `sow`
  for the members of the set SOW that L18 reads (next point but one).
  MID_YEAR YES gives 0.5 whatever
  DISCSHIFT the run file set (maindrv.mod L71 is a `$SET`), and `etl` is
  for exactly YES (L37 is `$IF`, not `$IFI`). The file reads no run file. How a run's controls are read as GAMS
  compiles them is M1.5 change 18; the caller that registers the step gives
  the facts.
- **The include's arguments are empty when the run file's SOLVEDA is not
  1** (G98; the open references set YES): CAP_NEW, REG_WOBJ and CST_PVP
  have no S prefix and no first index, and L78 and L115 display OBJVAL_1
  and OBJVAL_2. %2 and %3 are independent: rptlite.rpt L149 passes its own
  third argument as %2 and the control variable %SOW% as %3. A run file
  with `$SET SOLVEDA 1` gives %1 = S and %2 = `'1',` with an empty %3
  (SCAP_NEW('1',...), `VAR_OBJ.L` with no SOW index, no display);
  rptmain.stc L85 gives the loop's SOW to both; rptmain.stc L123 gives
  `'1',` and no %3; solve.stc L56, L86 and L125 give the member of ALLSOW
  their loop is at as %2; rpt_ext.ecb L69 and solve.msa L168 give an empty
  %1 and %2. Each has
  its call of `rpt_obj!`; only the first is checked on references, the
  others on hand-made states at most. rpt_obj.rpt has five includes: also
  rptmain.tm L38, rpt_ext.mlf L27 and solprep.msa L21 (the MACRO paths,
  with %5 = 0); at rptmain.tm L38 %4 is empty while L27 reads
  %SYSPREFIX%, hence the two arguments. `rpt_obj!` returns the two pairs through
  its `display` argument, so the proof compares them with GAMS's listing.
- **L18 reads the set SOW as the caller has it** (%STAGES% YES in any case):
  `SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW))` runs over the current members of
  SOW, a dynamic subset of ALLSOW (initsys.mod L109), or over the one member
  a loop over SOW is at. `sow` is that collection of labels. What it must
  hold: at rptmain.stc L85 the loop's member; at rptmain.stc L123 the
  members of SOW that are also in AUXSOW (L122 runs over SOW's own members,
  so it only takes out; AUXSOW is /1/ from stages.stc L17 unless solve.stc
  L47, L73 or L99 changed it); at solve.stc L56 and L86 every WW with
  SW_TSW(WW,t,ALLSOW) for the year t of MIYR_1 (L49, L82), which can differ
  from %2's one label; at solve.stc L125 the loop's ALLSOW alone (L117); at
  rpt_ext.ecb L69 and solve.msa L168 what the statements before left in SOW.
  The solve.stc calls are compiled for the `Yes` of a sensitivity run, so
  they need `stages=true`. `nothing` is only for a run without stages. A GAMS
  54.6.1 program with L18 and these assignments gives the expected values of
  the unit tests (two members with the same WW count its OBJ_SIC twice).
- **What `final/` can prove.** Later report lines write over most of what
  this file writes: NCAP_YES, RTP_OBJ, RTP_NPV, COEF_CRF and PAR_OBJCAP
  (cost_ann.rpt), RTP_CAPVL, UNCD1 and TRACKP (rptmisc.rpt), SYSPLIT, Z, F
  and MY_F, and REG_WOBJ gets its other rows at L137-146. Left as this file
  writes them: CAP_NEW (whole), OBJVAL_1 and OBJVAL_2 (the pair of L113-114),
  and the INVX and FIXX rows of REG_WOBJ. The pair of L76-77 is only in the
  listing. So the proof is: CAP_NEW, OBJVAL_1, OBJVAL_2 and the two REG_WOBJ
  rows against `final/` at 1e-6 (CAP_NEW also exactly, with the same
  records in the same order), and the two displayed pairs against the
  listing at its 7 digits. RTP_OBJ and RTP_NPV are checked only through
  those sums.
- **EPS.** The values are computed with GAMS's EPS arithmetic (`GNum`, G6):
  an investment cost given as EPS gives a LUMPINV record of EPS, and
  INSTCAP can hold EPS too (87 records in each TIMES-NZ run). The first proof run, made without it,
  showed it: 7 to 461 records of CAP_NEW were missing in seven of the eight
  runs of OTCGEN, OTNYC, OTUS9r and TIMES-NZ, none in demo12.
- **The hurdle-rate split depends on RPT_OPT('OBJ','1')** (D68): with the
  option at 0 the hurdle shares are cleared after the first pass of the loop
  of L43-44, so LUMPINV holds the whole cost and INV+ is never written.
  The references confirm that side: in OTCGEN `as_run` 5,096 of the 6,256
  LUMPINV records have a hurdle share above 0, and `final/` holds the
  whole cost for each. The side with the option set is shown by the
  crafted case `demo12_rptobj` (reference made on Linux, 31 Dec 2026):
  CAP_NEW with its INV+, INVX+ and LUMPIX records equals `final/` exactly
  on both variants.
- **GAMS's own check of the fixed costs does not always agree.** L113-114
  compute the fixed costs twice, from the report's sums and from VAR_OBJ.
  On runs with early retirements, and on demo12_objann, GAMS displays two
  different values. TIMES.jl gives the same two values.
- **Checked on hand-made states only** (no open reference reaches them):
  RPT_OPT('NCAP','7') with a past investment inside a period and
  ('NCAP','9'), %STAGES% YES with its EPS in MY_F (G117), %ETL% YES, and
  the S prefix with a first index. RPT_OPT('OBJ','1') (CST_PVP, the label
  INV+, the hurdle share in LUMPINV) is on the crafted case
  `demo12_rptobj`. The references do
  reach the hurdle rates (with the option at 0), the lead times, the
  DISCSHIFT of MID_YEAR (OTUS9r, TIMES-NZ), the investment taxes and
  subsidies (three crafted cases), the early retirements, and both forms of
  the OBJ_JD and OBJ_WD factors.
- L121-125 only set the text %TPULSE% for eqobjvar.rpt (change 7):
  `rpt_obj_tpulse` returns which of the four texts applies.

## Change 10 as built (31 Dec 2026)

The marginal costs of trade: cost_ann.rpt L124-161 (the statements are
L126-153 and L159-160), in `src/report/cost_ann_ire.jl` (listed in the hub
`src/report/report.jl`). L15-123 of the file are change 9 (its statements start at L15) and L163-209 are
change 11.

- **What it writes.** PAR_IPRIC (the price of each traded flow, from the
  marginals of EQ_IRE, in the money of its year), PRC_YMAX (the discounted
  value of a trade process's flows; change 11 reads it at L182 and clears it
  at L198), REG_IREC (the same by region) and CST_IREC (the yearly value by
  vintage, period and commodity).
- **Not a step of the reports yet.** `cost_ann_ire!` is not in `RPT_STEPS`;
  `COST_ANN_IRE_STEP` is its entry, for the managing session to list. Its
  place follows from what it reads and clears:
  - it reads PAR_IRE, which sol_ire.rpt writes (change 5, rptlite.rpt L144);
  - L126 clears OBJ_YES and CSTVNT, which cost_ann.rpt L15-123 uses
    (change 9);
  - L153 clears PAR_OBJCAP, RTP_OBJ, RTP_NPV and COEF_CRF, which rpt_obj.rpt
    writes (change 6) and cost_ann.rpt L15-123 reads (change 9), and
    COEF_RVPT.
  So it is registered after changes 5, 6, 7, 8 and 9, and before change 11.
  Registered earlier, it would empty what change 9 needs.
- **The include's arguments are arguments** of `cost_ann_ire!`: `prefix`
  (%1) and `index2` (the label %2 puts first). rptlite.rpt L153 passes its
  own %1 and %3: both empty when the run file's SOLVEDA is not 1 (G98 of change 6, not merged; the
  open references), `S` and `'1',` when it is 1 and from rptmain.stc L123,
  `S` and the loop's member of ALLSOW from solve.stc. rptmain.stc L89
  passes `S SOW,`. The other three includes are MACRO paths (rptmain.tm
  L39, rpt_ext.mlf L28, solprep.msa L22). rptlite.rpt is also reached from
  rpt_ext.ecb L68-69 and solve.msa L167-168 with empty arguments.
  `COST_ANN_IRE_STEP` as defined covers only the callers with empty %1 and
  %2; whoever registers the step must pass `prefix` and `index2` from the
  run file's SOLVEDA and the caller. No statement of L124-161 sums or loops
  over SOW, so nothing depends on which members that set has. L152, the copy to SPAR_IPRIC, is
  compiled only with the prefix S. The lines read no other compile-time control.
- **Work symbols are read as they are.** L128 adds to CG_GRP and L148 and
  L150 add to PRC_YMAX and REG_IREC without clearing them first, so the
  state's content is kept. On every open reference they are empty after the
  solve.
- **Two loops with `=`.** L129-133 (a market process) and L142-146 (a
  process whose export has the equation) assign with `=` inside a LOOP: a
  later member replaces an earlier member's value on the same entry, and a
  sum of zero removes the entry, also one that L127 wrote. The members are
  taken in GAMS's order.
- **EPS.** The values are computed with GAMS's EPS arithmetic (G6, and
  G124 for SMAX): a marginal of EPS gives a price of EPS. About one
  PAR_IPRIC record in seven of the open references is EPS (about half of
  TIMES-NZ's, a quarter of OTNYC's, a seventh of OTUS9r's).
- **Divisions.** L145 divides by IRE_FLO and L151 by COEF_PVT with no guard.
  A divisor that is zero or EPS is an execution error in GAMS, also with a
  zero numerator: GAMS logs it, stores UNDF and goes on (return code 3).
  Nothing is evaluated where the left-hand condition fails or the sum has
  no term. The function does not go on: it stops with an error that names
  the entry. No open reference reaches either.
- **SMAX over no member (G124).** L139 takes a maximum over the members of
  TOP_IRE inside the model. ppmain.mod L861-862 give an export 'IN' a
  member, but ppmain.mod L915 takes a link inside a region out again when
  its export has the equation, and RPC_IREIO stays: the export can reach
  L139 with no member. GAMS then gives -INF and `$=` assigns it, with no
  error, and so does the function. After it: L141 replaces the -INF where
  the export equation has a marginal or EPS; L151 and L152 keep it; in
  L148 and L160 it times a flow with a level is -INF or +INF, and times a
  flow that is absent or EPS it is an execution error in GAMS, where the
  function stops with an error that names the entry. In a sum, -INF and
  +INF together are 0 (L148, L150, L160). No open reference has the case.
  Not confirmed (U37): that a full TIMES run takes such a topology through
  to the reports.
- **EQ_IRE.M in the stochastic callers.** From rptmain.stc L89 it is the
  marginal of the SOW the loop is at (rptmain.stc L68); from solve.stc it
  is what the solve left. What it holds at rptmain.stc L123 is not
  confirmed.

Checks (Linux, 31 Dec 2026), with `cost_ann_ire!` applied by hand to the
state of `postsolve/` and PAR_IRE taken from `final/` (sol_ire.rpt is
change 5, on another branch; no line after it changes PAR_IRE):

- PAR_IPRIC, REG_IREC and CST_IREC equal `final/` on 188 of 188 open runs
  with report output (90 demo12 cases and OTCGEN, OTNYC, OTUS9r and
  TIMES-NZ, two variants each): the same records in the same order, EPS in
  the same places, every value exactly equal. OBJ_YES, CSTVNT, CG_GRP and
  PAR_XPRI are empty, as in `final/`.
- Every symbol the lines read is the same in `postsolve/` and `final/` on
  those runs, so no report line before L126 changes one.
- Which statements the references reach: L127 and L135-139 on every run;
  L148, L150 and L159 on every model (74 of the 188 runs: the other demo12
  cases have no flow with a price); the market loop L129-133, L141 and a value written
  by the loop of L142-146 only on demo12_mkt (both variants).
- On hand-made states only: a zero sum that removes an entry of L127; the
  order of the loop's members deciding a value; a link to a region outside
  the model left out of L139's maximum; an absent member counting as 0 in
  that maximum; a member of CG_GRP that was there before L128 taking part
  in the loop, and the earlier content of PRC_YMAX, REG_IREC, CST_IREC and
  the S symbols staying under `$=`; the loop of L142-146 with two members
  on one entry; the clears of L153 (the symbols are empty in
  `postsolve/`); the prefix S with its first index and L152; every case
  with -INF; the stops.

## Gate

**Criteria agreed by James on 2 Dec 2026 ("m15-g1 to g5 and m16-g1 to g5
yes, as recommended"); not passed.** A milestone gate is a rule-level
decision: the gate is passed when James says so. It waits for the M1.5 gate. References: GAMS 54,
TIMES v4.9.8, harness 0.3.10 or later, James's workstation, the run pool.

Layer 4 runs TIMES.jl's report code on GAMS's own solution: the levels and
marginals of `postsolve/` go in, and the result is compared with GAMS's
`final/` and `vd/`. Both sides report the same optimum, so a model with
several optima cannot fail the check for that reason.

### Criteria

1. **Report parameters, 1e-6.** From `postsolve/`, TIMES.jl's report code
   gives every symbol that `final/` has and `postsolve/` has not, and every
   symbol the reports change or clear: the same records, values within
   1e-6, in GAMS's order (the label order of the pre-solve GDX's label
   table, with the post-solve records for labels it lacks; a symbol in
   another order fails: m16-q13, 26 Dec 2026). On every core-tier run with a `postsolve/`, REDUCE off and as run,
   and on every crafted case with one.
2. **Veda files, 1e-6.** TIMES.jl writes `.vd`, `.vde` and `.vds` from its
   report parameters as `times2veda.vdd` defines them. Parsed and compared
   with `vd/`: the same records (attribute and every dimension), values
   within 1e-6, the descriptions and set memberships equal as text. Same
   runs as criterion 1.
3. **Report options.** About four crafted demo12 cases (m16-q4), each with
   a GAMS reference, cover the options that change the reports: RPT_OPT and
   RPT_FLOTS (rptlite.rpt L16-17), ANNCOST LEV, the damage report
   (rpt_dam.mod), and par_uc.rpt with VAR_UC not YES once M1.5 has
   translated that option. The report parameters a later run reads are
   among them: PAR_IPRIC (cost_ann.rpt L126-152) and PAR_IRE (sol_ire.rpt L13-14), which
   GDX_IPRIC and GDX_IREBND load (init_ext.vda L139-150), and REG_ACOST,
   which wrtbprice.mod L30 reads (the runs that read them: criterion 11).
   The inventory of M1.5's criterion 1 names every
   control variable the report files test; none is silently ignored.
4. **Stepped runs.** A stepped run has no `postsolve/` (solve.stp changes
   levels and marginals after its last solve). Its report is checked on
   demo12_step, step2 and step3 (m16-g2, a): TIMES.jl runs its stepped
   chain fed GAMS's levels of each step, applies solve.stp's statements
   after the last solve itself, reports, and is compared with `final/` and
   `vd/` at 1e-6.
5. **End to end.** `run_model` from a run file and DD files, with HiGHS,
   writes by default the Arrow v1 solution, the report parameters and the
   Veda files. On demo12 and the crafted cases: the objective equals
   GAMS's at 1e-6 and the files are read back by the tests. Report values
   are not compared with GAMS here: the two solvers may stop at different
   optima, and criteria 1 and 2 cover the values.
6. **The Arrow v1 output** is documented (#97: layout, names, units of the
   columns) and has a round-trip test. The restart point of M1.5 uses the
   same layout (m16-q7).
7. **Refusals.** The report files listed as not translated stop the run
   with a message that names the GAMS file, before the solve.
8. **CI** runs criteria 1, 2 and 5 on demo12 and the crafted cases, on
   fixtures from open models only (`test/fixtures/public_fixtures.toml`).
9. **The milestone tier** is run once on the merged stack for criteria 1
   and 2. JRC-EU-TIMES-cli_ll: verdicts only. TIM and OTAI: on the
   workstation, results stay there.
10. **Records.** Every function cites its GAMS lines; discrepancies and
    known differences logged; README status updated ("it does not write
    TIMES's report parameters or VEDA files yet" removed). The report
    stage is timed against GAMS on runs that call no Restricted Solver
    (GAMS/HiGHS); no figure from a CPLEX run enters this repository.
11. **The M1.5 options that read a report parameter** (moved here from the
    M1.5 gate: plan-q26, James, 27 Dec 2026; m15-g4). GDX_IREBND and
    GDX_IPRIC (init_ext.vda L137-152: `$LOAD` of PAR_IRE and PAR_IPRIC
    with RPC_IREIO and MILESTONYR; bnd_ire.vda; equ_ext.vda L67) are
    translated (changes 22 and 23) and their refusal removed. On a crafted
    base run and a follow-up run that reads it, each with a GAMS
    reference, they are checked as M1.5's criterion 4 says: (a) fed GAMS's
    base run, converted by the harness, the follow-up run's data and LP
    equal GAMS's follow-up run at 1e-9; (b) on TIMES.jl's own chain, base
    run then follow-up run, the follow-up objective equals GAMS's at 1e-6.
    The base prices under ANNCOST LEV (wrtbprice.mod L30, SOL_ACFR from
    REG_ACOST) are translated with change 11 and their refusal removed: on
    a crafted elastic-demand base run with ANNCOST LEV, TIMES.jl fed
    GAMS's solution writes GAMS's base-price file exactly (as K4 checks
    demo12_edbase), and the run that reads them passes layers 1 to 3.

### Not in this gate

- The stochastic report and `times2veda_stc.vdd` (m16-q10, with changes 71
  to 76); MACRO, ECB, CLI, IER and ETL reports (after M1.7).
- `rptmain.rpt` and BENCOST (m16-q6).
- Opening the `.vd` files in Veda itself: the check is against
  `gdx2veda`'s files, not against the Veda application.

### Decisions (James, 2 Dec 2026: all five yes, as recommended)

| # | Question | Decided |
| --- | --- | --- |
| m16-g1 | Are these the criteria of the M1.6 gate? Rule-level. | yes |
| m16-g2 | The report of a stepped run, with no `postsolve/`: (a) TIMES.jl runs its stepped chain fed GAMS's levels of each step (as M1.5 change 4 does), applies solve.stp's statements after the last solve itself, reports, and is compared with `final/` and `vd/` at 1e-6; (b) the harness gets a dump after solve.stp's last statement, if a hook can be placed there; (c) stepped reports are left out of the gate. | (a) |
| m16-g3 | Criterion 1 compares every symbol the reports add, change or clear, not only those `times2veda.vdd` reads? | yes: the Arrow output carries them all |
| m16-g4 | DUMPSOL YES (dumpsol.mod) and SOLANS YES (solputta.ans, the ANSWER report): refused in Phase 1? Every crafted run file has DUMPSOL NO. | yes, refused with a message |
| m16-g5 | The milestone tier at this gate: run once, as in criterion 9? | yes |

### Evidence

None yet. A table of criterion, evidence and result is added here at the
close-out.
