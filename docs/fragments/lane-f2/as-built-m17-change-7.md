kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## M1.7 change 7 as built: the ABS extension (ancillary balancing services)

(No plan document exists for M1.7: this note stands with the M1.5 notes until the managing
session gives it a place.)

Goal: a run with `$SET ABS YES` gives the same data, the same LP and the same optimum as GAMS.

### The GAMS lines, in the order of a run (v4.9.8)

initmty.mod L469 puts ABS in %EXTEND% after VDA, so every ABS file runs right after the
VDA file of the same step (main_ext.mod). T is MILESTONYR, V MODLYEAR, LL ALLYEAR.

| File, lines | Statements | Writes | Switches | Where in the run | Needs |
| --- | --- | --- | --- | --- | --- |
| initmty.abs L8-56 | declarations; CLVT, RSP, BS_K labels; `ITEM / SI /` | 13 input parameters, 15 sets, BS_RTCS | sets %ABS% YES | initmty.mod L476, compile time | the DD reader (has it) |
| init_ext.abs L9 | `SET BS_RVT` | | | compile time, maindrv.mod L55 | |
| init_ext.abs L11-33 | reserve types rounded; reserve commodities taken out of TOP and put in the NRG type RATE; direction sets; invalid data removed | BS_BSC, BS_RTYPE, RP_UPR('FX'), TOP, NRG_TMAP, BS_ABD, BS_APOS, BS_ANEG, BS_DEMDET, BS_OMEGA, BS_DELTA, BS_LAMBDA, BS_DETWT, BS_SIGMA, BS_RMAX, BS_STIME, TRACKP, Z | | maindrv.mod L55, before ppmain.mod | init_ext.vda |
| prep_ext.abs L10-35 | reserve commodities into RC; the groups BS_K; inter- and extrapolation; clean-up | RC, BS_K, BS_RTCS, BS_LAMBDA, BS_DETWT, BS_SIGMA, BS_SHARE, BS_MAINT, BS_RMAX, BS_BNDPRS, BS_BSC, BS_OMEGA | | preppm.mod L217 | fillparm.gms, prepparm.gms |
| coef_ext.abs L10-114 | processes classed (storage, supply, end use); levelling; defaults; imbalance topology; balance sets; RMAX made monotone with a QA log line; UC map; COEF_AF of periods without capacity | BS_BSC, BS_ENDP, BS_STGP, BS_STIME, BS_SUPP, BS_NEGP, BS_PRS, BS_RTCS, BS_OMEGA, BS_DELTA, BS_MAINT, RP_UPL, ACT_UPS('N'), BS_RMAX, BS_SIGMA, BS_SHARE, BS_TOP, GR_GENMAP, BS_COMTS, BS_RTK, RHS_COMBAL, RCS_COMBAL, RHS_COMPRD, RCS_COMPRD, COM_BNDPRD, COM_AGG, RC_AGP, RPC_CONLY, BS_SBD, BS_UCMAP, COEF_AF | | maindrv.mod L73 | coef_ext.vda, pp_qaput.mod |
| mod_vars.abs L10-36 | variables and equations declared | VAR_COMLV, VAR_BSPRS (VAR_RLD is in mod_vars.mod) | %SWD% | compile time, maindrv.mod L78 | |
| mod_vars.abs L39-49 | BS_CAPACT defaults; lower bound of VAR_COMLV('DET'); reserve bounds | BS_CAPACT, VAR_COMLV.LO, RPT_OPT('RATE','1'), BS_BNDPRS, VAR_BSPRS.LO and .UP | | maindrv.mod L78 | |
| eqlducs.vda L60-61 | macro SPRSV, a term of eq_sudload | | %ABS% | eqmain.mod, equ_ext.vda | eqlducs.vda |
| equ_ext.abs L11-31 | dispatching sets taken over by the ABS equations; maintenance cleaned; vintages with reserves | BS_UPL, BS_UPC, RP_UPL, RP_UPC, RP_UPS, AFS, AFUPS, NCAP_AFC, RPS_UPS, BS_MAINT, BS_RVT, scratch | %PGPRIM% | maindrv.mod L80, after the VDA equations' sets; execution order before every equation of the SOLVE | eqactups.vda, eqlducs.vda |
| equ_ext.abs L35-208 | EQ_BS00 to EQ_BS28 (19 blocks) | | %REDUCE% (%cal_red%), %STAGES%, STEPPED, DEFINED REG_FIXT | the SOLVE | cal_nored.red, cal_red.red |
| uc_cap.mod L44-50 | reserve flows in the user constraints' capacity term | | %ABS%, %VDA%%5 = YESS | the SOLVE | uc_cap.mod L36-42 |
| mod_ext.abs L9-28 | the equations put in the MODEL | | %OBMAC% (always YES) | maindrv.mod L84 | |
| clearsol.stp L27 | VAR_BSPRS.L set to 0 | | stepped runs | between steps | solve.stp |
| rptlite.rpt L172-173 | reserve provision in PAR_POUT | | RPT_OPT('RATE','1') | the reports | M1.6, not in this change |

### What was built

