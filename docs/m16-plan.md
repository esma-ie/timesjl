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
| 5 | Built, 31 Dec 2026 ("Change 5 as built", below); its step is not yet in `RPT_STEPS`. Flow levels and marginals, flows substituted by REDUCE put back; trade flows and their auxiliaries: PAR_FLO, PAR_FLOM, PAR_IRE, PAR_IREM, and VAR_ACT of the processes without an activity variable, F_INOUTS | rptlite.rpt L141-144; sol_flo.red (43 lines, included twice, rptlite.rpt L142-143); sol_ire.rpt (20) | layer 4, REDUCE off and as run, on demo12 and the crafted cases; the core tier is still to run. PAR_FLO is complete only with rptmisc.rpt L84, and F_INOUTS is cleared by rptmisc.rpt L108. Needed by change 22 (GDX_IREBND, criterion 11) |
| 6 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 6 as built", below): it waits for four lines of change 4. The objective by component, investment and fixed costs, lump-sum investments with DISCSHIFT | rpt_obj.rpt L1-127 | layer 4 |
| 7 | Built, 31 Dec 2026 ("Change 7 as built", below); its step is not yet in `RPT_STEPS` and follows the step of change 6. The objective's variable costs and elastic demand costs: REG_WOBJ's VARX, INV, FIX, VAR and ELS; CST_PVP of ACT and FLO, CST_PVC of COM; PAR_ACTC, PAR_COMC, PAR_FLOC | eqobjvar.rpt L13-107 (of 182 lines; as included at rpt_obj.rpt L128, and in the form of cost_ann.rpt L167); rpt_obj.rpt L128-147 (L148 is the exit before rpt_objc.rpt) | layer 4, REDUCE off and as run, on demo12 and the crafted cases; demo12_ed and demo12_edagg for the elastic part (demo12_damed: TIMESED with a zero sum); the core tier is still to run. PAR_ACTC, PAR_COMC and PAR_FLOC are cleared by cost_ann.rpt L198; REG_WOBJ's 'VAR' is complete only with powerflo.vda L438 |
| 8 | The objective coefficients of VAR_NCAP. The BENCOST part (L90-126) refused (m16-q6) | rpt_objc.rpt L1-89 (rpt_obj.rpt L151) | layer 4 |
| 9 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 9 as built", below). Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L15-123 | layer 4: CST_INVC, CST_INVX, CST_DECC, CST_FIXC, CST_FIXX and NCAP_YES against `final/`; demo12_lev and demo12_levstd for ANNCOST LEV. RPT_OPT('OBJ','2') without ANNCOST LEV and NCAP_DLAGC: the crafted cases demo12_anncnt and demo12_anncst (both variants, equal to `final/`); STAGES: hand-made states only |
| 10 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 10 as built", below): it runs after changes 5 to 9. Marginal costs of trade: PAR_IPRIC | cost_ann.rpt L124-161 | layer 4; demo12_mkt (a market process) beside demo12_mrkx (trade between regions). Needed by change 23 (GDX_IPRIC, criterion 11) |
| 11 | Annual variable costs, elastic demand costs by year, regional annual costs (REG_ACOST), salvage values | cost_ann.rpt L163-209; eqobjvar.rpt as included at L167; eqobjels.rpt (36) | layer 4. With it, wrtbprice.mod L30 (SOL_ACFR from REG_ACOST, the base prices under ANNCOST LEV) is translated in `src/prep/elastic.jl` and its refusal removed: a crafted elastic-demand base run with ANNCOST LEV, its base prices against GAMS's |
| 12 | In two parts, split at L108, both built on 31 Dec 2026 ("Change 12, part 1, as built" and "Change 12, part 2, as built", below; their steps are not yet in `RPT_STEPS`). Part 1: R_DF (L11), activities, capacities, commodities, process flows (it finishes PAR_FLO at L84 and clears F_INOUTS at L108), the filter of small values, the first timeslice lines. Part 2: the unused commodity variables, the flows at the requested timeslices, P_OUT, VAL_FLO, PAR_COMPRDL and PAR_COMNETL finished, VAR_COMNET, cumulative flows, PAR_UCMRK. **Not translated: L155-158**, the marginals of the dynamic process bounds (EQN_UCRTP.M, PAR_UCRTP); they wait for plan-q45 | rptmisc.rpt L11-108 (part 1); L109-153 and L159-162 (part 2); L155-158 open | layer 4, REDUCE off and as run, on demo12 and the crafted cases, with the symbols of changes 6 to 11 supplied; crafted cases with RPT_OPT set: `demo12_rptmisc`, `demo12_rptret`, `demo12_rptannual`, `demo12_rptmrk` (references made on 31 Dec 2026) |
| 13 | Built, 31 Dec 2026 ("Change 13 as built", below; its step `RPTMISC_UC_STEP` is not yet in `RPT_STEPS`). User-constraint levels (PAR_UCSL) and marginals (PAR_UCSM), UCMAX (PAR_UCMAX), the filter of small levels (RPT_OPT UCN.9) | rptmisc.rpt L164-192 | layer 4, REDUCE off and as run, on demo12 and the crafted cases, the cases with user constraints among them, and the open suite models with a v4.9.8 reference; crafted case `demo12_rptuc` (L192). No reference proves L190: hand-made dump and random GAMS states (U49) |
| 14 | Electricity supply by source, levelized costs, the fall-back of flows to ANNUAL | rptmisc.rpt L194-279 | layer 4 |
| 15 | Aggregation levels, REG_WOBJ, and the clean-up after the reports | rptlite.rpt L157-173; solsetv.v3 L195-210 (rptmain.mod L48) | layer 4: the work list of change 2 is empty for a run without damage costs |
| 16 | The damage report | rpt_dam.mod (56; rptmain.mod L38) | layer 4 on demo12_dam |
| 17 | The Veda writer: `.vd`, `.vde`, `.vds` from the report parameters as times2veda.vdd lists them | times2veda.vdd (163) | gate criterion 2, with the parser of change 2 |
| 18 | The reports as default output of `run_model`: Arrow v1 report parameters and the Veda files; the refusals (rptmain.rpt, DUMPSOL, SOLANS, BENCOST, the MACRO, ETL and extension reports) raised before the solve. Also the control lines that decide whether and how the report steps run, which changes 3 and 4 cite but do not act on; they are registered with `RPT_STEPS` (the managing session, 31 Dec 2026). And the data of `$SET RPT_OPT` at compile time: GAMS holds the record from rptlite.rpt L16 at the ppm and coef checkpoints, TIMES.jl does not, so layer 1 fails on RPT_OPT there for demo12_rptopt (one record, both variants, both routes; the matrix equals GAMS's from DD files; found 31 Dec 2026) | rptmain.mod L15, L21-22, L25-26, L29-36, L47; rptlite.rpt L11, L134 | gate criteria 5 and 7 |
| 19 | The report of a stepped run (m16-g2, a) | solve.stp, the statements after its last solve (v4.9.7: L299-301, L325-330), then the reports | demo12_step, step2, step3 against `final/` and `vd/` at 1e-6 |
| 20 | par_uc.rpt, with VAR_UC not YES; M1.5 change 25 has translated that option. Included at rptmain.rpt L253 and rptlite.rpt L161. Like the step of change 13, it needs the value the model was built with (`var_uc`, `src/model/equserco.jl`), not the run file's line: a stepped run, UC_TIME or UC_UCN data and licence level 2 set YES, and the report state (`src/report/rpt_state.jl`) takes its switches from the run file alone | par_uc.rpt (29; rptlite.rpt L161-164) | layer 4 on M1.5's crafted case |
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
SOLVE_NOW NO (`solve_now_copy`, `src/run.jl`), so its compile never reaches the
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
`TIMESJL_LAYER4_REFERENCE` also on GAMS's dumps, the workstation, 26 Dec 2026):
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
  for exactly YES (L37 is `$IF`, not `$IFI`). The file reads no run file. A run's controls are read as GAMS
  compiles them by `run_switches` and `maindrv_switches` (M1.5 change 18); the caller that registers the step gives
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

## Change 5 as built (31 Dec 2026)

rptlite.rpt L141-144, sol_flo.red and sol_ire.rpt (`src/report/sol_flo.jl`,
`src/report/sol_ire.jl`, and `rptlite_flows!` in `src/report/rptlite.jl`).

- **The call.** `rptlite_flows!` clears PAR_FLO and PAR_FLOM (L141), runs
  `sol_flo!` for `PAR_FLO '' .L` and for `PAR_FLO M .M` (L142-143), then
  `sol_ire!` (L144). It is a step of its own, `RPTLITE_FLOWS_STEP`, to be
  listed right after the step of change 4. It is not inside `rptlite!`:
  the callers of rptlite.rpt with a fourth argument NO jump to L135 and run
  from L141 without L12-132.
- **What it writes.** PAR_FLO, PAR_FLOM, PAR_IRE, PAR_IREM, F_INOUTS, and
  the variable VAR_ACT: sol_flo.red L25-28 give the processes without an
  activity variable (NO_ACT) an activity level and marginal (G97).
- **PAR_FLOM** gets the marginals of the activity flows only (L22); no
  marginal of a flow variable (G96).
- **Divisions by PRC_ACTFLO** (sol_flo.red L22, L25, L26: `x*(1/a)`): a
  known difference from GAMS (docs/known-differences.md, K5;
  James, 31 Dec 2026, plan-q45). The step stops with a `DomainError`
  naming the line and the entry whenever PRC_ACTFLO is absent or EPS for a
  member of the statement's domain, whether or not the variable has a
  record. GAMS has an execution error there, or skips the term, by which
  members are columns of the solved model and by an EPS entry anywhere in
  PRC_ACTFLO (G113), which a report state does not hold. Two earlier forms
  (a stop everywhere without the rule being stated; a skip where the dump
  has no variable record) failed their readings and are gone.
  sol_ire.rpt L15 (`x/a`) divides for every member under RPC_AIRE, as GAMS
  does: not part of the difference. Its stop has the general message of a
  division, which names neither the line nor the entry.
- **Two symbols are not final after this change.** rptmisc.rpt L84 adds
  the storage output flows to PAR_FLO, and rptmisc.rpt L76 adds to
  F_INOUTS before L108 clears it. Until those lines are translated, layer
  4 reports PAR_FLO as a mismatch on a run with storage output (12 of the
  174 runs; with L84 applied by the proof script it equals `final/`
  exactly on all 174) and F_INOUTS on a run with auxiliary trade flows
  (demo12_mrkx, 2 runs: 4 records against none; the proof script confirms
  those records through F_IN, rptmisc.rpt L79-82, exactly).
- **Not translated.** The calls with a SOW index (rptmain.stc L117-118)
  and the factor of `$IF DEFINED RTP_FFCS` (sol_flo.red L13-14, sol_ire.rpt
  L18): a state that declares RTP_FFCS is refused inside the step. The
  other deterministic callers (rptmain.rpt, rptmain.tm, rpt_ext.mlf,
  solprep.msa) pass the same arguments but are not wired or checked.
- **Checked** on 174 runs of TIMES_Demo demo12 and its crafted cases, both
  variants, at 1e-6 and exactly: PAR_FLOM, PAR_IRE, PAR_IREM and VAR_ACT
  pass on all; nothing joins the work list. The 174 are the lane's count of
  run folders of v4.9.8 references: 2 of the suite reference (demo12), 154 of
  the Windows-made crafted set (77 cases, demo12 among them) and 18 of the
  Linux-made one (9 cases). No division stops on any of them. The second
  reader's own count: no stop on the 149 run folders that load of 180 (demo12
  and the Linux-made crafted set), nor on the 156 of demo12 and the
  Windows-made crafted set, all of which load. The lines no run exercises are
  U29. The core tier has not been run.

