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
| 8 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 8 as built", below). The objective coefficients of VAR_NCAP. The BENCOST part (L90-126) refused (m16-q6) | rpt_objc.rpt L1-89 and L127-128 (rpt_obj.rpt L151) | layer 4: COEF_OBJINV, MY_ARRAY and VAR_NCAP.M against `final/`, PAR_OBJSAL through CST_SALV. L25-62 (RPT_OPT('NCAP','1')) through COEF_RTP on the crafted case `demo12_ncapcst`; L30, L66-75 and the stops on hand-made states only |
| 9 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 9 as built", below). Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L15-123 | layer 4: CST_INVC, CST_INVX, CST_DECC, CST_FIXC, CST_FIXX and NCAP_YES against `final/`; demo12_lev and demo12_levstd for ANNCOST LEV. RPT_OPT('OBJ','2') without ANNCOST LEV and NCAP_DLAGC: the crafted cases demo12_anncnt and demo12_anncst (both variants, equal to `final/`); STAGES: hand-made states only |
| 10 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 10 as built", below): it runs after changes 5 to 9. Marginal costs of trade: PAR_IPRIC | cost_ann.rpt L124-161 | layer 4; demo12_mkt (a market process) beside demo12_mrkx (trade between regions). Needed by change 23 (GDX_IPRIC, criterion 11) |
| 11 | Annual variable costs, elastic demand costs by year, regional annual costs (REG_ACOST), salvage values | cost_ann.rpt L163-209; eqobjvar.rpt as included at L167; eqobjels.rpt (36) | layer 4. With it, wrtbprice.mod L30 (SOL_ACFR from REG_ACOST, the base prices under ANNCOST LEV) is translated in `src/prep/elastic.jl` and its refusal removed: a crafted elastic-demand base run with ANNCOST LEV, its base prices against GAMS's |
| 12 | In two parts, split at L108, both built on 31 Dec 2026 ("Change 12, part 1, as built" and "Change 12, part 2, as built", below; their steps are not yet in `RPT_STEPS`). Part 1: R_DF (L11), activities, capacities, commodities, process flows (it finishes PAR_FLO at L84 and clears F_INOUTS at L108), the filter of small values, the first timeslice lines. Part 2: the unused commodity variables, the flows at the requested timeslices, P_OUT, VAL_FLO, PAR_COMPRDL and PAR_COMNETL finished, VAR_COMNET, cumulative flows, PAR_UCMRK. **Not translated: L155-158**, the marginals of the dynamic process bounds (EQN_UCRTP.M, PAR_UCRTP); they wait for plan-q45 | rptmisc.rpt L11-108 (part 1); L109-153 and L159-162 (part 2); L155-158 open | layer 4, REDUCE off and as run, on demo12 and the crafted cases, with the symbols of changes 6 to 11 supplied; crafted cases with RPT_OPT set: `demo12_rptmisc`, `demo12_rptret`, `demo12_rptannual`, `demo12_rptmrk` (references made on 31 Dec 2026) |
| 13 | Built, 31 Dec 2026 ("Change 13 as built", below; its step `RPTMISC_UC_STEP` is not yet in `RPT_STEPS`). User-constraint levels (PAR_UCSL) and marginals (PAR_UCSM), UCMAX (PAR_UCMAX), the filter of small levels (RPT_OPT UCN.9) | rptmisc.rpt L164-192 | layer 4, REDUCE off and as run, on demo12 and the crafted cases, the cases with user constraints among them, and the open suite models with a v4.9.8 reference; crafted case `demo12_rptuc` (L192). No reference proves L190: hand-made dump and random GAMS states (U49) |
| 14 | Electricity supply by source, levelized costs, the fall-back of flows to ANNUAL | rptmisc.rpt L194-279 | layer 4 |
| 15 | Aggregation levels, REG_WOBJ, and the clean-up after the reports | rptlite.rpt L157-173; solsetv.v3 L195-210 (rptmain.mod L48) | layer 4: the work list of change 2 is empty for a run without damage costs |
| 16 | Built, 1 Jan 2027 ("Change 16 as built", below; its step `RPT_DAM_STEP` is not yet in `RPT_STEPS`, and comes after every step of rptlite.rpt and before change 15's clean-up). The damage report: CST_DAM, DAM_OBJ, the damage items of REG_ACOST, CST_PVC and REG_WOBJ, RXX | rpt_dam.mod L10-54 (56; rptmain.mod L38) | layer 4, REDUCE off and as run, on demo12_dam, demo12_damno, demo12_damed, demo12_dambase, demo12_dameps, demo12_damepsno, demo12_damempty, demo12_damloc and demo12_damcur, and on the crafted case `demo12_rptdam` for the lines they do not reach |
| 17 | Built, 1 Jan 2027 ("Change 17 as built", below); not called by `run_model` before change 18. The Veda writer: `.vd`, `.vde`, `.vds` from the report parameters as times2veda.vdd lists them | times2veda.vdd (163) | gate criterion 2, with the parser of change 2 |
| 18 | The reports as default output of `run_model`: Arrow v1 report parameters and the Veda files; the refusals of the MACRO, ETL and extension reports, raised before the solve (rptmain.rpt, DUMPSOL, SOLANS and BENCOST: M1.5 change 27). Also the control lines that decide whether and how the report steps run, which changes 3 and 4 cite but do not act on; they are registered with `RPT_STEPS` (the managing session, 31 Dec 2026). And the data of `$SET RPT_OPT` at compile time: GAMS holds the record from rptlite.rpt L16 at the ppm and coef checkpoints, TIMES.jl does not, so layer 1 fails on RPT_OPT there for demo12_rptopt (one record, both variants, both routes; the matrix equals GAMS's from DD files; found 31 Dec 2026) | rptmain.mod L21-22, L26, L29-36; rptlite.rpt L11, L134 | gate criteria 5 and 7 |
| 19 | The report of a stepped run (m16-g2, a) | solve.stp, the statements after its last solve (v4.9.7: L299-301, L325-330), then the reports | demo12_step, step2, step3 against `final/` and `vd/` at 1e-6 |
| 20 | Built, 2 Jan 2027 ("Change 20 as built", below; its step `PAR_UC_STEP` is not yet in `RPT_STEPS`, and comes after every step of rptmisc.rpt and before change 15's rptlite.rpt L168). The marginals of the user constraints (PAR_UCSM) in a run with VAR_UC not YES, from the rows EQE_UC\*, EQG_UC\* and EQL_UC\* | par_uc.rpt L10-29 (29; rptlite.rpt L161-164) | layer 4, REDUCE off and as run, with both solvers, on demo12_ucnoslk, demo12_ucnot, demo12_ucyes and the crafted case `demo12_rptucn` (a LO and a UP row that bind in each of the eleven families): exact on the 8 runs; par_uc.rpt itself on random small states, which alone prove the order of the three includes |
| 22 | GDX_IREBND: an earlier run's PAR_IRE loaded as trade bounds (moved from M1.5, plan-q26) | init_ext.vda L137-152 (the PAR_IRE part); bnd_ire.vda (39) | criterion 11 (a) and (b) on a crafted base run and follow-up run |
| 23 | GDX_IPRIC: an earlier run's PAR_IPRIC loaded as trade prices (moved from M1.5, plan-q26) | init_ext.vda L137-152 (the PAR_IPRIC part); equ_ext.vda L67 | criterion 11 (a) and (b) on the same pair or its own |
| 24 | Built, 2 Jan 2027: the reports of a mixed-integer run, whose marginals are NA (`src/report/rpt_state.jl`; "Change 24, part 1", below) | every report line that reads a marginal (the same section, table c) | layer 4 on `demo12_rcapblk` and `demo12_rptmip` |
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
until that change is in (refused since M1.5 change 27, as is SOLVEDA YES without VDA); SUPZERO's class (`none`) rests on the refusals of
SOLANS and of SOLVEDA YES without VDA. Change 4: `run_model` compiles with
SOLVE_NOW NO (`solve_now_copy`, `src/run.jl`), so its compile never reaches the
RPT_OPT data statement of rptlite.rpt L16; and a non-empty SYSPREFIX
(initmty.mod L417, not guarded by GAMS) would change the system labels of
changes 4, 6, 11, 13 and 14.

Not built (M1.7 change 7, the ABS extension): rptlite.rpt L172-173, the reserve provision in
PAR_POUT under RPT_OPT('RATE','1'). They read VAR_BSPRS.L, which clearsol.stp L27 sets to 0
between the steps of a stepped run.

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
  par_uc.rpt (row 20). TIMES.jl's own UC_RHSMAP has the same number of
  indices (`uc_setup`, src/model/equserco.jl, since M1.5 change 25), so the test also
  serves a state from a TIMES.jl solve (row 18).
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

## Change 8 as built (31 Dec 2026)

The objective coefficients of VAR_NCAP for the reports: rpt_objc.rpt L1-89
and L127-128, in `src/report/rpt_objc.jl` (listed in the hub
`src/report/report.jl`).

- **The range.** L90 is `$IFI NOT '%BENCOST%'==YES $GOTO FINISH`; the label
  is L127, and L128 (`OPTION CLEAR=RVP,CLEAR=PASTSUM`) runs on every path.
  So L127-128 are translated with L1-89. L90-126, the cost-benefit
  indicators, stay untranslated: BENCOST is refused (m16-q6), and for the
  same reason L20-21 compile to nothing. The refusal and its message are
  unchanged.
- **What it writes.** VAR_NCAP.M set to 0 for the processes and periods of
  RTP_OFF (L9); MY_ARRAY and COEF_OBJINV (L12-18), which rptmisc.rpt L44
  divides the marginal of VAR_NCAP by; with RPT_OPT('NCAP','1') not zero,
  PAR_OBJCAP, the discounted cost of one unit of new capacity (L25-62), and
  COEF_RTP, that cost less the salvage value, rounded to 7 places (L89),
  which rptmisc.rpt L216-255 read for the levelised cost; PAR_OBJSAL, the
  salvage value of one unit (L80-87), which cost_ann.rpt L205 turns into
  CST_SALV. PASTSUM (L66-75) is computed and cleared at L128: only L90-126
  read it.
- **Not a step of the reports yet.** `rpt_objc!` is not in `RPT_STEPS`;
  `RPT_OBJC_STEP` is its entry, for the managing session to list, after
  rpt_obj.rpt L1-149 (changes 6 and 7). The step holds no compile-time
  fact: the change that registers it passes `capjd` and `capwd` (%CAPJD%
  and %CAPWD% are not empty: coef_alt.lin was included, which is when
  %CTST% is not empty, initmty.mod L426-430: OBJ ALT or LIN, or %OBLONG%
  YES. With OBJ MOD, L427 sets the global OBLONG to YES; a `$SET OBLONG`
  of the run file is read before the global (G119, in M1.5 change 18), so `$SET OBLONG NO`
  keeps %CTST% empty (demo12_oblno), while a `$SETGLOBAL OBLONG NO` of the
  run file is written over by L427 (demo12_oblglob)), `tpulse`
  (the text of %TPULSE% as rpt_obj.rpt L121-125 leave it), `stages` (L30 is
  compiled) and `sow` (the members of the set SOW that L30 sums over), and
  leaves the step out for the callers that leave rpt_obj.rpt at its L148.
- **Who includes it.** Only rpt_obj.rpt L151, after L148
  (`$IFI %5==0 $EXIT`). rpt_obj.rpt is included with an empty %5 from
  rptlite.rpt L149 and rptmain.stc L85, and with 0 from rptmain.tm L38,
  rpt_ext.mlf L27 and solprep.msa L21. rptlite.rpt reaches its L149 from
  rptmain.mod L26, rptmain.stc L123, solve.stc L56, L86 and L125,
  rpt_ext.ecb L69 and solve.msa L168. The lines read none of the include's
  three arguments (they appear at L102-125 only).
- **SOW at L30.** `SUM(SW_TSW(SOW,T,WW)$OBJ_SIC(...), ...)` runs over the
  members the dynamic set SOW has then: one inside the loop of rptmain.stc
  L85, otherwise what rptmain.stc L122 or solve.stc L49, L82, L117 set.
  The caller gives them as a collection; the function does not work them
  out, and refuses `stages=true` without them.
- **What the state must hold.** RPT_OPT without EPS entries and an empty
  COEF_OBJINV (rptlite.rpt L18 and L148, change 4); NCAP_YES, RTP_CAPVL,
  RTP_ISHPR, the levels of VAR_SCAP and an empty PASTSUM (rpt_obj.rpt
  L11-14, L67, L71, L118; change 6).
- **Divisions (G110, U46).** L13, L26 and L35 are a quotient times a sum,
  with no `$` on the quotient; L82 has a quotient inside the last factor of
  the first of three terms. Which of them GAMS evaluates was looked at by
  running the lines themselves on GAMS 54.6.1 with zero divisors. The rule
  of G110 describes what was seen; GAMS's own condition is not known in
  full, and at L35 it also evaluates entries outside the rule (below).
  The rule goes by the records alone, at R, then T, then P, then CUR: a
  product needs a record of each factor, a `+` of one of the terms, and a
  symbol with an EPS record anywhere takes the other factors of its product
  out of the rule. The function follows the rule (`_OcPart`), and asks it only
  for an entry whose divisor is zero or absent. With no EPS record that is:
  - L13: where OBJ_SUMII has a record for (R,T,P), whatever its year (K_EOH
    does not filter here), OBJ_DISC has one for R and, with %CAPJD%, OBJ_JD
    has one for (R,CUR). L26: the same, and a cost record for (R,P,CUR).
  - L35: where OBJ_SUMIII has a record for (R,T,P), whatever its years,
    OBJ_DCOST has one at the period in that currency, and OBJ_DISC has one
    for R.
  - L80-87: where one of three terms has records at each of the four
    indices: OBJ_SUMS, OBJSCC and OBJ_DCEOH; OBJ_SUMS3, SALV_DEC and
    OBJ_DCEOH; or OBJ_SUMIVS, SALV_INV, OBJ_DISC and OBJ_DLAGC. The
    quotient of L82 is then evaluated where RVPRL and NCAP_YES hold, also
    for an entry outside OBJ_SUMS.
  - L17, L46 and L56 divide a sum, and that division is always evaluated
    (L46 and L56: for every member of OBJ_SUMIV with its year in K_EOH).

  Where GAMS evaluates a division by zero or EPS it logs an execution
  error, stores UNDF and goes on; for an entry inside the rule the function
  stops with an error that names the entry. For an entry outside it nothing
  is divided and there is no record. The function stops nowhere else: L1-89
  have no SMAX, SMIN, MAX or MIN. With a divisor the values do not depend on
  any of this; with a zero or absent one it decides where the function
  stops. Two things GAMS was seen to do are not followed (U46). A symbol that lost its EPS record when it was
  assigned anew as a whole still counts as one with EPS. And at L35 GAMS can
  evaluate an entry whose `$OBJ_DCOST(R,T,P,CUR)` is false, with no EPS
  record in OB_DCC: in the programs tried, a later entry of the same R, P
  and CUR, both with a member of OBJ_SUMIII. The full condition is not
  known. In both, with a divisor, both sides have no record and no value
  differs. With a zero or absent divisor GAMS logs a division by zero and
  stores UNDF, which the later lines carry on: from L13 into COEF_OBJINV
  (L18), from L26 and L35 into PAR_OBJCAP (L35 by way of L38) and COEF_RTP
  (L89). The function goes on with no record of the divided statement, so
  those three hold what their other terms give (COEF_OBJINV: the value of
  MY_ARRAY from L17), a number or no record, where GAMS has UNDF. At L82
  the UNDF would stay in PAR_OBJSAL and go on into COEF_RTP, but no run has
  a zero divisor there: rpt_obj.rpt L12-14 give NCAP_YES only where
  RTP_CAPVL is above 0.
- **Two index forms.** `RTP(R,V(TT),P)` at L66 controls TT and V together:
  the year is a milestone year and a model year, the right-hand side reads
  it as V, and its T is free (G128). `Y_EOH(LL+(ORD(AGE)-1))`
  at L49 is the year that many places after LL in ALLYEAR, kept only when
  it is in Y_EOH.

Checks (Linux, 31 Dec 2026), with `rpt_objc!` applied by hand to the state
of `postsolve/`. The inputs of changes 4, 6 and 7, which are not on the
branch: RPT_OPT with its EPS entries removed; RTP_CAPVL and NCAP_YES
computed as rpt_obj.rpt L12-14 write them; RTP_ISHPR and the levels of
VAR_SCAP from `final/`.

- 301 reference folders of the open models with `postsolve/` and `final/`
  (198 distinct runs: 98 demo12 cases and OTCGEN, OTNYC, OTUS9r and
  TIMES-NZ): on every one COEF_OBJINV, MY_ARRAY and VAR_NCAP.M equal
  `final/` (the same records in the same order, EPS in the same places, the
  values exact); PAR_OBJCAP, COEF_RTP, PASTSUM and RVP are empty, as there;
  and PAR_OBJSAL gives the CST_SALV of `final/` exactly through cost_ann.rpt
  L205 and L208 (PAR_OBJSAL itself is cleared before `final/`, solsetv.v3
  L203). No folder reaches a stop. 31 more folders have no report output
  that loads and are left out. The run over all folders was made before the
  division rule had its final form, which changes only what a zero divisor
  does; 18 of the folders (all four large models among them) were compared
  again with it on 1 Jan 2027, with the same result.
- What the references exercise: L9 with entries of RTP_OFF on 21 folders;
  L12-18 on all; L80-83 on all, the RVPRL branch of L82 with entries on 21
  and OBJ_SUMS3 on 32.
- L25-62, L86-87 and L89 have one reference, the crafted case
  `demo12_ncapcst` (demo12_bndcst with RPT_OPT('NCAP','1') = 1, a cost
  during the decommissioning lag and a lead time on two processes), made on
  1 Jan 2027 and compared in both variants (`as_run`, `reduce_off`):
  COEF_RTP equals `final/` (444 records in each variant, the same records
  in the same order, the values exact), and so do COEF_OBJINV, MY_ARRAY,
  VAR_NCAP.M and, through PAR_OBJSAL, CST_SALV. With any one of these left
  out of the function the comparison fails: the tax or the subsidy of
  L26-29, L35-36, the plain fixed costs (L44-46), the shapes (L52-54,
  all three at once), L61-62, L84 and L86-87. PAR_OBJCAP is cleared before
  `final/` (cost_ann.rpt L153) and is seen only through COEF_RTP, which is rounded to 7 places.
- Two other cases, `demo12_anncnt` and `demo12_anncst` (M1.6 change 9), have
  NCAP_DLAGC and OBJ_SUMIVS, and CST_SALV equals `final/` there too. They do
  not test the sums of L84-87: no member of their OBJ_SUMIVS has a SALV_INV
  at its K, and no entry of their OBJ_SUMS3 a SALV_DEC, so the sums are
  empty, and the comparison passes also with them left out.
- What no reference exercises: L30, because none is stochastic; the factor
  %CAPWD% (L45, L50), which `demo12_ncapcst` compiles but where the values
  are the same without it (with %CAPJD% left out they differ); and every
  stop. PASTSUM (L66-75) is cleared at L128 and read only
  by the BENCOST lines, so no reference can show it. These are checked on
  hand-made states (`test/unit/test_rpt_objc.jl`, 191 tests), each
  condition of the divisions in the rule with a row that fails when the
  condition is written wrongly.
- The divisions: 630 random states of the lines themselves on GAMS 54.6.1,
  with absent, zero and present divisors and with and without EPS: of
  48,546 records (36,222 UNDF) 3 differ, all from one entry of L35
  outside the rule (U46 (b)). In random states of a second generator the
  same kind came up at 23 entries in 1,750 states and at 32 in 3,200, and
  nothing else differed but the records that follow from those entries.
  Each state of the unit test's rows for the
  divisions was also run on GAMS: it logs an error where the function
  stops, and none where it does not.
- ROUND(x,7) at L89 takes a half away from zero (a program on GAMS
  54.6.1: ROUND(2.5e-7,7) is 3e-7, ROUND(-2.5,0) is -3; G128).
- The unit suite passes and the order check finds the 67 fingerprints
  unchanged: the step is not registered, so no fixture's reports change.

## Change 16 as built (1 Jan 2027)

rpt_dam.mod L10-54 (`src/report/rpt_dam.jl`, `rpt_dam!`, step
`RPT_DAM_STEP`, not yet in `RPT_STEPS`).

- **Where it runs.** rptmain.mod L38: after every report of rptlite.rpt and
  before the clean-up of solsetv.v3 L195-210 (row 15). It reads the level of
  VAR_COMNET that rptmisc.rpt L148 leaves, so it must come after
  `RPTMISC_STEP_2`, and it replaces the members of RXX.
- **When it runs.** `$IF DEFINED DAM_COST` is read from OBJDAM in OBV, which
  eqdamage.mod L72 adds under the same test (`rpt_dam_on`).
- **The three cases of %DAMAGE%.** The file does not test it: the report
  computes the non-linear cost from the emissions in every case.
  - LP (not set): 'DAM' and 'DAS' of REG_WOBJ share the cost in the
    objective (VAR_OBJ.L of OBJDAM), 'DAM-EXT+' is the non-linear cost less
    it. Proved on demo12_dam, demo12_damed, demo12_dambase and demo12_damloc (a
    crafted case of M1.5 change 18, which merges on its own).
  - NO: there is no OBJDAM level, so 'DAM' and 'DAS' have no record and the
    whole cost is 'DAM-EXT+'. Proved on demo12_damno.
  - NLP: the same lines. The model is refused, and there is no reference.
- **An empty or EPS-only DAM_COST**: the file is included, clears RXX and
  writes nothing else. Proved on demo12_damempty, demo12_dameps and
  demo12_damepsno.
- **A run with a base run's damage data** (demo12_damed, DAM_COST and DAM_TQTY
  from readbprice.mod L43-44): no special line. Proved.
- **Refused**, where the file is included: %STAGES% YES for the report files
  (STAGES, SENSIS, SPINES; L12, L27, L41-42, L56), as in changes 7, 12 and 13;
  and %CLI% YES (L19-20), which the model refuses already.
- **Negative emissions.** L29 and L32 raise MIN(.., emissions) to a power, an
  execution error in GAMS for a negative base (G13); the code stops with a
  `DomainError` that names the region, period, commodity and currency.
  EQ_DAMAGE keeps the emissions at or above 0. Three ways around it are left:
  %DAMAGE% NO, which leaves the equation out; a DAM_STEP 'N' other than zero,
  with which the equation is there with a right-hand side of 0 (eqdamage.mod
  L87); and a row with no DAM_COST in a currency of its own region, which has
  no equation (eqdamage.mod L79) and is in RXX through another region's
  currency (G135).
- **Where GAMS evaluates the cost curve (L26-39; G136).** The curve is multiplied by
  DAM_COST. GAMS evaluates it for a member (r,t,c,cur) where DAM_COST has a
  record (EPS too), where DAM_OBJ has an old record, and for every member when
  CST_DAM, DAM_TVOC, DAM_SIZE, DAM_ELAST or DAM_TQTY has an EPS or infinite
  entry anywhere. Elsewhere the member is 0 and a curve without a value is no
  error. This matters for the third kind of negative emissions alone. The code
  does the same (`_dam_curve_everywhere`, `rpt_dam_cost!`). The rule covers
  only which members are evaluated: GAMS's own errors on infinite values
  (infinity times 0 or EPS, INF in a power) are not reproduced, and with INF in
  DAM_TQTY, DAM_TVOC or DAM_ELAST, 7 of the second reader's 1,200 random states
  ended with return code 3 in GAMS while `rpt_dam!` finished. The rule was found with rpt_dam.mod itself, included after random
  small states without TIMES data (GAMS 54.6.1, 1 Jan 2027), and compared with
  `rpt_dam!` on the same states: 2,700 states, 900 of them in the form with S
  and `'1',`. Both stop in the same 1,107; the other 1,593 finish in both, 564 of them with a
  negative row of this kind. Of the 1,593, 1,585 agree at 1e-11; in the other 8
  a sum of cancelling powers is 1e-15 or smaller where GAMS has EPS (G61).
- **Proof.** Layer 4 at 1e-6 and at 1e-14 relative: VAR_OBJ, RXX, CST_DAM,
  DAM_OBJ, REG_ACOST, CST_PVC and REG_WOBJ on the 20 runs of ten cases (REDUCE
  off and as run: the eight above, `demo12_rptdam`, and demo12_damcur, the case
  of M1.3 change 83, which merges on its own), after the steps that set VAR_COMNET, with the items of
  REG_ACOST, CST_PVC and REG_WOBJ that other reports write taken from
  `final/`: only the damage items are proved here. 1e-14 and not exact: on
  `demo12_rptdam` one record each of CST_DAM and DAM_OBJ differs from GAMS's by
  one unit in the last place, the rounding of `x**y` (G61). The as-run
  reference of demo12_dam is the one made under Windows; the Linux one is incomplete. A
  hand-made dump has a row for each statement.
- **What those runs do not reach**, and `demo12_rptdam` adds: 'DAM' beside
  'DAS' in one region (the ratio of L51), emissions below the base quantity
  without DAM_ELAST 'N', a damage without a base quantity, DAM_STEP 'N',
  DAM_ELAST 'N' of -1, a second currency. Its GAMS reference exists, and both
  variants agree (layer 4, as above).
- **A DAM_COST in a currency its region does not discount in** (G135):
  demo12_damcur has it, with REG2's rows in RXX through REG1's currency, no
  DAM_OBJ and no CST_DAM for them, and emissions that are not negative.
- **What no case reaches**: a marginal of OBJDAM other than 0 before L13;
  negative emissions, which only the small GAMS states and the hand-made dump
  have; the form of a run file's own SOLVEDA 1, run with rpt_dam.mod on small
  states only.

## Change 17 as built (1 Jan 2027)

times2veda.vdd L1-163 (`src/report/vdwrite.jl`, `write_veda`): from the
report parameters and sets in memory TIMES.jl writes `<run>.vd`, `<run>.vde`
and `<run>.vds`, as GAMS's tool `gdx2veda` does from the run's GDX file.
`run_model` does not call it yet (change 18).

- **The definition is data.** `TIMES2VEDA` is times2veda.vdd as a table in
  Julia, each item with its line; the file itself is not copied. A unit
  test compares the table with the file when `TIMESJL_TIMES_SOURCE` names
  a clone of the source; without it, in CI, the test holds the table by its
  counts per section and per dimension and by a SHA-256 checksum. Nothing
  else in TIMES names `gdx2veda`: no run file, no `.mod` or `.rpt` file, and
  there is no `.vdt`. The harness runs it (`keep_vd`).
- **What the tool does with it** is not in the TIMES source. Each rule (V1 to
  V12 at the head of `vdwrite.jl`) comes from the tool's help text and
  manual page, from the references' files, or from small GDX files of our own
  put through `gdx2veda` 54.6.1 on 1 and 2 Jan 2027:

| times2veda.vdd | What it does to the files | Where | Shown by |
| --- | --- | --- | --- |
| [DataBaseName] L5-6 | `VEDAFlavor` in the `.vd` header | `_vd_header` | references |
| [Dimensions] L8-16 | the columns of a `.vd` line, `Attribute` first, the value (`PV`) last; `Dimensions` and `FieldSize` (63 each, 20 for the value) in the header | `_vd_header`, `write_vd` | references |
| [ParentDimension] L18-19 | `ParentDimensions` in the header; the region column of `.vde` and `.vds` | `_vd_header` | references |
| [Options] SetsAllowed L22 | `SetsAllowed` in the header | `_vd_header` | references |
| [Options] Scenario, ValueDim L23-24 | nothing: comments | | |
| [Options] not-0 L25 | a record of these 11 attributes whose value is written as 0 (a zero or EPS) is left out; of any other attribute it is written | `_vd_records` | demo12: 712 records written as 0, 1,022 left out of 10,637 |
| [DataEntries] L27-97 | one line for each record, entry by entry in the order of the section, the records in the symbol's order; index i in the dimension named i-th, `-` in the others; `.l` takes the level, no suffix a parameter's value | `write_vd`, `_vd_records` | references, byte for byte |
| `/LO/`, `/UP/` L61-62 | only the records with that label, compared without case; the label is not written | `_vd_records` | references; small GDX for the case |
| [SpecialValues], not in times2veda.vdd | the section would set the text of the special values; without it the tool's own are used ("Numbers", below) | `veda_number` | help text; small GDX |
| [DimensionTextAll] L99-115, [ParentDimensionTextAll] L117-121 | `.vde`: a line for each element of these sets, in the data or not. The text is that of the last set that has the element; if that set gives it none, the element itself, even when an earlier set has a text | `write_vde` | small GDX (the references fit "the first text" as well) |
| [ParentSubSets] L123-163 | `.vds`: a line for each member; the two sets of UC_Const are one, a shared member written once | `write_vds` | references; small GDX for the shared member |
| the names in [ParentSubSets] | `.vde`, `CommoditySET`, `ProcessSET` and `UserConstraintSET` lines, last name first: the explanatory text of the symbol that has the subset's name (STG's for `STG`, not RP_STG's), the name itself when that is empty, no line when there is no such symbol (`ELC+`, `HET+`, `FOS+`, `REN+`, `SYN+`, `OTH`) | `write_vde` | references; small GDX for the empty text |

- **Numbers.** 15 significant digits without trailing zeros; plain when
  0.0001 <= abs(x) < 1e15, decided before the rounding, else `1.5E-5`. EPS is
  0. NA is 9999999999 (the marginals of the mixed-integer demo12_rcapblk have
  it). +INF and -INF are `+1e30` and `-1e30`, UNDEF is 8888888888 (small GDX
  only).
- **Header.** Twelve lines, the same in all 495 `.vd` files but for `ImportID`,
  which holds the run's name and is not compared. There is no date in it.
  The files of the references made on Linux end their lines in LF, as the
  writer does; the parser reads both.
- **Quoting.** Labels and texts stand between `"` as they are. A `"` inside one
  is not doubled, so the line cannot be split again with certainty: `read_veda`
  misreads or refuses it. No open reference has one. The text of a
  `...SET` line with a `"` in it stands between `'`.
- **Errors.** With a symbol of [DataEntries] or [DimensionTextAll] missing or
  of another dimension, or a variable or equation named without a suffix,
  `gdx2veda` ends with code 1 and writes no file. `write_veda` writes none
  either and returns the reasons (`errors`); it does not stop the run. For a
  [ParentDimensionTextAll] set `gdx2veda` ends with code 1 too, but it has
  already written the `.vd`; `write_veda` writes nothing. TIMES always
  declares these sets with two indexes, so no TIMES run reaches it. A missing
  subset symbol is no error.
- **Where `write_veda` refuses and `gdx2veda` does not** (or not before it has
  written something): the four shapes found.
  1. a [DataEntries] symbol without a suffix that is a set: `gdx2veda` writes
     the `.vd` and returns 0. No TIMES run has one.
  2. a [ParentDimensionTextAll] set that is missing or has one index: the
     `.vd` is written, then code 1 (above). No TIMES run has one.
  3. a [ParentSubSets] symbol that is a parameter of two indexes: `gdx2veda`
     writes its members and returns 0. No TIMES run has one.
  4. a [ParentSubSets] symbol that is not of two indexes: cut-off `.vde` and
     `.vds` files and return code 0. No TIMES run has one.
- **Three more differences** (rules V2, V8 and "Aliases" in `vdwrite.jl`): a
  literal label that is nowhere in the GDX file and a parent called `-`, which
  no TIMES run reaches, and a symbol of the definition that is an alias, which
  no reference of the open models has.
- **Order.** `.vd`: GAMS's, line for line. `.vde` and `.vds`: the blocks in
  GAMS's order; inside a block GAMS's order is that of a hash table in
  the tool, and TIMES.jl writes GAMS's label order. `compare_veda` goes by key.
- **Proof.** Fed with GAMS's own `final/` and `final_highs/`, compared with
  `vd/` and `vd_highs/`: every such folder there was on 1 Jan 2027 at 23:30 in
  the references made on Linux of the crafted cases, demo12, TIMES-NZ, OTCGEN,
  OTNYC and OTUS9r, 495 sets of files (472 of crafted cases, 23 of the open
  models). 79 more possible sets were not there: 58 of 34 reference folders
  without a manifest (not finished), 12 of 6 pre-solve-only ones, 4 of a
  stochastic case (`vd_skipped`), and 5 runs without a HiGHS solve:

| File | Records compared | Differences at 1e-6 | Same text |
| --- | --- | --- | --- |
| `.vd` | 23,105,334 | 0 | 495 of 495 byte for byte |
| `.vde` | 652,814 | 0 | 495 of 495, the lines in any order |
| `.vds` | 575,823 | 0 | 495 of 495, the lines in any order |

- **What no case fills**, 7 of the 64 lines of [DataEntries]: VAR_Eout
  (PAR_EOUT, RPT_OPT('FLO','5')), PAR_Top (PAR_TOP, RPT_TOP YES), VAR_Climate,
  Dual_clic and VAR_Macro (climate and MACRO runs, both refused), and the
  second sources of two attributes the first source does fill: PAR_COMBALGM
  of EQ_CombalM (L53; filled only by rptmain.rpt L245, the full report of
  SOLVEDA YES, rptmain.mod L25; rptmisc.rpt L65 fills the stochastic
  SPAR_COMBALGM, which this definition does not read) and
  PAR_UCMRK of User_conFXM (L91; rptmisc.rpt L159-162, RPT_OPT('COMPRD','4')). The rarest of the
  others are PAR_NCAPR, PAR_CUMRET and VAL_FLO, each in one crafted case.
- **Left for change 18.** The proof starts from GAMS's `final/`, not from
  TIMES.jl's own reports. The writer needs the clean-up of solsetv.v3
  L195-210 (change 15: RP_UX, IRE_DIST, RP_SGS and UC_DYNBD are subsets in
  `.vds`), and every symbol of the definition must be in the state, those of
  solsetv.v3 L96-102 with their explanatory texts (`STG`, `NST` and the like
  are read for nothing else). A stochastic run is not for this definition
  (m16-q10): `write_veda` does not check that. And a record of EQ_PEAK at
  GAMS's defaults, which layer 4 takes as equal to no record, would give a
  line with 0 here (the other equations are under `not-0`).
- **Also for change 18: no cut-off files.** `write_veda` opens the final file
  names directly, so an exception part-way leaves a cut-off `.vd` beside the
  `.vde` and `.vds` of an earlier run (seen with a NaN that has no
  special-value code, which no report gives today). Before `run_model` calls
  it: write the three files under another name and rename them at the end,
  and decide what happens to the files of an earlier run after an error
  (today they stay, as `gdx2veda` leaves them).

## Change 20 as built (2 Jan 2027)

par_uc.rpt L10-29 and rptlite.rpt L161-164 (`src/report/par_uc.jl`,
`par_uc!`, `par_uc_rptlite!`, step `PAR_UC_STEP`, not yet in `RPT_STEPS`; it
runs after every step of rptmisc.rpt and before rptlite.rpt L168).

- **What it does.** With %VAR_UC% not YES the user constraints are rows
  without slack variables, and PAR_UCSM takes their marginals: EQE_UC* (FX),
  then EQG_UC* (LO), then EQL_UC* (UP), each later one over the earlier
  where its marginal is a value or EPS. The rows with a region and a period
  are undiscounted with `1/COEF_PVT`, not with R_DF; the others are not.
- **How the state learns %VAR_UC%.** Through `rptmisc_var_uc`, as change 13:
  UC_RHSMAP has five indices under YES and six otherwise (eqmain.mod
  L206-208, after the last line that sets %VAR_UC%). The run file's line is
  not asked. In a reference folder it is GAMS's own symbol in `postsolve/`;
  in a run of TIMES.jl it is `uc_setup`'s, which follows `var_uc` (M1.5
  change 25), also when the set is empty. The state from a TIMES.jl solve
  (row 18) does not exist yet. It has to carry UC_RHSMAP with its dimension,
  and to declare all 33 rows EQE_UC\*, EQG_UC\* and EQL_UC\*, PAR_UCSM,
  PAR_RTUS and PAR_URTS, also where they are empty: a solution written by
  TIMES.jl today leaves out a row family without a member. A state without one
  of these stops (`KeyError`), as change 13 does for UC_RHSMAP.
- **Exactly one writer of PAR_UCSM**: change 13 under YES, this one otherwise.
  Stepped and stochastic runs are YES.
- **An absent or EPS COEF_PVT** is GAMS's division by zero, and stops with a
  `DomainError` in the same states as GAMS: absent where there is an entry to
  undiscount, EPS anywhere. COEF_PVT is a sum of discount factors
  (coef_obj.mod L64), and no reference has either (G34, G166).
- **The arguments.** S and `'1',` (a run file with SOLVEDA 1) are translated.
  The legacy report's FXM, LOM and UPM (rptmain.rpt L255-257; refused,
  m16-q6) are the argument `suffix`; nothing calls them.
