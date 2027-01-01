kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 26 as built (1 Jan 2027)

A repair of change 18. The table of controls left out the global STAGES that
initmty.stc L10 sets, so a run that GAMS compiles as a stochastic one went on
in TIMES.jl as a deterministic one, with no message, in these forms:
`$SET STAGES YES` with `$DROP STAGES` after initmty.mod (a step back made by
change 18), and initmty.stc loaded by hand, with `$BATINCLUDE initmty.stc` or
`$BATINCLUDE main_ext.mod initmty STC`.

`SOURCE_GLOBALS` (`src/dd/controls.jl`) now also holds five globals with which
the source says that a feature TIMES.jl refuses is on. The refusals that
existed then fire with their own messages; none is added.

| Name | Set by | What the run then does |
| --- | --- | --- |
| STAGES | initmty.stc L10, also under SENSIS and SPINES (initmty.mod L435-437) | refused at init_ext.vda L133 |
| SPOINT | initmty.tm L8 (initmty.mlf L10 is never reached) | refused with the bounds, when initmty.tm is loaded through main_ext.mod; by `$INCLUDE` or `$BATINCLUDE` the DD reader stops at the file, as before |
| STEPPED | initmty.mod L445-446; kept only when neither TIMESTEP nor FIXBOH is visible at maindrv.mod | refused with the bounds |
| ABS | initmty.abs L8 | the DD reader stops at eqlducs.vda L61, as before; the table of `run_switches` is now GAMS's |
| CLI | initmty.cli L10 | the DD reader stops at initmty.cli L120, as before |

The same lines close these forms, which also went on with no message:
STAGES, SENSIS or SPINES set with `$SET` in a file of the run that includes
initmty.mod and ends; FIXBOH or TIMESTEP set in such a file (GAMS does not
compile the one with TIMESTEP: error 66); `$SET SENSIS "YES "` and `$SET SPINES
"YES "`, with a blank (GAMS does not compile the one with SPINES).

Every other extension loaded by hand (etl, ier, msa, mlf) already stopped, on
the symbols its file declares or at initmty.tm. Loading vda again changes
nothing, and DSC was in the table.

The table of a SENSIS or SPINES run now holds STAGES YES, GAMS's value where
maindrv.mod is included; L33-36 come after it. `run_model` refused both
before and does now; its message also names init_ext.vda L133, which GAMS does
not take in a SENSIS run (`$IF`, case-exact, and STAGES is `Yes` there, L34).
For a SENSIS state built from a GAMS dump with `run_switches`, model generation
did not stop before this change and built the deterministic rows, where GAMS
has the stochastic objective (eqobj.mod L75-76, `$IFI`); it now stops on STAGES.
The coef -> presolve steps stop earlier on such a state, SENSIS or SPINES, for
the same reason: at `eqobjinv_prep!`, "eqobjinv.mod L296: %STAGES% YES", where a
STAGES run stopped before. In `scripts/m13_probe.jl` the SPINES case passed the
four steps eqobjinv_prep, eqobjfix_prep, eqobjann_prep and eqmain_prep until
this change, and the SENSIS case went on with data that differ from GAMS's
(YKAGE, OBJ_YES, COEF_OBJINV).
`sow_tags` (`src/model/sow_tags.jl`) takes %STAGES% after maindrv.mod L33-35
(`maindrv_controls`), so a SENSIS run keeps the tags of a deterministic one
(SW_NOTAGS: L66-67, case-exact, and STAGES is `Yes` there).