## Change 7 as built (31 Dec 2026)

eqobjvar.rpt L13-107 and rpt_obj.rpt L128-147 (`src/report/eqobjvar_rpt.jl`,
`src/report/rpt_obj_var.jl`).

- **The call.** `rpt_obj_var!` runs `eqobjvar_rpt!` in the form of
  rpt_obj.rpt L128 (`PAR J(UNCD1), "J('2')," Y_EOH SUM`), then L129-136
  (with MY_F above 0: CST_PVP of `ACT` and `FLO`, CST_PVC of `COM`),
  L137-138 (REG_WOBJ's 'VARX') and L140-147 (REG_WOBJ's 'INV', 'FIX', 'VAR'
  and 'ELS'). It is a step of its own, `RPT_OBJ_VAR_STEP`, to be listed
  right after the step of change 6 (rpt_obj.rpt L11-127). It is not in
  `RPT_STEPS` yet.
- **Where it meets change 6.** Only through the state. It reads, and does
  not set, four things rpt_obj.rpt L11-127 leave: the scalar MY_F (L15),
  the set UNCD1 (L127), REG_WOBJ's 'INVX' and 'FIXX' (L75, L112) and
  CST_PVP (L81, L117). The dump after the solve holds other values of MY_F
  and UNCD1, so the step is wrong when it runs without change 6's. It also
  reads OBJ_VFLO as rptlite.rpt L126-127 (change 4) leave it: restricted to
  RDCUR, with 'TAX' having taken in 'SUB'; eqobjvar.rpt L80-97 depend on it.
  %TPULSE% (rpt_obj.rpt L121-125, text only) is read by this change's own
  `eqobjvar_tpulse`, from the switches OBJ, OBLONG and VARCOST.
