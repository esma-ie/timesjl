kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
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
