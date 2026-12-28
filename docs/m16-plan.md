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
| 4 | Declarations and what is held for all reports (costs, auxiliary flows, past investments); RPT_OPT and RPT_FLOTS read | rptlite.rpt L10-134; solsysd.v3 | layer 4: the symbols L122-133 assign |
| 5 | Flow levels and marginals, flows substituted by REDUCE put back; trade flows and their auxiliaries: PAR_FLO, PAR_FLOM, PAR_IRE, PAR_IREM | sol_flo.red (43 lines, included twice, rptlite.rpt L142-143); sol_ire.rpt (20) | layer 4; REDUCE off against as run on every model. Needed by change 22 (GDX_IREBND, criterion 11) |
| 6 | The objective by component, investment and fixed costs, lump-sum investments with DISCSHIFT | rpt_obj.rpt L1-127 | layer 4 |
| 7 | The objective's variable costs and elastic demand costs | eqobjvar.rpt (181, as included at rpt_obj.rpt L128); rpt_obj.rpt L129-149 | layer 4; demo12_ed for the elastic part |
| 8 | The objective coefficients of VAR_NCAP. The BENCOST part (L90-126) refused (m16-q6) | rpt_objc.rpt L1-89 (rpt_obj.rpt L151) | layer 4 |
| 9 | Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L18-123 | layer 4; demo12_lev and demo12_levstd for ANNCOST LEV |
| 10 | Marginal costs of trade: PAR_IPRIC | cost_ann.rpt L124-161 | layer 4; demo12_mrkx (trade between regions). Needed by change 23 (GDX_IPRIC, criterion 11) |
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