- **What a reference shows (G109).** cost_ann.rpt L198 clears PAR_ACTC,
  PAR_COMC and PAR_FLOC, so layer 4 reports them as a mismatch on every run
  where the step leaves an entry, until cost_ann.rpt is translated. The
  statements of eqobjvar.rpt are confirmed through the second include,
  cost_ann.rpt L167 (`PAR J('1'), J('2'), T`): `eqobjvar_rpt!` takes that
  form too (`:one`, `:none`), and the proof script puts its entries through
  cost_ann.rpt L168-173 and compares them with CST_ACTC, CST_FLOC,
  CST_FLOX, CST_COMC and CST_COMX of `final/`. That form is called by no
  step yet: it is the start of the change that translates cost_ann.rpt.
- **Two items are not final after this change.** powerflo.vda L438 adds
  VAR_OBJ.L(R,'OBJBAL',CUR) to REG_WOBJ's 'VAR' (and L440 adds entries to
  CST_COMC) on a run with costs of commodity balances (demo12_cstbal,
  demo12_pfcst), and rpt_dam.mod adds the damage items to REG_WOBJ (8 runs).
- **%TIMESED% at L146.** `rpt_timesed`: YES after maindrv.mod L25-26; NO
  and 0 stay; any other value becomes YES when readbprice.mod loaded the
  base prices (its L23), read here from SOL_BPRICE in the state. That is
  wrong for a price file that loads with no record (GAMS says YES there):
  the wiring of the reports (change 18) is to pass the compile's %TIMESED%
  (U36).
