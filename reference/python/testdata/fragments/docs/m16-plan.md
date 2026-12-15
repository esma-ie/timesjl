# M1.6 reporting and Veda `.vd` output: scope and gate (2 Dec 2026)

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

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
| 18 | The reports as default output of `run_model`: Arrow v1 report parameters and the Veda files; the refusals (rptmain.rpt, DUMPSOL, SOLANS, BENCOST, the MACRO, ETL and extension reports) raised before the solve | rptmain.mod L15, L25, L29-36, L47 | gate criteria 5 and 7 |
| 19 | The report of a stepped run (m16-g2, a) | solve.stp, the statements after its last solve (v4.9.7: L299-301, L325-330), then the reports | demo12_step, step2, step3 against `final/` and `vd/` at 1e-6 |
| 20 | par_uc.rpt, with VAR_UC not YES; after M1.5 translates that option | par_uc.rpt (29; rptlite.rpt L161-164) | layer 4 on M1.5's crafted case |
| 21 | Gate close-out: the core and milestone tiers, timings, the evidence table | | the criteria below |

About four crafted cases for the report options (m16-q4) are made with the
changes that need them (4, 12, 14, 20), each with a GAMS reference from the

## Gate

**Criteria agreed by James on 2 Dec 2026 ("m15-g1 to g5 and m16-g1 to g5
