# M1.3 preprocessing: plan (31 Oct 2026)

Source: TIMES v4.9.7, etsap-TIMES/TIMES_model @ d9a6a25. Translate one file or
block per change, in execution order; GAMS names kept; every function cites
its lines. Agreed with James on 31 Oct 2026; M1.3 translation starts once the
M1.2 gate passes (CLAUDE.md), change 0 (infrastructure) alongside the M1.2
close-out.

## Scope: from the input dump to the ppm dump

maindrv.mod L55-58 (v4.9.7):

- L55: the extensions' `init_ext` (`init_ext.dsc`, `init_ext.vda` with
  `equcrtp.vda` INIT_EXT; `prepparm.gms` is called from `equcrtp.vda`
  PREP_EXT, L55, and belongs to the prep segment);
- L56: `ppmain.mod` and its includes (`timslice.mod`, `pp_off.mod`,
  `preppm.mod` with `prepxtra.mod`, `fillparm.gms`, `fillvint.gms`,
  `curex.gms`, `preshape.gms`; `filparam.gms`, `filshape.gms`, `pp_qafs.mod`,
  the levelising macros `pp_lvl*.mod`, `pp_chp.mod`, `eqflomrk.mod`,
  `pp_reduce.red` with `dynslite.vda`) and the extension stages inside it
  (`prep_ext.vda` at preppm.mod L217, `pp_prelv.vda` at ppmain.mod L615);
- L58: the extensions' `ppm_ext` (`ppm_ext.dsc`, `ppm_ext.vda` with
  `pp_actef.vda`, `resloadc.vda`, `equcrtp.vda` PPM_EXT, `dynslite.vda`).

Plus `cal_red.red` on the equation side, which REDUCE YES needs (M1.1
refused it; the as_run variants of the suite run REDUCE YES).

About 4,200 lines in about 30 files: roughly five times M1.2. The riskiest
part is the interpolation subsystem (`preppm.mod`, `prepparm.gms`,
`fillparm.gms`, `fillvint.gms`): its options decide almost every parameter
the later stages read.

Refused (UnportedError), as in M1.1 and M1.2: TIMES-MICRO / TIMESED
(`pp_micro.mod`), MACRO (`ppmain.tm`), stochastics (`prep_ext.stc`,
`recurrin.stc`), the ETL, CLI and ABS (both translated since, M1.7 changes 8 and 7), ECB and MLF extensions, `INTEXT_ONLY` and
`DATAGDX`, and blending (ppmain.mod L1230-1336) unless a suite model needs it
(blending is translated since change 37, 14 Nov 2026, on the crafted case
demo12_blnd).

## Checkpoints (harness 0.3.0)

The harness dumps every symbol at five points of one GAMS run (the pre-solve
run, `--TJL_CHECKPOINTS=1`; reference/README.md), without editing TIMES:

| Checkpoint | Where (v4.9.7) | How |
| --- | --- | --- |
| `input/` | before `$BATINCLUDE maindrv.mod` | run-file patch |
| `init/` | maindrv.mod L55, after `init_ext.dsc`/`.vda` | `init_ext.tjlref` |
| `prep/` | preppm.mod L217, after `prep_ext.vda` | `prep_ext.tjlref` |
| `prelv/` | ppmain.mod L615, after `pp_prelv.vda` | `pp_prelv.tjlref` |
| `ppm/` | maindrv.mod L58, after `ppm_ext.dsc`/`.vda` | `ppm_ext.tjlref` (M1.2) |

So preprocessing splits into four segments, each started from GAMS's own
state and checked at the next checkpoint. A segment can be translated and
checked on its own; the whole chain (input to ppm, then on to the model) is
tested at the gate. `scripts/m13_inventory.jl` lists what each segment
creates or changes on a reference run.

Symbols created or changed per segment (reduce_off, sets and parameters,
`scripts/m13_inventory.jl`, 31 Oct 2026; cloud pre-solve runs with the PyPI
GAMS 54.6.1):

| Segment | demo12 | OTCGEN | OTNYC |
| --- | ---: | ---: | ---: |
| input → init (init_ext) | 7 | 8 | 9 |
| init → prep (ppmain L1-248, preppm L1-217) | 86 | 97 | 98 |
| prep → prelv (preppm L218-253, ppmain L249-615) | 50 | 57 | 57 |
| prelv → ppm (ppmain L616-1357, ppm_ext) | 76 | 80 | 93 |

## Order (one change each)

| # | GAMS | Lines | Checked at |
| --- | --- | --- | --- |
| 0 | infrastructure: harness 0.3.0 checkpoints, `--only presolve`, `m13_inventory.jl`, demo12 checkpoint fixtures, `m13_probe.jl` | | |
| 1 | init_ext.dsc; init_ext.vda with equcrtp.vda (INIT_EXT) | 11-23; 52-156; 15-38 | init |
| 1b | crafted demo12 states for the init_ext.vda paths no core model reaches (OFF-ranges, peaking, storage, partial loads, UC_ACTBET, ...) | | init |
| 2 | ppmain.mod: declarations, control sets, storage sets, NCAP_PASTI spread | 1-137 | prep |
| 3 | ppmain.mod with filparam.gms (G_OFFTHD): years, periods, B/E/D/M, LEAD/LAG, EOHYEARS | 138-191 | prep |
| 4 | timslice.mod, pp_off.mod | 1-123; 1-23 | prep |
| 5 | ppmain.mod: PASTI migration, START/NOFF, RTP_OFF | 199-247 | prep |
| 6a | preppm.mod with prepxtra.mod SAVE, curex.gms (refused), prepret.dsc PREP, fillvint.gms, filparam.gms, prepparm.gms, fillparm.gms (interpolation) | 1-212 | prep |
| 6b | preppm.mod L213-217: prep_ext.vda with equcrtp.vda (PREP_EXT); the segment's all-symbols check; MY_SUM kept by timslice.mod | 213-217; 1-83; 40-62 | prep |
| 7a | preppm.mod with preshape.gms; ppmain.mod: timestep control, horizon, commodity groups and RC, PG/SPG | 218-252; 249-328 | prelv |
| 7b | ppmain.mod: commodity and process timeslice levels (pp_off.mod for COM_OFF), peaking, RPCS_VAR | 329-460 | prelv |
| 8a | ppmain.mod: lifetimes, refits, capacity transfer, capacity bounds, availability years (pp_off.mod for PRC_AOFF, PRC_FOFF), PRC_ACTFLO | 461-611 | prelv |
| 8b | pp_prelv.vda with pp_lvlfc.mod (FLO_FR); the segment's all-symbols check | 1-125 | prelv |
| 9 | ppmain.mod with pp_qafs.mod, filshape.gms, filparam.gms: SHAPE/MULTI, defaults, capacity-only flows | 616-682 | ppm |
| 10 | ppmain.mod with pp_lvlfc.mod, pp_lvlbr.mod, pp_lvlpk.mod: commodity and availability attributes by timeslice | 683-797 | ppm |
| 11a | ppmain.mod with pp_lvlfc.mod (the flow attributes), pp_chp.mod: flow attributes by timeslice, the FLO_PKCOI default, CHP | 800-821; 1-71 | ppm |
| 11b | ppmain.mod with pp_lvlff.mod, pp_lvlfs.mod, pp_lvlbr.mod (FLO_SHAR), eqflomrk.mod: FLO_FUNC, FLO_SUM, FLO_SHAR, FLO_MARK | 823-845 | ppm |
| 12 | ppmain.mod with pp_lvlif.mod: trade and marketplaces | 846-935 | ppm |
| 13a | ppmain.mod with pp_lvlbd.mod: balance types, IRE conversion, bounds | 936-1001 | ppm |
| 13b | ppmain.mod: cumulative constraints, VAR_COMxxx on the balance RHS | 1003-1056 | ppm |
| 14 | ppmain.mod: storage | 1061-1101 | ppm |
| 15a | ppmain.mod with prepxtra.mod UCINT: the user-constraint defaults (years, regions, timeslices, dynamic and cumulative UCs) | 1101-1179; 61-77 | ppm |
| 15b | ppmain.mod with pp_lvlus.mod: the UC group maps, VAR_CAP and VAR_COMxxx for UCs, UC attributes levelled, RCS_COMBAL/RCS_COMPRD | 1181-1226; 1-40 | ppm |
| 16 | ppmain.mod: blending (refused unless needed; any non-blending statements in the block translated; the whole block in change 37) | 1228-1333 | ppm |
| 17a | ppmain.mod end with pp_reduce.red (dynslite.vda refused, as in 8b) | 1336-1357; 1-188 | ppm (reduce_off and as_run) |
| 17b | cal_red.red: flows substituted by activities on the equation side | 1-59 | layer 2 (as_run) |
| 17c | crafted case TIMES_Demo-demo12_red17b for the 17b paths demo12 does not reach (cal_red.red L37-38 with an RPC_ACT source; bnd_flo.mod L37-39) (James, 5 Nov 2026) | — | layers 2-3 (both variants) |
| 18a | ppm_ext.dsc; ppm_ext.vda with pp_actef.vda (LVL): dispatching and partial loads, the VDA_EMCB sums, ACT_EFF prepared, inherited and levelled | 1-16; 11-58; 9-48 | ppm |
| 18b | ppm_ext.vda with equcrtp.vda (PPM_EXT): shape indexes, flows kept from the reduction, commodity and CHP availabilities, NCAP_AFX/AFM options; the segment's all-symbols check (resloadc.vda refused, dynslite.vda refused) | 59-169; 64-72 | ppm |
| 19 | eqstgips.mod: EQ_STGIPS, inter-period storage (James, 5 Nov 2026: the families M1.1 left untranslated become M1.3 changes) | 13-44 | layers 2-3 OTNYC (both variants); EQ_STGIPS rows on OTCGEN |
| 19b | eqstgaux.mod: the inter-period storage terms of EQ_STGAUX | 25-32 | EQ_STGAUX rows on OTCGEN; crafted demo12 case (CI) |
| 20 | equcrtp.vda (EQU_EXT): EQ(l)_UCRTP and EQN_UCRTC, dynamic process and commodity bounds | 73-123 | layers 2-3 OTUS9r |
| 20b | prepret.dsc: early retirement and refits — DSC code that OTUS9r uses (found 5 Nov 2026 by demo12 variant 5; brought into M1.3 by James, 5 Nov 2026). In four parts (6 Nov 2026); the family stays refused until the last: | | layers 2-3 OTUS9r; demo12_refit (CI) |
| 20b-1 | prepret.dsc EQOBJ: EQ_CUMRET, EQL_SCAP, EQL_REFIT (EQ_DSCRET and the EQL_SCAP IN rows refused; the IN rows: change 48) | 89-117 | the rows of the three families, OTUS9r and demo12_refit |
| 20b-2 | %RCAPSUB%/%RCAPSBM% (prepret.dsc L87-88): the -VAR_SCAP terms in the translated capacity equations (eqcpt.mod, eqcapact.mod, eqpeak.mod, eqcaflac.vda; cal_cap.mod and cal_caps.mod stay refused with their files) | 87-88 | the rows of those families, OTUS9r, demo12_refit, crafted case demo12_refit_afc |
| 20b-3 | prepret.dsc DECL: the VAR_RCAP and VAR_SCAP bounds (and VAR_DRCAP, refused) | 66-80 | column bounds vs CONVERT: OTUS9r, demo12_refit, demo12_refit_afc |
| 20b-4 | prepret.dsc OBJFIX and OBSALV, the objective terms (eqobj.mod L39, eqobjfix.mod L214, eqobsalv.mod L26, L105); the refusal lifted | 134-162 | layers 2-3 OTUS9r; demo12_refit and demo12_refit_afc (CI, whole model) |
| 21 | equserco.mod: dynamic user constraints in the RHS direction (UC_DYNDIR 'RHS', uc_pasti.mod) | 80-106 | TIMES-NZ, OTCGEN |
| 22 | uc_*.mod: user-constraint attributes other than GROWTH (CAP, SYNC, ...) | | TIMES-NZ |
| 23 | eqflomrk.mod: EQ(l)_FLOMRK, market-share flow constraints (the export term, L83-88, checked on the crafted case demo12_mrkx, 13 Nov 2026, #68) | | TIMES-NZ; demo12_flomrk, demo12_mrkx (CI) |
| 24 | eqactups.vda: EQ_SLSIFT, load shifting (with the demo12 load-shifting variant) | 131- | layers 2-3 TIMES-NZ (both variants) |
| 25 | eqmain.mod preparation and pp_qack.mod: the coef -> pre-solve step, so the CI chain runs end to end (in M1.3, not M1.5: James, 5 Nov 2026) | | presolve (demo12 in CI) |
| 25-1 | mod_vars.mod L94 (prepret.dsc DECL, its data statements L44-81), eqobj.mod L14-39 (with prepret.dsc EQOBJ L119-131) and eqobjinv.mod L18-274 (with coef_alt.lin INV, L89-118): the investment cases, spreads, corrections and divisors (8 Nov 2026; the step in parts) | 14-39; 18-274 | the probe's coef -> presolve segment: core models, demo12 cases; crafted case demo12_objinv (CI) |
| 25-2 | eqobjfix.mod, eqobjvar.mod, eqobsalv.mod (with coef_alt.lin FIX and prepret.dsc OBJFIX/OBSALV): their data statements (9 Nov 2026) | 19-175; 11-82 | coef -> presolve: core models, demo12 cases (CI) |
| 25-3 | eqmain.mod L41-262 (RVPT, RTP_OFF, the UC maps and the other data statements between the equation includes), equ_ext (eqactups.vda L1-35 and the other VDA preparations), mod_equa.mod, mod_ext (9 Nov 2026) | | coef -> presolve: residual inventory on the core models and demo12 cases |
| 25-4 | bndmain.mod data statements, pp_qack.mod (less the QA log, 25b) and pp_clean.mod (solve.mod L1, the memory clean-up), and the step's scratch; the coef -> pre-solve step joins the M1.3 chain and the CI chain runs end to end (9 Nov 2026). Follow-up, 14 Nov 2026: bnd_cum.mod L12-20 and L27-38 on FLO_CUM, COM_CUM and RC_CUMCOM in full (FX, N, negative and after-horizon records, the -INF default of L38), on the crafted case demo12_cumc | bnd_cum.mod 12-40 | presolve, every symbol: core models, demo12 cases (CI: test_m13_coef_presolve.jl, test_m13_chain.jl end to end; test_bnd_cum.jl on demo12_cumc) |
| 25-5 | The coefficient stage's scratch (follow-up to 25-4, its open gate item): filparam.gms (coef_obj.mod L41) and fillcost.gms (L120-151) leave F, Z, MY_F, DFUNC, LAST_VAL, FIRST_VAL and MY_FYEAR as their last tuple does, taken in GAMS order and carried from call to call; coef_ext.vda L23 leaves Z. scripts/m13_gate.jl chains the coefficient stage and the coef -> pre-solve step (9 Nov 2026) | coef_obj.mod 41, 120-151; coef_ext.vda 23 | coef: every set and parameter (CI: test_m13_chain.jl); the gate from the input dump to presolve |
| 25b | pp_qaput.mod: the QA log (QA_CHECK.LOG) and its scalars PUTOUT, PUTGRP and ERRLEV, at every pp_qaput call translated so far, and the ERRLEV abort of pp_qack.mod L376-386 (ERRLEV 33: the run goes on with an alert; above 33: stop). TIMES.jl checks errors as GAMS does until JuMP-side checks are added in Phase 2 (James, 6 Nov 2026). The harness does not keep QA_CHECK.LOG yet (harness change, then a GAMS rerun) | 1-16; 376-386 | log text and scalars at init, prep, prelv, ppm; crafted demo12 states for the WARNING, ERROR and FATAL paths (CI) |
| 25b-1 | The QA log's machinery (`src/prep/qalog.jl`: QLOG, pp_qaput.mod, GAMS's PUT rules, G53) and every pp_qaput call and PUTGRP reset of preprocessing: ppmain.mod (L35 compile warnings, G54; L213-230, L273-276, L338-340, L465-471, L524-542, L573-585, L723-728, L765, L848, L878-885, L989, the PUTCLOSE of L1356), timslice.mod L67-104, pp_qafs.mod, pp_lvlbr.mod, pp_lvlbd.mod, pp_lvlif.mod, pp_chp.mod, pp_prelv.vda L81-85, ppm_ext.vda L86-94. The harness keeps QA_CHECK.LOG (0.3.2; `keep_qa_log.py` for earlier references, no GAMS rerun) (9 Nov 2026) | | PUTOUT, PUTGRP, ERRLEV at init, prep, prelv, ppm; the log at ppm, where GAMS's goes on with pp_qack.mod's groups (gate; CI on demo12) |
| 25b-2 | pp_qack.mod's checks (L37-372: the QA groups, 'ALL QUALITY CHECKS PASSED') and the ERRLEV abort (L376-386); the log compared whole at presolve (9 Nov 2026; dynslite.vda L25 stays with TS_OFF data, refused) | 37-386 | log text and scalars at presolve; crafted demo12 states for the WARNING, ERROR and FATAL paths (CI) |
| 25b-3 | Crafted cases demo12_qa (warnings, the run goes on) and demo12_qa99 (a FATAL error, the abort of pp_qack.mod L380) (9 Nov 2026) | | the whole QA log from the input dump (CI: test_qalog.jl); the chain on demo12_qa (gate) |
| 25c | The reduced flows of the M1.2 coefficient stage, refused until now: coef_ptr.mod L38-42 (ACT_FLO of the reduced flows from RPCG_PTRAN, COEF_PTRAN zeroed) and coef_ext.vda L62-69, L75 (ACT_FLO of the singleton ACT_EFF flows, RP_DCGG, RTP_FFCX, RPCG_PTRAN cleared), so the as_run chain goes on past ppm | coef_ptr 38-42; coef_ext 62-75 | coef, every symbol, from GAMS's ppm dump: OTCGEN, OTNYC, OTUS9r, TIMES-NZ steady and shift, demo12 cases (as_run); the gate from the input dump (approved and merged 9 Nov 2026, #81) |
| 26 | curex.gms (preppm.mod L27-28): currency conversion from G_CUREX and R_CUREX into each region's currency. JRC-EU-TIMES-cli_ll has G_CUREX data (found 7 Nov 2026 by the nightly run; brought into M1.3 by James, 7 Nov 2026) | 1-84 | prep: JRC-EU-TIMES-cli_ll on James's machine (verdicts only, docs/test-models.md); crafted case demo12_curex, G_CUREX and R_CUREX in a second currency (CI) |
| 27 | powerflo.vda: the power-flow (PTDF) grid extension, %POWERFLO% YES, which init_ext.vda L134-135 sets when PRC_REACT, GR_PTDF or GG_KGF has data. JRC-EU-TIMES-cli_ll has PRC_REACT data (found 7 Nov 2026; brought into M1.3 by James, 7 Nov 2026). In three parts; the switch stays refused until the last: | | JRC-EU-TIMES-cli_ll on James's machine (verdicts only); demo12 variant 6, PTDF power grid (docs/demo12-variants.md; CI) |
| 27a | powerflo.vda main block (pp_prelv.vda L114: the grid topology, GR_* sets and parameters, PRC_REACT, COM_LIM) and PREP (prep_ext.vda L37) in the phase-angle formulation (9 Nov 2026); the PTDF formulation and the allocation of generation and demand to nodes (GR_PTDF, GR_DEMFR, GR_ENDFR, GR_GENFR, GR_GENMAP, GR_GENLEV data) stay refused for 27a-2, with demo12 variant 6 proper | 1-204 | prelv and prep checkpoints: crafted case demo12_pf (CI: variant fixture) |
| 27b | powerflo.vda DECL (mod_vars.mod L95), POWFLO (equ_ext.vda L101, mod_ext.vda L45) and IREAUX (%IREAUXBAL%, L221): the power-flow variables, bounds and equations; CSTBAL and OBJBAL (L372-435) stay refused with COM_CSTBAL data, which neither case has (translated by change 50, 17 Nov 2026). Done for phase-angle grids (9 Nov 2026): VAR_COMAUX, the reference-node bounds, GR_GRID 'ACT', EQ_GR_POWFLO; EQ_GR_PTDFLO, VIRTCAP, VIRTBND, GENALL, DEMALL (and the IREAUX terms, which need node allocation) come with 27a-2, EQ_GR_XBND with GR_XBND data | 206-370 | layers 2-3: demo12_pf, both variants (CI: public fixture) |
| 27a-2 | powerflo.vda main block, the allocation of generation and sectoral demand to the grid nodes (GR_ENDFR, GR_GENFR, GR_GENMAP, GR_GENLEV data; JRC-EU-TIMES has them): L40-47 (the add-on nodes and their IRE lines) and L109-162 (GR_GENLEV rounded, GR_PRCMAP, GR_ALLMAP, GR_ALGMAP, GR_DEMMAP, GR_ENDC, the sectoral fractions turned into GR_DEMFR and normalised, GR_GENMAP and GR_GENFR normalised, GR_ADO, GR_GNALL). Still refused: GR_PTDF data (the PTDF formulation, L59-64, L172-180) and GR_DEMFR given as data (L107, L131); the equations that use the allocation (EQ_GR_GENALL, EQ_GR_DEMALL, IREAUX terms) are 27b-2 (10 Nov 2026) | 40-47, 109-162 | prelv to coef: crafted case demo12_pfa, both variants (CI: variant fixture); JRC-EU-TIMES-cli_ll locally (verdicts only) |
| 27b-2 | powerflo.vda POWFLO, the rows that use the node allocation: EQ_GR_GENALL (L290-313) and EQ_GR_DEMALL (L314-340), and the IREAUX terms (%IREAUXBAL%, L221, L363-370) that cal_ire.mod L30 adds to EQ_COMBAL's consumption (eqcombal.mod L84, label IREAUXIN, times COM_IE) and EQ_PEAK's net imports (eqpeak.mod L31, IREAUXOUT-, negated); the other cal_ire calls jump to the end of the file (L461-462). The model-stage refusal of node-allocation data is lifted; GR_DEMFR as input data stays refused in the main block. New crafted case demo12_pfd (a second grid node in REG1), since demo12 has one node per region, so GR_DEMFR is emptied and no EQ_GR_DEMALL row exists (13 Nov 2026) | 290-340, 363-370 | layers 2-3: demo12_pfa and demo12_pfd, both variants (CI: demo12_pfd public fixture, demo12_pfa and demo12_pfd variant fixtures); the M1.3 chain to presolve on both |
| 27c | powerflo.vda RPTB (cost_ann.rpt L175): the reporting block, translated with M1.6 and listed here so the file is tracked | 437-462 | M1.6 |
| 28 | eqashar.vda with pp_lvlfc.mod (coef_ext.vda L79): RPCG_ASHAR and the levelling of FLO_ASHAR, refused until now; EQ(l)_ASHAR's exchange branch and storage terms, refused since M1.1 (James, 14 Nov 2026: the refused features are translated now, one change each, each with a crafted demo12 case) | 16-33; 51, 56-65, 75-76 | every checkpoint and layers 2-3 on the crafted case demo12_ashar, both variants (CI: test_ashar.jl) |
| 29 | coef_obj.mod, the control switch ANNCOST LEV, refused since M1.2: ACL takes MINYR, MINYR becomes MIYR_V1, RPT_OPT('OBJ','2') is 1, and MINYR is restored when %CTST% is empty | 31-32 | every checkpoint and layers 2-3 on the crafted cases demo12_lev (OBJ MOD) and demo12_levstd (OBJ AUTO), both variants (CI: test_anncost.jl) |
| 30 | Stepped (myopic) runs, the preparation before solve.stp, refused since M1.2: coef_alt.lin L81 (no RTP_CAPVL under TIMESTEP) and eqobsalv.mod L23-25 (OBJ_SUMS, OBJ_SUMS3, SALV_INV and OBJSCC cleared, the salvage preparation left to the steps). The stepped solve itself (maindrv.mod L38-40 and L109-113, solve.stp) is M1.5: model generation and the bounds still refuse the run | coef_alt.lin 81; eqobsalv.mod 23-25 | every checkpoint to the new `equ` checkpoint (harness 0.3.3), and the pre-solve dump less the 27 symbols the loop of solve.stp assigns, on the crafted case demo12_step, both variants (CI: test_stepped.jl) |
| 31 | EQ(l)_BNDNET and EQ(l)_BNDPRD, refused since M1.1: bounds on the net amount and the production of a commodity at a timeslice above the level it is tracked at, written as equations over the tracked timeslices below | eqbndcom.mod 16-24; eqmain.mod 54-59 | layers 1 to 3 on the crafted case demo12_bndc, both variants, from the DD files (CI: test_eqbndcom.jl, the public and variant fixtures) |
| 32 | EQ(l)_FLOBND, refused since M1.1: bounds on process flows that cannot be bounds of one flow variable (above the flow's timeslice level, a commodity group, a vintaged process, an exchange process, a flow REDUCE replaces), written as equations over the flow variables. Two corrections of `bnd_data!` (bnd_flo.mod L16 and L31) that the crafted case showed | eqflobnd.mod 15-43; eqmain.mod 111-113; bnd_flo.mod 16, 31 | layers 1 to 3 on the crafted case demo12_flobnd, both variants, from the DD files (CI: test_eqflobnd.jl, the public and variant fixtures) |
| 33 | EQ(l)_FLOFR, refused since M1.1: the share of a process flow in a timeslice (FLO_FR), against the flow of the year, of the parent timeslice, or a variable of an aggregate flow (records 'N') | eqflofr.mod 15-27; eqmain.mod 118-120 | layers 1 to 3 on the crafted case demo12_flofr, both variants, from the DD files (CI: test_eqflofr.jl, the public and variant fixtures) |
| 34 | EQ(l)_IREBND, refused since M1.1: limits on the trade of a commodity between a region and one partner region (IRE_BND): imports from an internal region as the partner's exports, imports from and exports to an external region as the region's own flows (the marketplace branch, L46-51, stays refused with RPC_MARKET) | eqirebnd.mod 18-69; eqmain.mod 152-154 | layers 1 to 3 on the crafted case demo12_irebnd, both variants, from the DD files (CI: test_eqirebnd.jl, the public and variant fixtures) |
| 35 | EQ(l)_XBND, refused since M1.1: limits on the total exchange of a commodity of a region (IRE_XBND), whatever the partner: for an internal region its own flows in the direction, for an external region the flows of the internal regions in the other direction through IRE_TSCVT | eqxbnd.mod 17-56; eqmain.mod 241-243 | layers 1 to 3 on the crafted case demo12_xbnd, both variants, from the DD files (CI: test_eqxbnd.jl, the public and variant fixtures) |
| 36 | Dispatching in the linear formulation, refused since M1.1 (James, 14 Nov 2026: the gate is not passed until the remaining refused features are translated; unit commitment first): the preparation and the equations EQ_CAPLOAD, EQ_ACTRAMP, EQ(l)_ACTUPS, EQL_ACTUPC, EQ_ACTPL and EQ_ACTRMPC with the variables VAR_UPS and VAR_UDP; their terms in EQ_OBJVAR, EQE_ACTEFF, EQ(l)_CAPACT, EQ(l)_CAFLAC and EQL_CAPFLO; eqlducs.vda for a model without start-up types. The unit commitment by start-up type (eqlducs.vda L12-124, the case demo12_uc) is change 40 | eqactups.vda 9-117; eqobjvar.mod 36-37, 39; pp_actef.vda 78-80; equ_ext.vda 75; eqlducs.vda 15, 38-39 | layers 1 to 3 on the crafted case demo12_disp, both variants, from the DD files (CI: test_eqactups.jl, the public and variant fixtures) |
| 37 | EQ(l)_BLND, refused since M1.1: refinery blending. The quality of a blend (BLE) made of blending streams (OPR) held against its specifications (SPE), at most, at least, equal or free; with the blending preparation, the terms of the blending variable in the balance, the peak equation and the objective, and the blending costs in the currency conversion | eqblnd.mod 67-71; eqmain.mod 249-252; ppmain.mod 1246-1333; coef_obj.mod 93-94; eqobjvar.mod 105-107; eqcombal.mod 30-35, 75-80; eqpeak.mod 78; curex.gms 59-60 | layers 1 to 3 on the crafted case demo12_blnd, both variants, from the DD files (CI: test_eqblnd.jl, the public and variant fixtures) |
| 38 | EQ(l)_CAPVAC, refused since M1.1: the simulated vintages of PRC_SIMV processes (COEF_CSV, RTP_VINTYR over the simulated vintages, AFSV) and their capacity-activity equation, in place of EQ(l)_CAPACT and EQ(l)_CAFLAC | coef_csv.mod 11-77; eqcapvac.mod 14-28; eqmain.mod 67; mod_equa.mod 74 | layers 1 to 3 on the crafted case demo12_capvac, both variants, from the DD files (CI: test_eqcapvac.jl, the public and variant fixtures, the chain from DD files) |
| 39 | EQ_BNDCST and VAR_CUMCST, refused since M1.3 (25-3): bounds on the costs of a region by cost type (REG_BNDCST in one period, REG_CUMCST over a range of years): investment costs with decommissioning, investment taxes and subsidies, fixed costs, taxes and subsidies, commodity and flow taxes and subsidies, and fourteen aggregates of them | eqbndcst.mod 42-77, 81-213; eqmain.mod 192; bnd_cum.mod 44-48 | layers 1 to 3 on the crafted case demo12_bndcst, both variants, from the DD files (CI: test_eqbndcst.jl, the public and variant fixtures, the chain from DD files) |
| 40 | Unit commitment by start-up type in the linear formulation, refused since M1.1: the preparation (start-up types, their costs and times, the non-operational times DP_NON, the load and the losses of the start-up and shut-down phases DP_PSUD and DP_LOSD), the seven equations eq_sdlogic, eq_sudupt, eq_sdslant, eq_sdminon, eq_sudload, eq_sudtime and eq_sudpll with the variable VAR_UPT, and the start-up costs by type in EQ_OBJVAR. The discrete form (DUC = YES, a MIP) stays refused and is taken up after the M1.3 gate (James, 14 Nov 2026) | eqlducs.vda 12-41, 46-51, 53-124; eqobjvar.mod 38; equ_ext.vda 91; coef_ext.vda 78 | layers 1 to 3 on the crafted cases demo12_uc and demo12_ucv, both variants, from the DD files (CI: test_eqlducs.jl, the public and variant fixtures, the chain from DD files) |
| 41 | EQ_GR_XBND, refused since M1.3 (27b): with GR_XBND data, the bound on a region's net imports into and exports from each power-flow grid it is part of, as a share of the capacity of its lines to other regions in each of its finest timeslices: the line's own capacity in the region, else its capacity in the other region if that region is internal; past investments are constants | powerflo.vda 341-359 | layers 1 to 3 on the crafted case demo12_pfx (demo12_pfd with GR_XBND in both regions and a past investment in the REG1-REG2 line in REG2 only), both variants, from the DD files: 96 rows in each variant; as run, 48 of REG1's rows take the line's capacity in REG2 (CI: demo12_pfx public fixture) |
| 42 | The user-constraint attributes ANNUL, INVCOST, INVTAX and INVSUB, refused since M1.3 (22) (James, 15 Nov 2026: yes to #123, decision 4): in the RHS direction of a dynamic constraint the NCAP term adds the annual, undiscounted investment cost, tax and subsidy CST_ANNC of each vintage in the milestone year of the period (eqbndcst.mod L49-77); the term is compiled in only where uc_ncap.mod's %3 and %6 are written differently (equserco.mod L87) | uc_ncap.mod 39 | layers 1 to 3 on the crafted case demo12_ucann (demo12 with investment taxes and subsidies and three user constraints: INVCOST in each region, INVTAX and INVSUB with COST summed over the regions, INVCOST on both sides), both variants, from the DD files; 24 new rows in each variant (18 EQE_UCRSU, 6 EQE_UCSU), every constraint binding somewhere in GAMS's optimum; objective 24,088,144.66 (CI: demo12_ucann public fixture) |
| 43 | EQL_STGCCL, refused since M1.1: the limit on the number of storage cycles over a storage process's lifetime (STG_MAXCYC), relaxed by the extra on-line capacity VAR_UPS(R,V,T,P,'ANNUAL','UP') at the annualised start-up cost ACT_CSTUP (coef_ext.vda L39; its objective term, eqobjvar.mod L37, and the preparation, init_ext.vda L67, prep_ext.vda L34, eqactups.vda L25, were translated before). %MX% is the capacity macro of L35 without %TMP%, so also for a process in RP_UX | eqactups.vda 121-125 (with 35) | layer 1 at every checkpoint on the crafted case demo12_stgccl (a DAYNITE battery in both regions, REG2 vintaged with a past investment; a lower bound on the annual discharge so the limit binds), both variants, from the DD files, with the PyPI GAMS (17 Nov 2026, cloud); layers 2-3 on James's workstation before merge |
| 44 | The UC_ATTR attribute ONLINE, refused since M1.3 (22), the last refused attribute: in a user constraint of the RS family (by timeslice, UC_TSL; %VDA%%5 = YESS), the CAP term of a process in RP_UPL(R,P,'FX') less its off-line capacity, the %UPSCAPS% of coef_ext.vda L30 (VAR_UPS(R,V,T,P,TS,'N') for each vintage, at the RPS_UPS slices TS at or above the row's slice), times UC_CAP and CAPACT if given | uc_cap.mod 36-43 | layer 1 at every checkpoint on the crafted case demo12_uconl (demo12_disp's dispatchable gas plants: REG1 start-ups at DAYNITE, REG2 vintaged with start-ups at SEASON and CAPACT; a nuclear plant without dispatching data in the same constraint; REG2's bounds bind), both variants, from the DD files, with the PyPI GAMS (17 Nov 2026, cloud); layers 2-3 on James's workstation before merge |
| 45 | The PRC_STGIPS charging terms of EQ_STSBAL at ANNUAL, refused since M1.1: +1/PRC_ACTFLO*VAR_SIN(C) for an input, -VAR_SOUT(C) for an output of each PRC_STGIPS commodity, in the row at S = ANNUAL. No row of v4.9.7 reaches them: RP_STL's levels are TSL+1 (ppmain.mod L1089: SEASON and below; ppm_ext.vda L141 adds 'UP' at the same levels) and RP_STL is declared after the DD files are read (ppmain.mod L23), so no data and no GAMS run gives a row at ANNUAL. Translated as written so the refusal goes | eqstgtss.mod 78-83 | a constructed state only (CI: test_eqstgtss_ips.jl, demo12_ips with RP_STL(REG1,STKOIL1,ANNUAL,N) added): the three terms and their coefficients. No GAMS reference exists or can be made |
| 46 | Nested user constraints, refused since M1.1: in a dynamic constraint (%8 = 1), the variable VAR_UCRT(UCN,R,TT) of each constraint UCN nested in it (UC_GMAP_U, `OPTION UC_GMAP_U<=UC_UCN` of pp_qack.mod L53, refused until now in the coef -> pre-solve step: R from position 3, the UC_Ns from positions 1 and 5, G26) whose right-hand side in TT is 'N', times UC_SIGN(SIDE)*UC_UCN at TT (LHS direction, UC_TMAP 'N') or at LL (RHS direction, the UC_TMAP entries taken by LIM xor UC_ATTR(..,'UCN',..)) | equserco.mod 75-76, 98-99; pp_qack.mod 53 | layer 1 at every checkpoint on the crafted case demo12_ucn (GASCAP, an 'N' constraint on gas capacity, nested in GRW_GASN, LHS direction through UC_T_SUCC, and in GRW_GASR, RHS direction through GROWTH, with UC_UCN interpolated), both variants, from the DD files, with the PyPI GAMS (17 Nov 2026, cloud); layers 2-3 on James's workstation before merge |
| 47 | The VDA betting constraints EQG_UCMAX and EQG_UCSUMAX, refused since M1.1 (James, 17 Nov 2026: the remaining linear features before the gate, smallest first; q6, all work on the workstation): ucbet.vda L11-40 settles UC_GMAX, UC_GMAXR, UC_R_SUM, UC_TS_SUM, UNCD1 and RXX after eqlducs.vda (equ_ext.vda L99) and takes the constraints out of the core UC equations; L46-125 bound the constraint's variable below by each weighted cumulative activity (UC_ACTBET, copied into UC_FLOBET by init_ext.vda L132) or flow (UC_FLOBET) of each region, or of all regions together (the IMPEXP group); `$IF DEFINED UC_FLOBET` read as UC_FLOBET having records, which differs from GAMS only where ucbet.vda has no effect; the refusal of UC_ACTBET data at prep_ext.vda L35 goes | ucbet.vda 11-125 | layers 1 to 3 on the crafted case demo12_ucbet (demo12 with four betting constraints, one per branch of EQG_UCMAX: activity by region with PERDISC and an exchange process, activity over the regions (UC_ATTR ACT N), flows by region with EQG_UCSUMAX and imports, flows over the regions; every bound binds), both variants, from the DD files; 12 EQG_UCMAX rows and 1 EQG_UCSUMAX; objective 24,004,875.70 (CI: demo12_ucbet public fixture) |
| 48 | The IN rows of EQL_SCAP, refused since M1.3 (20b-1): with an operating life NCAP_OLIFE (interpolated at prepret.dsc L28, cleared at L129 for the milestone vintages of a process that is not vintaged), a retiring vintage's cumulative activity, in capacity units, divided by NCAP_OLIFE is at most its capacity left after early retirements. VAR_ACT(R,V,TT,P,S) is referenced for every RTP_CPTYR(R,V,TT,P) and PRC_TS(R,P,S), so a past vintage of a process that is not vintaged gets activity columns no other row has, as in GAMS. %IREAUXBAL% set by the run itself (cal_ire.mod L30, other than by powerflo.vda) stays refused: GAMS pastes the run's own text there, so there is nothing to translate (#149 d1) | prepret.dsc 105-111 | layers 1 to 3 on the crafted case demo12_scapin (demo12 with PRC_RCAP and NCAP_OLIFE on ELCTNGAS01 in both regions and on a 1995 vintage of ELCTECOA00 in REG1), both variants, from the DD files: 12 IN rows and 2 N rows, 8 IN rows binding in GAMS's optimum; objective 23,972,884.01 (CI: demo12_scapin public fixture) |
| 49 | Inter-period storage under OBJ LIN, refused since M1.3 (19): eqstgips.lin, where the storage level is measured at the milestone year and the flows of each year are weighted by TPULSE over PERDINV, with three kinds of row (RTP_EQSTK: 'IN' the charge before the first period, 'N' the balance, '1' a level at the end of the period that is not negative, a VAR_ACT column dated E(T)); and the inter-period terms of EQ_STGAUX as eqstgaux.lin writes them (half a year of flows, the STK factor (1-STG_LOSS)**(-0.5)) | eqstgips.lin 12-66; eqstgaux.lin 25-31 | layers 1 to 3 on the crafted case demo12_ipslin (demo12_ips under OBJ LIN), both variants, from the DD files: 52 EQ_STGIPS rows as run (25 N, 25 '1', 2 IN) and 25 EQ_STGAUX; objective 24,227,978.35 (CI: demo12_ipslin public fixture); the OBJ LIN case demo12_lin, which has no storage, unchanged |
| 50 | Costs on the components of a commodity's balance, COM_CSTBAL, refused since M1.3 (27b): powerflo.vda CSTBAL (coef_ext.vda L80: COM_CSTBAL levelled by pp_lvlfc.mod, OBJ_COMBAL, the production rows RHS_COMPRD and RCS_COMPRD 'FX', and for the grid nodes UNCD7 and the group 'FIN' of the NPG penalty) and OBJBAL (equ_ext.vda L100, mod_ext.vda L42-43: EQ_OBJBAL, the costs weighted by OBJ_LINT into VAR_OBJ(R,'OBJBAL',CUR)), with and without a power-flow grid | powerflo.vda 372-434 | layers 1 to 3 on two crafted cases, both variants, from the DD files: demo12_cstbal (no grid: production, import, export and consumption costs; objective 24,052,229.39) and demo12_pfcst (demo12_pfd with costs on its grid nodes: GEN, NTX, IMP, EXP and NPG; objective 23,945,743.23) (CI: both public fixtures) |
| 51 | Market-based trade, refused since M1.1: the EQ_IRE terms of a marketplace region (ppmain.mod L865-912, translated in M1.3): the imports of the regions its export commodity reaches, added to its own (L23-29, RPC_MARKET 'IMP'), and its export-side rows (L32-38, RPC_EQIRE 'EXP'); and EQ(l)_IREBND on a marketplace's exports, the imports of the partner region (eqirebnd.mod L46-51), with the plain export term limited to processes that are not a marketplace there (L56) | eqire.mod 23-38; eqirebnd.mod 46-51, 56 | layers 1 to 3 on the crafted case demo12_mkt (demo12 with a third region REG3: a gas hub REG1 -> REG3 -> REG2 and a fan-out REG2 -> REG1, REG3; three IRE_BND), both variants, from the DD files: 6 market import rows, 6 export-side rows, 3 EQ(l)_IREBND rows as run; objective 23,960,686.52 (CI: demo12_mkt public fixture) |
| 52 | Storage flexibility, %STSFLX% YES, refused since M1.1: with the bound entries of RP_STL that coef_ext.vda L32 then keeps ('UP' from ppm_ext.vda L141 for a timeslice storage with capacity), EQ_STSBAL's rows for L in BD (the VAR_UDP term) and the $RP_STL(R,P,TSL,'UP') terms (VAR_SIN, VAR_STS, and in the losses), the levelizer EQ_STSLEV, and the VAR_STS terms of EQ(l)_CAPACT and EQL_CAPFLO; VAR_STS is the VDA macro of coef_ext.vda L31, a VAR_UDP of the RP_STL entry's type (`var_sts!`) | eqstgtss.mod 53-93; eqcapact.mod 28; eqcaflac.vda 48; coef_ext.vda 31 | layers 1 to 3 on the crafted case demo12_stsflx (demo12 with a general timeslice storage of electricity STSELC in both regions, REG2 vintaged with a past investment, and $SET STSFLX YES), both variants, from the DD files: 42 EQ_STSBAL rows of type UP, 42 EQ_STSLEV; objective 23,960,741.42 (CI: demo12_stsflx public fixture); demo12_stgccl unchanged |
| 53 | Commodity flows tied to investment and to decommissioning, refused since M1.1/M1.2: NCAP_ICOM (with its lead NCAP_CLED) and NCAP_OCOM spread over the periods into COEF_ICOM and COEF_OCOM (coef_nio.mod L15-33, L37-56, L64-67, L71), their terms in EQ(l)_COMBAL and EQ_PEAK (the second term of cal_cap.mod) and their costs in EQ_OBJVAR (cal_caps.mod L18-21). Still refused, for a second change: the flows over the lifetime (NCAP_COM, NCAP_CLAG, COEF_CIO: coef_shp.mod L39-42, the first term of cal_cap.mod and of cal_caps.mod), the flows of early retirements (RCAP_OCAP), the capacity transfer (FLO_FUNCX CAPFLO = 3, coef_shp.mod L77-94) and capacity flows in user constraints (UC_CAPFLO) | coef_nio.mod 15-71; cal_cap.mod 20-27; cal_caps.mod 18-21; eqcombal.mod 51, 91; eqpeak.mod 72; eqobjvar.mod 97-100 | layers 1 to 3 on the crafted case demo12_capflo (ELCTNGAS01 consuming diesel, with a lead and a flow cost, and electricity when built, and releasing ELCCO2 when decommissioned; a past vintage of ELCTECOA00 releasing ELCCO2), both variants, from the DD files: 15 COEF_ICOM and 18 COEF_OCOM; objective 23,960,613.42 (CI: demo12_capflo public fixture) |
| 54 | Commodity flows over the lifetime of capacity and of early retirements, refused since M1.1/M1.2: NCAP_COM with COEF_CIO (the CAPFLO shapes of FLO_FUNCX and the lags NCAP_CLAG, coef_shp.mod L39-42; NCAP_CLAG from NCAP_CLED, coef_nio.mod L70), the first term of cal_cap.mod in EQ(l)_COMBAL and EQ_PEAK and of cal_caps.mod in EQ_OBJVAR; the flows of early retirements (RCAP_OCAP: coef_nio.mod L35, L58, coef_shp.mod L96 and the VAR_SCAP/VAR_RCAP terms of cal_cap.mod). COEF_RCOM is empty in every run that does not use the capacity transfer: coef_nio.mod L58 reads COEF_CPT before coef_alt.lin L77 fills it, as GAMS orders coefmain.mod. (Corrected 22 Dec 2026: only when %CTST% is set, OBJ ALT, LIN or MOD or OBLONG YES; with %CTST% empty, coef_cpt.mod L18-21 fill COEF_CPT first. #155 d2, Report 6.) Still refused: the capacity transfer (FLO_FUNCX CAPFLO = 3, coef_shp.mod L77-94) and UC_CAPFLO | coef_nio.mod 35, 58, 70; coef_shp.mod 39-42, 96; cal_cap.mod 14-27; cal_caps.mod 22-26 | layers 1 to 3 on the crafted case demo12_capcom (NCAP_COM on ELCTNGAS01 and a past vintage of ELCTECOA00, a SHAPE and an NCAP_CLAG, a flow cost, and RCAP_OCAP with early retirement in REG1), both variants, from the DD files; objective 23,961,596.62 (CI: demo12_capcom public fixture); demo12_capflo unchanged |
| 55 | Residual load curve constraints (VDA, GR_VARGEN), refused since M1.3 (27): resloadc.vda, its preparation (prep_ext.vda L38: GR_RLDC, GR_TP, RLDC, RLDBD, GR_THMIN interpolated), COEF (ppm_ext.vda L12: the generation types GR_RLGT, the thermal-minimum bounds GR_THBND moved to ACT_UPS and FLO_BND, the variations levelled, the curtailment rows RHS_COMBAL/RCS_COMBAL) and EQUA (equ_ext.vda L102: EQ_RL_LOAD, EQ_RL_NDIS, EQ_RL_STCAP, EQ_RL_PKCAP, EQ_RL_THMIN, VAR_RLD at RL-DISP free); the DD reader reads `(SET.R)` in a record key (L16) and lists the dump's labels dimension by dimension (G55 refined); the 'RL_THMIN' spelling of L114 and L144 is logged as D45 | resloadc.vda 8-153 | layers 1 to 3 on the crafted case demo12_rldc (variations of the residual load, wind and solar, RL-THMIN and RL-TP in REG1; the generation types of wind, solar, hydro and the oil plant; thermal minimums of three kinds; a battery), both variants, from the DD files; objective 23,960,706.31 (CI: demo12_rldc public fixture) |
| 56 | Damage costs in their linear form (DAM_COST; %DAMAGE% not set or LP), refused since M1.1: eqdamage.mod from eqmain.mod L262, its preparation (DAM_TQTY interpolated and defaulted from DAM_BQTY, the curtailment of the damaged commodity's balance, DAM_STEP, DAM_ELAST, DAM_TVOC, DAM_SIZE, DAM_COEF, JSUBJ, RTDAM, DAM_NUM, L11-60, L137, L157-161), EQ_DAMAGE, EQ_OBJDAM and the step bounds of VAR_DAM (L141-146); DAM_TVOC, cleared before the pre-solve dump, is computed again for the bounds and for EQ_OBJDAM's VAR_DAM.UP terms. L68 (`IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0)`) was left out here and is translated in M1.5 change 9 (`dam_prep!`). L30 held the record to its own region until change 83 ("Change 83 as built", below). Still refused: %DAMAGE% NLP, and the climate terms (%CLI%) | eqdamage.mod 11-94, 135-161 | layers 1 to 3 on the crafted case demo12_dam (TOTCO2 in both regions: net emissions with stepped elasticities in REG1, production with DAM_ELAST 'N' in REG2), both variants, from the DD files; objective 24,391,292.52 (CI: demo12_dam public fixture) |
| 57 | The PTDF formulation of powerflo.vda (GR_PTDF data), refused since M1.3 (27a): in the main block RP_PRC and DFUNC from GR_PTDF (L43-44), the PTDF of a line's two end nodes made opposite (L59-64; `IF(NOT SAMEAS(C,COM)$F, ...)` binds `$` before NOT, so this runs for lines between regions too), no reactance on lines at PTDF nodes (L70), the reactance nodes (L86), RP_GRID for the PTDF grids (L98-99) and the PTDF branch (L172-177: GR_PTDF cleared at the importing end, below 1E-5 and rounded to 2^-32; the candidate lines GR_CANDID; NCAP_BND UP EPS for lines with past investments); in DECL the candidate lines (L229-247: GR_CAPUP, CAP_BND UP, RTP_VARP, the free virtual flow VAR_IRE(..,'ACT',..,'EXP')); EQ_GR_PTDFLO, EQ_GR_VIRTCAP and EQ_GR_VIRTBND (L262-287). Still refused: the discrete candidate lines (%DSC% and %SOLMIP% YES: GR_DUNIT, GR_DNCAP, VAR_PTDNCAP) | powerflo.vda 43-99, 165-177, 227-287 | layers 1 to 3 on the crafted case demo12_ptdf (demo12_pfd with PTDF on both lines, a candidate line with CAP_BND UP, an existing line with NCAP_PASTI), both variants, from the DD files; objective 23,941,260.27 (CI: demo12_ptdf public fixture) |
| 58 | Capacity-related flows in user constraints (UC_ATTR CAPFLO, so UC_CAPFLO), refused since M1.1: the term of uc_flo.mod L50-59 with cal_caps.mod (the investment and decommissioning flows COEF_ICOM/COEF_OCOM and the lifetime flows NCAP_COM, with COEF_CIO and the early retirements VAR_SCAP), and its attribute factors (GROWTH in dynamic rows, PERIOD, NEWFLO, COST/DELIV/TAX/SUB) | uc_flo.mod 50-59, cal_caps.mod 16-28 | layers 1 to 3 on the crafted case demo12_uccf (demo12_capflo and demo12_capcom with user constraints on the new gas plant's capacity-related ELCCO2 and diesel, with PERIOD and COST), both variants, from the DD files; objective 24,020,747.77 (CI: demo12_uccf public fixture) |
| 59 | The capacity transfer of decommissioning flows, refused since M1.2: for NCAP_OCOM on a commodity with FLO_FUNCX(R,'0',P,'CAPFLO',C) = 3 (RPC_CONLY), the flows follow the decline of the capacity by its shape NCAP_CPX: PASTSUM and RVPRL, FIL2 and the remaining levelized capacity COEF_CAP per region and currency, then COEF_OCOM overridden and COEF_RCOM for early retirements (coef_shp.mod L77-94) | coef_shp.mod 77-94 | layers 1 to 3 on the crafted case demo12_ctrn (demo12_capcom with capacity shape 3 on every vintage of ELCTNGAS01 and the transfer on its ELCCO2 in both regions; early retirement in REG1), both variants, from the DD files: 30 COEF_OCOM and 9 COEF_RCOM; objective 23,969,134.31 (CI: demo12_ctrn public fixture) |
| 61 | The gas grids of powerflo.vda (gasgrids.vda, GG_KGF data), refused since M1.3 (27a), in the LP formulation: PREP (the GG_* parameters interpolated, powerflo.vda L199-203), the main block (gas-grid nodes and pipelines, the Weymouth and linepack constants synchronised, pressure bounds, compression factors, the stepped Weymouth linearization generated from the pressure bounds GG_PPM/GG_PPW, IRE_FLOSUM at the importing end, big-M GG_MM: L28-95), DECL (the variables, EQ_IRE deleted at the far end of pipelines with linepack, the bounds: L98-127) and the rows of one-way pipelines EQ_GG_MFLO, EQ_GG_GAMA, EQ_GG_MBND, EQ_GG_HLIP, EQ_GG_HLEV, EQ_GG_PRIO, EQ_GG_WEYMST (L141-205). pp_prelv.vda's Z is now left as powerflo.vda sets it (L114 after L15-18). The DD reader takes a variable type from a $IF line before the dollar lines that follow (gasgrids.vda L106-108). Still refused: pressure points as data (GG_PP) and %SOLMIP% YES (a MIP), and two-way pipelines (EQ_GG_PDIF1, EQ_GG_PDIF2, EQ_GG_STEP, the FX rows of EQ_GG_MBND), for a case of their own | gasgrids.vda 8-205; powerflo.vda 183, 215-219, 249, 360 | layers 1 to 3 on the crafted case demo12_gg (a one-way gas pipeline from REG1 to REG2 with Weymouth, linepack and compressor data), both variants, from the DD files; objective 23,960,685.74 (CI: demo12_gg public fixture); demo12_pf, pfa, pfd, pfx and ptdf unchanged |
| 90 | Two faults of change 61 in the gas grids, built with M1.7 change 3: a grid node without GG_DENS takes the density of the first node of its grid that has one (L35, read before as changing nothing), and explicit zeros (EPS) in the GG_* data stay where GAMS keeps them. With them, the compile-time count of GG_KGF (L8): the block runs also when GG_KGF is emptied later | gasgrids.vda 8, 35, 46-94 | gasgrids.vda itself run by GAMS on random grids (test/unit/test_gasgrids_mip.jl); demo12_gg and demo12_gg2 unchanged ("Change 90 as built") |
| 62 | Two-way gas pipelines (GG_LINK both ways), refused with change 61: the rows EQ_GG_PDIF1, EQ_GG_PDIF2, EQ_GG_STEP, the FX rows of EQ_GG_MBND (with the flow-direction variable VAR_GG_Y, continuous in the LP formulation) and the second term of VAR_GG_WSLAC | gasgrids.vda 141-205 | layers 1 to 3 on the crafted case demo12_gg2 (demo12_gg's pipeline made two-way), both variants, from the DD files; objective 23,960,157.73 (CI: demo12_gg2 public fixture); demo12_gg unchanged |
| 63 | Dynamic timeslice trees (%DYNTS% YES with TS_OFF data: %RTS% is S+NORTS(R,T,S)), refused since M1.3 (8b): dynslite.vda PRELEV with its CLEAR block (pp_prelv.vda L125: the season storage leads RS_STG and RS_STGAV, the QA check, the data of timeslices turned off removed), REDUCE (pp_reduce.red L188), POSTLEV (ppm_ext.vda L169; its re-interpolation of vintaged ANNUAL-level data refused) and BOUNDS (bndmain.mod L87: RTC_NET, RTC_PRD, UC_RHSMAP, the variables of timeslices turned off fixed at 0, and HOLDFIXED: every fixed variable held as a constant, EPS bounds not counted as fixed); ppmain.mod L742; the RTS(S) rows of EQ_PEAK, EQ_PTRANS and EQE_ACTEFF. The bound table records EPS bounds. Still refused with timeslices turned off: the other RTS(S) families (storage, dispatching, ASHAR, CAFLAC, unit commitment by start-up type, residual load, power-flow grids) | dynslite.vda 8-121; pp_prelv.vda 125; pp_reduce.red 188; ppm_ext.vda 169; bndmain.mod 87; ppmain.mod 742 | layers 1 to 3 on the crafted case demo12_tsoff (an alternative timeslice tree in REG1: one season A up to 2015, S and W from 2020), both variants, from the DD files; objective 23,960,685.74 (CI: demo12_tsoff public fixture) |
| 64 | Two fixes found by the nightly on a local model (layer 1 at presolve, unchanged since 15 Nov 2026), reproduced on open data: prepret.dsc L49 `PRC_RCAP(PRC_RCAP(RP)) = PRC_CAP(RP)` leaves a record outside RP (TIMES.jl dropped it); eqobjinv.mod L219-229, the interest during construction, takes the `IF(Z, ...)` branch for an EPS COEF_ILED too (an EPS lead time is half a year's interest; TIMES.jl gave OBJ_DIVI 1, so OBJ_DIVI and OBJSCC and the investment and salvage costs of such vintages were off) | prepret.dsc 49; eqobjinv.mod 219-229 | layers 1 to 3 on the crafted case demo12_iled (an EPS NCAP_ILED and PRC_RCAP on ELCTNGAS01 in REG1, PRC_RCAP on a process of no region in REG2), both variants, from the DD files; without the fixes the case fails like the local model; objective 23,961,179.22 (CI: demo12_iled public fixture) |
| 65 | Total demand fractions given as data (GR_DEMFR), refused since M1.3 (27a): L40 projects GR_DEMFR on (R,C) into GR_GID (an EPS record counts); L107 levels it to the commodity timeslices of its node with pp_lvlfc.mod (%7 = T, %8 = RTC; an ANNUAL value alone is copied down, otherwise a target without a value of its own is aggregated or inherited; no record off the targets is removed) and leaves UNCD7 and TS_ARRAY; L131 gives every grid node its commodity timeslices, EPS where it had none, so a region with one node gets EQ_GR_DEMALL rows too. With no sectoral fractions (no GR_ENDFR) the grid takes the total demand path GR_ENDC(R,NRG_GRID,'NRG') (L140) with nonzero fractions, which no case reached before. pp_prelv.vda now stores its own UNCD7 and TS_ARRAY before L114, so that powerflo.vda's are the ones left (found by the gate: UNCD7 at prelv). New crafted case demo12_pfdf (19 Nov 2026) | powerflo.vda 40-41, 107, 131; pp_prelv.vda 114 | layers 1 to 3 on demo12_pfdf, both variants, from the DD files: 72 EQ_GR_DEMALL rows, 24 of them in REG2; objective 23,960,685.74 (CI: demo12_pfdf public fixture); the five earlier power-flow cases unchanged |
| 66 | Shaped availability factors, refused since M1.2: NCAP_AFX and NCAP_AFSX (the SHAPE row by age) and NCAP_AFM and NCAP_AFSM (the MULTI row by year). coef_cpt.mod L42 marks the processes with an NCAP_AFM in NCAP_AFX(R,'0',P) (LL--ORD(LL) lands on the last ALLYEAR element, G31); L43-47 TRACKP and NCAP_AFBX; L55-58 NCAP_AFSM from NCAP_AFM, the EPS NCAP_AFSX that adds RTPS_BD, NCAP_AFSX from NCAP_AFX; pp_shapr.mod L19-40 (`pp_shapr!`): the vintages with a shape index >= 1.5, PASTSUM, the index dropped for a vintage within its own period (L27), RTP_SHAPI, and COEF_AF as the SHAPE row averaged over the years each vintage operates in each period, times MULTI. NCAP_AFSM cannot be given as data (setglobs.gms declares it after the data), so the case gives NCAP_AFM. New crafted case demo12_afshp (19 Nov 2026) | coef_cpt.mod 42-62; pp_shapr.mod 15-46 | layers 1 to 3 on demo12_afshp, both variants, from the DD files: COEF_AF of four plants shaped (e.g. ELCTNGAS01 v2020 in 2050 at SD 0.828 against 0.92 unshaped); objective 23,962,468.09 (CI: demo12_afshp public fixture); demo12 and demo12_iled unchanged |
| 67 | Dynamic timeslices, the RTS(S) rows of the other families, refused since M1.3 (63): with %DYNTS% YES and TS_OFF, `RTS(S)` is the macro `S+NORTS(R,T,S)` (timslice.mod L31-39), a lead of -INF at a timeslice turned off in period T, so the row is not generated there. The filter (`rts_off`) now skips those rows in EQ_STGAUX, EQ_STGTSS, EQ_STSBAL, EQ_STSLEV, EQ_ACTRAMP, EQ(l)_ACTUPS, EQL_ACTUPC, EQ_ACTPL, EQ_SLSIFT, EQ(l)_ASHAR, EQL_CAPFLO, the seven eq_sd*/eq_sud* rows, EQ_RL_*, EQ_GR_POWFLO, EQ_GR_PTDFLO, EQ_GR_VIRTCAP, EQ_GR_GENALL, EQ_GR_DEMALL, EQ_GR_XBND and the ten EQ_GG_* rows. A fix found on the way: prepret.dsc L75 (`MIN(VAR_RCAP.UP,VAR_SCAP.UP)`) keeps an EPS bound EPS, which HOLDFIXED (dynslite.vda L111) needs to hold the column. D46: timslice.mod L121 divides by zero when the regions have different trees and there is ramping or start-up data (GAMS and TIMES.jl both stop). Not in this change: the re-interpolation of dynslite.vda L94-102. Twelve crafted cases demo12_tsoff_* (19 Nov 2026), each demo12_tsoff with one earlier case, and tsoff2.dd (REG2 on the same tree) | timslice.mod 31-39; eqstgaux.mod 14; eqstgtss.mod 13, 53, 88; eqactups.vda 50-131; eqashar.vda 38; eqcaflac.vda 40; eqlducs.vda 67-118; resloadc.vda 72-142; powerflo.vda 254-343; gasgrids.vda 154-200; prepret.dsc 75 | layers 1 to 3 on eleven cases and layers 1 and 2 on demo12_tsoff_stgccl (infeasible in GAMS), both variants, from the DD files; every family's rows at the timeslices turned off absent on both sides (CI: demo12_tsoff_disp, demo12_tsoff_ptdf, demo12_tsoff_gg2 public fixtures); demo12_tsoff and the early-retirement cases unchanged |
| 68 | Dynamic timeslices, the re-interpolation of dynslite.vda POSTLEV, refused since M1.3 (63): for the vintaged processes at the ANNUAL level (RVP), each row of FLO_FUNC, then (for those with RPS_S1 at ANNUAL) ACT_EFF, ACT_FLO and FLO_SUM with ANNUAL data at a vintage gets option 3 at year '0' (`LL--ORD(LL)`, the last ALLYEAR element), and fillparm.gms re-interpolates and extrapolates it over the vintages through a write cache, with DATAYEAR set to '0' alone so that only those rows are taken; RESET 0 then removes the options. `fillparm!` with `cache=true`. New crafted case demo12_tsoff_rint (19 Nov 2026) | dynslite.vda 88-104; fillparm.gms 20-56 | layers 1 to 3 on demo12_tsoff_rint, both variants, from the DD files (CSHNGAS1's ANNUAL ACT_EFF: the 2005 record goes, the vintages keep 0.938 to 0.97) (CI: demo12_tsoff_rint public and run fixtures, test_m13_chain.jl and test_ddsource.jl); demo12_tsoff unchanged |
| 69 | Elastic demand, the linear form (%TIMESED% YES), refused since M1.1: the base prices of an earlier run (readbprice.mod; read from TIMES.jl's own Arrow folder in place of the GDX file, q1 of 19 Nov 2026: `$GDXIN`/`$LOAD` in the compile step, L22-36 in `readbprice!`), TIMES-Micro's linear preprocessing (pp_micro.mod PRE: the demand aggregates, MI_DMAS, RD_AGG, DDF_PREF, DDF_QREF, RD_SHAR, MI_ESUB), the shaped elasticities (coef_obj.mod L184-189: SHEDJ, SHAPED), the QA checks (pp_qack.mod L95-110, L127), bnd_elas.mod (its data statements and the step bounds), the rows EQ_OBJELS and EQL_COMCES, the elastic terms of EQ(l)_COMBAL (L67, L101) and EQ_PEAK (L85) and of EQ_OBJ (L89); after a base run (%TIMESED% neither 0 nor YES) `run_model` writes the base prices (wrtbprice.mod, `write_bprice`). Harness 0.3.6: `work_files`. New crafted cases demo12_edbase, demo12_ed and demo12_edagg (19 Nov 2026) | readbprice.mod 1-48; wrtbprice.mod 1-35; pp_micro.mod 9-40; coef_obj.mod 180-189; bnd_elas.mod 10-35; eqobjels.mod 12-49; eqcombal.mod 67, 101; eqpeak.mod 85; eqobj.mod 49, 89; pp_qack.mod 95-110, 127 | layers 1 to 3 on demo12_ed and demo12_edagg, both variants, from the DD files (objectives 25,331,722.63 and 25,333,565.50); demo12_edbase (the base run, demo12's model) the same; the base prices TIMES.jl writes from GAMS/CPLEX's own marginals equal GAMS's `com_bprice.gdx` (120 of 120, difference 0, both variants) (CI: demo12_ed and demo12_edagg public and run fixtures, test_m13_chain.jl and test_ddsource.jl) |
| 70 | The stochastic extension, change 70 of its plan (approved by James, 20 Nov 2026, #178): the DD reader reads the stochastic declarations and data. initmty.mod L435-437 includes initmty.stc for %STAGES%, %SPINES% or %SENSIS% YES (`$IFI`); `src/dd/compile.jl` no longer refuses it. Under SENSIS, maindrv.mod L34 sets STAGES to `Yes` in scope, which hides initmty.stc's global `YES` (G62), so solve.stc L7 compiles the report writer: the compile reads rptlite.rpt and solsysd.v3, with GAMS's `$GOTO`/`$LABEL`/`$EOLCOM` rules (G63) and the Latin-1 label of rptlite.rpt L53 as `\xa4`, as the dumps hold it. A SPINES or SENSIS run is refused at init_ext (maindrv.mod L33-36), as STAGES is, until changes 71-76. Eight crafted cases with GAMS 54.6.1 references (CPLEX and HiGHS, both variants): demo12_stc, demo12_stc3, demo12_stcmx, demo12_stclam, demo12_stcext, demo12_spines, demo12_sensis and demo12_tradeoff. Harness 0.3.7: `$ONIMPLICITASSIGN` in the pre-solve run of a SENSIS run, without which GAMS stops on error 141 before the checkpoints | Layer 1 at the input dump: all eight cases, both variants, every symbol, record, value and label order (`test/unit/test_ddsource.jl`, CI, input and run fixtures) |

## Parity (per change)

Layer 1 at 1e-9 at the change's checkpoint, starting from GAMS's state at
the previous checkpoint, on the core tier (TIMES_Demo demo12, TIMES-NZ
steady, OTCGEN, OTNYC, OTUS9r reference), reduce_off and as_run, and TIM-bau
on James's machine (results stay there). A change is compared on the
symbols it settles that nothing later in its segment changes (the M1.2 rule
for later files); scratch symbols (CNT, F, FIL, FIL2, MY_*, YK1, Z, ...) only
where the GAMS code reads them again. Branches no suite model reaches are
checked against GAMS itself on crafted demo12 states (scripts/gams_replay.jl).
Between them the core models reach the unusual branches: OTNYC the FLO_SHARE
auto-relaxation (pp_qafs.mod L66-89), OTUS9r the dynamic user constraints
(equcrtp.vda), TIMES-NZ the flow marks (eqflomrk.mod), OTCGEN and OTNYC the
plain objective (OBJ AUTO without OBLONG).

The checkpoint dumps of the public models can be made in the cloud workspace
with the PyPI GAMS (no solve: `make_reference.py --only presolve`); James's
workstation stays the reference of record (`run_references.ps1 -Checkpoints`).

## Gate

Scope (James, 14 and 17 Nov 2026): the gate is passed once every remaining
refused linear feature is translated and tested, with the stochastic extension
and damage costs. The mixed-integer and nonlinear features (the DSC lumpy
investments and block retirements, the discrete unit commitment, ETL,
TIMES-Micro) and MACRO (checked with IPOPT) come after it, refused with a
message until then (docs/decisions.md, 17 Nov 2026).

James, 18 Nov 2026 (q1 and q2 of the gate audit below): also in the gate are shaped availability (NCAP_AFM, NCAP_AFX, NCAP_AFSM, NCAP_AFSX; coef_cpt.mod L42-58, pp_shapr.mod L19-40); the rest of dynamic timeslices (the re-interpolation of dynslite.vda L94-102, and the RTS(S) rows of the storage, dispatching, EQ(l)_ASHAR, EQL_CAPFLO, unit commitment, residual load curve and power-flow families); GR_DEMFR as input data (powerflo.vda L107, L131). %IREAUXBAL% set by the run without %POWERFLO% (cal_ire.mod L30), in the gate from q1, left it on 19 Nov 2026 (James: "yes, leave IREAUXBAL refused"; no GAMS code to translate, #149 d1): it stays refused with its message. Moved to M1.5 as run options, refused with their message until then: %OBJANN% YES (eqobjann.tm), %VALIDATE% YES, %VINTOPT% 1 (fillvint.gms; translated, M1.5 change 12), %WAVER% YES (fillwave.gms; translated, M1.5 change 13), %INTEXT_ONLY% YES and %PREP_ANS% YES; and user constraints with VAR_UC not YES (eqmain.mod L204-207, L229-232; equcwrap.mod L13), and the VDA trade bounds and prices from an earlier run (bnd_ire.vda, equ_ext.vda L67; GDX_IREBND and GDX_IPRIC, init_ext.vda L137-151).

James, 22 Nov 2026 (the chat, after the M1.3 audit of that day: "option 2, move stochastics out of the gate, but do not start tests with v4.9.8 until Monday's nightly's not todays"): the stochastic extension leaves the gate. Change 70 (its DD reader, #185) is merged; changes 71-76 come after the gate, as MACRO and the mixed-integer features do, and STAGES, SPINES and SENSIS runs stay refused at init_ext with their message until then. The move of the baseline to TIMES v4.9.8 (CLAUDE.md, "Baseline") follows the gate, and no v4.9.8 test runs before the nightly of Monday 23 Nov 2026: the nightly of Sunday 22 Nov runs on v4.9.7, on the merged stack, as the gate's last evidence.

James, 22 Nov 2026 (#192 d1 and d2): damage costs as elastic supply curves carried from a base run (DAM_ELAST with an 'N' record: wrtbprice.mod L21-25, readbprice.mod L24-25 and L37-45) leave the gate too, "listed for completion before phase 1 close"; they stay refused with their message until then. Changes 71-76 of the stochastic extension resume after the move to v4.9.8; change 73 (the SOW tags) finishes and merges first.

### After the gate, before Phase 1 closes

Each stays refused with its message until its change merges, and each is translated and checked as the gate's features were (layers 1 to 3, a crafted case where no suite model reaches it). Phase 1 does not close (M1.7) until every item here is done or James moves it.

| Item | Decided | Note |
| --- | --- | --- |
| Damage costs from a base run (DAM_ELAST 'N': DAM_COEF and DAM_TVOC written by wrtbprice.mod L21-25, read by readbprice.mod L24-25 and L37-45) | James, 22 Nov 2026 (#192 d1) | change 69b: translated 18 Dec 2026 ("Change 69b as built"), carried in the base-price Arrow folder; crafted cases demo12_dambase and demo12_damed; done when demo12_damed passes layers 1 to 3 against its GAMS reference |
| The stochastic extension (%STAGES%, SPINES, SENSIS): changes 71-76 | James, 22 Nov 2026 (the chat; #192 d2) | after the move to v4.9.8; change 73 first ("Plan: the stochastic extension") |

James, 26 Nov 2026 ("ok, move them"; docs/decisions.md): the mixed-integer and nonlinear features (DSC lumpy investments and block retirements, the discrete unit commitment, ETL, TIMES-Micro (RD_NLP, MICRO), %DAMAGE% NLP, gas-grid pressure points and %SOLMIP%, the PTDF candidate lines; on this list since 17 Nov 2026, q5) and MACRO with MSA (17 Nov 2026; to be checked with IPOPT on both sides) left this list for after M1.7. They stay refused with their message.

The ECB, CLI, ABS, MCA and IER extensions come after M1.7 (15 Nov 2026), and the M1.5 and M1.6 items stay in their milestones; neither is on this list.

- Input dump to `ppm/` at 1e-9 on every core model, reduce_off and as_run
  (TIM-bau locally).
- In CI on demo12: input, preprocessing, coefficients and the model, with the
  matrix (layer 2) and the objective (layer 3), REDUCE off and on.
- Preprocessing timed against GAMS (docs/timings.md).
- The QA log and the ERRLEV abort as GAMS (change 25b): QA_CHECK.LOG and
  PUTOUT, PUTGRP, ERRLEV compared at each checkpoint.
- TIM-bau runs on James's machine only; its results stay there (James,
  6 Nov 2026).
- JRC-EU-TIMES-cli_ll (milestone tier), once changes 26-27b merge: the
  chain from the input dump to ppm, reduce_off and as_run, on James's
  machine; only the verdicts are published (`redistribute = "summary"`).
  Agreed by James, 7 Nov 2026.

### Gate checks, 5 Nov 2026 (changes 0-18b and 17b in review)

- The chain from the input dump (`scripts/m13_gate.jl`: TIMES.jl's own
  state carried across the checkpoints; at each, every set and parameter of
  the segment's start dump, less PUTOUT, PUTGRP and ERRLEV): PASS at init,
  prep, prelv and ppm on the five core models, reduce_off and as_run
  (821 symbols, 822 on OTUS9r; at ppm 66,471 GAMS records on demo12 to
  19,186,490 on OTUS9r as_run). TIM-bau: to run on James's machine (local
  log, nothing committed).
- CI on demo12 (`test/unit/test_m13_chain.jl`): the chain from the input
  dump to ppm, then the whole coefficient stage against the coef dump; the
  model from the pre-solve dump with the matrix (layer 2) and the objective
  (layer 3), REDUCE off (`demo12_off`) and on (`demo12_red`, change 17b).
  The step between the coef and pre-solve dumps (eqmain.mod's preparation,
  pp_qack.mod) is not part of M1.3, so the model is generated from the
  pre-solve dump, as in M1.1.
- Preprocessing timed against GAMS (`scripts/m13_timing.jl`,
  docs/timings.md; the ratios, to CPLEX runs, in `esma-ie/timesjl-unpublished`).

### Gate close-out, 14 Nov 2026 (changes 0-29)

Each criterion of the gate with its evidence. Every reference was made with
GAMS 54.6.1; the runs are on James's workstation, within the run limits.
The gate is passed when James says so (a rule-level decision, #109).

| Criterion | Evidence | Result |
| --- | --- | --- |
| Input dump to `ppm/` at 1e-9, five core models, reduce_off and as_run | `scripts/m13_gate.jl` with the code of this PR (changes 0-29, M1.4 change 7), 14 Nov: TIMES.jl's own state carried from the input dump; every set and parameter at init, prep, prelv and ppm. 823 symbols (824 on OTUS9r). GAMS records at ppm, reduce_off / as_run: demo12 66,473 / 66,967; TIMES-NZ-steady 3,148,294 / 3,162,804; OTCGEN 11,652,425 / 11,665,748; OTNYC 4,734,976 / 4,749,691; OTUS9r 19,118,669 / 19,186,492. The same chain passed in the batch of 12 Nov (`928ed68`). | PASS, 10 of 10 |
| The same chain beyond the gate: coef, presolve | Same run: every set and parameter at coef (949 to 953 symbols) and presolve. | PASS, 10 of 10 |
| TIM-bau | Checked locally (results stay on James's machine). | local |
| CI on demo12: input, preprocessing, coefficients and the model, layers 2 and 3, REDUCE off and on | `test/unit/test_m13_chain.jl` (input dump to ppm, coef, presolve, then the model against GAMS's matrix and objective, `demo12_off`); `demo12_red` for REDUCE YES; the crafted demo12 cases as fixtures. GitHub CI: Julia 1, Julia lts and the reference harness. | PASS |
| Preprocessing timed against GAMS | docs/timings.md, 13 Nov 2026 (the ratios, to CPLEX runs, in `esma-ie/timesjl-unpublished`; #184 d6). James, 14 Nov 2026: close enough to pass the gate. | timed; accepted |
| QA log and ERRLEV abort as GAMS (change 25b) | Changes 25b-1 to 25b-3 (#75-#77). In the chain, QA_CHECK.LOG, PUTOUT, PUTGRP and ERRLEV are compared at every checkpoint, and the log text at ppm and at presolve; crafted cases with warnings and a FATAL abort are in CI. | PASS, 10 of 10 |
| JRC-EU-TIMES-cli_ll: input dump to ppm, both variants (verdicts only) | Batches of 12 Nov and 14 Nov (`c04c8ab`): init, prep, prelv, ppm and the QA log at ppm; 850 symbols; chain in 933 s (reduce_off) and 833 s (as_run). | PASS, 2 of 2 |
| OTUS9r layer 3, one way (CLAUDE.md, #61) | Parity report of 12 Nov: the CPLEX optimum of the GAMS run cross-evaluated in TIMES.jl's model. OTUS9r-reference reduce_off: objective 192,206,392,884.7 on both sides, relative difference 0; the largest row violation, 2.5e-4 at EQ_OBJVAR(R5,USD05), is the same in GAMS's own matrix. | PASS |

Not part of the gate, for the record:

- From DD files (M1.4) the same chain passes to the model on OTUS9r,
  OTCGEN, OTNYC and TIMES-NZ-steady in the batch of 14 Nov (`c04c8ab`),
  with layer 2 against GAMS's matrix in both variants (OTUS9r-reference
  reduce_off: 2,174,010 rows, 2,776,359 columns, 9,925,588 nonzeros) and
  HiGHS against CPLEX in both variants on OTCGEN and OTNYC (relative
  difference under 2e-15) and on TIMES-NZ-steady (3.8e-11 and 2.0e-10).
- Features TIMES.jl still refuses stop a run with the GAMS file and lines
  that are missing (docs/gams-julia-map.md, "Untranslated paths that stop
  generation"). No core model reaches one. They are translated one PR
  each, with a crafted demo12 case, after the gate.

### Gate audit, 18 Nov 2026 (main 7fcdd05, #147 to #168 merged)

Every refusal left in `src/` was listed (`UnportedError`, the `*_unported` lists, `untranslated_families`) and sorted by the scope above. No suite model reaches any of them: the open models run from their DD files to the solve. The criteria of the close-out of 14 Nov 2026 still pass in the nightly of 17 Nov 2026 (14 of 14 gate runs, 281 of 281 parity checks, 490 of 490 probe steps); the JRC-EU-TIMES presolve failure of that pass is fixed by change 64 (#165). The nightly pass on 7fcdd05 checks the merged stack.

| Refused feature | Where it goes |
| --- | --- |
| Elastic demand, linear form (%TIMESED%: readbprice.mod, ppmain.mod L747-755, pp_micro.mod PRE, bnd_elas.mod, eqobjels.mod) | translated: change 69 (19 Nov 2026); the base prices from TIMES.jl's own Arrow folder (q1, 19 Nov 2026) |
| The stochastic extension (%STAGES%, SPINES, SENSIS) | after the gate (James, 22 Nov 2026); plan below ("Plan: the stochastic extension"), approved by James on 20 Nov 2026 (#178 d1): changes 70 to 76; change 70 (the DD reader) merged (#185), changes 71-76 after the gate |
| Shaped availability (NCAP_AFM, NCAP_AFX, NCAP_AFSM, NCAP_AFSX; coef_cpt.mod L42-58, pp_shapr.mod L19-40) | translated: change 66 (19 Nov 2026) |
| Dynamic timeslices: the re-interpolation (dynslite.vda L94-102) and the RTS(S) rows of the other families | translated: the RTS(S) rows in change 67, the re-interpolation in change 68 (19 Nov 2026) |
| GR_DEMFR as input data (powerflo.vda L107, L131) | translated: change 65 (19 Nov 2026) |
| %IREAUXBAL% set by the run without %POWERFLO% (cal_ire.mod L30) | stays refused: no GAMS code to translate (#149 d1); out of the gate (James, 19 Nov 2026) |
| %OBJANN%, %VALIDATE%, %VINTOPT% 1, %WAVER%, %INTEXT_ONLY%, %PREP_ANS% | M1.5 (q1); %VINTOPT% 1 translated in M1.5 change 12, %WAVER% in change 13 |
| VAR_UC not YES; bnd_ire.vda with GDX_IREBND and GDX_IPRIC | M1.5 (q2) |
| Restart points (SPOINT, LPOINT, RPOINT, FIXBOH), REG_FIXT | M1.5 |
| Damage costs from a base run (DAM_ELAST 'N'; wrtbprice.mod L21-25, readbprice.mod L24-25 and L37-45), refused since change 69 and not listed on 18 Nov 2026 | after the gate, before Phase 1 closes (James, 22 Nov 2026, #192 d1) |
| DSC lumpy investments and block retirements, the discrete unit commitment, ETL, TIMES-Micro (RD_NLP, MICRO), %DAMAGE% NLP, gas-grid pressure points and %SOLMIP%, the PTDF candidate lines | after the gate, Phase 1 (17 Nov 2026) |
| MACRO (with MSA) | after the gate, checked with IPOPT (17 Nov 2026) |
| The ECB, CLI, ABS, MCA and IER extensions | after M1.7 (15 Nov 2026); in Phase 1 since 15 Dec 2026 but for MCA (plan-q11); ABS and CLI translated (M1.7 changes 7 and 8) |

The M1.4 gate's own criteria still pass; it waits for this gate (CLAUDE.md), and elastic demand adds `$GDXIN`/`$LOAD` of a GDX file to the reader before it closes.

### Gate audit, 22 Nov 2026 (main db5d3d7, #169 to #191 merged, #183 closed; evidence updated 23 Nov 2026)

With the stochastic extension out of the gate (James, 22 Nov 2026, above), every item of the gate is translated. Each criterion with its evidence; the gate is passed when James says so (a rule-level decision, #109; the M1.4 gate is #117).

| Criterion | Evidence | Result |
| --- | --- | --- |
| Every refused linear feature in the gate translated and tested | Every refusal left in `src/` (`UnportedError`, the `*_unported` lists, `untranslated_families`) listed again on db5d3d7, and every refusal added to `src/` since the audit of 18 Nov 2026 (`git diff 7fcdd05`: TIMES-Micro's nonlinear form, VALIDATE, SOL_ACFR under ANNCOST LEV, DAM_ELAST), and sorted by the scope above: all are after the gate, in M1.5 or M1.6, or stay refused by decision, except one, which the audit of 18 Nov 2026 did not list because change 69 added it: damage costs as elastic supply curves carried from a base run (DAM_ELAST with an 'N' record: wrtbprice.mod L21-25 writes DAM_COEF and DAM_TVOC, readbprice.mod L24-25 and L37-45 read them back). Refused with its message (TIMES.jl's messages and comments cited readbprice.mod, wrtbprice.mod and pp_micro.mod a few lines early; corrected by #193); no suite model or crafted case reaches it. Linear, so in the gate as it stood; James moved it out on 22 Nov 2026 (#192 d1), listed for completion before Phase 1 closes ("After the gate, before Phase 1 closes"). | PASS (the one item moved out) |
| Input dump to `ppm/` and on to presolve at 1e-9, every core model, reduce_off and as_run | Workstation batch, the pass started 23 Nov 2026 00:54 on `db5d3d7`, the merged stack (src/ and test/ are the same on `4091d41`, main of 23 Nov; only `scripts/run_timing.jl`, a dashboard script, differs) (`scripts/m13_gate.jl`): demo12, TIMES-NZ steady and shift, OTCGEN, OTNYC, OTUS9r reference and tax1_wo_mou, both variants; every set and parameter at init, prep, prelv, ppm, coef and presolve, and the QA log at ppm and presolve. The pass of 21-22 Nov on `b112c93` and the pass of 22 Nov on `1a729a0` gave the same. | PASS, 14 of 14 |
| The same from the DD files (M1.4), with the model against GAMS's matrix | Same pass (`scripts/m14_probe.jl`): the chain from the DD files to presolve, then layer 2 against GAMS's CONVERT matrix, the same 14 runs (OTUS9r tax1_wo_mou reduce_off: 2,528,996 rows, 3,233,253 columns, 11,599,301 nonzeros). | PASS, 14 of 14 |
| Parity report (dashboard) | Same pass: layers 1 to 3 on the public suite, 281 checks. | PASS, 281 of 281 |
| TIM-bau | Checked locally (results stay on James's machine). | local |
| JRC-EU-TIMES (verdicts only) | Same pass: cli_ll and cli_mm (the second scenario rotated by day until 30 Nov 2026, when the other eight scenarios left the suite, #214; cli_mh in the pass of 21-22 Nov), the chain to presolve, both variants. | PASS, 4 of 4 |
| CI on demo12: input, preprocessing, coefficients and the model, layers 2 and 3, REDUCE off and on, and every crafted case | GitHub CI on main: `db5d3d7` and `4091d41` passed. | PASS |
| The merged stack | The pass above runs on `db5d3d7`, after #179 (elastic demand, change 69), #181 (HiGHS threads), #182 (the solver option file) and #185 (the stochastic DD reader, with GAMS's `$GOTO`/`$LABEL`/`$EOLCOM` rules, G63). On v4.9.7. | PASS |
| Preprocessing timed against GAMS | Timed on 13 Nov 2026 and accepted (James, 14 Nov 2026). The rerun on the merged stack (q2 of 21 Nov 2026; #192 d3) follows the gate: James, 25 Nov 2026, "#109 yes, #117 yes, rerun timings after". `scripts/m13_timing.jl` compares with the GAMS profile of each model's CPLEX reference solve, so its figures and the ratios to them stay off the public repository (#195 d2) and go to the local board. | PASS (13 Nov); rerun after the gate |
| OTUS9r layer 3, one way (CLAUDE.md, #61) | Cross-evaluated on 12 Nov 2026 (relative difference 0). Not rerun since; the model has matched GAMS's matrix at layer 2 in every nightly since, so the same optimum evaluates the same. | PASS (12 Nov) |

The step probe (`scripts/m13_probe.jl`), not a gate criterion, passes 490 of 490 steps on the public suite in the same pass.

The M1.4 gate (#117): its criteria of 14 Nov 2026 pass in the same pass (the chain from DD files above; every DD file of the public suite compiles as GAMS's input dump), and the two additions since are merged: `$GDXIN`/`$LOAD` of readbprice.mod (change 69, #179) and the stochastic declarations (change 70, #185).

**The M1.3 and M1.4 gates are passed (James, 25 Nov 2026: "#109 yes, #117 yes, rerun timings after").** Main at the decision: `3d5a4ae` (#192 merged; src/ and test/ as on `db5d3d7`, the pass above). Next, in order: the move of the baseline to TIMES v4.9.8 (`7064680`; CLAUDE.md, Baseline): the source re-pinned, its diff translated one GAMS file or family per pull request, every GAMS reference rerun with it; the timing rerun on the local board; then the list below, before Phase 1 closes.

## Findings so far

- (27b) powerflo.vda DECL and POWFLO for phase-angle grids (9 Nov 2026).
  DECL (mod_vars.mod L95) runs in the coef -> pre-solve step after
  prepret.dsc DECL: VAR_GRIDIO, VAR_XCAP and the free phase angle
  VAR_COMAUX are declared only under %POWERFLO% (`powerflo_vars!`), the
  reference node of each disjoint grid (the first with the most lines) has
  its phase angle fixed at 0 (`bnd_powerflo!`), and GR_GRID gets an 'ACT'
  record per grid region. EQ_GR_POWFLO (equ_ext.vda L101) equates the flow
  over the lines between two nodes (imports less exports at the importing
  end) with the admittance times the phase-angle difference. On demo12_pf
  the whole model matches GAMS in both variants: the matrix (8,719 rows
  reduce_off, 3,257 as_run) and the objective 23,960,685.74 with CPLEX and
  HiGHS. Generation now refuses only the grid data not translated (PTDF,
  node allocation, gas grids) and EQ_GR_XBND with GR_XBND data (EQ_GR_XBND:
  change 41, 15 Nov 2026).
- (27a) powerflo.vda, phase-angle grids (`src/ext/vda/powerflo.jl`, 9 Nov
  2026). PREP interpolates PRC_REACT and the grid parameters
  (fillparm.gms, filparam.gms); the main block builds the grid from
  TOP_IRE between the electricity nodes of NRG_GMAP: line directions
  (GR_FLOW), GR_TOP, GR_ARC, the reactances made equal at both ends of a
  line between regions, GR_ADMIT, the disjoint grids (GR_GID from EPS,
  GR_GRID), the DAYNITE checks, RC_GRID, GR_GMAPC, GR_ENDC, GR_ADO and COM_LIM
  FX on the nodes. Two GAMS points, checked on GAMS 54.6.1: in
  `gr_sus(rc_grid,rc)` (L103) the two set-indexed groups run independently
  (not as a diagonal), and `option gr_sus < gr_admit` (L102) fills the
  repeated domains from the right (G52), so GR_SUS starts as the transpose
  of GR_ADMIT, which L103-104 then overwrite only in part. Crafted case
  demo12_pf (PRC_REACT on demo12's REG1-REG2 electricity link) passes the
  init -> prep and prep -> prelv segments on every symbol and the gate from
  the input dump to coef (reduce_off); equ_ext.vda L101 and mod_vars.mod L95
  (DECL and POWFLO, the equations) are 27b and refused at the coef ->
  pre-solve step. The probe now skips a start-dump symbol the next dump
  lacks (demo12_pf's coef dump has ADESC, its pre-solve dump has not) and
  the harness's TJL_SOLVEINFO, as the gate does.
- (25b-3) Two crafted cases for the QA log (9 Nov 2026). demo12_qa adds data
  the checks warn about (NCAP_TLIFE beyond AGE, an FX share with an UP one,
  COM_PROJ of a non-DEM commodity, NCAP_CEH on a non-CHP process, NCAP_AF
  with NCAP_AFA); the run goes on and solves (objective 23,960,762.61), and
  the chain from the input dump passes every checkpoint with the QA log
  identical at presolve. demo12_qa99 gives REG2's WD a second parent: a
  FATAL error at timslice.mod L101-104 (ERRLEV 99), on which pp_qack.mod
  L380 aborts; GAMS's run stops there (made with `--only presolve`, its QA
  log from the harness's work folder), and TIMES.jl's chain passes every
  checkpoint to coef, stops at the same point and leaves the same log. The
  case found that pp_qack.mod L339-341 writes UNCD7 rows with the label
  '', which no dump holds when no record uses it (G36): registered now. CI
  runs both from their input dumps (test_qalog.jl). No suite model and no
  DD file reaches ERRLEV 33: phantom topology needs a domain violation and
  an IFQ of 10 or more makes the model infeasible.
- (25b-2) pp_qack.mod's checks (`src/model/qack_log.jl`, 9 Nov 2026): the
  checks every run makes (L62-182: year fractions, the topology, commodity
  types, demands, phantom topology entries, the primary groups, FS_EMIT,
  REFIT hosts, NCAP_AFX) and the extended ones of %VDA% with %XTQA% (L203-
  372), which every core reference runs. Each reads the state where the file
  has it, so `pp_qack_data!` calls them between its data statements. Two
  pairs of loops share a group, as the file sets PUTGRP to 0 only before the
  first ('Commodity in CG ...' with 'No commodities in CG ...'; the IRE
  checks of L216-238). The scratch Z of L82-84 is kept. At the end (L374-
  387): ERRLEV 33 writes the alert and the run goes on, above 33 the run
  stops (an error here, as GAMS's ABORT); with nothing written the log gets
  'ALL QUALITY CHECKS PASSED'; PUTOUT, PUTGRP and ERRLEV are cleared. The
  EXECERROR block (L183-201) is left out: TIMES.jl stops at the first
  execution error. From GAMS's coef dump the lines pp_qack.mod writes match
  GAMS's log on the five core models and the demo12 cases, both variants;
  the gate and the CI chain compare the whole log at presolve.
- (25b-1) The QA log (`src/prep/qalog.jl`, 9 Nov 2026). QA_CHECK.LOG is a
  GAMS PUT file, and its text depends on PUT rules a test on GAMS 54.6.1
  pinned down (G53): `/` ends the current line even when empty, trailing
  blanks are dropped, `@n` moves back and overwrites (the level is written
  as ` *00` then overwritten from column 4 or 3), PUTCLOSE writes only a
  line that is not empty, so the first group after ppmain.mod's PUTCLOSE
  (L1356) follows two blank lines; numbers as C's `%.*f`, labels padded to
  MAX(12, length) by %RL%, %PL% and %CL%. ppmain.mod L35 writes a group
  when compilation raised warnings (TIMES-NZ: 88); no dump records that, so
  the count is an input of the run, read from the reference's listing
  (G54). Every pp_qaput call and PUTGRP reset of preprocessing is
  translated in LOOP order, with the PUTGRP side effects (pp_qafs.mod L19
  and pp_lvlbr.mod L54 test it). The QA log found one condition that has no
  data effect: pp_qafs.mod L71 reads the RTPGIG of L60 (L65 clears RTP_GRP
  only), so the groups whose redundant fixed share was dropped skip the
  FX+UP check. The harness keeps the pre-solve run's QA_CHECK.LOG (0.3.2);
  `reference/python/keep_qa_log.py` copied it into the existing references
  from the work folder, each checked to be the same run by its listing, so
  no GAMS rerun was needed. The gate (`scripts/m13_gate.jl`) and the CI
  chain compare PUTOUT, PUTGRP and ERRLEV at every checkpoint and the log at
  ppm, where GAMS's goes on with pp_qack.mod's groups.
- (25-5) The coefficient stage's scratch (9 Nov 2026), the open gate item
  of 25-4. filparam.gms and fillcost.gms reset only some of their scratch
  scalars per tuple (filparam F, Z, MY_FYEAR; fillcost F and LAST_VAL), so
  what coef_obj.mod leaves depends on the order of the tuples and of the
  calls: `FilScratch` (src/coef/coef_obj.jl) carries F, Z, MY_F, DFUNC,
  LAST_VAL, FIRST_VAL and MY_FYEAR from the G_DRATE call (L41) through
  every fillcost call (L120-151), each looped in GAMS order, and writes
  them back after the last, with the arrays fillcost.gms leaves: MY_ARRAY
  (the last tuple's values at DM_YEAR, over what L113 cleared) and MY_FIL2
  (cleared per tuple, then its interpolated years). CNT is left alone: fillcost.gms L33's
  `FOR(CNT=MY_FYEAR-Z+1 TO -1, ...)` always ends at 0, which coef_nio.mod
  L59 has already cleared. coef_ext.vda L23 (`Z=SMAX(T,PRC_RESID)` in the
  PRC_RCAP loop) leaves Z, found on demo12_refit. From GAMS's ppm dump the
  coefficient stage now matches the coef dump on the eight scratch scalars
  and the two arrays on every reduce_off run: the five core models and the
  demo12 cases (comparing every symbol at coef found the arrays). The
  CI chain compares the coef checkpoint on every set and parameter, and its
  pre-solve check no longer excludes anything. scripts/m13_gate.jl now
  chains on from ppm through the coefficient stage (coef) and the coef ->
  pre-solve step (presolve), as far as TIMES.jl translates them: the gate
  still asks for ppm, and an UnportedError past it ends the chain there.
  The as_run variants stop at the coefficient stage: the M1.2 coefficient
  stage refuses reduced flows (coef_ptr.mod L38-42, coef_ext.vda L62-69),
  which every as_run reference has.
- (25-4) The end of the coef -> pre-solve step (`src/model/qack_prep.jl`,
  9 Nov 2026): bndmain.mod's data statements and its includes' (NCAP_BND,
  CAP_BND, UC_TS_SUM, FLO_BND and TRACKPC in bnd_flo.mod, the storage bounds,
  the UC right-hand sides that bnd_ucv.mod L35 opens with an INF upper bound
  for 'N'), pp_qack.mod's data statements without the QA log (the
  generation control sets of L45-60: RPC_CONLY, RTPCS_VARF, RCS_COMBAL,
  RPG_RED, RTP, RTP_VNTBYR, COEF_VNT, RVP_KMAP; PRC_CG; what the checks
  leave: TS_ARRAY, PRC_YMAX, UNCD7, Z), and pp_clean.mod (solve.mod L1: the
  memory clean-up that zeroes FLO_SUM, FLO_FUNC, NCAP_AF, NCAP_AFA,
  NCAP_AFS and the cost attributes). The steps also leave the scratch
  scalars and arrays as GAMS does (F, Z, MY_F, CNT, OBJ_C, OBJ_D, FIL2,
  MY_ARRAY): the loops run in GAMS order, a FOR loop leaves its variable
  at the first value past the bound (1 when it runs no iteration; checked
  on GAMS 54.6.1), and an EPS NCAP_ILED leaves MY_F at EPS (OTUS9r).
  `OPTION p < q` of two parameters copies q's values when p has q's
  dimension and counts q's records when it has fewer (G31, refined;
  COEF_VNT). Checked from GAMS's coef dump on every set and parameter of
  the pre-solve dump (less PUTOUT, PUTGRP, ERRLEV): all pass on the five
  core models (OTUS9r 821 of 821) and twelve demo12 cases, both variants.
  The probe's coef -> presolve segment ends with an all-symbols step, and
  the CI chain (`test_m13_chain.jl`) now runs end to end on demo12: input
  dump -> preprocessing -> coefficients -> pre-solve (every symbol) ->
  the model from TIMES.jl's own state, whose matrix (layer 2) and
  objective (layer 3) match GAMS. Open for the gate: the coefficient stage
  (M1.2) does not yet leave filparam.gms's scratch FIRST_VAL, LAST_VAL and
  MY_FYEAR as GAMS's last call does (each call writes them before reading
  them); the CI chain excludes those three at the pre-solve checkpoint.
  scripts/m13_gate.jl still chains input -> ppm only; carrying the
  coefficient stage into it waits for that fix.
- (25-3) The rest of eqmain.mod and equ_ext.vda (`src/model/eqmain_prep.jl`,
  9 Nov 2026): AFS (eqcapact.mod L20, the `L` include), eqbndcst.mod's block
  (SUPERYR, YK1; RT_IAN, RTP_IAN and CST_ANNC stay empty without cost-bound
  data; with it they are filled from change 39 on), RVPT and RTP_OFF (L199-202), the user-constraint
  maps (L211-226, from `uc_setup` and `uc_tmap`, now stored), RP_PL and AFS
  (equ_ext.vda L77-79), and RP_UPR (eqactups.vda L33, which is outside the
  dispatching IF and so empties RP_UPR in a model with ACT_TIME but no
  ACT_CSTRMP). Refused: the dispatching preparation (eqactups.vda L9-32,
  with RP_UPL, RP_PL or ACT_CSTRMP) and REG_BNDCST/REG_CUMCST
  (REG_BNDCST/REG_CUMCST translated in change 39). A residual
  inventory (every set and parameter of the pre-solve dump after the
  translated steps) on the core models and nine demo12 cases now shows only
  what 25-4 covers: bndmain.mod's data statements (NCAP_BND), pp_qack.mod
  (RTP_VNTBYR, COEF_VNT, PRC_CG, RPG_RED, RXX, RVP_KMAP, RP_XRED, PRC_YMAX,
  UNCD7, TS_ARRAY), pp_clean.mod (solve.mod L1: FLO_SUM, FLO_FUNC, NCAP_AF,
  NCAP_AFA, NCAP_AFS and the cost attributes zeroed to free memory) and the
  scratch scalars and arrays the step leaves (F, Z, MY_F, OBJ_C, OBJ_D,
  FIL2, MY_ARRAY). CI: test_m13_coef_presolve.jl.
- (25-2) eqobjfix.mod L19-175 with coef_alt.lin FIX (L105-131) and
  eqobsalv.mod L11-82 (`src/model/eqobjfix_prep.jl`, 9 Nov 2026; eqobjvar.mod
  and prepret.dsc OBJFIX/OBSALV have no data statements): the fixed-cost
  spreads (OBJ_FCUR, OBJ_YES, OBJ_SUMIV for cases 1a, 1b, 2a, 2b, OBJ_SUMIVS
  for decommissioning surveillance, without past-investment charges where
  NCAP_PASTI is absent), the shape controls RTP_SHAPE/RTP_ISHPR, the
  present-value factors OBJ_LIFE, the spreads KAGE, INVSTEP and INVSPRED, the
  divisors OBJ_DIVIV, and under a non-empty %CTST% OBJ_JD, OBJ_WD and the
  residual-capacity divisors; then the salvage controls and values
  (OBJ_SUMS, OBJ_SUMS3, SALV_INV, OBJ_DCEOH, OBJSCC, OBJ_IAD, COR_SALVD,
  OBJ_CRFD, SALV_DEC). Three GAMS points: `OPTION a <= b` matches repeated
  domains from the left and `OPTION a < b` from the right (G52, checked on
  GAMS 54.6.1; KAGE takes JOT from OBJ_LIFE); in coef_alt.lin L125
  `MAX(1,MIN(IPD(T),ROUND(NCAP_TLIFE))$(OBJ_1B+OBJ_1A))` gives 1 to cases
  2a/2b (the `$` conditions the MIN only); under FIX, `%2` = `*` comments out
  coef_alt.lin L117-118, so INVSTEP is kept and the OBJ_WD lines run, and
  eqobjfix.mod L169 skips the clear of OBJ_YES. The copy of L161 runs in
  GAMS order and sees its own earlier copies. Checked, coef -> presolve on
  the symbols settled (with 25-1: 51; 66 with early retirement): OTCGEN,
  OTNYC, TIMES-NZ and OTUS9r (reduce_off); demo12, demo12_ucattr,
  demo12_ips, demo12_refit, demo12_objinv on both variants; CI:
  test_m13_coef_presolve.jl.
- (25-1) The start of the coef -> pre-solve step (`src/model/eqobjinv_prep.jl`,
  `prepret_decl!` and `prepret_eqobj!` in `src/ext/dsc/prepret.jl`,
  8 Nov 2026). The step from the coef dump to the pre-solve dump changes 53
  symbols on demo12 (the eqobj*.mod preparation, mod_vars, eqmain, bndmain
  and pp_qack); it is translated in four parts (25-1 to 25-4) and probed as
  a fifth segment, coef -> presolve, of `scripts/m13_probe.jl` (the gate
  and the timing script keep to input -> ppm until 25-4). 25-1 covers what
  runs before eqobjfix.mod: prepret.dsc DECL's data statements
  (mod_vars.mod L94: the refit maps, RP_RTF, VNTRT, RVPRL, VN2T and the EPS
  added to NCAP_ILED, which forces the retiring vintages into case 2a),
  eqobj.mod L14-39 (K_EOH, KTYAGE, SUM_OBJ, where `OBV('OBJSAL'),OBV` is one
  controlled index so only (OBJSAL,OBJSAL) is -1) with prepret.dsc EQOBJ's
  data statements (L119-131), and eqobjinv.mod L18-274: RTP without the
  zero past investments, OBJ_ICUR, the lifetime corrections, COR_SALVI,
  OBJ_CRF, OBJ_PASTI, OPYEAR, the cases 1a, 1b (with its FOR loop over
  repeated investments), 2a and 2b, the interest during construction, the
  investment and decommissioning spreads (KAGE, INVSTEP, INVSPRED, UNCD7,
  YKAGE, OBJ_SUMIII), and the divisors, with coef_alt.lin's INV part under
  a non-empty %CTST% (DOINV falls through into DOFIX up to `%2$GOTO
  FINISH`). Checked on the symbols the part settles that nothing later in
  the step changes (26, and 15 more for early retirement): every core
  model, reduce_off (OTCGEN, OTNYC, TIMES-NZ: 26 of 26; OTUS9r with early
  retirement: 41 of 41), demo12, demo12_ucattr, demo12_ips, demo12_refit and
  demo12_refit_afc on both variants, and the crafted case
  TIMES_Demo-demo12_objinv (`reference/dd/demo12_objinv/`: decommissioning
  costs, lifetimes and lag, a technology discount rate, a 6-year life that
  repeats within periods and, in REG2, with a 2-year lead time: case 2b),
  which no suite model reaches; its whole model passes layers 2-3 (33
  checks; objective 23,962,067.34 by CPLEX and HiGHS). CI:
  `test_m13_coef_presolve.jl` on demo12_off, demo12_refit (its coef dump
  is a new fixture) and demo12_objinv. Not translated: %VALIDATE%, %ETL%,
  %STAGES% (refused). RVPT (eqmain.mod L199-201) is empty on OTUS9r because
  its OBJ_2A entries are all past vintages and the loop runs over milestone
  years; it is read from the dump until 25-3.
- (24) eqactups.vda L127-158, EQ_SLSIFT, load shifting
  (`src/ext/vda/eqslsift.jl`, 8 Nov 2026). Rows (R,T,P,COM,S,LNX,L) for
  every RPS_PRCTS slice of an RPC_LS process with LNX = FX and L in {N,
  FX}, and for any LNX with an ACT_TIME window L at the process's own
  slices; the left-hand side is generated only for LNX = FX (the sifting
  balance against STG_SIFT for L = N, the net shifting for L = FX, the
  advance/delay terms for LO/UP with ACT_TIME 'LO') and the right-hand side
  only for LNX = N (the delay balance over the previous slice for UP, the
  advance balance for LO, the time windows for N and FX). `var_sift` is
  VAR_UDP times PRC_CAPACT*RS_STGPRD/8760; the windows compare
  MOD(..., 1/JS_CCL) (sign of the first argument, G43) over RS_UP and
  RJ_SL with ACT_TIME/8760, and `RJ_SL(R,JS,TS(SL--RS_STG(R,SL)))` binds TS
  to the previous slice of SL. ACT_TIME fills RP_UPR only for the
  preprocessing hour map (init_ext.vda L73, timslice.mod L110-121):
  eqactups.vda L33 rebuilds RP_UPR from ACT_CSTRMP before the equations,
  so a load-shifting model with windows brings no EQ_ACTRMPC. The other
  families of eqactups.vda stay refused. Checked: TIMES-NZ steady, the
  8,736 EQ_SLSIFT rows against CONVERT on both variants (86,114 checks),
  and TIMES-NZ's whole model for the first time (changes 21, 23 and 24):
  steady reduce_off layer 2 PASS (1,408,361 rows, 1,299,224 columns,
  5,026,918 nonzeros); demo12 variant 1, the crafted cases
  TIMES_Demo-demo12_ls (`reference/dd/demo12_ls/`: a load-shifting
  process for commercial electricity in both regions, as TIMES-NZ's
  demand-flexibility processes are set up, with STG_SIFT on ACT in REG2)
  and TIMES_Demo-demo12_lst (plus ACT_TIME LO 4, UP 6, N 12 hours in
  REG1, which reach VAR_UDP and the VAR_UPS window terms over the hour
  map): EQ_SLSIFT rows against CONVERT on both variants (120 and 228
  rows), the M1.3 probe 54 of 54 and chain PASS on both variants, the
  whole models 34 of 34 checks each (objective 23,960,685.74 by CPLEX and
  HiGHS); CI fixtures `demo12_ls`, `demo12_lst` and `test_eqslsift.jl`.
- (23) eqflomrk.mod L56-105, EQ(l)_FLOMRK (`src/model/eqflomrk.jl`,
  8 Nov 2026): the market share of a process, or of a group ITEM of
  processes, in the production of a commodity (VAR_COMPRD over the
  commodity group): the standard flows (cal_red, times COM_IE for an
  output), exchange flows (imports with IRE_FLOSUM and COM_IE when
  PRC_MARK >= 0, exports when <= 0; under REDUCE an RPC_AIRE flow is the
  activity times PRC_ACTFLO) and storage output and input, each weighted by
  RS_FR and RTCS_FR, times POWER(PRC_MARK, 1$RX_MARK(R,'0',...)-1), against
  the production times the RX_MARK/LASTLL product of a process ITEM. The
  preparation half (L13-52) came with change 11b. Checked: TIMES-NZ steady,
  the 6,720 EQG_FLOMRK rows against CONVERT on both variants (47,042
  checks; TIMES-NZ now waits only for change 24); the crafted case
  TIMES_Demo-demo12_flomrk (`reference/dd/demo12_flomrk/`: demo12 with the
  oil store of demo12_ips, FLO_MARK on the gas plant, a negative own share
  of a coal plant, so the flows are divided by PRC_MARK and the right-hand
  side is 0, a group ITEM of hydro and wind, FX on coal imports and UP on
  the store): the 23 rows against CONVERT on both variants, the M1.3 probe
  54 of 54 and chain PASS on both variants, and the whole model 38 of 38
  checks (objective 23,960,715.70 by CPLEX and HiGHS); CI fixtures `demo12_flomrk` and `test_eqflomrk.jl`. No exports in
  demo12, so the EXP term is checked only through its code path.
- (22) uc_*.mod, the user-constraint attribute factors (`_uc_perdisc`,
  `_uc_perds`, `_uc_fcost` and the term functions in
  `src/model/equserco.jl`, 8 Nov 2026): PERDISC (several-period terms,
  FPD + (COEF_PVT - FPD) for a cumulative constraint), PERIOD and NEWFLO
  (FPD, and for NEWFLO 1/FPD only for the period's vintage or one RVPT
  commissions in it; on NCAP, PERIOD adds the RVPT investments and
  COEF_RPTI - PROD(RVPT,2)), EFF (XOR the COMNET/COMPRD group type), CAPACT,
  BUILDUP (1/LEAD), and the cost attributes COST, DELIV, TAX and SUB on FLO
  and IRE (OB_FCOS, OB_FDEL, MIN/MAX(0,OB_FTAX) over RDCUR and TS_ANN), ACT
  (OB_ACT), NCAP (OB_ICOST + OB_ITAX - OB_ISUB) and COMPRD/COMNET (OBJ_COMPD,
  OBJ_COMNT per attribute). Still refused: ANNUL with INVCOST, INVTAX,
  INVSUB (uc_ncap.mod L39 reads CST_ANNC of eqbndcst.mod) and ONLINE
  (uc_cap.mod L36-42, the VDA RS family's VAR_UPS terms). RVPT (eqmain.mod
  L199-201) is read from the dump: its loop is over OBJ_2A at milestone
  years, so it is empty on OTUS9r, whose OBJ_2A entries are all past
  vintages. No suite model has these attributes (TIMES-NZ's SYNC came in
  with change 21), so the check is the crafted case TIMES_Demo-demo12_ucattr
  (`reference/dd/demo12_ucattr/`: five constraints with every translated
  attribute, CUMSUM and CUM+ entries of UC_TMAP, and a vintaged nuclear
  plant with a 6-year lead time so that RVPT has a cross-period and three
  same-period entries): the user-constraint rows match CONVERT on both
  variants (39 rows; 1,083 checks reduce_off), the M1.3 probe 54 of 54 and
  chain PASS on both variants, the whole model 35 of 35 checks (objective
  23,981,380.11 by CPLEX and HiGHS); CI fixtures `demo12_ucattr` and
  `test_equserco_attr.jl`. The rewritten term functions leave the core
  models' user-constraint rows as GAMS has them (TIMES-NZ, OTCGEN, OTNYC,
  OTUS9r reduce_off, every UC row against CONVERT).
- (21) equserco.mod L80-106 with uc_pasti.mod, dynamic user constraints in
  the RHS direction (`uc_dyn_rhs!`, `uc_pasti!`, `uc_tmap` in
  `src/model/equserco.jl`, 8 Nov 2026). A dynamic constraint takes the RHS
  direction when SUM(UC_DYNDIR(R,UC_N,'RHS'),1) holds, with R the row's
  region or, for EQE_UCSU and EQE_UCSUS, any region. Its terms come from
  UC_TMAP(T,LL,TT,SIDE,UC_DYNT) (eqmain.mod L211-215, built here and equal
  to GAMS's, in order, on TIMES-NZ, OTCGEN and OTUS9r): an entry is taken
  when LIM(UC_DYNT) xor UC_ATTR(R,UC_N,SIDE,grp,UC_DYNT), so the N entry
  unless the group has the attribute N (ppmain.mod L1168 sets it for an
  RHS SYNC) and the CUMSUM, CUM+ and SYNC entries only with their
  attribute; grp is the name the TSUM macro gets (COMPRD, COMNET for the
  two uc_com includes). The variables are at TT, the coefficients at LL,
  the GROWTH exponent is -LEAD(T)*UC_SIGN(SIDE)-1, and in the first
  period's rows uc_pasti.mod subtracts the past investments' capacity
  times the RHS UC_CAP (and its GROWTH power M(T)-B(T)), a constant that
  GAMS moves to the right-hand side. The UC_DYNT attributes are now
  translated (they only pick UC_TMAP entries); CUMSUM always brings PERIOD
  or ANNUL with it (ppmain.mod L1160-1161), both still refused, so the
  CUMSUM and CUM+ entries wait for change 22. Checked: OTCGEN, the whole
  model for the first time, layers 2-3 PASS on both variants (reduce_off
  1,257,132 rows, 1,507,223 columns, 6,732,783 nonzeros, objective
  734,425,529.71; as_run 512,182, 765,953, 5,200,869, 756,404,387.82; both
  as GAMS with CPLEX); TIMES-NZ steady, every user-constraint row against
  CONVERT on both variants (1,561 rows: 588 EQE_UCRSU and 868 EQE_UCRSUS
  in the RHS direction with GROWTH and SYNC, 17,061 coefficients; 47,861
  checks), the rest of the model waiting for changes 23-24; the crafted
  case TIMES_Demo-demo12_ucdyn (`reference/dd/demo12_ucdyn/`: five dynamic
  constraints, one or two per family, with CAP, NCAP, ACT, FLO, COMPRD,
  COMNET and IRE terms, GROWTH, SYNC, UC_TIME and hydro past investments),
  M1.3 probe 54 of 54 and chain PASS on both variants, the whole model
  37 of 37 checks (objective 54,125,294.455 by CPLEX and HiGHS), CI
  fixtures `demo12_ucdyn`. TIMES-NZ's change-22 item (the LHS SYNC
  attribute) is covered by this change.
- (8 Nov 2026, pp_off.mod scratch) The gate compares every set and
  parameter at each checkpoint, scratch included, but the translation of
  pp_off.mod (changes 4, 5, 7b, 8a) did not keep its scratch: FIL, which
  L17 clears at every call, and the scalars STARTOFF and ENDOFF of the last
  range (L18). A model with OFF ranges (TS_OFF, PRC_NOFF, COM_OFF,
  PRC_AOFF, PRC_FOFF) therefore failed the all-symbols check at prep,
  prelv and ppm on those three symbols alone; in the public core models
  GAMS leaves them empty at every checkpoint, so the check passed. Fixed:
  `PPOffScratch` and `pp_off_keep!` leave them as GAMS does, the PRC_NOFF
  and COM_OFF loops now run in GAMS order, and the crafted OFF-range
  states (timslice, ppmain_rtp, ppmain_tslvl, ppmain_life, pp_prelv)
  compare the three symbols against GAMS (they fail without the fix).
- (26) curex.gms (preppm.mod L27-28; `src/prep/curex.jl`, 8 Nov 2026,
  moved ahead of 21-25b by James): R_CUREX filled from G_CUREX, the
  currency map CURMAP and the reduced RDCUR (L18-26), the two-step chains
  (RXX, L29-32), and the 29 cost attributes converted into the RDCUR
  currencies, with or without a temporary copy (L35-82). Checked against
  GAMS on a crafted demo12 state run through ppmain.mod L1-247, preppm.mod
  L1-212 and curex.gms by GAMS 54.6.1 (`preppm_unit_gams/curex`, 138
  symbols, CI), and on the crafted case TIMES_Demo-demo12_curex (demo12 +
  curex.dd): the M1.3 probe (54 of 54 steps) and chain PASS on both
  variants, and the whole model passes layers 1-3 (33 checks; objective
  23,974,183.74 by CPLEX and HiGHS); CI fixtures. New GAMS semantics: G51
  (a self-referencing assignment reads the values from before it; EPS
  counts in `$=`). coef_obj.mod L99 (`$IF DEFINED R_CUREX`, %TAKE% 1) is
  now read from R_CUREX's data, since curex.gms always gives it records
  (L26), which lifts the refusal there; after curex.gms every investment,
  fixed and decommissioning cost is in an RDCUR currency, so dropping the
  filter changes no record. `gset_opt` and `gparam_opt` now return a set
  or parameter TIMES.jl has computed even when the dump does not declare
  it (CURMAP on demo12, which curex.gms declares only when it runs).
  Refused, with data: the blending costs (L59-60) and the ETL and
  stochastic costs (L66, L68-69). (The blending costs are translated
  since change 37.)
- (7 Nov 2026, probe) JRC-EU-TIMES-cli_ll in the nightly runs of 5 and
  6 Nov: the chain stopped, as it should, at the curex.gms refusal
  (preppm.mod L27-28), but `m13_probe.jl` showed FAIL on the steps of the
  prep -> prelv segment (preppm_shape, ppmain_life, pp_prelv) where it
  should have shown the POWERFLO refusal. The probe starts each segment from
  a GAMS dump, with the switches of the run file; %POWERFLO% is not in the
  run file but set by init_ext.vda L134-135 from the data (PRC_REACT), and a
  dump does not keep it. So pp_prelv.vda L114 ran without powerflo.vda and
  every symbol powerflo.vda writes differed. Fixed: the TimesModel
  constructor derives the switch from the data (`data_switches!`), so every
  model built from a dump refuses POWERFLO (the probe, and also bndmain and
  model generation from a pre-solve dump); `init_ext!` calls the same
  function. With %POWERFLO% YES the earlier steps leave out the scratch that
  powerflo.vda assigns again (MY_F in preppm_shape, RXX in ppmain_life), as
  preppm already left out RTP and RVP. JRC's two features become changes 26
  (curex.gms) and 27 (powerflo.vda).
- (20b-4) prepret.dsc L134-162, the objective terms of early retirement
  (`objfix_ret!`, `objsalv_ret!`, `src/ext/dsc/prepret.jl`): in EQ_OBJFIX
  the fixed costs avoided by retired capacity (each VAR_SCAP credited with
  the FOM, FTX and FSB of its remaining years, KTYAGE, and the residual
  vintages without RVPRL over PERIODYR); in EQ_OBJSALV the salvage of
  retired capacity, OBJSCC*OBJ_DCEOH*(VAR_SCAP(R,V,'0',P)-VAR_NCAP-NCAP_PASTI)
  unless NCAP_FDR and RVPRL(R,'0',P) both hold (`$` before NOT, G46).
  eqobsalv.mod L26 changes only the salvage sets, which the pre-solve dump
  holds (change 25 will have to compute them). With this part `generate!`
  calls `eq_ret!` and no longer refuses early retirement (EQ_DSCRET and the
  EQL_SCAP IN rows stay refused). Checked, whole model, layers 2-3, both
  variants: demo12_refit (as_run 3,351 rows, 4,627 columns, 19,246
  nonzeros; reduce_off 8,893, 9,891, 32,422; objective 23,926,037.11 by
  CPLEX and HiGHS) and demo12_refit_afc (3,365, 4,635, 19,333; 8,907,
  9,899, 32,509; 23,924,506.51), CI fixtures `demo12_refit` and
  `demo12_refit_afc` (public_fixtures.toml). OTUS9r reference, the first
  time its whole model is generated: layer 2 PASS on both variants
  (reduce_off 2,174,010 rows, 2,776,359 columns, 9,925,588 nonzeros;
  as_run 1,028,923, 1,647,278, 7,163,965; GAMS 54.6.1). Layer 3, the
  cross-evaluation (6 Nov 2026): CPLEX's optimum from the GAMS run, read
  from its end-of-run dump, gives OBJz in TIMES.jl's model equal to GAMS's
  (192,206,507,156.18 as_run, 192,206,392,884.71 reduce_off, relative
  difference 0) and is exactly as feasible there as in GAMS's own CONVERT
  matrix (worst row 2.7e-4 relative, EQ_OBJVAR, identical in both; bounds
  within 1e-13). The other half of layer 3, a HiGHS optimum of TIMES.jl's
  model, is open: HiGHS stopped with OTHER_ERROR on as_run and had not
  finished reduce_off after an hour, and the reference has no GAMS/HiGHS
  solve of OTUS9r to compare (CPLEX only).
- (20b-3) prepret.dsc L66-80, the VAR_RCAP and VAR_SCAP bounds of the
  DECL label (`ret_bounds!`, `src/ext/dsc/prepret.jl`, first in
  `bndmain`'s table as mod_vars.mod L94 comes before bndmain.mod). RVP and
  PASTSUM are scratch, empty in both the coef and the pre-solve dumps, so
  RVP is rebuilt as L60-61 make it (RVPRL > 0) and PASTSUM from L67-68;
  PRC_YMAX (L78) is rebuilt too. The LOOP of L69 ends after L72 (TT the
  previous milestone, circularly; Z = 0 in the first period); L80's domain
  RTP_TT(R,T(TT++1),T,P) puts T at both year positions. bndmain.mod L15's
  `$CLEAR %VAR%_SCAP` is compile-time and leaves these bounds: the CONVERT
  export has them. Checked: every VAR_RCAP and VAR_SCAP column's bounds
  against the CONVERT export, both variants, with the columns the
  translated rows create (the same set as GAMS's): OTUS9r reference (4,676
  columns, 3,145 with bounds; RCAP_BND 'N' options, L67 and L76),
  demo12_refit (72, 16; the refit hosts' bound, L80) and demo12_refit_afc,
  to which `afc.dd` now adds RCAP_BND LO and FX in REG1 and a negative 'N'
  option in REG2 (L66, L68, the LO terms of L70 and L73; 80 columns, 23
  with bounds). CI: `test_variants.jl` compares the VAR_RCAP and VAR_SCAP
  column bounds on the demo12_refit and demo12_refit_afc fixtures
  (`partial.bounds`). VAR_DRCAP (L46, %MIP%) is refused with RCAP_BLK.
- (20b-2) prepret.dsc L87-88, %RCAPSUB% and %RCAPSBM% (`rcapsub!`,
  `src/ext/dsc/prepret.jl`): with early retirement on, the capacity of a
  PRC_RCAP process loses its cumulative retirements, -VAR_SCAP(R,V,T,P)
  for VNTRT(V,T), wherever a capacity term is built: EQ(l)_CPT (eqcpt.mod
  L26), EQ(l)_CAPACT (eqcapact.mod L37, L45), EQ_PEAK (eqpeak.mod L24),
  EQ(l)_CAFLAC and EQL_CAPFLO (eqcaflac.vda L32, L57). M1.1 recorded these
  macros as always empty (docs/discrepancies.md D1, now withdrawn: Part II
  was right). In eqcaflac.vda the SUM over RVP_KMAP(R,V,P,MODLYEAR(K))
  controls MODLYEAR with K (G48): the first reading, a sum over every
  vintage, gave twice the coefficients on the crafted case
  TIMES_Demo-demo12_refit_afc (`reference/dd/demo12_refit_afc/`: an
  NCAP_AFC on the coal input of the retiring ELCTECOA00 and a second past
  vintage, so that one EQL_CAPFLO row has two retiring vintages), and was
  corrected before commit. Checked: the rows of the capacity families
  (EQ(l)_CPT, EQ(l)_CAPACT, EQ_PEAK, EQ(l)_CAFLAC, EQL_CAPFLO) against the
  CONVERT export, both variants: OTUS9r reference (462,456 rows and
  3,048,139 coefficients reduce_off, 337,122 and 2,477,660 as_run; 44,176
  VAR_SCAP coefficients), demo12_refit (2,568 rows, 122 VAR_SCAP),
  demo12_refit_afc (2,578 rows, 168 VAR_SCAP, 10 EQL_CAPFLO rows with the
  term); CI on the demo12_refit and demo12_refit_afc fixtures
  (`test_variants.jl`, `partial`), which also runs preprocessing input ->
  ppm on the new case. cal_cap.mod and cal_caps.mod (capacity-related
  flows, which carry VAR_SCAP and VAR_RCAP terms of their own) stay
  refused with their files.
- (20b-1) prepret.dsc L89-117, the retirement and refit rows (`eq_ret!`,
  `src/ext/dsc/prepret.jl`): EQ_CUMRET (cumulative retirements: SCAP(T) =
  RCAP(T) + SCAP(T-1), the row dated T, or T-1 for a process without
  RP_RTF), EQL_SCAP's N rows (cumulative retirement by the end of life
  of the investment, the cap on its salvage) and EQL_REFIT (=E= despite its name: refit and
  life-extension investment against the host's retirements; FX rows, N rows
  only for RP_RTF = 3). Generated from the pre-solve dump, as GAMS
  generates them at the SOLVE from the data after the DECL and EQOBJ
  clean-ups. `$` binds before the comparisons: `RP_RTF$VNT$BD<3` is
  `(RP_RTF$VNT$BD) < 3`, so the VAR_RCAP(R,T,TT,PRC) term is kept unless
  VNT(T,TT), BD(L) and RP_RTF >= 3 all hold (the matrix check agrees on
  every row reached).
  Checked: the rows of the three families against the CONVERT export,
  demo12_refit (17 EQ_CUMRET, 7 EQL_SCAP, 24 EQL_REFIT; 161 coefficients)
  and OTUS9r reference (2,008 EQ_CUMRET, 660 EQL_REFIT, 8,955 coefficients;
  no EQL_SCAP), both
  variants; in CI on the demo12_refit fixture (`test_variants.jl`,
  `partial`). Refused: EQ_DSCRET (RCAP_BLK, cleared unless %MIP%) and the
  EQL_SCAP IN rows (NCAP_OLIFE), which no suite model reaches (translated
  by change 48, 17 Nov 2026). Not yet
  called by `generate!`: the family stays refused until 20b-4.
- (20) equcrtp.vda L73-121 (EQU_EXT), dynamic process and commodity
  bounds (`eq_ucrtp!`, `src/ext/vda/equcrtp.jl`): EQN_UCRTP (=L=, LO and
  UP), EQE_UCRTP (=E=, FX) and EQN_UCRTC (=L=, LO and UP; no EQE_UCRTC,
  L101), from equ_ext.vda L105-106. Each row bounds x(T) against
  POWER(LHS(T),LEAD(T)) * x(T-1) plus RHS(T)*LEAD(T), x being VAR_CAP,
  VAR_NCAP, the annual sum of VAR_ACT over RTP_VINTYR and PRC_TS, or
  VAR_COMNET/VAR_COMPRD where RHS_COMBAL/RHS_COMPRD hold; in the first
  period only the -x(T) term. Checked: OTUS9r, the only core model with
  dynamic bounds (8 UC_DYNBND, all on ACT): 15,962 EQN_UCRTP rows match the
  CONVERT export on both variants (31,881 coefficients reduce_off, 31,549
  as_run); its whole model now waits only for change 20b. A crafted case
  for the branches OTUS9r does not reach, TIMES_Demo-demo12_ucrt
  (`reference/dd/demo12_ucrt/`: CAP UP in both regions, NCAP LO, ACT FX,
  GAS COMPRD UP, COA COMNET LO): 21 rows (9 EQN_UCRTP, 4 EQE_UCRTP,
  8 EQN_UCRTC), layers 2-3 PASS on both variants (as_run 3,270 rows,
  4,513 columns, 18,499 nonzeros; reduce_off 8,732, 9,697, 31,515;
  objective 23,962,064.98 by CPLEX and HiGHS) and the M1.3 chain PASS
  (GAMS 54.6.1); CI fixtures `demo12_ucrt` and `demo12_ucrt_off`. Found
  while making the case: EQN_UCRTC is defined at ANNUAL only, so a bound
  on a commodity tracked by timeslice (ELC, DAYNITE) has no VAR_COMNET or
  VAR_COMPRD term; GAMS drops these empty rows and so does TIMES.jl
  (`gconstraint!`). The case uses ANNUAL-level commodities instead.
- (19b) eqstgaux.mod L25-32, the inter-period storage terms of EQ_STGAUX:
  the charging less the discharging of the stored commodities in the
  latter half of the period (each year from M(T) weighted by
  MIN(1,YEARVAL-M(T)+MAX(0,M(T)+D(T)/2-E(T))) and discounted for losses to
  E(T), over PERIODYR(T,Y_EOH)) is taken off the level, and for an STK
  process the bracket is scaled to the level in the middle of the period
  (L32). Checked: EQ_STGAUX and EQ_STGIPS rows on OTCGEN (8,488 rows,
  10,313 coefficients, both variants); a crafted case for CI,
  TIMES_Demo-demo12_ips (`reference/dd/demo12_ips/`: an OIL store
  STKOIL1 in both regions, vintaged in REG2, with STG_CHRG before the first
  period, STG_LOSS 2% and an INDCO2 output tied to the level), which GAMS
  gives 27 EQ_STGIPS rows (with both IN rows) and 25 EQ_STGAUX rows: layers
  2-3 PASS on both variants (as_run 3,310 rows, 4,599 columns, 18,726
  nonzeros; reduce_off 8,772, 9,783, 31,742; objective 23,960,094.02 by
  CPLEX and HiGHS) and the M1.3 chain PASS; CI fixtures `demo12_ips` and
  `demo12_ips_off`. Change 19 found a closure in eq_stgips! writing the
  row counter (the returned count only), fixed here.
- (19) eqstgips.mod, EQ_STGIPS (inter-period storage, `src/model/eqstgips.jl`):
  two kinds of row, as IPS = {IN, N} (setglobs.gms L154) and LIM =
  {LO, FX, UP, N}: N, for every RTP_VINTYR tuple of an STK process with
  PRC_STGIPS, the end-of-period level = the level at the end of T-1 (the
  activity dated LL-LEAD(LL) before the first period) times
  POWER(1-STG_LOSS, D(T)), plus the charging less the discharging, each
  year discounted for losses to E(T); IN, for V = T = the first
  milestone only, the vintages' activity at LL-LEAD(LL) = STG_CHRG there.
  `SUM(IO(IPS), x)` with IPS controlled is x when IPS is in IO (G14). One
  slip found by the check and fixed before commit: the loss sum is over
  PERIODYR(T,Y_EOH), and Y_EOH is a set of its own, so the years PERIODYR
  gives the last period past the horizon are left out (123 vs 3 on
  OTNYC's 2055 rows). Checked: OTNYC layer 2 PASS (reduce_off 504,698
  rows, 858,299 columns, 2,531,196 nonzeros; as_run 236,650 rows, 557,258
  columns, 1,863,168 nonzeros) and layer 3 PASS (HiGHS vs CPLEX:
  9,656,876.73 and 9,657,725.87), the first large core model through
  layers 2-3; EQ_STGIPS rows on OTCGEN (384 rows, 1,504 coefficients,
  both variants), which needs change 21 before its whole model.
  eqstgips.lin (OBJ LIN): change 49, 17 Nov 2026.

- (1) init_ext.dsc, init_ext.vda with equcrtp.vda INIT_EXT (31 Oct 2026):
  the input -> init segment matches GAMS on every set and parameter at the
  init checkpoint (824-825 symbols, nothing excluded) on the five core
  models, reduce_off and as_run (GAMS 54.6.1 checkpoints), and on demo12 in
  CI; TIM-bau was probed locally (results stay on James's machine).
  `prepparm.gms` is not part of this segment: equcrtp.vda calls it in its
  PREP_EXT section (L55), so it moves to change 6. DSC: no core model has
  discrete or semi-continuous capacity data, so no init_ext.dsc statement
  applies and %DSC% becomes NO; such data is refused until crafted cases
  check L12-17 (`T--ORD(T)` on a subset, `OPTION` onto the parameter
  PRC_SEMI). `$IF DEFINED x` is read as "x has records in the input dump"
  (G1, G35): nothing compiled before init_ext.dsc assigns PRC_DSCNCAP,
  NCAP_DISC or RCAP_BLK, so only DD data can define them. The compile-time
  switches the segment sets (%DSC%, %POWERFLO%) go into `tm.switches`.
  Paths no core model reaches are listed in docs/gams-julia-map.md; they
  get crafted demo12 states run through init_ext.vda by GAMS in change 1b.
- (1b) (1 Nov 2026) Two crafted demo12 input states ("flags", "offrange",
  test/unit/init_ext_case.jl) run through init_ext.vda with equcrtp.vda by
  GAMS 54.6.1 match init_ext! on the 55 symbols the files write, nothing
  excluded (CI). GAMS confirms: MOD keeps the sign of its first argument
  (L124 keeps an 'N' bound of YEARVAL-1, and -1 at '0'); a bound above
  %EOTIME% is capped before L123 takes the lead; L117 removes an EPS
  NCAP_START, which L121 may then set again; the FLO_COST clean-up leaves
  UNCD7 with '' labels (G36). At the input checkpoint COM_GMAP holds only
  the user's commodity groups (the TIMES groups such as NRG come in
  preprocessing), which L65 reads. init_ext.dsc stays refused for discrete
  or semi-continuous capacity data (the DSC extension follows core and VDA,
  translation-guide.md, Decisions).
- (2) ppmain.mod L1-137 (1 Nov 2026): matches GAMS at the prep checkpoint
  on the symbols it settles (`ppmain_head_symbols`, 27 on every core model)
  on the five core models, reduce_off and as_run, and on demo12 in CI;
  TIM-bau was probed locally (results stay on James's machine). TIMES-NZ
  reaches the guessed primary group (L59-63) and four core models the
  STG/STK/STS storage defaults. Four crafted demo12 states ("storage",
  "stslim", "nopg", "pasty", test/unit/ppmain_head_case.jl) run through an
  unchanged copy of L1-137 by GAMS 54.6.1 match on the 30 symbols it writes
  (CI). GAMS confirms (G37): `NOT` ranks below `+`, so L61 leaves out ENV and
  FIN outputs; an NCAP_PASTY of 2.5 spreads at lags 1.5 and 0.5, rounded to
  2 and 1; an EPS past investment spreads as EPS. PASTYEAR is not settled in
  L1-137 (L160, L201 change it) and is checked with change 3. L35 writes
  only the QA log (open items).
- (3) ppmain.mod L138-191 with filparam.gms (G_OFFTHD) (1 Nov 2026):
  matches GAMS at the prep checkpoint on the symbols it settles
  (`ppmain_years_symbols`, 20 on every core model: no core model has
  INT_DEFAULT('PASTI'), so B, E, D, M, PASTYEAR and PASTMILE are checked
  here; with it, L200-207 change them and change 5 checks them) on the five
  core models, reduce_off and as_run, and on demo12 in CI; TIM-bau was
  probed locally (results stay on James's machine). demo12 runs with OBJ
  MOD, so it takes the alternative objective's periods (L150-155); the
  other four drop ALTOBJ to 0; demo12, TIMES-NZ and OTUS9r pass the OBLONG
  check. No core model has G_OFFTHD data. Eight crafted demo12 states
  ("altobj", "altobj_mod", "offthd5", "offthd1", "offthd2", "offthd14",
  "offthdneg", "offthdeps", test/unit/ppmain_years_case.jl) run through an
  unchanged copy of L1-191 by GAMS 54.6.1 match on the 20 symbols L138-191
  writes (CI). GAMS confirms (G38): `$` binds before `-` at L154; leads and
  lags on T move along the milestones; `ROUND(EPS)` is 0, so an EPS option
  at G_OFFTHD('0') counts as none (my first version extrapolated both ways
  there; fixed). The OBLONG ABORT (L159) is a Julia error, tested in Julia
  only.
- (4) timslice.mod with pp_off.mod (1 Nov 2026): matches GAMS at the prep
  checkpoint on the 24 symbols it writes (`timslice_symbols`; ppmain.mod
  L199-248, preppm.mod L1-217 with its includes, prep_ext.vda, resloadc.vda
  and powerflo.vda only read them) on the five core models, reduce_off and
  as_run, and on demo12 in CI; TIM-bau was probed locally (results stay on
  James's machine). The core models reach three levels, four (TIMES-NZ:
  WEEKLY), external regions (L18, L43) and season fractions filled from
  their children (L45-46); none has TS_OFF, DYNTS, RP_UPR/RP_UPT, zero
  fractions, fractions to normalise or TS_CYCLE data. Six crafted demo12
  states ("norm", "zerofrac", "tsoff_first", "tsoff_later", "dynts", "uc",
  test/unit/timslice_case.jl) run through an unchanged copy of ppmain.mod
  L1-196 by GAMS 54.6.1 match on the 24 symbols (CI); the replay needs
  `$onMulti` (`gams_replay(...; onmulti=true)`), as L34 declares TS_OFF
  again. GAMS confirms (G39): a LOOP's `$`-condition is read element by
  element (L63: RLUP holds the next coarser level only); `SET TS_OFF //;`
  under `$ONMULTI` keeps the data; RS_UP and JS take the G26 pairing (child
  first, parent last). The `uc` case does not make L118's MOD argument
  negative; MOD's sign rule is from (1b). The ABORTs (L24, L74) are Julia
  errors, tested in Julia only. pp_off.mod is split into `pp_off_fil` and
  `pp_off_periods` for its four later callers.
- (5) ppmain.mod L199-247 (2 Nov 2026): matches GAMS at the prep checkpoint
  on the symbols it settles (`ppmain_rtp_symbols`: PRC_NOFF, RTP_OFF, VNT,
  COEF_RTP and RTP on every core model, RVP on OTCGEN and OTNYC, which have no
  PRC_VINT; fillvint.gms L18 and preppm.mod L61 add vintage years to RVP) on
  the five core models, reduce_off and as_run, and on demo12 in CI; TIM-bau
  was probed locally (results stay on James's machine). PRC_YMAX is not
  compared at prep (prep_ext.vda L48 clears it). Every core model has
  NCAP_START (L215-225); TIMES-NZ, OTNYC and OTUS9r have delayed processes
  with past investment (L227-231); none has INT_DEFAULT('PASTI'), user
  PRC_NOFF ranges or G_OFFTHD data. Three crafted demo12 states ("pasti",
  "noff", "noff_offthd", test/unit/ppmain_rtp_case.jl) run through an
  unchanged copy of ppmain.mod L1-247 by GAMS 54.6.1 match on the 18 symbols
  the block writes, PRC_YMAX, TRACKP, UNCD1 and PASTSUM included (CI); the
  replay needs %RL% (setglobs.gms L317) for the QA line at L230. GAMS
  confirms the known rules: `3+0.1+1-1` at L202 keeps its rounding
  (3.0999999999999996), a non-integer NCAP_START leads by the rounded amount
  (G29: 2012.4 gives the range BOH-2011, 2012.6 BOH-2012), SMAX over nothing
  is -INF (G31) and stays in PRC_YMAX. A delayed process with past investment
  keeps the RTP_OFF of its delayed periods (L224) while L231 puts them back
  in RTP. No new discrepancy entry.
- (6a) preppm.mod L1-212 (2 Nov 2026): matches GAMS at the prep checkpoint on
  the 109 symbols it settles (`preppm_symbols`: every parameter its macro
  calls interpolate but NCAP_TLIFE and NCAP_ILED, which prep_ext.vda L66-67
  changes; the year sets; the merged OBJ_COMNT/OBJ_COMPD and UC_COM; the
  flags and defaults; the prepret.dsc and fillvint.gms sets; RTP and RVP) on
  the five core models, reduce_off and as_run, and on demo12 in CI; TIM-bau
  was probed locally (results stay on James's machine). The core models reach
  options -1, 1, 2, 3, 5 and 15, the bounds' default 10 (years inside a
  period moved to the milestone), cost options (NCAP_COST, NCAP_FOM,
  ACT_COST), FLO_MARK (TIMES-NZ), PRC_VINT (demo12, TIMES-NZ, OTUS9r), the
  COM and UC merges, and prepret.dsc with RCAP_BND and refits (OTUS9r). %PGPRIM%
  is 'ACT' by default, so %RETIRE% is YES in every run (initmty.mod L454).
  Four crafted demo12 states ("fill_opts", "prep_opts", "costs_uc_ret",
  "nointerp", test/unit/preppm_case.jl), run through unchanged copies of
  ppmain.mod L1-247 and preppm.mod L1-212 by GAMS 54.6.1, match on the 125
  symbols the block writes, the macros' scratch (UNCD7, MY_ARRAY, MY_FIL2 and
  the scalars) included (CI); under G_NOINTERP no macro runs, so Z and MY_F
  keep what ppmain.mod L215 and timslice.mod L71-77 left, which changes 4-5 do
  not keep, and are not compared in that case. GAMS confirmed that an empty
  data statement makes a symbol DEFINED (G40: with PRC_REFIT data,
  prepret.dsc runs on without retirement bounds) and that CARD of a string is
  its length (G41); the GAMS replay now declares such symbols without data
  (`bare`). Refused: currency conversion (curex.gms; no core model has
  it, JRC-EU-TIMES-cli_ll does: change 26), %INTEXT_ONLY% and %PREP_ANS% YES, %RETIRE% other than YES. On OTUS9r
  the step takes about 105 s.
- (6b) preppm.mod L213-217 (main_ext.mod prep_ext: prep_ext.dsc exits, then
  prep_ext.vda with equcrtp.vda PREP_EXT) ends the init -> prep segment: from
  GAMS's init dump through every translated step, TIMES.jl matches the prep
  dump on every set and parameter (821 on demo12, TIMES-NZ, OTCGEN and
  OTNYC, 822 on OTUS9r; PUTOUT, PUTGRP and ERRLEV left out, open items) on
  the five core models, reduce_off and as_run, and on demo12 in CI; MY_SUM
  is now kept by `timslice!`. The core models reach the ACT_EFF groups
  (RPG_1ACE on OTUS9r), the VDA fill-ins (NCAP_AFC, VDA_EMCB, VDA_FLOP,
  FLO_EMIS), the PRC_RESID run-down and RTP_CPTYR (every model; PRC_RESID
  options on OTUS9r), COM_LIM 'FX' (TIMES-NZ, OTCGEN, OTUS9r) and the
  dynamic process bounds (OTUS9r). Three crafted demo12 states ("vda_resid",
  "uc_bounds", "dynuc", test/unit/prep_ext_case.jl), run through
  ppmain.mod L1-247, preppm.mod L1-212 and prep_ext.vda by GAMS 54.6.1,
  match on 159 symbols each (CI): PRC_RESID options 5 and 15, a year as the
  '0' value, the G_TLIFE run-down, NCAP_AFAC/NCAP_AFCS, ACT_FLO, the
  unit-commitment parameters, UC_FLOBET, COM_CSTBAL, FLO_ASHAR, RPC_CAPFLO,
  cost-neutral ILEDs (NCAP_BND 'N') and PRC_DYNUC with every side and
  option. GAMS confirmed how `SUM(COM_TYPE(CG(R)),1)` counts (G42, L71).
  Refused: STAGES, POWERFLO, WAVER YES (translated since, M1.5 change 13), %VINTOPT% 1 (translated since, M1.5 change 12), GR_VARGEN data, the
  ECB, MACRO, ETL, CLI, ABS and MCA extensions, and UC_ACTBET data (whether
  UC_FLOBET is DEFINED then depends on the DD files; lifted by change 47,
  17 Nov 2026). On OTUS9r the step
  takes about 3 min, OTCGEN 80 s.
- (7a) preppm.mod L218-252 (the twelve preshape.gms calls, PRC_MARK from
  FLO_MARK, DATAYEAR) and ppmain.mod L249-328 (RT_PP, DUR_MAX, EOHYEARS,
  EACHYEAR, PERIODYR, the commodity groups and RC, NRG_GMAP, PRC_CG,
  RPC_CAPFLO, the primary and shadow primary groups) match the prelv dump on
  the 39 symbols they settle (`preppm_shape_symbols`,
  `ppmain_topo_symbols`; DEM, PRC_CG, RPC_PG, UNCD7, RXX and the scratch Z,
  F, TRACKP are changed again later in the segment) on the five core models,
  reduce_off and as_run, and on demo12 in CI. No core model has data for
  the preshape parameters, NCAP_ICOM, NCAP_OCOM or NCAP_COM, a commodity
  group named like a commodity, a user PRC_SPG or a trade process with
  untraded PG commodities; FLO_MARK into PRC_MARK is TIMES-NZ's. Two crafted
  demo12 states ("shapes", "topology", test/unit/ppmain_topo_case.jl), run
  through unchanged copies of ppmain.mod L1-247 and L249-328, preppm.mod
  L1-212 and L218-252 and prep_ext.vda by GAMS 54.6.1, match on 192 symbols
  each (CI): every preshape.gms option (the default intra-period move, 1-5,
  2 without data, 11, 15, 1012, -1), rounding and EPS in the step, the
  group-integrity removal (L272-277), L301, a user and a material shadow
  group, and the capacity-related flows. GAMS confirmed that MOD keeps the
  sign of its first argument (G43). Refused: %VINTOPT% 1 (L245-251; translated since, M1.5 change 12). L253
  (`SET SUBT(T) / SET.T /`) is a compile-time data statement, in every dump.
- (7b) ppmain.mod L329-460 (the commodity and process timeslice levels:
  levels a region lacks, COM_TS/COM_TSL, RCS, RCS_COMTS, COM_OFF through
  pp_off.mod, RTC, RTCS_VARC, COM_PEAK/COM_PKTS, PRC_TS/PRC_TSL, storage
  (RP_SGS, PRC_MAP, RP_STG), the shadow levels (RPS_S1, RPS_S2, PRC_SGL),
  RPS_PRCTS, RP_PGFLO, RPC_STG, PRC_NSTTS, RPCS_VAR) matches the prelv dump
  on the 24 symbols it settles (`ppmain_tslvl_symbols`; COM_BNDPRD,
  TS_ARRAY, RXX, PRC_ACT, TRACKP, TRACKPC, F and Z are changed again later in
  the segment) on the five core models, reduce_off and as_run, and on demo12
  in CI. The core models reach WEEKLY levels (TIMES-NZ), peak timeslices
  given (OTCGEN, OTNYC, OTUS9r) and not (demo12), storage (TIMES-NZ, OTCGEN,
  OTNYC, OTUS9r) and SGS storage (OTUS9r). Two crafted demo12 states
  ("levels", "offpeak", test/unit/ppmain_tslvl_case.jl), run through
  unchanged copies of ppmain.mod L1-247 and L249-460, preppm.mod L1-212 and
  L218-252 and prep_ext.vda by GAMS 54.6.1, match on 217 symbols each (CI):
  a level moved up and one kept (the count rule of L336-337), user COM_TS
  and PRC_TS (the first timeslice sets the level, G30; timeslices removed or
  left out, RCS), COM_OFF ranges, COM_PKTS moved up and down, a group
  COM_PEAK, a peak commodity outside RC, and night storage at DAYNITE and
  ANNUAL with SGS and STS. GAMS confirmed how L380's nested loop domain
  matches labels (G44). On OTUS9r the step takes about 50-60 s.
- (8a) ppmain.mod L461-611 (lifetimes and lead times, refits, COEF_RPTI,
  VNT and RTP_CPTYR, capacity bounds, the periods without new capacity,
  RTP_VARA with PRC_AOFF, RTPC, RTPCS_OUT with PRC_FOFF, PRC_SIMV, RPC_PG,
  RP_STD, RPC_ACT, CHP, PRC_CAPACT, PRC_ACTFLO, RP_PGACT) matches the prelv
  dump on the 30 symbols it settles (`ppmain_life_symbols`; NCAP_TLIFE and
  PRC_ACTFLO are changed again by pp_prelv.vda, RVP only with TS_OFF data)
  on the five core models, reduce_off and as_run, and on demo12 in CI. The
  core models reach %CTST% **0 (demo12, TIMES-NZ, OTUS9r: G_ILEDNO -1) and
  empty (OTCGEN, OTNYC, with lead times), ALTOBJ 1 (demo12) and 0,
  lifetimes beyond AGE (TIMES-NZ), refits with PRC_RCAP (OTUS9r), capacity
  bounds (TIMES-NZ, OTCGEN, OTNYC, OTUS9r), STK (OTCGEN, OTNYC) and CHP
  (OTCGEN). Three crafted demo12 states ("life", "altobj", "validate",
  test/unit/ppmain_life_case.jl), run through unchanged copies of ppmain.mod
  L1-247 and L249-611, preppm.mod L1-212 and L218-252 and prep_ext.vda by
  GAMS 54.6.1, match on 233 symbols each (CI): short and EPS lifetimes,
  rounded and dropped lead times, past investment on a milestone (PHYR),
  refit options, every capacity-bound path, NCAP_BND FX EPS, PRC_AOFF,
  PRC_FOFF, a PG commodity flagged non-interpolated, OBJ LIN (the relaxed
  capacity transfer), %VALIDATE% and PRC_SIMV. The replay now sets %OBLONG%
  (OBJ MOD) as initmty.mod L427 does, so ppmain.mod L159 is checked there
  too. IFQ is 1 unless a region is named like a commodity type (prep_ext.vda
  L71), so the `IFQ<10` branch of L528 is the only one data can reach. On
  OTUS9r the step takes about 4 min, OTCGEN 100 s (not profiled).
- (8b) pp_prelv.vda (ppmain.mod L615, with pp_lvlfc.mod for FLO_FR) ends
  the prep -> prelv segment: from GAMS's prep dump through every translated
  step, TIMES.jl matches the prelv dump on every set and parameter (821;
  PUTOUT, PUTGRP and ERRLEV left out, open items) on the five core models,
  reduce_off and as_run, and on demo12 in CI. The core models reach
  NCAP_TLIFE for RESID (every model), the ACT_EFF filter of VDA_FLOP with
  KEEP_FLOF, ACT_FLO, RPC_AFLO and RP_XRED (OTUS9r, OTNYC), the VDA_FLOP
  groups, FLO_EMIS into FLO_SUM, IRE_FLOSUM (TIMES-NZ, OTCGEN) and FLO_EFF
  (OTCGEN's CHP), and the dummy imports out of TOP_IRE (every model). Two
  crafted demo12 states ("flofr", "groups", test/unit/pp_prelv_case.jl), run
  through unchanged copies of ppmain.mod L1-247 and L249-614, preppm.mod
  L1-212 and L218-252, prep_ext.vda and pp_prelv.vda by GAMS 54.6.1, match on
  246 symbols each (CI): FLO_FR copied, aggregated and inherited
  (pp_lvlfc.mod) with its 'N' fractions and RVPCSL, NCAP_CHPR 'N', the 'N'
  defaults of COM_BNDNET and COM_BNDPRD, IRE_BND (NE), FLO_SHAR of a storage
  process, %SHELL% ANSWER and the VDA_FLOP group paths. GAMS showed that
  `OPTION a < b` compares domains as declared, not through aliases (G45,
  refining G26). Refused: TS_OFF data (dynslite.vda, no core model has any)
  and %POWERFLO% YES. On OTCGEN the step takes about 2-2.5 min, OTUS9r
  3-3.5 min (not profiled). The every-symbol check found one slip in 8a's
  code, fixed here: F keeps an EPS (ppmain.mod L526-531).
- (9) ppmain.mod L616-682 starts the prelv -> ppm segment in two probe
  steps: pp_qafs (pp_qafs.mod, the FLO_SHAR checks) and ppmain_dflt (SHAPE
  and MULTI with filshape.gms and filparam.gms, the defaults, the
  capacity-only flows). At the ppm checkpoint they are compared on the 17-19
  symbols nothing later changes, PASS on the five core models, reduce_off
  and as_run, and on demo12 in CI. FLO_SHAR (pp_chp.mod, pp_lvlbr.mod),
  NCAP_CHPR and NCAP_BPME (pp_chp.mod, on CHP models), RTP_GRP, UC_CAPFLO,
  RPC_NOFLO, RPCS_VAR and the scratch change again before ppm, so a new
  replay check (scripts/m13_replay.jl) runs GAMS on ppmain.mod L616-682 from
  each core model's own prelv dump and compares every symbol the lines
  write (34) at L682 (PASS on the five core models, both variants), and
  lists the checks GAMS's QA log shows. The core models reach the sum of
  fixed shares (TIMES-NZ 28 groups, OTUS9r 24), the FX+UP auto-relaxation
  (OTNYC 50, OTUS9r 864), the STG_EFF default (OTCGEN, OTNYC, OTUS9r) and
  the CHP default (OTCGEN); none reaches FX with LO/UP, the FX+LO excess or
  a share outside its group, and none has SHAPE, MULTI, COM_ELASTX,
  NCAP_OCOM, NCAP_ICOM or RPC_NOFLO data. Three crafted demo12 states ("qafs", "dflt",
  "notgrp", test/unit/ppmain_dflt_case.jl) start from the prelv dump, so
  GAMS 54.6.1 runs only ppmain.mod L616-682 on them; they match on 34
  symbols each (CI). GAMS showed that a scalar `$`-condition in a loop
  domain is evaluated per member, so pp_qafs drops only the first share
  above the limit, and that `$` binds before NOT (G46); and that a `$IF`
  with nothing after its condition applies to the next line, as %SHARELAX%
  NO needs (G47). The steps take under a minute on OTUS9r.
- (10) ppmain.mod L683-797 is one probe step, ppmain_tsattr: the commodity
  attributes levelled to COM_TS (pp_lvlfc.mod, `lvlfc!`), COM_IE and
  COM_FR defaulted, COM_FR summed and normalised, RS_FR and RTCS_FR, the
  elastic demand steps, NCAP_AF levelled to PRC_TS (pp_lvlbr.mod,
  `lvlbr!`) and defaulted with PRC_TS, RPCS_VAR and RTPCS_OUT, and
  pp_lvlpk.mod. At the ppm checkpoint it is compared on the 15-18 symbols
  nothing later changes, among them RPCS_VAR, which change 9 left to the
  replay (NCAP_AF and PRC_TS without RP_STS, NCAP_PKCNT without CHP,
  RPC_PKC with %REDUCE% NO and no STG_SIFT): PASS on the five core models,
  reduce_off and as_run, and on demo12 in CI. DEM (L945), FLO_PKCOI (L808,
  L817), RTPCS_OUT (L1062, cleared at L1350) and RPC_PKF (pp_reduce.red
  L185, which follows its REDDONE label and so runs without REDUCE too)
  change again before ppm, so the replay check now runs ppmain.mod L616-797
  and compares every symbol the lines write (65) at L797: PASS on the five
  core models, both variants. GAMS's QA log shows the COM_FR normalisation
  on demo12 (2 commodities) and TIMES-NZ (16); NCAP_AFS (TIMES-NZ),
  OBJ_COMNT (TIMES-NZ, OTUS9r) and storage processes (all but demo12) are
  reached; no core model has an NCAP_AF bound conflict, nor COM_ELAST,
  COM_BPRICE, COM_BQTY, COM_PKFLX, OBJ_COMPD, PRC_PKAF or PRC_PKNO data.
  Three crafted demo12 states ("com", "af", "pk",
  test/unit/ppmain_tsattr_case.jl) cover those paths, 65 symbols each at
  L797 (CI). The replay showed two things the source does not make plain:
  the `IF(Z, ...)` that pp_lvlbr.mod L27 opens closes only at the end of
  L31, so a value below a target timeslice is neither inherited down nor
  levelled from (the indentation suggests otherwise; only the scratch Z
  showed it, as no such value has targets below it); and L729 divides for
  every timeslice, so an ANNUAL COM_FR of 0 stops GAMS even where COM_FR
  has no record (G48): a commodity with COM_FR needs it in every milestone.
  The step takes about 3 minutes on OTUS9r (2.1 million GAMS records
  compared; the gams_sort! of the large symbols dominates, not profiled).
- (11a) ppmain.mod L800-821 is the probe step ppmain_flo: the eight
  pp_lvlfc.mod calls for the flow attributes (FLO_COST, FLO_DELIV, FLO_SUB,
  FLO_TAX with %11 N, FLO_PKCOI, FLO_BDLVL twice, ACT_FLO with %11 0),
  for which `lvlfc!` became the general `pp_lvlfc!` (all its arguments
  but %6 S2; change 10's calls re-checked), the FLO_PKCOI default of 1, and
  pp_chp.mod. Change 11 is split in two (11a, 11b) like 6, 7 and 8. At the
  ppm checkpoint it is compared on the 13-14 symbols nothing later changes
  (NCAP_PKCNT, NCAP_CHPR and NCAP_BPME, which changes 9 and 10 left to the
  replay when CHP has members, are now among them): PASS on the five core
  models, reduce_off and as_run, and on demo12 in CI. The replay check now
  runs ppmain.mod L616-821 and compares 82 symbols at L821: PASS on the five
  core models, both variants. The core models reach FLO_DELIV (TIMES-NZ,
  OTUS9r), ACT_FLO (OTUS9r), the FLO_PKCOI default (all) and CHP with FX
  ratios and no NCAP_CDME (OTCGEN, 8 processes). Three crafted demo12 states
  ("flo", "chp", "chpnrg", test/unit/ppmain_flo_case.jl) cover the rest of
  pp_lvlfc.mod's arguments (the year-'0' flag of %11 N and its deletions, a
  year outside DATAYEAR, the group and commodity calls of FLO_BDLVL) and of
  pp_chp.mod (NCAP_CDME and NCAP_BPME, slopes below and above 1,
  back-pressure units through COM_LIM 'N', FX with LO, FLO_EFF, a
  one-commodity primary group, the share over NRG, NCAP_PKCNT), 82 symbols
  each at L821 (CI). pp_chp.mod L23 replaces PRC_ACT and L71 clears it,
  so PRC_ACT is empty after L821 until pp_reduce.red L10 sets it again.
  The step takes about 4 minutes on OTUS9r and 3 on OTCGEN (copying and
  sorting FLO_SUM and FLO_SHAR, not profiled).
- (11b) ppmain.mod L823-843 is the probe step ppmain_flofs: pp_lvlff.mod
  and pp_lvlfs.mod (FLO_FUNC and FLO_SUM levelled), FLO_SUM and IRE_FLOSUM
  from PRC_ACTFLO for the processes in RPC_ACT, pp_lvlbr.mod for FLO_SHAR
  (its general `lvlbr!` with %2 ',C,CG', %5 1, %6 0, %7 C,) and
  eqflomrk.mod with RPC_NOFLO. At the ppm checkpoint it is compared on the
  8-10 symbols nothing later changes (FLO_SUM only without VDA_EMCB,
  ppm_ext.vda L20; IRE_FLOSUM only without records at %PGPRIM%, ppmain.mod
  L924-926): PASS on the five core models, reduce_off and as_run, and on
  demo12 in CI. The replay check now runs ppmain.mod L616-843 and compares
  101 symbols at L843: PASS on the five core models, both variants. The
  core models reach FLO_FUNC and the FLO_SUM levelling (OTUS9r), the
  PRC_ACTFLO sums (all), FLO_SHAR below and above the flow timeslices (all)
  and PRC_MARK from FLO_MARK (TIMES-NZ). Two crafted demo12 states ("ffs",
  "mark", test/unit/ppmain_flofs_case.jl) cover the rest, 101 symbols each
  at L843 (CI). The replay confirmed that eqflomrk.mod L27's `T--ORD(T)`
  is the last milestone (G49). pp_lvlfs.mod L42 runs after L41 clears
  FSCKS and so does nothing, in GAMS as here. The step is slow on the large
  models: about 11-12 minutes on OTCGEN and 7.5 on OTUS9r (the FLO_SHAR
  and FLO_SUM levelling; to be profiled). Profiled: the time went to
  gams_sort! in the two gput! of FLO_SUM, which ranked the labels at every
  comparison; ranked once per key it gives the same order about 140 times
  faster (PR #35, separate).
- (12) ppmain.mod L846-933 is the probe step ppmain_ire: IRE_PRICE and
  IRE_FLOSUM levelled (pp_lvlfc.mod), IRE_FLO levelled (pp_lvlif.mod), the
  trade indicators, the marketplaces and their import commodities, links
  and IRE_FLO, RPC_EQIRE and RPC_MARKET IMP, RTPC of shut-down periods,
  RP_AIRE, IRE_FLOSUM of the activity moved to the PG commodities and the
  IRE_FLO defaults. At the ppm checkpoint it is compared on the 11 symbols
  nothing later changes: PASS on the five core models, reduce_off and
  as_run, and on demo12 in CI. The replay check now runs ppmain.mod L616-933
  and compares 112 symbols at L933: PASS on the five core models, both
  variants. Two crafted demo12 states ("ire", "dist",
  test/unit/ppmain_ire_case.jl) make REG1 a marketplace (two import
  commodities in REG2) and, in "dist", a distribution process, and level
  the trade attributes, 112 symbols each at L933 (CI). The replay needs
  %PGPRIM% as initmty.mod L138 sets it ("'ACT'", quoted, which COM holds as
  a member, L141), now set in scripts/ppmain_replay.jl.
- (13a) ppmain.mod L936-1001 is the probe step ppmain_bnd: the commodity
  subsets and COM_LIM defaults, the trade timeslice and commodity
  conversions (IRE_TSCVT; IRE_CCVT, its reverse from `OPTION RC_RC <
  IRE_CCVT`, which swaps the region and commodity pairs, G26), the five
  pp_lvlbd.mod calls and FLO_BND and ACT_BND from FLO_BDLVL; TIMES-MACRO and
  TIMES-MICRO (L962-963) refused. Change 13 is split in two (13a, 13b). At
  the ppm checkpoint it is compared on the 16-17 symbols nothing later
  changes (DEM, which change 10 left to the replay, among them; ACT_BND
  only with %REDUCE% NO): PASS on the five core models, reduce_off and
  as_run, and on demo12 in CI. The replay check now runs ppmain.mod
  L616-1001 (under $onMulti, as pp_lvlbd.mod declares BDVAL and TS_BD at
  each of its five inclusions) and compares 126 symbols at L1001: PASS on
  the five core models, both variants. One crafted demo12 state ("bnd",
  test/unit/ppmain_bnd_case.jl) covers the aggregation of pp_lvlbd.mod
  (sums, FX where LO and UP meet, a value at the target and below, an UP
  not covering the target, negative bounds), the rate bounds and the
  reverse conversion, 126 symbols at L1001 (CI). With the faster
  gams_sort! (PR #35) the replayed chain ppmain.mod L616-1001 takes 32 s in
  TIMES.jl on OTUS9r, GAMS 60 s (it took 17 minutes before).
- (13b) ppmain.mod L1003-1056 is the probe step ppmain_cum: the
  cumulative bounds moved from BOH and EOH to the first and last years
  (`BOHYEAR+BEOH(BOHYEAR)` leads along BOHYEAR: BOH is 1960, EOH 2200 in
  the suite), UC_CUMACT and ACT_CUM as flows of %PGPRIM%, RPC_CUMFLO and
  RC_CUMCOM, and the commodities on the RHS of the balance (RC_AGP,
  RTC_NET, RTC_PRD, the COM_CSTNET and COM_CSTPRD flags at year '0' and
  the last timeslice). At the ppm checkpoint it is compared on the 15
  symbols nothing later changes (RHS_COMBAL and RHS_COMPRD are changed
  again at L1067 and L1209-1226): PASS on the five core models, reduce_off
  and as_run, and on demo12 in CI. The replay check now runs ppmain.mod
  L616-1056 and compares 140 symbols at L1056: PASS on the five core
  models, both variants. The core models reach ACT_CUM up to EOH (demo12)
  and COM_AGG; two crafted demo12 states ("cum", "lin",
  test/unit/ppmain_cum_case.jl) cover the other cumulative bounds, the cost
  flags and the bound checks of L1051 and L1055 (CI).
- (14) ppmain.mod L1058-1099 is the probe step ppmain_stg: RTPCS_OUT of the
  storage flows, the demand-sifting storages (TRACKPC from STG_SIFT,
  RPC_SPG, RPC_STGN, RPC_LS, STG_SIFT levelled to the sifting level,
  ACT_TIME), the flexible storages (RPS_STG, RP_STS, PRC_TS, PRC_STGTSS,
  STG_LOSS, RP_STL, NCAP_AF), STG_LOSS and STG_SIFT levelled (pp_lvlfc.mod,
  now with %6 S2) and STG_LOSS converted to year fractions. At the ppm
  checkpoint it is compared on the 12-13 symbols nothing later changes
  (NCAP_AF and PRC_TS, which change 10 compared only without RP_STS, now
  always; RPC_PKC with %REDUCE% NO): PASS on the five core models,
  reduce_off and as_run, and on demo12 in CI. The replay check now runs
  ppmain.mod L616-1099 and compares 151 symbols at L1099: PASS on the five
  core models, both variants. The core models reach demand sifting
  (TIMES-NZ), a flexible storage (OTNYC) and STG_LOSS (OTCGEN); a crafted
  demo12 state ("stg", test/unit/ppmain_stg_case.jl) makes a flexible
  stockpile storage, 151 symbols at L1099 (CI).
- (15a) ppmain.mod L1101-1179 with prepxtra.mod UCINT (L61-77) is the
  probe step ppmain_uc: the year specifications through %DFLBL% (UC_T_SUM
  filled in between, UC_T_EACH/UC_T_SUCC on every milestone, years moved to
  their milestones), UC_RHSRTS levelled to the UC timeslice levels (UC_TSL,
  UC_DS, R_UC), the obsolete UC_RHSS/UC_RHSRS, the UC_R_EACH/UC_R_SUM,
  UC_TS_EACH/UC_TS_SUM and UC_T_EACH/UC_T_SUM defaults, the cumulative and
  dynamic UCs (UC_ATTR, UC_DYNDIR, UC_T_SUCC), RS_PREV and G_UDS. Change 15
  is split in two like 11 and 13: 15b is L1181-1226 with pp_lvlus.mod. At
  the ppm checkpoint 15a is compared on the 13-15 symbols nothing later
  changes (UC_R_EACH and UC_R_SUM only without UC_DYNBND, which equcrtp.vda
  PPM_EXT changes them under; OTUS9r has UC_DYNBND): PASS on the five core
  models, reduce_off and as_run, and on demo12 in CI. The replay check now
  runs ppmain.mod L616-1179 and compares 172 symbols at L1179: PASS on the
  five core models, both variants. The core models reach dynamic UCs
  (TIMES-NZ, OTCGEN, OTNYC), UC_T_SUCC (TIMES-NZ, OTCGEN, OTUS9r) and
  UC_R_SUM (TIMES-NZ, OTUS9r); none has a UC timeslice level (UC_TSL) or a
  %DFLBL% year. A crafted demo12 state ("uc", test/unit/ppmain_uc_case.jl)
  covers those, the obsolete UC_RHSS, the cost-attribute mapping and the
  CUMSUM/SYNC/ANNUL attributes, 172 symbols at L1179 (CI). The UC_T_SUCC
  year given off a milestone (2012) is kept beside the milestone added for
  it (2010), as GAMS keeps it.
- (15b) ppmain.mod L1181-1226 with pp_lvlus.mod is the probe step
  ppmain_ucmap: the UC group maps (UC_MAP_FLO, UC_MAP_IRE, UC_QAFLO for the
  trade processes in UC_FLO and the other processes in UC_IRE, UC_CAPFLO,
  UC_GMAP_C, UC_GMAP_P through UC_JMAP), the dynamic attributes of COMCON
  groups, RTP_VARP for UC capacities, RHS_COMBAL and RHS_COMPRD for UC
  commodities, UC_ACT, UC_FLO, UC_IRE and UC_COM levelled to the process
  and commodity timeslices (pp_lvlus.mod: aggregated where the UC is finer
  than the finest level of the process or commodity, inherited where it is
  coarser, ANNUAL copied down), and RCS_COMBAL/RCS_COMPRD. pp_lvlus.mod
  carries the scalar F from one record to the next and from one call to
  the next (L17 compares with the F the previous record left), so the
  translation keeps F as running state, in GAMS's loop order. UC_JMAP is
  not empty on entry: with UC_DYNBND, equcrtp.vda INIT_EXT L59 left its
  J='1' tuples there, and L1198-1200 add to them, so UC_GMAP_P (L1201) also
  maps the processes of the dynamic UC bounds (OTUS9r: 1,693 tuples; the
  replay found this). At the ppm
  checkpoint it is compared on the 10-17 symbols nothing later changes
  (UC_GMAP_P, UC_ON, UC_ACT and UC_COM only without UC_DYNBND, which
  equcrtp.vda PPM_EXT changes them under; RHS_COMPRD only with %REDUCE% NO,
  pp_reduce.red L161; RHS_COMBAL and RCS_COMBAL only without GR_VARGEN,
  resloadc.vda): PASS on the five core models, reduce_off and as_run, and
  on demo12 in CI. The replay check now runs ppmain.mod L616-1226 and
  compares 185 symbols at L1226: PASS on the five core models, both
  variants. The core models level UC_ACT (TIMES-NZ, OTUS9r), UC_FLO (all),
  UC_IRE (OTNYC, OTUS9r) and UC_COM (OTCGEN, OTNYC, OTUS9r). A crafted
  demo12 state ("ucmap", test/unit/ppmain_ucmap_case.jl) covers
  aggregation, inheritance and the ANNUAL copy for all four attributes, both
  UC_QAFLO checks, a COMCON group and UC_DYNBND, 185 symbols at L1226 (CI).
  Not reached by any model: L17's true branch (a group already marked OUT
  meeting a timeslice finer than F), which needs a timeslice level between
  the UC's and the process's own that no suite model has.
- (16) ppmain.mod L1228-1333 is the probe step ppmain_blend: the blending
  block. No suite model has blending data (BL_TYPE, OPR), so it is refused
  (UnportedError) when BL_TYPE or OPR has data. Without them every statement
  but one acts on an empty set: BLE_SPE comes from BL_TYPE and the other
  BLE_* sets, BL_UNIT, BLE_BAL and RU_CVT follow from it; BLE_INP is only
  declared (its assignments are comments), so PEAKDA_BL is never written;
  RU_FEQ runs over OPR. The one that acts, the REFUNIT default (L1251), is
  translated. At the ppm checkpoint it is compared on the 13 symbols the
  block writes: PASS on the five core models, reduce_off and as_run, and on
  demo12 in CI. The replay check now runs ppmain.mod L616-1333 and compares
  198 symbols at L1333: PASS on the five core models, both variants. A
  crafted demo12 state ("blend") keeps a given REFUNIT (CI). Change 37
  (14 Nov 2026) translates the whole block; the refusal is gone.
- (17a) ppmain.mod L1336-1357 with pp_reduce.red is the probe step
  ppmain_reduce: RVP and RTP_VARA, then pp_reduce.red in its three modes
  (%REDUCE% NO stops after L11; any other value, unset included, after L56;
  YES runs it all: PRC_CAP, PRC_ACT, the emission flows substituted, the
  flows substituted by the activity, NO_ACT, the FLO_FUNC/FLO_SUM
  substitution, the processes turned off by zero activity bounds, the
  single producers and consumers, RTP_VARA), then RTPCS_VARF and
  RTP_VINTYR. Change 17 is split like 11, 13 and 15: 17b is cal_red.red,
  checked on the matrix. Refused: %ETL% YES with REDUCE YES (L43, SEG),
  dynslite.vda (L188, as in 8b) and %MACRO% YES (L1354). RP_AFB is a
  parameter, so `OPTION RP_AFB < NCAP_AF` stores the number of NCAP_AF
  records (G31). At the ppm checkpoint it is compared on the 18 symbols
  nothing later changes (ppm_ext.vda, change 18, changes PRC_ACT, RP_AFB,
  FS_EMIS, RPC_EMIS, NO_ACT, RP_XRED, RPCG_PTRAN, RPC_FFUNC, RPCC_FFUNC,
  RTPS_BD and RVP): PASS on the five core models, reduce_off (%REDUCE% NO)
  and as_run (%REDUCE% YES), and on demo12 in CI. RPC_PKF, ACT_BND and
  RHS_COMPRD, which earlier steps compared only without the reduction, are
  now compared in both variants. The replay check now runs ppmain.mod
  L616-1350 and compares 216 symbols at L1350 (L1351-1357 are the refused
  MACRO and the log file): PASS on the five core models, both variants. Two
  crafted demo12 states cover %REDUCE% YES with zero activity bounds
  ("yes") and %REDUCE% unset ("mid"), 216 symbols each (CI). In demo12 the
  dummy imports (IMPNRGZ) produce every commodity, so no commodity has a
  single producer and RTCS_SING ends empty.
- (18a) ppm_ext.dsc and ppm_ext.vda L11-58 with pp_actef.vda LVL are the
  probe step ppm_ext_actef: RP_UPL and RP_PL (ramping, partial loads), the
  FLO_SUMs of the VDA_EMCB emissions, the auxiliary flows that may be
  replaced (TRACKPG, FS_EMIT), ACT_EFF moved from ACT to the shadow group,
  the ACT_EFF groups (RPG_ACE, RPG_PACE, the singleton groups RPG_1ACE),
  ACT_EFF levelled to the process timeslices (UNCD7, the pp_lvlbr.mod
  average) and copied down from ANNUAL. Change 18 is split like 11, 13, 15
  and 17: 18b is ppm_ext.vda L59-169 with equcrtp.vda PPM_EXT, and ends the
  segment with the all-symbols check. ppm_ext.dsc exits (%DSC% NO: discrete
  capacities are refused at init_ext.dsc), and resloadc.vda (GR_VARGEN) is
  refused as at prep_ext.vda L38. `SQRT(ABS(EPS))` is EPS (G50). At the ppm
  checkpoint it is compared on the 20 symbols nothing later changes: PASS
  on the five core models, both variants, and on demo12 in CI. The replay
  check now runs ppmain.mod L616-1357 and ppm_ext.vda L11-58
  (`ppm_ext_replay`: the ppm_ext lines in a second file included as
  `VDA mod`, as main_ext.mod does) and compares 229 symbols at L58: PASS on
  the five core models, both variants (OTNYC has ACT_EFF below ANNUAL and
  on primary-group commodities, so the levelling and RPG_PACE are reached
  on a core model). Two crafted demo12 states ("ace": ACT_EFF below the
  process level, on a primary-group commodity and EPS on a shadow-group
  commodity, a VDA_FLOP record at prelv; "upl": ACT_UPS, ACT_LOSPL and
  NORTS) cover the rest, 229 symbols each (CI). pp_actef.vda L22 (SQRT of
  ACT_EFF on a shadow-group commodity) is unreachable in v4.9.7: it needs an
  RPG_ACE record whose group is a shadow-group commodity, which no line
  writes. NORTS on a milestone also zeroes COM_FR there (ppmain.mod L720),
  so the "upl" case sets it on a past vintage: on a milestone demo12's
  COM_FR stops GAMS with a division by EPS (G48).
- (18b) ppm_ext.vda L59-169 with equcrtp.vda PPM_EXT is the probe step
  ppm_ext, the last of the prelv -> ppm segment: the FLO_FUNCX shape
  indexes of the shadow group (L61-65), the ACT_EFF flows kept from the
  reduction (L67-75), the singleton ACT_EFF flows into RPC_FFUNC
  (L86-101), the commodity availabilities (NCAP_AFC and NCAP_AFCS levelled
  and split, RTPS_BD, RPS_CAFLAC, RPG_AFCX, PRC_SC, RP_STL, L104-142), the
  automatic NCAP_AFCS of ECT CHPs (L145-156), the NCAP_AFX and NCAP_AFM
  options (L159-164) and the dynamic UCs taken out of the standard UCs
  (equcrtp.vda L64-71). Refused: RP_FFSGG (L76-83, the stochastic
  extension) and dynslite.vda (L169, %DYNTS% YES with TS_OFF data).
  `OPTION VDA_CEH < NCAP_CEH` (L156) has the same domains on both sides, so
  it copies the values (G34), not the counts a projection gives (G31). It
  ends the segment, so it is compared on every set and parameter of the
  prelv dump at ppm (the QA scalars PUTOUT, PUTGRP, ERRLEV left out, as at
  the other segment ends): PASS on the five core models, both variants, and
  on demo12 in CI (821 symbols). With it the four segments input -> init ->
  prep -> prelv -> ppm all match GAMS at 1e-9, each from GAMS's state at
  its start. The replay check now runs ppmain.mod L616-1357 and the whole
  of ppm_ext.vda; GAMS runs five crafted demo12 states to the end of
  ppm_ext.vda: "ace" and "upl" (18a), "chp" (an ECT CHP: NCAP_CEH 2 on
  ELCTEGAS00), "afx" (NCAP_AFX and NCAP_AFM options) and "funcx"
  (FLO_FUNCX shape indexes), all PASS (CI).
- (17b) cal_red.red, the flow term of every equation under %REDUCE% YES
  (`cal_red!` in src/model/cal_red.jl; `cal_nored!` hands over to it, so
  every translated equation that takes `%cal_red%` uses it), with
  cal_fflo.mod's REDUCE path (L35-50, the balance and peak equations:
  processes without vintages at V = T, vintaged ones summed over
  RTP_VNTBYR) and bnd_flo.mod L34-39 (the bounds of a flow the activity
  replaces moved to VAR_ACT). %2 = COM is an alias of COM, so the SUM over
  RPC_ACT(R,P,%2) skips the ACTCG members pp_reduce.red L87 adds (G27).
  scripts/m11_probe.jl takes `--variant as_run` and sets REDUCE from the run
  file. Checked on the matrix (layer 2) and the optimum (layer 3): demo12
  as_run (REDUCE YES: 253 flows substituted by the activity, 237 by
  ACT_FLO, 92 emission flows whose source is such a flow, two vintaged
  processes) PASS, 3,233 rows, 4,485 columns, 18,375 nonzeros, the objective
  of CPLEX and HiGHS at 1e-6, now a CI fixture (`demo12_red`). The other
  core models need equation families M1.1 left untranslated (EQ_FLOMRK,
  EQ_STGIPS, the dynamic-RHS and VDA dynamic UCs, EQ_SLSIFT), in both
  variants, so they have no layer 2 yet. Not reached by demo12: the bounds
  moved to VAR_ACT (bnd_flo.mod L37-39, no FLO_BND on a reduced flow) and
  an emission whose source flow the activity replaces; translated as
  written.
- (17c) The two paths demo12 does not reach, on a crafted case (James, 5 Nov
  2026): TIMES_Demo-demo12_red17b (`reference/crafted.toml`, files in
  `reference/dd/demo12_red17b/`) adds VDA_EMCB OIL->INDCO2 and four FLO_BND
  records on REFEOIL00's OIL input, the activity flow of a process without
  vintages. Under REDUCE that gives FS_EMIT(REFEOIL00, INDCO2, INDCO2, OIL)
  with an RPC_ACT source (cal_red.red L37-38) and VAR_ACT bounds by
  bnd_flo.mod L37-39: LO by MAX (9000), UP by MIN below (12000) and above
  (the ACT_BND 19584.21 kept) the bound already set, FX (10436.1); with
  REDUCE off, VAR_FLO bounds (L25-27). Reference made with GAMS 54.6.1
  (CPLEX and HiGHS, both variants, OK); layer 2 PASS (as_run 3,233 rows,
  4,485 columns, 18,387 nonzeros; reduce_off 8,695 rows, 9,669 columns,
  31,403 nonzeros) and layer 3 PASS (CPLEX and HiGHS); the M1.3 chain from
  the input dump PASS on both variants. Now CI fixtures (`demo12_red17b`,
  `demo12_red17b_off`). The case found one bug in M1.1 code: the
  EQ(l)_FLOBND completeness check (`untranslated_families`) used an
  undefined `rtp_vara`, reached for the first time by FLO_BND data; fixed.

- (0) The pre-solve run's dumps lack the report-only symbols (the reports are
  skipped at maindrv.mod L114), so the checkpoint `ppm/` has fewer symbols
  than the solve run's; on demo12 the 824 sets and parameters both hold are
  equal at 1e-9 (GAMS 54.6.1, cloud, against the licensed GAMS 52.1.0
  reference of 21 Oct).
- (0) `execute_unload` without a symbol list writes every symbol of the
  compiled program, so the input dump also holds symbols declared later in
  the source, with their compile-time data.

### Change 27b-2, 13 Nov 2026

- **Where the IREAUX terms go.** powerflo.vda DECL sets %IREAUXBAL% to `$BATINCLUDE powerflo.vda
  IREAUX` (L221); cal_ire.mod L30 appends its own %2 and %5, and powerflo.vda L11 jumps to the
  label `IREAUX%2%5`. Of the five calls, only two reach terms: eqcombal.mod L84 (`EXP IN`, label
  IREAUXIN, `%MX%` = `COM_IE(R,T,C,S)*`, inside the consumption bracket) and eqpeak.mod L31
  (`IMP OUT` with %5 = '-', label IREAUXOUT-, `%MX%` = `-`). IREAUXOUT and IREAUXIN- are labels
  on the file's last lines (L461-462), so eqcombal.mod L39 and eqpeak.mod L32 and L68 add nothing.
- **demo12 cannot reach EQ_GR_DEMALL.** With one grid node per region, the node with the largest
  demand fraction is the only one; L160 removes its GR_DEMFR, L162 then leaves GR_ADO empty, and
  the row's `$GR_DEMFR(R,T,C,S)` holds nowhere. JRC-EU-TIMES has several nodes but its model is not
  generated yet (its chain stops at coef_obj.mod L31-32, ANNCOST LEV). New crafted case
  demo12_pfd: an intra-regional line from ELC to TRAELC in REG1 with a reactance makes TRAELC a
  second node; with sectoral fractions at both nodes, TRAELC gets GR_ADO and 24 EQ_GR_DEMALL rows.
  The 27a-2 preprocessing with two nodes in a region passes the chain from the input dump (both
  variants), its first check.
- **The non-ADO branch of EQ_GR_DEMALL** (L336-338) needs a row whose node is not GR_ADO, that
  is a node that kept GR_DEMFR as the largest: only GR_DEMFR given as data does that (L107, L131),
  which the main block refuses. Translated, not reached; it is checked when GR_DEMFR data is.
- **The model-stage refusal.** `powerflo_model_unported` had reused the main block's test for
  GR_DEMFR data, which after preprocessing holds the computed fractions. It now tests only what
  the equations would need untranslated (PTDF, gas grids).
- Result: demo12_pfa (8,743 and 3,281 rows) and demo12_pfd (8,911 and 3,401 rows) pass layers 2
  and 3 in both variants against GAMS 54.6.1 with CPLEX and HiGHS; demo12_pfd is a public fixture.

### Change 23 follow-up (#68), 13 Nov 2026

- demo12_flomrk reaches only the import term of EQ(l)_FLOMRK. New crafted case demo12_mrkx:
  negative market shares (PRC_MARK <= 0, so %SIGI% holds) on REG1's electricity link to REG2
  (UP) and REG2's electricity export EXPELC1 (LO), and an IRE_FLOSUM input on REG1's exports,
  reach the export term `-(VAR_IRE(...,'EXP')%IRED%)*(1+IRE_FLOSUM(R,T,P,C,S,'EXP',C,'IN'))`
  (eqflomrk.mod L83-88). GAMS 54.6.1 makes 8 rows (4
  EQG on EXPELC1, 4 EQL on the link); TIMES.jl's model passes layers 2 and 3 in both variants
  (8,703 and 3,241 rows) with no code change.

### Change 25-4 follow-up, 14 Nov 2026: bnd_cum.mod L12-20 and L27-38

- bnd_cum.mod changes FLO_CUM, COM_CUM and RC_CUMCOM before it sets the bounds of VAR_CUMFLO
  and VAR_CUMCOM, and the pre-solve dump holds the changed data. `bnd_data!` did not write these
  changes back; it refused FX, N and negative records and left the rest as read. Two statements
  act without any such record: L38 gives a
  range with no lower bound a lower bound of -INF when an annual COM_BNDNET or COM_BNDPRD lower
  bound of the commodity is negative (a range that a UC_CUMCOM user constraint creates has no
  bound at all), and L31 takes a range that starts after the last milestone year out of
  RC_CUMCOM, which `eq_cumcom!` reads. On the chain route such a model lacked COM_CUM records
  at presolve and kept an EQ_CUMNET/EQ_CUMPRD row GAMS does not make.
- Now `bnd_data!` applies L12-20 (`bnd_cum_flo`) and L27-38 (`bnd_cum_com`) and stores
  FLO_CUM, COM_CUM and RC_CUMCOM; the refusal is gone. `bnd_cum!` (bndmain.jl) takes the bounds
  from the tables as stored (L23-24, L39-40) instead of applying the statements again: with an
  N record a second pass is not idempotent. L13 and L27 copy the N value of the range to
  %EOTIME% over the lead kept under 'EOH' (FLO_CUM) or '0' (COM_CUM), and after the first pass
  that value is the factor MIN(0,ABS(MULTI(JJ,MIYR_L))-1), no longer a lead. GAMS's pre-solve
  dump holds the tables after one pass, so the model built from it was affected in the same way.
- New crafted case demo12_cumc (demo12 + cumc.dd): UC_CUMCOM constraints on REG1's and REG2's
  cumulative net TOTCO2, REG1's with a negative annual lower bound (L38: -INF; REG2: none);
  COM_CUMPRD FX (L30); a COM_CUMNET range 2060-2070 (L31: EPS bounds, out of RC_CUMCOM);
  COM_CUMNET and FLO_CUM to EOH with N = 2 and MULTI('2','2050') = 0.8 (L13-14, L19-20, L27-28,
  L34-35: the factor -0.2, so the bounds are scaled by 0.8); FLO_CUM FX (L16) and a negative
  LO (L12: ignored). GAMS 54.6.1 with CPLEX and HiGHS, both variants optimal (8,721 and 3,259
  rows).
- Result: the step probe passes all 70 steps on demo12_cumc; the chain from the DD files
  (`m13_gate.jl --from-dd --solve`) passes every checkpoint, the QA log, layer 2 and the HiGHS
  objective against CPLEX in both variants (relative difference under 1e-14); the model from
  GAMS's pre-solve dump passes layers 2 and 3 with CPLEX and HiGHS in both variants.
  demo12_cumc is a public fixture, a variant fixture (input -> ppm), a DD-file compile case and
  the case of test/unit/test_bnd_cum.jl (ppm -> pre-solve on every symbol, each branch, and the
  model from that state against GAMS's matrix).

### Change 28, 14 Nov 2026: eqashar.vda L16-33 and the exchange and storage branches of EQ(l)_ASHAR

- FLO_ASHAR is an internal parameter (init_ext.vda L43-44): a model gives FLO_SHAR, and GAMS
  moves a record to FLO_ASHAR when its commodity is not in the group or not a flow of the
  process (prep_ext.vda L78), or when the process is an exchange or storage process
  (pp_prelv.vda L96). TIMES.jl made those moves already and then stopped: `coef_ext!` refused
  any model with FLO_ASHAR records (eqashar.vda L16-33 was not translated), and `eq_ashar!`
  refused the rows of exchange and storage processes.
- Now `eqashar_prep!` (src/ext/vda/eqashar.jl, called by `coef_ext!` at coef_ext.vda L79)
  translates L16-33: the EPS FLO_SHAR record at year '0' of each group (L17); a commodity
  against itself (L21-23: RPCG_ASHAR -1, the share moved to the commodity's type, the diagonal
  deleted); RP_PGFLO for standard processes without an activity variable (L24); RPCG_ASHAR at
  the timeslices of the flow variable (L25), of a storage process (L26) and of the commodity's
  level when it is not a flow of the process (L28-30); and the levelling of FLO_ASHAR to the
  RPS_S2 timeslices with pp_lvlfc.mod (L33), with the scratch it leaves (CG_GRP, UNCD7,
  TS_ARRAY, Z).
- `eq_ashar!` now has the exchange branch (L56-65: an ANNUAL share of an exchange process
  against the flows of the reference group in every region, or against all its imports or
  exports with the groups IMP and EXP, or against its activity) and the storage terms (L51: the
  activity times EXP(-|STG_LOSS|/2); L75-76: VAR_SOUT over PRC_ACTFLO). The three refusals are
  gone (`coef_ext_unported`, `eq_ashar!`, and the two notes of `generate!`).
- New crafted case demo12_ashar (demo12 + ashar.dd): shares of a commodity against a commodity
  and against a user group; against the activity with seasonal values on DAYNITE, SEASON and
  ANNUAL processes (levelled down, inherited, left, aggregated) and on an RP_PGFLO process;
  on exchange processes against the activity, against the reference group IMP in both regions
  and against the commodity itself; a commodity that is not a flow of the process; the output
  of a storage process (ASTGELC, added) against its activity. GAMS 54.6.1 with CPLEX and HiGHS,
  both variants optimal (8,807 and 3,321 rows; 64 ASHAR rows in each).
- Not reached by the case: L24 (demo12's only process without an activity variable is an
  exchange process) and a first index 'ACT' (L28-30, L73-74), which FLO_SHAR input cannot give
  (its third index is a commodity). Both are translated as written.
- Result: the step probe passes all 70 steps on demo12_ashar; the chain from the DD files
  (`m13_gate.jl --from-dd --solve`) passes every checkpoint, the QA log, layer 2 and the HiGHS
  objective against CPLEX in both variants (relative difference under 1e-14); the model from
  GAMS's pre-solve dump passes layers 2 and 3 with CPLEX and HiGHS in both variants.
  demo12_ashar is a public fixture, a variant fixture (input -> ppm), a DD-file compile case
  and the case of test/unit/test_ashar.jl (ppm -> pre-solve on every symbol, each branch, and
  the model from that state against GAMS's matrix).

### Change 29, 14 Nov 2026: coef_obj.mod L31-32, ANNCOST LEV

- The two lines: `$IFI '%ANNCOST%'==LEV ACL=MINYR; MINYR=MIYR_V1; RPT_OPT('OBJ','2')=1;` and
  `$IFI '%ANNCOST%%CTST%'==LEV MINYR=ACL;`. The second holds only when %CTST% is empty (OBJ AUTO
  or STD without OBLONG; initmty.mod L426-430), and then puts MINYR back. With OBJ MOD, ALT or
  LIN, or with OBLONG, MINYR stays MIYR_V1: Y_EOH (L33) starts one year later than without the
  switch, and eqobjinv.mod L86 (OBJ_PASTI) reads the new MINYR, so the objective changes.
  ppm_ext.mlf L8 sets MINYR the same way, but only under MACRO MLF, which is refused.
- ACL and RPT_OPT('OBJ','2') are read by the reports only (cost_ann.rpt L16, L26, L90;
  rpt_obj.rpt L127; the levelised annual costs, M1.6). They are state at the coef and pre-solve
  checkpoints, so they are set now. The other ANNCOST lines are reporting (cost_ann.rpt
  L165-167, wrtbprice.mod L30) or MACRO (eqobjann.tm L69).
- `coef_obj!` translates the two lines where they stand, between Y, YK (L29-30, the old MINYR)
  and Y_EOH (L33, the new one), and no longer refuses the switch.
- Two crafted cases, both demo12 with only its run file changed: demo12_lev (ANNCOST LEV; demo12
  runs with OBJ MOD, so %CTST% is '**0') and demo12_levstd (OBJ AUTO and ANNCOST LEV; %CTST% is
  empty). GAMS 54.6.1 with CPLEX and HiGHS, both variants optimal. demo12_lev: MINYR 2005, ACL
  2004, 48 years in Y_EOH (49 without the switch), objective 23,957,430.74 against demo12's
  23,960,685.74. demo12_levstd: MINYR 2004, ACL 2004, 49 years in Y_EOH.
- Result: the step probe passes all 70 steps on both cases; the chain from the DD files
  (`m13_gate.jl --from-dd --solve`) passes every checkpoint, the QA log, layer 2 and the HiGHS
  objective against CPLEX in both variants of both cases (relative difference under 1e-14); the
  model from GAMS's pre-solve dump passes layers 2 and 3 with CPLEX and HiGHS. Both cases are
  public fixtures, variant fixtures (input -> ppm), DD-file compile cases and the cases of
  test/unit/test_anncost.jl (ppm -> pre-solve on every symbol, the two lines, and the model from
  that state against GAMS's matrix).
- JRC-EU-TIMES sets this switch (change 27b-2 above: its chain stopped here), so its chain now
  goes on past coef_obj.mod; how far is for the next local run (verdicts only).

### Change 30, 14 Nov 2026: stepped (myopic) runs before solve.stp

- A stepped run (`$SET TIMESTEP n`; initmty.mod L446 and maindrv.mod L38 set `%STEPPED%` to `+`)
  solves the horizon in steps of n years, each with the earlier periods fixed to their levels.
  TIMES.jl refused it at the coefficient stage (`coef_alt.lin` L81). This change translates what
  such a run does differently before solve.stp starts; the stepped solve itself is M1.5.
- coef_alt.lin L81, `$IF SET TIMESTEP $GOTO DONE`: L83-86 are skipped, so RTP_CAPVL is not
  computed (it stays empty). L65-80 (R_DF, RB, COEF_CPT) run as in any run with a non-empty
  %CTST%. The STP label (L134-158) is called inside each step (solve.stp L124): M1.5.
- eqobsalv.mod L23-25: `$IF SET TIMESTEP OPTION CLEAR=OBJ_SUMS,CLEAR=OBJ_SUMS3,CLEAR=SALV_INV,
  CLEAR=OBJSCC;` and, under `%STEPPED%==+` in the eqmain.mod call, `$GOTO EQUA`: the salvage
  preparation (L26-82) is skipped, since each step runs it (solve.stp L127). `eqobsalv_prep!`
  leaves the four symbols and the ones L13-17 declare (SALV_DEC, OBJ_SALI, OBJ_DCEOH) empty.
- `stepped(tm)` (src/coef/coef_alt.jl) is `$IF SET TIMESTEP`. The refusal moves to where the
  stepped solve starts: `untranslated_families` lists "(stepped run)" (maindrv.mod L38-40: every
  `%R_T%` equation is generated for SUBT, the periods of one step; L109-113: solve.stp), so
  `generate!` refuses the run, and `bounds_unported` refuses the bounds under TIMESTEP.
- **The pre-solve dump of a stepped run is not a pre-solve state.** With SOLVE_NOW=NO, GAMS
  still goes through the loop of solve.stp, every step without a solve (maindrv.mod L113 comes
  before the SOLVE_NOW exit, L114). The dump holds the state after the last step: 27 symbols
  differ from the state before the loop (YR_V1, YR_VL, MY_FYEAR, G_OVERLAP, F, Z, SUBT,
  BACKWARD, RT_PP, NO_RT, RTC_NET, RTC_PRD, RVT, UC_RN, R_UC, RTP_CAPYR, STP_UCT, UNCD1, UC_BND,
  NO_RVP, FIL, PRESOL, YK1, OBJ_SUMS, SALV_INV, OBJSCC, OBJ_DCEOH; each traced to its line of
  solve.stp, clearsol.stp, coef_alt.lin STP or eqobsalv.mod in `STEPPED_LOOP_SYMBOLS`,
  scripts/m13_gate.jl).
- **Harness 0.3.3, the `equ` checkpoint.** `reference/gams/equ_ext.tjlref` dumps every symbol
  after eqmain.mod and the extensions' equ_ext (maindrv.mod L79-80), in stepped runs only
  (`$IF SET STEPPED`), with the other checkpoints (`--only presolve`; no solve, so the demo
  licence is enough). It is the state the stepped solve starts from. The chain
  (`m13_gate.jl`) compares a stepped run at `equ` on every symbol, then at the pre-solve dump
  less the 27 symbols above, and ends before the model. References of other runs do not change.
- GAMS 54.6.1 on demo12_step (TIMESTEP 20, the case of M1.4 change 7), reduce_off, CPLEX, for
  the stepped solve to come: step 1 has 5,921 rows, 6,717 columns and 20,736 nonzeros and ends
  at 12,397,965.9863; step 2 has 2,975, 4,421 and 12,438 and ends at 20,325,417.7629; step 3
  has 1,380, 3,179 and 6,930 and ends at 23,960,685.7370, demo12's own objective. The CONVERT
  export (`matrix/`) is the third step's model.
- Result, both variants of demo12_step, from the input dump and from the DD files: `init/`,
  `prep/`, `prelv/` and `ppm/` PASS (833 symbols), `coef/` PASS (958 symbols from the input
  dump, 833 from the DD files), `equ/` PASS (833
  symbols; 109,899 GAMS records in reduce_off and 103,264 as run), the pre-solve dump PASS (806
  symbols), both QA logs identical. CI: test/unit/test_stepped.jl (ppm -> equ on every symbol,
  the two translated places, the refusal), the variant fixture (input -> ppm; the refusal on
  the `equ` state) and test_coef_alt.jl.

### Change 31, 14 Nov 2026: EQ(l)_BNDNET and EQ(l)_BNDPRD

- The first of the equation families refused since M1.1 (`untranslated_families`), translated
  after the gate close-out, one family per change. eqbndcom.mod L16-24, included six times from
  eqmain.mod L54-59 (NET then PRD; G with LO, E with FX, L with UP): a COM_BNDNET or COM_BNDPRD
  record at a timeslice S that is valid for the commodity (RCS_COMTS) but above the level it is
  tracked at (NOT COM_TS) gives a row, the sum of VAR_COMNET or VAR_COMPRD over the commodity's
  own timeslices at or below S (RTCS_VARC with TS_MAP) against the bound. Records at the
  commodity's own timeslices stay bounds of the variables (bndmain.mod L57-58), and records
  below that level were summed up to it before (pp_lvlbd.mod); both were translated already,
  as were RHS_COMBAL and RHS_COMPRD (ppmain.mod L1051-1056), which put the two variables into
  the commodity balance.
- The conditions of the includes: LO only where the value is not zero, UP only where it is not
  INF, FX with no condition on the value. EPS compares as zero (docs/discrepancies.md G12), so a
  LO record with the value EPS gives no row, and an FX record with the value EPS gives a row
  with a right-hand side of zero. The crafted case has one of each.
- `eq_bndcom!` (src/model/eqbndcom.jl), called in `generate!` after `eq_actbnd!`, in the order
  of mod_equa.mod L63-68. The refusal in `untranslated_families` is removed.
- New crafted case demo12_bndc (demo12 + bndc.dd): ELC is tracked at DAYNITE. COM_BNDPRD at
  ANNUAL, LO in REG1 2020 and UP in REG1 2030 (EQG_BNDPRD, EQL_BNDPRD), and FX at the season S
  in REG2 2030 (EQE_BNDPRD); COM_BNDNET at ANNUAL, LO in REG1 2030 (EQG_BNDNET), UP at the
  season W in REG2 2020 (EQL_BNDNET) and FX EPS at ANNUAL in REG2 2030 (EQE_BNDNET); a
  COM_BNDPRD at WD (a bound of VAR_COMPRD); a LO EPS and an UP INF (no row). GAMS 54.6.1: both
  variants optimal, objective 23,974,265.9168 (demo12: 23,960,685.7370); EQG_BNDPRD, EQL_BNDPRD
  and EQG_BNDNET bind, with marginals 5.82, -101.01 and 148.60.
- Result: the step probe passes all 70 steps in both variants. The chain from the DD files:
  DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve dump PASS
  (823 symbols), both QA logs identical, the model against GAMS's matrix PASS (reduce_off 8,701
  rows, 9,669 columns, 31,411 nonzeros; as run 3,239, 4,485 and 18,395), HiGHS against
  GAMS/CPLEX PASS (relative difference 6.4e-15 and 2.5e-15). CI: test/unit/test_eqbndcom.jl
  (layer 2, the six rows term by term, the bound that stays on the variable, the records that
  give no row), the public fixture (layers 2 and 3), the variant fixture (input -> ppm, the
  whole model) and the DD-file compile case.
- The other bound equations still refused follow, each as its own change: EQ(l)_FLOBND
  (eqflobnd.mod), EQ(l)_FLOFR (eqflofr.mod), EQ(l)_IREBND (eqirebnd.mod), EQ(l)_XBND
  (eqxbnd.mod). `untranslated_families` lists every family still refused.

### Change 32, 14 Nov 2026: EQ(l)_FLOBND

- The second of the refused equation families. eqflobnd.mod L15-43, included three times from
  eqmain.mod L111-113 (G with LO, E with FX, L with UP): a FLO_BND record that cannot be a
  bound of one flow variable gives a row, the sum of the process's flow variables of the
  commodity (or of the commodities of the group) at the timeslices at or below the record's,
  over the vintages, against the bound. bnd_flo.mod L16-24 marks such records with an EPS at
  the year '0' (%DFLBL%): every record of a commodity group, and of a single commodity where
  the process is vintaged, is an exchange process, or has the flow replaced under REDUCE (by
  the activity, RPC_FFUNC, or by the emitting flows, RPC_EMIS). The other records are bounds of
  VAR_FLO at the flow's own timeslices (bnd_flo.mod L27-29) or, under REDUCE, of VAR_ACT for
  the activity flow (L34-39); both were translated already (`bnd_flo!`).
- The domain (L17-20): the process is available in the period (RTP_VARA), and some flow
  variable of the commodity or group (RTPCS_VARF) has a timeslice TS at or below the record's S
  (TS_MAP) that is strictly below S (RS_BELOW) or whose record is marked. Three points of GAMS
  semantics, each confirmed against GAMS's matrix on the crafted case:
  - `RS_BELOW(R,S,TS) OR FLO_BND(R,'0',P,CG,S,BD)`: a stored EPS is true in a logical
    expression, so a marked record gives a row at the flow's own timeslice.
  - `$FLO_BND(R,T,P,CG,S,BD)` is true for a stored EPS as well: a LO record with the value EPS
    on an emission flow or on a group gives a row with a right-hand side of zero (the LO include
    has no condition on the value).
  - The condition of the UP include, `FLO_BND NE INF`, is on the body and not on the domain
    (L41): for an UP record with the value INF the body is empty, `0 =L= 0`, and GAMS writes no
    row.
- The body (L24-41): the flows of a standard process (RP_FLO) enter through `%cal_red%`, so
  under REDUCE a replaced flow is the activity times its coefficient (`cal_nored!`, which hands
  to `cal_red!`). The flows of an exchange process (RP_IRE) enter as VAR_IRE, or under REDUCE as
  VAR_ACT * PRC_ACTFLO where the flow is the activity (RPC_AIRE). With a single commodity,
  imports and exports add up; with a commodity group the exports count negative, so the bound
  is on the net import (L37).
- `eq_flobnd!` (src/model/eqflobnd.jl), called in `generate!` after `eq_combal!`, in the order
  of mod_equa.mod L88-90. The refusal in `untranslated_families` is removed.
- **Two corrections of earlier code** (`bnd_data!`, src/model/qack_prep.jl, M1.3 change 25-4),
  both shown by the step probe on the new case, at pp_clean:
  - bnd_flo.mod L16 deletes the LO records with the value zero (an EPS) of flows that are not
    emission flows of a standard process. The statement is controlled by T and C, so it reaches
    only single commodities in milestone years. `bnd_data!` applied it to every record, and so
    deleted the LO EPS record of a commodity group, which GAMS keeps and writes as a row.
  - bnd_flo.mod L31, `OPTION CLEAR=TRACKPC`, was missing. A FLO_BND record that stays a bound
    of VAR_FLO left its (process, commodity) in TRACKPC, pp_qack.mod L51-52 then read it as a
    flow to keep, and one RPG_RED entry too many was left (REDUCE). `bnd_flo!` (bndmain.jl),
    which sets the bounds, had both statements right; only the data path was wrong. No open
    suite model has FLO_BND data in its input, and the earlier crafted cases with FLO_BND data
    (demo12_red17b) pass unchanged.
- New crafted case demo12_flobnd (demo12 + flobnd.dd), 21 FLO_BND records. Rows: gas input of
  ELCTEGAS00 at ANNUAL (above the flow's level); electricity of ELCREHYD00 at the season W, LO;
  gas input of the vintaged ELCTNGAS01 at WD and its electricity at W, FX; oil input of
  ELCTEOIL00 at SD (a row under REDUCE only: without REDUCE a bound of VAR_FLO); the CO2
  emission of ELCTEGAS00 at ANNUAL, and at SD with LO EPS; the output group of REFEOIL00, UP and
  LO EPS; the import IMPELC1 at ANNUAL and at WN; the two-way exchange process
  TB_ELC_REG1_REG2_01, ELC at the season S with interpolation option 5 (rows in 2020, 2030 and
  2050), and the group NRG at W, UP and LO (the net import). Bounds that stay on a variable:
  diesel input of FTE-AGROIL (VAR_FLO) and electricity of ELCREBIO00 at WN (VAR_ACT under
  REDUCE). No row: an UP INF, a LO EPS on a single commodity (deleted by L16), a timeslice
  below the flow's level, a period in which the process is not available.
- GAMS 54.6.1: both variants optimal, objective 23,964,228.0773 (demo12: 23,960,685.7370);
  15 rows without REDUCE (4 G, 1 E, 10 L) and 16 with it (4 G, 1 E, 11 L). Six rows bind, among
  them the gas input of ELCTEGAS00 (marginal -1.379), the import IMPELC1 in REG1 2030 (-23.966)
  and the output group of REFEOIL00 (-4.911).
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve
  dump PASS (823 symbols), both QA logs identical, the model against GAMS's matrix PASS
  (reduce_off 8,710 rows, 9,669 columns, 31,452 nonzeros; as run 3,249, 4,485 and 18,437),
  HiGHS against GAMS/CPLEX PASS (relative difference 6.5e-15 and 6.8e-15). CI:
  test/unit/test_eqflobnd.jl (the marks and the deleted and kept LO EPS records, layer 2, the
  sixteen rows term by term, the bounds that stay on a variable, the records that give no
  row), the public fixture (layers 2 and 3), the variant fixture (input -> ppm on every
  symbol, which holds the two corrections; the whole model) and the DD-file compile case.
- Still refused among the bound equations, each to follow as its own change: EQ(l)_FLOFR
  (eqflofr.mod; change 33), EQ(l)_IREBND (eqirebnd.mod), EQ(l)_XBND (eqxbnd.mod).

### Change 33, 14 Nov 2026: EQ(l)_FLOFR

- The third of the refused equation families. eqflofr.mod L15-27, included three times from
  eqmain.mod L118-120 (L with LO, E with LNX = N and FX, G with UP): a FLO_FR record at the
  timeslice S gives a row `fraction * reference flow =l= flow in S`, so a lower bound on the
  share is an =L= row and an upper bound an =G= row. The flows enter through `%cal_red%`,
  summed over the vintages (RTP_VINTYR).
- The domain (L15): a milestone year, RTPC, a standard process (RP_FLO), and a flow variable of
  the commodity (RPCS_VAR) at a timeslice at or below S (TS_MAP). Exchange processes get no
  row.
- The reading of the body, each point confirmed against GAMS's matrix on the crafted case:
  - A value above zero is a share of the flow of the whole year (L19: every timeslice of the
    flow, RTPCS_VARF). A negative value, or an EPS, is a share of the flow of the parent
    timeslice of S (only the timeslices with RS_FR(R,SL,TS)); the fraction is the absolute
    value (L21), and the absolute value of an EPS is an EPS.
  - A record 'N' at S defines a variable for the flow of S: `VAR_FLO(S) * N` equals the sum
    of the flow variables at and below S (L17 with L25-27; IPS = IN, N).
  - Where the parent timeslice SL of S has a record 'N' (an EPS counts as true), the
    reference flow of a bound is that variable: VAR_FLO at SL or at ANNUAL (TS_ANN), each
    where its record 'N' is above zero (L18). An EPS is not above zero, so the EPS records of
    pp_prelv.vda L109 send the reference to the variable of the annual flow.
  - L27, `MIN(0,FLO_FR) -> BD(L)`: `->` is GAMS's logical implication. The right-hand side is
    dropped only for a record 'N' with a negative value or an EPS. An 'N' with the value EPS
    therefore gives the row `EPS * VAR_FLO(S) =E= 0`, which GAMS keeps; in the matrix it has
    no coefficient other than zero.
  - A LO record with the value EPS gives the row `0 =L= flow in S`, with EPS coefficients on
    the flows of the parent timeslice.
- `eq_flofr!` (src/model/eqflofr.jl), called in `generate!` after `eq_flobnd!`, in the order of
  eqmain.mod L118-120. The refusal in `untranslated_families` is removed. No earlier code
  needed a change.
- The data statements were translated before: preppm.mod L191 (interpolation), ppmain.mod L992
  (pp_lvlbd.mod: records below the flow's level are added up to it; an UP only where the UP
  records below cover the whole of the timeslice above) and pp_prelv.vda L99-109 (a record at
  ANNUAL is levelised, L100-103; the records 'N' of the variable of the annual flow, L105-109).
  Until now they were checked on crafted unit states (change 8b, the case "bnd"); the new case
  is the first whole run with FLO_FR data, and they pass on it as they stand.
- New crafted case demo12_flofr (demo12 + flofr.dd), 21 FLO_FR records. Rows: electricity of
  ELCREHYD00 at WD, UP 0.4 (share of the year); gas input of ELCTEGAS00 at SD, LO -0.6 (share
  of the season); electricity of the vintaged ELCTNGAS01 at the season W, FX 0.5, and its CO2
  at SD, UP 0.25 (an emission flow); ELCRNWIN01 at ANNUAL, UP 1.1, levelised into a variable
  for each season and a row in each DAYNITE timeslice; the coal input of the SEASON process
  ELCTECOA00 at ANNUAL, LO 0.9, levelised into a variable for the year and a row in each
  season; FTE-RSDELC and (vintaged) the gas input of ELCTNGAS01 with a record at the year '0'
  and ANNUAL, which gives the variable of the annual flow, the two 'N' EPS rows and bounds
  against that variable; ELCREWIN00 with a record 'N' at W and an UP at WD against the variable
  of W; ELCNENUC00 (SEASON) with UP 0.3 at SD and SN, added up to UP 0.6 at S; ELCTEGAS00 in
  REG2 at WN with interpolation option 5 (a row in 2020, the last period of the process);
  ELCRNWIN01 in REG2 at SN, LO EPS. No row: an UP at WD alone on a SEASON process, a period
  without the process, the import IMPELC1.
- GAMS 54.6.1: both variants optimal, objective 23,960,866.3307 (demo12: 23,960,685.7370); 27
  rows in each variant (6 L, 11 E, 10 G). Two bind: the UP of ELCREWIN00 at WD (marginal
  121.97) and the row of its variable of W (-73.18).
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve
  dump PASS (823 symbols), both QA logs identical, the model against GAMS's matrix PASS
  (reduce_off 8,722 rows, 9,688 columns, 31,492 nonzeros; as run 3,260, 4,504 and 18,476),
  HiGHS against GAMS/CPLEX PASS (relative difference 7.2e-15 in both). CI:
  test/unit/test_eqflofr.jl (the levelised and added-up records, layer 2, the twenty-seven
  rows, the records that give no row), the public fixture (layers 2 and 3), the variant
  fixture (input -> ppm on every symbol; the whole model) and the DD-file compile case.
- Still refused among the bound equations, each to follow as its own change: EQ(l)_IREBND
  (eqirebnd.mod; change 34), EQ(l)_XBND (eqxbnd.mod). `untranslated_families` lists every
  family still refused.

### Change 34, 14 Nov 2026: EQ(l)_IREBND

- The fourth of the refused equation families. eqirebnd.mod L18-69, included three times from
  eqmain.mod L152-154 (G with LO where the value is not zero, E with FX, L with UP where the
  value is not INF): an IRE_BND record (region, year, commodity, timeslice, partner region, IMP
  or EXP) gives a row `trade of the commodity with the partner in S =l= IRE_BND`, summed over
  the exchange processes that link the two regions.
- The domain (L18-19): a milestone year, an internal region R, the commodity tracked at S
  (RCS_COMTS), and some exchange process of R with the commodity in that direction (RPC_IRE).
- The body, each point confirmed against GAMS's matrix on the crafted case:
  - Imports from an internal region through a process with an exchange equation
    (RPC_EQIRE(R,P,C,'IMP')), L23-32: the exports of the partner, with the coefficients of
    EQ_IRE (IRE_FLO of the importing timeslice, IRE_CCVT, IRE_TSCVT, RS_FR, RTCS_FR).
    `REG(ALL_REG)` binds the partner of the equation as an internal region.
  - Imports otherwise (from an external region), L35-41: the import flows of R itself through
    the processes with a link from the partner (TOP_IRE).
  - Exports, L56-62: the export flows of R itself through the processes with a link to the
    partner. The marketplace branch (L46-51, RPC_MARKET(R,P,C,'EXP')) stays refused:
    `ire_unported` raises for RPC_MARKET data (eqire.mod L23-38), so it cannot be reached.
  - L30, L39, L60: a flow at a timeslice at or below S counts in full (TS_MAP); a flow at a
    timeslice above S counts with the share G_YRFR(R,S)/G_YRFR(R,TS) (RS_BELOW). So a bound at
    WD takes 0.479 of an import that runs at the season W, and the year's share of WD of the
    dummy import, which runs at ANNUAL.
  - A flow is VAR_IRE, or VAR_ACT * PRC_ACTFLO where the activity is the exchange (RPC_AIRE,
    under REDUCE).
  - An FX with the value EPS gives a row with the right-hand side zero; a LO with the value
    EPS and an UP INF give no row (eqmain.mod L152, L154). A record whose partner has no link
    gives a row without a variable, which GAMS leaves out of the model. A record of an
    external region stays in the data and gives no row.
- `eq_irebnd!` (src/model/eqirebnd.jl), called in `generate!` after `eq_ire!`, in the order of
  eqmain.mod L152-154. The refusal in `untranslated_families` is removed. No earlier code
  needed a change.
- The data statements were translated before: preppm.mod L193 (interpolation), ppmain.mod L995
  (pp_lvlbd.mod: records below the commodity's level are added up to it) and pp_prelv.vda L91
  (NE, the commodities with a trade bound). Until now they were checked on crafted unit
  states; the new case is the first whole run with IRE_BND data, and they pass on it as they
  stand.
- New crafted case demo12_irebnd (demo12 + irebnd.dd): 17 IRE_BND records; a new electricity
  import of REG1 that runs at SEASON (IMPELC2: a bound at a DAYNITE timeslice is finer than
  its flow); IRE_FLO of the electricity trade from REG2 to REG1 below 1 and different in each
  timeslice (0.96, 0.97, 0.95, 0.98). Rows: electricity into REG1 from REG2 at ANNUAL (UP 300)
  and at WD (LO 20); electricity out of REG2 to REG1 at the season S (UP 100); gas into REG1
  from REG2 (LO 10) and out of REG2 to REG1 (UP 400) on the gas link; electricity into REG1
  from the external region IMPEXP at WD (UP 100) and at S (UP 400); coal into REG1 from
  MINRNW (UP 4000 with option 5: rows in 2020, 2030 and 2050, the sum of three mining steps);
  gas out of REG1 to IMPEXP (LO 5); FX EPS on electricity into REG2 at SN; gas into REG1 from
  IMPEXP at SD (LO 50) and WD (LO 100), added up to LO 150 at ANNUAL. No row: LO EPS, UP INF,
  electricity from MINRNW (no link), a record of the external region IMPEXP.
- GAMS 54.6.1: both variants optimal, objective 23,939,060.0779 (demo12: 23,960,685.7370; the
  new import is cheaper); 13 rows in each variant (4 G, 1 E, 8 L). Four bind: the LO on
  electricity from REG2 at WD (the partner exports 20/0.95 = 21.05), the LO on gas from REG2
  (10), the LO on gas exports (5) and the UP on coal in 2020 (4000).
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve
  dump PASS (823 symbols), both QA logs identical, the model against GAMS's matrix PASS
  (reduce_off 8,738 rows, 9,699 columns, 31,553 nonzeros; as run 3,252, 4,497 and 18,477),
  HiGHS against GAMS/CPLEX PASS (relative difference 1.4e-15 and 1.6e-16). CI:
  test/unit/test_eqirebnd.jl (the data, layer 2, the thirteen rows term by term, the records
  that give no row), the public fixture (layers 2 and 3), the variant fixture (input -> ppm on
  every symbol; the whole model) and the DD-file compile case.
- Still refused among the bound equations: EQ(l)_XBND (eqxbnd.mod; change 35).
  `untranslated_families` lists every family still refused.

### Change 35, 14 Nov 2026: EQ(l)_XBND

- The fifth and last of the refused bound equations. eqxbnd.mod L17-56, included three times
  from eqmain.mod L241-243 (G with LO where the value is not zero, E with FX, L with UP where
  the value is not INF): an IRE_XBND record (region, year, commodity, timeslice, IMP or EXP)
  gives a row `all imports (or exports) of the commodity of the region in S =l= IRE_XBND`,
  whatever the partner. The region is internal or external (ALL_REG).
- The domain (L17): a milestone year and some exchange process with the commodity in that
  direction, RPC_IRE(ALL_REG,P,C,IE). RPC_IRE is a projection of TOP_IRE (ppmain.mod L44-45)
  and so holds the external regions: their records give rows. Unlike EQ(l)_IREBND there is no
  condition on the commodity's timeslices (no RCS_COMTS), and the data is not added up to the
  commodity's level (no pp_lvlbd.mod; preppm.mod L194 interpolates only).
- The body, each point confirmed against GAMS's matrix on the crafted case:
  - An internal region, L23-32: the flows of every exchange process of the region with the
    commodity in the direction, at the timeslices on the line of S (RS_TREE), times
    RS_FR(REG,S,TS): 1 for a flow at or below S, G_YRFR(S)/G_YRFR(TS) for a flow above S. So
    a bound at WD takes 0.479 of an import that runs at the season W and the year's share of
    WD (0.249) of a flow at ANNUAL; a bound on gas at WD, finer than the commodity's level,
    gives a row all the same.
  - An external region, L39-51 (`$(NOT REG(ALL_REG))`): the flows of the internal regions R
    in the other direction, `IMPEXP(IE--1)` (the circular lag on the two-element set: IMP for
    a bound on EXP and the reverse), through the processes linked to the external region:
    TOP_IRE(ALL_REG,C,R,COM,P) for a bound on its exports, TOP_IRE(R,COM,ALL_REG,C,P) for a
    bound on its imports. The timeslice S of the external region is reached through
    IRE_TSCVT(R,ALL_TS,ALL_REG,S); a flow at TS on the line of ALL_TS counts with
    IRE_TSCVT * RS_FR(R,ALL_TS,TS). By default an external region has IRE_TSCVT from ANNUAL
    to ANNUAL only (ppmain.mod L967-978), so a bound at another timeslice needs IRE_TSCVT
    data; without it the row has no variable and GAMS leaves it out.
  - The dummy import (IMPNRGZ) is in the rows of an internal region (it is an exchange
    process of the region) but not in the rows of the external region IMPEXP: pp_prelv.vda
    L111 removes its link from IMPEXP for every commodity without an IRE_BND (L91). The
    translation reads TOP_IRE as the preprocessing leaves it, so it follows without a
    special case.
  - A flow is VAR_IRE, or VAR_ACT * PRC_ACTFLO where the activity is the exchange (RPC_AIRE,
    under REDUCE).
  - An FX with the value EPS gives a row with the right-hand side zero; a LO with the value
    EPS and an UP INF give no row (eqmain.mod L241, L243).
- `eq_xbnd!` (src/model/eqxbnd.jl), called in `generate!` after `eq_uc!`, in the order of
  eqmain.mod L241-243. The refusal in `untranslated_families` is removed. No earlier code
  needed a change.
- Other places where GAMS uses IRE_XBND, not part of this change: dynslite.vda L36 (clears
  the bounds of turned-off timeslices; TS_OFF data stays refused) and solve.stp L257-263 (the
  stepped run, M1.5).
- New crafted case demo12_xbnd (demo12 + xbnd.dd): 20 IRE_XBND records; the electricity
  import of REG1 that runs at SEASON (IMPELC2, as in demo12_irebnd); an IRE_TSCVT of 0.9
  from REG1's season W to a timeslice W of the external region IMPEXP. Rows of an internal
  region: electricity into REG1 at ANNUAL (UP 500: the imports from IMPEXP, the dummy import
  and the imports from REG2, 11 terms) and at WD (LO 30); electricity out of REG1 at the
  season S (UP 100); gas out of REG2 (LO 10: the export to IMPEXP and the gas link);
  electricity out of REG2 (FX 40); gas into REG1 at WD (UP 5000); coal out of REG1 (UP 600
  with option 5: rows in 2020, 2030 and 2050); FX EPS on electricity into REG2 at SN. Rows of
  an external region: gas into IMPEXP (LO 3: the exports of both regions); electricity out
  of IMPEXP at ANNUAL (UP 300: the imports of both regions) and at W (UP 150: REG1's imports
  in its season W, times 0.9); coal out of MINRNW (UP 9000 with option 5: the mining of both
  regions in 2020, 2030 and 2050); FX EPS on coal into IMPEXP. No row: LO EPS, UP INF, a
  commodity without an exchange process (TOTCO2), electricity out of IMPEXP at WD (no
  IRE_TSCVT), electricity out of MINRNW (no link).
- GAMS 54.6.1: both variants optimal, objective 23,960,860.5847 (demo12: 23,960,685.7370);
  17 rows in each variant (3 G, 3 E, 11 L). At their bound: the FX on electricity out of
  REG2 (40), the LO on gas out of REG2 (10), the UP on electricity out of IMPEXP in 2020
  (300) and at W in 2030 (150), the UP on coal out of REG1 in 2020 and 2050 (600).
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve
  dump PASS (823 symbols), both QA logs identical, the model against GAMS's matrix PASS
  (reduce_off 8,742 rows, 9,699 columns, 31,599 nonzeros; as run 3,256, 4,497 and 18,519),
  HiGHS against GAMS/CPLEX PASS (relative difference 1.4e-15 and 9.3e-16). CI:
  test/unit/test_eqxbnd.jl (the data, layer 2, the seventeen rows term by term, the records
  that give no row), the public fixture (layers 2 and 3), the variant fixture (input -> ppm on
  every symbol; the whole model) and the DD-file compile case.
- The bound equations of eqmain.mod are now all translated. `untranslated_families` lists
  every family still refused.

### Change 36, 14 Nov 2026: dispatching in the linear formulation (eqactups.vda L9-117)

- James, 14 Nov 2026: the M1.3 gate is not passed until every remaining refused feature is
  translated, in the order given at the 16:30 check-in (unit commitment first). A feature
  with no model to verify it is flagged and listed; a demo12 variant is made where one can
  be, otherwise it is a TODO for a later release. This change is the first half of unit
  commitment: the dispatching of eqactups.vda. The second half, the unit commitment by
  start-up type of eqlducs.vda L12-124 (the case demo12_uc), is change 40.
- What the feature is: a process with ACT_UPS data (RP_UPL, ppm_ext.vda L13-14) can have
  part of its capacity off-line in a timeslice. It gets a minimum stable load, ramp limits,
  capacity started up and shut down, minimum on-line and off-line hours, a maximum number
  of cycles, an efficiency loss at partial load, and costs of start-ups and of load changes.
  Two variables carry it: VAR_UPS(R,V,T,P,S,L) (L = 'N' the capacity off-line, 'UP' started
  up, 'LO' shut down, 'FX' the partial-load loss) and VAR_UDP(R,V,T,P,S,L) (load changes).
  Neither has bounds.
- The preparation, eqactups.vda L9-32, inside `IF(CARD(RP_UPL)+CARD(RP_PL)+CARD(ACT_CSTRMP)`,
  runs between the coefficients and the SOLVE (equ_ext.vda L90), so its results are in the
  pre-solve dump and are compared there (12 more symbols at the probe's `eqmain_prep` step):
  - L11: the timeslices of a process with a minimum stable load (RP_UPL 'FX') move from AFS
    to AFUPS: they get EQ_CAPLOAD rows in place of EQ(l)_CAPACT rows.
  - L12 and L16-23: RP_UPS, the timeslice levels at which start-ups are counted (from the
    levels of the start-up costs ACT_CSTUP), and RPS_UPS, the timeslices with a variable of
    capacity off-line. L22 and L23 read RP_UPS as it stood before the statement (G11, G51).
  - L13-14: a process that is not vintaged is in RP_UX: its capacity in these equations is
    VAR_CAP (RTP_VARP), and its COEF_AF comes from NCAP_AF.
  - L25-26: a start-up cost at ANNUAL (which is what ACT_CSTPL becomes, init_ext.vda L68-72)
    sets RP_PL 'N', the partial-load loss over a load range; ACT_LOSPL then defaults to 0.1
    (LO) and 0.6 (UP), or to ACT_MINLD where that is larger.
  - L28: ACT_UPS is levelled to the process's timeslices (pp_lvlfc.mod; UNCD7 with three
    empty labels, G36).
  - L29, L31-32: RTP_PL (the loss starts at the minimum load) and RP_UPC (the timeslice
    levels of the minimum hours and of the cycle limit).
- The seven equation families, L39-117. The on-line capacity is the capacity (by vintage,
  or VAR_CAP for RP_UX) less the capacity off-line in the timeslices at or above S:
  - EQ_CAPLOAD (L39-46): the activity is at most the on-line capacity times the
    availability, and at least the on-line capacity times the minimum stable load.
  - EQ_ACTRAMP (L50-61): the change of load between a timeslice and the one before it in
    its cycle is limited by the ramp rate ACT_UPS 'UP' or 'LO' (a share of the on-line
    capacity per hour).
  - EQE_ACTUPS (L65-72): the capacity off-line changes from the timeslice before by the
    capacity shut down less the capacity started up; and the balances that tie the
    variables at ANNUAL and at the levels above the process's.
  - EQL_ACTUPS (L76-82): the variables of a timeslice level against those of the level
    below and above it, where start-ups are counted at more than one level.
  - EQL_ACTUPC (L86-95): the minimum on-line and off-line hours (ACT_TIME 'UP' and 'LO':
    the start-ups or shut-downs of the hours before, through RS_UP, RJ_SL and RS_MODUS) and
    the maximum number of cycles (ACT_TIME 'N').
  - EQ_ACTPL (L99-105): the partial-load loss over the load range. Its last term (L106-109)
    needs DP_UNS, which only the discrete unit commitment fills: not translated.
  - EQ_ACTRMPC (L113-117): the load changes VAR_UDP that carry the ramping costs. GAMS
    labels the row by the timeslice before S in its cycle (`TS(S--RS_STG(R,S))`).
- `eqactups_prep!` and `eq_actups!` (src/ext/vda/eqactups.jl). The preparation is called by
  `eqmain_prep!` after equ_ext.vda L79; the rows are generated in `generate!` before
  `eq_slsift!`, in the order of equ_ext.vda L90. The six refusals in `untranslated_families`
  and the one in `eqmain_prep_unported` are removed.
- The terms of the two variables in other equations, translated with this change:
  - EQ_OBJVAR, eqobjvar.mod L36-37 and L39: start-up costs (ACT_CSTUP * OBJ_PVT * RS_STGPRD
    on VAR_UPS 'UP') and ramping costs (ACT_CSTRMP on VAR_UDP). L38, the start-up and
    shut-down costs by start-up type (ACT_CSTSD, VAR_UPT), stays refused with RP_UPT.
  - EQE_ACTEFF, pp_actef.vda L78-80: the partial-load loss ACT_LOSPL 'FX' on VAR_UPS 'FX'.
  - EQ(l)_CAPACT: `afs_solve` takes the AFUPS entries out of AFS (L11; `afups_from_afs`).
  - EQ(l)_CAFLAC and EQL_CAPFLO, `%UPSCAP0%` (equ_ext.vda L75; `upscap0!`): translated,
    reached by no case (below).
  - coef_ext.vda's include of eqlducs.vda, for a model without start-up types
    (`eqlducs_prep!`, src/coef/coef_ext.jl): L15 empties RP_UPT and TRACKP, L38 gives
    DP_LOSD, L39 the default of ACT_LOSPL 'FX' (not reached: the case gives the value).
    With ACT_CSTSD, ACT_SDTIME or ACT_LOSSD data the stage stopped until change 40 (eqlducs.vda L12-41).
- New crafted case demo12_disp (demo12 + disp.dd), on two gas plants at DAYNITE. REG1
  ELCTEGAS00, not vintaged, has the dispatching records of demo12_uc: ramp limits both ways
  (ACT_UPS 0.5), a minimum stable load (ACT_UPS FX 0.25, raised to ACT_MINLD 0.3), a
  partial-load loss at the minimum load (ACT_LOSPL FX 0.1), start-up costs at DAYNITE,
  minimum on-line and off-line hours (6), a cycle limit (ACT_TIME N 200) and ramping costs.
  REG2 ELCTNGAS01, vintaged, has a minimum stable load (0.35), a ramp-up limit (0.4),
  start-up costs at SEASON, a partial-load cost (ACT_CSTPL, so the loss over a load range,
  with ACT_LOSPL UP 0.7 and the default LO) and a cycle limit that gives no row (L31 needs
  start-ups at the process's own level).
- GAMS 54.6.1: both variants optimal, objective 23,961,066.4677 (demo12: 23,960,685.7370).
  In each variant 144 EQ_CAPLOAD, 88 EQ_ACTRAMP, 66 EQE_ACTUPS, 8 EQL_ACTUPS, 40 EQL_ACTUPC,
  72 EQ_ACTPL and 16 EQ_ACTRMPC rows (434), 226 VAR_UPS and 40 VAR_UDP columns. The
  objective is the one of demo12_uc: the dispatching variables of REG2 ELCTNGAS01 are all
  zero in the optimum, so layer 3 exercises the costs of REG1 only; layer 2 checks every
  coefficient of both plants.
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters), every checkpoint to the pre-solve
  dump PASS (823 symbols), both QA logs identical, the model against GAMS's matrix PASS
  (reduce_off 9,061 rows, 9,939 columns, 32,883 nonzeros; as run 3,615, 4,771 and 19,899),
  HiGHS against GAMS/CPLEX PASS (relative difference 7.2e-15 and 7.5e-15). CI:
  test/unit/test_eqactups.jl (the data the preparation leaves, layer 2, rows of each family
  term by term, the terms in EQ_OBJVAR, EQE_ACTEFF and EQ(l)_CAPACT, the refusal of DUC),
  the public fixture (layers 2 and 3), the variant fixture (input -> ppm on every symbol; the
  whole model), the DD-file compile case and the chain from DD files (25 cases now).
- Translated as GAMS has it, reached by no case (flagged; no open model has the data):
  - `%UPSCAP0%` in EQ(l)_CAFLAC and EQL_CAPFLO: a dispatched process with NCAP_AFC data.
  - ACT_UPS given below ANNUAL, so that the levelling of L28 has work to do.
  - A WEEKLY timeslice level; a dispatched process at ANNUAL (the timeslice before is then
    the timeslice itself).
  - A start-up cost at ANNUAL for a process without RP_UPL 'FX', or with RP_PL 'UP' (L25
    then removes RP_PL 'N').
  - EPS as an operand of OR in L12 (a STOA with the value EPS).
  - The cycle limit of a vintaged process (ACT_TIME 'N'): the case has its rows for REG1
    only.
- Not translated, TODO for a later release: the discrete unit commitment (`$SET DUC YES`:
  eqlducs.vda L128-175 and the last term of EQ_ACTPL, L106-109), which has binary variables
  and indicator constraints, a MIP; the switch is refused.
- Still refused by their data, on the list of the remaining features: EQL_STGCCL
  (eqactups.vda L121-125, STG_MAXCYC) and the ONLINE attribute of user constraints
  (uc_cap.mod L36-42).

### Change 37, 14 Nov 2026: EQ(l)_BLND (eqblnd.mod L67-71)

- Refinery blending, refused since M1.1 (change 16 translated only the REFUNIT default). A
  blend BLE is made of blending streams OPR; VAR_BLND(R,T,BLE,OPR) is the amount of a stream
  that goes into a blend. eqblnd.mod L67-71 (L1-63 are comments), included four times from
  eqmain.mod L249-252 (L with BL_TYPE 1, G with 2, E with 3, N with 4):
  `SUM(OPR$BLE_OPR, (BL_COM - BL_SPEC) * RU_CVT * VAR_BLND) =l= 0` for each specification SPE
  of the blend in each period of BLE_TP. Declared eqdeclr.mod L182-185; in the model,
  mod_equa.mod L201-204.
- The row's last index is ALLSOW: `%SWX%` is `,'1'` in a run that is not stochastic
  (setglobs.gms L363-365), so a row is EQL_BLND(REG1,2010,TRAGSL,SUL,1).
- Type 4 is `=N=`, GAMS's "no relationship": the row is in the matrix as a free row (bounds
  -INF and +INF). `gconstraint!` takes "N" for it. Any other BL_TYPE gives no row.
- The preparation, ppmain.mod L1246-1333 (`ppmain_blend!`, rewritten; the refusal
  `ppmain_blend_unported` is gone):
  - BLE_SPE from BL_TYPE, for any commodity (L1246); BLE_TP, the periods of a blend at or
    after the BL_START of one of its specifications, so the earliest start counts for all
    of them and a blend without a BL_START has every period (L1254-1256); BL_UNIT defaults to
    1 (L1257); BLE_SPEOPR and BLE_OPR from BL_COM (L1264, L1288-1290); BLE_ENV from ENV_BL
    (L1291-1293); PEAKDA_BL defaults to 1 for a blend with an input that is a peak commodity
    (L1296).
  - BLE_BAL(R,T,BLE,OPR), the blend made by a unit of the stream (L1301-1306): 1 when the
    blend is itself a stream, else 1, CONVERT(OPR,'WCV') or CONVERT(OPR,'VCV') for REFUNIT 1,
    2 or 3.
  - RU_CVT(R,BLE,SPE,OPR), from the refinery unit to the unit of the specification, by
    REFUNIT and BL_UNIT (L1310-1332; the table is in the header of src/prep/ppmain_blend.jl).
    `(1/CONVERT)$(...)` is evaluated only where the condition holds (G14); a CONVERT of zero
    there is a division by zero, an error in GAMS and here.
  - BLE_INP is only declared by TIMES (L1240; the statements that filled it are comments,
    L1267-1272), so it has the members the model's data gives it. BLE_SPEINP (L1273) and
    RU_FEQ (L1310-1333) are computed and used by no equation.
- The blending variable in the other equations:
  - eqcombal.mod L30-32: the blend is produced, BLE_BAL * VAR_BLND; L33-35: emissions,
    ENV_BL * VAR_BLND. Neither sum has BLE_TP: an emission is counted before the blend's
    first period too, and BLE_BAL (given only for BLE_TP) leaves no production term there.
  - eqcombal.mod L75-77: the stream is consumed, with the coefficient 1 (no BLE_BAL: under
    REFUNIT 2 or 3 the product side carries CONVERT and the stream side does not);
    L78-80: an input of the blend (BLE_INP) is consumed, BL_INP * VAR_BLND of every stream.
  - eqpeak.mod L78: the same input in the peak equation, times PEAKDA_BL.
  - coef_obj.mod L93-94: OBJ_BLNDV(R,Y,BLE,OPR,CUR) = BL_VAROMC + SUM(BLE_INP, BL_INP *
    BL_DELIVC), in every year of Y_EOH; eqobjvar.mod L105-107: its discounted sum times
    VAR_BLND. Neither has BLE_TP, so every stream of a blend has a column in every period
    (54 = 9 BLE_OPR x 6 periods on the case), with a cost and nothing else before the blend
    starts.
  - curex.gms L59-60: BL_VAROMC and BL_DELIVC are converted without a year index (%4 = ''),
    so L77 and L78 are skipped, the full rate applies to every record (L81) and the records
    outside RDCUR are removed (L82). `curex_subr!` takes `year=false` for it.
- `eq_blnd!` (src/model/eqblnd.jl), called in `generate!` after `eq_xbnd!`, in the order of
  eqmain.mod L249-252. The refusals are removed in `untranslated_families`,
  `coef_obj_unported`, `curex_unported`, `objective_unported` and `ppmain_blend!`.
- The differences from Part II (§6.3.12, §5.2, §6.3.20, §6.3.33) are D33 to D35 in
  docs/discrepancies.md: a fourth type and BLE_TP; the unit of VAR_BLND and where BLE_BAL
  acts; the terms of VAR_BLND that Part II does not show.
- New crafted case demo12_blnd (demo12 + blnd.dd): blends TRAGSL (both regions) and GSL
  (REG2, where it is also a stream of TRAGSL); streams GSL, NAP, BIO, LPG with CONVERT (DENS,
  WCV, VCV); specifications OCT, SUL, RVP, DEN. REG1 (REFUNIT 1 by default): OCT type 2 from
  2010, SUL type 1 in unit 2 from 2015, RVP type 3 in unit 3 from 2015, DEN type 4 from 2020.
  REG2 (REFUNIT 2): TRAGSL with OCT type 2, SUL type 1 in unit 3 and DEN type 5 (no row), no
  start year; GSL with OCT type 2 in unit 2 from 2020. A stream that meets a specification
  exactly (no term), a stream without a quality for a specification, a BL_TYPE of a commodity
  that is not a blend (KER). BLE_INP: electricity into TRAGSL of REG1 (BL_INP 0.02, BL_DELIVC
  1.5, PEAKDA_BL 0.8 in 2020). BL_VAROMC 0.05 (REG1 TRAGSL) and 0.02 (REG2 GSL). ENV_BL on
  TRACO2, one record in 2005, before the blend starts.
- GAMS 54.6.1: both variants optimal, objective 23,903,588.3699 (demo12: 23,960,685.7370);
  35 rows in each variant (11 L, 14 G, 5 E, 5 N) and 54 VAR_BLND columns.
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters, 1,713 labels, no compile warning),
  every checkpoint to the pre-solve dump PASS (823 symbols), both QA logs identical, the model
  against GAMS's matrix PASS (reduce_off 8,730 rows, 9,723 columns, 31,770 nonzeros; as run
  3,268, 4,539 and 18,754), HiGHS against GAMS/CPLEX PASS (relative difference 6.7e-15 and
  2.0e-15). CI: test/unit/test_eqblnd.jl (the data, layer 2, the 35 rows, the terms of the
  blending variable in the other equations, the conversion of the costs), the public fixture
  (layers 2 and 3), the variant fixture (input -> ppm on every symbol; the whole model), the
  DD-file compile case and the chain from DD files (26 cases now).
- Translated as GAMS has it, reached by no case in the repository (flagged):
  - REFUNIT 3 (ppmain.mod L1301-1316: BLE_BAL and RU_CVT from CONVERT(OPR,'VCV')) and the
    blending costs given in a currency other than the region's (curex.gms L59-60). Both were
    checked against GAMS once, on a scratch case that is not in the repository (demo12_blndx:
    demo12_blnd with REFUNIT 3 for REG1, the currencies of demo12_curex (MUSD, MGBP, MJPY) and
    BL_VAROMC and BL_DELIVC records in them): GAMS 54.6.1 optimal on both variants, objective
    23,927,761.4463; the chain from the DD files PASS on both (829 sets and parameters at the
    input, 828 symbols at each checkpoint, both QA logs identical; reduce_off 8,730 rows,
    9,723 columns, 31,804 nonzeros; as run 3,268, 4,539 and 18,772; HiGHS against GAMS/CPLEX
    7.0e-15 and 7.5e-15). GAMS's ppm dump shows the paths were reached: BL_VAROMC of REG1
    TRAGSL is 0.1589 in MEuro05 (0.05 + 0.1 x 0.9 + 3 x 0.0063, the MGBP record dropped), of
    REG2 GSL 0.0545 and of REG2 TRAGSL 0.032; BL_DELIVC 1.95 and 0.345; under REFUNIT 3 RU_CVT
    is VCV for a unit 1 specification, DENS for unit 2 and 1 for unit 3, and BLE_BAL is VCV.
    Whether demo12_blndx joins the repository as a second case is an open decision (#121,
    decision 5). In CI the conversion of the costs is tested on made-up records only
    (test_eqblnd.jl).
  - A CONVERT of zero or EPS under `(1/CONVERT)$(...)`: GAMS stops with a division error, so
    there is no reference to compare; TIMES.jl raises an error too.
- Not translated, with the features they belong to: the stochastic variants of the equations
  (STAGES, refused); the blending costs in the reports (eqobjvar.rpt L103-104, L174-175;
  rptmain.rpt L176-182 are comments; M1.6); the IER market equation (eqmrkcom.ier L33-66; its
  L66 has `+` where eqcombal.mod L79 has `*`); the stochastic and stepped files (clearsol.stc
  L18, pextlevs.stc L25, recurrin.stc L135, rptmain.stc L39, solve.stp L232-233 and L281) and
  spoint.mod L34.
- A note on scripts/m13_gate.jl: without `--from-dd`, `--solve` builds the model without
  `reduce=true`, so the as-run matrix check fails there for any model. Only the path from the
  DD files sets it (L121-122). Not changed here.

### Change 38, 14 Nov 2026: EQ(l)_CAPVAC (coef_csv.mod L11-77, eqcapvac.mod L14-28)

- "Simplified vintaging", refused since M1.1: a process in PRC_SIMV keeps at most three
  vintages of activity and flows in a period instead of one for every vintage alive.
  eqmain.mod L67 includes coef_csv.mod when PRC_SIMV is DEFINED (PRC_SIMV data, or %VINTOPT% 2
  through fillvint.gms L15); its L24-74 are data statements and its L75-77 include
  eqcapvac.mod three times (E with FX, L with UP, G with LO). The equations are declared in
  coef_csv.mod L16-19 over (R,ALLYEAR,T,P,S,ALLSOW) and are in the model through mod_equa.mod
  L74.
- coef_csv.mod L24-74 (`coef_csv!`, src/model/coef_csv.jl, called from `eqmain_prep!` after
  AFS is built):
  - L24-42: for each period T the simulated vintages are marked in COEF_CAP: T itself, the
    year YEARVAL(TT)-LEAD(TT) of the first vintage TT still alive (PRC_YMIN), and, when the
    two are more than %TRIVINT% (6) apart, the milestone year in between that maximises the
    product of the distances to both.
  - L44: a true vintage that is a marked year is its own simulated vintage (COEF_CSV 1).
  - L48-50: the past investments go to one simulated vintage, the year MIYR_1-LEAD (2004).
  - L52-63: the other true vintages are shared between the two simulated vintages around
    them, by the effective average vintage year PASTSUM.
  - L65: COEF_CPT is multiplied in. L68-72: RTP_VINTYR of the simulated processes becomes
    the simulated vintages. L74: their AFS entries move to AFSV.
- As GAMS 54.6.1 runs it (discrepancies.md G60): L48 `OPTION FIL < T`, with T an alias of
  MILESTONYR, assigns the empty set (a scratch program: `OPTION FIL < MILESTONYR` gives the
  milestone years, `OPTION FIL < T` nothing). FIL is then the one year 2004. So YK1 and VTV
  are empty, L60-63 share nothing, and L65 multiplies COEF_CPT only into the entries of the
  simulated vintage 2004. The result, in GAMS's dump and matrix and so in TIMES.jl:
  - new capacity counts in a period only where its own year is a simulated vintage of that
    period: in its own period, and in a later period that keeps its year as the first or
    the middle vintage. In the other periods of its life it is in no CAPVAC row. In
    demo12_capvac the gas plant of REG1 built in 2015 has rows in 2015, 2030 and 2050 and
    none in 2020; the coal plant of REG2 built in 2005 has a row in 2005 only;
  - a new vintage has COEF_CSV 1 until the end of its life, without COEF_CPT;
  - the past investments are in the simulated vintage 2004 with their COEF_CPT.
  The statements L52-63 are translated as written and act on the FIL GAMS has, so a GAMS
  that fills FIL would need no change in them. Whether this is accepted as the translation
  and reported to ETSAP is an open decision (#122, decision 3).
- ppmain.mod L590 (translated in `ppmain_life!`, change 12) adds to RTP the milestone before
  the first vintage of a simulated process (NO_RVP); pp_qack.mod L54 takes it out again.
  With NO_RVP entries the eqobjinv step no longer compares RTP (`eqobjinv_prep_symbols`);
  RTP is still compared at the earlier checkpoints and at the last step.
- eqcapvac.mod L14-28 (`eq_capvac!`, src/model/eqcapvac.jl, called in `generate!` after
  `eq_capact!`): a row for each simulated vintage V of a period T (RTP_VINTYR) and each
  timeslice and bound type in AFSV, with the sixth index '1' (`%SWX%`, setglobs.gms L365):
  - left, without RPS_CAFLAC (L17): VAR_ACT(R,V,T,P,TS) over the process timeslices at or
    below S;
  - left, with RPS_CAFLAC (L19-22): the flows of the primary group, each times
    1/PRC_ACTFLO and divided by its NCAP_AFCS (its own, its type's, or 1): VAR_FLO for a
    standard process, VAR_IRE in both directions for a trade process;
  - right (L27): `SUM(K$COEF_CSV, COEF_CSV*COEF_AF*VAR_NCAP(K)$T(K) + NCAP_PASTI(K)) *
    PRC_CAPACT * G_YRFR`. NCAP_PASTI is added as it is, without COEF_CSV or COEF_AF
    (discrepancies.md D36): REG1 ELCREHYD00 has 977.616 in its ANNUAL row of 2005 and 2010
    alike (31 GW x 31.536), though the 1960 plant ends within 2010 (COEF_CPT 0.43).
- AFS: the entries of the simulated processes leave AFS (`afs_solve`) for AFSV
  (`afsv_solve`), so those processes have no EQ(l)_CAPACT or EQ(l)_CAFLAC row. The refusals
  are removed: the PRC_SIMV row of `untranslated_families` and the PRC_SIMV stop in
  `capact_unported_afs_changes`, which now refuses nothing (change 36 took out its RP_UPL
  stop; the ABS extension is refused by its switch; translated since, M1.7 change 7). coef_csv.mod L27
  `PRC_SIMV(RP)$RP_UPL(RP,'FX')=NO` is translated as GAMS has it.
- ppm_ext.vda L123 leaves a standard process whose primary group is one commodity without
  RPS_CAFLAC, so an NCAP_AFC on its output changes nothing here (REG1 ELCTNGAS01 in the
  case). The flow term is reached through trade processes with a capacity.
- Part II has no entry for the equation (the text of the PDF has no EQ(l)_CAPVAC, PRC_SIMV
  or VINTOPT): D36 in docs/discrepancies.md records the equation as the code has it.
- New crafted case demo12_capvac (demo12 + capvac.dd): PRC_SIMV for eight processes. REG1:
  the new gas plant (NCAP_AFC 0.8 on ELC, no effect); existing hydro with past investments
  of 1960 and 1980; the new coal plant with a past investment in 2004 (0.5); new wind with
  NCAP_AF FX 0.3 at SD (EQE_CAPVAC); the gas import from REG2 (NCAP_AFC 0.9 on GAS at
  ANNUAL) and the electricity trade with REG2 (NCAP_AFC 0.7 on ELC at ANNUAL), both with
  the flow term. REG2: the new coal plant with NCAP_START 2005 and a past investment in 2004
  (0.4); the new gas plant with NCAP_AFA LO 0.1 (EQG_CAPVAC).
- GAMS 54.6.1, CPLEX and HiGHS: both variants optimal, objective 23,965,603.7765 (demo12:
  23,960,685.7370). CAPVAC rows: reduce_off 298 (9 E, 9 G, 280 L), as run 263 (9 E, 9 G,
  245 L); TIMES.jl generates the same rows. With REDUCE the electricity trade has no CAPVAC
  row, in GAMS and in TIMES.jl, so its rows (the flow term with imports and exports at
  1/0.7, the DAYNITE rows with the activity) are checked on reduce_off, on the workstation
  and not in CI.
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (827 sets and parameters, no compile warning), every
  checkpoint to the pre-solve dump PASS (826 symbols), both QA logs identical, the model
  against GAMS's matrix PASS (reduce_off 8,776 rows, 9,726 columns, 31,595 nonzeros; as run
  3,270, 4,516 and 18,462), HiGHS against GAMS/CPLEX PASS (relative difference 6.8e-15 and
  1.2e-15). CI: test/unit/test_eqcapvac.jl (the data, layer 2, the row counts by process,
  rows term by term, no PRC_SIMV no rows), the public fixture (layers 2 and 3), the variant
  fixture (input -> ppm on every symbol; the whole model), the DD-file compile case and the
  chain from DD files (27 cases now).
- Translated as GAMS has it, reached by no case in the repository (flagged; TODO for a
  later release; U6 in docs/discrepancies.md):
  - the VAR_FLO part of the flow term (eqcapvac.mod L21: a standard process with several
    commodities in its primary group and an NCAP_AFC; demo12 has none);
  - EQL_CAPFLO and EQ(l)_CAFLAC beside PRC_SIMV;
  - %VINTOPT% 2 (fillvint.gms L15 fills PRC_SIMV) and %TRIVINT% other than 6;
  - coef_csv.mod L27 with RP_UPL 'FX': a simulated process with dispatching data.
    Dispatching is translated since change 36 (demo12_disp), but no case has both;
  - a simulated vintage without PRC_ACTFLO in the flow term (1/0: GAMS stops, G9);
  - a stochastic run (`%SWX%` = ',SOW');
  - a PRC_SIMV that is DEFINED and empty (`simv_defined` then says no where GAMS runs
    coef_csv.mod on nothing; the result is the same, no rows);
  - the statements L52-63 with a FIL that holds the milestone years: with GAMS 54.6.1 they
    never run with data (G60).

### Change 39, 14 Nov 2026: EQ_BNDCST (eqbndcst.mod L42-77 and L81-213, bnd_cum.mod L44-48)

- GAMS: eqbndcst.mod L42-77 (data statements) and L81-213 (the equation), included from
  eqmain.mod L192; bnd_cum.mod L44-48 (the bounds of VAR_CUMCST). Refused since change
  25-3 (`eqmain_prep_unported`, `untranslated_families`, `bounds_unported`); the three
  refusals are removed.
- What the family does: REG_CUMCST(r,y1,y2,agg,cur,bd) bounds the cost of a region of one
  type over the years y1 to y2, and REG_BNDCST(r,t,agg,cur,bd) in one milestone year (it
  is copied to REG_CUMCST(r,t,t,...), L42). For each bounded entry there is one row
  EQ_BNDCST(r,y1,t,y2,agg,cur), which sets the variable VAR_CUMCST(r,y1,y2,agg,cur) equal
  to the cost expression; the bound is on the variable. t is the period of y2 in SUPERYR
  (the last period if y2 lies after the horizon). Part II §6.3.13 (the equation) and §5.7
  (the variable).
  - Ten cost types have their own terms: INV (L90-96, plus the decommissioning costs
    L99-103), INVTAX and INVSUB (L106-118), FOM, FOMTAX and FOMSUB (L121-160, each with a
    second term for a shaped cost: RTP_SHAPE '1', '2', '3' with SHAPE and MULTI), COMTAX
    and COMSUB (L164-172, on VAR_COMNET and VAR_COMPRD), FLOTAX and FLOSUB (L175-207, on
    the flows of ordinary processes through cal_red, and of exchange processes with their
    auxiliary flows IRE_FLOSUM).
  - Fourteen aggregates (COST_GMAP, L20-35) are rows that sum the VAR_CUMCST of their
    components (L210), a subsidy with -1 where the aggregate is "taxes minus subsidies"
    and with +1 in FIXSUB and ALLSUB. A bound on an aggregate gives every component an
    upper bound INF (L44-45), so the component rows exist. A LO or FX alone gets an upper
    bound INF (L46-47), because the row's condition is the UP entry (L81).
  - A row of INV, INVTAX or INVSUB in one milestone year uses the precomputed annual
    coefficients CST_ANNC (L51-76, RT_IAN); a row over a range of years sums year by year
    in the equation (L90-94, L106-109, L113-116). CST_ANNC exists only for the vintages
    of periods that have such a single-period bound themselves (RTP_IAN, L52 and L69), so
    a single-period row leaves out the vintages of the other periods (discrepancies.md
    D39). The decommissioning term (L99-103) has no RT_IAN condition and CST_ANNC
    'INVCOST' holds the decommissioning costs too (L60-64), so a single-period INV row
    has them twice (D37). FLOTAX and FLOSUB take the net of a flow's tax and subsidy
    (D38). All three are in GAMS's matrix, and TIMES.jl follows.
  - bnd_cum.mod L44-48: each of the fourteen aggregates gets the lower bound -INF where
    it has an UP entry (L44-45: an aggregate can be negative); then UP, LO and FX are
    assigned with `$=` (an UP with the value EPS is a bound of zero).
- Code: `eqmain_prep!` (src/model/eqmain_prep.jl) now holds L42-77: REG_CUMCST, TRACKP,
  RT_IAN, RTP_IAN, YK1, CST_ANNC 'INVCOST' (with decommissioning), 'INVTAX', 'INVSUB',
  YKK. `eq_bndcst!` (src/model/eqbndcst.jl, new) builds the rows, called in `generate!`
  after `eq_stgflo!`, in the order of eqmain.mod L192. `bnd_cum!` (src/model/bndmain.jl)
  sets the bounds of VAR_CUMCST. One comment in src/model/equserco.jl reworded (it said
  eqbndcst.mod is not translated). One list of earlier code changed (next item).
- Found on the rebase onto change 36: `eqmain_prep_symbols` (the symbols the eqmain step
  settles, which the step probe compares with the pre-solve dump) named the scratch set
  UNCD7 for every model. eqmain.mod writes UNCD7 only inside the dispatching IF
  (eqactups.vda L10 and L28). In this case the decommissioning data leave 11 entries in
  it (eqobjinv.mod L245-247), and pp_qack.mod L258 and L339-342 replace them later with
  the empty set of the dump, so the probe failed at the eqmain step in both variants
  (UNCD7: 11 against 0) while the chain from the DD files and the model passed. UNCD7 is
  now on the list only with dispatching data; `pp_qack_data!` compares it in every
  model, as before. After the fix the probe passes all 70 steps on this case, on
  demo12, on demo12_disp (UNCD7 still compared there) and on demo12_objinv (the other
  case with decommissioning data). test/unit/test_eqbndcst.jl runs the same step
  comparison in CI.
- New crafted case demo12_bndcst (demo12 + bndcst.dd): cost data demo12 does not have
  (NCAP_ITAX, NCAP_ISUB; a 10-year life for REG1's ELCTNOIL01; NCAP_DCOST, NCAP_DLIFE and
  NCAP_DLAG on ELCTNOIL01 and ELCNNNUC01; NCAP_FTAX and NCAP_FSUB with the shapes and
  multipliers NCAP_FOMX, NCAP_FOMM, NCAP_FTAXX, NCAP_FSUBX, NCAP_FSUBM; COM_TAXNET,
  COM_SUBNET, COM_TAXPRD, COM_SUBPRD; FLO_TAX and FLO_SUB on power plants, on the
  electricity link and the gas link between the regions, one flow with both a tax and a
  subsidy; an auxiliary flow INDCO2 on the gas link), 17 REG_BNDCST records and 18
  REG_CUMCST records: every one of the ten cost types; the aggregates INVTAXSUB, INVALL,
  FOMALL, FIX, FIXALL, ALLTAX, ALLSUB and ALLTAXSUB; interpolation option 5; a LO alone;
  an FX; an UP with the value EPS; ranges that start before the horizon (2000, 2005),
  end after it (2100) or lie inside one period (2022-2024, 2020-2020).
- GAMS 54.6.1: both variants optimal with CPLEX and HiGHS, objective 123,667,622.0772.
  79 rows EQ_BNDCST and 79 columns VAR_CUMCST in each variant; 2,177 nonzeros in the rows
  with REDUCE off and 2,169 as run. Seven of the bounds are at their limit in the optimum
  (REG1: COMTAX 2007-2018, COMSUB 2015-2050, COMTAX 2020, FLOSUB 2021-2060 (FX), COMTAX
  2045-2100; REG2: ALLTAX 2005-2050, FIX 2010-2030).
- Result: the step probe passes all 70 steps (35 in each variant). The chain from the DD
  files: DD files -> input PASS (824 sets and parameters, no compile warning), every
  checkpoint to the pre-solve dump PASS (823 symbols), both QA logs identical, the model
  against GAMS's matrix PASS at 1e-9 (reduce_off 8,774 rows, 9,748 columns, 33,808
  nonzeros; as run 3,312, 4,564 and 20,646), HiGHS against GAMS/CPLEX PASS (relative
  difference of the objective 4.8e-15 with REDUCE off and 1.5e-14 as run). CI:
  test/unit/test_eqbndcst.jl (71 tests: every set and parameter of the pre-solve dump
  from the ppm dump; the eqmain step on the symbols it settles; the statements of
  L42-77; layer 2; the rows recomputed from
  REG_CUMCST and SUPERYR; chosen rows term by term; the bounds of VAR_CUMCST; no data, no
  rows), the public fixture (layers 2 and 3), the variant fixture (input -> ppm on every
  symbol; the whole model), the DD-file compile case and the chain from DD files (28
  cases now).
- Branches the case reaches in one variant only: an exchange flow as VAR_IRE and its
  auxiliary flow as IRE_FLOSUM * VAR_IRE with REDUCE off; as VAR_ACT * PRC_ACTFLO
  (RPC_AIRE) as run.
- Translated as GAMS has it, reached by no case in the repository (flagged; TODO for a
  later release):
  - OBJ = LIN and VARCOST = LIN (the three other forms of %TPULSE%, L85-87). demo12 runs
    with OBJ MOD.
  - The UC_ATTR lines L50 and L67 (TRACKP: CST_ANNC for the processes of a user constraint
    with the attribute INVCOST, INVTAX, INVSUB or ANNUL). The lines are translated, but
    the user-constraint term that reads CST_ANNC (uc_ncap.mod L39) was still refused in
    equserco.jl (an open decision of #123). Lifted in change 42 (15 Nov 2026): demo12_ucann
    reaches L50 and L67.
  - A first year y1 before the horizon that YK holds a pair for. In the case the range
    2000-2012 starts before every year of YK, and the FLOTAX row then has the variable
    alone, in GAMS as in TIMES.jl.
  - A currency other than the region's own (demo12 has one currency).
- Not part of this change: solve.stp L196 (the stepped run fixes VAR_CUMCST; M1.5),
  PAR_CUMCST (rptmisc.rpt L153, rptlite.rpt L93; M1.6), the stochastic forms (%SWT%,
  %SWS%, %SOW%, L78-79, L83, L162, L209; STAGES is refused by the generation driver),
  bnd_cum.mod L42 (the exit under MACRO).
- D37 and D39 look like mistakes in TIMES v4.9.7 and not like intended behaviour, but the
  source says nothing on it. Whether v4.9.8 changes eqbndcst.mod was not checked (the
  baseline is v4.9.7 until the M1.3 gate closes).

### Change 40, 14 Nov 2026: unit commitment by start-up type (eqlducs.vda L12-124)

- GAMS: eqlducs.vda L12-41 (the preparation, included from coef_ext.vda L78), L46-51 (the
  EQU section) and L53-124 (the macros and the seven equations), both included from
  equ_ext.vda L91 after eqactups.vda; eqobjvar.mod L38 (the costs of the start-ups by
  type). Refused since M1.1 (`coef_ext_unported`, `untranslated_families`, the objective);
  the three refusals are removed. Change 36 had translated L15 and L38-39 for a model
  without start-up types. James, 14 Nov 2026: the unit commitment is translated before
  the M1.4 CI criterion counts as met.
- What the feature does: a process with start-up costs by type (ACT_CSTSD) and a
  dispatching load range (ACT_UPS 'FX', so RP_UPL 'FX') is a unit-commitment process
  (RP_DP), unless it has an EQ(l)_CAFLAC (L17). A start-up is hot, warm or cold (UPT) by
  how long the capacity was off-line (ACT_MAXNON: the longest off-line time before a hot
  and before a warm start). Each type has a cost (ACT_CSTSD 'UP'), a duration of the
  start-up phase (ACT_SDTIME 'UP') and an efficiency loss in that phase (ACT_LOSSD 'UP');
  the shut-down has one type ('HOT','LO'). The formulation is linear: the variables are
  capacities, not units. The process loses the linear dispatching rows of eqactups.vda
  that do not fit it (L46-48) and gets seven families of its own.
  - Variables, none with bounds: VAR_UDP 'N' (capacity on-line), VAR_UDP 'FX' (on-line
    capacity above the minimum load), VAR_UPS 'N' (capacity off-line), VAR_UPS 'UP' and
    'LO' (capacity started up and shut down), VAR_UPS 'FX' (the efficiency loss of the
    phases), and the new VAR_UPT(r,v,t,p,s,upt) (capacity started up, by type).
  - eq_sdlogic (L67-70), two rows per timeslice: one balances the capacity on-line
    between the timeslice before and this one with the start-ups and shut-downs; the
    other splits the start-ups by type. eq_sudupt (L74-77): a hot or a warm start is at
    most the capacity shut down within that type's window of off-line time (DP_NON).
    eq_sdslant (L81-90): the capacity on-line, net of the capacity off-line and of the
    capacity inside a start-up or shut-down phase, with the phases of the neighbouring
    timeslices of the cycle. eq_sdminon (L94-97): the on-line capacity above the minimum
    load against the capacity on-line and the start-ups. eq_sudload (L101-103): the
    activity as the minimum load of the capacity plus the load above it. eq_sudtime
    (L107-114): the minimum off-line ('LO') and on-line ('UP') times of ACT_TIME.
    eq_sudpll (L118-124): the efficiency loss of the phases, for a process with ACT_LOSSD.
  - eqobjvar.mod L38: the cost of the start-ups by type, ACT_CSTSD 'FX' (the start-up
    cost of the type plus the hot shut-down cost, L21) times VAR_UPT.
- GAMS semantics kept (docstrings of src/ext/vda/eqlducs.jl):
  - An EPS counts as a value in a `$` condition and in `$=`, and as zero in arithmetic
    and comparisons. L26 stores EPS for every missing ACT_MAXNON, so L27 stores an EPS
    DP_NON 'UP', which L31 turns into minus the 'LO' value; L32 then clears it for COLD.
    L22 stores EPS start-up costs, which give the process its RP_UPS and RPC_CUR in
    eqactups.vda L16-18.
  - L23, L32 and L35-41 are not limited to RP_DP: they act on any process with
    ACT_SDTIME or ACT_LOSSD data. L36-41 act on the years in RTP only; a record of
    another year is left as it is.
  - L37: `$` binds tighter than `<=`, so the test is (ACT_MINLD$DP_PSUD) <= DP_PSUD,
    true wherever DP_PSUD is zero.
  - L38: DP_LOSD takes every year of ACT_LOSSD (years outside RTP too).
  - L39: `.01**1` is GAMS's real power (0.010000000000000004); the exponent is 0 for a
    DP_LOSD member without RP_PL 'N', which gives the default 1.
  - The tests on timeslices (MOD of the mid-points RS_HR in the cycle) are made in
    Float64 in GAMS's order of operations; MOD takes the sign of its first argument
    (`rem`). A term whose test fails or whose coefficient is zero is not in the row. A
    row whose sums are empty is still generated (eq_sudupt: VAR_UPT =L= 0).
  - eq_sdminon: SMIN over no start-up type is +INF, so the condition fails; when it
    holds, VAR_UPS 'UP' cancels. ACT_TIME and ACT_SDTIME are read at the vintage.
  - Every row carries the last index '1' (%SWX%, setglobs.gms L365: the equations are
    declared over ALLSOW).
- Code: src/ext/vda/eqlducs.jl (new): `eqlducs_prep!` (L12-41; called by `coef_ext!`, it
  replaces the short form of change 36 in src/coef/coef_ext.jl), `eqlducs_equ!` (L46-51;
  called by `eqmain_prep!` after `eqactups_prep!`), `eq_lducs!` (L53-124; called in
  `generate!` after `eq_actups!`, the order of equ_ext.vda L90-91). src/model/eqobj.jl:
  the term of eqobjvar.mod L38. The step probe's coef_ext step now compares RP_UPT,
  RP_DP, RP_DPL, ACT_CSTSD, ACT_SDTIME, ACT_MAXNON, ACT_LOSSD, ACT_LOSPL, DP_NON, DP_PSUD
  and DP_LOSD too (scripts/m12_probe.jl).
- Two crafted cases:
  - demo12_uc (5 Nov 2026; demo12 + uc.dd): REG2's gas plant ELCTEGAS00, not vintaged,
    DAYNITE: start-up times of 2, 4 and 8 hours and a shut-down time of 1 hour, all
    shorter than a timeslice of the day (11.5 or 12.5 hours), beside the linear
    dispatching of REG1's plant. Refused until this change; its reference was remade on
    14 Nov 2026 with the solve.
  - demo12_ucv (new; demo12 + ucv.dd), for the branches demo12_uc does not reach. REG2's
    ELCTNGAS01 (vintaged, DAYNITE): start-up times of 3, 9 and 20 hours, a shut-down
    time of 19 hours, ACT_MAXNON 10 and 20 hours, ACT_TIME 40 hours on-line and 14
    off-line, ACT_LOSSD for the three start-up types and the shut-down with ACT_LOSPL
    'FX'. REG1's ELCTECOA00 (not vintaged, SEASON, so its start-up level is ANNUAL):
    times in thousands of hours, an ACT_LOSSD without ACT_LOSPL 'FX', no shut-down
    record, one record in a year outside RTP. The times are chosen to reach the terms
    between timeslices, not to describe a real plant. It reaches: VAR_NCAP in the
    capacity term of a vintaged process; RP_UPS and VAR_UDP at ANNUAL; DP_LOSD without
    RP_PL 'N' (the default 1 of L39); DP_PSUD for all four records; the shut-down term
    of eq_sudupt (WARM); the neighbour's start-up (COLD) and shut-down terms of
    eq_sdslant; eq_sdminon with two start-up types; eq_sudtime 'LO' with the shut-down
    term and 'UP' with the neighbour's HOT and WARM start-ups; eq_sudpll with COLD and
    WARM at the own timeslice, the shut-down term and neighbour terms with weights other
    than 1.
- GAMS 54.6.1, both cases and both variants optimal with CPLEX and HiGHS. Rows of the
  seven families, the same in both variants:

  | Case | eq_sdlogic | eq_sudupt | eq_sdslant | eq_sdminon | eq_sudload | eq_sudtime | eq_sudpll | rows | nonzeros in them | VAR_UPT |
  | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
  | demo12_uc | 48 | 48 | 24 | 16 | 16 | 32 | 16 | 200 | 568 | 72 |
  | demo12_ucv | 188 | 188 | 94 | 66 | 66 | 132 | 66 | 800 | 2,930 | 282 |

  demo12_uc also has the linear dispatching rows of REG1 (32 EQ_CAPLOAD, 32 EQ_ACTRAMP,
  32 EQE_ACTUPS, 16 EQL_ACTUPS, 40 EQL_ACTUPC, 32 EQ_ACTPL, 16 EQ_ACTRMPC), 88 VAR_UDP
  and 168 VAR_UPS columns. demo12_ucv has 33 EQE_ACTUPS, 33 EQL_ACTUPS and 56 EQ_ACTPL
  rows, 193 VAR_UDP and 381 VAR_UPS columns, and no EQ_CAPLOAD, EQ_ACTRAMP, EQL_ACTUPC
  or EQ_ACTRMPC (L46-48 take them from a unit-commitment process).
- Result, from the DD files on the workstation, both cases and both variants: the step
  probe passes all 70 steps of each case (35 in each variant) and the coefficient probe
  its 7; DD files -> input PASS (824 sets and parameters, no compile warning), every
  checkpoint to the pre-solve dump PASS (823 symbols), both QA logs identical; the model
  against GAMS's matrix PASS at 1e-9; HiGHS against GAMS/CPLEX PASS:

  | Case, variant | rows | columns | nonzeros | objective, relative difference |
  | --- | --- | --- | --- | --- |
  | demo12_uc, reduce_off | 9,071 | 10,005 | 32,823 | 4.8e-15 |
  | demo12_uc, as_run | 3,641 | 4,853 | 19,871 | 7.3e-15 |
  | demo12_ucv, reduce_off | 9,556 | 10,530 | 35,048 | 6.8e-15 |
  | demo12_ucv, as_run | 4,150 | 5,402 | 22,144 | 5.8e-15 |

  CI: test/unit/test_eqlducs.jl (169 tests: on each case the data as the preparation
  leaves it, layer 2, and rows of each family term by term; no data, no rows; DUC = YES
  refused), the public fixtures of both cases (layers 2 and 3), the variant fixtures
  (input -> ppm on every symbol; the whole model), the DD-file compile case of demo12_ucv
  and the chain from DD files (30 cases now: demo12_ucv is new, and demo12_uc runs to the
  end where it was expected to stop). Pkg.test: 34,676 of 34,676; the harness tests 11
  of 11.
- Layer 3 says little about the unit commitment on these cases: the objective of
  demo12_uc equals demo12_disp's (23,961,066.4677) and the objective of demo12_ucv
  equals demo12's (23,960,685.7370), so the optimum pays no start-up cost by type in
  either. Layer 2 is the check of the translation: every coefficient of the 200 and 800
  rows and of the cost term in EQ_OBJVAR, at 1e-9, in both variants.
- Translated as GAMS has it, reached by no case in the repository (flagged; TODO for a
  later release, no open model has the data):
  - a process with EQ(l)_CAFLAC, which L17 takes out of RP_DP;
  - ACT_TIME 'FX', and a user-given ACT_CSTSD 'FX' (RP_UPT with 'FX');
  - a missing ACT_MAXNON for HOT or WARM (L26 gives it EPS; in demo12_ucv only COLD has
    none, and L32 clears COLD);
  - a WEEKLY level, and a cycle with more than two timeslices (demo12 has two per day);
  - a neighbour term at SEASON (in demo12 each season is its own cycle of the year);
  - a HOT start-up in the windows of eq_sdslant and eq_sudpll across timeslices.
- Not translated: the discrete unit commitment (L126-175 and eqactups.vda L106-109,
  DUC = YES: binary variables and indicator constraints, a MIP; the switch is refused, a
  TODO for a later release, an open decision of #120) and the SPRSV term of eq_sudload
  (the ABS extension, refused with it; translated since, M1.7 change 7). Still refused beside them: EQL_STGCCL
  (STG_MAXCYC) and the user-constraint attribute ONLINE.
- Part II has no formulation to compare with: its equation overview lists the seven
  equations with "see separate documentation", §6.3 has no section for them and §5 has
  no entry for VAR_UPT; the separate document is not in the documentation repository
  (its User_Notes folder has no unit-commitment note). The translation follows the GAMS
  source alone (discrepancies.md D40).

## The move to v4.9.8 (28 Nov 2026)

The diff of TIMES v4.9.8 (`7064680`, Version.log: "Added AI suggested QA
checks", "Added divide by zero prevention") against v4.9.7 (`d9a6a25`),
translated one commit per GAMS file. initsys.mod changes only its title.

| GAMS file | What v4.9.8 changes | TIMES.jl |
| --- | --- | --- |
| ppmain.mod L124-126 | The spread of past investments loops over the years of NCAP_PASTY (`OPTION PASTYEAR < NCAP_PASTY`; v4.9.7: over the input's PASTYEAR), and the number of years is rounded (`ROUND`, half away from zero). | `ppmain_head!` (src/prep/ppmain.jl) |
| ppmain.mod L539-544 | The warning of a lower capacity bound above the upper one also covers NCAP_BND, with a new heading; RVP holds the cases until L554 clears it. A message only. | `ppmain_life!` (src/prep/ppmain_life.jl) |
| pp_qack.mod L196-208 | `PUTGRP=0` after the currency check; 'Process with zero PRC_ACTFLO for C in PG' moves out of the EXECERROR block (every run makes it); a new FATAL check of ACT_BND LO above UP ('FATALE ERROR', the source's spelling). | `qack_checks!(tm, :bounds)` (src/model/qack_log.jl) |
| pp_chp.mod L14, L17, L27, L39 | EPS NCAP_CDME dropped; the slope NCAP_CEH divides NCAP_CDME by `MAX(NCAP_CDME,NCAP_BPME)` (v4.9.7: by NCAP_BPME); RVP over RTP; PRC_ACTFLO of the PG only with `COEF_RTP>0`. | `pp_chp!` (src/prep/ppmain_flo.jl) |
| coef_obj.mod L66 | G_RFRIR replaces the discount rate only where it is positive (v4.9.7: wherever it is given, an EPS or a negative value too). L28, L62 and L107 are rewritten without a change of meaning. | `coef_obj!` (src/coef/coef_obj.jl) |
| prepret.dsc L107 | EQL_SCAP divides the activity by `MAX(1,NCAP_OLIFE)` (v4.9.7: by NCAP_OLIFE). L78 is rewritten without a change of meaning. | `eq_ret!` (src/ext/dsc/prepret.jl) |

**What GAMS itself says (v4.9.8 against v4.9.7).** demo12 and the 90
crafted cases of 27 Nov 2026 were run again with v4.9.8 (GAMS 54.6.1,
`D:\workspace\timesjl-ref-v498-crafted` on the workstation; 182 variants)
and compared with their v4.9.7 references, GAMS against GAMS: every set and
parameter at every checkpoint, the CONVERT matrix, the objective, the
statuses and the sizes are the same in all 182. What differs: the QA log's
title line, the solver's timings, a clock value some runs leave in DUR_MAX,
and in 37 variants files of the solver's solution, at the same objective
to 1e-9 (not examined further). So no existing case reaches a changed line, and
the CI fixtures made with v4.9.7 stay as they are; the three QA log
fixtures take the v4.9.8 title, and are then equal to GAMS v4.9.8's logs.

**The checks of the changed lines.**
- Unit fixtures remade with GAMS v4.9.8 (`scripts/make_ppmain_head_unit.jl`,
  `make_ppmain_flo_unit.jl`, `make_coef_obj_unit.jl`, `make_ppm_ext_unit.jl`):
  the files GAMS changes are exactly those of the changed lines (NCAP_PASTI
  and PASTYEAR of the case "pasty"; NCAP_CEH, PRC_ACTFLO, FLO_SUM and VDA_CEH
  of the CHP cases; OBJ_RFR), and TIMES.jl matches them at 1e-9. The CHP
  case gets an EPS NCAP_CDME, and NCAP_CDME is compared too.
- demo12_v498 (new; reference/dd): NCAP_PASTY, a negative G_RFRIR, three CHP
  plants, NCAP_OLIFE under one year. The case tells the versions apart: run
  with GAMS v4.9.7 it gives another spread of NCAP_PASTI, OBJ_RFR -0.03 in
  REG1 (0.05 with v4.9.8), another NCAP_CEH, NCAP_CDME and FLO_SUM for the
  CHP plants, 12 more rows and another objective
  (`D:\workspace\timesjl-ref-v497-v498case`). From its DD files TIMES.jl matches GAMS
  v4.9.8 at every checkpoint, the QA log, the matrix (8,984 rows with REDUCE
  off, 3,522 as run) and the optimum (1e-15 and 7e-15), both variants
  (`scripts/m13_gate.jl --from-dd --solve`). In CI as the fixture
  `demo12_v498` (layers 2 and 3).
- demo12_v498q (new): the changed warning and the two FATAL checks; the run
  aborts in pp_qack.mod. TIMES.jl's QA log equals GAMS v4.9.8's
  (test/unit/test_qalog.jl).

**Not checked yet.** The suite models (OTNYC, OTCGEN, TIMES-NZ, OTUS9r) with
v4.9.8: their references are rerun on James's workstation
(`scripts/run_references.ps1 -Out D:\workspace\timesjl-reference-v498
-Postsolve -Resume`). Their v4.9.7 input dumps hold no NCAP_PASTY, G_RFRIR,
NCAP_CDME, NCAP_BPME or NCAP_OLIFE, so no changed line but the QA checks is
expected to be reached. The stochastic form of EQL_SCAP's divisor (%SOW%)
has no case.

**Findings in the v4.9.8 source** (not reported; each report to ETSAP needs
James's yes).
- pp_chp.mod L17: `NCAP_CDME/MAX(NCAP_CDME,NCAP_BPME)` (Version.log:
  "divide by zero prevention") also caps the ratio at 1 wherever NCAP_CDME
  is above NCAP_BPME. On the unit case (NCAP_CDME 0.5, NCAP_BPME 0.4,
  NCAP_CHPR 1) GAMS v4.9.7 gives NCAP_CEH 1.5 and PRC_ACTFLO 0.8333; v4.9.8
  gives 1 and 1. On demo12_v498 (CHPGAS1: 0.45, 0.38, NCAP_CHPR 1.2) v4.9.7
  gives 1.3377, v4.9.8 gives 1. Part II (§4.1.2.2) gives NCAP_BPME as the
  efficiency in full CHP mode, which is normally above the condensing
  efficiency NCAP_CDME, so the cap concerns only data with NCAP_CDME above
  NCAP_BPME; a model with such a plant gets other results with v4.9.8.
  Part II gives no formula for the slope, so this is no entry of
  docs/discrepancies.md. The comment above the line still reads
  "(CDEF/BPEF*(1+CHPR)-1)/CHPR". A plant without NCAP_BPME (CHPGAS3) ran
  without an execution error in v4.9.7 too.
- prepret.dsc L107: Part II's EQL_SCAP divides by NCAP_OLIFE; the code now
  by MAX(1,NCAP_OLIFE) (docs/discrepancies.md, D47).
- coef_obj.mod L66: Part II gives no rule for a G_RFRIR that is not
  positive (its range reads as (0,1]); NCAP_PASTY is described in one line
  ("number of years over which to distribute past investments"), with
  nothing on a number that is not whole or on PASTYEAR. No entries.
- pp_qack.mod L202: `OPTION CLEAR=RTP_CG,CLEAR=TRACKPC` after a loop over
  TRACKPG, which stays set (the run aborts there, so nothing reads it).
- pp_qack.mod L207: 'FATALE ERROR'.
- ppmain.mod L124: PASTYEAR as the input gives it is no longer read by the
  spread; L134 sets it from NCAP_PASTI as before.

**Departures from the plan, for James** (the decision log, 28 Nov 2026):
the diff was translated before the suite references were rerun; the five
files are five commits of one daily PR, not five PRs (the rule of 26 Nov
2026); the fixtures made with v4.9.7 were kept; the citations of unchanged
lines still say `v4.9.7`.

## Change 69b as built (18 Dec 2026)

Damage costs as elastic supply curves carried from a base run (DAM_ELAST
'N'; James, 22 Nov 2026, #192 d1), translated from TIMES v4.9.8. Until now
both ends were refused (`UnportedError` in `write_bprice` and `readbprice!`).

- The base run, wrtbprice.mod L21-25 (`bprice_dam_records`,
  `src/prep/elastic.jl`): the commodities of RC with a DAM_ELAST 'N' record
  and neither DAM_BQTY nor a DAM_COST record in a milestone year get
  DAM_COEF(R,T,C,S) over RTCS_VARC, the marginal of EQE_COMPRD divided by
  COEF_PVT plus EPS (ppmain.mod L1039 gives these commodities EQE_COMPRD
  rows), and DAM_TVOC(R,T,C,'N') over RTC, the sum of DAM_COEF times the
  level of VAR_COMPRD. EPS arithmetic as GAMS's (G6). `write_bprice` writes
  them as `DAM_COEF.arrow` and `DAM_TVOC.arrow` in the base-price folder,
  beside `SOL_BPRICE.arrow`; without DAM_ELAST 'N' data the folder is the
  one change 69 wrote (same files, same labels). `write_bprice_after_solve`
  gives it JuMP's duals and levels (`column_ref`, new).
- The compile step already loads both from the folder (readbprice.mod
  L24-25, `gload_bprice!`, change 69).
- The next run, readbprice.mod L37-45 (`readbprice_dam!`, called by
  `readbprice!` at maindrv.mod L29): TRACKC from DAM_TVOC 'N' in the
  milestone years, less DAM_BQTY, less no DAM_ELAST 'N', less DAM_COST in a
  milestone year; DAM_COST(R,T,C,CUR) = 1 where the base value is positive,
  else EPS, for every milestone year and every member of CUR; DAM_TQTY $=
  the base value; DAM_TVOC and TRACKC cleared. It no longer sits behind the
  test for loaded base prices (L29-35): with no file DAM_TVOC is empty and
  it does nothing. L37 (`$IF NOT DEFINED DAM_ELAST`) is not tested on the
  data: the compile step loads DAM_TVOC only under the same test (L25,
  after the `$KILL` of L11), so a DAM_ELAST with no record still has its
  loaded DAM_TVOC cleared (L45).
- eqdamage.mod is unchanged: L64 keeps the base run's DAM_COEF, and
  EQ_DAMAGE sums DAM_COEF times VAR_COMPRD for a DAM_ELAST 'N' commodity
  (`dam_prep!`, `eq_damage!`, change 56). `$IF DEFINED DAM_COST` is read
  as DAM_COST having records (G35), which holds once L43 has assigned
  some; the case where L43 assigns none is U9.
- TRACKC holds nothing when wrtbprice.mod L21 runs: eqdamage.mod L160 and
  rptmisc.rpt L266 and L279 clear it, and nothing between them and
  wrtbprice.mod sets it (read in the source).

Crafted cases (`reference/dd/README.md`): `demo12_dambase` (demo12 with
`dam.dd` and DAM_ELAST 'N' on REG1's COA and GAS and REG2's ELC,
%TIMESED% NO) and `demo12_damed` (demo12 with DAM_ELAST 'N', LO and UP,
DAM_STEP and DAM_VOC on COA and ELC, %TIMESED% YES, reading the base run's
`com_bprice`).

Checks (`test/unit/test_elastic_dam.jl`, CI): the written records on a
state set by hand (the three tests of TRACKC, EPS, the sum); the base
folder round-trips, and is unchanged without DAM_ELAST 'N' data; the read
on a state set by hand (L39-45, EPS, years outside the milestones); the
chain from the DD files with TIMES.jl alone: demo12_dambase solved (HiGHS,
objective 24,391,292.52) writes DAM_COEF (36 records) and DAM_TVOC (18) for
COA, GAS and ELC and none for TOTCO2; demo12_damed reads them, makes COA
and ELC damage costs (12 EQ_DAMAGE rows, 2 EQ_OBJDAM rows, EQ_DAMAGE's
VAR_COMPRD coefficient the base run's DAM_COEF) and solves (objective
30,528,681.88). With `TIMESJL_BPRICE_REFERENCE` the same file feeds GAMS's
own marginals and levels through `bprice_records` and
`bprice_dam_records` and compares with GAMS's `com_bprice` records in its
final dump: demo12_edbase, both variants, SOL_BPRICE 120 of 120.

Still to do, on the GAMS references of both cases (made on the workstation by the
managing session): demo12_dambase with `TIMESJL_BPRICE_REFERENCE` (DAM_COEF
and DAM_TVOC from GAMS/CPLEX's marginals against GAMS's); its
`com_bprice.gdx` copied to `reference/dd/demo12_damed/` with its Arrow form;
then demo12_damed, layers 1 to 3 from the DD files (`scripts/m13_gate.jl
--from-dd`), both variants.

## Plan: the stochastic extension (approved by James, 20 Nov 2026)

Asked as q2 at the check-in of 19 Nov 2026 ("yes show me the plan"); James
approved it on 20 Nov 2026 (#178 d1, docs/decisions.md).

James, 22 Nov 2026: the stochastic extension leaves the M1.3 gate (see
"Gate"). Change 70 is merged (#185); changes 71-76 come after the gate. They
resume after the move to v4.9.8, so that their GAMS references are made once,
on v4.9.8; change 73 (the SOW tags) finishes and merges before the move
(James, 22 Nov 2026, #192 d2).

### What GAMS does (TIMES v4.9.7 @ d9a6a25)

Three run switches turn the extension on (maindrv.mod L33-36):

- `STAGES YES`: a multi-stage stochastic model. One LP holds every state of
  the world (SOW) of an event tree; each variable and equation gets a SOW
  index, and the objective is the expected cost, optionally with a penalty
  on upward deviations (risk aversion, `SW_LAMBDA`).
- `SPINES YES`: sets `STAGES YES` and adds the "spines" form (recurrin.stc
  L52-182): the objective components and the dynamic user constraints are
  written through GAMS macros over the SOWs (`Z`, the `Q` equations,
  `EQ_OBW1`).
- `SENSIS YES`: sets `STAGES` to `Yes` (lower case). The case-blind `$IFI`
  tests run the stochastic preprocessing, but the case-exact `$IF` tests do
  not switch the tags, so the model stays deterministic; solve.stc then
  solves it once per SOW with that SOW's data (sensis.stc), a sensitivity
  analysis.

The GAMS code, file by file:

| Step | GAMS | Lines | What it does |
| --- | --- | --- | --- |
| Declarations | initmty.stc (from initmty.mod L437) | 81 | the tree parameters (`SW_START`, `SW_SUBS`, `SW_SPROB`, `SW_PROB`, `SW_LAMBDA`), the uncertain attributes (`S_COM_PROJ`, `S_NCAP_COST`, `S_COM_TAX`, `S_CAP_BND`, `S_FLO_CUM`, `S_COM_CUMPRD`/`NET`, `S_FLO_FUNC`, `S_NCAP_AFS`, `S_COM_FR`, `S_DAM_COST`, `S_UC_RHS*`, `S_UCOBJ`, `S_CM_*`) and the internal maps |
| Preprocessing | prep_ext.stc (preppm.mod L216), recurrin.stc MXPAR | 55 + 50 | interpolation of the uncertain attributes, the user-constraint set-up (`OBJZ`, `OBJ1`), and the `MX` macros that multiply `COEF_AF`, `COM_FR` and `RTCS_FR` by their uncertain factors |
| The event tree | stages.stc (maindrv.mod L65), fillsow.stc | 272 + 47 | from the stages, children and probabilities to `SW_T` (the SOWs alive in each period), `SW_TSW` (the map from each SOW to the node it shares in a period), `SW_TPROB`, `SW_MAP`; each uncertain attribute copied down the tree; then `OBJ_SIC`, `RTP_FFCS`, `RTP_SAFS`, `RCS_SSFR` |
| Coefficients | coefmain.mod L11 | 1 | (deterministic runs: one SOW, '1') |
| The model | `SW_TAGS` (stages.stc L12-15) in mod_vars.mod, eqdeclr.mod, eqmain.mod and the other equation and bound files of the core and of the extensions in the gate (vda, dsc, ier, lin): 81 files | 1,057 SOW-index macros and 706 `%VAR%`/`%EQ%` name tags | `EQ` becomes `ES` and `VAR` becomes `VAS`; every row gets the index `SOW` where `SW_T(T,SOW)` holds; a variable is read through `SUM(SW_TSW(SOW,T,W),VAS_x(...,W))`, so SOWs share a variable until their branches part; the uncertain data enter where the files name them (eqcombal.mod L109, eqpeak.mod L81, eqcumflo.mod L16-31, eqbndcst.mod L78-83, equcwrap.mod L16, equserco.mod L55, eqobjvar.mod L24-48, eqdamage.mod L95-132, the bnd_*.mod files) |
| The objective | eqobj.mod L75-121 | 47 | `ES_ROBJ` (each region's cost per SOW), `ES_SOBJ`, `EQ_EXPOBJ` (the expected value), `EQ_UPDEV` (upward deviation), and `EQ_OBJ` over them; the tradeoff phases with `S_UCOBJ` |
| The solve | solve.stc, sensis.stc, clearsol.stc | 134 + 43 + 40 | one solve, or a loop of solves when several SOWs start at the first period (decomposed deterministic runs), for the tradeoff phases (`S_UCOBJ`), and for SENSIS |
| Reports | rptmain.stc, pextlevs.stc | 189 | M1.6, not this plan |

STAGES stops a run with MACRO (stages.stc L9), the stepped solve
(solve.stc L24, in the solve loops) and the nonlinear TIMES-Micro (pp_micro.mod L56), and it
sets `VAR_UC YES` (stages.stc L19).

### How TIMES.jl will do it

One idea carries the whole extension: a small object built once per run,
the SOW tags, that answers three questions for every equation builder: what
the row is called (`EQ_x` or `ES_x`), which SOWs a row is made for at
period T (`SW_T`), and which column a variable reference means
(`VAR_x(...)`, or `VAS_x(...,W)` with W from `SW_TSW`). In a run without
stochastics the tags give back exactly what the builders use today, so the
deterministic model cannot change; every existing fixture checks that at
layer 2. The equations are not reformulated: each builder takes the SOW
index where its GAMS file has `%SOW%`, `%SWT%`, `%SWS%`, `%VART%`, `%VARV%`
or `%VARM%`, as written.

### Changes, one pull request each

| Change | What | GAMS | Check |
| --- | --- | --- | --- |
| 70 | The DD reader takes the stochastic attributes and tree parameters (today `initmty.stc` stops it, src/dd/compile.jl); the declarations of initmty.stc. The crafted cases below, with their GAMS references (CPLEX and HiGHS). | initmty.stc; initmty.mod L435-437 | layer 1 at the input dump, every case |
| 71 | Preprocessing of the uncertain attributes and the `MX` macros | prep_ext.stc; recurrin.stc L18-50 | layer 1 at ppm |
| 72 | The event tree and the uncertain attributes copied down it | stages.stc; fillsow.stc | layer 1 at coef |
| 73 | The SOW tags, used by every equation and bound builder. No stochastic model yet: a pure restructuring that leaves every deterministic LP identical (#35, #54) | setglobs.gms L348; stages.stc L12-15 | layer 2 at 1e-9 on every fixture and crafted case, same rows, columns and order |
| 74 | The stochastic model: `ES_`/`VAS_` rows and columns of the core families and the extension families in the gate, the uncertain data in the equations and bounds, the stochastic objective | the files in the table above; eqobj.mod L75-121 | layers 1 to 3 on the STAGES cases |
| 75 | SPINES | recurrin.stc L52-182; eqmain.mod L30-37; mod_equa.mod L213 | layers 1 to 3 on demo12_spines |
| 76 | The solve loops: decomposed deterministic runs, the tradeoff phases, SENSIS. The harness exports GAMS's matrix of each solve, as it does for the steps of a stepped run (harness 0.3.4) Bnd_ucv.mod L56 leaves the file for the include of bndmain.mod, so L58-75 run only from solve.stc L77 and sensis.stc L20, and L77-96 only from solve.stc L43. Change 74d did not translate them, nor the bounds solve.stc sets itself (L45-46, L97-98). The same search found two more places with the uncertain bounds, outside the bnd_*.mod files and not translated here: sensis.stc L20-27 (the bounds of a SENSIS run, set for each SOW: the user constraints L20, S_CAP_BND L21, the cumulative limits L23-27) and solve.stp L69 and L186-191 (S_CAP_BND, S_FLO_CUM and S_COM_CUM in a stepped STAGES run). | solve.stc; sensis.stc; clearsol.stc | layers 2 and 3 for each solve |

James, 21 Nov 2026 (q1): change 73 is built in parallel with 71 and 72, in a
second tab and its own worktree; change 74 starts once 72 and 73 are merged.
After change 76, the preprocessing timings are rerun on the final stack for
the gate (q2).

Change 74 may be split in two (core families first, then the extension
families) if its pull request grows past what one check-in can review.

Change 74 also translates eqdamage.mod L29, after L28: `$IFI
%STAGES%==YES OPTION SWW<=SW_TSW; LOOP(SOW,DAM_COST(R,T,C,CUR)
$S_DAM_COST(R,T,C,CUR,'1',SOW) = DAM_COST(R,T,C,CUR)+EPS);`. M1.5 change 9
put a stand-in for it into the count of L68 (`card0` in `dam_prep!`,
`src/model/eqdamage.jl`): under STAGES YES a S_DAM_COST record of stage '1'
for a member of SOW counts as a DAM_COST record. The stand-in does not test
R, T, C and CUR, over which L29 assigns, so a S_DAM_COST record at a year
that is not a milestone counts there and would add nothing in GAMS. It has
no test: no crafted case has S_DAM_COST. Change 74 takes it out.

### Crafted cases

All are demo12 (CC BY 4.0) with one added DD file each, and are run in
GAMS 54.6.1 with CPLEX and HiGHS, both variants, on James's workstation.

| Case | What it reaches |
| --- | --- |
| demo12_stc | two stages, three SOWs from 2020: uncertain demand (`S_COM_PROJ`), investment cost (`S_NCAP_COST`), a commodity tax (`S_COM_TAX`), a capacity bound (`S_CAP_BND`) and a user-constraint limit (`S_UC_RHSRT`), with probabilities |
| demo12_stc3 | three stages, children copied from the first parent (`SW_COPY`), missing probabilities filled, cumulative limits (`S_COM_CUMNET`, `S_FLO_CUM`; `SUPERYR`) |
| demo12_stcmx | the `MX` macros: `S_FLO_FUNC`, `S_NCAP_AFS`, `S_COM_FR` |
| demo12_stclam | risk aversion: `SW_LAMBDA` above zero (`EQ_UPDEV`) |
| demo12_stcext | demo12_stc with the extension families of the gate switched on together (storage, dispatching, unit commitment, user constraints), as the dynamic-timeslice cases were combined |
| demo12_spines | `SPINES YES` on demo12_stc's tree |
| demo12_sensis | `SENSIS YES`: three solves |
| demo12_tradeoff | `S_UCOBJ`: the tradeoff phases |

No suite model uses the extension, so these cases are its only check, in CI
as for every crafted case.

### Change 73 as built (26 Nov 2026)

The tags are in `src/model/sow_tags.jl`, with the table of SW_NOTAGS
(setglobs.gms L348) and SW_TAGS (stages.stc L12-15). Every equation and bound
builder asks them where its GAMS file has a tag:

| GAMS | TIMES.jl |
| --- | --- |
| `%EQ%_X(... %SWT%)` | a row per SOW of SW_T(T,SOW): `sw_rows(tm, t)`, `eqtag`, `swt` |
| `%EQ%_X(... %SOW%)` (EQ_CUMFLO, EQ_CUMNET/CUMPRD, EQ_BNDCST, the objective components, EQ_DAMAGE, EQE_UC, EQE_UCR, the dynamic user constraints, EQG_UCMAX, EQL_SCAP) | a row per SOW: `sow_rows(tm)`, `eqtag`, `sowkey` |
| `EQx(... %SWX%)$(%SWTX% ...)` (EQ(l)_CAPVAC, EQ(l)_BLND, EQ_STSLEV, EQL_STGCCL, eq_sd*, EQ_OBJBAL) | the name stays; the last index is `swx(tm)` ('1' in a deterministic run) |
| `%VAR%_X(... %SOW%)` | `addterm!` (the SOW of the row) |
| `%VART%`, `%VARV%`, `%VARM%`, `%VARTT%_X(... %SWS%)` | `addterm!` with `at` the period of the tag |
| a literal `VAR_X(...)` (objZ; every variable of gasgrids.vda) | `addterm!` with `tagged=false` |
| `%VAR%_X.LO(... %SOW%)`, with or without SW_T(T,SOW) | `setbound!` with `sw = :sow` or `sw = t` (`sw_bnd`) |

Some files set a tag again for their own lines (eqcumflo.mod L16, eqbndcst.mod
L78-83, eqobjvar.mod L24, equserco.mod L29 and L55, equcwrap.mod L16,
ucbet.vda L55, powerflo.vda L407, eqdamage.mod L95): there the builders read
what the file's text gives with STAGES and no %SCUM% (a term summed over
SW_TSW(SOW,T,WW) is `at = t`), and say so in their docstrings.

Left to change 74, because it is data or a declaration and not a tag: the
variable and equation declarations (mod_vars.mod, eqdeclr.mod, mod_equa.mod:
the VAS_ families over ALLSOW), the uncertain data (the S_ attributes, %MX%,
the %SHFF%S shape factor, RTDAM per SOW with WWDAM, SW_UCT and SUC_L for the
dynamic user constraints), and the stochastic objective (eqobj.mod L75-121).
The %SCUM% forms are SPINES (change 75). The bounds of solve.stp (L200-233:
`%VAR%_X.FX(.. %SOW%)` for the fixed periods; literal `VAR_X` for the pending
ones, L268-281) carry their tags in `bnd_stp.jl`. Its other tagged lines (the
marginals of L31-33 and L325-330, the trade bounds of L251-255, clearsol.stp)
belong to the solve loops of change 76. A stepped run with STAGES and no
SPINES is stopped (solve.stp L13).

Check: no deterministic model changes. The test suite passes unchanged
(36,034 of 36,034 before and after; 36,054 of 36,054 with the 20 new unit tests, 26 Nov 2026), with every fixture and
crafted case at layer 2. The tests cannot see a wrong tag: each `at`,
`tagged=false` and `sw` was set from the GAMS line cited beside it, and is
first checked against GAMS by the stochastic cases of change 74.

### Change 71 as built (26 Dec 2026)

`prep_ext_stc!` (`src/ext/stc/prep_ext.jl`) is prep_ext.stc L10-56 of
v4.9.8, line by line. `prep_ext!` calls it first, as preppm.mod L216 comes
before main_ext.mod at L217, so the scratch of the interpolation macros
goes on from it into prep_ext.vda. It runs when `%STAGES%` is YES in any
case: a STAGES, SPINES or SENSIS run (`stages_stc`, from maindrv.mod L33-35
and initmty.stc L10). The STAGES entry of `prep_ext_unported` is gone; a
STAGES run is still refused at init_ext.vda L133 and in the model.

- L10-21: the uncertain attributes interpolated on the milestone years with
  the existing `fillparm!` and `prepparm!`, the arguments as written.
  S_DAM_COST, S_FLO_FUNC, S_NCAP_AFS and S_COM_FR only when they have
  records (G35, U10).
- L26-30 (`cum_stc!`): S_COM_CUMNET and S_COM_CUMPRD moved from BOH and EOH
  into S_COM_CUM, as ppmain.mod does for COM_CUM; an EPS lower limit
  dropped; RC_CUMCOM.
- L31, L34, L37: OBJ1 as a user constraint on each taxed commodity
  (UC_COM), RP_FFSGG projected from S_FLO_FUNC, RTP_VARP for an uncertain
  capacity bound.
- L42-56 (`uc_flags_stc!`): OBJZ and OBJ1 in UC_R_SUM, UC_R_EACH and
  UC_T_SUM; the 'N' limit of S_UCOBJ; SW_PARM; an UP limit of INF where only
  a SOW bounds a user constraint (an EPS limit stays, G25); UC_DYNBND
  ('OBJ1','N').
- L23 and L39-40 are compile-time. recurrin.stc MXPAR (L13-50) defines
  macros only: `mxpar_stc` says which ones the later files expand, for
  change 74, and `rtcs_fr_target_stc` which parameter ppmain.mod L742
  assigns (RTCS_FRMX when S_COM_FR makes it one, L47).

Three fixes outside the two new files came with it. `equcrtp_prep_ext!`
and `ppm_ext!` loop over UC_DYNBND only where its second label is in BD, as
`LOOP(UC_DYNBND(UCN,BD))` does at equcrtp.vda L61 and L66-69 (G65), so the
('OBJ1','N') record of L56 adds no UC_T_SUCC, UC_ON or UC_R_SUM record.
`ppmain_tsattr!` assigns RTCS_FRMX, not RTCS_FR, when S_COM_FR makes it a
parameter (ppmain.mod L739 and L742 with recurrin.stc L47). `preppm_symbols`
leaves out, under %STAGES% YES, the symbols prep_ext.stc assigns again later
in the segment (`prep_ext_stc_writes`).

Check. Layer 1 at the prep checkpoint, every set and parameter, from GAMS's
init dump, on the v4.9.8 references of all eight stochastic crafted cases,
both variants: PASS. The prelv -> ppm segment passes on every symbol for
seven cases, both variants. demo12_stcmx stops at ppm_ext.vda L76-83
(RP_FFSGG with the MX macros): that part is change 71b, after change 72,
with its own crafted state, and stcmx stays refused at ppm until then. With
the refusal stepped round on a scratch copy, every other symbol of stcmx
passes at ppm. Unit tests
(`test/unit/test_stc_prep_ext.jl`, CI): GAMS's prep values on demo12_stc,
stc3 and stcmx from their input fixtures, and the branches no crafted case
reaches on states set by hand (L18, L27, L29, L45 with a limit set, and the
INF limits of L50-55: no crafted case writes one).

### Change 72 as built (30 Dec 2026)

`stages_stc!` (`src/ext/stc/stages.jl`) is stages.stc L9-272 of v4.9.8,
line by line, and `fillsow_stc!` (`src/ext/stc/fillsow.jl`) is fillsow.stc
L18-47, called sixteen times as L189-205 call it, with the arguments as
written. GAMS includes stages.stc at maindrv.mod L65, between ppm_ext and
coefmain.mod, when `%STAGES%` is YES in any case (a STAGES, SPINES or
SENSIS run), and then leaves out coefmain.mod L11 (one SOW, '1'). So the
step runs on the state of the ppm checkpoint and is checked at the coef
checkpoint. A run without the switch is not touched.

- L20: `%VAR_UC%` is YES from here on (`tm.switches["VAR_UC"]`).
- L22 (`suc_l_stc!`): SUC_L.
- L26-173 (`sw_tree_stc!`): SW_SUBS and SW_COPY (the children of a parent
  with none given are those of the first parent), SW_CHILD, SOW; the
  tradeoff set-up from S_UCOBJ (L48-85: OBJZ and OBJ1 out of the user
  constraint sets, the OBJ1 flags, SW_PHASE, SW_PARM, SW_LAMBDA); SW_TREE,
  SW_START moved to period years, SW_TSTG, SW_DESC, SW_STAGE, SW_SPROB,
  SW_CPMAP, SW_REV, SW_PROB, SW_T, SW_TSW, SW_TPROB and SW_MAP.
- L177-178 (`sw_uct_stc!`): SW_UCT.
- L181-187 (`cumflo_stc!`): S_FLO_CUM moved from BOH and EOH, RPC_CUMFLO,
  SUPERYR. Where a record at BOH or EOH and one at the year land on the
  same target, the later one in the order of BOHYEAR, then EOHYEAR, gives
  the value (G92; found by the second reader, who ran the GAMS test: the
  first form wrote them in the order of a Dict).
- L189-206: fillsow.stc. A multiplier (COM_PROJ, NCAP_COST, FLO_FUNC,
  NCAP_AFS, COM_FR) keeps its stage, gets a flag at year '0' and is copied
  to the branches of a copied parent (SW_CPMAP). An absolute attribute
  (COM_TAX, CAP_BND, the user-constraint limits, DAM_COST) is also merged
  to stage 1 for the SOWs alive in the period; the cumulative limits
  (COM_CUM, FLO_CUM) and the limits without a year (UC_RHS, UC_RHSR) first
  take the deterministic values at stage 1, SOW 1.
- L210-272 (`post_stc!`): S_COM_TAX levelled with the existing `pp_lvlfc!`
  and given to the SOWs not alive in a period; RTP_FFCS from S_FLO_FUNC,
  with a SOW index (six indices; change 74's readers); OBJ_SIC from
  S_NCAP_COST; RTP_SAFS from S_NCAP_AFS, rounded to 8 decimals; S_COM_FR
  as each timeslice's share against the year's, RCS_SSFR, T0 and SW_T2W.
  S_NCAP_COST, S_FLO_FUNC and S_NCAP_AFS are empty afterwards, as in GAMS.
- Compile time: L9-10, L207-208 (MACRO, MCA), L12-16 (the SOW tags, change
  73), the `$IF DEFINED` tests (read as records, G35, U26), and L13, L15,
  L16, L79-80, L85 and L220, which test `%STAGES%` or `%SENSIS%` case-exact
  (`stages_stc`, `sensis_stc`).

Three readings of GAMS were needed and are confirmed by the dumps: a quoted
text compares with a bare word without its quotes (G89); a set with a lag
as its index binds both names (G90); many years written to the one flag
record at year '0' leave the last year's value (G91). A fourth was run by
GAMS on a test file (G92, above).

The call (claim granted by the managing session, 30 Dec 2026):
`coef_cpt!` (`src/coef/coef_cpt.jl`) calls `stages_stc!` in the place of
coefmain.mod L11 when `stages_on_stc(tm)`, and `coef_cpt_unported` loses
its STAGES line; a run without the switch takes the L11 lines as before. A
STAGES run stays refused at init_ext.vda L133 and in the model until
change 74.

The documentation. Part II (`jamesglynn/TIMES_Documentation` @ `ae3b6ee`)
has no chapter on the stochastic mode; the reference is the user note
`User_Notes/TIMES-Stochastics+Tradeoffs.pdf` of the same repository.
Compared with it: sections 4.2, 4.3.1 to 4.3.4 with Tables 1 and 2, and
5.3.1 (the stages and SOWs, SW_START, SW_SUBS, SW_SPROB, SW_PROB, combined
stages, cloning, absolute and relative attributes). The code does what the
note says, with two differences in the note's wording (D64: a SW_START
between milestone years is kept as given, the periods are those the note
describes; D65: the sizes of J and ALLSOW and the index list of
S_NCAP_AFS). Not compared: the tradeoff sections (S_UCOBJ, the phases) and
the equations, which belong to changes 74 and 76.

Check (the workstation, Ubuntu; v4.9.8 references made under Windows). Layer 1 at
the coef checkpoint from GAMS's ppm dump, on demo12_stc, stc3, stcmx,
stclam, stcext, tradeoff, spines and sensis, reduce_off and as_run: the 52
symbols of `stages_stc_writes` (what the two files leave changed, less UNCD7,
which the coefficient files fill again before the checkpoint), straight after `stages_stc!`: PASS;
through `coef_cpt!`, every set and parameter of the
ppm -> coef segment (1,012 to 1,016 a run): PASS, none differs. From the
input fixtures through TIMES.jl's own steps, demo12_stc, stc3 and tradeoff
pass on the same symbols against the as_run coef dump; demo12_stcmx stops
at ppm_ext.vda L76-83 as before (change 71b). Unit tests
(`test/unit/test_stc_stages.jl`, CI): GAMS's coef values on demo12_stc,
stc3, tradeoff and sensis from their input fixtures and on demo12_stcmx
without its S_FLO_FUNC record; the branches no crafted case reaches on
states set by hand (U25). L214-232 (RTP_FFCS from S_FLO_FUNC): demo12_stcmx
cannot reach ppm through TIMES.jl's own steps until change 71b, so CI
checks GAMS's RTP_FFCS on an assembled state (the chain without
S_FLO_FUNC, then S_FLO_FUNC and RP_FFSGG as prep_ext leaves them), and the
reference run checks the real one (demo12_stcmx, both variants).

Third reading (text): the terms of the two sums of L223-225 and L229 are
added in GAMS order (the records of RP_FFSGGM and RP_DCGG by the position
of their labels, then the SOWs in order), where the first form followed a
Set; L269 is tested with multipliers that differ by period.

Two things found on the way are outside the lane's files and are asked as
follow-up changes: the same order question in `shift!`
(`src/prep/ppmain_cum.jl`, ppmain.mod L1007, L1014, L1018), and %SENSIS%
after maindrv.mod L36 at coef_ext.vda L75 (`src/coef/coef_ext.jl`).

### Change 78 as built (31 Dec 2026)

ppmain.mod's six statements of the form
`X(..,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),..) $= Y(..,BOHYEAR,EOHYEAR,..)`:
v4.9.8 L1009 (UC_CUMFLO), L1011 (UC_CUMACT into UC_CUMFLO), L1014
(FLO_CUM), L1016 (ACT_CUM into FLO_CUM), L1020 (UC_CUMCOM), L1024-1025
(COM_CUMNET and COM_CUMPRD into COM_CUM). The text is that of v4.9.7
L1007-1023, two lines lower; the request for this change named the v4.9.7
numbers.

- Several records of the right side can land on one target: a limit given
  at BOH and one given at the first year; a limit given at EOH and one
  given at the last year; and, since EOHYEAR also holds BOH (initsys.mod
  L44), an end given at BOH and one given at the first year. Up to four
  records meet. GAMS takes the records by the position of the start in
  BOHYEAR, then of the end in EOHYEAR, and the last one gives the value
  (G92 for L1009, L1014 and L1020; G118 for L1011, L1016 and L1024-1025).
- `shift!` in `src/prep/ppmain_cum.jl` wrote the moved records in the order
  of a Dict, so which record stayed was chance. It now keeps the two
  positions with each record and sorts before writing, as `cumflo_stc!`
  does since change 72.
- No reference changes. In the v4.9.8 references of the five open suite
  models only ACT_CUM has records at a label (demo12, OTNYC, OTUS9r), and
  no two records share a target.

Check (Linux): `test/unit/test_m13_ppmain_cum_order.jl`, 252
colliding targets on the demo12 prelv checkpoint (the three collisions of
G92, through each of the six statements, on 12 processes or commodities).
All 252 have the value G92's rule gives; with the old code 117 did not.
A second testset holds the cases the second reader ran on GAMS 54.6
(ppmain.mod L1009-1027 of v4.9.8 verbatim): four records on one target, an
end at BOH, EPS as the later and as the earlier record, and a target that
already holds a record. Its expected values are GAMS's results (G118; U41
is settled by it). The crafted states that GAMS ran before
(`test/unit/test_m13_ppmain_cum.jl`) pass as before.

### Change 79 as built (31 Dec 2026)

coef_ext.vda L75 (v4.9.8), `$IFI NOT %SENSIS%==YES OPTION CLEAR=RPCG_PTRAN;`,
with %SENSIS% as maindrv.mod L33-36 leave it.

- L36, `$IF %STAGES% == YES $SET SENSIS 'NO' SET OBJANN NO`, sets SENSIS to
  NO when %STAGES% is exactly YES by then. L33 writes YES for STAGES YES,
  L34 `Yes` for SENSIS YES, L35 YES for SPINES YES, in that order. So
  %STAGES% is YES at L36 in a STAGES run without SENSIS and in any SPINES
  run; it is `Yes` whenever SENSIS is YES and SPINES is not, also beside
  STAGES YES.
- So RPCG_PTRAN is kept when SENSIS is YES in any case (`$IFI`) and SPINES
  is not YES, and cleared otherwise. `coef_ext!` (`src/coef/coef_ext.jl`)
  read SENSIS as the run file wrote it; it now also asks that
  `stages_stc(tm)` is not exactly YES. The one run file the two readings
  differ on: SENSIS YES with SPINES YES. GAMS clears the set there;
  TIMES.jl kept it.
- The request for this change said the same of SENSIS YES beside STAGES
  YES. That was wrong: L34 comes after L33, %STAGES% is `Yes`, L36 does not
  fire, and the set is kept, before and after this change.
- Nothing else changes. The SENSIS value is compared as before (blanks
  dropped, any case): a value that still carries quotes is not YES at L75,
  before and after. A run file's single quotes are gone when it is read
  (`run_switches`), and double quotes too since M1.5 change 18. GAMS takes
  'YES' and "YES" as YES (`$SET` drops the quotes: G116). A value that
  keeps quotes of its own (`"'YES'"`) would be read differently from GAMS
  here; `run_model` stops such a run since that change. `stages_stc` drops quotes from SPINES and STAGES,
  as it did.
- L36 is the only line of TIMES v4.9.8 that sets SENSIS, and it comes
  before coef_ext.vda (maindrv.mod L72 coefmain, L73 main_ext.mod
  coef_ext). RPCG_PTRAN is filled in preprocessing; nothing between the
  ppm checkpoint and L75 adds to it.

Check (Linux): `test/unit/test_m13_coef_ext_sensis.jl`, 15 switch
combinations (7 cleared, 2 quoted, 6 kept) on the demo12 ppm state with one
RPCG_PTRAN record put in by hand, and one assertion on the work sets; with
the old read the three with SENSIS and SPINES fail. The kept and cleared
results of the unquoted rows are GAMS's: the second reader ran maindrv.mod
L33-36 and coef_ext.vda L75 on GAMS 54.6.1 for the 64 combinations of
SENSIS, STAGES and SPINES in unset, YES, yes and NO (G116; no TIMES model
was run). Every run compiles L75, but
no reference can show the change: RPCG_PTRAN has no record at the prelv,
ppm, coef or presolve checkpoint of demo12_sensis, demo12_spines,
demo12_tradeoff and the five demo12_stc cases, both variants, and none
sets SENSIS beside SPINES.

### Change 80 as built (31 Dec 2026)

prep_ext.stc L26-27 (v4.9.8): S_COM_CUM gets the records of S_COM_CUMNET
and S_COM_CUMPRD, moved from the BOH and EOH labels to the first and last
years.

- The source's domain is (R,BOHYEAR,EOHYEAR,C,BD,J,ALLSOW) (initmty.stc
  L44-45). The target keeps R, C, BD, J and WW and takes the start as
  ALLYEAR(BOHYEAR+BEOH(BOHYEAR)) and the end as LL(EOHYEAR+BEOH(EOHYEAR)).
  The lines have no other condition.
- Several source records can land on one target: BOH and the first year as
  a start; EOH and the last year as an end; and BOH and the first year as
  an end, since EOHYEAR holds BOH (initsys.mod L44). They share R, C, BD, J
  and WW, so GAMS's order between them is the start's place in BOHYEAR,
  then the end's place in EOHYEAR, and the last one gives the value, over
  a record already in S_COM_CUM too. This is the rule of G118; it is now
  run on GAMS for these two lines as well.
- The place in the set is GAMS's record order because BOHYEAR and EOHYEAR
  are in label entry order. GAMS refuses the leads of L26-27 with compile
  error 198 ("Set used in 'ord' or lag is not ordered") when one of them
  is not, and v4.9.8 has no $OFFORDER (the second reader's GAMS run: a
  label entered earlier in a dummy set).
- `cum_stc!` (`src/ext/stc/prep_ext.jl`) wrote the moved records in the
  order of a Dict, so which record stayed was chance. It now sorts them by
  those two positions before writing. The fix is local to that loop.
- No reference changes. Of the eight stochastic crafted cases only
  demo12_stc3 has a record in these symbols (one S_COM_CUMNET record, given
  at two years), and none has a record at a label.

Check (Linux): `test/unit/test_m13_prep_ext_cum_order.jl`. Its first
testset puts two collisions on 16 commodities, 64 targets, with the value
the rule gives: with the old code 36 of 64 were wrong. Its second testset
holds the cases run on GAMS 54.6.1 for this change (L26-27 verbatim on a
small state, the sets of initsys.mod L40-41 and L44-45 with years 1960 to
2200, no solve): BOH.EOH with first.last; a
start at BOH against an end at EOH; four records on one target; an end at
BOH; EPS as the later record, at EOH and at a year; a target that already
holds a record, overwritten by a value and by EPS; the same years under
another SOW and another stage (no shared target); the pair under LO and
under FX. To these it adds cases of the second reader's GAMS run (L26-29):
BOH.1960 = 5 with 1960.BOH = 7 gives 1960.1960 = 7, in either entry order;
2010.2200 = EPS with 2010.EOH = 7 gives 7; BOH.2030 = EPS with 1960.2030 =
5 gives 5; a target that holds EPS with BOH.EOH = 5 gives 5; and two EPS
lower limits left by L26-27 (2010.2200 = 7 with 2010.EOH = EPS; a target 9
with BOH.EOH = EPS), which L29 removes. GAMS's 36 records are the expected
values, and `cum_stc!` gives exactly those.

### Change 74a as built (31 Dec 2026)

Change 74 is built in parts, by GAMS file or equation family. 74a is the
variables: mod_vars.mod L15-87 of v4.9.8 as maindrv.mod L77 includes it in
a stochastic run, after L66 (`$IF %STAGES%==YES $%SW_TAGS%`).

- SW_TAGS (stages.stc L12) has `SET VAR 'VAS'` and `SET SWD ',WW'`; WW is
  the alias of ALLSOW (initmty.stc L22). So every `%VAR%_X(... %SWD%)` line
  (L19-23, L28-31, L36-38, L43-44, L49-56, L65-66, L82-87) declares
  VAS_X(..., WW), the SOW last, and no VAR_X. `VAS_UPDEV(ALLSOW)` (L67),
  `OBJz` (L76) and `VAS_EXPOBJ` (L77) carry no tag.
- `mod_vars_stc()` (`src/ext/stc/mod_vars.jl`) is that list, built from
  `MOD_VARS`. `mod_vars_stc!(tm)` puts each VAS_ family in the place of its
  VAR_ family in the model's variable store, when the SOW tags are the
  stochastic ones (`tm.tags.stochastic`). A literal VAR_X of these
  families is then not declared, as in GAMS while the equations and the
  bounds are compiled (maindrv.mod L79, L92): a builder that names one stops
  with a KeyError. (GAMS declares the VAR_ families again before the solve,
  maindrv.mod L104 with spoint.mod L22 and clearsol.stc L9-12, and for the
  report, rptmain.stc L13. The start point and the reports of a stochastic
  run are not translated.)
- Round 2 (31 Dec 2026, after the second reading): the tags follow %STAGES%
  as maindrv.mod L33-35 leave it, not as the run file wrote it
  (`stages_switch` in `src/model/sow_tags.jl`, the lines of `stages_stc`).
  L33 writes YES for STAGES YES in any case, L34 `Yes` for SENSIS YES, L35
  YES for SPINES YES, in that order, and L66 is case-exact. So `$SET STAGES
  yes` and SPINES YES with no STAGES line give the stochastic tags and the
  VAS_ families, and SENSIS YES gives the deterministic ones, also beside
  STAGES YES. Before, the three cases were read the other way. Written
  without quotes, STAGES and SPINES were still refused; a value that keeps
  its quotes ('YES') was not. It built the deterministic model of 8,695 rows
  before round 2 and a part-stochastic one of 17,297 rows after it, where
  GAMS has 17,307 (demo12_stc, reduce_off).
- Round 3 (31 Dec 2026, after the second reading's finding on that): the
  refusals of a stochastic run read the switches through the function the
  tags use. `switch_yes` (`src/model/sow_tags.jl`) is the test of one switch;
  `stages_yes` is `$IFI %STAGES%==YES` after maindrv.mod L33-35. STAGES in
  `untranslated_families`, `objective_unported` and `bounds_unported` reads
  `stages_yes`; SPINES in `untranslated_families` and STAGES, SPINES and
  SENSIS in `init_ext_vda_unported` read `switch_yes`. So a model with the
  stochastic tags is refused by every one of the four. No message is new or
  reworded. `stages_yes` also holds under SPINES alone and SENSIS alone, as
  the GAMS lines do (eqobj.mod L75-76, L103; mod_equa.mod L23; bnd_ucv.mod
  L37, all `$IFI`). So `generate!` now refuses a SENSIS run started from a
  dump, which it used to build with 8,695 rows against GAMS's 8,699
  (demo12_sensis, reduce_off); `init_ext!` refused it already.
  Check: 125 combinations of STAGES, SPINES and SENSIS (unset, YES, yes, YES
  with its quotes kept, NO), %STAGES% and %VAR% from a compile-only GAMS
  54.6.1 run of each, against the tags and the four refusals
  (`test/unit/test_stc_mod_vars.jl`).
- Last round (1 Jan 2027): a switch value with a blank inside the quotes it
  keeps (`' YES'`) is not YES, as in GAMS. Before, quotes and blanks were
  taken off together, so it was read as YES and a deterministic run was
  tagged and refused. Now one function takes them off, `switch_text`
  (`src/model/sow_tags.jl`): the blanks around the value, then one matched
  pair of quotes. `switch_yes`, `sensis_stc` and `mxpar_stc` read it, and
  `stages_stc` is now `stages_switch` on the model's switches. No refusal is
  new or reworded. Check: compile-only GAMS 54.6.1 runs, by the lane (546
  cases that compile, by `$SET`) and by the second reader (1,708 compiled
  cases, no difference); 22 values for each of the three switches are in
  `test/unit/test_stc_mod_vars.jl`.
- The call is one line in the `TimesModel` constructor
  (`src/model/equations.jl`; claim granted by the managing session,
  31 Dec 2026), right after the tags are made. A run without the
  stochastic tags is not touched: the unit suite and the 67 order
  fingerprints are the same with the line.
- Not in 74a: the variables the extensions declare with the same tags
  (prepret.dsc L46 `%VAR%_DRCAP(R,ALLYEAR,LL,P%SWD%,J)` and mod_vars.dsc
  L14-15 `%VAR%_DNCAP(R,ALLYEAR,P%SWD%,UNIT)`, where the SOW is not the
  last index; `%VAR%_SNCAP`; powerflo.vda L209-211).

Check (v4.9.8 references made under Windows). The model
is generated from GAMS's pre-solve dump by every builder of `generate!` but
the objective and the bounds, and compared with GAMS's matrix family by
family at 1e-9, by name: the same rows, right-hand sides and coefficients,
and the same column names. demo12_stc, stc3 and stclam: 17 to 19 families
(ES_ACTFLO, ESL_ACTBND, ESL_CAPACT, ESE_CPT, ES_CUMFLO, ES_CUMNET,
ESE/ESG_COMBAL, ESE_COMPRD, ESE/ESG_INSHR, ESE/ESG_OUTSHR, ES_IRE, ES_PEAK,
ES_PTRANS, ESE_UCRT, ESE_UCRTS, ESE_ACTEFF). demo12_stcext adds the storage,
dispatching and unit commitment families (ES_STGTSS, ESG_STGOUT,
EQL_STGCCL, ESE/ESL_ACTUPS, ESL_ACTUPC, ES_ACTPL, ES_ACTRAMP, ES_ACTRMPC,
ES_CAPLOAD, ESE_UCRS): 28 or 29. One exception, kept in the test as a known
gap: the right-hand side of 9 ESG_COMBAL rows (14 on stc3), where the
uncertain demand S_COM_PROJ enters (eqcombal.mod L109). Not compared: the
objective families, the bounds of the columns, and the order of rows and
columns. The other four cases wait for other parts: demo12_stcmx (the MX
macros), demo12_spines (change 75; since round 2 the builders make ES_ rows
and VAS_ columns there as GAMS does: 17 or 18 row families, all with GAMS's
names. A scratch comparison shows what still differs: 20 more ESE_CPT rows
than GAMS, VAS_CAP 38 columns against 18 and VAS_NCAP about twice GAMS's
number, coefficients in ESL_CAPACT, ES_PEAK, ESE_CPT and ESE_UCRT, and 9
ESG_COMBAL right-hand sides. The cause was not looked into), demo12_tradeoff and demo12_sensis
(change 76: solve.stc L35-52 solves in a loop there, and GAMS's matrix of
demo12_tradeoff has the rows of one SOW, 8,700 in reduce_off; which solve
of the loop the export holds was not looked into).

### Change 74b as built (31 Dec 2026)

The uncertain demand in the commodity balance and the peak equation:
eqcombal.mod L109-110 and eqpeak.mod L81-82 of v4.9.8.

- Both files set, before the demand term,
  `$IFI %STAGES% == YES $SETLOCAL SWS 'PROD(SW_MAP(T,SOW,J,WW)$S_COM_PROJ(R,T,C,J,WW),S_COM_PROJ(R,T,C,J,WW))*'`
  and write `(%SWS% COM_PROJ(R,T,C)$(NOT RD_NLP(R,C)) + ...) * COM_FR%MX%(R,T,C,S)`.
  So only COM_PROJ is multiplied, by the product of the multipliers
  S_COM_PROJ over the stages J and SOWs WW that SW_MAP(T,SOW,J,WW)
  (stages.stc L171) gives the row's SOW in period T. A product over nothing
  is 1; a record with EPS makes it EPS.
- `com_proj_stc(tm)` (`src/ext/stc/eq_data.jl`, a new file for the
  uncertain data the equation files read) gives that factor for a model
  with the stochastic SOW tags, and `nothing` otherwise. `eq_combal!`
  (`src/model/eqcombal.jl`) and `eq_peak!` (`src/model/eqpeak.jl`) multiply
  COM_PROJ by it. A model without the stochastic tags is untouched: the 67
  order fingerprints are the same.
- Not translated: the same line in a SENSIS run. The test is `$IFI`, so
  GAMS has the factor there too, under the deterministic tags, where the
  row has no SOW and the PROD controls SOW itself. What SOW holds then is
  set by solve.stc before each solve (L49, L82, L99: change 76). A trial
  reading, the product over every member of SOW in GAMS's pre-solve dump,
  was wrong against GAMS's matrix of demo12_sensis: 6 EQG_COMBAL
  right-hand sides differ with it, 3 with no factor (U34 has the others
  tried). A SENSIS run is refused, by `init_ext!` (`init_ext_vda_unported`)
  and by `generate!` (`untranslated_families`); only the two builders called
  one by one give the deterministic term there, as before this change.

Check (v4.9.8 references made under Windows): the check of
74a, by family at 1e-9, now with no exception. The 9 ESG_COMBAL right-hand
sides (14 on demo12_stc3) match GAMS's matrix on demo12_stc, stc3, stclam
and stcext, both variants.

In CI (`test/unit/test_stc_eq_data.jl`): the factor itself, and its use in
both builders. The test builds the ES_COMBAL and ES_PEAK rows of DTCAR in
REG1 on demo12_stc, for every period and SOW, and checks each right-hand
side against COM_PROJ times the multiplier of `stc.dd`, and that the
RD_SHAR term beside COM_PROJ is not multiplied. DTCAR is made a peak
commodity by hand there. With the factor dropped in `eq_combal!` the 6
ES_COMBAL right-hand sides with a multiplier other than 1 fail, and with it
dropped in `eq_peak!` the 6 of ES_PEAK. The factor of eqpeak.mod L81 has not
been compared with GAMS: no case has an uncertain demand on a peak
commodity, and their ES_PEAK right-hand sides matched already without it
(U34).

### Change 74c as built (1 Jan 2027)

The objective of a stochastic model, v4.9.8, in `src/ext/stc/eq_obj.jl`.

- `obj_sic_stc!` is eqobjinv.mod L296-299: OBJ_SIC, the cost multiplier less
  1, on the column of the node SOW. Unlike the deterministic term it takes
  OBJ_ICOST alone, without `$OBJ_ICUR`, and carries the factor
  (1-SALV_INV(R,T,P,Y)).
- `com_tax_stc!` is eqobjvar.mod L48: the tax S_COM_TAX of stage '1', by the
  year Y, weighted with OBJ_LINT whatever %TPULSE% is.
- `eq_obj_stc!` is eqobj.mod L76-98 and L103-125: ES_ROBJ, EQ_EXPOBJ,
  EQ_UPDEV, ES_SOBJ and EQ_OBJ, with the branches of SW_PHASE and SW_LAMBDA.
- `eq_obj!` keeps its refusals and then calls `objective_rows!`, which the
  tests call directly. No refusal is new, gone or reworded.
- The other tags of eqobj*.mod, eqobsalv.mod and cal_caps.mod are read since
  change 73. This is their first check against GAMS.
- Not translated: these lines in a SENSIS run (`$IFI` under the deterministic
  tags: change 76), the Q_ and Z_ macros of SPINES (change 75), the
  uncertain damage cost S_DAM_COST (eqdamage.mod L29, L95, L107, L118, L132),
  which reaches the objective through OBJDAM (change 74e), and the SOW index
  of the shape factor in eqobjvar.mod L83 (change 74e). There
  `eq_objvar!` reads RTP_FFCS with five indexes, so a trade process with
  IRE_FLOSUM and an uncertain S_FLO_FUNC stops with a MethodError.

Check (v4.9.8 references made under Windows): the family test of 74a and
74b, now with the objective. On demo12_stc, stc3, stclam and stcext, both
variants, the rows, right-hand sides, coefficients and column names are all
GAMS's, both ways, at 1e-9 (25 to 37 row families, 6,485 to 20,194 rows). The
objective rows of demo12_tradeoff match too, with SOW set to the one SOW of
GAMS's exported solve: phase 2, so EQ_EXPOBJ's branch for SW_PHASE above 0
and EQ_OBJ's for 2. Not compared: bounds (74d), and the order of rows and
columns.

Reached by no case, so checked only by unit tests against the text as read
(`test/unit/test_stc_eq_obj.jl`): SW_LAMBDA below zero; SW_PHASE 1 and below
zero; S_COM_TAX on PRD, in a currency other than MEuro05, at a timeslice
other than ANNUAL or in the first stage; S_NCAP_COST in the first stage or on
a process with an investment tax or subsidy. The references hold one tax
record (REG1, TRACO2, NET) and two processes with an uncertain cost, all from
the one `stc.dd`; demo12_stc3 has neither (U53).

### Change 74d as built (1 Jan 2027)

The bounds of a stochastic model: the lines of bndmain.mod and its includes
(v4.9.8) that only a STAGES run has, in `src/ext/stc/bounds.jl`.

- `bnd_cap_stc!`: bnd_set.mod L29-33. Of the four parameters bndmain.mod
  passes only S_CAP_BND is declared (initmty.stc L43); L30 leaves the file
  for the others. Its values come after CAP_BND, for the SOWs of the period
  (`$SW_T(T,SOW)`, bndmain.mod L42).
- `bnd_cum_stc!`, `bnd_cum_data_stc!`: bnd_cum.mod L9 puts S_FLO_CUM and
  S_COM_CUM **in the place of** FLO_CUM and COM_CUM in L12, L16, L23-24, L30,
  L31, L38 and L39-40. The deterministic tables keep only the statements on
  their modifier 'N'. Their limits reach the bounds through stages.stc, which
  copies them to each SOW (fillsow.stc L39, L44).
- `bnd_ucw_stc!`: bnd_ucw.mod L12 and bnd_ucv.mod L29-31, L48-54. The
  families with a period are bounded for the SOWs of the period SUC_L later
  (G90), so a constraint with SUC_L 1 has no bound in the last period. The
  uncertain S_UC_RHS* come second, and not in phase -2.
- `bnd_ucw_data_stc!`: the count of the deviation bounds of a tradeoff run
  (bnd_ucv.mod L37-43, bnd_ucw.mod L23-25), in a SENSIS run too (`$IFI`).
- `bnd_cum_data!` and `bnd_ucw_data!` (`src/model/qack_prep.jl`) call the two
  data functions; a unit test through these two alone holds the calls.
- eqcumflo.mod is as change 73 left it. Its L44 tests FLO_CUM(..,'UP') for EPS
  under STAGES too: the `$SETLOCAL SW1 ''` and `SW2 ""` of L15 hide the scoped
  `$SET SW1 'S_'` of L16 (G62), while %SOW% and %SWT% do change. bnd_cum.mod
  is different: its L8 and L9 are both `$SETLOCAL`. L16 holds in a SPINES run
  too, unless %SOLVEDA% is 1 there (recurrin.stc L96, L111 set %SCUM% to 1:
  change 75). demo12_spines has SOLVEDA YES.
- The SOW tags of the shared statements, read against the source and right as
  change 73 left them: bnd_act.mod L18, bnd_flo.mod L26-35, bnd_stg.mod L14
  and L20, bnd_elas.mod L21, and the NCAP, CAP, COMNET, COMPRD, objective and
  CUMCST bounds.
- The order of the assignments is not right in the shared statements, older
  than this change and in deterministic runs too: GAMS assigns LO, UP, FX, so
  FX wins (bnd_set.mod L23-25, bnd_flo.mod L27-29), while the loops of
  `bnd_flo!` (FLO_BND), `bnd_ncap_cap!` (NCAP_BND, CAP_BND) and `bnd_com!`
  (COM_BNDNET, COM_BNDPRD) in `src/model/bndmain.jl` go through the types as
  FX, LO, UP. Change 84 repairs all four loops. `src/ext/stc/bounds.jl`
  has GAMS's order in each of its statements (S_CAP_BND, UC_RHS*, S_UC_RHS*).
  The cumulative limits have only LO and UP statements (bnd_cum.mod L23-24,
  L39-40), whose order does not matter.
- Not here: bnd_ucv.mod L56-96 and solve.stc L45-46, L97-98 (the solve
  loops, change 76); sensis.stc L20-27 (the uncertain bounds of a SENSIS run);
  solve.stp L69, L186-191 (a stepped run with STAGES); COM_FR%MX% of
  bnd_elas.mod L24 (74e); the bounds of the extensions, VAR_RCAP, VAR_DAM and
  the like (74f). No refusal is new, gone or reworded.

Check (v4.9.8 references made under Windows), at 1e-9:

- The lower and upper bound of every column of GAMS's matrix on demo12_stc,
  stc3, stcext and stclam, both variants (9,065 to 22,570 columns, 520 to 644
  of them with a bound set). No column is left out: the objective's columns
  that TIMES.jl did not make before change 74c (VAS_UC, VAS_UCR, VAS_EXPOBJ,
  VAS_UPDEV) are compared from the bound table and the declared bounds.
- The bound table against every variable record of GAMS's pre-solve dump, both
  ways, on those and on demo12_stcmx, spines and tradeoff (1,696 to 2,636
  records). Left out: VAS_UC of demo12_tradeoff, which solve.stc changes
  between its solves, before the dump.
- S_FLO_CUM, S_COM_CUM, FLO_CUM, COM_CUM, RC_CUMCOM and SW_PARM from GAMS's
  coef dump to its pre-solve dump on the seven cases. Not compared: CNT, and
  SW_PHASE on tradeoff, which solve.stc has changed by then (the test holds it
  to -1, from the text).
- Every term of GAMS's ES_CUMFLO rows on the four cases, both variants,
  VAS_CUMFLO among them.
- A second set of references, made on Linux, holds a pre-solve dump for two of
  these, demo12_stc and stc3 with REDUCE off, and no matrix: their variable
  records match too.

The whole LP, with TIMESJL_STC_WHOLE_LP=1: run once, with the first commit
of change 74c laid over this one, it was GAMS's on the same four cases, both
variants: rows, columns, coefficients, right-hand sides, bounds and
objective, by name, at 1e-9. That run still had an edit of `eqcumflo.jl`
that read S_FLO_CUM at L44, taken out since; the ES_CUMFLO rows are compared
again without it (above), the whole LP is not. Without change 74c the
differences were in the objective's rows and columns alone.

A deterministic model: all 67 order fingerprints are the same, bounds
included.

What the references reach. Bounds set on columns of GAMS's matrix, by family:
VAS_ACT (432 to 532), VAS_CUMFLO (48; 66 on stc3), VAS_UCRT (20; 24),
VAS_UCRTS (18 to 31), VAS_CAP (2, both from S_CAP_BND; none on stc3) and
VAS_CUMCOM (2, stc3 alone). Of the uncertain data that is S_CAP_BND UP,
S_FLO_CUM UP (also EPS), S_COM_CUM NET UP and S_UC_RHSRT UP; on tradeoff also
'N' records of UC_RHS and S_UC_RHS in the count. Every other statement of the
new file has unit tests with values by hand only
(`test/unit/test_stc_bounds.jl`; the list is U54). Every other family has no bound on a column
in these cases: the storage bound of demo12_stcext (STGOUT_BND LO) sets none.
`bnd_ucw_stc!` with SUC_L and the S_ tables empty gives the same table as the
statements of change 73 it replaces, on hand-made data of the six families.

### Change 74e as built (1 and 2 Jan 2027)

The uncertain data that reach the plain equation files through a text macro,
and eqdamage.mod under STAGES: `src/ext/stc/eq_ext.jl` (v4.9.8).

A term of a stochastic row can have two different SOWs:

- The macros of recurrin.stc L46-49 use the name SOW itself: the row's SOW,
  also where the file has set %SOW% to `,WW` (eqcumflo.mod L16, L26;
  eqobjvar.mod L24). They are COEF_AFMX, COM_FRMX and RTCS_FR.
- `%SHFF%S(..%SOW%)` is `1+RTP_FFCS(..%SOW%)` with the line's own %SOW%: the
  node's SOW where the variable beside it has the node's (`at` of `addterm!`).

What each line becomes, by kind of run. "Plain" is the deterministic text.
SENSIS has %STAGES% `Yes` (maindrv.mod L34): `$IFI %STAGES%==YES` holds,
`$IF %STAGES%==YES` does not. SPINES has %STAGES% YES and, but for the last
rows, the same text as STAGES.

| GAMS (v4.9.8) | Deterministic | STAGES and SPINES | SENSIS (refused; change 76) | Change |
| --- | --- | --- | --- | --- |
| maindrv.mod L28-36, setglobs.gms L345-370, stages.stc L12-16: the tags | `EQ`, `VAR`, %SWX% `,'1'` | `ES`, `VAS`, `,SOW`, `,WW`; %SWX% `,SOW`, %SWTX% `SW_T(T,SOW)$` | plain; %SWD% set to nothing again (L16) | 73 |
| stages.stc L20-21, L185-202 | not compiled | %VAR_UC% YES, SUC_L; fillsow.stc for each attribute | the same | 72 |
| stages.stc L214-232: RTP_FFCS | not declared | six indexes, the last a SOW | five indexes, filled by sensis.stc L30-35 | 72; the readers here |
| stages.stc L238-271: RTP_SAFS, S_COM_FR, RCS_SSFR | not declared | as `stages.jl` | the same | 72; the readers here |
| eqmain.mod L64-65 (eqcapact.mod L36, L44), equ_ext.vda L88-89 (eqcaflac.vda L31-32), L90 (eqactups.vda L45): COEF_AF%MX% | COEF_AF | COEF_AF*(1+RTP_SAFS(R,T,P,S,SOW)) | COEF_AF*SUM(SOW,1+RTP_SAFS(..)) | here |
| eqmain.mod L66 (EQG_CAPACT): no %MX% | COEF_AF | COEF_AF | COEF_AF | 73 |
| eqcombal.mod L110, eqpeak.mod L82, eqobjels.mod L50, bnd_elas.mod L24: COM_FR%MX% | COM_FR | COM_FR*(1+S_COM_FR(..,'1',SOW)) | COM_FR*SUM(SOW,..) | here |
| ppmain.mod L742: RTCS_FR%MX% | RTCS_FR | RTCS_FRMX, when S_COM_FR is DEFINED | the same | 71 |
| `RTCS_FR(..)` in every equation file (list below) | the parameter | with S_COM_FR: RTCS_FRMX+SUM(SW_T2W(SOW,T,W,T0),RCS_SSFR(..,W,T0)) | the same text | here |
| `%SHFF%S`: cal_fflo.mod L17, cal_ire.mod L16 (L37), cal_red.red L21-22, eqptrans.mod L15, pp_actef.vda L52, eqobjvar.mod L83 (L85); in the reports sol_flo.red L14 and sol_ire.rpt L18 (not translated for a stochastic run) | not compiled | 1+RTP_FFCS(.. and the SOW of the line) | 1+RTP_FFCS(..) | here |
| `%SHFF%S` in cal_nored.red L18 | not compiled | the line is there, but %SHP3% is empty: no factor (below) | the same | here |
| eqobjvar.mod L24-25, cal_caps.mod and the cost lines | plain | SUM(SW_TSW(SOW,T,WW), ..) | plain | 73, 74c |
| bnd_elas.mod L21, L26 | no loop | LOOP(SW_T(T,SOW), ..): a bound for each SOW, now each with its COM_FRMX | no loop | 73; here |
| eqdamage.mod L29: S_DAM_COST puts an EPS into DAM_COST | not compiled | yes | yes (`$IFI`) | here |
| eqdamage.mod L69: RTDAM | (R,T,C,'1') | (R,T,C,SOW) for SW_T(T,SOW), and every SOW of DELTA-ATM | (R,T,C,'1') | here |
| eqdamage.mod L95, L106-107: EQ_OBJDAM | DAM_COST | SUM over the nodes WW, S_DAM_COST(..,'1',WW) | L95 and L107 too, beside variables without a SOW | here |
| eqdamage.mod L118, L132: the same in the non-linear form | refused | refused | refused | after M1.7 |
| eqdamage.mod L141-146: the bounds of VAR_DAM | RTDAM(..,'1') | for the SOWs with RTDAM | RTDAM(..,'1') | here |
| eqcombal.mod L109, eqpeak.mod L81: %SWS% | nothing | the product of S_COM_PROJ | the same | 74b |
| equcrtp.vda L75: PRC_DYNUC%MX% | PRC_DYNUC | PRC_DYNUC; in SPINES with $UCRTPSW1(grp,SOW) | PRC_DYNUC | 73; SPINES 75 |
| eqactups.vda L54, L70, L104, L124, cal_ire.mod L37, eqobjvar.mod L85, timslice.mod L36-38, powerflo.vda L367-369 | `MX` is a macro of the file's own (`$SET MX`), not the stochastic one | the same | the same | no work; the gas grid is 74f |
| equ_ext.abs, eqmrkcom.ier | extensions not translated | COEF_AF%MX%, RTCS_FR | the same | their own changes |

A plain COEF_AF stays plain in a stochastic run: AFS (eqcapact.mod L20),
EQG_CAPACT (eqmain.mod L66), EQ(l)_CAPVAC (eqcapvac.mod L27), eqlducs.vda L103
(the 'UP' of EQ_SUDLOAD) and resloadc.vda.

**Who reads RTCS_FR, and what each gets.** `gparam(tm, "RTCS_FR")` gives the
macro when `tm.tags.stochastic` (a flag, tested before the name), so a builder
of rows needs no line of its own. Without S_COM_FR it is the parameter.

| GAMS | Julia | Gets |
| --- | --- | --- |
| cal_fflo.mod L25, L32, L42, L49; cal_ire.mod L27, L40; eqcombal.mod L31, L46, L76, L79; eqstgflo.mod L25; eqstgaux.mod L37, L40 and eqstgaux.lin L36, L39; eqstgtss.mod L29 | the contexts of `eqcombal.jl` and `eqstgtss.jl` | macro |
| cal_nored.red L28; cal_red.red L44, L47, L57 | `cal_red.jl` (2) | macro |
| eqptrans.mod L25, L35; eqire.mod L27, L36, L48; eqirebnd.mod L28, L50; eqfloshr.mod L24, L31; eqflomrk.mod L79, L88, L95; eqpeak.mod L78 | `eqptrans.jl`, `eqire.jl`, `eqirebnd.jl`, `eqfloshr.jl`, `eqflomrk.jl`, `eqpeak.jl` | macro |
| uc_flo.mod L34, uc_ire.mod L33, uc_com.mod L31 | `equserco.jl` | macro |
| pp_actef.vda L70, L76; eqcaflac.vda L24, L44, L50; eqashar.vda L48, L53, L75; eqactups.vda L139, L142; resloadc.vda L78, L86, L97 | `pp_actef.jl`, `eqcaflac.jl` (2), `eqashar.jl`, `eqslsift.jl`, `resloadc.jl` | macro |
| powerflo.vda L297, L323 | `powerflo.jl` (2) | macro; not checked (74f) |
| ppmain.mod L742 (writes) | `src/prep/ppmain_tsattr.jl` | RTCS_FRMX or RTCS_FR by the symbol table (`rtcs_fr_target_stc`), through `gvalues` |
| stages.stc L267 (RTCS_FRMX) | `src/ext/stc/stages.jl` | the parameter, through `gvalues` |
| sol_flo.red L36, L42; rptmisc.rpt L57, L121, L126 | `src/report/sol_flo.jl`, `rptmisc.jl` (2) | the parameter, through `rpt_param`; the reports of a stochastic run are not translated |

No file of coefmain.mod or coef_ext.vda reads it, nor does `src/coef/`. RTP_FFCS is
written by stages.stc L215-230 (`stages.jl`, through `gput!`) and read by the
equation files of the table above through `rtp_ffcs_stc`; `sol_flo.jl` stops on it.
A run that starts from a GAMS dump is the same: RTCS_FRMX is there what GAMS
wrote, the symbol table shows no RTCS_FR, and the macro is put together in
TIMES.jl. That is how the whole-LP checks run.

**cal_nored.red applies no shape factor.** L15 opens with `$SETLOCAL SHP3 ""`;
L18 and L19 then give SHP3 its text with `$SET`. `%SHP3%` takes the local value
first (G62), so it is empty in L27, and a run without REDUCE YES multiplies an emission
flow by neither 1+RTP_FFCS nor 1+RTP_FFCX. cal_red.red (REDUCE YES) uses `$SET`
throughout and has both. TIMES.jl had the RTP_FFCS factor in both; the matrix of
demo12_stcdat with REDUCE off showed 99 coefficients too many (45 in
ES_CUMFLO, 54 in ES_OBJVAR), and a small GAMS program of L15-19 confirmed the
reason. `cal_nored!` now has no RTP_FFCS. Its RTP_FFCX factor, wrong by the
same lines, is left: it concerns deterministic runs, and no TIMES_Demo
reference with REDUCE off has such a factor on an emission flow (request-cal_nored).

**The order of addition in RTCS_FR.** GAMS puts a macro into the line as text, and
L48 has no brackets around its two summands. All 63 uses of RTCS_FR in the
v4.9.8 files are written `(1+RTCS_FR(..))`, none without the `1+`. So GAMS adds
1 and RTCS_FRMX first, then the SUM, which is added up by itself. The first version added
RTCS_FRMX and the SUM and then the 1. The two differ in the last digit, and
that decides whether a coefficient exists when the share of a timeslice is 0 in one
period of stage 2 and the SOW has a multiplier in a later one (an S_COM_FR of 0,
then one of 1.3): 1+RTCS_FR is then 0 or a residue of about 1E-16. A residue is a coefficient for the $-conditions,
and GAMS's matrix keeps it: 32 in each variant of demo12_stczfr (below). `gv` of the macro now gives the two summands
(`RtcsFrVal`), and `1 + gv(..)` in the equation files adds them in GAMS's order. Any other use
of the value is an error. Where RTCS_FRMX is -1 (no COM_FR in the slice) the two
records of RCS_SSFR (year '0' and T, stages.stc L270) cancel, and the sum is exactly 0 in both orders.

The other macros and settings of this change, looked at for the same fault:

| Text | In the line | Julia |
| --- | --- | --- |
| COEF_AFMX (recurrin.stc L46), no brackets: `COEF_AF*(1+RTP_SAFS)` | after a factor in eqcapact.mod L36 and eqcaflac.vda L31: (COEF_CPT*COEF_AF)*(1+RTP_SAFS). First in the product in eqcapact.mod L44, eqcaflac.vda L32 and eqactups.vda L45 | COEF_AF*(1+RTP_SAFS) first. The last digit can differ, a zero cannot: a product is zero by its factors alone. Left, as accepted (below) |
| COM_FRMX (L49), no brackets: `COM_FR*(1+S_COM_FR)` | after a factor in eqcombal.mod L110, eqpeak.mod L82, bnd_elas.mod L24 and, inside the brackets of a divisor, eqobjels.mod L50 | the same answer. No line divides by the macro outside brackets. Left, as accepted (below) |
| the factors 1+RTP_SAFS, 1+S_COM_FR | in brackets in the macro, two summands | the same order |
| `%SHFF%S`, `%SHFF%X` (setglobs.gms L353): `1+RTP_FFC` | every `$SET` that uses them puts brackets around the sum | the same order; its place in the product as for COEF_AFMX |
| S_DAM_COST (eqdamage.mod L107) | one factor | no sum |
| %SWS% (eqcombal.mod L109, eqpeak.mod L81; 74b) | a product in front of COM_PROJ | no sum |
| PRC_DYNUCMX, the Q_ and Z_ macros (L69-175; SPINES, change 75) | a condition, or a name | no arithmetic |
| `SUM(SOW,1+..)` of L37 (SENSIS, change 76) | not built | for change 76 |

`dam_prep!` is entered under STAGES for a DAM_COST without a record too, which
prep_ext.stc L39 makes DEFINED (U11), and the stand-in for L29 is gone. The
test of M1.5 change 23 that held the earlier entry (`test_m15_damage_no.jl`) now
asks for L68 and L29 there.

Checks:

- The whole LP (rows, columns, coefficients, right-hand sides, bounds and
  objective, by name, at 1e-9) against GAMS's matrix, v4.9.8 references made
  under Windows. demo12_stc, stc3, stcext and stclam, both variants, were
  equal before this change and are equal after it. demo12_stcmx stopped
  before it (no RTCS_FR in its dump) and is equal now: 17,307 rows and 66,535
  coefficients with REDUCE off, 6,485 and 39,899 with REDUCE. From its DD file, past
  the refusals, it gives GAMS's matrix too (with REDUCE).
- demo12_stcdat, the new crafted case, against its GAMS 54 reference (v4.9.8,
  made on Linux, 1 Jan 2027): the whole LP is equal too, 17,127 rows and 66,701
  coefficients with REDUCE off, 6,557 and 40,569 with REDUCE. All data come from
  GAMS's pre-solve dump, none from a stand-in, so this tests the equations
  and the bounds. What eqdamage.mod's data statements leave (DAM_COST with the
  EPS of L29, SWW, RTDAM and the DAM_ parameters) was compared apart, from GAMS's
  `coef/` dump to its pre-solve dump: no difference. Of all symbols of that step only the
  scratch scalars DUR_MAX and F differ, which solve.stc (L114-133)
  sets again before the dump. The term of eqobjinv.mod L296 still
  stops a STAGES run in that step; the check goes past it, and it writes none of
  these symbols. So were the steps from `init/` to
  `prelv/` and from `ppm/` to `coef/`, all symbols. Not compared: `input/` to
  `init/` (init_ext.vda L133) and `prelv/` to `ppm/` (ppm_ext.vda L76-83) stop.
  GAMS records the bound 0 of VAS_DAM(..,'FX','2') also for TRACO2, which
  has one FX step (L67), so that its rows hold only '1' (L140). TIMES.jl bounds only
  the columns it makes; the test takes these from `dam_ub`.
- The statements against GAMS 54 on random data: recurrin.stc L46-49 through
  the file itself, `%SHFF%S` at the row's SOW and at the node's, and
  eqdamage.mod L28-31, L69 and the nodes of L95, copied word for word, on
  small sets with two to six SOWs, missing records, SOWs that die, a year that
  is no milestone, and EPS records (not in RCS_SSFR, where stages.stc L268
  leaves none). 59 runs, 309,944 values compared, none different. These runs
  did not see the order of addition above: none had a share of 0 in one
  period and a multiplier in a later one.
- 2 Jan 2027, GAMS 54.6.1 on random data with such shares: ppmain.mod
  L720-721, L723, L731, L741-743, fillsow.stc, stages.stc L251-271 and recurrin.stc,
  as they stand, on demo12's sets (year '0' last) with the event trees of demo12_stcmx and demo12_stc3; 12
  runs, 134,553 random S_COM_FR records, 22,141 of them EPS. Bit for bit: 1+RTCS_FR,
  352,800 values, 0 different. From TIMES.jl's own stages.stc step on the same data: RCS_SSFR,
  244,192 records, 0 different, and S_COM_FR, 126,144, 0 different. Of 15,993 zero shares with
  both records, 823 leave a residue in GAMS and the same 823 in TIMES.jl. The
  first version's order on the same data: 30,749 values different, 339 of them zero
  on one side only. Of the zero shares 5,997 have RTCS_FRMX -1; none of these leaves a residue.
- The products, same runs: a factor times COM_FRMX, 41,458 of 246,960 values
  differ in the last digits (at most 2 units), a factor times COEF_AFMX, 55,550 of 444,528; a
  zero or EPS on one side only: none. Multiplied in GAMS's order all are equal.
  Accepted as it is: for both macros the order of the products moves a value by at most 2 units in the
  last digit, far inside 1e-9, and never makes it zero on one side only.
- demo12_stczfr, a new crafted case with such shares: TIMES.jl, from
  the DD files, has 32 residue coefficients in each variant, in ESG_COMBAL and, with REDUCE
  off, ES_PTRANS. The first version's order had 8. GAMS, given the same numbers in a small program, leaves the same
  five residues of 1+RTCS_FR. HiGHS solves the TIMES.jl model (2.4255E7 in both variants).
  Against its GAMS 54 reference (v4.9.8, CPLEX and HiGHS, both variants, made on Linux, 2 Jan 2027) the
  whole LP is equal, the residues too, which the comparison tests relative to their own size: 17,378 rows,
  19,329 columns and 67,058 coefficients with REDUCE off, 6,556, 9,065 and 40,422 with REDUCE. Counted in
  GAMS's matrix (coefficients below 1E-12): 32 with REDUCE off, 28 in ESG_COMBAL and 4 in ES_PTRANS, and 32 with
  REDUCE, all in ESG_COMBAL; they are between 3.0E-17 and 7.2E-17, and the next smallest coefficient is 5.7E-4. So
  CONVERT writes them out. Here too the data come from GAMS's pre-solve dump.
- A deterministic model: all 67 order fingerprints are the same.
- `test/unit/test_stc_eq_ext.jl`, without GAMS. The five residues are held by a
  test that is red with the other order, and the plain COEF_AF of EQG_CAPACT by
  one that is red with COEF_AFMX there. One test holds the two halves
  of S_COM_FR together: RS_FR(S,TS)*(1+RTCS_FR(S,TS)) is
  COM_FRMX(S)/COM_FRMX(TS) for each SOW.

What the cases reach. Each uncertain parameter was taken out of the data, and
the coefficients and right-hand sides that change were counted:

- demo12_stcmx: RCS_SSFR (12 coefficients of ES_PTRANS with REDUCE off, 12 of
  ESG_COMBAL with REDUCE) and RTP_SAFS (one right-hand side of ESL_CAPACT).
  Not COM_FRMX (its demand is balanced at ANNUAL, where the factor is 1) nor
  RTP_FFCS (its records are on a flow that takes no shape factor), nor a damage cost.
- demo12_stcdat: RTP_FFCS in ESE_ACTEFF and ESE_COMBAL (15 and 63); in
  ES_CUMFLO and ES_OBJVAR 45 and 57 with REDUCE, none and 3 (the gas trade)
  with REDUCE off; and 3 in ESG_COMBAL with REDUCE, in ES_PTRANS without. RTP_SAFS in ES_CAPLOAD, ESL_CAFLAC and ESL_CAPACT (26, 6, 2);
  RCS_SSFR in ESE_COMPRD, ESG_COMBAL, ES_PEAK and ES_PTRANS; COM_FRMX in the
  right-hand sides of ESG_COMBAL and ES_PEAK (12 each); S_DAM_COST in ES_OBJDAM (without it 237
  coefficients and its 3 rows change).
  With REDUCE its record of stage 1 tells the node's SOW from the row's in
  RTP_FFCS: with the row's, 12 coefficients of ES_CUMFLO and 18 of ES_OBJVAR
  change. With REDUCE off nothing does, and the gas
  trade's term of eqobjvar.mod L83 is the same with either SOW (U57).
- No case reaches: COM_FR%MX% of bnd_elas.mod L24 and eqobjels.mod L50 (they need
  an elastic demand beside S_COM_FR); DELTA-ATM (the climate module);
  EQE_CAPACT and EQE_CAFLAC with RTP_SAFS.

Left (the unconfirmed cases are in U57): `damage_unported` stops a run with %DAMAGE% NLP when
DAM_COST has records before L28; with S_DAM_COST alone it would not stop, and
the linear form would be built. Nothing wrong can run today, since a STAGES run is refused;
it belongs with the refusals of 74g. ppm_ext.vda L76-83 (RP_FFSGG, 71b) still
stops a run from DD files with S_FLO_FUNC. No refusal is new, gone or
reworded.

### Change 74f as built (2 Jan 2027)

The power-flow grid and the gas grid in a run with STAGES YES, v4.9.8. Change
73 had already put the tags on every row and term of powerflo.vda. One function
was wrong, `powerflo_vars!`, and the gas grid does not exist in such a run.

Two things hold for SPINES YES too, which sets STAGES YES (maindrv.mod L35):
the declarations of L209-219 and the clear of GG_KGF. The rows do not: there
equ_ext.vda L74 makes %VAR% the macros `Z_` of recurrin.stc L127-175, and those
of the capacities read SOW 1 alone (L147-154), so L279, L285-287 and L351-358
take VAS_XCAP, VAS_CAP and VAS_NCAP at SOW 1. That is change 75 and is not in
TIMES.jl. The table is for STAGES YES.

The texts of L209, L211, L229, L231, L254, L283, L349 and of the tags in L407
are what GAMS 54 makes of them at the place of the line: compile-only programs
that include maindrv.mod and write the expanded text with `$ECHO` (2 Jan
2027). The other lines follow from the same values of the tags.

| powerflo.vda (v4.9.8) | Text under STAGES YES | TIMES.jl | Before this change |
| --- | --- | --- | --- |
| L209-211: GRIDIO, XCAP (positive), COMAUX (free); L401: GRIDIO again | `VAS_GRIDIO(R,YEAR,C,C,S,IO,WW)`, `VAS_XCAP(R,YEAR,ITEM,WW)`, `VAS_COMAUX(R,T,C,S,WW)` | `powerflo_vars!` | **wrong**: the VAR_ names whatever the tags, so every builder stopped with a `KeyError` |
| L213-219: the row declarations | `ES_GR_x(..,T,WW)` | `eqtag`, `swt` | right |
| L224: the reference node's angle | `VAS_COMAUX.FX(R,T,C,S,SOW)=EPS`: every T, S and SOW | `bnd_powerflo!` | right on the columns the rows made, once they are declared |
| L229: the discrete candidate lines | `SUM(SW_TSW(SOW,V,W),VAS_DNCAP(r,v,p,W),unit)`: one bracket pair holds both the sum and `,unit`, so by the text it does not compile (not tried) | refused in every run (`ptdf_mip`) | not reached |
| L231: VAR_GRVIRT | `SUM(IE(XPT),VAS_IRE(r,t,t,p,'ACT',s,ie,SOW))` | `grvirt!` | right |
| L234-246: GR_CAPUP, CAP_BND, RTP_VARP of a candidate line | no tag: the deterministic CAP_BND alone. An S_CAP_BND bounds VAS_CAP (bnd_set.mod L31-33) and does not change GR_CAPUP | `ptdf_candidates!` | right |
| L247: the virtual flow is free | `VAS_IRE.LO(..,'EXP',SOW)=-INF`, every SOW | `bnd_powerflo!` | right |
| L254-340: POWFLO, PTDFLO, VIRTCAP, VIRTBND, GENALL, DEMALL | the row at `SW_T(T,SOW)`, every variable at `,SOW` | `eq_gr_powflo!` to `eq_gr_demall!` | right |
| L343-358: XBND | the capacity as `SUM(SW_TSW(SOW,V,W),VAS_NCAP(R,V,P ,W))`: the SOW alive in the vintage's period | `eq_gr_xbnd!` (`at = v`) | right |
| L363-370: IREAUX in EQ_COMBAL and EQ_PEAK | `,SOW` | `ireaux!` | right |
| L402-433: OBJBAL | `EQ_OBJBAL(RDCUR(R,CUR),SOW)`; L407-408 set %SOW% to `,WW` inside `SUM(SW_TSW(SOW,T,WW),..)` | `eq_objbal!` (`at = t`) | right |
| L437-459: RPTB | the reports of a stochastic run | not translated | not reached |

**gasgrids.vda.** It has no tag: its rows name `VAR_IRE` and `VAR_ACT`, which
a stochastic run has not declared when they are compiled. It is never
compiled there: init_ext.vda L133 (`$ IF %STAGES%==YES $CLEAR GG_KGF`) empties
GG_KGF at compile time, and L8 exits at each of the three includes. Seen in
GAMS 54: with GG_KGF data, CARD(GG_KGF) is 0 at all three under STAGES YES and
positive without it. So a gas pipeline is an ordinary trade process in a
stochastic run. Nothing is refused and nothing was to be translated; the DD
reader already does the clear. A SENSIS run has %STAGES% `Yes`, is not
cleared, and keeps its gas grid (change 76). Only GG_KGF is cleared: GG_PRBD
still makes the gas nodes grid nodes (L42-51).

Two crafted cases reach the lines above: demo12_stcgrid the phase-angle rows,
the trade bound and the costs, demo12_stcptdf the PTDF rows (L70 takes the
reactance off each node with PTDF data, so one grid cannot have both). Some
terms are in neither, and were checked by reading only (U60):

- ES_GR_GENALL: the imports (L298-303) and the net storage output (L304-306);
- ES_GR_DEMALL: the exports (L325-331) and the withdrawals (L336-338);
- EQ_OBJBAL: the cost on VAS_COMPRD (L409-410);
- an uncertain coefficient: no case has S_COM_FR (RTCS_FR, L297 and L323) or
  S_FLO_FUNC (RTP_FFCS, in the flow term of L296, L322 and L415). What differs
  by SOW is the investment cost (S_NCAP_COST) and the bound of VAS_CAP
  (S_CAP_BND), so no row of powerflo.vda has another coefficient in another SOW.

The two variants of demo12_stcgrid have different optima, 24,279,472.94 with
REDUCE YES and 24,239,930.26 with REDUCE off, in TIMES.jl (HiGHS) and in GAMS (D99):
ES_GR_XBND counts the capacity of a line only where PRC_CAP holds (L349-358).
With REDUCE off REG1 has PRC_CAP for the line and for IMPELC1, both without a
cost, so its trade bound costs nothing to widen; REDUCE YES takes PRC_CAP away
(pp_reduce.red L20-43), and REG1's bound then reads the line's capacity in
REG2, which has a cost. Without `pfx.dd` the optima are equal. The whole LP
equals GAMS's in both variants (layer 2 at 1e-9, 2 Jan 2027).

The crafted case demo12_stcptdf has the PTDF rows, with a candidate line whose
cost and capacity bound differ by SOW. TIMES.jl makes 7,243 rows and 9,803
columns with REDUCE YES, 17,969 and 20,007 with REDUCE off, among them 96 rows
ES_GR_PTDFLO, 184 ES_GR_VIRTCAP and 23 ES_GR_VIRTBND in each, and the optimum
24,236,117.74 in both (HiGHS). Its GAMS reference was made on 2 Jan 2027, and
the whole LP equals GAMS's in both variants (layer 2 at 1e-9). Both cases have
rows worked out by hand in `test/unit/test_stc_grid.jl`.

### Change 88 as built (2 Jan 2027)

With REDUCE not YES an emission flow (any auxiliary flow in RPC_EMIS) has no factor 1+RTP_FFCX in the rows that
take it through `%cal_red%` (cal_nored.red L15-19 and L27, v4.9.8; D87). Change
74e had taken out the other factor, 1+RTP_FFCS.

**Shown in GAMS.** A small program (GAMS 54.6.1, no TIMES data) includes
cal_nored.red and cal_red.red themselves, with a vintaged and a non-vintaged
process and RTP_FFCX 0.5:

| `%7` | cal_nored.red, vintaged / not | cal_red.red, vintaged / not |
| --- | --- | --- |
| empty | 1 / 1 | 1.5 / 1 |
| V | 1 / 1 | 1.5 / 1.5 |
| T | 1 / 1 | 1 / 1 |

**The balance and the peak keep the factor.** cal_fflo.mod L16-18 sets its own
SHP1 with `$SET` alone. So with REDUCE off the rows that take the flow from it,
the commodity balance (eqcombal.mod L27, L72) and the peak equation
(eqpeak.mod L44, L65), have 1+RTP_FFCX, and the cost of the same emission has
not.

**Where RPC_EMIS comes from.** The header of `src/model/cal_red.jl` said it
stays empty with REDUCE NO. It does not. init_ext.vda L105 fills it from
FLO_EMIS, pp_prelv.vda L88 clears it, and ppm_ext.vda L97 fills it again
whatever REDUCE is. None of the three asks for an emission commodity (ENV):
L24-31 and L97 take any auxiliary flow given as a factor on a source flow, by
FLO_EMIS, FLO_EFF (init_ext.vda L96 adds it to FLO_EMIS), VDA_EMCB (emissions
only, init_ext.vda L100) or FLO_SUM with the commodity as its own group. With
REDUCE unset, pp_reduce.red L48-56 adds the emissions given by FLO_SUM on input
flows.

**The same pattern elsewhere.** A search of every file of v4.9.8 for a
`$SETLOCAL` followed by a `$SET` of the same name finds two: this one, and
eqcumflo.mod L15-16 (SW1 and SW2), which `eqcumflo.jl` already follows.

**demo12_ffcx against GAMS.** From the DD files and from GAMS's input dump,
every step, the matrix (8,700 rows with REDUCE off, 3,238 with REDUCE YES) and
the objective pass in both variants. GAMS/HiGHS gives 23,968,513.4585 with
REDUCE off and 23,969,562.5056 with REDUCE YES.

**demo12_ffcx, TIMES.jl with HiGHS, before and after.** Coefficients are those
of the gas flow of vintage 2015 in 2030 (RTP_FFCX 0.4). The rows of EQ_CUMFLO
and VAR_CUMFLO are in scaled units: the emission divided by 10 (`%CUFSCAL%`,
eqmain.mod L16; eqcumflo.mod L39). The limit of 1,000,000 in `ffcx.dd` is so an
upper bound of 100,000 on VAR_CUMFLO (bnd_cum.mod L24).

| | Old, REDUCE off | New, REDUCE off | REDUCE YES |
| --- | --- | --- | --- |
| EQ_CUMFLO (scaled) | 126 | 90 | 126, as 242.3 on the activity |
| EQ_OBJVAR | 6.572 | 4.694 | on the activity |
| EQE_COMBAL of ELCCO2 | 84 | 84 | 84, as 161.5 on the activity |
| VAR_CUMFLO, the cumulative emission (scaled; limit 100,000) | 100,000 | 79,349 | 100,000 |
| Objective | 23,969,562.5 | 23,968,513.5 | 23,969,562.5 |

### Change 91 as built (2 Jan 2027)

The DD reader put in the `%name%` of a line first and its arguments `%1`, `%2`,
... in a second pass. GAMS makes one pass (G183). `gsubst`
(`src/dd/compile.jl`) now does the same.

**GAMS's rule.** Small programs without TIMES data, GAMS 54.6.1, compile only.
Here A is `aa`, B is `bb`, ONE is `1`, PCT is `%`, NOPE is not set, argument 1
is `first`, argument 3 is empty, argument 10 is `tenth`, argument 11 is
`eleven`, and there is no argument 12.

| Written | GAMS, and TIMES.jl now | TIMES.jl before |
| --- | --- | --- |
| `x%1y` | `xfirsty` | the same |
| `%10`; `%12` | `tenth`; nothing | the same |
| `%01`; `%0` | `first`; the file's path | as written |
| `%3%ONE%%3` | `1` | nothing |
| `%1%ONE%` | `first1` | `eleven` |
| `%1%`; `%1A%` | `first%`; `firstA%` | the same |
| `%A%B%`; `%A%%B%`; `%%A%%` | `aaB%`; `aabb`; `%aa%` | the same |
| `%NOPE%`; `%NOPE%1%` | `%NOPE%`; `%NOPEfirst%` | the same |
| `%NOPE%A%` | `%NOPEaa` | as written |
| `%`; `% A%`; `%*` | as written | the same |
| `%$X`; `%NOPE%$X` | `$X`; `%NOPE$X` | as written |
| `%PCT%A%PCT%` | `%A%`, not read again | the same, but `aa` in code after a `$IF` and on a line that starts with `%` |
| `%PCT%1` | `%1`, not read again | `first` |

The rule is the same on every kind of line tried: data, `$SET`, `$SETGLOBAL`,
`$SETLOCAL`, `$EVAL`, `$IFE`, `$IF` with the code after it, `$BATINCLUDE`
arguments (the quotes are read after the substitution), `$GOTO` and `$LABEL`, `$ECHO`, and a line that becomes a dollar
line or a comment by it. The whole line is done first: in
`$SHIFT SET X '%1'` the `%1` is the argument before the shift, and in
`$SET A 'x' SET B '%A%'` B takes the old A. In a comment line nothing shows.

**Once for each line.** The reader substituted some lines twice: the code after
a `$IF`, and a line that starts with `%`. Now `ginclude!` does it once, where the
line is read.

**End-of-line comments.** GAMS takes the `$EOLCOM` comment off the line as
written, before the substitution, on dollar lines too, and not inside quotes.
The reader did not do so on dollar lines. Now it does. GAMS stops (error 286)
when the sign in use is set again; TIMES.jl goes on with it, as before.

**The source, v4.9.8.** All 4,193 lines with a `%` were searched. On 71 places an
argument stands right before a `%name%`. The two rules differ there only when
the name's value starts with a digit, and that is possible on two lines:

| Line | What the old rule did | What follows |
| --- | --- | --- |
| rptlite.rpt L134, `$IF "%3%SOLVEDA%%3"=="1" $EXIT` | read argument 31, so the `$EXIT` was missed when there is no third argument | STAGES and SPINES: the compile of the report files stopped. SENSIS: it went on into reports GAMS skips |
| prepxtra.mod L85, `%G2X6%%1%X2%==YESSAVE5` | read argument 15 when X2 is 5 | nothing: L84 empties X2 whenever `%G2X6%%1` is YESSAVE, so L85 is false under both rules |

The code after a name that is not set differs on coef_alt.lin L44
(`'%OBLONG%%LINFLO%'==YES1`, OBLONG not set), false under both rules. No other line
of the source gives another text in any run file of the repository.

A run with v27.0.0 does not reach rptlite.rpt: `run_model` sets SOLVE_NOW NO in
its copy of the run file, and the tag refuses STAGES and SENSIS.

**The file in an error message.** A statement still open at the end was reported
under the run file's name with the line number of another file. An error
now names the file and the line the text stands on, also when the statement
began in one file and the fault is in the next (`gstatements!`).

**Proof.**

- 75 lines of the unit test, 4,000 random lines on `$ECHO` and 895 random set
  elements were compiled by GAMS. All equal, except nine that hold `%SYSTEM.NOPE%`, a name
  GAMS does not know (its error 449). The old rule was wrong on 183 and 14 of
  the random ones.
- All 191 run files (143 under `reference/dd`, demo12 and 47 fixtures), each
  compiled whole and up to maindrv.mod. Before, 373 of the 382 compiled. Of
  these, 371 give the same globals, symbols, records, labels, include list and
  queued statements. The other two are demo12_sensis and its fixture: 14 included files
  fewer, and four report parameters no longer marked as assigned. The nine that
  stopped (demo12_stc, stc3, stcdat, stcext, stclam, stcmx, stczfr, spines and
  tradeoff) now compile to the end.
- GAMS's own input dumps and include lists (`scripts/m14_probe.jl`): for
  the 142 crafted cases that have a v4.9.8 reference, both variants, 284 of 284 agree in
  every set and parameter, the label order and the include list.
- The solve runs with GAMS/HiGHS, whose listings hold the report files too: the
  include list equals GAMS's in all 26 compared (the nine cases above, sensis, uc,
  lin and alt, both variants).

**Left as it was.** `%SYSTEM.FILESYS%`, `%gams.idir1%`, `%sysEnv.X%` and the other
names of GAMS's own tables stay as written, where GAMS has a value.
`%SYSTEM.INCPARENT%` is empty here; GAMS gives the including file. After
`$SETARGS X1 X2` with more than two arguments GAMS gives X2 all the rest; the
reader gives it the second only. In the source the names cover the
arguments, or the last one is `*` (solsysd.v3 L6). `$ONEOLCOM`, `$OFFEOLCOM`,
`$INLINECOM` and `$ONINLINE`, which the source does not use, stop with a message
as before. A comment behind a `$LABEL` line, and a second `$EOLCOM` with the sign
already in use, are accepted; GAMS stops on both.

### Left open by changes 74a and 74b (1 Jan 2027)

Found by lane C and its second readers. None lets a stochastic model through: the run is refused elsewhere.

| For | What | Where |
| --- | --- | --- |
| 74g, before the refusal of STAGES goes | The tags are built once, when the model object is made, from SW_T, SW_TSW and SOW as the data then holds them. From the DD files or an early checkpoint these are empty until `stages_stc!` has built them (maindrv.mod L65, the tags at L66), so the tags need filling again after it, before the model is generated | `src/model/sow_tags.jl` |
| 74g | Six places read STAGES, SPINES or SENSIS in their own way and could read `switch_yes`, `stages_switch` or `stages_yes`: `stp_unported` (solve_stp.jl) and `eqobjinv_prep_unported` (eqobjinv_prep.jl) do not list quoted values, the second nor SPINES or SENSIS alone; `objann_on` and `objann_unported` (eqobjann.jl); coef_ext.vda L75 (coef_ext.jl); `stages_at_init_ext` (`src/dd/controls.jl`). Two of them change data on the way to the refusal: `eqobjann_prep!` called on a coef dump writes OBVANN with OBJANN YES and a quoted STAGES, and coef_ext.vda L75 keeps RPCG_PTRAN with SPINES YES and SENSIS YES, where GAMS does neither | as named |
| 75 | `stp_model`, the model of one step of a TIMESTEP run, builds its object with the inner constructor and does not call `mod_vars_stc!(tm)`. When SPINES with TIMESTEP is translated it must, after its tags are made: without it a term written with `tagged=false` finds the VAR_ family still declared and makes a VAR_ column, with no error | `src/model/bnd_stp.jl` |
| Text | `sow_tags.jl` cites v4.9.7 in its header and ten docstrings (setglobs.gms L345-348 and L363-365, stages.stc L12-15, maindrv.mod L65-67, bnd_set.mod L23-25, bndmain.mod L42); `POWERFLO_VARS` cites powerflo.vda L196-199 for the declarations, in v4.9.8 L208-211; the header of `mod_vars.jl` calls the stochastic expansions out of Phase 1 scope | as named |

### Change 81 as built (1 Jan 2027)

dynslite.vda L114 (v4.9.8), `%MODEL_NAME%.HOLDFIXED=1`: a row whose
variables are all fixed is now checked before `holdfixed!`
(`src/ext/vda/dynslite.jl`) removes it, and the run stops where the row's
constant misses by more than 1e-6. Before, the row was removed unseen and
the run could end `OPTIMAL` with a constraint broken: on demo12_tsoff, a
user constraint with an FX right-hand side (bnd_ucv.mod fixes its slack) on
a capacity that is fixed too.

- What GAMS 54.6.1 does is G134: an absolute limit on its own sum, 1e-15 by
  default (the model attribute `tolInfeas` not set; TIMES v4.9.8 never sets
  it), and the end of the job at that SOLVE, in a stepped run at that step.
- The limit here is TIMES.jl's own: above 1e-6, absolute, the run stops;
  above 1e-15 and up to 1e-6 the row is removed with a warning that names
  it. 1e-6 is where CPLEX would have refused the row had it stayed; HiGHS
  would at 1e-7. The larger is taken: CPLEX is the reference solver, and a
  run that it accepts must not stop here.
- **Limit 1, not GAMS's behaviour: by default GAMS stops from 1e-15 on,
  TIMES.jl goes on with a warning up to 1e-6.** TIMES.jl cannot repeat
  GAMS's sum: the constants of both sides are one number before the row reaches
  `holdfixed!`. In EQL_CPT and EQG_CPT (eqcpt.mod L18-27) CAP_BND 2838.5,
  NCAP_PASTI 2831.2 and a VAR_NCAP fixed at 7.3 miss by 1.8e-13 here and
  hold in GAMS. An allowance computed from the row that is left (the first
  version of this change) stopped such runs, so the limit is fixed.
- **Limit 2, not GAMS's behaviour: a row whose only free variable has an EPS
  coefficient is checked too.** Its JuMP row has no such term. Above 1e-6
  TIMES.jl stops with its own message, where GAMS keeps the row and the
  solver reports the model infeasible; up to 1e-6 the row is removed.
- No feasible row stops below very large numbers. 3000 constructed capacity
  rows (constants on both sides, one to two past and one to two new
  vintages, capacities up to 500,000), run in GAMS and here: of the 1705
  that GAMS passes, 1365 are removed silently, 340 with a warning and none
  stops. Of the 1295 that GAMS stops, 397 stop here (every row that misses
  by more than 1e-6), 822 are warned of and 76 removed silently.
- Rounding stays below 1e-6 while the absolute values of a row's n constants
  and terms add up to less than 9e9/(n + 2): 7.5e8 for ten numbers. Made-up
  rows of two and of five capacities that hold on paper missed by up to 7.7e-7
  with capacities up to 1e9, and by more than 1e-6 with capacities up to
  1e10. A run that GAMS solves can still stop beyond that size, on a row of
  limit 2 when the solver's feasibility tolerance is set wider than 1e-6, and
  on any all-fixed row when a run sets `tolInfeas` above 1e-6, which TIMES.jl
  does not read.
- The message names the rows, the first 20 and the number of the rest. All
  rows are checked before anything is changed: a stop leaves the model as it
  was, its right-hand sides too.
- A free row (=N=) with a fixed variable not at 0 stopped with a MethodError
  here (it has no right-hand side to move the term to). It passes now, as in
  GAMS.

Check (Linux): `test/unit/test_holdfixed_rhs.jl`, on the public fixture
demo12_tsoff with its state changed: the slack-form user constraint and an
ordinary row (EQE_CPT with CAP_BND and NCAP_BND fixed), each and both, and
the same rows with constants that hold; EQL_CPT and EQG_CPT with CAP_BND and
NCAP_PASTI, through `generate!`; then rows made by hand for each sense, the
two limits, rounding, the infinities, a free row, EPS bounds, an EPS
coefficient, more than 20 rows, a second call after a stop and a row that
keeps a column. The LP of every public fixture is unchanged (the order
fingerprints), and the 14 rows of EQ_ACTRMPC on demo12_tsoff_disp still
pass.

Left as it was: `gconstraint!` tests a row that never had a variable
exactly, where GAMS by default allows 1e-15.

### Time

About four to five working days, longer than the two to three given at the
check-in of 19 Nov 2026: reading the files showed the solve loops (change
76) and SPINES (change 75), which need their own harness and macro work.
Elastic demand (change 69) comes first, about half a day. With them done,
every item of the gate is translated, and the gate question is asked again
after a nightly pass on the merged stack.

## Crafted cases made to abort, as built (18 Dec 2026)

`make_reference.py`'s `finish` marked CHECK on any non-zero GAMS return
code, so a crafted case made to stop with a FATAL QA error was CHECK on
every run. A case of `reference/crafted.toml` may now say how it must end:
`expect_abort = { returncode = 3, message = "*** FATAL QA ERROR" }`. Every
run of it must return that code, with an abort line of its listing
(`**** Exec Error ...`) holding the message; then it counts as a clean end.
Another code, another message, or a run that does not abort is CHECK, and a
missing dump is still CHECK. Each run records its abort lines
(`abort_lines`), the manifest the check (`abort_check`) and the status.
Only demo12_v498q is marked.

Check: `reference/python/test_expect_abort.py` (made-up manifests);
`finish` on a copy of demo12_v498q's v4.9.8 reference: CHECK without the
field, OK (aborted as expected) with it.

## The QA log compare on Linux, as built (18 Dec 2026)

`qa_text` writes "\r\n" at each line end, as GAMS does on Windows. GAMS
54.6.1 on Linux writes "\n", so `qa_compare` (`src/prep/qalog.jl`), which
split both texts on "\r\n", failed every reference made on Linux on line 1.
It now treats the two line endings alike, in the prefix branch ("GAMS's log
goes on") too. What `qa_text` writes is unchanged, and so is the generated
LP.

Check: `test/unit/test_qalog.jl` (an "\n"-only log, complete and not; a
mismatch named by line); `scripts/m13_gate.jl` on the Linux-made reference
of demo12_dambase, from GAMS's input dump: QA log PASS (identical) at ppm
and presolve, both variants; `scripts/order_fingerprints.jl --check`: 67
fixtures IDENTICAL.

## GAMS's raw solve status, as built (18 Dec 2026)

GAMS.jl maps a GAMS solve status other than 1 to a JuMP termination
status; solve status 4 ("terminated by solver", e.g. CPLEX's "optimal
with unscaled infeasibilities", model status 1 or 7) becomes OTHER_LIMIT,
whatever the model status. The raw codes are now kept:
`make_reference.py` records GAMS's solver and model status of each SOLVE
of every solve run, from its listing (`runs.<run>.solves`), and prints
those not 1/1; `solve_cplex_in_gams!` returns GAMS's modelStat and
solveStat, and `scripts/m13_gate.jl` prints them on its solve lines with
the reference GAMS/CPLEX run's (`scripts/gams_status.jl`). They are printed
only: nothing that counts as a pass or a fail changed.

Check: `reference/python/test_solve_status.py`,
`test/unit/test_gams_status.jl`; the gate with `--solve` on demo12 (HiGHS):
PASS, the reference's codes on the solve lines. The CPLEX path was not run.

### Change 77 as built, step 1 (19 Dec 2026)

In a stepped run solve.stp fixes VAR_ELAST at its level in the periods
already solved (L211) and at zero in the pending ones (L276), and VAR_DAM at
its level in the periods already solved (L212, under `$IF DEFINED %VAR%_DAM`).
`stp_step_bounds!` (`src/model/bnd_stp.jl`) translates none of them, and its
comment said the features were refused when they were not: a stepped run with
either feature ran and differed from GAMS without a message.

Step 1 refuses them: `stp_unported` (`src/model/solve_stp.jl`) lists
"solve.stp L211, L276" when `timesed_on(tm)` and "solve.stp L212" when
`damage_on(tm)`, the two tests the model code uses to create and bound those
columns (eqcombal.jl, eqpeak.jl, eqobjels.jl, `bndmain`; `eq_damage!`,
`bnd_dam!`). `stp_init!` then stops with an UnportedError and
`untranslated_families` names the lines. The header of `bnd_stp.jl` now cites
v4.9.8 (solve.stp is the same file as in v4.9.7) and L266-282 for the pending
periods. No crafted case or fixture is stepped with either feature, so no
reference changes.

Check: `test/unit/test_stepped.jl` (demo12_step with %TIMESED% YES, and
demo12_dam with TIMESTEP 20, both refused; demo12_dam unstepped is not); the
unit suite; the 67 order fingerprints identical.

Step 2, the translation, waits. Besides L211, L212 and L276 it needs:
bndmain.mod L20-21 (`%VAR%_ELAST.UP = INF` and bnd_elas.mod) in
`stp_bndmain!`, since solve.stp L319 runs them after every step (otherwise
L276's fix at zero would stay when a pending period becomes the step's own;
the LO bound of L211 stays, as in GAMS); bnd_elas.mod's data statements run
again (L13-19: with a demand aggregate, RD_SHAR is taken from a COM_AGG the
first run set to zero); VAR_ELAST and VAR_DAM in `STP_POINT_VARS`; and, for
L212, the translation of that line, now known to be live whenever DAM_COST
has data and %DAMAGE% is not NO (G64). The refusal by `damage_on` also
refuses a stepped run with %DAMAGE%==NO, where L212 does nothing: safe, and
broader than needed until L212 is translated.

### Change 77b as built (22 Dec 2026)

Step 2 of change 77 was split (stp-q1, James, 22 Dec 2026): 77b, elastic
demand, here; 77c, damage costs, later.

`stp_step_bounds!` (`src/model/bnd_stp.jl`) now translates solve.stp L211,
`%VAR%_ELAST.FX(RTC(R,BACKWARD(T),C),S,J,BD%SOW%)$(COM_TS(R,C,S)$RCJ(R,C,J,BD)) = VAR_ELAST.L(RTC,S,J,BD)`,
over RTC, COM_TS and every BD of RCJ as written (a record that is no column
of the step stays in the table only), and L276,
`VAR_ELAST.FX(RTCS_VARC(R,FORWARD(T),C,S),J,BD)$RCJ(R,C,J,BD) = 0`, on the
literal VAR_ELAST. `stp_bndmain!` translates bndmain.mod L20-21, which
solve.stp L319 runs after every step (they are not under `$IF %2==0`): the
upper bound of every VAR_ELAST record goes back to INF, the lower bound
stays, then bnd_elas.mod L21-26 set the step bounds again. So a pending
period fixed at zero by L276 gets its bounds back when it becomes a period of
a step, and the level a fix of L211 set stays the lower bound until L211
fixes the record again in the next step (BACKWARD only grows), as in GAMS.
L23 of bnd_elas.mod sets the UP of RTCS_VARC x RCJ for LO and UP only; L20
alone frees the records outside that: those with BD FX in RCJ (ppmain.mod
L755-756 make them from COM_ELAST and COM_STEP 'FX'), which L211 and L276
fix, and those L211 fixes outside RTCS_VARC. Neither kind is a column (the
rows take RCJ with BDNEQ).
VAR_ELAST joins `STP_POINT_VARS` (`src/model/solve_stp.jl`), so
`stp_load_point!` loads GAMS's levels of it between the steps of the gate.

bnd_elas.mod's data statements (L13-19, L29-40) already ran again after each
step (`bnd_data!` with `cum = false` calls `bnd_elas_data!`). Without
MI_DMAS they do what the first run did: L14-19, L30 and the COM_ELAST of L38
run over MI_DMAS; L29, L31-34 and L39-40 over MI_DOPE, which L13 clears and
only L19 fills; with RD_AGG, L37-38 set FIL to every period and take the
aggregate's RCS_COMPRD out, the same in every run (RD_AGG without MI_DMAS is
not reached from data anyway: pp_micro.mod L37 makes it MI_DMAS's
projection). With MI_DMAS, L14-19 take RD_SHAR from a COM_AGG the first run
set to zero, and `eql_comces!` (`src/model/eqobjels.jl`) writes EQL_COMCES
for every period, where eqobjels.mod L49 has `RTC(%R_T%,COM)`. So
`stp_unported` refuses a stepped run with MI_DMAS not empty under %TIMESED%
YES ("solve.stp L319 (bnd_elas.mod L14-19, L30, L37-38)", the statements
that need MI_DMAS), and no longer refuses elastic demand without it. The damage refusal (L212) is unchanged: 77c.

Crafted case demo12_steped: demo12_ed.run with `$SET TIMESTEP 20` after
OBJ MOD; include folders demo12_steped and demo12_ed; work file demo12_ed's
com_bprice.gdx. Three steps: 2005-2020, 2020-2030, 2050. It compiles with
GAMS 54.6.1 and TIMES v4.9.8 (`action=c`, 22 Dec 2026).

Check: `test/unit/test_stepped.jl`, demo12_ed with TIMESTEP 20 from its ppm
dump on TIMES.jl's own state, solved step by step with HiGHS. Before each
step: the pending periods' VAR_ELAST at (0, 0), the solved periods' at their
stored levels (some nonzero); after it: every upper bound bnd_elas.mod's
again, the lower bounds of L211 kept; the columns of each step's model carry
the table's bounds; `solve_stepped!` ends three steps optimal. demo12_ed's
RCJ has LO and UP only, where L23 sets every UP again and L20 would show
nothing, so the test adds an FX record to RCJ for each LO one: L211 and L276
fix them, and after each step their UP is INF (only L20 does that); they are
no column, and each step's objective equals that of `solve_stepped!` on the
run without them. Taking out L20 alone, L20-21, L211 or L276 each makes the
test fail (the second reader found that the first version of the test did
not prove L20). demo12_edagg with TIMESTEP 20 is refused; RD_AGG alone is
accepted. The bnd_elas.mod citations of `src/model/eqobjels.jl` are
corrected to v4.9.8 (L13-19, L21-26, L29-40). The unit suite; the 67 order fingerprints identical. The GAMS
reference of demo12_steped and the per-step gate (layers 1 and 2 at 1e-9,
layer 3 at 1e-6) are the managing session's.

The gate on demo12_steped's reference found one more thing: FORWARD was not in
`STEPPED_LOOP_SYMBOLS` (`scripts/stepped_loop.jl`), the symbols that the
pre-solve checkpoint of a stepped run leaves out. Under %TIMESED% YES,
readbprice.mod L32 and pp_qack.mod L97-98 fill FORWARD before the loop, and
solve.stp L54-55 and L112 leave it empty after the last step. In the stepped
cases without elastic demand it was empty at both points. It is now on the
list; it is still compared after each step.

## Change 83 as built (1 Jan 2027)

eqdamage.mod L30 (v4.9.8) is

    LOOP(RDCUR(R,CUR), RXX(RTC)$DAM_COST(RTC,CUR) = YES);

RTC is named as a whole tuple, so the loop's R does not control it (G135).
Every RTC with a DAM_COST in a currency that any region discounts in enters
RXX. `dam_prep!` asked for the record's own region and dropped the records
GAMS keeps; it now asks whether any region discounts in the currency. The
two readings differ only where a region has a damage cost in a currency that
it does not discount in and another region does.

What such a record does in the later statements, each checked in the code:

| Lines | Effect | Code |
| --- | --- | --- |
| L31 | its commodity enters TRACKC | `trackc`, from `rxx` |
| L32, L38-40, L50-53 | DAM_TVOC, DAM_TQTY and DAM_ELAST as for any other record | from `rxx`; no change |
| L34-35 | without DAM_ELAST 'N', its balance is an equality with VAR_COMNET | from `rxx`; no change |
| L41-47, L64, L67, L140 | DAM_STEP, DAM_ELAST, DAM_COEF and DAM_NUM | from `trackc`; no change |
| L55-62, L69, L161 | DAM_SIZE, RTDAM and the final DAM_TVOC 'N' | from `rxx`; no change |
| L79 | no EQ_DAMAGE row: RTC(R,T,C) controls R, and the SUM over RDCUR(R,CUR) asks for the region's own currency | `eq_damage!`; no change |
| L93-110 | no term in EQ_OBJDAM: RDCUR(R,CUR) controls R. L116 is the same head in the non-linear form (refused) | `eq_damage!`; no change |
| L141-146 | bounds of VAR_DAM columns that no row creates | `bnd_dam!` bounds only columns that exist; no change. GAMS still stores the .UP values; no layer compares them (layer 1 takes sets and parameters, layer 2 the columns of the matrix) |
| L160 | RXX, TRACKC and DAM_TVOC cleared | no change |

Crafted case demo12_damcur (`reference/dd/README.md`): REG2 has damage costs
in MUSD, which only REG1 discounts in, and REG1 one in MGBP, which no region
discounts in. Without an exchange rate preppm.mod L27-28 do not run curex.gms,
whose L82 would remove such records. From the DD files, TIMES.jl alone, the
change adds 6 EQE_COMBAL rows and 6 VAR_COMNET columns (REG2's TOTCO2) with
REDUCE YES and with NO, and changes no other row, column or bound; RTDAM goes
from 6 to 18 records, DAM_SIZE from 24 to 72. REG1's GAS stays out.

Checks: `test/unit/test_eqdamage_damcur.jl` (new; its first test set fails on
the code before the change), the damage tests of M1.3 change 69b and M1.5
changes 9 and 23, and the order fingerprint of demo12_dam (made from the
pre-solve state, so it does not run `dam_prep!`; the tests do). Every other
crafted case with DAM_COST data has it in MEuro05, which both regions
discount in, so its RXX is unchanged.

Parity (1 Jan 2027): the GAMS reference of demo12_damcur is made, with CPLEX
and HiGHS, both variants. Layers 1 to 3 pass from the DD files (24
comparisons) and from GAMS's input dump (22); none fails. The model has 3,264
rows and 4,564 columns with REDUCE as run, 8,726 and 9,748 with REDUCE off,
the same in GAMS and TIMES.jl. The second reader also compared `dam_prep!`
with the verbatim GAMS lines on 60 random states: 19,231 records, no mismatch
at 1e-9.

The same pattern elsewhere. The v4.9.8 source was searched for a LOOP that
controls R and an assignment whose left side names, without indexes, a tuple
set holding a region. Besides L30 there are three:

- rpt_dam.mod L16, the same statement: not translated yet (M1.6 change 16).
  Its RXX must be taken over the regions in the same way.
- powerflo.vda L81, `GR_GID(TRACKC)$(GR_GID(TRACKC)=DONE) = MY_F` in the loop
  over GR_ARC(R,C,REG,COM) of L76: read over all of TRACKC, as GAMS does
  (`src/ext/vda/powerflo.jl`).
- solve.stp L232, `VAR_BLND.L(RT_PP,BLE,OPR)=0`, in the loop over R that
  L199 opens in one of its forms: read over all of RT_PP, as GAMS does
  (`src/model/bnd_stp.jl`).

eqobsalv.mod L55, `SALV_INV(OBJ_SUMSI(RTP,K))$NCAP_CPX(RTP)` in a loop over
the last period, is the same rule with a year: read over every RTP
(`src/model/eqobjfix_prep.jl`). The search was by script over the source text.
It does not see a tuple set that reaches a statement as a batch-include or
macro argument.

## Change 85 as built (1 Jan 2027)

dynslite.vda L85-86 (v4.9.8) take the records of the timeslices turned off out
of two balance sets:

    RCS_COMBAL(R,T,C,S,BD)$NORTS(R,T,S) = NO;
    RCS_COMPRD(R,T,C,S,BD)$NORTS(R,T,S) = NO;

Both sets are declared over LIM (LO, FX, UP, N; setglobs.gms L40-41), and BD is
LO, FX and UP only (initsys.mod L71-73). So GAMS leaves their 'N' records
in place. `dynslite_reduce!` (`src/ext/vda/dynslite.jl`) took them out whatever
the label; it now tests the label.

- Where an 'N' record comes from: ppmain.mod L1225, for a commodity whose
  COM_LIM is 'N'. RCS_COMPRD gets 'FX' records alone (ppmain.mod L1228,
  powerflo.vda L387), so nothing changes there in any model.
- RTX_MARK (L89) is declared over BD itself (eqflomrk.mod L15) and can hold no
  'N': nothing to correct.
- The later readers of the two sets, each read in the source: the rows take LO
  and FX (eqcombal.mod L19), the bound of VAR_COMPRD FX (bndmain.mod L59), the
  reports BD (rptmisc.rpt L111), the base prices LO and FX (wrtbprice.mod
  L17-18). coef_ext.vda L47 removes every label, but only over RTCS_VARC, which
  no longer holds the slice. pp_qack.mod L49, bnd_elas.mod L38, powerflo.vda
  L387, resloadc.vda L55, eqdamage.mod L35 and coef_ext.abs L87-90 write LO, UP
  or FX. Three more are in files that are not translated: ppm_ext.mlf L24 reads
  FX, solputta.ans L159-160 read LO and FX, and coef_ext.cli L167 writes FX. A kept 'N' record therefore changes no row, no column, no right side
  and no report: the difference was in layer 1 only.

Checks: `test/unit/test_dynslite_reduce.jl` (new). Records of each label planted
in a timeslice that is off and in one that is on, on demo12_tsoff; its two tests
of the 'N' label fail on the code before the change. A second test set generates
demo12_tsoff with and without an 'N' record for every commodity in every
timeslice that is off: the two LPs are the same.

Found by the gate of demo12_abstso (M1.7 change 7): layer 1 on RCS_COMBAL, 18
records in GAMS alone, every one 'N', in both variants; layers 2 and 3 passed. With
this change the gate passes layers 1 to 3 (GAMS 54, both variants, from the dump and
from the DD files).

Left open, the same pattern in PRELEV: COM_BNDNET and COM_BNDPRD are declared
over LIM too (initmty.mod L220-221), and dynslite.vda L31-32 clear them over BD.
`dynslite_prelev!` clears every label. pp_prelv.vda L117-122 reads their 'N'
records before the include of PRELEV (L125) and no later statement does, so this
can show in layer 1 only.

## Change 86 as built (1 Jan 2027)

In a stepped run (TIMESTEP), solve.stp L115 (v4.9.8) takes the vintages after
the step out of V: `V(FORWARD) = NO;`. V is MODLYEAR (setglobs.gms L147). A sum
over RTP_VINTYR(R,V,T,P) or VNT(V,T) then skips them. T is MILESTONYR and keeps
every period, so a period after the step stays in the sum, with the vintages that
are in V. Two sums of EQ_OBJVAR (`eq_objvar!`, `src/model/eqobj.jl`) did not test
the vintage:

- eqobjvar.mod L36-39, the dispatching costs: start-ups (L37), start-ups by type
  (L38) and load changes (L39). OBJ_PVT(R,T,CUR) is not cut at the end of the step, so
  the terms of a later vintage had a real coefficient, on a column that GAMS does
  not have.
- eqobjvar.mod L98-100 with cal_caps.mod L17-27, the costs on the flows tied to
  capacity (found by reading the file for the same omission): the terms of
  VAR_NCAP, the constant of NCAP_PASTI and the terms of VAR_SCAP. The years of these
  costs are cut at the end of the step, so they were 0 unless a later
  period has cost years inside the step, as with OBJ LIN.

Both now ask for the vintage in V, as the activity, trade, flow and storage costs
of the same row did already. EQ_ANNVAR (OBJANN YES, `src/model/eqobjann.jl`) uses
the same code and is corrected with it. In a run without TIMESTEP every vintage is
in V and nothing changes.

The effect before the change, in a stepped run with such data: extra columns in
EQ_OBJVAR for the vintages after the step (VAR_UPS, VAR_UPT, VAR_UDP). No other
equation of the step holds them, so with costs of 0 or more the optimum is the
same: the gate of demo12_absstp failed in layer 2, steps 1 and 2,
while the objective of each step agreed with GAMS's.

Also read for the same omission, with nothing to correct: the other terms of
`src/model/eqobj.jl` (EQ_OBJINV, EQ_OBJFIX, EQ_OBJSALV), `eqobjann.jl`,
`eqobjinv_prep.jl`, `eqobjfix_prep.jl`, the cost bounds of `eqbndcst.jl`,
`src/ext/dsc/prepret.jl` and `src/ext/stc/eq_obj.jl`.

The same omission is in other files. It is not corrected here; M1.3 change 89
corrects it:

- `src/ext/vda/cstbal.jl`, EQ_OBJBAL: the two sums over RTP_VINTYR (powerflo.vda
  L414 and L429). The second reader has seen the second one (L429) make a difference,
  in TIMES.jl against the same model without the later vintages: on the first step of
  demo12_steplin (OBJ LIN), with costs planted on trade flows, EQ_OBJBAL has 561 terms
  in each region for 449. The first one (L414, a grid's generation) has not been seen
  in a run.
- `src/model/equserco.jl`, `cal_caps!` (cal_caps.mod L17 through uc_flo.mod) and
  `uc_cap_online!` (uc_cap.mod L36-43). They can differ only where a user
  constraint of the step reads a period after it; not seen in a run.

Checks: `test/unit/test_objvar_stepped.jl` (new), on the first step of demo12_step3
and demo12_steplin with records planted for the period 2030: the vintage 2030 has no
term in any of the three dispatching costs nor in the two parts of cal_caps.mod,
and the vintage 2020 has one, two of them checked by hand. The seven tests
of the vintage 2030 fail on the code before the change. The tests of the stepped
cases demo12_step, demo12_step2, demo12_step3 and demo12_steplin against GAMS's
dumps and matrices, and of OBJANN, pass. The gate of demo12_absstp
passes with this change: layers 1 and 2 and the solves in all three steps (GAMS 54, both
variants, from the dump and from the DD files).

## Change 90 as built (2 Jan 2027)

Corrections of change 61 (gas grids, gasgrids.vda v4.9.8), found while M1.7
change 3 compared `gasgrids_main!` with gasgrids.vda run by GAMS itself on random
grids. They are in the code of M1.7 change 3.

1. **L35, the density of a node.**
   `LOOP(GR_GRID(J,TRACKC), GG_DENS(R,C)$((NOT GG_DENS(R,C))$GR_GRID(J,R,C)) = GG_DENS(TRACKC))`.
   Change 61 read it as changing nothing. TRACKC is named whole, so it does not
   control R and C (G179): every node of the grid without a density takes that
   of the first node that has one. Without it the node is no gas-grid node
   (L36-44), and its end of each pipeline has no EQ_GG_MFLO, EQ_GG_MBND,
   EQ_GG_PDIF1, EQ_GG_PDIF2, EQ_GG_HLEV, EQ_GG_STEP, EQ_GG_PRIO or EQ_GG_WEYMST.
2. **Explicit zeros.** An EPS in GG_KGF, GG_KLP, GG_GAMMA, GG_PRBD or GG_DENS is a
   record: it counts in `$GG_KGF(..)` and `NOT` (L47-50, L86), in `$=` (L53-54)
   and in the products of L80-92. Change 61 dropped some of them.

A third one came with the first reading of M1.7 change 3. L8,
`$IFE NOT CARD(GG_KGF) $EXIT`, counts the data of the run when GAMS compiles it,
in each of the three includes. `gasgrids_main!` and `gasgrids_decl!` asked for GG_KGF as it was by
then, which is empty when fillparm.gms has reset an option that stands
alone, or L94 has cleared every pipeline. DECL then kept the EQ_IRE rows that
L111-113 delete. Now `gasgrid_on` answers for every such test:

| Test | Where | Answer |
| --- | --- | --- |
| `CARD(GR_PTDF)+CARD(GG_KGF)` | init_ext.vda L135 | `data_switches!`, with `gasgrid_on` |
| `DEFINED PRC_REACT` | init_ext.vda L134; mod_vars.mod L95 | the switch POWERFLO. In a dump made after powerflo.vda has emptied the data, GR_TOP is declared (powerflo.vda L16), which tells the same |
| `CARD(GG_KGF)=0` | powerflo.vda L198 | `gasgrid_on` (`powerflo_prep!`) |
| `NOT CARD(GG_KGF)` | gasgrids.vda L8 | `gasgrid_on` (`gasgrids_main!`, `gasgrids_decl!`; `eq_gg!` through POWERFLO and GG_RTPC) |
| `CARD(GG_PP)` | gasgrids.vda L30 | `gasgrid_switches!`: the switch SOLMIP |
| `DEFINED GG_MM` | mod_ext.vda L54 | the same as L8 (GG_MM is declared at L26): the rows `eq_gg!` makes |

The input and init states show the fact by the records. Later the switch is
carried along. A dump shows it at every checkpoint: GG_M1 is declared only past
L8, and a GAMS dump gives VAR_GG_Y the type binary under SOLMIP YES (L106). With
STAGES YES init_ext.vda L133 clears GG_KGF first, so the answer is no, as in
change 74f.

What the random grids show. gasgrids.vda run by GAMS on 680 grids: the data
statements agree at 1e-12, and every row, column, bound and type at 1e-11 on the
656 grids for which GAMS makes a matrix. With the code of v27.0.0 the second
reader found 48 of 61 linear grids different in the data and 38 of 51 in the
matrix. On demo12_ggpp's data without GG_PP and without REG2's density the
objective of v27.0.0 is 0.17 % low. demo12_gg and demo12_gg2 give a density for
both nodes, so they are unchanged.

The docstring of `bnd_gasgrids!` (gasgrids.vda L115-126) still cites v4.9.7. It is
left so on purpose: M1.3 change 87, on another branch, rewrites that function and
cites v4.9.8 there.

## Open items

- QA log: `pp_qaput` calls write QA_CHECK.LOG and set PUTOUT, PUTGRP and
  ERRLEV (first in ppmain.mod L35, `$IF WARNINGS`, which depends on GAMS
  compile warnings that no dump records; then timslice.mod L81-82, a
  warning when year fractions are normalised, and L101-104, a FATAL line,
  ERRLEV 99, for a timeslice with several parents, which pp_qack.mod L378
  acts on; ppmain.mod L213 resets PUTGRP and L229-230 warn when a delayed
  process has past investment). Closed by change 25b (#75-#77; James,
  6 Nov 2026): TIMES.jl writes the log and checks errors as GAMS does,
  ERRLEV aborts included, and the scalars are compared at every checkpoint.
  The `$IF WARNINGS` line (ppmain.mod L35) takes the number of compile
  warnings as an input of the run (`qa_warnings!`): from the reference's
  listing, or from the DD reader's own count (discrepancies G54).
- Scratch scalars of changes 2-5: ppmain_rtp! and timslice! do not keep Z
  and MY_F (ppmain.mod L215, timslice.mod L67-78). Later loops overwrite
  them in every suite model; only a run with G_NOINTERP and neither a
  PRC_RESID '0' record nor an NCAP_BND 'N' would show the difference. MY_SUM, which nothing overwrites,
  is kept since 6b.
