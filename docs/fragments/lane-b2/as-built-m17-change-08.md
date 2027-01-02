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
| eqdamage.mod L25, L84 | the damage equations | DAM_COST, DAM_BQTY or DAM_TQTY of a climate variable | refused (`cli_unported`) | the same |
| solve.stp L91, L149; clearsol.stp L26 | between the steps | UC_CLI, CM_MAXC | refused (`cli_unported`) | stepped only |
| sensis.stc L11, L38; solve.stc L58, L88, L127 | between the solves | S_CM_* | refused (`cli_unported`) | stochastic only |
| forcupd.cli L10-22 | only preppm.msa L62 includes it | MACRO MSA | not reached: MACRO is refused | MACRO only |

- **One solve.** forcupd.cli makes the forcing function again from the solution
  before it, but only preppm.msa L62 includes it (MACRO MSA). In every run
  TIMES.jl accepts, GAMS solves the climate model once, with the line of
  coef_ext.cli L206-216, so the harness needs nothing new.
- **What the model is.** Each gas has boxes (CO2 three, CH4 and N2O one that decays
  and one that holds what was in the air before industry). CM_AA, CM_BB and CM_CC carry
  a box from one milestone year to the next: the yearly matrix to the power of the years
  between, and the sums that bring in the emissions of this period (from its first
  year B on) and of the one before. The forcing is a line in the boxes, and two
  temperature boxes follow it.
- **Order of calls.** `ppm_ext_cli!` is the first call of `ppm_ext_actef!`, and
  `coef_ext_cli!` the first of `coef_ext!`, as %EXTEND% has CLI before DSC and VDA. No
  step of `PRESOLVE_STEPS` is new. `eq_cli!` comes between `eq_blnd!` and `eq_acteff!`.
- **OPTION CM_COUPMAP.** ppm_ext.cli L28 (`<=`) makes it (agent, gas, box) and
  coef_ext.cli L51 (`<`) makes it again as (gas, agent, box), the order
  equ_ext.cli L39 reads.
- **CS goes before LAMBDA** (ppm_ext.cli L67-70): CS has a default, so a LAMBDA given
  alone is replaced by GAMMA/CS. A LAMBDA counts only beside CS 0.
- **CM_MAXC is not interpolated** unless an option asks for it (coef_ext.cli L181,
  default -1); a year between two milestone years is a limit on the line
  between them, and a limit in the first period has no term on a concentration.
- **As GAMS has it, worth knowing.** Three places where a term counts for less than a
  reader would expect: see the candidate rows in docs/discrepancies.md (UC_CLI on a
  concentration, CH4-MT or N2O-MT as the agent of CM_COUPLE, UC_CLI with UC_T_SUCC).
- **What still stops a run** (`cli_unported`; each was part of the stop on CLI YES):
  CLI with STAGES, SENSIS, SPINES or TIMESTEP, and a damage cost or
  damage quantity of a climate variable in a run with a DAM_COST. A stepped run needs more than solve.stp L91 and L149: clearsol.stp L26
  sets the levels of VAR_CLIBOX to 0 between the steps, and the rows of equ_ext.cli run over T, not
  over the periods of the step, beside commodity balances that exist for the step only. A dump that declares the extension without the switch CLI
  in its table stops too, as before.
- **Reports.** rpt_ext.cli, rpt_par.cli and rpt_dam.mod L19-20 are not translated
  (M1.6). They read CM_BOXMAP, CM_PHI, CM_STAT0, CM_CONST, CM_CALIB, CM_LED,
  CM_EXOFORC, CM_OFOR, CM_FORCMAP, CM_LINFOR, CM_PPM, CM_TKIND, CM_EMIS, SUPERYR,
  MIYR_1, CM_SIG, CM_SIG1, CM_REBOX and CM_ATMAP, the levels of VAR_CLIBOX and
  VAR_CLITOT, and the marginals of EQ_CLITOT and EQ_CLIMAX; all are in the state and
  the model now.

Proof: the statements of ppm_ext.cli and coef_ext.cli, run by GAMS 54.6.1 on 320
made-up data sets (EPS, zero and absent values among them), give the same 1,359,184
records of 85 symbols at 1e-12 as TIMES.jl, in 640 states; that program is not in the
repository, and it does not reach coef_ext.cli L78 (a damage quantity of the forcing),
which has a unit test. `test/unit/test_m17_cli_data.jl` and
`test_m17_cli_model.jl`: values and rows worked out by hand from the statements;
of 123 deliberate faults in the three source files the two tests found 111 at first and 11
more once they were made stricter, and the one left changes nothing: ppm_ext.cli L53
leaves out CO2-GTC, which L51 has left out already, because of its FORC-CO2 in initmty.cli L74. demo12_cli, demo12_clifor and demo12_cliuc run from their DD files to
the optimum with HiGHS. In demo12_cli the boxes and temperatures of the optimum are those of a
simulation year by year from its emissions, and without its limits the objective is
demo12's own. Layers 1 to 3 wait for the GAMS references of the three cases.