- **Not translated.** The calls with a SOW index (rptmain.stc L85) and the
  lines of eqobjvar.rpt under `$IFI %STAGES%==YES` (L15, L39-40): both
  functions stop on a run with STAGES, SENSIS or SPINES; the stochastic
  form also changes cal_caps.mod's %VARV%, %VARM% and %SWS% (L21, L26) and
  rpt_obj.rpt's %VAR% and `%3` (L141-146). The form of a run file's own
  SOLVEDA 1 (`%1` = `S`, `%2` = `'1',`) has no guard. The legacy report
  (eqobjvar.rpt L108-182, from rptmain.rpt L74). rpt_obj.rpt L148
  (`$IFI %5==0 $EXIT`) is compile-time control flow: whether rpt_objc.rpt
  (L151) follows is the registration of the steps.
- **Proof.** Unit tests on a hand-made dump (`test/unit/test_rpt_eqobjvar.jl`).
  On the 174 runs of demo12 and its crafted cases, both variants: REG_WOBJ's
  INV, FIX, VAR, VARX and ELS exact (with powerflo.vda L438 applied on 4
  runs, and with change 6's 'INVX' and 'FIXX' taken from `final/`); the five CST parameters exact; the sum of all entries against
  VAR_OBJ to 1e-13. On the 2 runs of demo12_rptobj (RPT_OPT('OBJ','1')):
  CST_PVP of `ACT` and `FLO` exact. U36 lists the lines no run exercises.

## Change 12, part 2, as built (31 Dec 2026)

rptmisc.rpt L109-153 and L159-162 (`src/report/rptmisc.jl`,
`rptmisc_part2!`, step `RPTMISC_STEP_2`, not yet in `RPT_STEPS`; it runs
right after `RPTMISC_STEP_1`).

- **The gap: L155-158 are not translated.** They are the marginals of the
  dynamic process bounds (EQN_UCRTP.M, PAR_UCRTP). L157 divides by
  COEF_OBJINV under a condition on it, the shape of the parked point of
  M1.6 change 5; the lines wait for James's answer to plan-q45. Until
  then PAR_UCRTP and the marginal of EQN_UCRTP stay as the dump has them:
  on the two runs of `demo12_ucrt` layer 4 lists both as not translated
  (PAR_UCRTP 0 records against 6, EQN_UCRTP 9 against 13). The step's
  description names the gap.
- **One function per block**, so that a block can be taken out alone:
  `rptmisc_unused!` (L109-112), `rptmisc_tsflows!` (L113-128, L133-134),
  `rptmisc_pout!` (L129-132), `rptmisc_valflo!` (L135-142),
  `rptmisc_comfin!` (L143-148), `rptmisc_cum!` (L149-153),
  `rptmisc_ucmrk!` (L159-162).
- **Compile-time lines.** L114 (`$IFI %RPT_FLOTS%==ANNUAL`) is the whole
  first branch of the IF of L113: it is read from the run file's
  RPT_FLOTS, in any case. L136 (`$IFI %STAGES%==YES`) is not run: the
  state of a run with %STAGES% YES is refused, as in part 1. `%CUFSCAL%`
  (L151-152) is the run file's value, 10 when it sets none (eqmain.mod
  L16).
- **RTTC and RTPC.** solsetv.v3 L203 clears both, but only under its label
  FINISHUP (L195), which rptmain.mod L48 calls after the reports (row 15).
  So at L131 RTPC is as the model generator left it, and P_OUT is written
  for its processes. RTTC keeps the members of L110-112 after this step
  and has none in `final/`: layer 4 shows RTTC as a mismatch on every run
  where L110-112 leave a member (172 of 182) until change 15 is built.
