kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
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
