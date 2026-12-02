# M1.6 reporting and Veda `.vd` output: scope and gate (2 Dec 2026)

Source: TIMES v4.9.8, etsap-TIMES/TIMES_model @ `7064680`. This file holds
what is decided about M1.6 and its gate. The list of changes, one
GAMS file or family each, is added when the translation starts; no report
code is written yet. M1.6 started on 27 Nov 2026 with the reference harness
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
| wrtbprice.mod | 35 | maindrv.mod L121-122 (%TIMESED%). Translated in M1.3 change 69 (`src/prep/elastic.jl`), except L21-25 (damage, change 69b) and L30: SOL_ACFR under ANNCOST LEV reads the report parameter REG_ACOST, refused until M1.6 |
| times2veda.vdd | 163 | `gdx2veda`: what goes into the `.vd` files |

Still to read before the change list is written: which of eqobjinv.rpt,
eqobjfix.rpt, eqobjvar.rpt, eqobsalv.rpt, eqobjels.rpt and rpt_objc.rpt the
files above include, and under which options.

Not translated in Phase 1, refused with a message: `rptmain.rpt` (SOLVEDA
YES without VDA; m16-q6), `rpt_ext.ecb` (BENCOST), `rptmain.tm`,
`rpt_ext.msa` and `rpt_ext.mlf` (MACRO), `rpt_ext.cli`, `rpt_ext.ier`,
`atlearn.etl` (ETL). `rptmain.stc` comes with the stochastic changes
(`docs/m13-plan.md`, changes 71 to 76). `dumpsol.mod` (DUMPSOL YES) and
`solputta.ans` (SOLANS YES): refused with a message (m16-g4).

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
   1e-6. On every core-tier run with a `postsolve/`, REDUCE off and as run,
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
   which wrtbprice.mod L30 reads. The inventory of M1.5's criterion 1 names every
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
