# The Arrow v1 output of TIMES.jl: the solution

What `run_model` writes after a solve: the level and marginal of every
variable and equation of the model it solved, as Arrow files that any Arrow
reader opens (Julia's Arrow.jl, Python's pyarrow, R's arrow, DuckDB, Polars).
This page gives the folder layout, the names and the units of every column.
It is M1.6 change 1 (issue #97; `docs/m16-plan.md`, "The changes", row 1, and
gate criterion 6).

The layout is the one the reference harness writes from GAMS's GDX files
(`reference/python/gdx2arrow.py`, format version 1). The same reader opens
GAMS's results (the harness's dumps) and TIMES.jl's, so they can be compared
with no conversion. The input dump TIMES.jl writes from DD files
(`write_dump`), the base prices of an elastic demand run (`write_bprice`) and,
from M1.5, the restart points (m16-q7: an Arrow dump folder is the
restart-point format) use the same layout with other contents.

## Where it goes

| Run | Folder |
| --- | --- |
| One solve (`run_model(...; solve=true)`, the default) | `<out>/solution/` |
| A stepped run (`$SET TIMESTEP n`) | `<out>/steps/<k>/solution/`, one folder per step k = 1, 2, ...; no `<out>/solution/` |
| `run_model(...; write_solution=false)` | nothing |

`<out>` is `run_model`'s `out` (a new temporary folder by default). By hand,
`TIMES.write_solution(tm, dir)` writes the solution of a solved `TimesModel`
to `dir`, and `TIMES.write_step_solution(st, out, info)` that of one step of
a stepped run (from the `step_hook` of `solve_stepped!`).

### Why one folder per step

A stepped run solves one model per step (`solve.stp`, the loop at L109-321,
TIMES v4.9.8). Each folder is a complete solution dump of one step's model,
in exactly the layout of a single solve:

- the same reader opens it (`load_dump`), and every symbol keeps GAMS's own
  dimension and domain, so a step's folder compares with the harness's dump
  of GAMS after the SOLVE of that step (`steps/<k>/final/`) as it is;
- the steps have different models (rows over the periods of the step,
  maindrv.mod L38-40), so one folder holds exactly one model's rows and
  columns;
- a step column would be an index GAMS does not have. In a stochastic run
  the state of the world (SOW) is already an index of the variables and
  equations themselves (`VAS_*`, `ES_*`: `%SOW%`, `%SWT%`, set by `SW_TAGS`
  of stages.stc L12, which maindrv.mod L65-66 include and apply),
  so it is a domain column of the symbol, `d<n>`, as in GAMS; the step stays
  out of the symbols.

What a step's folder holds: the values the solver left at the end of the
SOLVE of that step (solve.mod L37; solve.stp L294), for the rows and columns
of that step's model. Its columns of the earlier steps' periods (BACKWARD)
are set at solve.stp L199-233: VAR_ACT, VAR_FLO, VAR_IRE, VAR_SIN, VAR_SOUT,
VAR_UPS, VAR_UPT, VAR_UDP, VAR_COMNET, VAR_COMPRD, VAR_ELAST and VAR_DAM
(L200-212), VAR_SCAP (L220) and VAR_BLND (L233) are fixed at their levels;
VAR_NCAP is fixed at MAX(EPS, level) (L214); VAR_CAP is freed (UP = INF, LO
= 0; L215-216). Not fixed there are, among others, VAR_RCAP, VAR_RLD and the
period-indexed UC slacks (VAR_UCT, VAR_UCRT, VAR_UCTS, VAR_UCRTS). L250-255,
inside `IF(MY_FYEAR, ...)` (L236), would loosen the fixing of VAR_IRE, and
of VAR_ACT under REDUCE, to a band around the level (TOLX); MY_FYEAR is set
only when %RTPX% is X (L46; maindrv.mod L41), which needs REG_FIXT to be
defined; REG_FIXT is always declared (initmty.mod L289), but is defined only
with FIXBOH (without it, setglobs.gms L11 $KILLs it, so maindrv.mod L41's
`$IF DEFINED REG_FIXT` is false); `solve_stepped!` refuses FIXBOH
(`stp_init!`), so those lines never apply here. Its columns of the later
periods (FORWARD) are set at L266-282: VAR_ACT, VAR_FLO, VAR_SIN and
VAR_SOUT (L268-272), VAR_COMNET, VAR_COMPRD and VAR_ELAST (L274-276) and
VAR_BLND (L281) are fixed at zero. L268-272 run over
RTP_VINTYR(R,V,FORWARD(T),P), and V (an alias of MODLYEAR, setglobs.gms
L147) is without the pending periods in a step (solve.stp L115,
`V(FORWARD) = NO`): so L268-272 fix what earlier vintages do in a pending
period and leave a pending vintage's own records alone (as
src/model/bnd_stp.jl says). VAR_IRE is not fixed (its line is commented out,
L270); VAR_CAP gets LO = 0 and UP = CAP_BND's upper bound where one is given
(L278-279). The other columns of those periods are not touched there: among
others VAR_NCAP, VAR_UPS, VAR_UPT, VAR_UDP, VAR_SCAP, VAR_RCAP, VAR_RLD,
VAR_DAM and the UC slacks. Whether they are in a step's model at all is not
confirmed from the source: the rows are over the step's periods (SUBT,
maindrv.mod L38-40), but solve.stp alone does not show that no row of a step
reaches such a column. GAMS fixes VAR_ELAST (L211, L276) and VAR_DAM (L212,
only under `$IF DEFINED %VAR%_DAM`); TIMES.jl's step bounds translate L211
and L276 since M1.3 change 77b, with bndmain.mod L20-21 after each step;
L212 is not translated until change 77c, and a stepped run with damage costs
is refused (src/model/bnd_stp.jl L42-46). It does not hold what
solve.stp does after that SOLVE: the zero marginals of VAR_UC, VAR_UCR and
VAR_CUMFLO given their saved value (L299-301), and the statements after the
loop (L325-330; L330 only under MY_FYEAR). The run's merged point
(SOLVEOPT=MERGE, L286: every variable with the level of the last step that
solved it) is not written; `solve_stepped!` keeps it in memory (its point
store).

