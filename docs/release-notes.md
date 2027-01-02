# TIMES.jl 27.0.0: release notes (preview)

**A preview, not the complete release.** Version 27.0.0, tag `v27.0.0`, is the
first GitHub release of TIMES.jl: a snapshot of the verified `main` branch,
published so that it can be installed by its tag and cited by its version.
Phase 1 (the faithful translation of TIMES from GAMS) is not finished: its
complete release is milestone M1.7, later. Interfaces may still change before
then.

- Package name `TIMES`, repository `esma-ie/timesjl`. No rename and no
  registration in Julia's General registry yet: install it from its GitHub
  address and tag (below).
- No DOI: cite the version (below).
- Written on `main` at `d6898e4` (21 Dec 2026). The sections on milestones and
  refusals are brought up to date on the commit that is tagged.

TIMES.jl is an independent project of ESMA Ltd. It is not an official IEA-ETSAP
product and is not endorsed by IEA-ETSAP or the TIMES maintainers.

## What the preview holds

TIMES.jl reads a TIMES model from its own `.run` and DD files, preprocesses it,
builds the LP and solves it with HiGHS, without GAMS. On the five core models of
the M1.3 gate (TIMES_Demo demo12, TIMES-NZ-steady, OTCGEN, OTNYC and OTUS9r),
its preprocessing matches GAMS's at 1e-9: every set and parameter at each
checkpoint from GAMS's input dump to its ppm dump (the end of preprocessing),
REDUCE off and as run. In CI, demo12's model
matches GAMS's matrix and objective (layers 2 and 3), and on OTUS9r GAMS's CPLEX
optimum was cross-evaluated in TIMES.jl's model (layer 3 one way, #61); see
"Validation" below and `docs/m13-plan.md`, "Gate close-out". Those checks were
made against TIMES v4.9.7 references. Against v4.9.8, the five GAMS files that changed
were checked on crafted demo12 cases, and GAMS v4.9.8 gives the same data, matrix
and objective as v4.9.7 on demo12 and the earlier crafted cases (`docs/m13-plan.md`,
"The move to v4.9.8"). The larger models' checks against their v4.9.8 references
are part of the release pass. It does not write TIMES's report parameters or VEDA
`.vd` files yet (M1.6), and the features in "What TIMES.jl refuses" stop a run
with a message that names the GAMS file.

| Milestone | Scope | State in this preview |
| --- | --- | --- |
| M1.0 | Repository, CI, GAMS reference harness, comparison tool | gate passed 18 Oct 2026 |
| M1.1 | Variables, core and VDA equations, bounds, objective | gate passed 21 Oct 2026 |
| M1.2 | Coefficients (`coefmain.mod`, `coef_*.mod`) | gate passed 31 Oct 2026 |
| M1.3 | Preprocessing (`ppmain.mod`, `pp_*.mod`, VDA preprocessing, REDUCE) | gate passed 25 Nov 2026. Open before Phase 1 closes: the stochastic model (its DD reader and the scenario tags of every equation are in), damage costs from a base run |
| M1.4 | The reader of `.run` and DD files, without GAMS | gate passed 25 Nov 2026 |
| M1.5 | Run options | in progress, gate not passed. Translated: stepped (myopic) runs, the OBJ variants and OBLONG, ANNCOST LEV, the solver option file (`highs.opt`). The inventory of TIMES's 235 control variables (`scripts/m15_controls.toml`) classes every one; its open items are listed in `docs/m15-plan.md`, "Gate" |
| M1.6 | Reporting and VEDA `.vd` output | in progress, gate not passed. In: the solution of every solve as Arrow files (levels and marginals of every variable and equation) and the reference harness for the reports. Not yet: the report parameters and the `.vd` files |
| M1.7 | The complete Phase 1 release | not started: waits for the M1.5 and M1.6 gates |

Still to come in Phase 1, before M1.7 (scope decided on 15 Dec 2026): the
retirements in blocks of the DSC extension, ETL, the gas-grid pressure points, the
ECB, CLI, ABS and IER extensions, and the run options VALIDATE, PREP_ANS and
INTEXT_ONLY; the DSC lumpy investments and the PTDF candidate lines if the open
solver HiGHS accepts their SOS1 and semi-continuous variables; the discrete unit
commitment, checked against CPLEX. After M1.7, as their own plan: MACRO,
TIMES-Micro, damage costs in their nonlinear form and the mixed-integer nonlinear
combinations. MCA stays refused (the code refuses it). BENCOST stays outside
Phase 1 but is not refused by the code yet: a run that sets it goes on without a
message (see the last table of "What TIMES.jl refuses").

The speed work (Phase 2) is not in this release: it is kept on the branch
`phase2-speed` until the Phase 1 release, and `main` holds the source as
translated from GAMS.

## GAMS baseline

TIMES.jl translates TIMES v4.9.8, `etsap-TIMES/TIMES_model` at commit `7064680`
(`TIMES.TIMES_GAMS_VERSION`, `TIMES.TIMES_GAMS_COMMIT`). The DD reader downloads
that source on first use and checks it by hash (`Artifacts.toml`). Where the GAMS
code and the TIMES documentation disagree, TIMES.jl follows the GAMS code and logs
the difference in `docs/discrepancies.md`.

## Validation

Every change is checked against reference runs of the GAMS code, made only from
test models with an open licence (`docs/test-models.md`):

| Layer | Check | Tolerance |
| --- | --- | --- |
| Data | preprocessed sets and parameters against the GAMS dump | 1e-9 |
| Matrix | rows, columns, coefficients, right-hand sides and bounds against GAMS's CONVERT dump | 1e-9 |
| Solution | objective; each optimum cross-evaluated in the other model | 1e-6 |
| Reporting | report parameters and `.vd` files against GAMS (from M1.6) | 1e-6 |

CI checks layers 1 to 3 on fixtures from TIMES_Demo demo12 (CC BY 4.0) and from
crafted variants of it that use features demo12 does not, and checks that the
order of every public fixture's rows and columns has not moved
(`test/fixtures/order_fingerprints.json`). Layer 4 waits for the report code.

