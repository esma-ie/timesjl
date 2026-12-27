kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 8 as built (27 Dec 2026)

James's answers of 19 Dec 2026 to #223 d1 to d4, built as refusals in the
DD reader: `src/dd/controls.jl`, called from three places in `gdollar!`
(`src/dd/compile.jl`): every `$SET`, `$SETGLOBAL`, `$SETLOCAL` and
`$EVAL` (`gcontrol_set!`), and every `$BATINCLUDE` and `$INCLUDE`
(`gcontrol_include!`). `GamsCompile` gains one field, `setby`: whether a
file of the run's own or a TIMES file set each global last. A file is
TIMES's own when it is not a `.run` or `.dd` file and its folder holds
maindrv.mod. Each check mirrors the GAMS test it stands for (`$IF a==b`
case-exact, `$IFI` not, `$IF SET` any value), on the value the files that
maindrv.mod includes see: the run file's `$SET`, else the global; not the
run file's `$SETLOCAL` (G62).

- d3: a file of the run's own that sets one of the 17 names of
  `UNGUARDED_GLOBALS` (CAL_RED, CL, CTST, DECLIF, DFLBL, EXTEND, G2X6,
  GG_WN, INVLIF, OBMAC, PL, PRF, RL, RTS, SEMICONT, SYSPREFIX, UPSCAPS)
  stops the reader at that line, naming the file, the line and the
  source's own `$SETGLOBAL` lines (a unit test reads each of them in the
  pinned v4.9.8 source). setglobs.gms L341-374 guards 14 names
  itself, CTST among them: its guard stops a run file's `$SET CTST`
  (L367-368) but keeps a `$SETGLOBAL` made after initmty.mod (L367 saves
  it, L369 puts it back), so CTST is in the 17 too and its message says
  so. For the other 13 the reader follows GAMS's guard (a run file's `$SET SCUM` stops at
  setglobs.gms L357, now checked by a test).
- At `$BATINCLUDE maindrv.mod` (`controls_unported`): MERGE YES
  (maindrv.mod L83, L112-113; d4); ERR_ABORT NO (err_stat.mod L47, L65;
  d2); MIXLP or NONLP not empty (solve.mod L24-25, L32); SOLMIP YES
  (L31); GAMS_CGI WWW (maindrv.mod L50, solve.mod L44); DATAGDXI YES
  (setglobs.gms L21, initmty.mod L489); the run file's own `$SET POWERFLO`
  not YES in any case (its reads are `$IFI`) on a model with grid data (init_ext.vda L133-135, evaluated on
  the data compiled so far; GAMS then leaves out the parts of powerflo.vda
  that follow POWERFLO but still includes its DECL part, which tests
  PRC_REACT: mod_vars.mod L95, G72); the run file's own `$SET IREAUXBAL` (cal_ire.mod
  L30, which it pastes in place of powerflo.vda L221's global); VDA not
  exactly YES (eqmain.mod L23, uc_cap.mod L36); GAMS and TIMES.jl
  disagreeing on the extended QA checks (pp_qack.mod L212-213: VDA is YES
  from initmty.vda L8, while TIMES.jl reads it from the run file's `$SET`
  line); and an option of `RUN_SWITCHES` (the names the translated code
  takes from `run_switches`) whose value where GAMS reads it differs from
  the one `run_switches` reads: set behind a `$IF`, second on a dollar
  line, by a `$SETGLOBAL` in an included file, or read by `run_switches`
  where GAMS does not see it (a `$SETLOCAL` of the run file, inside
  `$ONTEXT`, after maindrv.mod). A unit test checks that every name `src/`
  reads through `gswitch`, `tm.switches` or `yes(...)` is in `RUN_SWITCHES`.
- At `$BATINCLUDE initmty.mod`: an argument other than VDA, DSC (with the
  DSC extension loaded by the switches) and the harness's TJLREF
  (initmty.mod L473, L476). At initmty.mod L502: the `$INCLUDE _dd_.dd` of
  the data loaded from a GDX file (DATAGDX, L492-506), which until now
  stopped as a file not found.

Not refused here, as #223 d1 decided: DAMAGE NO and SOLVE_NOW NO (changes
9 and 10 translate them); PUNITS, RPT_TOP and SOLVEDA 1 (M1.6). The
refusals stop a run compiled from its DD files (`run_model`,
`scripts/m13_gate.jl --from-dd`); a model built from a GAMS dump with
switches given by hand (`TimesModel(dir; switches)`, the gate from the
input dump) does not pass through them. `run_model` does not catch an
`UnportedError` raised while it compiles, so these stop it with the error
rather than with `status = :not_translated` (as the reader's earlier
refusals do).

Proof: `test/unit/test_m15_controls.jl` (CI), every refusal and the near
miss its GAMS test lets through (ERR_ABORT `no`, SOLMIP `yes`, GAMS_CGI
`www`, MIXLP `''`, a false `$IF`, a `$SET` inside a DD file, a DD file's
`$SETGLOBAL REDUCE` hidden by the run file's `$SET`), on demo12.run and
demo12_pf.run. Every open suite model and crafted case compiles from its
harness run file with none stopped (100 runs). Inventory: 54 lines to
settle, from 88 (`scripts/m15_controls.toml`).
