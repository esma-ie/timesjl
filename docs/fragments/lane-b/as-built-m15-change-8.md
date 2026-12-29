kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 8 as built (27 Dec 2026; split 28 Dec 2026)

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
run file's `$SETLOCAL` (G62). The switch table of the lane's handoff
(28 Dec 2026) lists, for each switch, every line that sets it and every
guard that reads it. Each check is exact at that line where the source
sets its switch again after maindrv.mod L23 nowhere, or at a line the
check models (init_ext.vda L134-135 for POWERFLO, powerflo.vda L221 for
IREAUXBAL, pp_qack.mod L212 for XTQA; for XTQA, VDA and DEBUG it compares
TIMES.jl's side as `qack_prep.jl` does, on `run_switches`' raw value).
Four cases are not exact: SOLMIP,
whose global the source sets again at five places after maindrv.mod (all
refused on their own data but prepret.dsc L39, which any DSC YES that
reaches it without init_ext.dsc's global NO can reach, such as a run
file's own `$SET DSC YES` or a `$SETGLOBAL DSC YES` after `$BATINCLUDE
initmty.mod` on a run that did not load the DSC extension there: let
through, M1.5 change 18); MIXLP, NONLP and
SOLMIP under the run's own SOLVE_NOW NO, which skips the solve
(solve.mod L22), and VDA `Yes` (both refused wider than GAMS); and the
17 names of d3 (wider than GAMS, as d3 is worded).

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
  d2); a solve method other than LP (solve.mod L24-25, L32-33:
  '%MIXLP%%NONLP%P'); SOLMIP YES (L31); GAMS_CGI WWW (maindrv.mod L50,
  solve.mod L44); DATAGDXI YES with DATAGDX YES where setglobs.gms L13
  reads it (L21; initmty.mod L489 sets that global from DATAGDXI); the run
  file's own `$SET POWERFLO` not YES in any case (its reads are `$IFI`) on
  a model with grid data (init_ext.vda L133-135, evaluated on the data
  compiled so far; GAMS then leaves out the parts of powerflo.vda that
  follow POWERFLO but still includes its DECL part where PRC_REACT is
  DEFINED: mod_vars.mod L95, G72); IREAUXBAL wherever GAMS pastes the
  run's text at cal_ire.mod L30 (a run file's own `$SET`, or a global the
  run sets on a model where powerflo.vda DECL does not replace it at
  L221); VDA not exactly YES (eqmain.mod L23, uc_cap.mod L36); and GAMS
  and TIMES.jl disagreeing on the extended QA checks (pp_qack.mod
  L212-213: VDA is YES from initmty.vda L8, while TIMES.jl reads it from
  the run file's `$SET` line).
- At `$BATINCLUDE initmty.mod`: an argument other than VDA, DSC (with the
  DSC extension loaded by the switches) and the harness's TJLREF that has
  a stage file (initmty.mod L473, L476; main_ext.mod L20 includes
  `<stage>.<name>` where it exists). At initmty.mod L502: the
  `$INCLUDE _dd_.dd` of the data loaded from a GDX file (DATAGDX,
  L492-506), which until now stopped as a file not found.

The split (James, 28 Dec 2026): a rule for every option the translated
code takes from `run_switches` (src/run.jl), set in a form `run_switches`
reads otherwise than GAMS, was in change 8 until the third reading. It
compared the value at the maindrv.mod line, not where GAMS reads it: it
refused `$SETLOCAL POWERFLO NO` on a grid model, which GAMS runs as
TIMES.jl does (init_ext.vda L134), and let `$SETGLOBAL TIMESED YES`
through, which setglobs.gms L339 resets to 0. It left change 8 and is
M1.5 change 18, "run switches read as GAMS compiles them".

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
misses its GAMS test lets through (ERR_ABORT `no`, SOLMIP `yes`, GAMS_CGI
`www`, MIXLP `''` and `L`, DATAGDXI without DATAGDX YES, `$SETLOCAL
POWERFLO NO` on a grid model, an initmty.mod argument without files, a
false `$IF`, a `$SET` inside a DD file), and each spelling of the switch
table (`$SET`, `$SETGLOBAL`, `$SETLOCAL`, a DD file's `$SET` and
`$SETGLOBAL`, `--NAME=`), on demo12.run and demo12_pf.run.
Inventory: 56 lines to settle (`scripts/m15_controls.toml`; 54 before the
split, which gave BOTIME's pending line back and added DSC's).