- **Proof.** Layer 4 at 1e-6 and exact: PAR_UCSM, PAR_RTUS and PAR_URTS on the
  8 runs of demo12_ucnoslk, demo12_ucnot, demo12_ucyes and demo12_rptucn (REDUCE
  off and as run), from `postsolve/` (CPLEX). HiGHS has no `postsolve/`: there the state is `final_highs/`
  without its PAR_UCSM, since the reports change none of the symbols the step
  reads (checked on the CPLEX runs); exact as well. On 16 runs with
  %VAR_UC% YES the step writes nothing. par_uc.rpt itself, included in a
  small GAMS program after 300 random small states, in the forms with SM, with
  S and `'1',`, and with FXM, LOM and UPM: equal exactly (88,048 records, 25,871
  of them EPS). With absent or EPS divisors, 400 states: the same 339 stop, and the
  other 61 are equal. The rule for EPS was found on an earlier set of 300 such
  states (4 differed); the 400 were drawn after the correction. INF, NA and
  UNDF marginals were not tried.
- **Line by line.** Lines are numbered as in par_uc.rpt; "the three" are
  demo12_ucnoslk, demo12_ucnot and demo12_ucyes. demo12_rptucn has a marginal
  that is a value in all eleven EQG_UC\* and all eleven EQL_UC\*, in both
  variants and with both solvers, and none in an EQE_UC\*.

  | Line | EQE: a marginal (value or EPS) in | EQG in | EQL in |
  | --- | --- | --- | --- |
  | L12, L14, L18 with L22 | demo12_ucnoslk | demo12_rptucn | demo12_rptucn |
  | L13 | the three | demo12_rptucn | demo12_rptucn |
  | L15, L16 | no reference: random states | demo12_rptucn | demo12_rptucn |
  | L19 with L23 | demo12_ucnoslk | demo12_rptucn | the three, demo12_rptucn |
  | L20 with L23 | demo12_ucnoslk | demo12_rptucn | demo12_ucnot, demo12_ucyes (EPS), demo12_rptucn |
  | L24 with L28 | demo12_ucnoslk | the three, demo12_rptucn | demo12_rptucn |
  | L25, L26 with L28 | demo12_ucnoslk | demo12_rptucn | demo12_rptucn |

  L10-11 are declarations. L21, L27 and L29 run in all four cases: the scratch
  symbols end empty.