A value with a blank at the end, `$SET STAGES "YES "`: GAMS's `$IFI
%STAGES%==YES` drops the blank (G119) and compiles the stochastic model; the
run's own value hides the source's global. The refusals of a STAGES run now
compare as GAMS does (`yes_ifi`), with the messages they had. The refusal of CLI
at init_ext.vda L129 stands for a `$IF`, without quotes: YES in capitals alone,
blanks dropped. `"YES "` and `" YES"` are refused (GAMS does not compile them:
errors 120, 140 and 170); `"yes "` and `"Yes "` go on, as in GAMS, which loads
nothing for them (initmty.mod L466 has quotes) and compiles the plain model.
The same for SENSIS and SPINES
(maindrv.mod L34-35), which the STAGES YES of the source did not catch when the
run also has a `$SET STAGES NO` that hides it: GAMS compiles that form with
SENSIS as a sensitivity run, and the one with SPINES not at all (error 140). `"YES "` on ECB or MCA is
tested in quotes (initmty.mod L461, L470) and loads nothing in GAMS: TIMES.jl
generates the plain model, as GAMS does (without quotes ECB is tested only at
mod_ext.vda L52, on data with RTC_MS, which TIMES.jl refuses; MCA only in the
files of a stochastic run). On MACRO, ETL, ABS and MICRO it was
stopped with a message already; IER is no control of TIMES.

The readers in `src/` of the seven names, and where maindrv.mod leaves them
(nothing in it changes SPINES, ABS, CLI or SPOINT; L38 sets STEPPED `+` under
TIMESTEP):

| Reader | Value it takes | GAMS lines | As GAMS |
| --- | --- | --- | --- |
| `sow_tags` | STAGES after L33-35 | maindrv.mod L66-67 (`$IF`) | yes, since this change |
| `stages_stc`, `stages_on_stc` (prep_ext.stc, stages.stc, recurrin.stc, eqdamage.mod) | STAGES after L33-35, from the three names | preppm.mod L216, maindrv.mod L65 (`$IFI`); recurrin.stc L19, stages.stc L13, L15 (`$IF`) | yes |
| `sensis_stc` | SENSIS after L36 | stages.stc L16, L220 (`$IF`) | yes |
| `coef_ext!` | SENSIS after L36 | coef_ext.vda L75 (`$IFI`) | yes |
| `mxpar_stc` | SPINES | recurrin.stc L24, L44 (`$IFI`) | yes |
| `maindrv_controls`, `report_controls` | STAGES, SENSIS after L33-36 | rptmain.mod L14-22, solsetv.v3 L11 | yes |
| `stages_at_init_ext` (`powerflo_gams`, `solve_now_unported`) | STAGES after L33-35 | init_ext.vda L133, solve.stc L54 (`$IF`) | yes |
| `solve_now_unported` | SPINES, and STEPPED at the include, with TIMESTEP read beside it for L38 | solve.stp L10, L316 (`$IFI`); maindrv.mod L111 (`$IF SET`) | yes |
| `rpt_stages` (a refusal) | STAGES after L33-35 in any case, from the three names | rpt_obj.rpt L17-18 (`$IFI`, in quotes), eqobjvar.rpt L15, L39 (`$IFI`) | yes; the blank since this change |
| `rpt_sensis` (a refusal) | SENSIS after L36 | rptlite.rpt L131 (`$IFI`) | yes, but for a blank; such a run is refused before the reports |
| `objann_on`, `objann_unported` | STAGES and SENSIS after L33-36 | maindrv.mod L36, eqobj.mod L70 | yes, but for a blank; such a run is refused before |
| `init_ext_vda_unported` | STAGES, SENSIS, SPINES, CLI at the include | init_ext.vda L129 (CLI, `$IF`); maindrv.mod L33-35 (`$IFI`), then init_ext.vda L133 (`$IF`) | a refusal, each test as GAMS compares it. Under SENSIS it also names L133, which GAMS does not take |
| `untranslated_families`, `bounds_unported`, `objective_unported`, `eqobjinv_prep_unported` | STAGES at the include | eqobj.mod L75-76, eqobjinv.mod L296 (`$IFI`); the bound files (`$IF`; bnd_ucv.mod L37, bnd_ucw.mod L23, L25 `$IFI`) | refusals, right for STAGES and SPINES; under SENSIS GAMS skips the `$IF` lines of the bound files and takes their `$IFI` lines; `run_model` refuses the run before. SENSIS itself is not in them: a state built from a dump with SENSIS YES and STAGES NO in its table is not refused, before this change or now |
| `stp_unported` | STAGES, SENSIS, SPINES, CLI at the include | solve.stp L10-13, L149, clearsol.stp L26 (`$IFI`) | a refusal; for STAGES, SENSIS and SPINES the same runs, for CLI as GAMS compares it |
| `untranslated_families`, `prep_ext_unported`, `coef_ext_unported` | ABS and CLI at the include | initmty.mod L466, L469 (`$IFI`, in quotes) | yes: nothing changes them later |
| `bounds_unported` | whether SPOINT, STEPPED are set, at the include | spoint.mod; maindrv.mod L40 | yes; the STEPPED of L38: next row |
| `stepped` (`src/coef/coef_alt.jl`; `var_uc`, the steps) | whether TIMESTEP is set, for STEPPED `+` | maindrv.mod L38, L40, L111 | yes; FIXBOH (STEPPED `-`) is refused |
| the DD reader (`init_control`) | SPOINT in initmty.mod | initmty.mod L440-442 | yes, before maindrv.mod |

Each test this change touched or added, with the GAMS line it stands for, and
what the test gives for six values of the control. "true" is GAMS's outcome of
the line and that of the test in TIMES.jl alike, and so is "-" (false):

| Test | GAMS line | Form | YES | yes | `"YES "` | `"yes "` | `" YES"` | NO |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `init_ext_vda_unported`: CLI | init_ext.vda L129 | `$IF`, no quotes | true | - | true | - | true | - |
| the same: STAGES | maindrv.mod L33 `$IFI`, no quotes, which makes it the YES that init_ext.vda L133 (`$IF`, no quotes) reads | both | true | true | true | true | true | - |
| the same: SENSIS; SPINES | maindrv.mod L34; L35 | `$IFI`, no quotes | true | true | true | true | true | - |
| `bounds_unported`: STAGES | the bound files (`$IF`, no quotes; bnd_ucv.mod L37, bnd_ucw.mod L23, L25 `$IFI`), after L33 | both | true | true | true | true | true | - |
| `objective_unported`: STAGES | eqobj.mod L75-76, after L33 | `$IFI`, no quotes | true | true | true | true | true | - |
| `eqobjinv_prep_unported`: STAGES | eqobjinv.mod L296, after L33 | `$IFI`, no quotes | true | true | true | true | true | - |
| `untranslated_families`: STAGES; SPINES | maindrv.mod L33; L35 | `$IFI`, no quotes | true | true | true | true | true | - |
| the same line: ECB, ETL, CLI, ABS, MCA | initmty.mod L461, L465, L466, L469, L470 | `$IFI`, in quotes | true | true | - | - | - | - |
| `stp_unported`: STAGES, SENSIS, SPINES | solve.stp L10-11 (`$IFI`, no quotes), after maindrv.mod L33-35 | both | true | true | true | true | true | - |
| `stp_unported`: CLI | solve.stp L149, clearsol.stp L26 | `$IFI`, no quotes | true | true | true | true | true | - |
| `rpt_stages`: STAGES, SENSIS, SPINES | maindrv.mod L33-35, then rpt_obj.rpt L17-18 (in quotes) and eqobjvar.rpt L15, L39 (`$IFI`) on the YES or `Yes` they make | `$IFI` | true | true | true | true | true | - |
| `sow_tags`: STAGES; SPINES | maindrv.mod L66-67 (`$IF`, no quotes), after L33; L35 | both | true | true | true | true | true | - |
| `sow_tags`: SENSIS | maindrv.mod L66-67, after L34, which makes STAGES `Yes` | `$IF` | - | - | - | - | - | - |

Two tests are no comparison with YES, or differ:
- STEPPED in `switch_table` is left out when TIMESTEP or FIXBOH is set:
  initmty.mod L445-446 are `$IF SET`, true for each of the six values, NO too.
- VALIDATE, on the same line of `untranslated_families`, was not changed and
  does not see a blank, where initmty.mod L425 (`$IFI`, no quotes) does. No run
  reaches it: the DD reader stops at L425 on all five forms of YES.

What a run does with the same values (GAMS: compile-only runs of demo12 for
CLI, of demo12_stc without its STAGES line for the other three):

| Control | Value | GAMS | TIMES.jl |
| --- | --- | --- | --- |
| STAGES | the five forms of YES | the stochastic model (SW_TAGS) | refused, init_ext.vda L133 |
| SENSIS | the five forms of YES | the sensitivity run (SW_NOTAGS) | refused, maindrv.mod L33-36 |
| SPINES | YES, yes | the stochastic model (SW_TAGS) | refused, maindrv.mod L33-36 |
| SPINES | `"YES "`, `"yes "`, `" YES"` | not compiled, error 140 (eqmain.mod L30 has quotes) | refused, the same |
| CLI | YES, yes | compiled with the climate extension | the DD reader stops, initmty.cli L120 |
| CLI | `"YES "`, `" YES"` | not compiled, errors 120, 140, 170 | refused, init_ext.vda L129 |
| CLI | `"yes "`, also with `$SETGLOBAL` | the plain model | the plain model |
| CLI with TIMESTEP 20 | `"yes "` | not compiled, error 140 (solve.stp L149 reads CM_MAXC, which only initmty.cli declares) | refused when the run is solved, solve.stp L149; with `solve=false` it returns `:stepped`, as a stepped run does whatever `stp_unported` refuses |
| all four | NO | the plain model | the plain model |

On a state built from a dump, CLI `yes` or `Yes` without a blank is no longer
refused at init_ext, where L129 is false; `prep_ext_unported` refuses it at the next step.

Still open, not stopped and not the same as GAMS:
- `$SET ECB YES` in a file of the run that includes initmty.mod and ends:
  `%EXTEND%` holds ECB and ppm_ext.ecb L16 sets the global ECB YES after
  maindrv.mod has begun; TIMES.jl generates the model without the extension.
- PGPRIM set in such a file, as "Change 18 as built" says.
- `$SET WAVER "YES "`, with a blank: GAMS includes fillwave.gms (coef_ext.vda
  L14, `$IFI` without quotes), and the refusal of WAVER YES does not see it.
- `$SET INTEXT_ONLY "YES "`: TIMES.jl stops with a `KeyError`, not with the
  refusal of INTEXT_ONLY YES.

Check: unit tests (`test/unit/test_m15_source_globals.jl`; the forms above fail
without the repair. The entry CLI of `SOURCE_GLOBALS` has no test: every form
that loads initmty.cli stops in the DD reader before a table is made. The
assertions on forms this change leaves alone, STAGES NO and the plain run, pass
without it too) and `test/unit/test_sow_tags.jl` (the tables of the SENSIS,
SPINES and STAGES cases). The table of the six values is a test set of the first
file. The four forms of the comparison, and maindrv.mod L33-36 on the six values, were run as a small program in GAMS.
Seven forms of demo12 with a blank were compiled with GAMS
(CLI, ECB, MCA, WAVER and STAGES `"YES "`; STAGES NO beside SENSIS or SPINES
`"YES "`; compile only), and the plain run. 74 forms of demo12 and demo12_stc were compiled with GAMS
54.6.1 (compile only, 1 Jan 2027): on the 62 for which TIMES.jl makes a table,
STAGES, ABS, SPOINT and STEPPED are equal to GAMS's (no form with CLI makes one). The tables of the run files of TIMES_Demo,
TIMES-NZ, OTCGEN, OTNYC, OTUS9r, the crafted cases, the template and the
fixtures (180 files) are the same before and after, but for the SENSIS and the
SPINES case, which gain STAGES YES. No gate was run.
