kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 26, the join with the work of 1 Jan 2027, as built

Change 26 was joined with M1.3 changes 74a to 74d, M1.5 changes 12, 13 and 25,
M1.6 changes 8 and 16 and M1.7 change 2, and every reader in `src/` of the
eleven names of `SOURCE_GLOBALS` and of SENSIS and SPINES was held against its
GAMS line (v4.9.8) for the six values YES, yes, `"YES "`, `"yes "`, `" YES"`
and NO. Where this note and "Change 26 as built" differ, this one is right.

- One reading of %STAGES% after maindrv.mod L33-35: `stages_switch` and
  `stages_yes` (`src/model/sow_tags.jl`, change 74a). The refusals
  `bounds_unported`, `objective_unported`, `untranslated_families` and
  `eqobjinv_prep_unported` read it, so they see SENSIS and SPINES too, and
  `sow_tags` does. `switch_yes` (74a) and `yes_ifi` (26) give the same answer
  on the six values and on values that keep quotes; they differ on a value with a
  tab, which was not run in GAMS.
- WAVER with a blank is followed (`waver_yes`, change 13), no longer open.

Readers corrected:

| Reader | GAMS line | Form | Before |
| --- | --- | --- | --- |
| `rpt_dam!`: CLI | rpt_dam.mod L19-20 | `$IF`, no quotes | also stopped for yes and `"yes "`; GAMS writes the ordinary damage report for `"yes "` |
| `objann_on`, `objann_unported`: STAGES, SENSIS, SPINES | maindrv.mod L33-36 | `$IFI`, no quotes, then `$IF` | a blank was not dropped |
| `rpt_sensis`: SENSIS, SPINES | maindrv.mod L34-36, rptlite.rpt L131 | `$IFI`, no quotes | the same |
| `eqobjinv_prep_unported`: STAGES | eqobjinv.mod L296, after maindrv.mod L33-35 | `$IFI`, no quotes | read STAGES alone |
| `ctst`, `objective_switches`, `rpt_ctst`: OBLONG | initmty.mod L429 | `$IFI`, no quotes | a blank was not dropped; `controls_unported` stops such a run |
| `preppm!`: DATAGDX | preppm.mod L11 | `$IFI`, no quotes | the same: the scalar Z for `" YES"` |
| `gdomain_filter!` (the DD reader): DATAGDX | setglobs.gms L13 | `$IF`, no quotes | the same: stopped for `" YES"` where GAMS filters |

Readers that agree with their line as they were:

| Reader | GAMS line | Form |
| --- | --- | --- |
| `sow_tags`, `mod_vars_stc!` and the other code under the stochastic tags | maindrv.mod L66-67, after L33-35 | `$IF`, no quotes |
| `stages_stc`, `stages_on_stc`, `bnd_ucw_data_stc!` | preppm.mod L216, maindrv.mod L65, bnd_ucv.mod L37, bnd_ucw.mod L23, L25 | `$IFI`, no quotes |
| `sensis_stc` | stages.stc L16, L220 | `$IF`, no quotes |
| `coef_ext!`: SENSIS | coef_ext.vda L75 | `$IFI`, no quotes |
| `mxpar_stc`: SPINES | recurrin.stc L24, L44 | `$IFI`, no quotes |
| `init_ext_vda_unported`, `stp_unported`, `rpt_stages` (which `rpt_dam!` reads too: rpt_dam.mod L12, L26-27, `$IFI`) | as in "Change 26 as built" | |
| `prep_ext_unported`, `coef_ext_unported`, `untranslated_families`: CLI, ABS | initmty.mod L466, L469 | `$IFI`, in quotes |
| `dsc_loaded`: DSC | initmty.mod L467 | `$IFI`, in quotes |
| `oblong_yes`, `varcost`, `coef_alt!`, `eqobjvar_tpulse`: OBLONG | initmty.mod L431, ppmain.mod L159, coef_alt.lin L43-44, L80, L148, eqobj.mod L59 | `$IFI`, in quotes |
| `qack_prep!`: VDA | pp_qack.mod L213 | `$IFI`, in quotes |
| `qa_compile_warnings!`: DATAGDX | ppmain.mod L34, `%DATAGDX%%G2X6%` | `$IF`, no quotes; for `"YES "` and `"yes "` the DD reader stops at this line |
| `controls_unported`, `solve_now_unported`, `stages_at_init_ext` (the DD reader's checks) | the lines they cite | `gif_equal` with the line's own form; VDA: every value but YES is stopped |
| `ptdf_mip`: DSC | powerflo.vda L165, L229, `%DSC%%SOLMIP%` | `$IFI`, no quotes; DSC is NO there after init_ext.dsc L23. A `$SET DSC "YES "` of the run is on change 18's list |
| `bounds_unported`, `stepped`, `switch_table`: SPOINT, STEPPED, FIXBOH, TIMESTEP | initmty.mod L440-446, maindrv.mod L38-40 | whether it is set, no comparison with YES |

Still open, not stopped:
- `$SET VAR_UC "YES "` (and `" YES"`). The lines of the source disagree for it:
  equcwrap.mod L13, equserco.mod L112-114, bndmain.mod L69 and dynslite.vda L126
  have no quotes (true); eqmain.mod L206, mod_equa.mod L167 and rptmain.rpt L253
  have them (false). The maps then carry the bound type and the rows of the
  slack form do not, so by the source GAMS should not compile the run; not run
  in GAMS. TIMES.jl generates the form without slack variables.
- `$SET VARCOST "LIN "` and `$SET OBJANN "YES "`: coef_obj.mod L136, eqobjvar.mod
  L17 and eqobj.mod L70 are `$IFI` without quotes, which drop the blank;
  TIMES.jl does not, and generates the model without the option.

Check: unit tests (`test_m15_source_globals.jl`, "the readers corrected at the
join"; `test_rpt_dam.jl`, `test_m13_preppm.jl`, `test_ddcompile.jl`,
`test_stc_mod_vars.jl`). No GAMS run was made for the join.