- **What no reference proves.** The order of the three includes (EQE, EQG,
  EQL), and with it which of a LO and a UP row at one entry is kept: no
  reference has a marginal in both. Nor two rows of one include at one entry:
  static and dynamic (which does not come from TIMES data, ppmain.mod L1177),
  or two levels of TSL. These rest on GAMS's own par_uc.rpt on the random
  states and on the hand-made dump.
- **The crafted case** `demo12_rptucn`: one LO and one UP row that bind in each
  of the eleven families, and the constraint LU_UCRT with LO and UP of the same
  value. In the GAMS reference, as in TIMES.jl's own solve, only the LO row of
  LU_UCRT has a marginal (EQG_UCRT; none in EQL_UCRT), in both variants and with
  both solvers, so it does not prove the order of the includes. The reference
  (GAMS 54.6.1, 2 Jan 2027, REDUCE off and as run) passes layers 1 to 3 from
  the DD files and from the input dump.
- rptlite.rpt L158, just before these lines, is row 15's.

## Change 24, part 2, as built (2 Jan 2027)

The report steps give NA where GAMS 54 gives NA.

- **Where.** In the report code alone (`src/report/rpt_state.jl`, "NA"); `src/model/gams_data.jl`, which the generator
  shares, is not changed. NA is a Float64: a NaN with a mark of its own (`RPT_NA`, `rpt_isna`). `+`, `-`, `*` and
  `/` of `GNum` already keep it. Powers do not follow GAMS, which gives NA: for example `gpow(NA,2)` is a plain NaN, `gpow(NA,0)` and
  `gpower(NA,0)` are 1, `gpow(0,NA)` is 0. No report line translated so far has an NA in a power. A NaN that
  Julia makes itself has no mark: it is never written as NA, and layer 4 reports it.
