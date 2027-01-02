kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## M1.7 change 8 as built (2 Jan 2027)

The climate extension, run option CLI YES: every `*.cli` file of v4.9.8 but the
reports (rpt_ext.cli, rpt_par.cli: M1.6). Code: `src/ext/cli/`, listed by
`src/ext/cli/cli.jl`.

The statements, when they run, and what holds them:

| GAMS (v4.9.8) | When it runs | Data it needs | Function | Stochastic, stepped, SENSIS, SPINES |
| --- | --- | --- | --- | --- |
| initmty.mod L466, L476; initmty.cli L10-133 | compile | none; two TABLE statements | the DD reader; `ddtable!` (`src/dd/ddparse.jl`) | the same |
| init_ext.vda L129 | init_ext, between L128 and L130 | UC_CLI | `uc_cli_attr!` | the same |
| ppm_ext.cli L12-19 | after ppmain.mod, before ppm_ext.dsc and ppm_ext.vda | CM_GHGMAP, IRE_CCVT, RC, CM_PPM | `ppm_ext_cli!` | the same |
| ppm_ext.cli L21-45 | then | CM_COUPLE, CM_DECAY, CM_STATS, what UNCD7 holds | `ppm_ext_cli!` | the same |
| ppm_ext.cli L48-71 | then | CM_LINFOR, CM_FORCMAP, CM_HISTORY, CM_DEFAULT, CM_CONST, E | `ppm_ext_cli!` | the same |
| coef_ext.cli L15-51 | after coefmain.mod, before coef_ext.vda | the control CM_CALIB, M, B, CM_HISTORY, CM_STATS | `coef_ext_cli!` | the same |
| coef_ext.cli L54-78 | then | CM_PHI, CM_MAXC, UC_CLI, DAM_BQTY | `coef_ext_cli!` | L77 under STAGES |
| coef_ext.cli L82-109 | then | CM_CONST EXT-EOH and BEOHMOD, CM_MAXC, MIYR_VL, LEAD | `coef_ext_cli!` | L87 under STAGES |
| coef_ext.cli L111-161 | then | CM_CONST, CM_PHI, CM_LED, ALTOBJ, M, B, LEAD | `coef_ext_cli!` | L114-117 under STAGES |
| coef_ext.cli L164-174 | then | CM_CO2GTC, RTCS_VARC, PERIODYR, Y | `coef_ext_cli!` | the same |
| coef_ext.cli L179-194 | then | CM_LINFOR, CM_MAXCO2C, CM_MAXC, CM_EXOFORC, UC_CLI | `coef_ext_cli!` | L184-185, L196-202 under STAGES |
| coef_ext.cli L206-219 | then | CM_LINFOR, CM_EXOFORC | `coef_ext_cli!` | the same; its entry SLOPE only from forcupd.cli |
| mod_vars.cli | declarations and bounds | CM_LED, CM_BEMI | `bnd_cli!` | SOW index under STAGES |
| equ_ext.cli, mod_ext.cli | after eqmain.mod, before equ_ext.vda | the coefficients above | `eq_cli!` | SOW index under STAGES; written over T, not SUBT(T) |
| equserco.mod L101, uc_cli.mod | the RHS-direction part of the dynamic user constraints | UC_CLI, UC_ATTR | `uc_cli!` | SOW index under STAGES |
| eqdamage.mod L25, L84 | the damage equations | DAM_COST of a climate variable | refused (`cli_unported`) | the same |
| solve.stp L91, L149; clearsol.stp L26 | between the steps | UC_CLI, CM_MAXC | refused (`cli_unported`) | stepped only |
| sensis.stc L11, L38; solve.stc L58, L88, L127 | between the solves | S_CM_* | refused (`cli_unported`) | stochastic only |
| forcupd.cli L10-22 | only preppm.msa L62 includes it | MACRO MSA | not reached: MACRO is refused | MACRO only |
