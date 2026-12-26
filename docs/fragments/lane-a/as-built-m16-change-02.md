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
  mark the symbol written. The dump does not hold GAMS's label order (its
  label list is not it), so the sort uses an order derived from the records
  of `postsolve/` (`gams_label_rank`, G68): GAMS's wherever those records link
  two labels (`label_relation`), a guess elsewhere. A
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
  type's defaults (G70); the same value columns on both sides (a column one
  side lacks is a difference); set element text equal; an alias aliasing the
  same set. Records are matched by key. Their order is checked apart, for
  every symbol whose records are not in the same order on both sides: a
  failure (`:order`) only where it can be trusted, that is a written symbol
  not sorted in the state's order, or two records next to each other in
  `final/`, both in the state, that the state has the other way round where
  the records of `postsolve/` fix the order of their labels; every other
  order difference is listed as `order_free`, not a failure (G68).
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
  `--veda-compare A B` two folders; `--order-proof` measures the derived
  order against `final/`'s (`order_proof`). Exit status 1 on a mismatch, a
  load that is not lossless, Veda files that differ, `--veda` on a run
  without `vd/`, or (`--order-proof`) a pair of `final/` against an order
  `postsolve/` fixes; with `--gate` also on a work list that is not empty.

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

Checks (`test/unit/test_rpt_layer4.jl`; with `TIMESJL_LAYER4_REFERENCE`
also on GAMS's demo12 dumps, w1, 26 Dec 2026): `postsolve/` of demo12
`reduce_off` and `as_run` read back exactly (1,150 symbols, 128,211 and
108,498 records), directly from the files and through the report
functions, but for 12 scalars whose plain 0 reads as absent (the same
value); a copy of `final/` with one value changed by 1e-5 is reported (on
the work list for a symbol not written, a mismatch for one written), by
1e-7 it is not; the same for a copy of a `.vd` file; GAMS's Veda files
compared with themselves have no difference, and their records equal
`reference/python/vdparse.py`'s. The order derived from `postsolve/`
contradicts no pair of records of `final/` on demo12, OTCGEN gc_ref and
OTNYC s1_nyc_ref (v4.9.8, both variants: three label universes); it has
OTHCOM's first pair the other way round on OTCGEN and OTNYC, a pair
`postsolve/` does not fix, which layer 4 lists without failing.