- **What is read.** NA in every marginal, and in the parameters the reports make from marginals (`RPT_NA_PARAMS`, 26
  names, also with the prefix S; the next point). NA in any other parameter, in a level or in a bound is refused, as before.
- **Which parameters.** Every line of the v4.9.8 source that reads a marginal, or a parameter filled from one, was gone through.
  - In the list, and written by this branch: PAR_FLOM, PAR_IREM, PAR_XPRI, PAR_IPRIC, PRC_YMAX, REG_IREC, CST_IREC, PAR_ACTM, PAR_CAPM,
    PAR_NCAPM, PAR_COMPRDM, PAR_COMNETM, PAR_COMBALEM, PAR_PEAKM, VAL_FLO, PAR_CUMFLOM, PAR_UCMRK, PAR_UCSM, PAR_RTUS, PAR_URTS.
  - In the list ahead of their change: REG_ACOST (item 'IRE', cost_ann.rpt L195) and CST_PVP (item 'IRE', L182, made from PRC_YMAX when CST_PVP
    has a record), change 11; PAR_UCRTP (rptmisc.rpt L157-158), VDA_EMCB (L223-228, from PAR_COMBALEM), PAR_RTCS (L238, from PAR_PEAKM) and
    PAR_NCAPR (L241-265, from PAR_COMBALEM, VDA_EMCB and PAR_RTCS), change 14.
  - Left out, F_INOUTS: L139 of rptmisc.rpt puts PAR_COMBALEM times a flow in it, L140 reads it and L141 clears it, all in one
    step (`rptmisc_valflo!`). Everywhere else it holds flows, where an NA should be refused.
  - Left out, refused parts of the report: PASTSUM, BC_INVACT, BC_INVTOT (rpt_objc.rpt L103-121, BENCOST); PAR_UCFXM, PAR_UCLOM,
    PAR_UCUPM, PAR_COMBALGM (rptmain.rpt L245-267; rptmisc.rpt L65 fills PAR_COMBALGM from a level); PAR_CUMCOMM, PAR_RET and the other
    parameters of solputta.ans; the MACRO files.
  - Left out, extension reports not translated yet, to be added with the step that needs them: CM_MAXC_M (rpt_par.cli L65-66); PAR_BPTM, PAR_CONDM,
    PAR_HEATM, ELE_BPTM, ELE_CONDM (rpt_ext.ier L29-50); ECB_NCAPR, PRC_YMIN, COEF_LMS (rpt_ext.ecb L27-51, from PAR_NCAPR). L35 of rpt_ext.ecb
    raises PAR_NCAPR to a power, so its translation has to deal with an NA base.
  - Left out, not the report code: PAR_UCR and PAR_CUMFLOM of a stepped run (solve.stp L288-301), SOL_BPRICE and DAM_COEF (wrtbprice.mod
    L17-24), PAR_IPRIC in bnd_ire.vda. SOL_ACFR (wrtbprice.mod L30) reads REG_ACOST, but not its item 'IRE' (ANCAT, L12), so it gets no NA.