- **RXX on a run with damage costs.** rpt_dam.mod L16 (rptmain.mod L38,
  under `$IF DEFINED DAM_COST`) clears RXX and writes it again, after the
  reports of rptlite.rpt. On the 8 runs with DAM_COST layer 4 shows RXX
  as a mismatch for that reason; on the other 174 it passes.
- **What it writes.** RTTC, RXX, F_IN and F_OUT (at the requested
  timeslices), PAR_COMPRDL, P_OUT, VAL_FLO, PAR_COMNETL, the level of
  VAR_COMNET, PAR_CUMFLOL, PAR_CUMFLOM, PAR_CUMCST, PAR_UCMRK; it leaves
  RCS, RVTPC, F_IOS and F_INOUTS empty.
- **Final after this part**: PAR_COMPRDL, PAR_COMNETL, VAR_COMNET, RXX
  (without damage costs), VAL_FLO, P_OUT, the three cumulative parameters, PAR_UCMRK. F_IN and
  F_OUT are final unless RPT_OPT DEM.3 is set: rptmisc.rpt L269-279
  (change 14) rewrite them then.
- **Divisions.** L131-132 divide a flow by G_YRFR and by the option
  value; L162 divides by COEF_PVT where RX_MARK has no member. Both shapes
  are now run in GAMS (G123): L131-132 are evaluated for each flow record,
  L162 for each PAR_UCMRK record outside RX_MARK, as in the code. Where
  the divisor is zero, absent or EPS there, GAMS records an execution
  error and the code stops with a `DomainError`. The divisors are
  parameters, so GAMS gives the quotient, as the code does. The `_sf_inv`
  rule of change 5 is not used. L152 multiplies by the constant
  `1/%CUFSCAL%`.
- **Stops where GAMS runs.** Two, both left as they are:
  - a state where SW_UNPB is declared (rptmain.stc L16, which only
    rptmain.mod L32 includes): a run with %STAGES% YES, which %SENSIS% or
    %SPINES% YES also set (maindrv.mod L34-35). Refused, as in part 1. No
    deterministic run declares it;
  - a %CUFSCAL% that is not one plain number: an `ArgumentError`. GAMS
    pastes the text into the statement, so it accepts `(5+5)` (as 10) and
    `2+3` (read as `x*2+3` at L151 and `x*(1/2+3)` at L152). `1e3`, `10.`,
    `.5` and ` 7 ` work in both; `1D1`, `1_000` and EPS fail in both.
- **%CUFSCAL% the other way round.** The code reads `0x10`, `-4`, `+5` and
  a quoted `'10'`, which GAMS rejects at compile time, and with 0 it gives
  infinite values where GAMS has a division by zero at L152. No GAMS run
  that completes without an error gets that far (eqcumflo.mod L39 and
  bnd_cum.mod L23-24 divide by the same constant; read from the source).
- **The four crafted cases** (references made on 31 Dec 2026) pass
  layer 4 in the same way, at 1e-6 and exact. `demo12_rptmisc`: L112
  with COMPRD.1 above 0, L115-128, and L130-132 in the net form (980
  P_OUT records, 983 with REDUCE off). `demo12_rptannual`: L114.
  `demo12_rptmrk`: L159-162 run, and PAR_UCMRK is empty in `final/` and
  in the state, so the division of L162 has still not been made on a
  record: that needs a market share on a group item (U47 (h)). F_IN and F_OUT pass on `demo12_rptmisc` although DEM.3 is set:
  L269-279 change nothing on that case.
- **What no reference exercises, and what is left open**: U47.

## Change 12, part 1, as built (31 Dec 2026)

rptmisc.rpt L11-108 (`src/report/rptmisc.jl`, `rptmisc_part1!`, step
`RPTMISC_STEP_1`, not yet in `RPT_STEPS`).

- **The split.** Row 12 is built in two parts, split at L108, the last
  line before the unused commodity variables (L109-111) and the flows at
  the requested timeslices (L113-127). Part 1 is L11-108; part 2 is
  L109-153 and L159-162 (L155-158 are not translated). L11 (R_DF) is above the row's first line and belongs to no
  other row: part 1 translates it, since L21 to L64 read it.
- **The arguments.** rptlite.rpt L156 includes rptmisc.rpt with `'%1'
  "%3"`. For the call of rptmain.mod L26 (a deterministic run with VDA
  YES) rptlite.rpt's own arguments are shifted away (the header of
  `src/report/rptlite.jl`), so the prefix `%1`, the SOW index `%2` and
  `%3` are empty. The form of rptmain.stc L95 (prefix S, a SOW index) is
  not translated. L65 (`$IF %1==S`) is not run (G114).
