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