- **Four places needed a line of their own.** cost_ann.rpt L139 (the maximum is NA if one price is), L148 and L160 (an
  NA price times a flow PAR_IRE does not have is NA) and L136 (an absent IRE_FLO times an NA marginal is 0, but NA when
  IRE_CCVT, RS_FR or IRE_TSCVT has an EPS or infinite entry anywhere), and rptmisc.rpt L31 (an NA in VAR_CAP.M gives way to
  EQE_CPT.M). `rpt_gmin` is there for change 14.
- **Stops lifted**: NA alone. **Stops kept**, each where GAMS has an execution error or the value UNDF:
  - UNDF in any value a report reads (`_column_param`);
  - a division by zero or EPS: PRC_ACTFLO (sol_flo.red L22, where GAMS may skip the term instead: K5; sol_ire.rpt L15),
    IRE_FLO and COEF_PVT (cost_ann.rpt L145, L151), COEF_OBJINV of EPS (rptmisc.rpt L44), COEF_PVT (rptmisc.rpt L162,
    par_uc.rpt L23, L28), and the divisions of the steps that read no marginal;
  - an infinite price times a flow that is absent or EPS (cost_ann.rpt L148, L160).
- **Not pinned down**: L130, L136 and L145 with IRE_CCVT or RS_FR absent and an NA marginal. GAMS then gives 0 or NA
  by rules not found. TIMES.jl gives 0 at L130 and L145; at L136 it gives NA where IRE_FLO has a record (and where it has none, by the
  rule above). ppmain.mod L741 and L980-986 fill both for every trade link, so no TIMES run gets there.