- **Where the step stands.** After the steps of rpt_obj.rpt, rpt_objc.rpt
  and cost_ann.rpt (rptlite.rpt L148-153; changes 6 to 11). Part 1 reads
  what they leave: RTP_CAPVL (L71-75), NCAP_YES (L18), COEF_OBJINV and
  VAR_NCAP.M (L44). (rpt_obj.rpt L67 also writes VAR_SCAP.L(R,T,'0',P);
  L36 and L73 do not read that record.) Without
  them PAR_NCAPM is wrong on every run and F_INOUT, F_IN and F_OUT on the
  runs with capacity-related flows (8 of 174).
- **What it writes.** R_DF, PAR_ACTL, PAR_ACTM, YKVAL, VAR_CAP (its
  marginal, L31), PAR_CAPL, PAR_PASTI, COEF_CAP, PAR_CUMRET, PAR_CAPM,
  PAR_CAPBD, PAR_NCAPL, PAR_NCAPM, PAR_COMPRDL, PAR_COMPRDM, PAR_COMNETL,
  PAR_COMNETM, AGG_OUT, PAR_COMBALEM, PAR_PEAKM, F_INOUT, F_INOUTS, F_IN,
  F_OUT, PAR_FLO, RPT_OPT, UNCD1, MY_TS; it clears RTP_CAPYR, AGR,
  RTP_CAPVL, RVTPC, F_INOUTS and RCS.
- **PAR_FLO and F_INOUTS are final after this part**: L84 adds the
  storage output flows to PAR_FLO, and L108 clears F_INOUTS.
- **Not final after this part** (part 2 finishes them): PAR_COMNETL
  (L145-146), PAR_COMPRDL (L128, L133, L144, L147), VAR_COMNET (L148),
  and F_IN and F_OUT where a timeslice option is set (L118-127).
- **The retirement lines** (L36): `$IF DEFINED VNRET` guards both
  statements of its line. They are run when VAR_SCAP has a level or
  PRC_RCAP a member (U40).
- **L18 with no timeslice below** (round 2, after the first reading): as
  GAMS does it (G121). `SMIN` over no member of RS_BELOW is +INF where
  NCAP_YES holds, and L19 then writes +INF to PAR_ACTL; where NCAP_YES
  does not hold nothing is assigned. No stop.
- **An EPS COEF_PVT** (round 2): R_DF is an EPS record (G122), and the
  marginals times R_DF are stored as EPS (L22-24, L38, L51, L53, L62-64);
  L21 stores none.
- **One stop.** The state of a run with %STAGES% YES (SW_UNPB declared,
  rptmain.stc L16) is refused: there rptmain.stc L95 includes rptmisc.rpt
  with the prefix S and a SOW index, and L123 reaches rptlite.rpt L156
  with the prefix S. The other calls of rptlite.rpt with the prefix S
  (rptmain.stc L24, L115; solve.stc L14) leave it at L134 and need no
  step. A run file that sets SOLVEDA to 1 itself is left to the wiring
  (change 18).
- **Divisions.** L17, L18 and L44 are evaluated in GAMS exactly where the
  code divides (G123). Where the divisor is zero, absent or EPS there,
  GAMS records an execution error, stores UNDF and goes on; the code
  stops with a `DomainError`. No run has such a divisor. The result is the
  quotient in GAMS too: L17 and L44 divide by parameters, L18 by a scalar
  assigned in its own loop (G123).
- **An infinite COEF_PVT** is not handled as GAMS does (no R_DF record in
  GAMS, an EPS one here). No translated form gives one; the docstring of
  `rptmisc_rdf!` has the reason.
- **Lines no reference exercises**: U40.

## Change 9 as built (31 Dec 2026)

The annual investment, decommissioning and fixed costs: cost_ann.rpt
L15-123 (the statements are L15-121), in `src/report/cost_ann.jl` (listed
in the hub `src/report/report.jl`).

- **What it writes.** CST_INVC and CST_INVX (investment costs; taxes less
  subsidies), split into 'INV' and, for what a hurdle rate adds, 'INV+';
  CST_DECC (decommissioning and surveillance); CST_FIXC and CST_FIXX (fixed
  costs; taxes less subsidies); and NCAP_YES with OBJ_YES added (L121).
  The work symbols are left as L121 leaves them.
- **Two ways.** With RPT_OPT('OBJ','2') rounded to 0 (the default) the
  investment costs are annuities over the economic life (L44-63), CST_DECC
  is made (L78-85), and the fixed costs are those of each year (L93-119).
  Otherwise (CNT 1) the investment costs are levelized over the periods
  (L19-25) and there is no CST_DECC; the fixed costs are levelized too when
  ACL is not 0 (ANNCOST LEV, L26-31), and else those of each year with the
  terms under CNT (L91, L96, L98).
