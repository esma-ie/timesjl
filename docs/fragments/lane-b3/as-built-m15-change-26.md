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
`sow_tags` (`src/model/sow_tags.jl`) reads STAGES from the table as written and
gives a SENSIS run the tags of a STAGES run, where GAMS has those of a
deterministic one (maindrv.mod L66-67, case-exact); generation stops before
they are used.

Still open, not stopped and not the same as GAMS:
- `$SET ECB YES` in a file of the run that includes initmty.mod and ends:
  `%EXTEND%` holds ECB and ppm_ext.ecb L16 sets the global ECB YES after
  maindrv.mod has begun; TIMES.jl generates the model without the extension.
- `$SET STAGES "YES "`, with a blank: the run's own value hides the source's
  global; maindrv.mod L33 reads it as YES and the refusals do not.

Check: unit tests (`test/unit/test_m15_source_globals.jl`; each form fails
without the repair). 74 forms of demo12 and demo12_stc were compiled with GAMS
54.6.1 (compile only, 1 Jan 2027): on the 62 for which TIMES.jl makes a table,
STAGES, ABS, SPOINT and STEPPED are equal to GAMS's (no form with CLI makes one). The tables of the run files of TIMES_Demo,
TIMES-NZ, OTCGEN, OTNYC, OTUS9r, the crafted cases, the template and the
fixtures (180 files) are the same before and after, but for the SENSIS and the
SPINES case, which gain STAGES YES. No gate was run.