## Known differences from GAMS

Reviewed and approved differences are listed in
[`docs/known-differences.md`](known-differences.md), K1 onward: K1, a GAMS/CPLEX
optimum may violate a row by more than the cross-evaluation tolerance when the
same row of GAMS's own LP does too; K2, the input dump written from DD files
carries no variable or equation types; K3, the GAMS licence level is a run option
(`licencelevel`), 0 by default; K4, the base prices of elastic demand are read and
written as Arrow folders, not GDX files. Any other difference is a parity failure.

### Known issues

The list of the tag v27.0.0: the faults and gaps known on 1 January 2027 that can change a run's model or result, or
stop a run, without a message that says so in full. Several are corrected
since, on `main`; the notes of the next release will say which. "Read" means found by reading the
two codes and not yet seen in a run. What TIMES.jl does not translate yet is in the next
section, not here.

**Run options that TIMES.jl reads differently from GAMS**

- `run_model` reads the switches from the lines of the run file (`run_switches`,
  `src/run.jl`), not as GAMS compiles them. It takes `$SET`, `$SETGLOBAL` and
  `$SETLOCAL` as the same thing; it does not see a switch that is set in an included
  file, behind a `$IF`, or second on a line; it does not see `$DROP`; it takes a line
  inside an `$ONTEXT` block as a setting; and it does not take off double quotes.
  Write each switch as a plain `$SET NAME VALUE` line of the run file, before
  `$BATINCLUDE initsys.mod`, without quotes. Write words such as YES, NO and LIN in
  capitals; leave the names of runs, files and folders as they are. One case:
  `$SETGLOBAL TIMESED YES` builds no elastic demand in GAMS, because setglobs.gms L339
  sets the global to 0 again, while TIMES.jl builds it (read).
- `OBLONG NO` together with `OBJ MOD` is ignored: TIMES.jl takes `OBJ MOD` as
  `OBLONG YES`, and the objective differs from GAMS's.
- `DAMAGE NO` is ignored: a model with `DAM_COST` data keeps its damage costs.
- `SOLVE_NOW NO` is ignored: `run_model` solves the model. Call it with `solve=false`.
- `VAR_UC yes` in small letters is read as `YES`. GAMS compares this switch exactly
  (eqmain.mod L206), so it takes `yes` as not YES and builds the user constraints
  without slack variables. Write `YES` in capitals.
- `VAR_UC NO` is taken as YES when the model has `UC_TIME` or `UC_UCN` data, or the run
  is stepped. GAMS keeps NO: nested user constraints then drop out, and a stepped run
  stops (read).
- `VDA NO`, and `POWERFLO NO` on a model with grid data, are ignored: TIMES.jl builds the
  model as with YES (read).
- `TIMESED yes` in small letters, or `TIMESED` with the name of a base-price file that
  exists, builds no elastic demand in TIMES.jl; GAMS builds it. Write `YES` (read).
- `REDUCE yes` in small letters reduces the model only in part. The optimum should be the
  same, but the rows and columns have not been compared with GAMS's. Write `YES`.
- `MACRO NO` stops the run with "not yet translated", although it asks for nothing. Take
  the line out.
- `run_model` with `licence_level=2` does not set `VAR_UC YES`, as GAMS does with a demo
  licence: a model with user constraints is refused. Add `$SET VAR_UC YES`.
- `SHARELAX no` in small letters turns the relaxation off in TIMES.jl and leaves it on
  in GAMS (read).
- `DSC YES` in the run file, on a model without discrete data: GAMS can make the solve a
  mixed-integer one, and TIMES.jl solves the LP (read). Use
  `DSCAUTO YES` instead.
- `DAMAGE NLP` without `DAM_COST` data is solved as an LP. GAMS calls its NLP solver for
  the same model, which then has no nonlinear term (read).
- `XTQA YES` in a run file without a `$SET VDA YES` line: the extended checks are left
  out of `QA_CHECK.LOG`. The model is not affected. Add the
  line `$SET VDA YES` (read).
- A stochastic run is refused when the run file sets `STAGES YES`. A run file that loads
  the extension by hand instead (`$BATINCLUDE initmty.stc`, or `main_ext.mod initmty STC`,
  after `initmty.mod`) is not recognised: TIMES.jl goes on as an ordinary run, without a
  message, where GAMS makes a stochastic one.
- These options are ignored without a message, or only followed in part: `ERR_ABORT NO`;
  the extensions ECB, STC and MCA named as an argument of `initmty.mod` (CLI and ABS
  named there stop with a misleading syntax error); a name that the TIMES source sets
  for itself (`INVLIF`, `EXTEND`, or `CTST` set with `$SETGLOBAL`, for example); and the
  options in the last table of the next section.
- These options are translated but have never been compared with a GAMS run that sets
  them: `OBJ STD`, `DISCSHIFT`, `CUCSCAL`, `CUFSCAL`, `EOTIME`, `MAXSOW`, `DEF_IEBD`,
  `GDXPATH`, `RUNTIMES`, `SHARELAX NO`, `SHARETOL`, `TRIVINT`, `VINTOPT 2`,
  `MEMCLEAN NO`, `SHELL ANSWER` and `DEBUG YES`.

**The model**

- With dynamic timeslices, a constraint that does not hold and whose variables are all
  fixed is dropped without a message, and the run can end as optimal. GAMS stops such a
  run with "Equation infeasible due to rhs value" (`HOLDFIXED`, dynslite.vda L114;
  `holdfixed!`, `src/ext/vda/dynslite.jl`).
- A constraint that has no variable at all is checked exactly (`gconstraint!`,
  `src/model/equations.jl`). GAMS allows a difference of 1e-15, so a rounding error can
  stop a run in TIMES.jl that GAMS solves.
- Two records for cumulative amounts (limits, or coefficients of user constraints) that
  fall on the same years, at least one of them given with `BOH` or `EOH`, are not taken
  in GAMS's order, and the wrong one can be kept (ppmain.mod L1009-1025) (read).