- **Proof.** Layer 4 at 1e-6 on `demo12_rcapblk`, both variants: every record equal, NA equal to NA, in every symbol made from
  a marginal: 9,548 NA records in as_run and 8,804 in reduce_off, and the same numbers with HiGHS (`final_highs/`).
  The symbols that still differ are those that differ in an ordinary run: later files write or clear them.
- **Random states.** The report lines as they stand in the source, in GAMS 54.6.1, on 3,000 small random states
  without TIMES data (600 for each of: sol_flo.red with sol_ire.rpt; cost_ann.rpt L126-160; rptmisc.rpt L11-64; L135-183; par_uc.rpt),
  with the marginals all NA, mixed, or without NA, and absent and EPS factors: 2,349 equal (190,379 records,
  94,985 of them NA); in 649 both sides stop; in 2 only TIMES.jl stops, at K5, and it
  does so with plain numbers in place of the NA too.
- **Crafted case** `demo12_rptmip`, for what `demo12_rcapblk` does not reach. TIMES.jl with HiGHS
  solves it to a zero gap (57 integer columns, all eleven families of user-constraint rows). Its GAMS reference (2 Jan 2027, CPLEX
  and HiGHS, both variants, solved with OPTCR 0) agrees at layer 4, 1e-6, in every symbol made from a marginal. NA records, each equal to NA:
  11,676 in as_run with either solver; in reduce_off 10,936 with CPLEX and 10,932 with HiGHS.