One file per GAMS file in `src/ext/abs/`, listed by the hub `abs.jl`: `init_ext.jl`,
`prep_ext.jl`, `coef_ext.jl`, `mod_vars.jl`, `equ_ext.jl` (L11-31), `eq_bs.jl` (L35-208)
and `uc_cap.jl` (uc_cap.mod L44-50 and the macro SPRSV). Every call from another file is
behind `abs_on(tm)`, so a run without ABS YES does nothing new. The DD reader needed one
change: a `$MACRO` continued with `\` over a `$IF` line (eqlducs.vda L60-61).

### Runs where the lines act otherwise

| Run | What happens |
| --- | --- |
| REDUCE NO | translated (EQ_BS24 L175-179, EQ_BS02, EQ_BS25); the variant reduce_off of demo12_abs |
| TIMESTEP | translated (SUBT(T)); the data statements run once, before the steps; demo12_absstp |
| timeslices turned off (TS_OFF) | translated (RTS(S)); demo12_abstso |
| STAGES YES | refused as before, by its switch; the SOW tags of the rows are written but not tested |
| DUC YES | refused as before, by its switch |
| VDA not exactly YES | refused as before (eqmain.mod L23, uc_cap.mod L36) |
| ABS as an argument of initmty.mod | refused as before |
| BS_RVT in a GAMS dump, ABS not YES | refused as before |

No stop is new and none is wider. One existing error is now met by more runs: when a process has
dispatching or start-up data, timslice.mod L121 divides by TS_CYCLE and G_YRFR, and with a
timeslice tree that differs between regions one of them can be 0. TIMES.jl stops there with
"timslice.mod L121: division by zero" (D46; GAMS stops there too).
init_ext.abs L14 makes that data (RP_UPR) for every process with a reserve, so ABS runs always pass L121.

### Checks

- Data: the statements of the five data parts against values worked out by hand
  (`test/unit/test_abs_prep.jl`). Not tested there: coef_ext.abs L19 (PRC_SC), L21 and
  L27.
- Rows: one or more rows of each of the 19 equations, the bounds, the reserve term of
  eq_sudload and of a user constraint, by hand (`test/unit/test_abs_rows.jl`).
- demo12_uc with ABS YES and no reserve data has the same LP as without the switch.
- The three crafted cases solve with HiGHS. Every equation binds in demo12_abs or in
  demo12_abstso (EQ_BS07 only in the second).
- The 67 order fingerprints are unchanged.
- GAMS parity, with GAMS 54 (1 Jan 2027): demo12_abs passes layers 1 to 3 in both
  variants, from the dump and from the DD files. The first gates of the other two cases
  failed on two faults older than this change. demo12_absstp: layer 2, steps 1 and 2,
  start-up costs of later vintages in EQ_OBJVAR (eqobjvar.mod L36-39), corrected by M1.3
  change 86. demo12_abstso: layer 1 on RCS_COMBAL (dynslite.vda L85), corrected by M1.3
  change 85. With the two changes both cases pass layers 1
  to 3 too, demo12_absstp in each of its three steps (both variants, from the dump and
  from the DD files).
- The second reader ran the .abs files verbatim in a GAMS program without TIMES data, on
  random data with EPS, zero, absent and negative values: 28 cases of data without a
  difference, and 21 models, 11 of which showed the one difference found: the sign of
  GR_GENMAP = EPS in EQ_BS02, which TIMES.jl took as 0. It is EPS now (G122, G143), with a unit test.

### Reached by no case

No row of demo12_abs or demo12_abstso depends on these (U56). The random test
above covers the data and equations of the first five.

- coef_ext.abs L19 (PRC_SC), L21, L27, L28 and L35. L28 and L35 have a unit test.
- EQ_BS02: the factor 1+RTCS_FR, and that the charging flow does not carry
  RS_FR*(1+RTCS_FR) (unit test).
- EQ_BS02 with GR_GENMAP = EPS (unit test).
- EQ_BS23: EXP(PRC_SC).
- EQ_BS25: the condition PRC_NSTTS+PRC_STGTSS.

- The early-retirement term %RCAPSBM% in the capacity of EQ_BS04, EQ_BS23, EQ_BS27 and
  EQ_BS28.
- The power 1$RPC_AFLO in EQ_BS24 (L179).
- A vintaged process with capacity from before the first period (ELCTNGAS01, the vintaged one,
  has none), in the capacity of the same equations.
- The branch of EQ_BS02 for exchanges whose flow is their activity (RPC_AIRE).
- BS_MAINT on a storage with a capacity factor by output flow (RPS_CAFLAC).
- STAGES YES, refused.

### Left to others

The report lines rptlite.rpt L172-173 are M1.6's. clearsol.stp L27 sets VAR_BSPRS.L to
0 between steps; only the reports read it.

An ABS value with a blank inside (`$SET ABS "YES "`) stops with an internal message of
TIMES.jl that does not name the cause. GAMS does not load the extension for it
(initmty.mod L469 compares '%ABS%' in quotes) but takes its lines elsewhere
(`%ABS%==YES`), and by the source cannot compile the run either. Left as it is.