- Where `NCAP_BND` holds an `FX` and also an `UP` or `LO` with another value for the same
  region, year and process, the `UP` or `LO` stays in force. GAMS assigns `FX` last
  (bnd_set.mod L23-25), so the variable is fixed. Remove the `UP` or `LO` beside an `FX`.
  No open model of the test suite has such data.
- A `DAM_COST` in a currency that its own region does not discount in, but another region
  does, is dropped. GAMS keeps it, and the commodity's balance becomes an equality with
  a `VAR_COMNET` variable (eqdamage.mod L30): TIMES.jl has fewer rows and columns there.
- A `DAM_COST` that holds only EPS values, or no record, leaves unused columns
  `VAR_OBJ(R,'OBJDAM',CUR)` in the model. The optimum is the same.
- `OBJ ALT` in a stepped run (`TIMESTEP`) of more than one step stops with an error that
  names the GAMS line. GAMS itself divides by zero there, skips the solve of that step
  and ends with "Normal completion" (#222).
- A `UC_DYNBND` record of type `N` is treated as a dynamic bound, and the constraint loses
  its terms; GAMS skips the record (equcrtp.vda L17-27) (read).
- A `$IF` that stands alone on the line before `$BATINCLUDE maindrv.mod` does not act on
  that include (read).

**Solvers and speed**

- A solver option file is read only for HiGHS. `run_model` with another optimizer,
  CPLEX through GAMS.jl included, does not read VEDA's `cplex.opt` or any other option
  file, and the run says so: the solver then runs with its defaults. Pass the options
  yourself with `JuMP.optimizer_with_attributes`. HiGHS passed that way counts as
  another optimizer too: `highs.opt` and `threads` do not apply to it.
- Building a large model takes much longer than in GAMS, and a large run can look as if
  it hangs while it does (`docs/timings.md`).

## What TIMES.jl refuses

A run that needs a GAMS code path TIMES.jl has not translated yet stops with
`not yet translated:` and names the GAMS file and lines, rather than build a
partial model. The known exceptions are the run options of the last table below,
which a run may set without a message today. "Refused" here means refused by this
release: several of these features are in Phase 1 and will be translated before
M1.7 (see "What the preview holds"). The lists below are generated from the code by
`julia scripts/release_refusals.jl --write docs/release-notes.md`, not typed by
hand, and checked by the release workflow
(`julia scripts/release_refusals.jl --check docs/release-notes.md`).

<!-- BEGIN generated by scripts/release_refusals.jl: do not edit by hand -->

### Equation families and variants refused at model generation

`untranslated_families` (`src/model/generate.jl`) refuses a model whose data or run switches would give rows to one of these. `…` stands for a part of the message that depends on the data.

| Family | GAMS | Trigger |
| --- | --- | --- |
| (MACRO) | eqmacro.tm, mod_ext.msa/mlf | switch MACRO = … |
| (discrete unit commitment) | eqlducs.vda L128-175, eqactups.vda L106-109 | switch DUC = YES |
| (extension ABS) | equ_ext.abs | BS_RVT is declared |
| (extension CLI) | equ_ext.cli | CM_PREDEF is declared, and the switch CLI is not YES |
| (extension ETL) | equ_ext.etl | TEG is declared |
| (extension IER) | equ_ext.ier | ECT_CHP is declared |
| (extension MSA/MLF) | equ_ext.msa | NITER is declared |
| (stepped run) | see `stp_unported(tm)` | see `stp_unported(tm)` |
| (variant CLI) | mod_equa.mod / main_ext.mod | see `cli_unported(tm)` |
| (variant ECB) | mod_equa.mod / main_ext.mod | switch ECB = YES |
| (variant ETL) | mod_equa.mod / main_ext.mod | switch ETL = YES |
| (variant MCA) | mod_equa.mod / main_ext.mod | switch MCA = YES |
| (variant POWERFLO) | powerflo.vda | see `powerflo_model_unported(tm)` |
| (variant SPINES) | mod_equa.mod / main_ext.mod | switch SPINES = YES |
| (variant STAGES) | mod_equa.mod / main_ext.mod | switch STAGES = YES |
| (variant VALIDATE) | mod_equa.mod / main_ext.mod | switch VALIDATE = YES |
| EQ_DSCNCAP/EQ_DSCONE | equ_ext.dsc L21-28 | PRC_DSCNCAP is not empty |
| EQ_MSNCAP* | mod_ext.vda L51-52 | RTC_MS is not empty |
| eq_sdind_1/eq_sdind_0 | eqlducs.vda L158-169 | DP_UNS is not empty |

### Stepped (myopic) runs

`stp_unported` (`src/model/solve_stp.jl`): what a stepped run may ask for that is not translated.

| GAMS | Refused |
| --- | --- |
| solve.stp L10-13 | a stepped run with STAGES, SPINES or SENSIS |
| solve.stp L149, clearsol.stp L26 | a stepped run with the climate extension |
| solve.stp L154 | the tolerances under TM_HSX |
| solve.stp L212 | damage costs (VAR_DAM) in a stepped run |
| solve.stp L28-39, L45 | FIXBOH (a run fixed to an earlier solution needs a restart point) |
| solve.stp L319 (bnd_elas.mod L14-19, L30, L37-38) | elastic demand with a demand aggregate (MI_DMAS) in a stepped run |
| solve.stp L91 | UC_CLI in a stepped run |

### Other refusals in the code

Every `UnportedError` with a message written in the source, and every message of the checks named `*_unported`, which run before the GAMS file they guard is translated. The run stops with `not yet translated:` and the message.

| File | Function | Refused |
| --- | --- | --- |
| `src/coef/coef_cpt.jl` | `coef_cpt_unported` | coef_cpt.mod L23 (VALIDATE YES) |
| `src/coef/coef_cpt.jl` | `coef_cpt_unported` | pp_shapr.mod L19-40 (RTP_ISHPR not empty on entry) |
| `src/coef/coef_ext.jl` | `coef_ext_unported` | coef_ext.etl (ETL YES) |
| `src/coef/coef_ext.jl` | `coef_ext_unported` | coef_ext.msa/mlf (MACRO set) |
| `src/coef/coef_obj.jl` | `coef_obj_unported` | coef_obj.mod L114, L137, L191-201 (VALIDATE YES) |
| `src/coef/coef_shp.jl` | `ShapeTable` | coef_shp.mod L11: AGEJ has … members, not the declared ('1','1') |
| `src/dd/compile.jl` | `G_REFUSED_INCLUDES` | files the DD reader does not include: INITMTY.TM |
| `src/dd/compile.jl` | `gdollar!` | $… (… L…) |
| `src/dd/compile.jl` | `gdollar!` | … ($… at … L…) |
| `src/dd/compile.jl` | `gdomain_filter!` | … records with a label outside its domain set, without $SET DATAGDX YES: GAMS keeps them (setglobs.gms L13: no GDX filter). First: … |
| `src/dd/compile.jl` | `gdomain_filter!` | … …: a label outside its domain set in a one-dimensional symbol: GAMS keeps the record, because TIMES's GDX filter loads no one-dimensional symbol again (gdxfilter.gms L11) |
| `src/dd/compile.jl` | `gdomain_filter!` | … …: a label outside its domain set where the record is given, and in the set by the end of the data: GAMS keeps the record (gdxfilter.gms L12-16) |
| `src/dd/compile.jl` | `run_exec!` | executable statement at … L…: … |
| `src/dd/controls.jl` | `controls_unported` | cal_ire.mod L30 (IREAUXBAL set by the run file's own $SET, which hides the global of powerflo.vda L221 (G62): GAMS pastes the run's text into the trade balance) |
| `src/dd/controls.jl` | `controls_unported` | cal_ire.mod L30 (IREAUXBAL set by the run with $SETGLOBAL on a model where GAMS does not include powerflo.vda DECL (mod_vars.mod L95: PRC_REACT not DEFINED, POWERFLO not YES), so nothing replaces it at powerflo.vda L221: GAMS pastes the run's text into the trade balance) |
| `src/dd/controls.jl` | `controls_unported` | eqmain.mod L23, uc_cap.mod L36 (VDA is … where GAMS reads it, not YES: GAMS leaves out the VDA equations (L23, $IFI) and the rest of uc_cap.mod (L36-50: the ON-line capacity and reserve-flow terms of a user constraint); TIMES.jl follows VDA YES, initmty.vda L8) |
| `src/dd/controls.jl` | `controls_unported` | eqmain.mod L23, uc_cap.mod L36 (VDA is … where GAMS reads it, not exactly YES: GAMS includes the VDA equations (L23, $IFI) but jumps over the rest of uc_cap.mod (L36, case-exact): the ON-line capacity term of a user constraint with UC_ATTR ONLINE (L37-43) and, under ABS YES, its reserve-flow term (L44-50); TIMES.jl follows VDA YES, initmty.vda L8) |
| `src/dd/controls.jl` | `controls_unported` | err_stat.mod L47, L65 (ERR_ABORT NO: GAMS goes on after an error where TIMES.jl stops; #223 d2) |
| `src/dd/controls.jl` | `controls_unported` | init_ext.dsc L15-23 (DSC set YES by the run file's own $SET on a model without PRC_DSCNCAP: L23 sets the global DSC NO, which the run's $SET hides (G62), so prep_ext.dsc L12, ppm_ext.dsc L12, equ_ext.dsc L11, mod_ext.dsc L9 and prepret.dsc L39 read YES in GAMS; TIMES.jl follows the global NO. $SET DSCAUTO YES loads the extension without this) |
| `src/dd/controls.jl` | `controls_unported` | init_ext.vda L134-135 (POWERFLO set by the run to a value that is not YES in any case, on a model with grid data: GAMS then leaves out powerflo.vda PREP (prep_ext.vda L37), the include at pp_prelv.vda L114 and the grid equations (mod_ext.vda L45-46, equ_ext.vda L101), while it still includes powerflo.vda DECL when PRC_REACT is defined (mod_vars.mod L95); TIMES.jl turns POWERFLO on from the data) |
| `src/dd/controls.jl` | `controls_unported` | initmty.mod L426-430 (%CTST% is … in GAMS, fixed inside initmty.mod from OBJ and OBLONG as they are there; TIMES.jl works out … from OBJ … and OBLONG … as they are where the run reaches maindrv.mod: OBJ or OBLONG was set after $BATINCLUDE initmty.mod, or with $SETGLOBAL in a DD file, or the run's own $SET OBLONG hides the global of L427) |
| `src/dd/controls.jl` | `controls_unported` | initmty.mod L427 (OBLONG is … and OBJ … where the run reaches maindrv.mod, so …; TIMES.jl reads it as …YES. L427 sets the global OBLONG YES under OBJ MOD, as OBJ is inside initmty.mod; the run file's own $SET OBLONG hides that global, a $SETGLOBAL OBLONG after initmty.mod replaces it, and an OBJ MOD set after initmty.mod does not set it) |
| `src/dd/controls.jl` | `controls_unported` | initmty.mod L453, L467 (the DSC extension: GAMS … it at initmty.mod L467-476 (%EXTEND% is …), while DSC is … and DSCAUTO … where the run reaches maindrv.mod, from which TIMES.jl … init_ext.dsc: a value set after initmty.mod, or a $SET of the run file that hides the global of L453) |
| `src/dd/controls.jl` | `controls_unported` | initmty.mod L454 (RETIRE is … where GAMS reads it, with PGPRIM …: L454 sets the global RETIRE YES when PGPRIM is exactly ACT; the run file's own $SET RETIRE hides it, and a $SETGLOBAL RETIRE after initmty.mod replaces it; TIMES.jl takes RETIRE as YES whenever PGPRIM is ACT in any case) |
| `src/dd/controls.jl` | `controls_unported` | initmty.mod L466 (the climate extension: CLI is … where the run reaches maindrv.mod, and initmty.mod did not load it (%EXTEND% is …), so GAMS runs no other file of it. Set CLI YES before $BATINCLUDE initmty.mod) |
| `src/dd/controls.jl` | `controls_unported` | maindrv.mod L50, solve.mod L44 (GAMS_CGI WWW: the user's files www_in.cgi and www_out.cgi) |
| `src/dd/controls.jl` | `controls_unported` | maindrv.mod L83, L112-113 (MERGE YES: solve.mrg, and clears.mrg of spoint.mod L36, are not in the TIMES source; #223 d4) |
| `src/dd/controls.jl` | `controls_unported` | setglobs.gms L13, L21 (DATAGDXI YES, with DATAGDX YES where setglobs.gms reads it: a second GAMS run writes the interpolated data to %RUN_NAME%_iedata.gdx; initmty.mod L489 sets the global DATAGDX YES when DATAGDXI is YES there) |
| `src/dd/controls.jl` | `controls_unported` | solve.mod L24, L32 (MIXLP … set by the run: L32 makes the method …, not LP, for the solve GAMS runs unless SOLVE_NOW NO skips it (L22); refused until the mixed-integer features are translated) |
| `src/dd/controls.jl` | `controls_unported` | solve.mod L25, L32 (NONLP … set by the run: L32 makes the method …, not LP, for the solve GAMS runs unless SOLVE_NOW NO skips it (L22); refused until after the M1.7 release) |
| `src/dd/controls.jl` | `controls_unported` | solve.mod L31 (SOLMIP YES: L31 makes the method a MIP for the solve GAMS runs unless SOLVE_NOW NO skips it (L22); refused until the mixed-integer features are translated) |
| `src/dd/controls.jl` | `controls_unported` | solve.mod L31 (SOLMIP is …, YES but for a blank or quotes of its own: L31 is written '%SOLMIP%'==YES, which …: L31 does not make GAMS's solve a MIP for it. TIMES.jl stops on every SOLMIP that an unquoted test reads as YES, this one too: write SOLMIP YES, or leave it out) |
| `src/dd/controls.jl` | `controls_unported` | the $IF lines that test %…% (… is … where the run reaches maindrv.mod, a value that keeps quotes of its own: GAMS takes one pair of quotes off where it compares %…%, and a test written '%…%' then has the value's quotes inside its own (GAMS 54.6.1 gives error 409 on ''YES''==YES, and compiles '"YES"'==YES as false); TIMES.jl compares the value as written. Write the value without the inner quotes) |
| `src/dd/controls.jl` | `controls_unported` | … reads %…% (… was … there and is … where the run reaches maindrv.mod; the first line of the run after … that sets or drops …, local values apart, is … L…: what the file fixed from the earlier value stays in GAMS, while the files after it, and TIMES.jl, read the later one. Set … before $BATINCLUDE …) |
| `src/dd/controls.jl` | `gcontrol_drop!` | $DROPGLOBAL … at … L… (the run drops a global the TIMES source set itself: the files after it read %…% as not set, where TIMES.jl takes the source's value) |
| `src/dd/controls.jl` | `gcontrol_include!` | initmty.mod L473, L476 (the extension … named as an argument of $BATINCLUDE initmty.mod: main_ext.mod L19-20 includes … at their stages; TIMES.jl does not) |
| `src/dd/controls.jl` | `gcontrol_include!` | initmty.mod L492-506 (DATAGDX: the data loaded from %RUN_NAME%~data.gdx or _dd_.gdx) |
| `src/dd/controls.jl` | `gcontrol_set!` | … (%…% set by … L…: …; the DD reader stops when the run sets one, #223 d3) |
| `src/dd/controls.jl` | `gcontrol_unsure!` | $… … at … L… (… sits in the folder of maindrv.mod, is not a file of TIMES v4.9.8 and is read from inside the TIMES file …: TIMES.jl cannot tell whether it is the run's own or a file of another TIMES, and does not guess what its global means. Keep the run's files outside the folder of the TIMES source) |
| `src/dd/controls.jl` | `reports_unported` | rpt_objc.rpt L90-126 (BENCOST YES: the cost-benefit and ranging indicators of VAR_NCAP; m16-q6. Set BENCOST NO, or leave it out) |
| `src/dd/controls.jl` | `reports_unported` | rptmain.mod L15 (DUMPSOL YES: dumpsol.mod, the text dump of levels and marginals after the solve; m16-g4. Set DUMPSOL NO, or leave it out) |
| `src/dd/controls.jl` | `reports_unported` | rptmain.mod L25 (SOLVEDA YES without VDA YES: rptmain.rpt, the legacy report; m16-q6. Set VDA YES, or leave VDA out: L17 then takes rptlite.rpt. In TIMES v4.9.8 no demo12 run with VDA not YES that was tried gets as far as L25: GAMS stops earlier, error 140) |
| `src/dd/controls.jl` | `reports_unported` | rptmain.mod L47 (SOLANS YES: solputta.ans, the ANSWER report; for YES in capitals also RPT_OPT('FLO','5') of rptmisc.rpt L195; m16-g4. Set SOLANS NO, or leave it out) |
| `src/dd/controls.jl` | `solve_now_unported` | solve.stc L56 (SOLVE_NOW NO in a SENSIS run: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141. L56 includes the report code of rptlite.rpt, and with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without a solve, leave SOLVE_NOW NO out and call run_model with solve=false) |
| `src/dd/controls.jl` | `solve_now_unported` | solve.stc L56, through solve.stp L292-294 (SOLVE_NOW NO in a SENSIS run with STEPPED set, by FIXBOH or by the run, and no TIMESTEP: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141. L56 includes the report code of rptlite.rpt, and with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without a solve, leave SOLVE_NOW NO out and call run_model with solve=false) |
| `src/dd/controls.jl` | `solve_now_unported` | solve.stp L316 (SOLVE_NOW NO in a SPINES run stepped by TIMESTEP: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141, first at pextlevs.stc L16. L316 includes pextlevs.stc, which reads the marginals and levels of the stochastic model, and with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without a solve, leave SOLVE_NOW NO out and call run_model with solve=false) |
| `src/ext/cli/ppm_ext.jl` | `cli_unported` | coef_ext.cli L77, L87, L114-117, L184-202 (CLI YES with SENSIS YES) |
| `src/ext/cli/ppm_ext.jl` | `cli_unported` | coef_ext.cli L77, L87, L114-117, L184-202 (CLI YES with SPINES YES) |
| `src/ext/cli/ppm_ext.jl` | `cli_unported` | coef_ext.cli L77, L87, L114-117, L184-202 (CLI YES with STAGES YES) |
| `src/ext/cli/ppm_ext.jl` | `cli_unported` | eqdamage.mod L25, L84 (CLI YES with a damage quantity of the climate variable … in …) |
| `src/ext/cli/ppm_ext.jl` | `cli_unported` | solve.stp L91, L149, clearsol.stp L26 (CLI YES with TIMESTEP) |
| `src/ext/dsc/init_ext.jl` | `init_ext_dsc_unported` | init_ext.dsc L12-20 (… has data: discrete/semi-continuous capacity, DSC extension) |
| `src/ext/dsc/init_ext.jl` | `rcap_blk_unported` | init_ext.dsc L19, prepret.dsc L120 (RCAP_BLK has data and SOLMIP is not YES: the DSC extension is not loaded, DSCAUTO or DSC not YES, and GAMS solves an LP without the blocks; or the run sets SOLMIP itself: with $SET GAMS solves that LP too, with $SETGLOBAL it replaces the value and keeps the blocks) |
| `src/ext/dsc/init_ext.jl` | `rcap_blk_unported` | prepret.dsc L92-95 (RCAP_BLK data in a stepped run, TIMESTEP: early retirement in blocks) |
| `src/ext/dsc/init_ext.jl` | `rcap_blk_unported` | prepret.dsc L95 (an infinite retirement block, RCAP_BLK = INF or -INF) |
| `src/ext/dsc/prepret.jl` | `drcap_var!` | prepret.dsc L46, L92-95 (retirement blocks, RCAP_BLK, in a stochastic run) |
| `src/ext/dsc/prepret.jl` | `prepret_unported` | prepret.dsc L16-18 (RETIRE …: only YES is translated) |
| `src/ext/vda/gasgrids.jl` | `gasgrids_unported` | gasgrids.vda L30, L106 (a gas grid with %SOLMIP% YES, by GG_PP or RCAP_BLK data, in a stepped run, TIMESTEP: a MIP in each step) |
| `src/ext/vda/gasgrids.jl` | `gasgrids_unported` | gasgrids.vda L30, L61-62 (GG_PP has data and the run sets SOLMIP itself, not to YES: with $SET GAMS solves an LP, with $SETGLOBAL it replaces the value and solves a MIP) |
| `src/ext/vda/gasgrids.jl` | `gasgrids_unported` | gasgrids.vda L62, L106, solve.mod L31 (a gas grid with a SOLMIP that is YES but for its letters: VAR_GG_Y is binary and GAMS's solve is not a MIP) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | init_ext.vda L129 (CLI YES with a blank or quotes of its own: no extension is loaded, and GAMS does not compile the line) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | init_ext.vda L133 (STAGES YES) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | init_ext.vda L138-151 (GDX_IPRIC set: trade bounds/prices loaded from an earlier run) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | init_ext.vda L138-151 (GDX_IREBND set: trade bounds/prices loaded from an earlier run) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | maindrv.mod L33-36 (SENSIS YES: the stochastic extension) |
| `src/ext/vda/init_ext.jl` | `init_ext_vda_unported` | maindrv.mod L33-36 (SPINES YES: the stochastic extension) |
| `src/ext/vda/powerflo.jl` | `powerflo_main_unported` | powerflo.vda L164-169, L181 (GR_PTDF with %DSC% and %SOLMIP% YES: discrete candidate lines) |
| `src/ext/vda/powerflo.jl` | `powerflo_model_unported` | powerflo.vda L228-230, L232-248, L282-288 (GR_PTDF with %DSC% and %SOLMIP% YES: discrete candidate lines) |
| `src/ext/vda/ppm_ext.jl` | `ppm_ext!` | ppm_ext.vda L76-83 (RP_FFSGG: stochastic extension) |
| `src/ext/vda/prep_ext.jl` | `prep_ext_unported` | main_ext.mod prep_ext (ECB YES: the ECB extension) |
| `src/ext/vda/prep_ext.jl` | `prep_ext_unported` | main_ext.mod prep_ext (ETL YES: the ETL extension) |
| `src/ext/vda/prep_ext.jl` | `prep_ext_unported` | main_ext.mod prep_ext (MCA YES: the MCA extension) |
| `src/ext/vda/prep_ext.jl` | `prep_ext_unported` | prep_ext.tm/.mlf (MACRO set) |
| `src/model/bndmain.jl` | `bounds_unported` | %R_T% = RT_PP(R,T) (REG_FIXT, maindrv.mod L41) |
| `src/model/bndmain.jl` | `bounds_unported` | bnd_ire.vda (VDA fixed trade before PREMILE) |
| `src/model/bndmain.jl` | `bounds_unported` | bnd_macro.tm (MACRO) |
| `src/model/bndmain.jl` | `bounds_unported` | bounds under FIXBOH (spoint.mod L63-87 / maindrv.mod L40) |
| `src/model/bndmain.jl` | `bounds_unported` | bounds under LPOINT (spoint.mod L63-87 / maindrv.mod L40) |
| `src/model/bndmain.jl` | `bounds_unported` | bounds under RPOINT (spoint.mod) |
| `src/model/bndmain.jl` | `bounds_unported` | bounds under SPOINT (spoint.mod L63-87 / maindrv.mod L40) |
| `src/model/bndmain.jl` | `bounds_unported` | bounds under STEPPED (spoint.mod L63-87 / maindrv.mod L40) |
| `src/model/bndmain.jl` | `bounds_unported` | mod_vars.dsc L18-19 (semi-continuous capacity) |
| `src/model/bndmain.jl` | `bounds_unported` | pp_micro.mod L86-90 (VAR_DEM bounds) |
| `src/model/bndmain.jl` | `bounds_unported` | pp_micro.mod NLP (TIMES-Micro's VAR_DEM bounds, %MICRO% YES) |
| `src/model/bndmain.jl` | `bounds_unported` | stochastic bounds (STAGES) |
| `src/model/eqcombal.jl` | `combal_unported` | cal_ire.mod L30 under %IREAUXBAL% without %POWERFLO% |
| `src/model/eqcombal.jl` | `combal_unported` | eqcombal.mod L110 non-linear demand VAR_DEM (RD_NLP) |
| `src/model/eqdamage.jl` | `damage_unported` | eqdamage.mod NLPDAM/BDNLP: damage costs under %DAMAGE% NLP (non-linear) |
| `src/model/eqobj.jl` | `objective_unported` | ETL terms in the objective (eqobjinv.mod L292, eqobsalv.mod L102-103) |
| `src/model/eqobj.jl` | `objective_unported` | MACRO objective (eqobj.tm, eqmain.mod L35) |
| `src/model/eqobj.jl` | `objective_unported` | TIMES-Micro's term of the objective (EQ_OBJ L90, %MICRO% YES) |
| `src/model/eqobj.jl` | `objective_unported` | VALIDATE branches of the objective |
| `src/model/eqobj.jl` | `objective_unported` | stochastic objective (STAGES) |
| `src/model/eqobjann.jl` | `objann_unported` | OBJANN YES in a stepped run with early retirements (eqobjann.tm L27-28, eqobjcst.tm L39: the retirement terms read data that solve.stp recomputes in each step: OBJ_SUMS, OBJSCC and OBJ_DCEOH, L127, and RVPRL, L128, in EQ_OBJANN; RVPRL and Y_EOH, L118-119, in EQ_ANNFIX, with OBJ_DIVIV, L124, under OBJ LIN or under OBJ ALT without OBLONG; no GAMS reference of such a run) |
| `src/model/eqobjann.jl` | `objann_unported` | OBJANN YES with SENSIS YES (maindrv.mod L34 sets STAGES to 'Yes', which L36 does not read as YES, so OBJANN stays on in a sensitivity run: eqobj.mod L70, eqobjann.tm) |
| `src/model/eqobjann.jl` | `objann_unported` | OBJANN YES with an elastic demand aggregate that has no elasticity of substitution (eqobjcst.tm L57-61: MI_DMAS(R,COM,C) with no MI_ESUB(R,T,COM), pp_micro.mod L39; no GAMS reference of such a run) |
| `src/model/eqobjann.jl` | `objann_unported` | OBJANN YES with damage costs (eqobjcst.tm L55-56: TIMES v4.9.8 does not compile with this combination. GAMS 54.6.1 stops with a compilation error at eqdamage.mod L96 and L98, through eqobjcst.tm L56. TIMES.jl refuses the run too, and the refusal is lasting) |
| `src/model/eqobjfix_prep.jl` | `eqobsalv_prep!` | eqobsalv.mod L65-67: %ETL% YES |
| `src/model/eqobjfix_prep.jl` | `eqobsalv_step!` | eqobsalv.mod L65-67: %ETL% YES |
| `src/model/eqobjinv_prep.jl` | `eqobjinv_prep_unported` | eqobjinv.mod L115, L144, L266: %VALIDATE% YES |
| `src/model/eqobjinv_prep.jl` | `eqobjinv_prep_unported` | eqobjinv.mod L296: %STAGES% YES |
| `src/model/eqobjinv_prep.jl` | `eqobjinv_prep_unported` | eqobjinv.mod L55: %ETL% YES |
| `src/model/eqpeak.jl` | `peak_unported` | cal_ire.mod L30 under %IREAUXBAL% without %POWERFLO% |
| `src/model/eqpeak.jl` | `peak_unported` | eqpeak.mod L49 %PEAKCHP% (IER extension, prep_ext.ier L21) |
| `src/model/eqpeak.jl` | `peak_unported` | eqpeak.mod L82 non-linear demand VAR_DEM (RD_NLP) |
| `src/model/generate.jl` | `generate!` | equation families not translated yet: … |
| `src/prep/curex.jl` | `curex_unported` | curex.gms L66 (TL_CT_COST: ETL or stochastic costs) |
| `src/prep/curex.jl` | `curex_unported` | curex.gms L68 (S_DAM_COST: ETL or stochastic costs) |
| `src/prep/curex.jl` | `curex_unported` | curex.gms L69 (S_COM_TAX: ETL or stochastic costs) |
| `src/prep/elastic.jl` | `write_bprice` | wrtbprice.mod L30 (SOL_ACFR under %ANNCOST% LEV: REG_ACOST, M1.6) |
| `src/prep/ppmain_bnd.jl` | `ppmain_bnd_unported` | ppmain.mod L962 (%MACRO% YES: TIMES-MACRO) |
| `src/prep/ppmain_bnd.jl` | `ppmain_bnd_unported` | ppmain.mod L963 (%MICRO% YES: TIMES-MICRO) |
| `src/prep/ppmain_reduce.jl` | `ppmain_reduce_unported` | pp_reduce.red L43 (%ETL% YES: PRC_CAP of SEG) |
| `src/prep/ppmain_reduce.jl` | `ppmain_reduce_unported` | ppmain.mod L1354 (%MACRO% YES: ppmain.tm) |
| `src/prep/ppmain_tsattr.jl` | `ppmain_tsattr_unported` | eqobjels.mod L10 (%MICRO% YES: pp_micro.mod NLP, TIMES-Micro's nonlinear form) |
| `src/prep/preppm.jl` | `preppm_shape_unported` | preppm.mod L218 (INTEXT_ONLY YES: prepxtra.mod XTIE) |
| `src/prep/preppm.jl` | `preppm_unported` | preppm.mod L10 (INTEXT_ONLY YES: prepxtra.mod) |
| `src/prep/preppm.jl` | `preppm_unported` | preppm.mod L12-13 (PREP_ANS YES) |

### Run options refused

From the M1.5 inventory of TIMES's control variables (`scripts/m15_controls.toml`), classes `refused` and `outside` (outside the M1.5 gate: some of these are in Phase 1 and come before M1.7). Its entries say what TIMES.jl does with each.

| Option | Class | GAMS |
| --- | --- | --- |
| BENCOST | refused | rpt_objc.rpt L21, L90; maindrv.mod L57, L114; pp_clean.mod L24-26; timesrng.inc |
| DATAGDXI | outside | initmty.mod L489; setglobs.gms L21; setglobs.gms L13; setglobs.gms L13, L21 |
| DUC | outside | eqlducs.vda L128-175; eqactups.vda L106-109 |
| DUMPSOL | refused | rptmain.mod L14-15; dumpsol.mod; dumpsol1.mod; dumpsolv.mod; maindrv.mod L57, L114 |
| ECB | outside | initmty.mod L461; ppm_ext.ecb; equ_ext.ecb; mod_ext.vda L52; initmty.mod; initmty.mod L473; ppm_ext.ecb L16; initmty.mod L473, L476 |
| ETL | outside | — |
| FIXBOH | refused | initmty.mod L444-445; solve.stp |
| GAMS_CGI | refused | initsys.mod L175-176; www_in.cgi; maindrv.mod L50; www_out.cgi; solve.mod L44 |
| GDX_IPRIC | refused | init_ext.vda L146-150; bnd_ire.vda L37-39 |
| GDX_IREBND | refused | init_ext.vda L139-145; bnd_ire.vda |
| INTEXT_ONLY | outside | preppm.mod L10 |
| IREAUXBAL | refused | cal_ire.mod L30; powerflo.vda L221; powerflo.vda; mod_vars.mod L95 |
| LPOINT | refused | spoint.mod |
| MACRO | outside | — |
| MCA | outside | initmty.mod L470; sensis.stc L8; solve.stc L13, L128; stages.stc L207; main_ext.mod |
| MCA1 | outside | solve.stc L13 |
| MERGE | refused | maindrv.mod L83; solve.mrg; clears.mrg; spoint.mod L36; mod_equa.tm L12-13; rptmain.tm L81; maindrv.mod L83, L112-113 |
| MICRO | outside | — |
| MIXLP | outside | solve.mod L24; solve.mod L24, L32 |
| NONLP | outside | solve.mod L25; equ_ext.mlf L88, L179; mod_equa.tm L50; rpt_ext.mlf L15; solve.mod L27-29; solve.mod L25, L32 |
| OBMAC | refused | initmty.mod L21; eqlducs.vda L9; mod_ext.vda L33-37; coef_obj.mod L98, L156; timslice.mod L32-40; setglobs.gms L212 |
| PEAKCHP | outside | prep_ext.ier L21; eqpeak.mod L49 |
| PREP_ANS | outside | preppm.mod L12-13 |
| RPOINT | refused | spoint.mod; maindrv.mod L105; initmty.mod L441 |
| SENSIS | refused | maindrv.mod L33-36; initmty.mod L435 |
| SOLANS | refused | rptmain.mod L47; solputta.ans; rptmisc.rpt L195; maindrv.mod L57, L114 |
| SOLMIP | outside | solve.mod L31; prepret.dsc L10, L45, L120; gasgrids.vda L61-62, L106; powerflo.vda L165, L229; mod_ext.dsc L9; init_ext.dsc L19; gasgrids.vda L30; eqlducs.vda L129; prepret.dsc L39-40; prepret.dsc L39; init_ext.dsc; initmty.mod |
| SPINES | refused | maindrv.mod L33-36; initmty.mod L436 |
| SPOINT | refused | spoint.mod; maindrv.mod L104, L123; initmty.mod L442 |
| STAGES | refused | init_ext.vda L133 |
| VALIDATE | outside | — |

Read by GAMS and not refused by TIMES.jl in every case yet (an open item of the inventory): a run that sets one of these may go on without a message.

| Option | Class | GAMS |
| --- | --- | --- |
| SOLVEDA | refused | rptlite.rpt; rpt_dam.mod L11; solsetv.v3 L15-16; recurrin.stc L96, L163; rptmain.rpt; rptmain.mod L25; rptmain.mod L17 |

### Citation debt

The baseline is TIMES v4.9.8, but 329 lines in 97 files of `src/` still name v4.9.7, 256 of them on a `GAMS:` citation line. Most are citations written before the move to v4.9.8; their line numbers are those of v4.9.7.

<!-- END generated by scripts/release_refusals.jl -->

## Tested on

- **Linux.** CI runs the unit and parity tests on GitHub's `ubuntu-latest` with
  Julia LTS and the current Julia release, and the order check on the Julia
  version the fingerprints record. The checks on the larger open models run on the
  maintainer's workstation, which runs Linux.
- **Windows** is not tested in CI. **macOS** is not tested either; every
  dependency, HiGHS included, has macOS builds.

## Install

Julia 1.10 or later. In Julia:

```julia
using Pkg
Pkg.add(url="https://github.com/esma-ie/timesjl", rev="v27.0.0")
```

Then run the open demo model, as the README's Quick start does:

```julia
using TIMES
r = run_model(joinpath(TIMES.times_demo_dir(), "demo12.run"); out="demo12_out")
```

The first run downloads the TIMES v4.9.8 source and the TIMES_Demo models (each
checked by hash). demo12 gives 3233 rows and 4485 columns, and the objective
2.3960685737e7, as GAMS does.

## How to cite

Cite the version, and cite the TIMES model generator TIMES.jl is translated from.
The citation is in [`CITATION.cff`](../CITATION.cff), which GitHub shows under
"Cite this repository":

> Glynn, J., & TIMES.jl contributors. *TIMES.jl: a Julia/JuMP translation of the
> IEA-ETSAP TIMES model generator* (version 27.0.0) [Computer software]. ESMA Ltd.
> https://github.com/esma-ie/timesjl

> IEA Energy Technology Systems Analysis Programme (ETSAP). *The Integrated
> MARKAL-EFOM System - TIMES* (version 4.9.8) [Computer software].
> https://github.com/etsap-TIMES/TIMES_model

## Licence

GPL-3.0-or-later, the licence of the TIMES GAMS code it is derived from. See
[`LICENSE`](../LICENSE), [`NOTICE`](../NOTICE) and [`AUTHORS.md`](../AUTHORS.md).