- **Not a step of the reports yet.** `cost_ann!` is not in `RPT_STEPS`;
  `COST_ANN_STEP` is its entry, for the managing session to list after
  rpt_obj.rpt (changes 6 to 8) and before `COST_ANN_IRE_STEP` (change 10).
  The entry as written holds `stages=false, etl=false`; whoever registers
  it passes the run's own facts: `stages` (%STAGES% is YES in any case),
  `sow` (the members of the set SOW that L39 sums over) and `etl`.
- **%1 and %2** are the arguments `prefix` and `index2`, as in change 10.
- **Refused.** L65-73, the investment costs of endogenous technology
  learning (%ETL% is exactly YES), as the plan row says. Nothing else.
- **Where the state comes from.** Nothing L15-121 read comes from
  rpt_objc.rpt (change 8), which writes CNT, PAR_OBJCAP and PASTSUM: L16
  sets CNT, and L19 clears PAR_OBJCAP before it is read (with CNT 0 it is
  not read). PASTSUM is read at L44 only with STAGES, for past vintages
  too, and L39 clears nothing and gives values to milestone vintages only;
  the past ones are empty because rpt_obj.rpt L118 clears PASTSUM (its L87
  may have filled them). rpt_objc.rpt writes it for milestone years only
  and clears it at L128 on every path, a clear that change 8 has to keep.
  RTP_OBJ, RTP_NPV, RTP_CAPVL, NCAP_YES, COEF_CRF and the levels of
  VAR_SCAP come from rpt_obj.rpt L1-127 (change 6), RPT_OPT, SYSINV and
  SYSONE from rptlite.rpt (change 4), the rest from the model. CSTVPJ and
  CSTVNT, which L54-56 read as they are found, are written in cost_ann.rpt
  alone and cleared at L105 and L126, so they are empty on entry in every
  run; the function follows the lines all the same.
- **State that passes from one block to the next.** FIL holds model years
  at L47, the past year of the residual capacities at L54 or L91; COEF_CAP
  is the retired share up to L31 and the remaining share from L117;
  COEF_RVPT at L111 still is COEF_CPT, because L42 takes the residuals out
  of NCAP_YES before L92; CSTVPJ has no index for the currency, so with
  costs in two currencies the later one overwrites. The header of the file
  lists them with their lines.
- **Divisions (G129).** L17, L46, L81 and L84 have no `$` on the divisor,
  L21 and L28 keep an EPS divisor. Where GAMS logs a division by zero the
  function stops with an error that names the entry, and nowhere else.

Checks (Linux, 31 Dec 2026):

- Against the reference runs, with `cost_ann!` applied by hand to the state
  of `postsolve/` after `rptlite!`, `rpt_obj!` and `rpt_obj_var!`: 309
  reference folders of the open models (208 distinct runs: the demo12 cases
  and OTCGEN, OTNYC, OTUS9r and TIMES-NZ). On every one the five costs and
  NCAP_YES equal `final/`: the same records in the same order, EPS in the
  same places, the values exact. 31 more folders do not load (no manifest,
  or no label order) and are left out. On 1 Jan 2027 the same held on the four
  runs of the two crafted cases below.
- Against GAMS 54.6.1 with L15-123 taken verbatim: 1,700 random small
  states (every fourth with STAGES YES), 1,418 equal in every symbol the
  lines write and 282 on which both stop; and 2,750 states with zeros or
  EPS put in the divisors, on which GAMS logs an error exactly where the
  function stops.
- Unit tests (`test/unit/test_rpt_cost_ann.jl`): one hand-made case and
  over 100 changes to it, a row for each statement and condition, with the
  values GAMS gives for them. Of 154 wrong forms of the function 151 make a
  row fail, one (no refusal of ETL) fails the refusal test, and two mean
  the same as the right one. The second reading found one more that no row
  caught, RTP_SHAPE class '2' read for '3' at L113; the row for a subsidy
  with a shape catches it since 1 Jan 2027.
- Two crafted cases are added, with references of both variants (REDUCE off
  and as run; GAMS 54.6.1, v4.9.8): `demo12_anncst` (NCAP_DLAGC; costs,
  taxes, subsidies and multipliers of a residual capacity) and
  `demo12_anncnt` (the same with RPT_OPT OBJ.2 = 1). The first reaches
  OBJ_SUMIVS and OBJ_DLAGC at L83-84, the second L91 and the terms under CNT
  at L96 and L98. Each matters there: without it the costs differ from
  `final/`.