## Change 24, part 1: the reports of a mixed-integer run, findings (2 Jan 2027)

Written before the code; the rows on a product with an absent factor were completed with part 2. GAMS 54.6.1;
small programs without TIMES data, and the reference of `demo12_rcapblk` (as_run and reduce_off, CPLEX and HiGHS).

### (a) Why the marginals are NA

- **It is GAMS 54's default, not a setting of TIMES.** GAMS 54 added the model attribute and option
  `requestMarginals`, default -1: marginals are returned only where they cost little, and the solve of the LP with
  the discrete variables fixed, which gave them before, is no longer made for a MIP. CPLEX's option `solvefinal`
  now has the default 0 (release notes of GAMS 54). Where a solver returns no dual solution, GAMS
  sets the marginals of all variables and equations to NA (GAMS user's guide, the chapter on the solve statement).
- **TIMES asks for nothing.** solve.mod L14-18 sets OPTFILE, PRIOROPT, MODELSTAT and TOLPROJ, L24-33 choose the method,
  L37 solves. No file of TIMES v4.9.8 names `requestMarginals` or `solvefinal`, nor does an option file in the
  sources of the open suite models.
- **CPLEX and HiGHS differ only when asked.** `reference/README.md`, "Probes of GAMS and its solvers": with
  `requestMarginals=1`, or `solvefinal 1` in `cplex.opt`, CPLEX returns the marginals of the fixed LP; HiGHS returns NA all
  the same.
- **What a user's run gives.** With GAMS 54 and CPLEX or HiGHS: NA in every marginal and in every report made from one. With
  an earlier GAMS and CPLEX's old default: numbers, those of the LP with the investments fixed.
- **Recommendation; the harness is not changed.** Keep the references as they are: NA is what a user
  of GAMS 54 gets, and both solvers agree on it. If numbers are wanted, make one extra CPLEX reference
  with `requestMarginals=1`, and not in place of this one: the marginals of a fixed LP are often not unique, so a
  comparison at 1e-6 would need the cross-evaluation layer 3 uses.

### (b) GAMS's arithmetic with NA

| Expression | Result |
| --- | --- |
| NA with `+`, `-`, `*`, `/`, `**`; a number, EPS, zero or INF on the other side | NA (0*NA, EPS*NA and NA**0 too, both operands scalars), but for the next row and NA/0, NA/EPS below |
| a negative base (also -INF) `**` NA | execution error, UNDF |
| NA with UNDF | UNDF |
| NA/0, NA/EPS | execution error, UNDF |
| -NA; ABS, ROUND, SIGN, SQR, EXP, LOG, FLOOR, POWER of NA | NA |
| MAX, MIN, SMAX with an NA among the arguments | NA |
| `NA = NA`; `NA = x`; `NA <> x` | 1; 0; 1 |
| `<`, `<=`, `>`, `>=`, `and`, `or`, `not` with NA | NA, which a `$` takes as true |
| `$NA` | true; so are `$(NOT NA)`, `$(NA>0)`, `$(ABS(NA)<z)` |
| `x $= NA`, `x = NA` | a record NA, also where there was none |
| in a GDX, in `gdx2veda` | the special value NA; 9999999999 (rule V4 of the Veda writer) |

In an indexed statement GAMS skips records, so the form decides what an absent factor does:

| Form | Where the first is NA and the other has no record |
| --- | --- |
| `p(i)*q(i)`, two parameters, either order, `=` or `$=`, in a SUM too | NA (the effect of G136) |
| `v.M(i)*q(i)`, a marginal and a parameter, either order | 0, no record; with q EPS: NA |
| `v.M(i)*q(i)*f(i)*...`, q absent | 0; but NA when a factor after q has an EPS or infinite entry anywhere, also at labels the statement never reads (G136's rule; found with the random states of part 2) |
| `SUM(j$q(j), q(j)*v.M(j))` | 0 |
| `ROUND(v.M(i)*q(i),7)$Z` | NA: ROUND is evaluated for the record of the `$` on its left; 0 when Z is 0 |
| `x(i)$(v.M(i)*q(i)) = v.M(i)/q(i)` | nothing is assigned; with q EPS the condition holds: division by zero, UNDF |
| `v.M(i)*(1/q(i))`, `v.M(i)/q(i)` | division by zero, UNDF; also with q EPS |
| `w.M(i)$(NOT w.M(i)) $= e.M(i)`, w.M NA | w.M takes e.M, where that is a value, EPS or NA; else it stays NA |

Beside the question: with plain numbers INF-INF is 0 in GAMS, INF/INF is 1, and 0*INF is an execution error.

### (c) The report steps

On this branch. "Reached": by `demo12_rcapblk`. Without this change every step that reads a marginal stops in
one place, `_column_param` (src/report/rpt_state.jl), at the first NA of the column it reads.

| Step | Reads | Today | In GAMS | Reached |
| --- | --- | --- | --- | --- |
| rptlite.rpt L15-139 | no marginal | goes on | | |
| sol_flo.red L22, L27-28 (PAR_FLOM, VAR_ACT.M) | VAR_ACT.M, VAR_FLO.M, VAR_IRE.M | stops | NA | yes; PAR_FLOM in as_run only |
| sol_ire.rpt L15 (PAR_IREM) | VAR_IRE.M, VAR_ACT.M | stops | NA | yes |
| rpt_obj.rpt, eqobjvar.rpt, cost_ann.rpt L13-121 | no marginal | goes on | | |
| rpt_objc.rpt L9 | VAR_NCAP.M: removes those of RTP_OFF | stops | the others stay NA | read, but there is none to remove |
| cost_ann.rpt L127-146 (PAR_IPRIC, PAR_XPRI) | EQ_IRE.M | stops | NA; L136, an absent IRE_FLO: the third row of the table above; L139: the maximum is NA if one price is | yes, not L143 |
| cost_ann.rpt L148, L159 (PRC_YMAX, CST_IREC) | PAR_IPRIC | stops | parameter times parameter: NA also where PAR_IRE has no record | yes |
| cost_ann.rpt L150-152 | PRC_YMAX, PAR_IPRIC | stops | NA | yes, not L152 |
| rptmisc.rpt L21 (PAR_ACTM) | VAR_ACT.M | stops | NA, also where R_DF is absent; nothing with RPT_OPT(ACT,2) < 0 | yes, not the second |
| rptmisc.rpt L22-24 | EQ*_ACTBND.M | stops | NA; 0 where R_DF is absent | yes |
| rptmisc.rpt L31 | VAR_CAP.M, EQE_CPT.M | stops | `NOT NA` holds: EQE_CPT.M replaces an NA | yes, but both are NA |
| rptmisc.rpt L38, L44 | VAR_CAP.M, VAR_NCAP.M | stops | NA; L44 nothing where COEF_OBJINV is absent | yes |
| rptmisc.rpt L51, L53, L62-64 | VAR_COMPRD.M, VAR_COMNET.M, EQ*_COMBAL.M, EQ_PEAK.M | stops | NA | yes |
| rptmisc.rpt L138-140 (VAL_FLO) | PAR_COMBALEM | stops | NA | no: RPT_OPT(FLO,3) is not set |
| rptmisc.rpt L152 (PAR_CUMFLOM) | VAR_CUMFLO.M | stops | NA | yes |
| rptmisc.rpt L155-158 | EQE_UCRTP.M | not on this branch (change 14) | NA | |
| rptmisc.rpt L159-162 (PAR_UCMRK) | EQ*_FLOMRK.M | stops | NA; nothing for a row of RX_MARK | no |
| rptmisc.rpt L176-183 (PAR_UCSM) | VAR_UC*.M | stops | NA | yes |
| par_uc.rpt | EQ*_UC*.M | stops | NA | no: VAR_UC is YES |
| rpt_dam.mod L13, L45 | VAR_OBJ.M; REG_ACOST | stops | L13 removes the marginal; L45 copies an NA | no |
| times2veda.vdd | every report parameter | goes on | 9999999999 | yes |

UNDF stops in the same place, for every column; GAMS has it only after an execution error. An infinite
marginal or price is read, and stops only where GAMS divides by zero or multiplies it by zero.

**The branches not merged yet**

- Change 14 (`rptmisc_lev.jl`, and L155-158 in `rptmisc.jl`): reads PAR_COMBALEM and PAR_PEAKM inside
  `MIN(0,...)` and compares results with zero. The minimum must give NA where an argument is NA, and the condition on
  it is then true. It also reads EQN_UCRTP.M and writes PAR_UCRTP.
- Change 15 (`rpt_finish.jl`): reads REG_ACOST and AGG_OUT; only REG_ACOST can hold NA (its 'IRE' item, change 11).
- Change 22 (`bnd_ire.jl`): already takes NA in an earlier run's PAR_IPRIC and puts it into the model's data, outside the
  report code. Its refusal to write a base run without duals is about TIMES.jl's own solve and is not
  touched by this change.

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