## The files of a folder

| File | Contents |
| --- | --- |
| `manifest.json` | the folder's header and one entry per symbol (below) |
| `uels.arrow` | one column, `uel` (string): every label used, in the order first met |
| `<SYMBOL>.arrow` | one file per variable or equation with at least one record, named after the symbol (`VAR_ACT.arrow`, `EQG_COMBAL.arrow`) |

The `.arrow` files are Arrow IPC files (the Feather v2 format), written by
Arrow.jl without compression; the harness writes the same layout with zstd
compression. Every Arrow reader opens both.

### manifest.json

| Key | Value |
| --- | --- |
| `format` | `"timesjl-dump"` |
| `format_version` | `1` |
| `content` | `"solution"` |
| `source` | a line on where the solution comes from (the run's name) |
| `solver` | the solver and its version, e.g. `"HiGHS.jl 1.x.y"` |
| `termination` | JuMP's termination status, e.g. `"OPTIMAL"` |
| `objective` | the objective value, objZ |
| `duals` | `true` when the solver gave marginals; `false`: every `marginal` is NA |
| `times_version` | the TIMES source the model was translated from, e.g. `"4.9.8 @ 7064680"` |
| `uels` | `"uels.arrow"` |
| `step`, `periods` | one step of a stepped run only: its number (1, 2, ...) and its periods (the years of SUBT, as strings) |
| `symbols` | a list, one entry per variable family, then one per equation family (below) |

Each entry of `symbols`:

| Key | Value |
| --- | --- |
| `name` | GAMS's name, as the model's input dump spells it (`VAR_ACT`, `EQG_COMBAL`) |
| `kind` | `"variable"` or `"equation"` |
| `type` | a variable's GAMS type (`"positive"`, `"free"`, ...); an equation's: `"eq"`, `"geq"`, `"leq"`, `"nonbinding"` (=E=, =G=, =L=, =N=). Taken from the model's input dump when it has them (a GAMS dump does; the dump TIMES.jl compiles from DD files does not, K2), else from the model: a variable's sign, a row's sense |
| `dimension` | the number of indices |
| `domain` | the name of the set of each index, as GAMS declares it (`["R", "ALLYEAR", "ALLYEAR", "P", "S"]` for VAR_ACT); `"*"` where none is known |
| `description` | GAMS's text of the symbol |
| `records` | the number of records |
| `file` | the `.arrow` file, or `null` for a symbol with no record |

The variables come in their declaration order (mod_vars.mod, then the
extensions'), the equations in the order TIMES.jl generates their families.

### A symbol's file

One row per record (one column or one row of the LP), in the order the
model generated them. The columns:

| Column | Type | Contents |
| --- | --- | --- |
| `d1` ... `d<N>` | string | the labels of the record's indices, in the order of `domain` (none for a scalar, such as OBJZ) |
| `level` | float64 | a variable: its value. An equation: the value of its variable terms (the row activity; constants are on the right-hand side, as in GAMS) |
| `marginal` | float64 | a variable: its reduced cost (`JuMP.reduced_cost`). An equation: its dual (`JuMP.dual`) |
| `lower` | float64 | a variable: its lower bound (its value if fixed). An equation: its right-hand side for =E= and =G=, `-Inf` for =L= and =N= (no relationship) |
| `upper` | float64 | a variable: its upper bound (its value if fixed). An equation: its right-hand side for =E= and =L=, `+Inf` for =G= and =N= |
| `scale` | float64 | always 1 (TIMES.jl does not scale) |
| `<column>__sv` | int8 | for each of the five value columns, GAMS's special value: 0 an ordinary number, 1 EPS, 2 NA, 3 UNDEF |

Infinite bounds are IEEE `+Inf` and `-Inf` with code 0. NA (code 2, value
NaN) appears only in `marginal`, when the solver gave no marginals. TIMES.jl
writes no EPS and no UNDEF. A zero is written as `0.0`: a solver's `-0.0`
loses its sign, since `-0.0` with code 1 is how the format writes EPS.

### Units

TIMES does not convert units: each value is in the units the model's data
give it.

- `level`, `lower`, `upper` of a variable: the variable's own units: an
  activity in the process's activity unit, a capacity in its capacity unit, a
  flow in the commodity's unit, OBJZ and the cost variables in the model's
  currency.
- `level`, `lower`, `upper` of an equation: the units of the row as GAMS
  writes it. Most balance rows are in the commodity's unit; the objective rows
  are in currency.
- `marginal`: the change in the objective, objZ, for one more unit of the
  variable (a reduced cost) or of the row's right-hand side (a dual). So it is
  in currency per unit of the variable or row. objZ is the total system cost
  discounted to the base year, and the marginals are the LP's raw ones: they
  are not prices per period. The report parameters turn them into prices
  (for example `PAR_COMBALEM`, the marginals of the commodity balances times
  `R_DF`, rptmisc.rpt L62-63, v4.9.8); this output does not.
- The sign of a marginal is GAMS's for a minimisation: a =G= row that binds
  has a marginal of zero or more, a =L= row zero or less; a variable at its
  lower bound has a reduced cost of zero or more.

## Differences from GAMS's GDX

GAMS writes its solution to a GDX file, which TIMES.jl does not write. The
dump of GAMS's solution that the harness makes from it differs in three ways:

- **Records.** TIMES.jl writes the variables and equations of the model it
  generated. GAMS's GDX also keeps a record of a variable or equation with a
  non-default value (a bound or level set by a statement) that no row of the
  model uses.
- **EPS.** GAMS writes EPS for a zero marginal of a nonbasic column or row;
  TIMES.jl writes 0.
- **REDUCE.** Under REDUCE the flows that cal_red.red substitutes are not
  columns, as in GAMS's model, so they have no record. Their levels come with
  the report parameters (M1.6).

The values themselves are the solver's. Two solvers, or one solver on two
machines, can stop at different optima of the same model: compare objectives,
not levels, unless the optimum is unique.

## Reading it

Julia, with the harness's reader in TIMES.jl:

```julia
using TIMES
d = TIMES.Reference.load_dump("out/solution")
act = TIMES.Reference.read_symbol(d, "VAR_ACT")
act.keys                 # [(r, v, t, p, s), ...]
act.values["level"]      # the levels, in the same order
```

Python, with pyarrow:

```python
import json, pyarrow.feather as feather
man = json.load(open("out/solution/manifest.json"))
act = feather.read_table("out/solution/VAR_ACT.arrow").to_pandas()
```

## Checks

`test/unit/test_rpt_solution.jl`: on demo12 with REDUCE off and on (the LP
equal to GAMS's at layer 2), every record of every symbol read back equals
the solver's value exactly (level, marginal, bounds, scale, special-value
codes); the same for every step of the four stepped crafted cases
(demo12_step, demo12_step2, demo12_step3, demo12_steplin); and `run_model`
on demo12_step writes one folder per step, each with its step, its periods
and its objective (equal to GAMS/CPLEX's of that step at 1e-6).