- What no reference reaches: L39 (STAGES); costs in two currencies; a call
  with %1 and %2; and every stop. L39 needs a reference of a stochastic case
  with report output. Reached by few runs: L20-25 by 6 (demo12_lev,
  demo12_levstd and demo12_anncnt), L27-30 by 4 (demo12_lev and
  demo12_levstd), L101 and L107 by 6 (demo12_bndcst, demo12_anncst and
  demo12_anncnt), L91 and the terms under CNT by the 2 of demo12_anncnt,
  OBJ_SUMIVS and OBJ_DLAGC by the 2 of demo12_anncst.

## Change 13 as built (31 Dec 2026)

rptmisc.rpt L164-192 (`src/report/rptmisc_uc.jl`, `rptmisc_uc!`, step
`RPTMISC_UC_STEP`, not yet in `RPT_STEPS`; it runs right after
`RPTMISC_STEP_2`).

- **One function per block**: `rptmisc_ucsl!` (L168-174), `rptmisc_ucsm!`
  (L176-183), `rptmisc_ucmax!` (L187-190), `rptmisc_ucfilter!` (L192).
- **%VAR_UC% (L166)** is read from the state, not from the run file:
  UC_RHSMAP has five indices under YES and six otherwise (eqmain.mod
  L206-208, the same test after the last line that sets %VAR_UC%). The
  run file alone does not tell: a stepped run, a demo licence (K3) and
  data in UC_TIME or UC_UCN also set it, unless the run file's own `$SET`
  hides that global value (G7, G62). When it is not YES only the
  filter of L192 is run, on an empty PAR_UCSL; the marginals then come from
  par_uc.rpt (row 20). TIMES.jl's own UC_RHSMAP always has five indices,
  so a state from a TIMES.jl solve (row 18) must carry the switch (U49).
- **EQG_UCMAX (L186)** is DEFINED when it was in the solved model (G131),
  which is when ucbet.vda was included: the state then has UC_GMAX.
- **The model status (L168)** becomes the level of VAR_UC('SOLVE_STATUS')
  and an entry of PAR_UCSL. It is `st.modelstat`, from the reference's
  manifest. A state without it (NaN) stops with an `ArgumentError`: the
  change that makes a state from a TIMES.jl solve (row 18) must give
  GAMS's number.
- **The order of the marginals.** L176, L177 and L183 write the same
  entries of PAR_UCSM; the last line with a value or EPS stays. The
  constraints summed over regions are reported twice: undiscounted under
  each region of the sum, and as they are under 'NONE'.
- **The filter (L192)** reads the entries of a region and a period only,
  and removes EPS records. L90 has already removed an option above 0.1.
- **The arguments.** `prefix` and `index2` are `%1` and `%2`: neither, or
  S and '1' (a run file with SOLVEDA 1). The form of rptmain.stc L95 (a
  SOW index) is refused, as in change 12.
- **Final after this change**: VAR_UC, PAR_UCSL, PAR_UCSM, PAR_UCMAX.
  Nothing on the path of a deterministic run writes them later when
  %VAR_UC% is YES, with one exception: the ECB extension with market
  sharing data (RTC_MS defined). Its rpt_ext.ecb clears PAR_UCSL, PAR_UCSM
  and PAR_UCMAX (L59), solves again (L67) and includes rptlite.rpt a second
  time (L69), and with it these lines. That is not part of this change.
- **Proof.** Layer 4 at 1e-6 and exact: VAR_UC, PAR_UCSL, PAR_UCSM and
  PAR_UCMAX on the 303 loadable runs of demo12 and its crafted cases,
  after the translated steps before it, and on the 8 runs of OTCGEN,
  OTNYC, OTUS9r and TIMES-NZ (REDUCE off and as run). For these 8 only
  what the step reads of the earlier reports was made first: R_DF (L11)
  and the option test of L90. GAMS's own lines L163-192 on 240 random small states: equal exactly. The hand-made
  dump has a row for each statement.
- **The references made after the change** (31 Dec 2026 and 1 Jan 2027, REDUCE off
  and as run). `demo12_rptuc` passes, and proves L192: without the filter,
  or without its ABS, PAR_UCSL no longer matches. `demo12_ucnot`,
  `demo12_ucnoslk` and `demo12_ucyes` (crafted cases of M1.5 change 25) have %VAR_UC% not
  YES: the jump of L166 is taken, and VAR_UC, PAR_UCSL and PAR_UCMAX stay as
  they were, as in GAMS; PAR_UCSM there is par_uc.rpt's (row 20).
- **What no reference proves**: L190. `demo12_rptuc` reaches it, but there
  VAR_UC and VAR_UCR of BET_REG have the same level, so L188 has already
  written what L190 writes, and PAR_UCMAX matches without L190 too. L190
  rests on the hand-made dump and the random GAMS states; U49.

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
