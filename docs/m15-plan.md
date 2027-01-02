# M1.5 run options: plan, part 1: the stepped (myopic) solve (14 Nov 2026)

Source: TIMES v4.9.7, etsap-TIMES/TIMES_model @ d9a6a25. Started on
14 Nov 2026, before the M1.3 and M1.4 gates close: James asked for every
refused feature to be translated, the stepped solve second in the order
(after the unit commitment), and said "you can start myopic run tests before
M1.3 and M1.4 close" (#108, decision 3; `docs/decisions.md`). The M1.5 gate
still waits for the gates before it. One change per PR, in the order below;
GAMS names kept; every function cites its lines.

This file covers the stepped solve only. The other run options of M1.5 (the
OBJ variants, MID_YEAR, DSCAUTO, VAR_UC, the restart points with FIXBOH) are
added to it as a second part. James, 18 Nov 2026 (q1 and q2 of the M1.3 gate
audit) moved more of the refused features here: %OBJANN% YES (eqobjann.tm), %VALIDATE% YES, %VINTOPT% 1 (fillvint.gms), %WAVER% YES (fillwave.gms; translated, change 13), %INTEXT_ONLY% YES and %PREP_ANS% YES (James, 27 Nov 2026, m16-q5: %VALIDATE%, %INTEXT_ONLY% and %PREP_ANS% move after M1.7 and stay refused); and user constraints with VAR_UC not YES (eqmain.mod L204-207, L229-232; equcwrap.mod L13), and the VDA trade bounds and prices from an earlier run (bnd_ire.vda, equ_ext.vda L67; GDX_IREBND and GDX_IPRIC, init_ext.vda L137-151).

## Goal

Run a stepped (myopic) TIMES model in TIMES.jl: `$SET TIMESTEP n` in the run
file. The model is not solved once over the whole horizon. It is solved in
steps of n years: each step sees a few periods only, keeps what the earlier
steps decided, and knows nothing of the periods after its own.

Each step must equal GAMS: the data the step's model is generated from
(layer 1, 1e-9), the step's rows, columns, coefficients, right-hand sides and
bounds (layer 2, 1e-9), and the step's objective (layer 3, 1e-6). When it
passes, the two refusals of a stepped run are removed (`generate!`,
`src/model/generate.jl` L44; `bounds_unported`, `src/model/bndmain.jl` L104).

## What GAMS does in a stepped run

Up to the end of the equation declarations a stepped run is an ordinary run
with two differences, both translated in M1.3 change 30 (`docs/m13-plan.md`):
no RTP_CAPVL (coef_alt.lin L81) and the salvage preparation left to the steps
(eqobsalv.mod L23-25). Then `maindrv.mod` L109-113 includes `solve.stp` in
place of `solve.mod`:

1. **Before the loop** (solve.stp L43-107). The first step's periods are
   chosen: SUBT is the set of periods the step solves, BACKWARD the periods
   before it (already solved), FORWARD the periods after it (not yet seen).
   Levels left from earlier solves are cleared (clearsol.stp). The user's
   fixed bounds on capacity and on user constraints are copied to lower and
   upper bounds, so that a later step can relax them by a tolerance.
2. **Each step** (the WHILE loop, L109-321):
   - the horizon ends at the step's last period (MIYR_VL), so the salvage
     value and the objective coefficients are computed again for that end
     (coef_alt.lin L134-158, eqobsalv.mod L26-82);
   - user constraints that sum over periods or link two periods are cut to
     the step's periods, and their right-hand sides are moved by what the
     earlier steps already used (L132-193);
   - every variable of a BACKWARD period is fixed at the level the earlier
     step found; every variable of a FORWARD period is fixed at 0
     (L199-282);
   - the model is generated over SUBT only and solved (L285-294). The
     equations are the ordinary ones: the macros `%R_T%`, `%TX%` and
     `%R_V_T%` (maindrv.mod L38-41) put `SUBT(T)` where a run that is not
     stepped has `T`;
   - the next step's periods are chosen (L303-308): it starts G_OVERLAP
     years before the first FORWARD period, so two steps share the periods
     of the overlap, and the later step decides them again;
   - the bounds are set again for the next step (bndmain.mod with its
     second argument 1, L319).
3. **After the loop** (L325-330): levels and marginals are tidied for the
   report.

The levels of one step are an input of the next. So the steps cannot be
checked from a single dump, and a matrix cannot be exported without a solve.
The reference keeps every step for that reason (harness 0.3.4, below).

## The GAMS code to translate

| File | Lines | What |
| --- | --- | --- |
| maindrv.mod | 38-41, 92, 109-114 | the macros `%R_T%`, `%TX%`, `%R_V_T%`, `%RTPX%`; bndmain.mod called with 0 before the loop; solve.stp in place of solve.mod |
| solve.stp | 9-26 | the header (aborts with STAGES and SENSIS, needs VAR_UC YES) and the declarations |
| solve.stp | 43-57 | the first step: YR_V1, YR_VL (the TIMESTEP), G_OVERLAP (default half the step), SUBT, BACKWARD, FORWARD, RT_PP, NO_RT, RTC_NET, RTC_PRD |
| clearsol.stp (solve.stp L60) | 1-35 | RVT; the levels of the flow, activity, capacity and user-constraint variables cleared |
| solve.stp | 61-66 | VAR_ACT and VAR_COMNET levels from a solution given at the start |
| solve.stp | 69-98 | fixed bounds copied to lower and upper (CAP_BND, UC_RHS*, PRC_DYNUC); UC_RN (user constraints with a negative coefficient); R_UC; RTP_VARP; RTP_CAPYR; VAR_CAP levels |
| solve.stp | 101-107 | STP_UCT (the user constraints' period sets as given), STP_DIV (ALTOBJ > 1) |
| solve.stp | 109-128 | the loop's start: BACKWARD, NO_RT, RT_PP, the vintages V without FORWARD, MIYR_VL, the end of horizon; coef_alt.lin STP; OBJ_LIFE; eqobsalv.mod STP EXIT; RVPRL |
| coef_alt.lin | 134-158 | STP: RTP_CAPVL and the divisors OBJ_DIVI, OBJ_DIVIV, OBJ_DIVIII for the step's end of horizon (LINFLO only: OBJ ALT or LIN) |
| eqobsalv.mod | 26-85 | the salvage preparation, run in each step (`STP EXIT`) |
| solve.stp | 132-151 | user constraints cut to the step: UC_T_SUM, UC_T_EACH, UC_T_SUCC, UC_T, UC_DYNBND; CM_MAXC (CLI, refused) |
| solve.stp | 153-192 | the tolerances; UC_BND from the right-hand sides and the slack levels of the earlier steps; the right-hand sides, the cumulative bounds and CAP_BND moved by them |
| bnd_ucw.mod (solve.stp L193), bnd_ucv.mod | 13-21 | the bounds of the user-constraint slack variables for the step |
| solve.stp | 195-220 | BACKWARD variables fixed at their levels (VAR_ACT, VAR_FLO, VAR_IRE, VAR_SIN, VAR_SOUT, VAR_UPS, VAR_UPT, VAR_UDP, VAR_COMNET, VAR_COMPRD, VAR_ELAST, VAR_DAM, VAR_NCAP, VAR_SCAP); VAR_CAP bounds; NO_RVP |
| solve.stp, bnd_cum.mod | 222-230; 12-48 | cumulative bounds for a horizon that ends at MIYR_VL |
| solve.stp | 232-264 | blending; the trade of a region fixed by REG_FIXT (FIXBOH only, see "Flagged") |
| solve.stp | 266-282 | FORWARD variables fixed at 0 |
| solve.stp, solve.mod | 285-295; 12-44 | the solve: BRATIO, SOLVEOPT=MERGE (the levels of variables outside the step's model stay), pp_clean.mod, the SOLVE, PRESOL = 0 |
| solve.stp | 299-319 | marginals restored; the next step's SUBT; V and the user constraints' period sets restored; bndmain.mod with 1 |
| bndmain.mod | 15, 44-46, 57-59, 64, 69 | the parts that depend on its second argument or on the macros: the clears of the first call only; NCAP_BND, COMNET and COMPRD bounds over `%R_T%`; bnd_cum.mod in the first call only |
| solve.stp | 325-330 | after the loop: VAR_NCAP levels, marginals of NO_RT, EQ_IRE marginals |

The macros `%R_T%`, `%TX%`, `%R_V_T%` and `%RTPX%` are used in these files
(lines that use one, v4.9.7). Each use is translated as a predicate on the
period, true for every period when the run is not stepped, so the generated
LP of every other run stays identical.

| Translated families | Lines |
| --- | --- |
| eqactups.vda, eqlducs.vda | 9 each |
| bndmain.mod, eqstgtss.mod, equcwrap.mod | 3 each |
| eqcaflac.vda, equcrtp.vda | 2 each |
| bnd_act.mod, eqactbnd, eqactflo, eqashar.vda, eqblnd, eqbndcom, eqcapact, eqcapvac, eqcombal, eqflobnd, eqflofr, eqflomrk, eqfloshr, eqire, eqirebnd, eqpeak, eqptrans, eqstgaux (.mod, .lin), eqstgflo, eqstgips (.mod, .lin), eqxbnd, pp_actef.vda | 1 each |
| powerflo.vda, resloadc.vda | 7, 5 |

In refused code, translated with its feature: equ_ext.abs 14, equ_ext.etl 12,
gasgrids.vda 11, equ_ext.dsc 2, prepret.dsc 1, equ_ext.ecb 2, eqdamage 1,
eqobjels 1.

## The reference: every step of the GAMS run (harness 0.3.4)

`reference/README.md`, "The steps of a stepped run". For each step k the
reference holds:

- `steps/<k>/final/`: every symbol just after the SOLVE of step k. That is
  the data step k's model was generated from (SUBT, the bounds, the
  right-hand sides, the salvage coefficients, ...) and the levels and
  marginals step k found, which are the input of step k+1.
- `steps/<k>/matrix/`, `steps/<k>/matrix_dictmap/`: CONVERT's export of step
  k's model, generated from the levels of the solve run.
- `raw/tjl_model_step<k>.mps.gz`: the same model as an MPS file.

TIMES is not edited: the harness uses the two hooks TIMES has for a web
front end (`www_in.cgi`, `www_out.cgi`).

The crafted case **demo12_step** (demo12 with `$SET TIMESTEP 20`, OBJ MOD,
CC BY 4.0; `reference/dd/demo12_step/`) has periods 2005, 2010, 2015, 2020,
2030 and 2050, the default overlap of 10 years, and three steps. GAMS 54.6.1,
CPLEX and HiGHS, both variants optimal:

| Step | SUBT | BACKWARD | FORWARD | Horizon ends | Rows / columns / nonzeros, REDUCE off | as run | Objective |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2005, 2010, 2015, 2020 | none | 2030, 2050 | 2025 | 5,921 / 6,717 / 20,736 | 2,201 / 3,183 / 12,216 | 12,397,965.9863 |
| 2 | 2020, 2030 | 2005, 2010, 2015 | 2050 | 2040 | 2,975 / 4,421 / 12,438 | 1,133 / 2,305 / 7,782 | 20,325,417.7629 |
| 3 | 2050 | 2005 to 2030 | none | 2052 | 1,380 / 3,179 / 6,930 | 540 / 1,949 / 4,756 | 23,960,685.7370 |

GAMS/HiGHS gives the same three objectives as GAMS/CPLEX in both variants.
The CONVERT run's models have the solve run's sizes, and HiGHS on each MPS
file gives the step's objective.

## The changes

| # | Change | GAMS | Parity check |
| --- | --- | --- | --- |
| 1 | The per-step reference: harness 0.3.4 | none (the hooks at maindrv.mod L50 and solve.mod L44) | sizes of each step in the CONVERT run equal the solve run's; HiGHS on each step's MPS file; a reference that is not stepped unchanged |
| 2 | Done, 14 Nov 2026 ("Change 2 as built", below). The partition and the preparation of a step: `stp_init!`, `stp_step_prep!`, `stp_next!` and the point store `StpPoint`, in `src/model/solve_stp.jl` | solve.stp L9-26, L43-57, L69-107, L111-196, L217, L222-227, L288-289, L295-319; clearsol.stp L8-10; coef_alt.lin L27, L31-63, L134-136, L160 (the block L137-157, LINFLO only, refused until change 6); eqobsalv.mod L19-85; bnd_ucw.mod L13-21; bnd_cum.mod L12-20, L27-38; the data statements of bndmain.mod with its second argument 1 | layer 1 per step: every set and parameter of `steps/<k>/final` at 1e-9 (less the harness's own TJL symbols and Z), fed with GAMS's levels and marginals of step k-1. demo12_step, both variants: 957 symbols in each of the three steps, none differs |
| 3 | Done, 15 Nov 2026 ("Change 3 as built", below). The equations over SUBT and the bounds of a step: `eq_periods`; `stp_bounds_init!`, `stp_step_bounds!`, `stp_bndmain!` and `stp_model` in `src/model/bnd_stp.jl` | maindrv.mod L38-41 and every macro use above; solve.stp L115 (V), L193-233, L267-281, L319; bndmain.mod with its second argument; bnd_ucw.mod with bnd_ucv.mod; bnd_cum.mod | layer 2 per step: `steps/<k>/matrix` at 1e-9 (rows, columns, order, coefficients, right-hand sides, bounds), fed with GAMS's levels of step k-1. demo12_step, both variants: the LP of each of the three steps equals GAMS's. Every model that is not stepped: LP identical (the whole suite) |
| 4 | Done, 15 Nov 2026 ("Change 4 as built", below). The driver `solve_stepped!` (the loop, the solve, the levels kept between steps as SOLVEOPT=MERGE does), `stp_merge_point!`, `stp_finish!`, in `src/model/solve_stp.jl`; the two refusals removed | solve.stp L109, L285-294, L321, L325-329; solve.mod L12-41; err_stat.mod L63-69 | layer 3 per step and at the end, 1e-6: TIMES.jl with HiGHS against GAMS/CPLEX and GAMS/HiGHS, with GAMS's levels between the steps (and layers 1 and 2 again) and on TIMES.jl's own levels. demo12_step, both variants: the objective of each of the three steps equals GAMS's (relative difference under 3e-12). The step fixtures in CI; `scripts/m13_gate.jl` runs the stepped case to the end |
| 5 | Done, 15 Nov 2026 ("Change 5 as built", below). The second crafted case, demo12_step2 (TIMESTEP 20, G_OVERLAP 15; CAP_BND; user constraints summed over the periods and over the regions, dynamic ones; COM_CUM, FLO_CUM, REG_CUMCST). One statement corrected: the lead of the N record in a second pass of bnd_cum.mod (`bnd_cum_flo`, `bnd_cum_com`). Harness 0.3.5 | solve.stp L44, L69-98, L132-196, L217-230, L279, L305; bnd_cum.mod L13-14, L19-20, L27-28, L34-35; bnd_ucv.mod L24-25 | layers 1 to 3 per step, both variants, from GAMS's input dump and from the DD files: all pass; CI: test_solve_stp2.jl on the fixtures of the case |
| 6 | Done, 15 Nov 2026 ("Change 6 as built", below). A stepped run with OBJ ALT or LIN: the divisors of coef_alt.lin STP (`coef_alt_stp!`), with the crafted cases demo12_steplin, demo12_steplino, demo12_stepalt1, demo12_lin and demo12_alt. GAMS's rounding of `**` and POWER in `gpow` and `gpower` (G61). The DD reader sets ALTOBJ. OBJ ALT with several steps fails in GAMS itself (D42) | solve.stp L104-107, L124; coef_alt.lin L137-157; initmty.mod L421-423, L432 | layers 1 to 3 per step, both variants, from GAMS's input dump and from the DD files: all pass; CI: test_solve_stplin.jl on the fixtures of demo12_steplin |
| 7 | Done, 15 Nov 2026 ("Change 7 as built", below). The third crafted case, demo12_step3 (TIMESTEP 20; dispatching and unit commitment, blending, an inter-period store, load shifting, retirement and refits, costs on the storage flows). No change to the translation. GAMS itself keeps blending fixed at zero from the second step on (D43; that part of U7 is settled) | solve.stp L128, L203-207, L220, L232-233, L281 | layers 1 to 3 per step, both variants, from GAMS's input dump and from the DD files: all pass; CI: test_solve_stp3.jl on the fixtures of the case |
| 8 | Done, 27 Dec 2026, split 28 Dec 2026 ("Change 8 as built", below). The run options of the inventory that TIMES.jl does not translate, refused by the DD reader (#223 d1 to d4) | the lines of that section | unit tests of every refusal (`test/unit/test_m15_controls.jl`) |
| 9 | Done, third round 31 Dec 2026 ("Change 9 as built", below). DAMAGE NO, and eqdamage.mod L68 | eqdamage.mod L68, L73, L75; mod_equa.mod L209-210 | layers 1 to 3, both variants: demo12_damno, demo12_dameps, demo12_damepsno pass |
| 10 | Done, 31 Dec 2026 ("Change 10 as built", below). SOLVE_NOW NO: `run_model` ends after the model is generated | solve.mod L22; maindrv.mod L114 | unit tests; layer 1 on demo12_solvenow (GAMS has no matrix or solution with NO) |
| 11 | Done, 30 Dec 2026 ("Change 11 as built", below). OBJANN YES, the annualised objective | eqobjann.tm; eqobjcst.tm | layers 1 to 3, both variants: demo12_objann, demo12_objannret, demo12_objannsal pass |
| 12 | Translated, 1 Jan 2027 ("Change 12 as built", below). VINTOPT 1, the weighted attributes of vintaged processes | fillvint.gms L22-35; prep_ext.vda L42-43; preppm.mod L245-251 | unit tests; layers 1 to 3 on demo12_vintopt1, both variants: pass |
| 13 | Translated, 1 Jan 2027 ("Change 13 as built", below). WAVER YES, residual capacities and demands averaged over the years of each period | fillwave.gms L8-21; coef_ext.vda L12-17; prep_ext.vda L63; init_ext.vda L60 | unit tests; layers 1 to 3 on demo12_waver, both variants: pass |
| 14 | Done as change 25. User constraints with VAR_UC not YES | eqmain.mod L204-207, L229-232; equcwrap.mod L13 | see row 25 |
| 15 | Open. The restart points SPOINT, LPOINT, RPOINT | spoint.mod and its callers | criterion 4, below |
| 16 | Open. FIXBOH with REG_FIXT, after change 15 | solve.stp and its callers | criterion 4, below |
| 17 | Built, 1 Jan 2027 ("Change 17 as built", below). Crafted cases for the run options no reference had set (m15-g5): OBJ STD, DISCSHIFT, EOTIME, CUCSCAL, CUFSCAL, DEF_IEBD, TRIVINT, SHARELAX, SHARETOL, RUNTIMES, GDXPATH, MAXSOW. MID_YEAR and VARCOST LIN needed none: TIMES-NZ and OTUS9r set them | the lines in the table of "Change 17 as built" | unit tests; layers 1 to 3 on demo12_optstd, _optscal, _optprep, _optsow and _optpath, both variants: pass; the file name of demo12_optpath, by hand: as in the source |
| 18 | Done, 31 Dec 2026, merged 1 Jan 2027 ("Change 18 as built", below). Run switches read as GAMS compiles them (the split of change 8, James, 28 Dec 2026): the translated code takes the run's options from the table the DD reader keeps where the run reaches maindrv.mod; a run in which that table does not give what GAMS reads is stopped, but for the forms named below | initsys.mod L35-43; initmty.mod L138, L421-473; initmty.vda L8; initmty.dsc L8; init_ext.dsc L15-23; setglobs.gms L339; maindrv.mod L23-36 | unit tests; layers 1 to 3 from the DD files, both variants: demo12_edglob, demo12_oblglob, demo12_qavda, demo12_damloc pass |
| 19, 20 | Parked. CPLEX through GAMS.jl: `run_model` reads `cplex.opt` (19); progress and clean-up of its work folder (20, waits for 19). Not in v27.0.0 (plan-q40) | none (a solver setting) | to be stated with the change |
| 21 | Done, 31 Dec 2026 ("Change 21 as built", below). %OBLONG% under OBJ MOD when the run file sets OBLONG itself | initmty.mod L426-432 | layers 1 to 3 from the DD files, both variants: demo12_oblno passes |
| 22 | Done, 31 Dec 2026 ("Change 22 as built", below). The OBJANN YES combinations change 11 refused, split by combination: (a) with DAM_COST, which GAMS does not compile; (b) with TIMESED and MI_DMAS; (c) in a stepped run | eqobjcst.tm L55-61; eqobjann.tm; solve.stp | (a) refused, no model to compare; (b) demo12_objannagg and (c) demo12_objannstp: layers 1 to 3, both variants, pass |
| 23 | Done, 31 Dec 2026 ("Change 23 as built", below). A DAM_COST that is DEFINED with no record | eqmain.mod L262; eqdamage.mod L68, L72 | layers 1 to 3, both variants: demo12_damempty passes |
| 24 | Done, 31 Dec 2026 ("Change 24 as built", below). SOLVE_NOW NO refused in the two kinds of stochastic run that GAMS compiles with YES and not with NO (m15-q1): SENSIS without SPINES and without TIMESTEP, and SPINES with TIMESTEP | solve.stc L56; solve.stp L316; pextlevs.stc | unit tests only: GAMS does not compile the runs |
| 25 | Done, 1 Jan 2027 ("Change 25 as built", below). User constraints with VAR_UC not YES, and %VAR_UC% as GAMS sets it | initmty.mod L445-448; eqmain.mod L197, L204-207, L229-232; equcwrap.mod L13; equserco.mod | layers 1 to 3, both variants: demo12_ucnoslk, demo12_ucnot, demo12_ucyes pass |
| 26 | Done, 1 Jan 2027 ("Change 26 as built", below). A repair of change 18: the globals STAGES, ABS, CLI, SPOINT and STEPPED that the TIMES source sets are in the table of controls, so that an extension loaded by hand, or whose control the run drops, is refused; the refusals of a STAGES run see `"YES "`, with a blank; the SOW tags take %STAGES% after maindrv.mod L33-35 | initmty.stc L10; initmty.abs L8; initmty.cli L10; initmty.tm L8; initmty.mlf L10; initmty.mod L435-437, L445-446; maindrv.mod L33-35, L66-67; init_ext.vda L129, L133; solve.stp L149; clearsol.stp L26 | unit tests; the values against GAMS 54.6.1, compile only |
| 27 | Done, 1 Jan 2027 ("Change 27 as built", below). BENCOST, DUMPSOL and SOLANS YES, and SOLVEDA YES without VDA, refused before the solve (m16-q6, m16-g4; from M1.6 change 18, audit-5) | rptmain.mod L14-15, L17-25, L47; rpt_objc.rpt L20-21, L90-126; maindrv.mod L57, L105, L114 | unit tests; the `$IF` lines on GAMS 54.6.1, compile only |

In change 3 a fixed variable stays a column: GAMS's matrix has the BACKWARD
and FORWARD variables as columns with equal lower and upper bounds, and the
layer 2 check compares them so. The JuMP model is built anew for each step.

Change 2 and change 3 are checked on GAMS's levels, not TIMES.jl's own, so a
difference in one step cannot hide in the next. Change 4 then runs the chain
on TIMES.jl's own levels. An LP can have more than one optimum; if a later
step's model differs from GAMS's only because an earlier step chose another
optimum with the same objective, the step's objective is still compared at
1e-6, and each side's optimum is cross-evaluated in the other's model, as
layer 3 does for every run.

## Change 2 as built (14 Nov 2026)

`src/model/solve_stp.jl` (GAMS lines of solve.stp unless a file is named):

| Function | GAMS | What |
| --- | --- | --- |
| `stp_init!` | L9-26, L43-57; clearsol.stp L8-10; L69-107 | the control checks; the first partition (YR_VL, G_OVERLAP, YR_V1, SUBT, BACKWARD, FORWARD, RT_PP, NO_RT, RTC_NET, RTC_PRD); RVT; fixed bounds copied to lower and upper (CAP_BND, the user constraints' right-hand sides, PRC_DYNUC); UC_RN, R_UC, RTP_VARP, RTP_CAPYR; STP_UCT, STP_DIV |
| `stp_step_prep!` | L111-196, L217, L222-227, L288-289 | one step up to its SOLVE: BACKWARD, NO_RT, RT_PP, the vintages, MIYR_VL and the end of the horizon; `coef_alt!(tm; stp=true)`; OBJ_LIFE; `eqobsalv_step!`; RVPRL; the user constraints' period sets cut to the step; UC_BND and the right-hand sides, cumulative bounds and CAP_BND it moves; `bnd_ucw_data!`; UC_RTSUC; REG_CUMCST; NO_RVP; `bnd_cum_data!` for a horizon that ends at MIYR_VL; PAR_CUMFLOM and PAR_UCR |
| `stp_next!` | L295-319 | after the SOLVE: PRESOL 0; the marginals restored; the next SUBT and YR_V1; the vintages and the user constraints' period sets restored; `bnd_data!(tm; cum=false)`, bndmain.mod with its second argument 1 |
| `StpPoint`, `stp_level`, `stp_marginal`, `stp_load_point!` | the `.L` and `.M` these lines read | the levels and marginals statements between two steps read (VAR_NCAP, VAR_CAP, the six slack variables of the user constraints, VAR_CUMFLO, VAR_CUMCOM), kept apart from the JuMP model, which is built anew in each step. The run starts with every level zero. Change 4 merges each step's solution into the store, as SOLVEOPT=MERGE does (L286); the layer 1 check loads GAMS's point of the step |

Changed outside that file, for a stepped run only: `coef_alt!(tm; stp=true)`
(src/coef/coef_alt.jl), `eqobsalv_step!` (src/model/eqobjfix_prep.jl; the
statements of eqobsalv.mod L26-82 now test that a vintage is in MODLYEAR,
which every vintage is outside a step), `bnd_cum_data!`, `bnd_ucw_data!` and
`bnd_data!(tm; cum=false)` (src/model/qack_prep.jl; the same statements as
before, callable apart), and `var_uc`, YES in a stepped run (initmty.mod
L446-447). No generated LP changes: model generation still refuses a stepped
run until changes 3 and 4.

Run controls, as GAMS leaves them. maindrv.mod L23 includes setglobs.gms
after the data is read, and its L11 removes REG_FIXT unless FIXBOH is set;
so without FIXBOH, L46 is not compiled (MY_FYEAR stays 0) and every statement
on REG_FIXT does nothing. `stp_init!` empties REG_FIXT and refuses FIXBOH,
STAGES, SPINES, SENSIS, CLI (and UC_CLI data) and TM_HSX with the usual
message.

How it was checked. In GAMS's order, from the `ppm` dump with TIMES.jl's own
state up to solve.stp: `stp_init!`; then for each step `stp_step_prep!`,
`pp_clean!` (solve.mod L12 runs inside the step), every set and parameter
against `steps/<k>/final` at 1e-9, GAMS's levels and marginals of that step
loaded, `stp_next!`.

- demo12_step, REDUCE off and as run: 957 symbols in each of the three steps,
  none differs. The steps are 2005-2020, 2020-2030 and 2050, with MIYR_VL
  2025, 2040 and 2052; after the third, SUBT is empty and the loop ends.
- Not compared: Z (err_stat.mod L56-65 sets it after the SOLVE) and the
  harness's own TJL symbols.
- After the loop the state equals the `presolve` dump on 832 of its 833 sets
  and parameters. PAR_CUMFLOM differs (9 records against none) and should:
  that dump's run makes no solve, so its marginals are all zero, while the
  check loads the solved points.
- CI: `test/unit/test_solve_stp.jl` (44 tests) on three step fixtures,
  `test/fixtures/demo12_step_step<k>` (about 1 MB in all, CC BY 4.0). A step
  fixture holds the sets and parameters that differ from the `equ` fixture,
  the variables the point store reads, and the list of the symbols equal to
  the `equ` fixture's, which the test compares with that fixture; so every
  set and parameter of each step is compared. They are made by
  `scripts/make_step_fixture.jl`.

Translated as GAMS writes them, but not reached by demo12_step, so **not
checked against GAMS** at the time of change 2 (demo12_step2 reaches most
of them since: "Change 5 as built"):

| Branch | Lines of solve.stp |
| --- | --- |
| G_OVERLAP given by the user (a self-check only: with 5, the second step starts at 2030) | 44, 305 |
| STP_DIV (ALTOBJ > 1) | 104-107 |
| CAP_BND copied, relaxed and bounded again | 69, 96, 190-191, 319 |
| user constraints summed over periods or over regions, and the dynamic ones (UC_T_SUM, UC_R_SUM, UC_T_SUCC, UC_DYNBND) | 132-151, 157, 176-179 |
| the UC_BND rows of UC_RHS, UC_RHSR, UC_RHST and UC_RHSTS (demo12_step has UC_RHSRT and UC_RHSRTS) | 155-175 |
| PRC_DYNUC | 76, 183-185 |
| REG_CUMCST | 196 |
| RVPRL (no retirement data) | 128 |
| COM_CUM in the bnd_cum.mod call of each step | 222-227 |
| COR_SALVD and SALV_DEC records a step does not assign keep the step before's value (eqobsalv.mod STP) | 127 |

Not translated, refused or flagged: the LINFLO block of coef_alt.lin STP
(L137-157; refused, change 6); the start from a given solution (L61-66);
the REG_FIXT statements (L186-189, L223, L315-317; FIXBOH refused); CM_MAXC
(L149; CLI refused).

## Change 3 as built (15 Nov 2026)

**The equations of a step.** maindrv.mod L38-40 sets the macros `%R_T%`,
`%TX%` and `%R_V_T%` to `R,SUBT(T)`, `SUBT(T)` and `R,V,SUBT(T)` in a stepped
run, so an equation written with one of them is generated for the periods of
the step only. `eq_periods(tm)` (src/coef/coef_alt.jl) is that set: SUBT in a
stepped run, every period otherwise. It replaces the period test of the
control index, and only that one (a sum inside an equation that runs over T
keeps every period), in:

- `src/model/`: eqactbnd, eqactflo, eqblnd, eqbndcom, eqcapact, eqcapvac,
  eqcombal, eqflobnd, eqflofr, eqflomrk, eqfloshr, eqire, eqirebnd, eqpeak,
  eqptrans, eqstgaux, eqstgflo, eqstgips, eqstgtss, equserco (EQE_UCRT,
  EQE_UCRTS, EQE_UCRS), eqxbnd, and three bound statements of bndmain
  (bnd_act.mod L22, bndmain.mod L46, L57-58);
- `src/ext/vda/`: equcrtp, eqactups, eqlducs, eqashar, eqcaflac, pp_actef,
  eqslsift, powerflo; `src/ext/dsc/prepret.jl`.

The objective, EQ(l)_CPT and the cumulative equations are not written with
these macros: they are cut to the step by the sets `stp_step_prep!` changes
(the vintages V without the pending periods, L115; RTP_VARP; the horizon that
ends at MIYR_VL). The maps of the user constraints' right-hand sides
(UC_RHSMAP, UC_UT, UC_UTS) are built once by eqmain.mod, before solve.stp;
the model of a step reads the stored ones and UC_RTSUC as L195 sets it
(`uc_setup`).

**The bounds of a step** (`src/model/bnd_stp.jl`; GAMS lines of solve.stp
unless a file is named). In GAMS a bound is an attribute of the variable and
lives through the whole run. bndmain.mod's second call (after each SOLVE)
resets VAR_ACT, VAR_FLO, VAR_SIN and VAR_SOUT of storage processes,
VAR_NCAP, VAR_CAP, VAR_COMNET, VAR_COMPRD and part of the user constraints'
slacks before it reads the data again; VAR_IRE, VAR_UPS, VAR_UPT, VAR_UDP,
VAR_SCAP, VAR_BLND, VAR_CUMFLO, VAR_CUMCOM, VAR_CUMCST and VAR_OBJ keep what
a step gave them. So TIMES.jl keeps one bound table for the run and applies
GAMS's statements to it in GAMS's order:

| Function | GAMS | What |
| --- | --- | --- |
| `stp_bounds_init!` (from `stp_init!`) | maindrv.mod L92; bndmain.mod with 0 | the table of an ordinary run (SUBT is every period then, ppmain.mod L253) |
| `stp_step_bounds!` (from `stp_step_prep!`) | L193; L199-233; L267-281 | bnd_ucw.mod with the resets of bnd_ucv.mod L24-25; the periods already solved fixed at the levels of the point store (VAR_ACT, VAR_FLO, VAR_SIN, VAR_SOUT, VAR_IRE, VAR_UPS, VAR_UPT, VAR_UDP, VAR_COMNET, VAR_COMPRD, VAR_NCAP, VAR_SCAP, VAR_BLND), their VAR_CAP freed (CAP_BND for NO_RVP); bnd_cum.mod and the lower bounds of VAR_CUMFLO and VAR_CUMCOM it relaxes (L229-230); the pending periods fixed at zero (VAR_ACT, VAR_FLO, VAR_SIN, VAR_SOUT, VAR_COMNET, VAR_COMPRD, VAR_BLND), their VAR_CAP bounded by CAP_BND |
| `stp_bndmain!` (from `stp_next!`) | L319; bndmain.mod with 1 | the families above reset and taken from the data again, for the periods of the next step where the statement has `%R_T%` |
| `stp_model` | the model the SOLVE of a step gets | the model of one step: a new JuMP model on the run's data, bound table and point store; `generate!` builds it |
| `bnd_ucw!(...; reset=true)` (src/model/bndmain.jl) | bnd_ucv.mod L24-25 | the upper bound of every slack to INF; the lower bound to -INF where the macro's condition holds (all of VAR_UC, VAR_UCT, VAR_UCTS; VAR_UCR under UC_R_EACH; VAR_UCRT and VAR_UCRTS under UC_T_EACH) |

The point store now also keeps the levels these fixes read (VAR_ACT, VAR_FLO,
VAR_IRE, VAR_SIN, VAR_SOUT, VAR_UPS, VAR_UPT, VAR_UDP, VAR_COMNET,
VAR_COMPRD, VAR_SCAP, VAR_BLND).

Two readings the check confirms:

- V is a control index of the fixes over RTP_VINTYR and RTP_CPTYR, and L115
  takes the pending periods out of V. So the fixes of the pending periods at
  zero (L268-272) reach what an earlier vintage does there, not a pending
  vintage's own variables: `VAR_ACT(REG1,2030,2030,EXPLPG1,ANNUAL)` keeps its
  bound from the data in step 1, in GAMS's LP and in TIMES.jl's.
- L270 is a comment in v4.9.7: the trade of a pending period is not fixed.

How it was checked. For each step, in GAMS's order: `stp_step_prep!`,
`stp_model`, `generate!`, then the LP against `steps/<k>/matrix` (the model
GAMS solved in that step, written by CONVERT) at 1e-9: rows, columns,
coefficients, right-hand sides and bounds; then GAMS's levels and marginals
of the step loaded and `stp_next!`.

| Step | REDUCE off: rows / columns / nonzeros, GAMS and TIMES.jl | as run | Layer 2 |
| --- | --- | --- | --- |
| 1 | 5,921 / 6,717 / 20,736 | 2,201 / 3,183 / 12,216 | PASS, PASS |
| 2 | 2,975 / 4,421 / 12,438 | 1,133 / 2,305 / 7,782 | PASS, PASS |
| 3 | 1,380 / 3,179 / 6,930 | 540 / 1,949 / 4,756 | PASS, PASS |

- Negative control: the same check without GAMS's levels loaded between the
  steps passes step 1 and fails steps 2 and 3 on 409 and 584 column bounds
  (as run), so the comparison does test the fixes.
- In the run with REDUCE the trade flows that carry a level are replaced by
  the activity, and every level of VAR_IRE GAMS writes is zero (560, 958 and
  1,270 records); the reference without REDUCE has 179, 216 and 251 nonzero
  levels of VAR_IRE and fixes at them, and its LPs are equal too.
- CI: `test/unit/test_solve_stp.jl` (104 tests) compares the LP of each step
  with three more fixtures, `test/fixtures/demo12_step_step<k>_matrix` (the
  CONVERT matrix and its dictionary, about 1.3 MB in all, CC BY 4.0), and
  tests the bound table between the steps; the step fixtures now hold the
  levels of the variables added to the point store (about 1.4 MB in all).
  Both are made by `scripts/make_step_fixture.jl`.
- Every model that is not stepped: `eq_periods` is every period there and
  `bnd_ucw!` does not reset, so no statement changes; the whole test suite
  passes (34,780 of 34,780 tests), with layer 2 on every fixture.

Families the three LPs hold: EQE_ACTEFF, EQ(l)_COMBAL, EQE_COMPRD, EQE_CPT,
EQ(l)_INSHR, EQ(l)_OUTSHR, EQE_UCRT, EQE_UCRTS, EQL_ACTBND, EQL_CAPACT,
EQ_ACTFLO, EQ_CUMFLO, EQ_IRE, EQ_OBJ and its parts, EQ_PEAK, EQ_PTRANS;
VAR_ACT, VAR_CAP, VAR_COMNET, VAR_COMPRD, VAR_CUMFLO, VAR_FLO, VAR_IRE,
VAR_NCAP, VAR_OBJ, VAR_UCRT, VAR_UCRTS.

Translated as GAMS writes them, but not reached by demo12_step, so **not
checked against GAMS** at the time of change 3 (demo12_step2 reaches the
CAP_BND, VAR_CUMCOM and slack rows since, "Change 5 as built"; the others
wait for the feature's own stepped case):

| Branch | Lines of solve.stp |
| --- | --- |
| the fixes of storage flows (VAR_SIN, VAR_SOUT) | 203-204, 271-272 |
| the fixes of VAR_UPS, VAR_UPT, VAR_UDP (dispatching, unit commitment) | 205-207 |
| VAR_SCAP (early retirement) | 220 |
| CAP_BND on VAR_CAP (NO_RVP; the pending periods) | 218-219, 279 |
| VAR_CUMCOM (COM_CUM) | 227, 230 |
| blending: VAR_BLND levels and fixes | 232-233, 281 |
| the resets of the slacks VAR_UC, VAR_UCR, VAR_UCT, VAR_UCTS (bnd_ucv.mod L24-25; a unit test on a made-up table only) | 193 |
| EQE_UCRS, and the period test of the equation families demo12_step has no row of: storage (EQ_STGAUX, EQ_STGFLO, EQ_STGIPS, EQ_STGTSS), EQ(l)_FLOBND, EQ(l)_FLOFR, EQ(l)_FLOMRK, EQ(l)_BLND, EQ(l)_BNDNET/BNDPRD, EQ(l)_CAPVAC, EQ(l)_IREBND, EQ(l)_XBND, the VDA families (EQ(l)_ASHAR, EQ(l)_CAFLAC, EQ_ACTUPS and the unit commitment, EQ_SLSIFT, the grid) and early retirement | maindrv.mod L38-40 |

Not translated: VAR_DAM (L212; damage is refused; change 77c). VAR_ELAST
(L211, L276) is translated since M1.3 change 77b (22 Dec 2026), with bndmain.mod
L20-21 after each step; only a demand aggregate (MI_DMAS) is still refused. Also not translated:
the REG_FIXT loops (L199, L234, L266, L282) and L236-264 (FIXBOH refused); the %SOW% forms (STAGES refused).

One statement to flag: **L281 fixes the blending variables of the pending
periods at zero, and no statement in v4.9.7 lifts that fix** (the only
statements on a bound or level of VAR_BLND outside the reports and the
restart files are L232, L233 and L281; bndmain.mod does not touch VAR_BLND).
So in a stepped run with blending, VAR_BLND would stay fixed at zero when a
pending period becomes a step's own. Translated as written; no open model
has blending in a stepped run, so it is not checked against GAMS
(docs/discrepancies.md, U7). Checked since on demo12_step3: GAMS does keep
the fix (D43; "Change 7 as built", below).

The run as a whole is still refused: `untranslated_families` notes
"(stepped run)" for the run's model, not for the model of a step, until the
loop with the SOLVE (change 4).

## Change 4 as built (15 Nov 2026)

**The loop.** `solve_stepped!(tm, optimizer)` (src/model/solve_stp.jl) solves
a stepped run to its end. `tm` is the run in the state an ordinary run is in
when its model is generated, less `pp_clean!` (solve.mod L12 runs it inside
each step). In GAMS's order (lines of solve.stp unless a file is named):

| # | TIMES.jl | GAMS |
| --- | --- | --- |
| before | `stp_init!` | L9-107 |
| 1 | `stp_step_prep!`: the periods, the data and the bounds of the step | L111-282, L288-289 |
| 2 | `pp_clean!` | solve.mod L12 |
| 3 | `stp_model`, `generate!`: the model of the step, built anew | the model the SOLVE generates (solve.mod L37) |
| 4 | the solve; a step that does not end optimal stops the run with GAMS's message, `*** ERRORS DURING SOLUTION ***` | L291-294; solve.mod L37, L41; err_stat.mod L63-69 |
| 5 | `stp_merge_point!`: the levels and reduced costs of the step's variables into the point of the run; every other variable keeps what the earlier steps left | L286, `OPTION SOLVEOPT=MERGE` |
| 6 | `stp_next!`: the next step's periods, the saved data restored, the bounds set again | L295-319 |
| after | `stp_finish!`: the EPS levels of VAR_NCAP removed; the marginals of VAR_NCAP, VAR_ACT, VAR_FLO and VAR_IRE of the periods before the last step set to zero | L325-329 |

The loop runs while a period is left (L109). It returns one record per step
(the periods, rows, columns, objective, status, and the seconds to prepare,
generate and solve), also kept in `tm.cache["STP_STEPS"]`. The solver is an
argument, as everywhere in `src/`; a `step_hook` is called after each step
with the solved model, which is how the checks below look into a step and
load GAMS's point for the next one.

**The refusals removed.** `untranslated_families` no longer lists a stepped
run. `generate!` on the run as a whole stops with a message that names
`solve_stepped!` (a stepped run has no single model). What a stepped run
still cannot have is listed by `stp_unported` and refused before the first
step: FIXBOH, STAGES, SPINES, SENSIS, the climate extension (CLI), TM_HSX,
and OBJ ALT or LIN (the divisors of coef_alt.lin L137-157, change 6).

**The scripts.** `scripts/run_dd.jl --solve` solves a stepped run from its DD
files step by step, one line per step (its solution is not written to
`solution/` yet: M1.6). `scripts/m13_gate.jl` runs a stepped case to the end
(below). `scripts/m11_probe.jl`, `scripts/parity_report.jl` and the cuOpt
lane compare one LP per run, so they record a stepped run as skipped, with
the reason, instead of refused.

**How it was checked** (`scripts/m13_gate.jl` on TIMES_Demo-demo12_step, both
variants, from GAMS's input dump and from the DD files; HiGHS, 12 threads).
The run is solved twice.

First with GAMS's levels and marginals loaded after each step, so that a
difference in one step cannot hide in the next:

| Step | Layer 1 (957 sets and parameters after the SOLVE; 832 from the DD files) | Layer 2 (the LP against CONVERT's) | Objective, HiGHS here against GAMS/CPLEX | Relative difference |
| --- | --- | --- | --- | --- |
| 1 | PASS | PASS | 12,397,965.9863 | 2.9e-12 |
| 2 | PASS | PASS | 20,325,417.7629 | 1.0e-12 |
| 3 | PASS | PASS | 23,960,685.7370 | 3.2e-13 |

Each optimum is also evaluated in the other side's LP of the step: GAMS's
point in TIMES.jl's LP gives GAMS's objective, with a largest row violation
of 7.6e-8 (REDUCE off) and 1.1e-7 (as run) in step 1 and under 4e-9 after
(the same point is as feasible in GAMS's own LP); HiGHS's point in GAMS's LP
is feasible to 3.7e-9.

Then on TIMES.jl's own levels, the run as a user makes it: the objective of
each step equals GAMS/CPLEX's (2.9e-12, 1.0e-12, 3.3e-13), and the last
equals the final objective of GAMS/HiGHS (23,960,685.737). Both passes give
three steps, as GAMS does.

- CI: `test/unit/test_solve_stp.jl` (181 tests) runs `solve_stepped!` on the
  demo12_step fixtures both ways: layer 2 per step, HiGHS's optimum feasible
  in GAMS's LP and the objective per step against GAMS/CPLEX's on GAMS's
  levels; the objective per step and the final objectives of GAMS/CPLEX and
  GAMS/HiGHS on its own levels. The step fixtures' manifests now hold GAMS's
  objective of each step (`tjl_step_solve`) and the final objectives. GAMS's
  optimum evaluated in TIMES.jl's LP is checked by the gate script, not in CI.
- The whole test suite passes (34,857 tests).

**Flagged.**

- **More than one optimum.** On its own levels the LPs of steps 2 and 3 are
  not GAMS's: HiGHS and CPLEX end step 1 at different optima with the same
  objective, so the periods already solved are fixed at different levels
  (several hundred column bounds differ). On demo12_step the objectives of
  the later steps still agree to 1e-12. That is not guaranteed for every
  model: in a myopic run a later step depends on which optimum an earlier
  step took, and two solvers (or one solver with other settings) can then
  give different later objectives, in GAMS as well. The pass on GAMS's levels
  is the check that does not depend on this.
- **A step must end optimal.** GAMS also goes on after a step with model
  status 2, 7 or 8 (locally optimal, feasible, integer solution; the latter
  need a nonlinear or discrete model) and, under `ERR_ABORT=NO`, after any
  status (err_stat.mod L65). Here a step that is not optimal stops the run.
- **EPS marginals.** GAMS returns EPS as the marginal of a nonbasic variable
  whose reduced cost is zero; here it is zero (no record). No statement that
  prepares a later step's model reads a marginal; PAR_CUMFLOM and PAR_UCR
  (L288-289) can differ in such a record on TIMES.jl's own levels.
- **Equations.** The levels and marginals of the equations of a step are not
  kept: the loop does not read them. The reports of a stepped run need them
  (M1.6).
- **Solver settings not reproduced**: the advanced basis between the steps
  (`BRATIO=1`, L285), PRIOROPT (solve.mod L15), TOLPROJ (L18). None changes
  an LP or its optimum value. The solver option file (solve.mod L14) is read
  since 20 Nov 2026, for HiGHS only (q1 of that day; `src/solver_options.jl`),
  in every step as in a single solve.
- **Not translated**: L330 (MY_FYEAR, for FIXBOH).
- **Not checked against GAMS**: every branch demo12_step does not reach
  (the lists under changes 2 and 3, and below), now also on TIMES.jl's own
  levels; `stp_finish!` on VAR_FLO and VAR_IRE marginals is tested on a
  made-up point as well as on demo12_step.

## Change 5 as built (15 Nov 2026)

A second crafted case, **demo12_step2** (`reference/dd/demo12_step2/`), for
the branches of solve.stp that demo12_step does not reach. It is demo12 with
TIMESTEP 20 and G_OVERLAP 15, the DD files of three other crafted cases
(`ucdyn.dd`, dynamic user constraints; `ucrt.dd`, UC_DYNBND; `cumc.dd`,
cumulative commodity and flow bounds) and `step2.dd`: CAP_BND UP, LO and FX;
a user constraint summed over the periods (UC_T_SUM) for one region and one
summed over the regions as well; a user constraint summed over the regions
with a negative coefficient, each period; REG_CUMCST.

GAMS 54.6.1 solves three steps, and the second and the third solve periods
again:

| Step | Periods solved (SUBT) | Fixed (BACKWARD) | MIYR_VL |
| --- | --- | --- | --- |
| 1 | 2005, 2010, 2015, 2020 | none | 2025 |
| 2 | 2015, 2020, 2030 | 2005, 2010 | 2040 |
| 3 | 2030, 2050 | 2005, 2010, 2015, 2020 | 2052 |

**One statement corrected** (`src/model/bndmain.jl`, `bnd_cum_flo` and
`bnd_cum_com`). bnd_cum.mod is included before the loop and again in every
step (solve.stp L227), and it is not idempotent: the second pass reads the
modifier the first pass left as the row number of MULTI, and the lead
`J+(N-1)` is then -1.2. TIMES.jl stopped there ("not an integer lead");
GAMS rounds the lead (G29), finds no element and sets no modifier. The lead
is now `glead(n - 1)`, as GAMS has it, also in a run that is not stepped.
The effect in GAMS, followed here: from its first step on, a stepped run
applies a cumulative bound to EOH without the modifier of the flexible
horizon (docs/discrepancies.md, D41).

**The harness, 0.3.5.** GAMS writes "N projected" after the number of single
variables in MODEL STATISTICS when it moved N starting levels onto their
bounds; in a stepped run the levels of an earlier step can lie outside a
relaxed bound by a rounding. `parse_solves` reads the line with or without
it (it took such a step for one without statistics, and the reference ended
with CHECK). References made with 0.3.4 stay valid.

**The gate script.** The pre-solve dump of a stepped run is the state after
the last step, so `scripts/m13_gate.jl` leaves the symbols the loop assigns
out of the pre-solve checkpoint and compares them after each step instead
(`steps/<k>/final`). demo12_step2 reaches 19 more of them (46 in all):
CAP_BND, the six UC_RHS tables, PRC_DYNUC, RTP_VARP, RXX, UC_T_SUM, UC_T,
UC_T_EACH, UC_T_SUCC, UC_RTSUC, REG_CUMCST, COM_CUM, FLO_CUM, RC_CUMCOM.

**Checked** with `scripts/m13_gate.jl`, both variants, from GAMS's input
dump and from the DD files (four runs, all PASS; HiGHS with 12 threads).
The chain to the pre-solve state passes (833 symbols at each checkpoint,
959 at coef, 787 at presolve). Then the stepped run, first with GAMS's
levels loaded after each step:

| Step | Layer 1 | Layer 2: rows, columns, nonzeros (REDUCE off; as run) | Objective, GAMS/CPLEX | TIMES.jl with HiGHS on its own levels, relative difference |
| --- | --- | --- | --- | --- |
| 1 | PASS, 957 symbols | PASS: 6,019, 6,813, 21,560; 2,299, 3,279, 13,040 | 42,561,995.5428 | 1.6e-13 |
| 2 | PASS, 957 symbols | PASS: 4,630, 5,960, 18,508; 1,800, 2,916, 11,458 | 77,180,290.0509 | 8.0e-14 |
| 3 | PASS, 957 symbols | PASS: 2,893, 4,637, 12,860; 1,149, 2,523, 8,348 | 80,873,281.9743 | 2.0e-13 |

Each optimum is evaluated in the other side's LP at every step: GAMS's
point in TIMES.jl's LP (largest row violation 1.1e-7 in step 1, under
3e-8 after; it gives GAMS's objective) and HiGHS's point in GAMS's LP
(under 2e-8). On TIMES.jl's own levels the
last objective equals the final objective of GAMS/HiGHS
(80,873,281.97428). From the DD files layer 1 compares 832 symbols per
step.

**What the case reaches** (records in GAMS's dumps of steps 1, 2, 3, as
run; TIMES.jl equal in each):

| Branch | Lines of solve.stp | In demo12_step2 |
| --- | --- | --- |
| G_OVERLAP given | 44, 305 | 15: steps 2 and 3 solve the periods of the overlap again |
| CAP_BND: FX copied to LO and UP, RTP_VARP, the capacity levels | 69, 96-98 | 13 records, RTP_VARP 45 |
| CAP_BND relaxed after each step | 190-191 | UP = MAX(bound, level × (1 + 3e-6)): 50 → 50.00015 where the level sits on the bound, unchanged where it is below; LO × (1 - 3e-6) in every step: 2 → 1.999994 → 1.999988 |
| CAP_BND on the capacity of fixed and of pending periods | 217-219, 279 | NO_RVP 0, 10, 9, with 7 and 5 UP or LO records of CAP_BND on them; UP in the pending periods of step 1 |
| a user constraint summed over the periods | 132-137 | UC_T_SUM 20, 25, 30 |
| dynamic user constraints | 140-151 | UC_T_EACH 24, 18, 12; UC_T_SUCC and UC_RTSUC 78, 61, 44; UC_DYNBND 5 |
| the growth coefficients relaxed | 76, 183-185 | PRC_DYNUC 44 records, 13 relaxed between the steps (UP × (1 + 3e-6), LO × (1 - 1e-5)) |
| user constraints summed over the regions; all six kinds of right-hand side in UC_BND | 141-144, 155-175 | UC_BND 0, 66, 66 (kinds 1 to 6: 1, 3, 18, 6, 26, 12); the absolute tolerance of a constraint with a negative coefficient (UC_RN) |
| the right-hand side copied back | 176 | UC_RHS: 90 → 90.00027 → 90.00054 |
| REG_CUMCST: the upper bound of a range that ends in a fixed period removed | 196 | 5, 5, 3 records |
| COM_CUM and FLO_CUM through bnd_cum.mod in every step; VAR_CUMCOM | 222-230 | COM_CUM 7, FLO_CUM 22; levels of VAR_CUMCOM 5, VAR_CUMFLO 21, VAR_CUMCST 4 |
| the slacks of user constraints reset | 193 (bnd_ucv.mod L24-25) | VAR_UC, VAR_UCR, VAR_UCT, VAR_UCTS are columns of the LPs |

Families its LPs hold beyond demo12_step's: EQE_UC, EQE_UCR, EQE_UCT,
EQE_UCSU, EQE_UCSUS, EQE_UCRSU, EQE_UCRSUS, EQN_UCRTC, EQN_UCRTP, EQ_BNDCST,
EQ_CUMNET, EQ_CUMPRD; VAR_UC, VAR_UCR, VAR_UCT, VAR_UCTS, VAR_CUMCOM,
VAR_CUMCST.

**CI.** Fixtures of the case (about 10 MB: input, ppm, equ, the run file,
and a data and a matrix fixture per step) and `test/unit/test_solve_stp2.jl`
(90 tests): the chain from ppm to equ, each step's partition and layer 1,
the reach figures of the table above, layer 2 per step, and `solve_stepped!`
to the end on GAMS's levels and on its own (HiGHS). `test_ddsource.jl`
compiles the case from its DD files; `test_bnd_cum.jl` has the second and
the third pass of bnd_cum.mod.

**Flagged.**
- A CAP_BND upper bound below the capacity still standing makes the first
  step infeasible, as it makes a run that is not stepped (seen while the
  case was written; the case keeps its bounds above the standing capacity).
- **D41**: a stepped run loses the modifier of a cumulative bound to EOH
  (above). Followed as GAMS runs; a report to ETSAP needs James's yes.
- **Still not reached by an open stepped case**, translated as written:
  the copy-back of L177 and L180-181 (regions in REG_FIXT only) and of
  L178-179 (UC_T after L157: a user constraint summed over the regions
  that has a UC_CAP coefficient; demo12_step2's have UC_NCAP, so UC_T is
  empty and UC_RHST and UC_RHSTS keep their data values); L186-189
  (REG_FIXT); the fixes of storage flows (L203-204, L271-272), of VAR_UPS,
  VAR_UPT, VAR_UDP (L205-207) and VAR_SCAP (L220); RVPRL (L128); blending
  (L232-233, L281; U7); EQE_UCRS.
- **OBJ ALT or LIN in a stepped run stays refused.** The plan had it in
  this change; it is a file of its own (coef_alt.lin L137-157) with a case
  of its own, so it is change 6 (demo12_steplin). The stepped variants of
  the blending and the unit commitment cases are change 7.

## Change 6 as built (15 Nov 2026)

A stepped run with OBJ LIN or OBJ ALT: the divisors of the investment,
fixed and decommissioning costs are corrected in every step for the period
that the end of the step's horizon cuts (coef_alt.lin L137-157, under
LINFLO). Until this change such a run was refused.

**GAMS source** (v4.9.7 @ `d9a6a25`):
- solve.stp L104-107: before the loop, when ALTOBJ > 1, the divisors
  OBJ_DIVI, OBJ_DIVIV and OBJ_DIVIII are saved in STP_DIV, over the
  milestone years only (T). Translated in change 2 (`stp_init!`), checked
  now.
- solve.stp L124 with coef_alt.lin L137-157 (`coef_alt_stp!` in
  `src/coef/coef_alt.jl`, called by `stp_step_prep!`): RTP_CAPVL, the
  relative change of a capacity's discounted availability in the last
  period of the step (L139-146); without OBLONG, combined with the
  correction for trapezoidal periods (L150-153; L148 skips it with OBLONG);
  then each divisor of a milestone year is the saved one times 1+RTP_CAPVL
  (L155-157, over RTP: the divisors of past years keep their values).
- initmty.mod L421-423 and L432 (`init_altobj` in `src/dd/compile.jl`): the
  statements that set the scalar ALTOBJ from the OBJ and OBLONG controls
  (STD 0, ALT 2, LIN 3, OBLONG with ALT -2; 1 otherwise, L420). The DD
  reader stopped at them, so no run with OBJ STD, ALT or LIN could start
  from DD files.

**The cases** (`reference/dd/`, `reference/crafted.toml`). All five are the
run file of demo12_objinv (demo12 with decommissioning costs, a short-lived
plant and a lead time, so all three divisors have records) with other
controls:

| Case | Controls | What it checks | Where |
| --- | --- | --- | --- |
| demo12_steplin | OBJ LIN, TIMESTEP 20 | L137-157 without OBLONG, three steps | fixtures, CI; the gate script |
| demo12_steplino | OBJ LIN, OBLONG YES, TIMESTEP 20 | the OBLONG branch (L148), three steps | the gate script |
| demo12_stepalt1 | OBJ ALT, TIMESTEP 60 | OBJ ALT in a stepped run of one step | the gate script |
| demo12_lin | OBJ LIN | the base that is not stepped; initmty.mod L423 from DD files | the gate script, `scripts/m11_probe.jl` |
| demo12_alt | OBJ ALT | the base that is not stepped; initmty.mod L422 from DD files | the gate script, `scripts/m11_probe.jl` |

**demo12_steplin** (GAMS 54.6.1; the default overlap, half of TIMESTEP:
step 2 solves 2020 again):

| Step | Periods solved (SUBT) | Fixed (BACKWARD) | MIYR_VL | LP as run (rows, columns, nonzeros) | LP with REDUCE off | Objective, GAMS/CPLEX | TIMES.jl with HiGHS, own levels: relative difference |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2005, 2010, 2015, 2020 | none | 2025 | 2,201, 3,215, 12,253 | 5,921, 6,749, 20,871 | 12,226,884.0052 | 7.1e-13 |
| 2 | 2020, 2030 | 2005, 2010, 2015 | 2040 | 1,133, 2,339, 7,808 | 2,975, 4,535, 12,562 | 20,271,827.2496 | 1.8e-12 |
| 3 | 2050 | 2005 to 2030 | 2052 | 540, 1,959, 4,808 | 1,380, 3,189, 6,982 | 24,230,172.1369 | 2.0e-13 |

What the steps reach (records in GAMS's dump of each step, as run):

| Symbol | Step 1 | Step 2 | Step 3 |
| --- | --- | --- | --- |
| RTP_CAPVL | 396 | 498 | 586 |
| of them positive (the divisor is raised) | 1 | 1 | 1 |
| OBJ_DIVI that differ from the saved value (of 458) | 269 | 359 | 447 |
| STP_DIV (458 + 346 + 18 divisor records, less 42 of past years) | 780 | 780 | 780 |

With OBLONG (demo12_steplino) the steps have 147, 241 and 191 records of
RTP_CAPVL. In its last step all 191 are below 3e-10 in size: the
availability over the step's horizon and the period's own cancel but for
rounding, so the values are what GAMS's rounding of `**` leaves (below).

**Parity.** `scripts/m13_gate.jl` on the five cases, both variants, from
GAMS's input dump and from the DD files: all pass. For the three stepped
cases: the chain to the pre-solve state; with GAMS's levels between the
steps, layer 1 per step (958 sets and parameters; 957 for demo12_stepalt1),
layer 2 per step with GAMS's sizes, each optimum evaluated in the other
side's LP; on TIMES.jl's own levels, the objective of each step against
GAMS/CPLEX's and the last against GAMS/HiGHS's. demo12_steplino:
12,226,966.9684, 20,271,871.1782 and 24,230,247.8344 (relative differences
3.6e-12, 1.5e-12, 1.3e-12). demo12_stepalt1: 24,230,694.1056 (1.2e-13).
demo12_lin and demo12_alt: layers 1 and 2 and the solve (8,695 rows with
REDUCE off, 3,233 as run; objectives 24,229,859.0038 and 24,230,694.1049,
equal to GAMS/CPLEX's and GAMS/HiGHS's).

**GAMS's rounding of powers (G61).** RTP_CAPVL is a difference of terms
`1 - f**n` that nearly cancel, so the last bits of `**` show in it: with
Julia's `^` (the correctly rounded power) values of the order 1e-10
differed from GAMS's beyond 1e-9 relative. Probed on GAMS 54.6.1: `x**y`
is `exp(y*log(x))`, and `POWER(x,n)` is the product by repeated squaring
(`1/x/x` for n = -2). `gpow` and `gpower` (`src/model/gams_data.jl`) now
compute them so. This is shared code: every other fixture and reference
case stays within the tolerances (the full suite; the generated LPs are
unchanged at 1e-9).

**OBJ ALT in a stepped run of several steps fails in GAMS itself (D42).**
coef_alt.lin L51 (L52 with OBLONG) divides COEF_PVT of every period by a
sum over the years of the step's horizon; for a period beyond the horizon
the sum is empty. GAMS 54.6.1 reports "division by zero", skips the solve
of the step, clears the error (err_stat.mod L70) and goes on: on the run
file of demo12_objinv with OBJ ALT and TIMESTEP 20 it skips steps 1 and 2,
solves step 3 alone (objective 4,647,225.0032) and ends with "Normal
completion"; with OBLONG YES as well it skips step 1 and solves steps 2
and 3. TIMES.jl stops at the first such step with a
`DomainError` that names the line. With one step over the whole horizon
(demo12_stepalt1) no sum is empty and the run is as GAMS's.

**CI.** Fixtures of demo12_steplin (about 9.6 MB: input, ppm, equ, the run
file, a data and a matrix fixture per step) and
`test/unit/test_solve_stplin.jl` (91 tests): the chain from ppm to equ,
STP_DIV as saved, each step's partition, layer 1, the record counts and
values above, L155-157 as a relation between the symbols, layer 2 per step,
`solve_stepped!` to the end on GAMS's levels and on its own (HiGHS), and
the `DomainError` of a stepped OBJ ALT. `test_ddsource.jl` compiles the
case from its DD files and checks ALTOBJ for each setting of OBJ and
OBLONG; `test_gnum.jl` has GAMS's values of `**` and POWER where Julia's
`^` differs.

**Flagged.**
- **D42** (above): TIMES.jl stops where GAMS skips a step and goes on. A
  report to ETSAP needs James's yes.
- **initmty.mod L421 (OBJ STD) and L432 (OBLONG with OBJ ALT)** are
  translated as written and checked against the source's `$IFI` lines
  only: no reference run starts from DD files with them. L424 (MACRO) and
  L425 (VALIDATE) stay refused.
- **Checked on the workstation only** (no fixture): demo12_steplino,
  demo12_stepalt1, demo12_lin, demo12_alt.
- **Not checked under OBJ LIN by these five cases**: the weights of
  EQ_CUMFLO, EQ_CUMNET and EQ_CUMPRD (eqcumflo.mod L21, L24, L35;
  eqcumcom.mod L20, L23; the cases have no cumulative bound) and EQ_STGIPS
  (eqstgips.lin, still refused). The first is settled by the crafted case
  demo12_cumlin (15 Nov 2026, below).

**After change 6: the cumulative equations under OBJ LIN (15 Nov 2026).**
demo12_cumlin is the run file of demo12_cumc with OBJ LIN. With OBJ LIN a
period counts in a year range when M(T)+LAGT(T) is after its first year and
M(T)-LEAD(T) before its last, and its weight is the sum of its TPULSE over
the years of the range, where the standard objective counts the years of
the period in the range. In GAMS's LPs of the two cases the cumulative rows
have the same columns, and 46 of the 152 coefficients differ as run (50 of
164 with REDUCE off): for the range 2010-2200 the periods 2020, 2030 and
2050 weigh 7.5, 15 and 12.5 under OBJ LIN against 8, 15 and 12 years.
Nothing was to correct: layers 1 to 3 pass on both variants, from GAMS's
input dump and from the DD files (`scripts/m13_gate.jl`,
`scripts/m11_probe.jl`; 8,721 rows with REDUCE off, 3,259 as run; objective
24,241,216.775, equal to GAMS/CPLEX's and GAMS/HiGHS's). In CI,
`test/unit/test_cum_lin.jl` builds the rows from the pre-solve fixture of
demo12_cumc with the switch OBJ set to LIN and compares them with GAMS's
rows of demo12_cumlin (`test/fixtures/demo12_cumlin_cumrows.json`, 18 KB,
written by `scripts/make_rows_fixture.jl`). Not reached: the exchange
branch of EQ_CUMFLO (L29-30; the same weight).

## Change 7 as built (15 Nov 2026)

The third crafted stepped case, **demo12_step3** (`reference/dd/`,
`reference/crafted.toml`): demo12 with TIMESTEP 20 and the default overlap
(three steps: 2005-2020; 2020 and 2030; 2050), the DD files of five other
crafted cases and one of its own. It brings the variables that demo12_step
and demo12_step2 do not have:

| DD file | What it adds | Statements of solve.stp |
| --- | --- | --- |
| `uc.dd` (demo12_uc) | dispatching and unit commitment: VAR_UPS, VAR_UPT, VAR_UDP | L205-207 |
| `blnd.dd` (demo12_blnd) | refinery blending: VAR_BLND | L232-233, L281 |
| `ips.dd` (demo12_ips), `ls.dd` (demo12_ls) | an inter-period store and load shifting: VAR_SIN, VAR_SOUT | L203-204, L271-272 |
| `refit.dd` (demo12_refit) | retirement and refits: VAR_RCAP, VAR_SCAP, RVPRL | L128, L220 |
| `step3.dd` (new) | FLO_COST and FLO_DELIV on the flows of the two storage processes | L203-204 |

`step3.dd` is there for one reason. A storage flow of a period already
solved is in no row of a later step unless it has a cost: the objective row
then holds VAR_SIN and VAR_SOUT of every period up to the step's horizon
(eqobjvar.mod L88-91). Without the costs GAMS fixes those columns (L203-204)
and CONVERT writes none of them, so the fix could not be compared.

**Nothing was to correct**: the translation of change 3 is unchanged.

Checked on the workstation, GAMS 54.6.1 with CPLEX and HiGHS, REDUCE off
and as run:

- `scripts/m13_gate.jl` from GAMS's input dump: 36 checks, all pass. From
  the DD files: 38 checks, all pass. Per step: layer 1 on every set and
  parameter of the step's dump (958 symbols), layer 2 against the LP GAMS
  solved, each optimum in the other LP, and the objective.
- The LPs, rows, columns and nonzeros per step, equal to GAMS's: 6,635,
  7,485, 23,813; 3,297, 5,003, 14,176; 1,513, 3,685, 7,850 with REDUCE
  off; 2,867, 3,927, 15,165; 1,415, 2,857, 9,424; 649, 2,435, 5,620 as run.
- The objectives of the three steps, GAMS/CPLEX: 12,331,414.7759,
  20,235,475.8098 and 23,870,710.7256. TIMES.jl with HiGHS on its own
  levels: relative differences 2.8e-13, 9.1e-13 and 3.8e-13; the last one
  also equals GAMS/HiGHS's.

**What the case reaches**, counted in the LP GAMS solved in each step (the
counts are the same with REDUCE off and as run). Each cell gives the
columns of the variable, those fixed at zero, and those fixed at another
value:

| Variable | Step 1 | Step 2 | Step 3 |
| --- | --- | --- | --- |
| VAR_UPS | 168; 0; 0 | 54; 11; 1 | 16; 15; 1 |
| VAR_UPT | 72; 0; 0 | 72; 54; 0 | 72; 72; 0 |
| VAR_UDP | 88; 0; 0 | 46; 24; 0 | 32; 32; 0 |
| VAR_SCAP | 27; 1; 0 | 30; 4; 4 | 31; 13; 8 |
| VAR_RCAP | 29; 1; 0 | 30; 1; 0 | 22; 2; 0 |
| VAR_SIN | 46; 0; 0 | 60; 33; 0 | 73; 60; 0 |
| VAR_SOUT | 78; 0; 0 | 76; 31; 2 | 81; 58; 2 |
| VAR_BLND | 36; 0; 0 | 36; 26; 1 | 39; 38; 1 |

The rows of the equation families the first two cases have none of, in
steps 1, 2 and 3: EQL_BLND 7, 4, 2; EQG_BLND 8, 6, 3; EQE_BLND 3, 2, 1;
EQ_STGIPS 16, 11, 5; EQ_STGAUX 14, 11, 5; EQ_SLSIFT 80, 40, 20; EQL_REFIT
12, 13, 5; EQ_CUMRET 17 in each; EQL_SCAP 6, 7, 7; and in steps 1 and 2
EQ_ACTRAMP 32, 8; EQL_ACTUPS 16, 4; EQE_ACTUPS 32, 8; EQ_CAPLOAD 32, 8.
RVPRL (L128) is recomputed with the vintages of the step: 5 of its 8
records differ from the state after eqmain.mod in step 1 and 3 in step 2
(layer 1 of each step).

**Does the case really check each statement?** Each fix statement was
switched off in turn in TIMES.jl, and layer 2 of the three steps repeated
with GAMS's levels (a scratch script, not in the repository):

| Statement switched off | solve.stp | Layer 2 of steps 1, 2, 3 |
| --- | --- | --- |
| none | | pass, pass, pass |
| VAR_SIN of the periods already solved, fixed at its level | L203 | pass, FAIL (33 column bounds), FAIL (60) |
| VAR_SOUT, the same | L204 | pass, FAIL (33), FAIL (60) |
| VAR_UPS, the same | L205 | pass, FAIL (12), FAIL (16) |
| VAR_UPT, the same | L206 | pass, FAIL (54), FAIL (72) |
| VAR_UDP, the same | L207 | pass, FAIL (24), FAIL (32) |
| VAR_SCAP, the same | L220 | pass, FAIL (7), FAIL (20) |
| VAR_BLND, the same | L233 | pass, FAIL (18), FAIL (24) |
| VAR_BLND of the pending periods, fixed at zero | L281 | pass, FAIL (9), FAIL (9) |
| VAR_SIN and VAR_SOUT of the pending periods, fixed at zero | L271-272 | pass, pass, pass |

So the case checks L203-207, L220, L233 and L281. It does not check
L271-272, and no LP can: a pending period has no column in the LP of its
step, and bndmain.mod, included again after every step (L319), frees the
storage flows before the period is solved. L232 sets levels, a starting
point that an LP does not show.

**Blending stays fixed at zero after the first step, in GAMS itself (D43).**
Change 3 flagged that L281 fixes VAR_BLND of the pending periods at zero
and that no statement lifts the fix (docs/discrepancies.md, U7). The LPs
GAMS solved for demo12_step3 show it:

- Step 1 (2005-2020): the 36 VAR_BLND columns are free; 2030 and 2050 have
  none.
- Step 2 (2020, 2030): the nine columns of 2020, solved again, are free.
  The nine of 2030, the step's new period, are fixed at zero. The periods
  already solved are fixed at their levels (L233): all zero but
  `VAR_BLND(REG1,2010,TRAGSL,BIO)`, fixed at 1209.08.
- Step 3 (2050): the nine columns of 2050, the step's only period, are
  fixed at zero; so are those of 2020 and 2030.

TIMES.jl gives the same LPs (layer 2), so there is no known difference:
the translation follows the code. It looks like a fault of v4.9.7: every
other variable that L268-279 fix is free again when its period is solved.
A report to ETSAP needs James's yes (docs/decisions.md, Open decisions).

CI: `test/unit/test_solve_stp3.jl` (109 tests) on the fixtures of the case
as run (`demo12_step3_input`, `_ppm`, `_equ`, and one data and one matrix
fixture per step; about 10 MB): the chain from GAMS's ppm dump, layers 1
and 2 per step, the counts of the two tables above in TIMES.jl's LP and in
GAMS's, the columns of D43, and `solve_stepped!` with HiGHS to the end of
the run (layer 3 per step). `test_ddsource.jl` compiles the case from its
DD files and compares the result with GAMS's input dump.

Flagged:

- **Not reached by an open stepped case**, translated as written: the
  copy-back of L177 and L180-181 and L186-189 (regions in REG_FIXT only);
  L178-179 (a user constraint summed over the regions with a UC_CAP
  coefficient); EQE_UCRS; and L271-272, which no LP shows (above). TODO
  for a later release: a case for L178-179 and for EQE_UCRS.
- **One value each**: one blending level and one VAR_UPS level are fixed
  at a value that is not zero; two of VAR_SOUT and eight of VAR_SCAP.
- Not translated, as before: VAR_DAM (L212) with its refused feature
  (VAR_ELAST, L211 and L276: translated by M1.3 change 77b, 22 Dec 2026), FIXBOH and REG_FIXT, the %SOW% forms.

## What demo12_step reaches, and what it does not

Reached (records in the dump of step 2): user constraints by region and
period (UC_R_EACH, UC_T_EACH, UC_RHSRT 8, UC_RHSRTS 6) with UC_RN 3, R_UC 2
and UC_BND 14; cumulative flow bounds (FLO_CUM 18, VAR_CUMFLO 18) through
bnd_cum.mod in each step; VAR_CAP with RTP_VARP 18 and NO_RVP 4; RTC_NET 84
and RTC_PRD 12; trade between the two regions; the salvage preparation
(OBJ_LIFE 674, OBJSCC 107).

Not reached by demo12_step, translated as GAMS has them. The last column
is the state after change 7 (15 Nov 2026):

| Branch | Lines of solve.stp | Checked against GAMS? |
| --- | --- | --- |
| G_OVERLAP given by the user | 44 | yes: demo12_step2 |
| OBJ ALT or LIN (LINFLO): STP_DIV, coef_alt.lin STP | 104-107, 124 | yes: demo12_steplin, demo12_steplino (OBJ LIN), demo12_stepalt1 (OBJ ALT, one step; with several steps GAMS fails, D42) |
| CAP_BND | 69, 96, 190-191, 218-219, 279 | yes: demo12_step2 |
| a cumulative user constraint (UC_T_SUM) | 132-137 | yes: demo12_step2 |
| a dynamic user constraint (UC_T_SUCC, UC_DYNBND, PRC_DYNUC) | 144-151, 183-185 | yes: demo12_step2 |
| user constraints summed over regions (UC_R_SUM) and their right-hand sides | 141-144, 157, 178-179 | yes for L141-144, L157-176: demo12_step2; no for the copy-back of L178-179 (needs such a constraint with a UC_CAP coefficient) |
| COM_CUM (VAR_CUMCOM) | 186-189, 222-230 | yes for L222-230: demo12_step2; L186-189 are REG_FIXT only |
| REG_CUMCST | 196 | yes: demo12_step2 |
| the fixes of storage flows (VAR_SIN, VAR_SOUT) | 203-204, 271-272 | yes for L203-204: demo12_step3; L271-272 show in no LP ("Change 7 as built") |
| VAR_UPS, VAR_UPT, VAR_UDP (dispatching, unit commitment), VAR_SCAP (retirement), RVPRL | 128, 205-207, 220 | yes: demo12_step3 |
| blending | 232-233, 281 | yes: demo12_step3; GAMS keeps blending fixed at zero after the first step (D43) |
| elastic demand, damage (refused) | 211-212, 276 | no: with those features |
| FIXBOH and REG_FIXT | 46-49, 158, 177, 180-181, 186-189, 234-264, 315-317 | no: see "Flagged" |

## The gate on stepped runs: flush, time limit, reference faults, as built (19 Dec 2026)

A gate job could hang inside the HiGHS solve of a step, and a killed
job lost its output. Three changes:

- `scripts/m13_gate.jl` and `scripts/m13_probe.jl` print every line through
  `say` (print, then flush): stdout to a file is block-buffered, and a
  killed job lost what it had printed.
- When a step comes back infeasible, HiGHS.jl asks HiGHS for a
  dual ray, which HiGHS builds with a second dual simplex solve on one
  thread, with no limit. `stepped_check` now solves each step with
  `HiGHS.ComputeInfeasibilityCertificate() => false` (no ray asked for) and
  `time_limit` from `TIMESJL_GATE_TIME_LIMIT` (default 86400 s, 24 hours as #173), beside
  `threads` (`scripts/gate_highs.jl`). A step not optimal, the limit
  included, is a FAIL with its status, as before.
- A step of the reference GAMS/CPLEX run that did not end model status 1,
  solve status 1 (its raw codes in the manifest) is compared, but its point
  is not loaded as the start of the next step: the run on GAMS's levels
  stops with a CHECK line ("a reference fault, not a mismatch"), which is
  not a pass. The run on TIMES.jl's own levels is unchanged.

Check: `test/unit/test_gate_highs.jl`, `test/unit/test_gams_status.jl`; the
gate on demo12_step, step2, step3 and steplin; the gate on a copy of
demo12_step's reference with step 2 marked solve status 4, model status 7.

## The probe on stepped runs, as built (18 Dec 2026)

`scripts/m13_probe.jl` (the nightly's layer-1 probe) compared the coef ->
presolve steps of a stepped run on every symbol at the pre-solve dump. That
dump holds the state after the loop of solve.stp (every step without a
solve), so eqobsalv_prep, eqmain_prep and pp_clean failed on the symbols the
loop assigns. The probe now leaves those out there, in stepped runs only,
as `scripts/m13_gate.jl` does: `STEPPED_LOOP_SYMBOLS` moved with its
docstring to `scripts/stepped_loop.jl`, with the filter
`stepped_presolve_names`; the probe includes it, and the gate through the
probe. The gate's own comparison is unchanged and still checks those
symbols after each step.

Check: the probe on demo12_step, demo12_step2, demo12_step3 and
demo12_steplin (v4.9.8 references, both variants): 28 FAIL lines before,
0 after (280 PASS). Unit test: `test/unit/test_stepped.jl`.

## The gate's CPLEX check: a TIMES.jl-side option file (ref-q1), as built (27 Dec 2026)

A harness rule, not a translation change (ref-q1, James, 27 Dec 2026). The
gate's CPLEX check of TIMES.jl's LP (`scripts/m13_gate.jl --solver cplex`,
CPLEX inside GAMS through GAMS.jl) reads the option file the GAMS/CPLEX
reference solve read. Where that file does not bring TIMES.jl's form of the
same LP to a clean optimum (model status 1, solve status 1), a TIMES.jl-side
file takes its place for that one run.

- The file: `reference/tjl-solver-opts/<model>/<variant>/<solver>.opt`, one
  per run (no model-level file), with a `* Reason:` comment line that the
  gate prints; `reference/tjl-solver-opts/README.md` holds the rule and the
  evidence for each file. The GAMS reference runs never read that folder,
  and no reference manifest is changed.
- `scripts/ref_optfile.jl`: `reference_optfile` looks there first
  (`tjl_optfile`); when a file exists its source is `tjl_override`, with its
  reason and the reference's own file it replaces (`reference_own_optfile`,
  the lookup as before). Without one, the answer is the reference's own, as
  before.
- The CPLEX line of the gate (`optfile_text`): unchanged for the
  reference's own file. For a TIMES.jl-side file it names the file, the
  reference's file it replaces, the options that differ from it, and why.
- Layer 2 still comes first and must pass; layer 3 is unchanged (objective
  within 1e-6 of GAMS/CPLEX's).
- First use: TIMES-NZ-shift-v308 `reduce_off`, the reference override with
  `scaind 0` changed to `scaind -1`. With the reference's file CPLEX ended
  TIMES.jl's LP "optimal with unscaled infeasibilities" (model status 1,
  solve status 4); with `scaind -1`, model status 1, solve status 1 in two
  runs, objective within 1e-6 of GAMS's (local diagnostic, 26 Dec 2026).
  `as_run` keeps the reference's file.
- Unit tests: `test/unit/test_ref_optfile.jl` (no GAMS). The live check on
  TIMES-NZ-shift-v308 with `--solver cplex` is a heavy run, queued by the
  managing session.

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
IREAUXBAL).
Four cases are not exact: SOLMIP,
whose global the source sets again at five places after maindrv.mod (all
refused on their own data but prepret.dsc L39, which any DSC YES that
reaches it without init_ext.dsc's global NO can reach, such as a run
file's own `$SET DSC YES` or a `$SETGLOBAL DSC YES` after `$BATINCLUDE
initmty.mod` on a run that did not load the DSC extension there: both
stopped since M1.5 change 18); MIXLP, NONLP and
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
  L221); and VDA not exactly YES (eqmain.mod L23, uc_cap.mod L36). Change 8
  also stopped a run where GAMS and TIMES.jl disagreed on the extended QA
  checks (pp_qack.mod L212-213); change 18 removed that refusal, because
  both now read the same VDA, XTQA and DEBUG.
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
M1.5 change 18, "run switches read as GAMS compiles them" ("Change 18 as
built").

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

## Change 11 as built (30 Dec 2026)

The run option OBJANN YES, the annualised objective: `src/model/eqobjann.jl`,
from eqobjann.tm L9-100 and eqobjcst.tm L17-63 (TIMES v4.9.8), which
eqobj.mod L70 includes under `$IFI %OBJANN%==YES`, without arguments (so
the `$IF %1==N $GOTO COEF` of L14 is false: G80).

- **The switch** (`objann_on`): any case of YES, after maindrv.mod L33-36:
  STAGES or SPINES YES set OBJANN to NO; SENSIS YES sets STAGES to `Yes`,
  which the case-exact L36 does not read, so OBJANN stays on (G82).
- **The data** (`eqobjann_prep!`, pre-solve step `eqobjann_prep` in
  `PRESOLVE_STEPS`, after `eqobsalv_prep`): OBVANN and
  SUM_OBJ('OBJSAL','OBJSAL') = 0 (L16-17); COEF_OBINV and COEF_OBFIX
  (L37-98), statement by statement; OBJ_SUMSI and COEF_CRF cleared (L100).
  Under OBJANN the step owns SUM_OBJ and OBJ_SUMSI in the probe: the symbol
  lists of `eqobjinv_prep` and `eqobsalv_prep` leave them out then, and
  only then.
- **The rows** (`eq_objann!`, called by `eq_obj!` in the place of
  `eq_objinv!`, `eq_objfix!`, `eq_objvar!` and `eq_objsalv!`: mod_equa.mod
  L31 takes EQ_OBJINV, EQ_OBJFIX, EQ_OBJVAR and EQ_OBJSALV out of the model
  and L49 adds the four families): EQ_OBJANN(OBVANN,R,CUR) (eqobjann.tm
  L25-29), EQ_ANNINV, EQ_ANNFIX and EQ_ANNVAR(R,T,CUR) (eqobjcst.tm L17-26,
  L32-43, L49-63), with the variable VAR_ANNCST(OBV,R,ALLYEAR,CUR), positive
  (eqobjann.tm L18).
- **The two included bodies.** EQ_ANNVAR is the body of eqobjvar.mod with
  T controlled by the row (`$BATINCLUDE eqobjvar.mod mod *`, L51; G81), and
  EQ_ANNFIX includes prepret.dsc OBJFIX the same way (L39). Both are the
  existing translations with one new keyword argument each:
  `eq_objvar!(tm; rows=...)` hands its body to the caller, which calls it
  once per period, and `objfix_ret!(...; period=t)` keeps the terms of one
  period. `eq_objann!` is the only caller that passes either; without the
  argument both run as before (the order check: 67 fixtures identical).
- **Refused with a message** (`objann_unported`, read by `eqobjann_prep!`
  and by `objective_unported`): OBJANN YES with DAM_COST data (eqobjcst.tm
  L55-56; D58), with TIMESED YES and a demand aggregate MI_DMAS (L57-61),
  in a stepped run, and with SENSIS YES (U20). Change 22 settles the first
  three ("Change 22 as built"): GAMS does not compile the first, and the
  other two are translated but for the forms named there.
- **Every `%OBJANN%` in the v4.9.8 source**: maindrv.mod L36 (set to NO
  under STAGES: `objann_on`); eqobj.mod L70 and mod_equa.mod L31 and L49
  (this change); eqobj.tm L42, mod_equa.tm L32,
  mod_vars.msa L33, equ_ext.msa L11-12, solprep.msa L38 and L42 and
  solve.msa L70: MACRO's, outside Phase 1. No report file tests it;
  rptmain.tm L58-61 and rpt_ext.mlf L55 read VAR_ANNCST, in MACRO runs only
  (M1.6's or later, not translated here).

Checks, on the crafted cases demo12_objann (demo12_objinv with OBJANN YES)
and demo12_objannret (the same with refit.dd, early retirement), references
made on the workstation under Linux on 30 Dec 2026 (GAMS 54.6.1, CPLEX and HiGHS, TIMES v4.9.8),
reduce_off and as_run: layer 1 on every checkpoint from the input dump
(`m13_gate.jl`) and on the step's 6 symbols (`m13_probe.jl`: 800 and 840
GAMS records); layer 2 from the DD files (8,729 rows, 9,703 columns, 32,294
coefficients and 3,267, 4,519, 19,278 on demo12_objann; 8,927, 9,925,
33,379 and 3,385, 4,661, 20,203 on demo12_objannret); layer 3 with HiGHS
against GAMS/CPLEX's objective (relative difference below 1e-14 on all
four). CI: `test/unit/test_m15_objann.jl`, on the rows of demo12_objann as
run kept in `test/fixtures/demo12_objann_annrows.json` (43 rows, 2,787
coefficients), built from the pre-solve fixture of demo12_objinv.

A third case, demo12_objannsal (demo12_scapin with OBJANN YES), reaches the retirement
salvage term of EQ_OBJANN (eqobjann.tm L27-28), which demo12_objannret does not: layers 1
to 3 pass on it too (8,775 rows, 9,789 columns, 32,815 coefficients and 3,313, 4,605,
19,799).

What no case reaches is in U19.

## Change 22 as built (31 Dec 2026)

OBJANN YES in the combinations change 11 refused: with DAM_COST data (a),
with TIMESED YES and a demand aggregate (b), and in a stepped run (c). Each
has its own crafted run file. All of it is in `src/model/eqobjann.jl`.

**(a) With DAM_COST data.** GAMS stops at compile time (`demo12_objanndam`;
G107, U35, D58), so there is nothing to translate. The refusal is
lasting, and its message says that GAMS does not compile the combination in
TIMES v4.9.8 (m15-q3, answered yes by James on 1 Jan 2027).

**(b) With TIMESED YES and a demand aggregate (MI_DMAS).** eqobjcst.tm
L57-61 is translated (`annvar_dmas!`, called by `eq_objann!` for each
EQ_ANNVAR row): minus the sum over MI_DMAS(R,COM,C) and BDNEQ with
MI_ESUB(R,T,COM), of BDSIG times, over RTCS_VARC(R,T,C,S) with
COM_STEP(R,C,BD), COEF_PVT * COM_BPRICE times the sum over RCJ of VAR_ELAST
* MI_AGC. It stands on the side of VAR_ANNCST, after the `=E=` of
eqobjvar.mod L109. MI_AGC is bnd_elas.mod L30-34. Still refused: a run where
an aggregate COM of MI_DMAS has no MI_ESUB(R,T,COM) record in any period
(pp_micro.mod L39; an EPS record is a record, as in GAMS, where `$MI_ESUB`
holds for EPS). By the source GAMS generates such a run with an empty term
(bnd_elas.mod L19 and L30 assign nothing without MI_ESUB): the refusal is a
choice for want of a GAMS reference. The same cost is also in EQ_OBJELS
(D73, a candidate).

Checks: `test/unit/test_m15_objann.jl` on demo12_edagg's pre-solve fixture
with OBJANN YES (60 coefficients of VAR_ELAST in EQ_ANNVAR, none in the
first period, equal to the term computed from MI_AGC's records); layers 1
to 3 on demo12_objannagg, both variants, from the input dump and from the DD
files, passed at 4d89178.

**(c) In a stepped run.** What GAMS did in the reference of demo12_objannstp
(demo12_objann with TIMESTEP 20; GAMS 54.6.1, both variants): the run
compiles and solves in three steps (the first over 2005 to 2020), each
optimal.

Computed once, before the loop: solve.stp has no line on OBJANN, COEF_OBINV,
COEF_OBFIX or VAR_ANNCST, and eqobjann.tm L37-100 runs only at eqobj.mod
L70. COEF_OBINV then holds no salvage share and no decommissioning cost, and
no salvage is credited (G126 has the lines and the reason). It has 444
records against 448 in demo12_objann: 120, of the vintages 2015 to 2050 that
have a salvage share there, are higher, the four of ELCREHYD00's past
vintages are absent, and the other 324 are equal. COEF_OBFIX is equal (346
records). Both are the same after every step.

Changed in each step: the contents of the rows, which read symbols of the
step when they are generated.
- V: solve.stp L115 takes the FORWARD periods out, and with them the
  vintages of RTP_CPTYR(R,V,T,P) in EQ_ANNINV and EQ_ANNFIX.
- Y_EOH: solve.stp L118-119 ends it at the step's last year, which EQ_ANNVAR
  reads through %TPULSE% (eqobjvar.mod L14-17).
- The fixes of the earlier (L200-220) and the pending periods (L268-281).
- Under LINFLO (OBJ LIN, or OBJ ALT without OBLONG) also OBJ_PVT
  (coef_alt.lin L46-47, through solve.stp L124).

The reference shows it, in nonzeros of the two regions' rows together, as
run: EQ_ANNINV for 2030 has 201, 290 and 290 in the three steps, EQ_ANNVAR
for 2050 has 2, 2 and 148. Every step's model holds EQ_ANNINV, EQ_ANNFIX and
EQ_ANNVAR for all six periods (12 rows each; eqobjcst.tm L17, L32, L49 are
over R,T, not %R_T%), 6 EQ_OBJANN rows and 36 VAR_ANNCST columns, none
fixed. The steps have 2,235, 1,167 and 574 rows and 3,039, 2,250 and 1,983
columns as run.

The code: no stepped code changed (`src/model/solve_stp.jl` is untouched).
`eqobsalv_prep!` already clears SALV_INV in a stepped run before
`eqobjann_prep!`, and `eq_objann!` writes its rows over all periods from the
step's V, Y_EOH, OBJ_PVT and fixes. Only `objann_unported` changed: a stepped
run is refused only with early retirements (VNRET defined, or a PRC_RCAP
member). The retirement term of EQ_OBJANN (eqobjann.tm L27-28) would then
read OBJ_SUMS, OBJSCC, OBJ_DCEOH (solve.stp L127, by eqobsalv.mod L23-83)
and RVPRL (solve.stp L128) as each step recomputes them; that of EQ_ANNFIX
(eqobjcst.tm L39: prepret.dsc L134-156) RVPRL, Y_EOH and, under LINFLO,
OBJ_DIVIV (coef_alt.lin L156). By the source GAMS runs that too: the refusal
is a choice for want of a reference (a stepped demo12_objannsal would give
one).

Checks: a probe on the reference, no solve, with TIMES.jl's own state from
GAMS's ppm dump and GAMS's levels between the steps: COEF_OBINV, COEF_OBFIX,
SUM_OBJ and OBVANN equal GAMS's pre-solve dump, and in each of the three
steps all 958 sets and parameters of the step's dump (layer 1) and the
step's LP (layer 2) match at 1e-9, both variants.
`test/unit/test_m15_objann.jl`: from the DD files, the state before the loop
against TIMES.jl's own of demo12_objann, and the first step's model (the
three families over six periods; GAMS's 2,235 rows, 3,039 columns and 12,744
nonzeros). The gates on demo12_objannstp, from the DD files and from the
dump, with solve, both variants, passed at 9c1dd9d.

Not tested, for want of a case; OBJANN YES in a stepped run:
- with elastic demands (TIMESED YES without MI_DMAS; each is translated, the
  pair has no case);
- with OBJ ALT or LIN (OBJ_PVT and the divisors then change per step);
- with ANNCOST LEV (eqobjann.tm L69);
- with shapes or NCAP_CPX on the fixed costs (L81-90), or with OBJ_SUMIVS,
  the decommissioning surveillance (L93);
- with past vintages of PRC_RESID (L63-64, L96-98);
- with G_OVERLAP given;
- with more than one currency.

Layer 4 (the reports) of a stepped OBJANN run is not compared.

## Change 10 as built (31 Dec 2026)

The run option SOLVE_NOW NO (#223 d1), in `src/run.jl`. The source names
SOLVE_NOW in four lines (TIMES v4.9.8):

| GAMS line | Text | What it does | TIMES.jl |
| --- | --- | --- | --- |
| initsys.mod L178 | `$ SET SOLVE_NOW     YES` | a `$SET` inside initsys.mod: gone when that file ends (G62), so maindrv.mod sees no SOLVE_NOW unless the run sets one | nothing to do: a run that sets none is solved |
| solve.mod L22 | `$  IF '%SOLVE_NOW%'==NO  $GOTO NO_SOLVE` | with NO, L23-45 are not compiled: no SOLVE statement (L34, L37), no check of the solve (L41), no www_out.cgi (L44). L12-18 run: pp_clean.mod, the option file number, MODELSTAT 0 | `run_model` does not solve |
| maindrv.mod L114 | `$   IF %SOLVE_NOW% == NO     $GOTO SKIPTOEND` | with NO, L115-131 are not compiled: the reports (rptmain.mod, L120), the base prices (wrtbprice.mod, L121-122), the renaming of the saved point (spoint.mod with 0, L123), the error checks after the reports (L128-129) | `run_model` ends after the model is generated: no `solution/`, no base price folder |
| solve.stp L15 | `$IF NOT %RPOINT%==NO $SET SOLVE_NOW NO` | under RPOINT, maindrv.mod L105 jumps to the reports past L113 and L114, so solve.stp is then reached only from rpt_ext.msa L23 (MACRO MSA) | RPOINT and MACRO are refused |

Both tests are `$IF`, case-exact: `No` and `no` are not NO, and the run is
solved. Everything before L114 runs with NO as without: the
preprocessing, the coefficients, the equation declarations, the MODEL
statement, the bounds, the QA checks and their log (pp_qack.mod, L97), the
error checks of L102-103 and spoint.mod with 1 (L104).

The other solve files reach solve.mod L22 too. solve.stp L294 includes it
once per step, so a stepped run with NO goes through its loop without a
solve; solve.stc includes it at L52, L84, L101 and L106. rpt_ext.ecb L67
includes solve.mod again and rpt_ext.msa L23 includes solve.stp: both are
report extensions, included from rptmain.mod L43, inside the reports that
L114 skips.

How TIMES.jl reads the run's value. `run_model` has always compiled a
copy of the run file with its own `$SET SOLVE_NOW NO` before maindrv.mod,
which hides the run's own. The copy (`solve_now_copy`) now includes a
small file first, `tjl_solve_now.inc`, written to the output folder. It
sets the global TJL_RUN_SOLVE_NOW empty, then:
`$IF SET SOLVE_NOW $SETGLOBAL TJL_RUN_SOLVE_NOW '%SOLVE_NOW%'`. An included
file sees what maindrv.mod, included from the same place, sees: the run
file's `$SET`, else a global, and not the run file's `$SETLOCAL` (G62).
`run_solve_now` reads that global after the compile, and `run_model`
solves only when it is not exactly `NO`. It does not use `run_switches`,
so the forms `run_switches` read otherwise than GAMS until change 18 were
right here from the start: a `$SETLOCAL`, a line behind a false `$IF`, a `$SETGLOBAL` in
a DD file. The input dump does not hold the new global.

With NO, `run_model` returns `status = :generated` and `ok = true`
whatever its `solve` keyword says; a stepped run returns `:stepped`, as
with `solve=false`. TIMES.jl generates the model under NO. GAMS does not:
it generates a model only at a SOLVE statement. The model is the one a
solve would get.

Left as it was:
- MIXLP, NONLP and SOLMIP YES stay refused under the run's own SOLVE_NOW
  NO, wider than GAMS, which jumps over the lines that read them
  (`controls_unported`, `src/dd/controls.jl`). Only the docstring changed.
- `scripts/m13_gate.jl --from-dd` compiles the harness's copy of the run
  file, in which the harness has replaced the run's SOLVE_NOW line. It does
  not read the run's own value.
- A run with SOLVE_NOW NO whose STAGES is not exactly YES (SENSIS sets
  `Yes`): GAMS stops at compile time; refused since change 24 (U32).
- Such a run that also has its own `$ONIMPLICITASSIGN` line compiles in GAMS
  and is refused all the same, wider than GAMS ("Change 24 as built").
- Under NO the option file is still looked for and read, and a stop raised
  while the model is generated still ends the run; GAMS under NO does
  neither. A stepped run returns before any model is generated.

The documentation (Part III, Table 11, "Debug Switches") says of SOLVE_NOW
NO: "Only check the input data and compile the source code, but do not
solve the model." The code agrees. The text does not say that the reports
are skipped as well. No D row.

The crafted case is `demo12_solvenow`: demo12.run with `SOLVE_NOW NO` in
place of `SOLVE_NOW YES`.

Check: unit tests (`test/unit/test_m15_solvenow.jl`). They read the run's
value in nineteen forms; run the crafted case (generated, not solved, no
solution folder, the rows and columns of fixture demo12_red, the same row
and column names and the same QA log as demo12 run with `solve=false`);
run demo12 with `SOLVE_NOW No` (solved, to demo12's optimum); and run a
stepped case with NO (no step solved). Against GAMS's reference of plain
demo12 (v4.9.8, as run), which is the same model: the crafted case's input
dump (823 sets and parameters), its model (layer 2, 1e-9) and its QA log
are equal. GAMS's reference of the crafted case itself was made on 31 Dec
2026 (both variants): with NO there is no solve and no matrix, so it holds
the pre-solve dumps only. Layer 1 passes at every checkpoint, with the QA
logs, both variants, from the DD files (run on 31 Dec 2026 on the
integration branch of change 18).

## Change 24 as built (31 Dec 2026)

SOLVE_NOW NO in a stochastic run (m15-q1). TIMES.jl refuses the run where
TIMES v4.9.8 on GAMS 54.6.1 does not compile it with NO and does compile it
with YES. That is two kinds of run, not every stochastic run.

What GAMS does (compile-only runs, GAMS 54.6.1 on Linux, 31 Dec 2026, of
demo12_sensis, demo12_stc and demo12_spines with their SOLVE_NOW line and
their stochastic switch changed; each form with YES and with NO):

| Run | With SOLVE_NOW YES | With SOLVE_NOW NO | TIMES.jl |
| --- | --- | --- | --- |
| SENSIS YES, also with STAGES YES | compiles | 6 errors 141, first at eqobjvar.rpt L104, through rptlite.rpt L149, solve.stc L56, maindrv.mod L113 | refused (case 1) |
| SENSIS YES with STEPPED set and no TIMESTEP (FIXBOH, initmty.mod L445; or the run's own STEPPED, any value but `+`) | compiles | 4 errors 141, first at rptmisc.rpt L31, through rptlite.rpt L156, solve.stc L56, solve.stp L294, maindrv.mod L113 | refused (case 1, its own message) |
| SENSIS YES with TIMESTEP (also STAGES YES with TIMESTEP), no SPINES | error 343 at solve.stp L13 | the same | not this refusal's |
| SENSIS YES with the run's own STEPPED `+` and no TIMESTEP | errors 66, 256, 257 at the SOLVE statements (solve.mod L37) | 4 errors 141 as above | not this refusal's: it fails with YES too |
| SPINES YES with TIMESTEP, also with SENSIS YES, STAGES YES or FIXBOH | compiles | 7 errors 141 (6 with FIXBOH), pextlevs.stc L16-21 and L41, through solve.stp L316, maindrv.mod L113 | refused (case 2) |
| SPINES YES without TIMESTEP, also with SENSIS YES, FIXBOH or STEPPED YES | compiles | compiles | not refused |
| STAGES YES, also with FIXBOH or STEPPED YES | compiles | compiles | not refused |
| any of them with INTEXT_ONLY YES, in any case | compiles | compiles | not refused |
| any of them with RPOINT YES (set so that maindrv.mod sees it) | errors in the reports or in spoint.mod | the same | not this refusal's |
| a run of case 1 or case 2 with MERGE YES | errors from bndmain.mod L20 on | the same | MERGE's own refusal |
| a deterministic run, also with TIMESTEP, FIXBOH or STEPPED YES | compiles | compiles | not refused |

Case 1. maindrv.mod L34 sets %STAGES% to `Yes` under SENSIS; L35 makes it
`YES` under SPINES in any case. solve.stc L54, L85 and L124
(`$IF %STAGES%==YES $GOTO ...`, case-exact) jump over the report code where
%STAGES% is `YES`. Under SENSIS alone they do not, and L56 includes
rptlite.rpt; with NO, solve.mod L22 leaves no SOLVE statement before it, so
the equation marginals and variable levels the reports read are never
assigned. Where STEPPED is set without TIMESTEP, maindrv.mod L111 takes
solve.stp, whose L13 does not stop the run, L16 sets STEPPED NO and
L292-294 include solve.stc: the same L56.

Case 2. Under SPINES solve.stp L10-11 leave STEPPED YES, L293 takes
solve.mod, and L316 (not jumped over at L296) includes pextlevs.stc, which
reads the marginals of the stochastic equations (L16-21) and the level of
%VAR%_RCAP (L41): no SOLVE statement, no values.

`No` and `no` are not NO for solve.mod L22, and a `$SETLOCAL` of the run
file is not seen in maindrv.mod: such runs compile and are not refused. A
load point (LPOINT or SPOINT with its file present) does not change any of
the results above; in a small GAMS program `execute_loadpoint` did not
count as an assignment for error 141.

The code: `solve_now_unported` in `src/dd/controls.jl`, one of the run
options refused where the run reaches maindrv.mod (`controls_unported`).
It reads the run's own SOLVE_NOW (`run_solve_now`, change 10), %STAGES% as
maindrv.mod L33-35 leave it (`stages_at_init_ext`), and SPINES, TIMESTEP,
STEPPED, INTEXT_ONLY, RPOINT and MERGE as maindrv.mod sees them. It runs
before the refusal of the stochastic extension and before `run_model`
returns `:stepped` for a stepped run it does not solve, and depends on
neither. `run_model` stops with an `UnportedError`, as for the other
refused run options. A deterministic stepped run with NO still returns
`:stepped`.

Wider than GAMS in one case: with its own `$ONIMPLICITASSIGN`, which turns
error 141 off, a run of either kind compiles in GAMS with NO (compile-only
runs, 31 Dec 2026: demo12_sensis, the same with FIXBOH, and demo12_spines
with TIMESTEP). The DD reader keeps no record of that line (`G_NOEFFECT`,
`src/dd/compile.jl`), and TIMES.jl refuses the run. No file under
`reference/dd` has the line; the suite models' own run files were not
searched. The harness writes it into its own pre-solve copy of a SENSIS run,
which `run_model` does not read.
`scripts/m13_gate.jl --from-dd` is not affected: the NO in the harness's
copy of a run file is not read as the run's.

Forms that get the message although GAMS fails them with YES too, so that
the failure is not NO's (left as they are; no run GAMS compiles is
refused by them):
- SENSIS or SPINES set only after `$BATINCLUDE initmty.mod` (the
  stochastic extension is then not loaded: the first error, 120, is at
  fillparm.gms L27 through prep_ext.stc L10, for SENSIS and for SPINES
  with TIMESTEP alike). Since M1.5 change 18 the message also holds the stop
  on a control set after the file that reads it.
- FIXBOH with an LPOINT whose gdx file is not there (spoint.mod L49,
  error 343 with YES and NO). The check does not look for the file.
- VAR_UC set by the run's own `$SET` to anything but exactly `YES` (`NO`
  or `yes`), in both kinds of run: the scoped value hides the global YES
  of stages.stc L20, and L21 aborts (error 343, maindrv.mod L65). A
  `$SETGLOBAL VAR_UC NO`, or no VAR_UC line, changes nothing: L20 sets the
  global YES, and GAMS fails with NO only.
- SPINES with an empty TIMESTEP: error 119 at solve.stp L43, which then
  has no number.
- SPINES and TIMESTEP with TIMESED YES (D72; SPINES without TIMESTEP fails
  the same way, and is not refused here): error 140 at eqobjels.mod L49
  (through eqobj.mod L49, eqmain.mod L34, maindrv.mod L79), with a
  base-price file (a small gdx made for the run) and without one. (Without the file, errors 510 and 576
  of readbprice.mod L18 and L48 are only warnings, L48 `$CLEARERROR`; a
  SENSIS run with TIMESED YES compiles with YES and fails with NO.)
- VDA NO, in both kinds of run: error 140 from pp_actef.vda L56 on. The
  message then also holds VDA's own refusal.

In these forms the error 141 and the include chain the message names are
not what stops GAMS first. The last four were seen in compile-only runs of
1 Jan 2027 (GAMS 54.6.1 on Linux, each with YES and with NO).

Check: unit tests (`test/unit/test_m15_solvenow_stc.jl`): rows for
the forms above against what GAMS did with it, the cited source lines, and
`run_model`'s result for each kind. No crafted case with a GAMS reference
is possible, because GAMS does not compile the runs.

## Change 9 as built (30 and 31 Dec 2026)

The run option DAMAGE NO (#223 d1), in `src/model/eqdamage.jl`. The source
tests %DAMAGE% in six places (TIMES v4.9.8), and NO in three of them; L68
is the same assignment as L73 under another condition:

| GAMS line | Test | With NO | TIMES.jl |
| --- | --- | --- | --- |
| eqdamage.mod L73 | `$IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;` | the OBJDAM records of SUM_OBJ go, so EQ_OBJ (eqobj.mod L86) has no VAR_OBJ(R,'OBJDAM',CUR) | `dam_prep!`, once, whatever L28 leaves of DAM_COST; `sum_obj` (`src/model/eqobj.jl`) takes the OBJDAM record for EQ_OBJ from the stored SUM_OBJ |
| eqdamage.mod L68 | `IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0);` (no %DAMAGE% test) | the same with or without NO: when L28 leaves DAM_COST no record (every record EPS), the OBJDAM records of SUM_OBJ go | `dam_prep!`, the same statement as L73 (left out of M1.3 change 56; translated on 31 Dec 2026) |
| eqdamage.mod L75 | `$IF %DAMAGE%==NO $GOTO FINISH` | EQ_DAMAGE (L79-87), EQ_OBJDAM (L93-110), DAM_NUM (L140) and the bounds of VAR_DAM (L141-146) are jumped over | `eq_damage!` and `bnd_dam!` return at once; `dam_prep!` leaves DAM_NUM as declared |
| mod_equa.mod L209-210 | `$IF NOT %DAMAGE%==NO  %EQ%_DAMAGE, %EQ%_OBJDAM` | the two equations are not in the model | `eq_damage!` |
| eqdamage.mod L89, L138 | `$IF %DAMAGE%==NLP` | not reached (behind L75) | NLP stays refused (`damage_unported`, after M1.7) |
| solve.mod L27 | `$IF '%DAMAGE%'==NLP $SETLOCAL NONLP NL` | false | nothing to do |

What NO does not change: eqdamage.mod is included whenever DAM_COST is
DEFINED (eqmain.mod L262). `damage_on` (DAM_COST has records) stands for
that test only until `dam_prep!` has run L28 (third round, below), and a
new test, `damage_no`, reads the switch. The data statements of L11-69 and
FINISH (L158-161) run as without NO: the commodities with damage data keep
their balance as an equality with VAR_COMNET (L34-35), and RTDAM, DAM_SIZE,
DAM_STEP and DAM_TVOC 'N' are set. `SET OBV / OBJDAM /` (L72) is compiled
before L75, so OBV holds OBJDAM. The tests are `$IF`, not `$IFI`: `No` and
`no` are not NO and build the linear form; an unset DAMAGE leaves the text
`%DAMAGE%`.

Not reached with NO in an ordinary run: eqobjcst.tm L56 includes
eqdamage.mod with `E` as its first argument, which L10 sends to LPDAM,
past L73 and L75; that is MACRO's objective (refused). rpt_dam.mod
(rptmain.mod L38) runs with NO as without: the damage costs are reported
from the levels, which is M1.6 change 16.

Left as it was: a stepped run with DAM_COST data is refused whatever DAMAGE
is (`stp_unported`, solve.stp L212), wider than GAMS with NO (U18).
`damage_unported` upper-cases %DAMAGE% before it tests NLP, while
eqdamage.mod L89 and L138 and solve.mod L27 are `$IF` (case-exact): with
DAM_COST records, `nlp` is refused where GAMS builds the linear form.

The crafted case is `demo12_damno`: demo12_dam's run file with
`$SET DAMAGE NO`, with `demo12_dam/dam.dd`.

Third round (31 Dec 2026), after the second reading. L73 was translated
twice under two conditions: in `dam_prep!` when DAM_COST had records
before L28, and in `sum_obj` only while DAM_COST still had records when
the model was generated. With a DAM_COST of EPS records only, which L28
removes, and DAMAGE NO, EQ_OBJ kept two VAR_OBJ(R,'OBJDAM',CUR) columns.
L73 has no condition but the file being included (eqmain.mod L262), and
L68 makes the same assignment when no DAM_COST record is left. Both are
now one statement in `dam_prep!`, which writes the stored SUM_OBJ (the
symbol layer 1 compares); `sum_obj` no longer reads the switch and takes
the OBJDAM record from the stored SUM_OBJ, as EQ_OBJ reads SUM_OBJ as it
stands (eqobj.mod L86). After L28, `damage_on` (DAM_COST has records) no
longer says whether the file was included, so nothing after `dam_prep!`
may use it for that. L28 is an assignment over R, T, C and CUR, and `dam_prep!` now
removes only the EPS records inside those sets, so that L68 counts what
GAMS counts (an EPS record at a year that is not a milestone stays).
L29 (STAGES YES: an EPS record where S_DAM_COST has
one at stage '1') is not translated (change 74); L68 counts such a record
as it would stand. Two crafted cases: `demo12_dameps` (dam.dd with every
DAM_COST value EPS) and `demo12_damepsno` (the same with
`$SET DAMAGE NO`). TIMES.jl generates the same model for both
(unit test, from their DD files): plain demo12's rows and columns and
the EQE_COMPRD rows and VAR_COMPRD columns of REG2's TOTCO2, which
ppmain.mod L1039 gives a commodity with a DAM_ELAST 'N' record whatever
DAM_COST holds. GAMS's references of both cases (made on Linux, 31 Dec
2026) show the same: 8 VAR_OBJ columns, none of OBJDAM; no VAR_DAM,
EQ_DAMAGE or EQ_OBJDAM; the six EQE_COMPRD rows and VAR_COMPRD columns;
DAM_COST with 2 EPS records in the input, 12 after the interpolation and
none before the solve; SUM_OBJ with 4 records. Small GAMS 54.6.1 programs
(G112) confirm that CARD counts EPS records and that L28's form removes
them only inside its index sets.

Left open by the third reading: a DAM_COST that is DEFINED with no record at
all, closed by M1.5 change 23 (below; U39). Still open: the stand-in for L29
in L68's count tests the stage '1' and the SOW only, not R, T, C and CUR
(change 74 replaces it); and `sum_obj` on a state with no stored SUM_OBJ,
which no run reaches, keeps OBJDAM whatever %DAMAGE% is.

Check: unit tests (`test/unit/test_m15_damage_no.jl`), which compare
TIMES.jl with NO against TIMES.jl without it on demo12_dam's pre-solve
fixture: the model is the one without NO less the rows of EQ_DAMAGE and
EQ_OBJDAM and the columns of VAR_DAM, every other row but EQ_OBJ the same;
and the chain from demo12_dam's input dump with DAMAGE NO differs from
demo12_dam's own dumps in DAM_NUM and SUM_OBJ('OBJDAM','OBJDAM') alone,
both variants. Against GAMS, on demo12_damno (reference made on the workstation under Linux,
30 Dec 2026): layers 1 to 3 PASS, REDUCE off and as run, from the input
dump and from the DD files (`scripts/m13_gate.jl --solve`).

The switch is the one in the table of the run's controls (change 18), with
a matched pair of either kind of quote taken off (`'NO"` is not NO). That
describes TIMES.jl only: GAMS 54.6.1 stops with a compile error on
`'NO"`, `"NO` and `''NO''` (G112). Since change 18 the forms that differed
from GAMS no longer do: `$SET DAMAGE NO'` is not NO in either, and a run
file's own `$SETLOCAL DAMAGE NO`, which GAMS's included files do not see
(G62), is not in the table (demo12_damloc; U17). `$SET DAMAGE "'NO'"`, NO in
GAMS, stops `run_model` with a message: a value that keeps quotes of its own.

Found on the way, a harness fault: from the input dump `scripts/m13_gate.jl`
built its model without `reduce`, so under `--solve` an as_run variant was
generated unreduced and failed layers 2 and 3 (seen on `main` 594f6e1 with
demo12_dam). Fixed in its own commit; the chain and `--from-dd` were not
affected.

## Change 23 as built (31 Dec 2026)

The state: DAM_COST is DEFINED and has no record at all. Change 9 left it
open (U39): TIMES.jl did not run `dam_prep!` there and kept two
VAR_OBJ(R,'OBJDAM',CUR) columns in EQ_OBJ.

What GAMS's references show for the OBJDAM rows and columns, by state of
DAM_COST (v4.9.8 references of the crafted cases; as run, and the same
pattern with the reduction off):

| DAM_COST | Case | OBJDAM in OBV | OBJDAM in SUM_OBJ before the solve | VAR_OBJ columns (of OBJDAM) | VAR_DAM, EQ_DAMAGE, EQ_OBJDAM |
| --- | --- | --- | --- | --- | --- |
| not DEFINED | demo12 | no | no (4 records) | 8 (0) | none |
| records | demo12_dam | yes | yes (5 records) | 10 (2) | 90 columns, 12 rows, 2 rows |
| records, DAMAGE NO | demo12_damno | yes | no (4 records) | 8 (0) | none |
| EPS records only | demo12_dameps, demo12_damepsno | yes | no (4 records) | 8 (0) | none |
| DEFINED, no record | demo12_damempty | yes | no (4 records) | 8 (0) | none |

The last state is reachable from a run file: a data statement that
holds no record (`DAM_COST ' '/` and, on the next line, `/`, after the
declaration) makes DAM_COST DEFINED (G125), so eqmain.mod L262 includes
eqdamage.mod. The crafted case demo12_damempty is demo12_dameps with
such a statement in place of the two EPS records. Its GAMS reference
(GAMS 54.6.1, made on Linux, 31 Dec 2026, both variants) shows it: OBV
holds OBJDAM at the input and before the solve; there is no DAM_COST
symbol at any checkpoint; SUM_OBJ has 4 records, DAM_TQTY 12 and JSUBJ
5,050; the matrix has 3,239 rows and 4,491 columns as run and 8,701 and
9,675 with the reduction off, with 8 VAR_OBJ columns, none of OBJDAM,
and no VAR_DAM, EQ_DAMAGE or EQ_OBJDAM. Every symbol at every checkpoint
equals demo12_dameps's, but for DAM_COST itself.

The GAMS lines. `$IF DEFINED DAM_COST $BATINCLUDE eqdamage.%1`
(eqmain.mod L262, with %1 = mod) includes the file. `SET OBV / OBJDAM /` (eqdamage.mod
L72) adds the label at compile time; no other file adds OBJDAM to OBV
(mod_vars.mod L12 declares the set, powerflo.vda L374 adds OBJBAL).
`SUM_OBJ(OBV,ITEM) = DIAG(OBV,ITEM)` (eqobj.mod L26) gives SUM_OBJ its
OBJDAM record. `IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0)`
(eqdamage.mod L68) removes it, and L73 does so with %DAMAGE% NO. The
other data statements of the file (L20-65) run as well, on an empty RXX.
VAR_OBJ(R,'OBJDAM',CUR) appears in EQ_OBJ through SUM_OBJ (eqobj.mod
L86 reads the record L26 gives) and in EQ_OBJDAM (eqdamage.mod L110, declared at eqdeclr.mod L27,
in the model at mod_equa.mod L209-210); nothing bounds it.

The code, in `src/model/eqdamage.jl` only. `dam_included(tm)` is new:
OBJDAM is in OBV. That is what the include leaves in every state, in
GAMS's dumps from the input on and in TIMES.jl's state from DD files.
`dam_prep!` is entered when `damage_on` holds, as before, or when
`dam_included` holds outside STAGES YES. The function then runs whole, as
it already did for EPS records after L28. `damage_on`, `damage_unported`,
`eq_damage!` and `bnd_dam!` are unchanged, and so is every refusal. Under
STAGES YES the entry stays `damage_on` alone: prep_ext.stc L39 makes
DAM_COST DEFINED from S_DAM_COST, and eqdamage.mod L29, which is not
translated, could then give it records (U11; M1.3 change 74).

Before the change, TIMES.jl from the DD files of demo12_damempty: 3,239
rows and 4,493 columns, two of them VAR_OBJ(REG1,OBJDAM,MEuro05) and
VAR_OBJ(REG2,OBJDAM,MEuro05), and DAM_TQTY and JSUBJ empty. After it:
demo12_dameps's 3,239 rows and 4,491 columns, and its damage data. So
the difference was at layer 1 too (DAM_TQTY, JSUBJ, DAM_STEP, SUM_OBJ),
not only two columns.

Not changed and not confirmed. Only the data-statement route is tested.
The two other routes to a DAM_COST that is DEFINED with no record,
readbprice.mod L43 (U9) and prep_ext.stc L39 (U11), rest on OBV holding
OBJDAM in their state, which no case shows. preppm.mod L105 and curex.gms
L67 test `DEFINED DAM_COST` too and were read as doing nothing without a
record. For preppm.mod L105 the reference of demo12_damempty agrees:
against plain demo12 it differs, from the input to the pre-solve dump,
only in the damage symbols, OBV and what ppmain.mod L1039 writes.
curex.gms L67 stays unchecked: demo12 has no currency conversion.
rptmain.mod L38 (rpt_dam) is the reports'.

%DAMAGE% NLP with no DAM_COST record, by reading and not run with GAMS.
solve.mod L27 (`$IF '%DAMAGE%'==NLP $SETLOCAL NONLP NL`) tests the switch
alone, not DAM_COST, so the method of L32 is NLP and GAMS solves USING
NLP (with MI in front under ETL or SOLMIP). The model itself has no
nonlinear term: EQ_DAMAGE has no instance (eqdamage.mod L79 asks for a
DAM_COST record), the NLPDAM form of EQ_OBJDAM (L116-135) sums over
DAM_COST records on its left and has SUM_OBJ('OBJDAM',OBV), emptied by
L68, on its right, so no row is generated (G22), and BDNLP (L149-156)
assigns over TRACKC and RTDAM, which are empty, but for L153, which sets
the upper bound of VAR_DAM to INF over its whole domain (no bound, and
no VAR_DAM is in the model). So GAMS hands a linear
model to its NLP solver. TIMES.jl accepts such a run and solves it as an
LP: `damage_unported` refuses NLP only when DAM_COST has records, and
no other test of DAMAGE NLP is in `src/` (read, not run; the DD reader's
check of the solve type, `src/dd/controls.jl`, refuses a NONLP the run
file sets itself and says in a comment that DAMAGE NLP is refused on its
own, which holds only with DAM_COST records). The
same holds, and is older than this change, when DAM_COST is not DEFINED
at all and the run file sets DAMAGE NLP: eqdamage.mod is not included and
solve.mod L27 still makes the solve USING NLP. No refusal is changed
here; whether these runs are to be refused is a question for the managing
session (the rows and columns are the linear run's by reading; the
solver GAMS calls is not).

Check: unit tests (`test/unit/test_m15_damage_no.jl`): demo12_dam's
pre-solve state with DAM_COST emptied gives the data and the model of the
same state with EPS records, without OBJDAM, with and without NO; under
STAGES YES and in a state without OBJDAM in OBV nothing is written; from
DD files, demo12_damempty's rows, columns, column order and damage data
equal demo12_dameps's. Against its GAMS reference, layers 1 to 3 passed
on demo12_damempty at d8eb838, both variants, from the input dump and from
the DD files.

## Change 21 as built (31 Dec 2026)

%OBLONG% under OBJ MOD when the run file sets OBLONG itself. The lines
(initmty.mod L426-432, TIMES v4.9.8):

    $SETGLOBAL CTST
    $IFI %OBJ%==MOD $SETGLOBAL OBLONG YES
    $IFI %OBJ%==ALT $SETGLOBAL CTST **EPS
    $IFI %OBLONG%==YES $SETGLOBAL CTST **0
    $IFI %OBJ%==LIN $SETGLOBAL CTST **EPS
    $IFI '%OBLONG%%OBJ%'==YESALT $SETGLOBAL VARCOST LIN
    $IFI '%OBLONG%%OBJ%'==YESALT ALTOBJ = -2;

L427 sets the global OBLONG. A run file's own `$SET OBLONG NO` is a
scoped value: a `$SETGLOBAL` does not replace it and it is read before the
global (G62). So with `$SET OBJ MOD` and `$SET OBLONG NO`, %OBLONG% is NO
at L429 and in every file read later, and %CTST% stays empty (G111).
TIMES.jl took OBJ MOD as OBLONG YES whatever the run file said, in six
places.

One function now holds the rule, `oblong_yes` (`src/coef/coef_cpt.jl`):
the run file's own OBLONG if it has one (YES in any case, as `$IFI`),
else YES under OBJ MOD. It serves:

| Julia | GAMS lines it stands for |
| --- | --- |
| `ctst` (`src/coef/coef_cpt.jl`) | initmty.mod L426-430 |
| `varcost` (`src/coef/coef_obj.jl`) | initmty.mod L431 |
| `objective_switches` (`src/model/eqobj.jl`) | initmty.mod L426-431; eqobj.mod L59 |
| `linacc` (`src/coef/coef_alt.jl`) | coef_alt.lin L41, L43 |
| `coef_alt!` (`src/coef/coef_alt.jl`) | coef_alt.lin L80 |
| `ppmain_years!` (`src/prep/ppmain.jl`) | ppmain.mod L159 |

`oblong_yes` and `ctst` also have a method on a switch table, for code
that has the run's switches and no model (the report code's own copy of
L426-430 follows the same rule and can call it).

Left as they were, because they cannot differ: the `%ILED%` test of
`coef_alt!` (coef_alt.lin L44, `'%OBLONG%%LINFLO%'==YES1`) and
`coef_alt_stp!` (L148) read the run's own OBLONG alone. Both act only
under LINFLO: L44 by its own test, L148 behind the guard of L136
(`$IF NOT %LINFLO%==1 $GOTO DONE`; in `coef_alt!`, `lf && coef_alt_stp!(tm)`).
LINFLO means %CTST% `**EPS`, so OBJ ALT or LIN, where L427 does not set
OBLONG. The docstring of `oblong_yes` says the same.

Every GAMS test of %OBLONG% is an `$IFI`: initmty.mod L429, L431, L432;
ppmain.mod L159; eqobj.mod L59; coef_alt.lin L43, L44, L80, L148. L427 is
the only line that sets it.

`ppmain_years!` (`src/prep/ppmain.jl`) calls it too, for the check of
ppmain.mod L159 ("Inconsistent periods - cannot use OBLONG."): with OBJ
MOD and `$SET OBLONG NO` GAMS makes no check, and now neither does
TIMES.jl. By reading: under OBJ MOD the check can stop a run only when ALTOBJ is 0
(VALIDATE, initmty.mod L425): with ALTOBJ 1, L150-155 rebuild the periods
and they are contiguous. The unit test uses a state with ALTOBJ 0 and a
one-year gap; no GAMS run is behind it.

What OBJ MOD without OBLONG means in GAMS, by reading: as with OBLONG,
ppmain.mod L145 sets M(T) to 0, so ALTOBJ stays 1 (L146) and L150-155 set
B, E, D and M from the milestone years. What differs comes from the empty
%CTST%: coefmain.mod L26 includes coef_alt.lin with `VAR`, which ends at
L59, and eqobjinv.mod L239 and eqobjfix.mod L164 do not include it.

The forms of OBJ and OBLONG that `run_switches` read otherwise than GAMS
when this change was made are settled by change 18 (U38). `$SETLOCAL OBLONG`
is not seen, double quotes are taken off, `$SET OBLONG` with nothing after
the name is set and empty, and `$SETGLOBAL OBLONG NO` before initmty.mod
under OBJ MOD is replaced by L427 (YES; demo12_oblglob). An OBJ or OBLONG
line of the run after `$BATINCLUDE initmty.mod` that changes the value stops
`run_model`. `run_switches` alone refuses nothing and gives the later value.

The crafted case is `demo12_oblno`: demo12.run with `$SET OBLONG NO` after
`$SET OBJ MOD`.

Check: unit tests (`test/unit/test_m15_oblong.jl`): the switch logic for
OBJ MOD, ALT, LIN and none with OBLONG YES, NO and unset, on a model and
on a switch table; the crafted case from its DD files to the generated
model; the forms of the value through `run_switches` (single quotes,
case, a `$SET OBLONG ` with no value); the check of ppmain.mod L159.

Against GAMS (31 Dec 2026, Linux): the reference of demo12_oblno is made,
both variants. The gate from the DD files passed layers 1 to 3 on both
(the model against GAMS's matrix; the HiGHS objective against GAMS/CPLEX's).
From the input dump reduce_off passes; as_run fails there for the gate
script's known fault (the as-run build without the reduction, fixed with
M1.5 change 9). The rule of `oblong_yes` was also run on GAMS 54.6.1 with
27 small run files and a copy of initmty.mod L426-431: it holds in every
combination (G111).

## Change 18 as built (31 Dec 2026; merged 1 Jan 2027)

The run switches read as GAMS compiles them, the split of change 8. Until
this change `run_switches` was a pattern over the run file's lines. The code
is in `src/dd/controls.jl`, `src/dd/compile.jl` and `src/run.jl`.

- **The table.** The DD reader keeps the run's controls where the run
  reaches `$BATINCLUDE maindrv.mod` (`ControlSnap`, `maindrv_switches`): each
  name the run set, with the value the files included from there see (G62,
  G93), and six globals the source sets itself (`SOURCE_GLOBALS`: VDA,
  OBLONG, VARCOST, VAR_UC, DSC, DATAGDX; eleven since change 26). TIMESED is the run file's own
  `$SET`, else 0 (setglobs.gms L339, G94).
- **Who reads it.** `run_model` gives the table to `TimesModel`.
  `run_switches(runfile)` makes the same table by compiling the run file with
  the DD reader up to that line, for a state built from a GAMS dump; without
  the DD files it compiles the run file alone (U28). It refuses nothing.
- **The lines of maindrv.mod.** The translated steps still apply L25-26,
  L33-36 and L71 themselves, on the table as it is at the include.
  `maindrv_controls` applies L25-26 and L33-36 to a table, and
  `report_controls` gives the report code the seven controls of rptmain.mod
  L14-22 and solsetv.v3 (plan-q42).
- **The reader.** `$DROP`, `$DROPGLOBAL` and `$DROPLOCAL` are translated
  (G120: `$DROP` takes only the scoped value of the file that holds the
  line). The comparison of `$IF a==b` is one function, `gcompare`, used by
  the reader, `maindrv_controls` and the checks (G119).
- **Whose file it is.** The run file given to the reader is the run's own
  whatever its name, and so is any other file beside maindrv.mod whose name
  is not one of the 257 of the TIMES source (`TIMES_SOURCE_FILES`).
- **A refusal removed**: the one on pp_qack.mod L212-213 (#223 d1). GAMS and
  TIMES.jl now read the same VDA, XTQA and DEBUG.

New and wider stops, accepted by James, 1 Jan 2027 (plan-q50). Each has a
message that names the GAMS lines. Stops 1 to 7 are made where the run
reaches `$BATINCLUDE maindrv.mod`, stops 8 and 9 where the line is read:

1. OBLONG as the translated code reads it (`oblong_yes`) is not the value
   GAMS has there (initmty.mod L427).
2. `%CTST%`, which GAMS fixes inside initmty.mod (L426-430), is not what OBJ
   and OBLONG of the table give (`ctst`).
3. RETIRE is other than YES under PGPRIM ACT (initmty.mod L454).
4. GAMS loads the DSC extension and TIMES.jl does not, or the other way
   round (initmty.mod L453, L467; G95).
5. The run file's own `$SET DSC YES` on a model without PRC_DSCNCAP
   (init_ext.dsc L15-23; G95).
6. A value that keeps quotes of its own, for a name the source tests in a
   `$IF` (G119). PGPRIM is the exception.
7. A control that initsys.mod or initmty.mod reads (`INIT_READ`: the years,
   `%CTST%`, STEPPED and VAR_UC, the extensions loaded) has another value at
   maindrv.mod than that file read (G119). This holds for a line in the run
   file or in any file it includes, also a file that itself includes
   maindrv.mod, and for a `$SET` followed by a `$SETGLOBAL` in a DD file
   (both added in the third round). In GAMS 54.6.1, compile only, a DD file
   with `$SET PGPRIM NRG` and the include of maindrv.mod has PGPRIM `NRG`
   with RETIRE `YES`; with `$SET ETL YES`, ETL `YES` and `%EXTEND%` `VDA`. In
   these two forms a late TIMESTEP stops here too; before, the reader
   stopped later, at the `$ABORT` of solve.stp L14.
8. The run's `$DROPGLOBAL` of a global the source set (G120).
9. A global set or dropped by a file that TIMES.jl cannot tell to be the
   run's or TIMES's (plan-q48: stop rather than guess): a file beside
   maindrv.mod, under a name that is not one of the source's, that a file of
   TIMES's own includes, directly or through other such files. No file of
   the pinned source or of the reference harness is such a file.

Because a file beside maindrv.mod can now be the run's own, every stop on
what the run sets sees it: 7, 8, 6, the names the source sets itself
(#223 d3) and, by the code, POWERFLO and IREAUXBAL set by the run. GAMS gives
such a file the same values with a maindrv.mod in the folder and without.
The stop on SOLMIP (change 8) has a second message, for a value that is YES
but for a blank or quotes of its own; it stops the same runs as before. Some
of the stops are wider than GAMS needs: the cases are in the status line of
31 Dec 2026 in `docs/translation-guide.md`.

No run file of the suite newly stops. In the third round the 113 run files
of the open models (the crafted cases, TIMES_Demo, OTCGEN, OTNYC, OTUS9r,
TIMES-NZ) were compiled to the maindrv.mod line alone and with their DD
files, and 937 run files alone: the outcome is the same as before the round.

Still open:
- **A difference from GAMS that is not stopped**, for James to decide: a file
  of the run sets a control with `$SET`, includes initmty.mod itself and then
  ends. What initmty.mod fixed from the control stays, and the control is not
  set at maindrv.mod. Stop the form, or log it as a known difference (the
  same status line has the GAMS runs).
  Since change 26 the form is refused for STAGES, SENSIS, SPINES, TIMESTEP
  and FIXBOH; it stays open for ECB and PGPRIM.
- A value with a blank that nothing stops (`$SET DSC "YES "`, `$SET DAMAGE
  "NO "`; the same status line).
- VARCOST set by the run file's own `$SET` is not followed
  through every read (VAR_UC is, since change 25) (`scripts/m15_controls.toml`, BOTIME).

Check: unit tests (`test/unit/test_m15_switches.jl`,
`test_m15_controls.jl`, `test_m15_damage_no.jl`). The table equals GAMS 54.6.1's
values at the maindrv.mod line on 62 run files (compile only, 31 Dec 2026), and
the forms of the third round were run in 14 more. Four crafted cases carry the
forms to a solve: demo12_edglob (`$SETGLOBAL TIMESED YES`), demo12_oblglob
(`$SETGLOBAL OBLONG NO`), demo12_qavda (no VDA line) and demo12_damloc
(`$SETLOCAL DAMAGE NO`). Their GAMS references were made on 31 Dec 2026. The
gate from the DD files, run that day on the integration branch (667f69a), passes
layers 1 to 3 and the QA log on all four, both variants. It was not run on them
from the input dump, nor again after the merge with the work of 1 Jan 2027.

## Change 25 as built (1 Jan 2027)

User constraints with %VAR_UC% not YES, in `src/model/equserco.jl`.

- The value (`var_uc_value`, G132). The table of the run's controls
  (`maindrv_switches`, change 18) holds VAR_UC as GAMS has it where the run
  reaches maindrv.mod, so initmty.mod L447 (a stepped run) and L448 (licence
  level 2) have acted in it, each in its place among the run's own lines: a
  `$SETGLOBAL VAR_UC NO` before `$BATINCLUDE initmty.mod` is YES there, one
  after it is NO. Only eqmain.mod L197 is left to apply: with UC_TIME or
  UC_UCN data a global, or no value, becomes YES, and a `$SET` of the run
  file stays. `var_uc` compares the result in capitals, `var_uc_anycase`
  without regard to case, for pp_qack.mod L53 alone.
- The licence level (K3): `maindrv_switches` puts the `licence_level` of
  `run_model` and `run_switches`, which is also the `--licence-level` of
  `scripts/run_dd.jl`, in the switch table under `SYSTEM.LICENSELEVEL` when it
  is not 0, so it goes along with the switches from state to state. The gate
  and the probes give none: level 0. The value of VAR_UC in a table made from
  a run file has L448 in it already; the key is read for a table made by hand.
  The other test of the level in the source, initsys.mod L18 (the word
  `Runtime` in the title, with RUNTIMES set), is followed since change 17
  (`qa_title`).
- The maps (`uc_setup`, eqmain.mod L206-226): with VAR_UC not YES they carry
  the bound type as one more index.
- The rows (`eq_uc!`): one pass per include of equcwrap.mod that acts
  (`uc_includes`, eqmain.mod L229-232), so EQE_ for FX, EQG_ for LO and EQL_
  for UP, each with its right-hand side as a constant (`uc_rhs!`,
  equserco.mod L114) and the UC_TIME term of the slack form. An N gives no
  row. An infinite right-hand side is GAMS's free row, no row or stop
  (`uc_row!`, G133): with no variable in the row, -INF is never a stop;
  an infinite UC_TIME of the opposite sign gives 0 (`uc_time_const!`).
- No longer refused: `uc_unported` and `eqmain_prep_unported` are gone.
- The table says what its VAR_UC is, under `VAR_UC_SCOPE`: SET (a `$SET` of the
  run file), SETGLOBAL (a global, the run's or the source's), or UNSET (no
  value, in a run with TIMESTEP or at licence level 2: a TIMESTEP or a
  `$DROPGLOBAL VAR_UC` after initmty.mod). A table made by hand without it, for
  a state that starts from a GAMS dump, has no place for its lines: no VAR_UC is
  read as YES in a stepped run, at level 2 or with the data, and another value
  than YES is an error in such a run.
- A stepped run whose value is not YES stops, whatever set it (solve.stp L14),
  and so does a stochastic run with a scoped value other than YES (stages.stc
  L21, `var_uc_stages!`). In `run_model` the DD reader meets both lines first
  and stops there; `var_uc_value` and `var_uc_stages!` stop a state built from a
  table.
- The records of UC_TIME and UC_UCN are counted before the interpolation
  (`note_uc_card!`, called by `preppm!`), as `$IFE CARD` counts them when
  GAMS compiles. The note is kept with the switches, so the gate's chain from
  the input dump carries it from checkpoint to checkpoint. A chain that starts
  from a GAMS dump made after the interpolation has no note and reads the
  state. The two differ where the data had records and none is left: a UC_UCN
  with nothing but positive interpolation options at year 0 (not 2, 12, ...),
  which fillparm.gms L54 resets, and a UC_TIME with milestone years alone,
  all of constraints that are not in UC_ON (one with no right-hand side
  and no UC_DYNBND record, for example), which coef_ext.vda L57 zeroes (U50).

Every read of %VAR_UC% in the source (v4.9.8):

| File | What it does | TIMES.jl |
| --- | --- | --- |
| initmty.mod L445-448 | sets YES in a stepped run, and at licence level 2 | compiled by the DD reader (`maindrv_switches`); `var_uc_value` for a table made by hand; the level as `run_model` is given it (K3) |
| eqmain.mod L197, L206 | sets YES with UC_TIME or UC_UCN data; the shape of the maps | translated |
| equcwrap.mod L13, equserco.mod L112-114 | the rows | translated |
| eqdeclr.mod L155, mod_equa.mod L167 | declares and lists the EQG_ and EQL_ rows | nothing to translate |
| bndmain.mod L69, dynslite.vda L126 | the bounds of the slack variables; UC_RHSMAP of the slices turned off | translated before; skipped when not YES |
| pp_qack.mod L53 | UC_GMAP_U, any case | translated |
| solve.stp L14 | abort in a stepped run | translated |
| stages.stc L20-21 | sets YES, and aborts with a scoped value | translated |
| spoint.mod L29 | restart points | M1.5, restart points |
| rptmisc.rpt L166 | skips the levels and marginals of the slack variables and UCMAX (PAR_UCSL, PAR_UCSM, PAR_UCMAX; L167-190) when not YES | M1.6, change 13 |
| rptmain.rpt L253, rptlite.rpt L161 | the marginals of the typed rows (par_uc.rpt) when not YES | M1.6, change 20 |
| rptmain.tm L73, rpt_ext.mlf L91 | the same in MACRO runs | after M1.7 |

Checks: the three crafted cases, both variants, against their references
(GAMS 54.6.1, TIMES v4.9.8), from the DD files and with a solve: layers 1 to
3, 24 PASS lines per case and no FAIL. Layers 1 and 2 at 1e-9 (every symbol, row, column, coefficient, right-hand
side and bound). Within each row family
the order is GAMS's; the families follow the order of equcwrap.mod, as in the
slack form, and not GAMS's, which is that of the MODEL list (mod_equa.mod
L155-191: UC, UCR, UCT, UCRS, UCTS, UCRT, UCRTS, UCSU, UCRSU, UCSUS, UCRSUS). The 67 order fingerprints are
unchanged.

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
| SPINES | `"YES "`, `"yes "`, `" YES"` | not compiled, error 140, first at equcrtp.vda L75 | refused, the same |
| CLI | YES, yes | compiled with the climate extension | the DD reader stops, initmty.cli L120 |
| CLI | `"YES "`, `" YES"` | not compiled, errors 120, 140, 170 | refused, init_ext.vda L129 |
| CLI | `"yes "`, also with `$SETGLOBAL` | the plain model | the plain model |
| CLI with TIMESTEP 20 | `"yes "` | not compiled, error 140, first at clearsol.stp L26, which solve.stp L60 includes | refused when the run is solved, solve.stp L149; with `solve=false` it returns `:stepped`, as a stepped run does whatever `stp_unported` refuses |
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

## Change 12 as built (1 Jan 2027)

The run option VINTOPT 1: fillvint.gms L22-35, called for VDA_FLOP and ACT_EFF
(prep_ext.vda L42-43) and then for FLO_FUNC, FLO_SUM, NCAP_CDME, NCAP_CHPR and
FLO_SHAR (preppm.mod L246-250), v4.9.8. `fillvint!`, `src/prep/fillvint.jl`.

- **What it does.** The value of a vintaged process at period T becomes the
  average of the values at T and at V, the model year LEAD(T) before T. The
  weight on T is PASTSUM(R,T,P): where, between V (0) and T (1), the middle of
  the years after V lies or, when later, the start of the period plus the
  lead time, or plus half of what the period has beyond the technical life.
- **PASTSUM is made once** (L24), by the call for VDA_FLOP, so from NCAP_ILED
  and NCAP_TLIFE before prep_ext.vda L66-67 and L82 change them and before
  TIMES gives NCAP_TLIFE its default. It is in the state at the prep
  checkpoint, and preppm.mod L251 clears it. `preppm_symbols` therefore leaves
  PASTSUM out under VINTOPT 1.
- **No rolling update.** The averages go to a cache inside the loop and into
  the attribute after it, so the value at V is the one from before the call.
- **Left out:** the processes of PRC_SIMV (L29), which still have a PASTSUM;
  a period whose LEAD(T)-th year before is no model year; the NCAP_CHPR
  records of type N, which the call's BD does not hold.
- **As GAMS has it, worth knowing.** A value at T with none at V is averaged
  with 0 (D77 in docs/discrepancies.md). FLO_SHAR is not interpolated by default, so a share given for 2010
  and 2020 alone is made smaller in both (in demo12_vintopt1, 0.3 becomes
  0.24 in 2020). And a value at a period that is not in RTP has the weight 0,
  so it takes the value at V, if there is one.
- **The option's text.** All three lines are `$IF`, without quotes: `1`, blanks
  around it apart. A value with quotes of its own is stopped (change 18). VINTOPT
  2 (L15) is as it was.
- **With the periods of OBJ MOD** the start of a period from the second on is
  never before the middle of its LEAD years. That middle then decides PASTSUM
  only for a negative NCAP_ILED, which the crafted case has. The first period
  is different: ppmain.mod L154 can keep the user's B, and L162 then gives
  LEAD = M-B+1, so B is before the middle whenever LEAD is above 1 (B 2000
  and M 2005: LEAD 6, middle 2002.5). In demo12 the first period, 2005, has
  LEAD 1.

Proof: `test/unit/test_m15_vintopt.jl`, by hand from the statements; each
statement changed in turn makes it fail. The crafted case demo12_vintopt1 runs
from its DD files to the optimum, which invests in the three new plants. Against
its GAMS reference (v4.9.8, made on Linux, 1 Jan 2027) layers 1 to 3 pass in
both variants, from the dump and from the DD files.

## Change 13 as built (1 Jan 2027)

The run option WAVER YES: fillwave.gms L8-21, called for PRC_RESID and COM_PROJ
(coef_ext.vda L12-17), with prep_ext.vda L63 and init_ext.vda L60 before it,
v4.9.8. `fillwave!`, `src/coef/fillwave.jl`; L63 is in `prc_resid_vda!`.

- **What it does.** Residual capacity and demand at a period are no longer the
  value of the milestone year. They become the average over the years of the
  period, on straight lines between the years of data, weighted by the discount
  factors OBJ_DISC/COEF_PVT. Where `%CTST%` is empty (OBJ STD without OBLONG)
  the weight is 1/D(T).
- **The first period is not averaged:** L11 gives its milestone year the weight
  1 and its other years none.
- **After the last value.** A demand whose last value is at the largest M(T)
  goes on with it to the end of the period (`%3` is 1). Residual capacity does
  not (`%3` is 0), and a series that ends earlier counts 0 in the years after.
- **The end of residual capacity (L63).** PRC_YMAX becomes the last year, one
  more when capacity is left then, and a run-down gets an EPS record at its end.
  fillwave.gms interpolates to that record only when the year is in DM_YEAR: in
  demo12_waver an end in 2051 is not, and the capacity stops after 2050.
- **Past investments (init_ext.vda L60).** INT_DEFAULT('PASTI') makes
  ppmain.mod L200-207 move one on a model year that is not the first year of its
  period to the year before. The three places now test the option the same way
  (`waver_yes`): until this change, `init_ext_vda!` did not see a value with a
  blank, such as `YES `, which GAMS takes as YES (G119).
- **OBJ ALT and LIN, worth knowing.** Where `%CTST%` is `**EPS` (OBJ LIN, or ALT
  without OBLONG), coef_alt.lin L47 makes COEF_PVT again from the pulse years,
  but L8 still divides the discount factors of PERIODYR by it. So the weights of
  a period do not add up to 1, and a series that is constant in the data
  changes (D80 in docs/discrepancies.md). In TIMES.jl, demo12 with OBJ ALT has weights that add up to 1.07 in
  2020 and 0.87 in 2050, and demo12 with WAVER YES is infeasible under OBJ ALT
  and LIN (under ALT the two rows in the way were traced: the existing nuclear
  capacity of 2020, 7 % larger, is above the limit of AU_NUC_MaxCAP in both
  regions). No GAMS solve of this case has been made.
- **A region without a currency in G_RCUR** keeps only its first period. With
  several currencies the last one gives the weights.
- **The order.** fillwave.gms runs at the start of coef_ext.vda, after
  coef_cpt.mod and before NCAP_PASTI and COEF_CPT are made from PRC_RESID
  (L21-27). Its set REG_PRC or REG_COM, DONE, FIL2 and MY_ARRAY are in the state
  at the coef checkpoint, so layer 1 compares them.
- **What stays until pre-solve.** eqobjinv.mod L118-119 and eqobjfix.mod L66-67
  assign FIL2 and MY_ARRAY over V (MODLYEAR) only, so the years fillwave.gms
  filled outside it are still there at the pre-solve checkpoint. `eqobjinv_prep!`
  and `eqobjfix_prep!` made both tables new; the first gate run found it, and
  they now assign over V too. The model itself was the same.

Proof: `test/unit/test_m15_waver.jl`, by hand from the statements; 56 changes of
single statements, one at a time, each make it fail. The statements of
fillwave.gms, coef_ext.vda L12-17 and prep_ext.vda L48-69, run by GAMS 54.6.1 on
400 made-up states, give the same 117,449 records at 1e-12 as TIMES.jl; that
program is not in the repository. Against the GAMS reference of the crafted case
demo12_waver (v4.9.8, made on Linux, 1 Jan 2027) layers 1 to 3 pass in both
variants, from the dump and from the DD files. It reaches the weights
OBJ_DISC/COEF_PVT only, under OBJ MOD; no GAMS reference has 1/D(T) (OBJ STD
without OBLONG) or the weights of OBJ ALT and LIN.

## Change 17 as built (1 Jan 2027)

Crafted cases for the run options the code reads but no GAMS reference had set
(m15-g5 and the list of 14 Dec 2026). Lines are of v4.9.8. "Taken out" is
what changes in TIMES.jl's own model (REDUCE NO) when the one line that sets
the option is taken out of the case: a wrong value would show there. Against
their GAMS references (v4.9.8, made on Linux, 2 Jan 2027) layers 1 to 3 pass on
all five cases, both variants, from the DD files and from the dump, and the QA
logs are equal.

| Option | GAMS lines that read it | TIMES.jl | Data that make it visible | Case; taken out |
| --- | --- | --- | --- | --- |
| OBJ STD | initmty.mod L421 (ALTOBJ 0); L426 leaves %CTST% empty. Read through ALTOBJ: ppmain.mod L146, L150, L164, L498, L506, eqobjinv.mod L265, eqobjfix.mod L172; also initmty.mod L424-425 (MACRO, VALIDATE), solve.stp L104, coef_alt.lin L49 and coef_ext.cli L144-154, which this case does not reach. The other tests of %OBJ% ask for MOD, ALT or LIN: initmty.mod L422-423, L427-432, ppmain.mod L145, L1043, L1047, eqobj.mod L59, eqobjvar.mod L15-16, eqcumflo.mod L20-35, eqcumcom.mod L19-23, eqbndcst.mod L84-87, rpt_obj.rpt L123-124, coef_alt.lin L41-56, equ_ext.cli L98-99. eqmain.mod L33 and L169-170 use it in file names and as an argument | the DD reader sets ALTOBJ; `src/prep/ppmain.jl`, `ppmain_life.jl`, `src/model/eqobjinv_prep.jl`, `eqobjfix_prep.jl` | periods whose middle year is not the milestone year | demo12_optstd; 1,174 EQL_CAPACT, 20 EQG_COMBAL, 18 EQ_CUMFLO and 22 EQ_PEAK rows, and 2 each of EQ_OBJFIX, EQ_OBJINV, EQ_OBJSALV and EQ_OBJVAR; 24 rows only with it (4 EQL_CAPACT, 4 EQ_ACTFLO, 16 EQ_PTRANS) |
| DISCSHIFT | maindrv.mod L71; eqobjinv.mod L19, L76-80; rpt_obj.rpt L23, L34-35 | `discshift` | NCAP_DRATE, NCAP_ILED (demo12_objinv) | demo12_optstd (0.3); EQ_OBJINV and EQ_OBJSALV of both regions |
| MID_YEAR | maindrv.mod L71 | `discshift` | any investment | none needed: TIMES-NZ and OTUS9r set it |
| VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqbndcst.mod L86-87; rpt_obj.rpt L125. Not readers: initmty.mod L431, eqobj.mod L59 and coef_alt.lin L43 set it to LIN under OBLONG YES with OBJ ALT | `src/coef/coef_obj.jl`, `src/model/eqobj.jl` | any variable cost; cost bounds for eqbndcst.mod | none needed: TIMES-NZ and OTUS9r set it (no cost bounds there) |
| EOTIME | initsys.mod L36-41; init_ext.vda L120; bnd_cum.mod L13, L19, L27, L34; the climate files | `src/dd/compile.jl`, `src/ext/vda/init_ext.jl`, `src/model/bndmain.jl` | cumulative bounds to EOH; NCAP_BND N after EOTIME | demo12_optscal (2100); the names of 19 EQ_CUMFLO and 1 EQ_CUMNET rows and of their columns |
| CUCSCAL | eqmain.mod L17; bnd_cum.mod L39-40; eqcumcom.mod L26; equserco.mod L49; solputta.ans L195-196; sensis.stc L26-27; solve.stp L186 | `src/model/bndmain.jl`, `eqcumcom.jl`, `equserco.jl` | COM_CUMNET, COM_CUMPRD, a UC_CUMCOM (demo12_cumc) | demo12_optscal (400); 3 EQ_CUMNET, 1 EQ_CUMPRD, 2 EQE_UCR, 2 column bounds |
| CUFSCAL | eqmain.mod L16; bnd_cum.mod L23-24; eqcumflo.mod L39; uc_flo.mod L77; rptmisc.rpt L151-152; sensis.stc L23-24; solve.stp L188 | `src/model/bndmain.jl`, `eqcumflo.jl`, `equserco.jl`; `src/report/rptmisc.jl` | FLO_CUM, a UC_CUMFLO | demo12_optscal (25); 22 EQ_CUMFLO, 1 EQE_UCR, 18 column bounds |
| TRIVINT | coef_csv.mod L21, L33 | `src/model/coef_csv.jl` | simulated vintages (demo12_capvac) | demo12_optscal (10); 27 EQ(l)_CAPVAC rows, 20 EQ_ACTFLO and 20 EQ_PTRANS only without it |
| DEF_IEBD | preppm.mod L55; prepparm.gms L22, L26 | `src/prep/interp.jl` | bounds and shares with no interpolation option | demo12_optprep (3); 24 EQE_OUTSHR and 3 EQG_CPT only with it, 28 EQG_OUTSHR only without |
| SHARETOL | pp_qafs.mod L41-44, L58, L75, L77, L95-96 | `pp_qafs!` | small shares; a sum a little over 1 | demo12_optprep (0.01); EQ(l)_INSHR rows; QA log: 2 lines only with, 6 only without |
| SHARELAX | pp_qafs.mod L59, L76, L100 | `pp_qafs!` | shares whose sum is 1 | demo12_optsow (NO): share rows and 14 lines of the QA log. demo12_optprep (`no`): nothing, as it must; NO there instead changes 298 EQE_INSHR among others |
| RUNTIMES | initsys.mod L17-19 | `qa_title` | none needed | demo12_optprep (4.9.8), demo12_optsow (too long): the title line of the QA log |
| MAXSOW | initsys.mod L38, L107-108 | the DD reader | a name that is a number (1500) | demo12_optsow (5); the order of rows and columns, and ALLSOW |
| GDXPATH | initmty.mod L415-416; wrtbprice.mod L34; readbprice.mod L14; prepxtra.mod L81, L86, L91; init_ext.vda L141-149; spoint.mod L10 | `src/prep/elastic.jl`, `preppm.jl` | a run with TIMESED NO | demo12_optpath (`opt_`); only the name of the base-price file, `opt_demo12_optpath_dp.gdx` |

- **Corrected.** `SHARELAX no` left the relaxation off in TIMES.jl; the tests
  are `$IF`, which is case-exact, so GAMS leaves it on. The run title with
  RUNTIMES: `(v)` when it is set to nothing, Runtime in place of Restart at
  licence level 2, and a title longer than 43 places is cut in the QA log.
- **Checked and right as it was.** The folder `gamssave` (initmty.mod L416) has no
  effect on Linux. MAXSOW's label order and size of ALLSOW.
- **What the gates do not see.** Layer 2 matches rows and columns by name, so
  MAXSOW's order shows at the gate's first step, "DD files -> input", which
  compares ALLSOW and the whole label list (`dd_input`, scripts/m13_gate.jl), and
  not in the matrix check. EOTIME's cut of NCAP_BND N 2300 (init_ext.vda L120)
  shows in the sets and parameters, not in the matrix. GDXPATH
  changes no model: the file name was looked at by hand. GAMS left
  `opt_demo12_optpath_dp.gdx` in the case's solve folders, the name of
  wrtbprice.mod L34 in small letters, since the harness runs GAMS with lower-case
  file names.
- **Not reached by a case.** The read side of GDXPATH (readbprice.mod L14: U44);
  the word Runtime (from the source alone); GDXPATH's uses in init_ext.vda and
  spoint.mod, which are refused.
- **Solves.** Every case is optimal with HiGHS, REDUCE YES and NO give the same
  objective, and it is GAMS's (layer 3). demo12_optstd keeps 2005 a
  period of two years. With 2005 to 2007 its middle year is 2006, when the
  residual capacity of the demand devices has fallen on its way to 0 in 2010
  (prep_ext.vda L53-57: 0.8 of the 2005 value for RAPEELC, as in TIMES.jl), and
  the dummy imports meet the rest. So no case has a first period under OBJ STD whose
  middle year is not its milestone year.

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
  `sow_tags` does.
- One comparison. `switch_yes` (74a) now calls `yes_ifi` (26), and `sensis_stc`,
  the case-exact one, calls `gif_equal`; `switch_text` is gone (the notes of
  change 74a name it). All of them end in `gcompare` of the DD reader. Before,
  `switch_yes` dropped blanks and not tabs, so at the join a STAGES, SENSIS or
  SPINES YES with a tab beside it went on as an ordinary run. The table of forms
  is below.
- WAVER with a blank is followed (`waver_yes`, change 13), no longer open;
  `waver_yes` calls `switch_yes`.

The forms, from compile-only runs of maindrv.mod L33-36 as written (GAMS 54.6.1,
2 Jan 2027), the value between double quotes in the `$SET` (single quotes where
the value holds double ones). GAMS puts blanks up to the next tab stop where a
line has a tab, and `$IF` and `$IFI` without quotes drop the blanks around the
value, so a tab is read as a blank. "Yes" is YES for `$IFI %X% == YES`; each form
in capitals gives the same for `$IF`, and `yes` in small letters is not YES for
`$IF`.

| Value (`<t>` a tab) | GAMS | `switch_yes` before | `yes_ifi` before | Both now |
| --- | --- | --- | --- | --- |
| `YES`, `yes`, `YES `, `yes `, ` YES` | yes | yes | yes | yes |
| `YES<t>`, `yes<t>`, `<t>YES`, `<t>YES<t>` | yes | no | yes | yes |
| `YES <t>`, `YES<t> `, `<t> YES`, ` <t>YES` | yes | no | yes | yes |
| `'YES'`, `"YES"`, ` 'YES' ` | yes | yes | yes | yes |
| `'YES'<t>`, `<t>'YES'`, `"YES"<t>`, `<t>"YES"` | yes | no | yes | yes |
| `'YES '`, `' YES'`, `'YES<t>'`, `'<t>YES'`, `"YES<t>"`, `"<t>YES"` | no | no | no | no |
| `NO`, `NO<t>`, a tab alone | no | no | no | no |
| `Y<t>ES` | error | no | no | no |
| a no-break space before or after YES | no | no | yes | no |
| a form feed or a vertical tab beside YES | error | no | yes | no |

The last two rows are a correction of `gcompare`, which dropped every kind of
white space. With quotes around the name (`'%X%' == YES`) every form with a blank
or a tab is not YES, in GAMS and here.

Readers corrected:

| Reader | GAMS line | Form | Before |
| --- | --- | --- | --- |
| `rpt_dam!`: CLI | rpt_dam.mod L19-20 | `$IF`, no quotes | also stopped for yes and `"yes "`; GAMS writes the ordinary damage report for `"yes "` |
| `objann_on`, `objann_unported`: STAGES, SENSIS, SPINES | maindrv.mod L33-36 | `$IFI`, no quotes, then `$IF` | a blank was not dropped |
| `rpt_sensis`: SENSIS, SPINES | maindrv.mod L34-36, rptlite.rpt L131 | `$IFI`, no quotes | the same |
| `eqobjinv_prep_unported`: STAGES | eqobjinv.mod L296, after maindrv.mod L33-35 | `$IFI`, no quotes | read STAGES alone |
| `ctst`, `objective_switches`, `rpt_ctst`: OBLONG | initmty.mod L429 | `$IFI`, no quotes | a blank was not dropped; `controls_unported` stops such a run |
| `preppm!`: DATAGDX | preppm.mod L11 | `$IFI`, no quotes | a blank was not dropped (see below) |
| `gdomain_filter!` (the DD reader): DATAGDX | setglobs.gms L13 | `$IF`, no quotes | a blank was not dropped (see below) |

The two rows of DATAGDX matter only for a state built from a dump, or for a
small program. No run reaches them with a blank: GAMS does not compile
`"YES "` and `"yes "` (error 668, ppmain.mod L34) nor `" YES"` (error 668,
initmty.mod L497), and the DD reader stops at the same lines.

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
- `$SET VAR_UC "YES "` and `" YES"`. GAMS does not compile either (errors 140
  and 148, first at equserco.mod L23; compile-only runs of demo12, 2 Jan 2027).
  The lines of the source disagree for them: equcwrap.mod L13, equserco.mod
  L112-114, bndmain.mod L69 and dynslite.vda L126 have no quotes (true);
  eqmain.mod L206, mod_equa.mod L167 and rptmain.rpt L253 have them (false).
  TIMES.jl generates the form without slack variables, with no message. A stop
  is proposed and not built.
- `$SET VARCOST "LIN "` and `$SET OBJANN "YES "`: coef_obj.mod L136, eqobjvar.mod
  L17 and eqobj.mod L70 are `$IFI` without quotes, which drop the blank;
  TIMES.jl does not, and generates the model without the option. The same for a
  tab, in these two and in VAR_UC.

Check: unit tests (`test_m15_source_globals.jl`, "the readers corrected at the
join", "a tab beside the value reads as a blank" and "a tab in the run file"; `test_rpt_dam.jl`, `test_m13_preppm.jl`, `test_ddcompile.jl`,
`test_stc_mod_vars.jl`, `test_m15_switches.jl`). The GAMS runs are the
compile-only ones named above; the tab was run for STAGES, SENSIS and SPINES, and
for OBLONG, WAVER, CLI and DATAGDX it follows from how GAMS reads the line.

## Change 27 as built (1 Jan 2027)

Four run options that act in GAMS's reports went on in TIMES.jl with no
message. They are refused now, where the run file includes maindrv.mod, so
before anything is preprocessed or solved (`reports_unported`,
`src/dd/controls.jl`; m16-q6, m16-g4; moved here from M1.6 change 18 by
audit-5).

| Option | GAMS reads it | Refused | Goes on, as in GAMS |
| --- | --- | --- | --- |
| DUMPSOL | rptmain.mod L15, `$IF %DUMPSOL%  == 'YES'` | `YES`, `"YES "` | `yes`, `NO`, not set; %STAGES% exactly YES (L14) |
| SOLANS | rptmain.mod L47, `$IFI %SOLANS% == YES` | `YES`, `yes`, `"YES "` | `NO`, not set |
| BENCOST | rpt_objc.rpt L21, L90, `$IFI '%BENCOST%'==YES` | `YES`, `yes` | `"YES "`, any other value, not set; %STAGES% exactly YES (L20 sets NO) |
| SOLVEDA YES without VDA | rptmain.mod L25, `$IFI %SOLVEDA% == 'YES'` | `YES`, `yes`, `"YES "`, when VDA is not YES (no such demo12 run that was tried gets to L25 in GAMS: below) | with VDA YES (L17 makes it 1); under SENSIS, MACRO or %STAGES% exactly YES (L18, L20, L22) |

- **The quotes of L15.** `$IF YES == 'YES'` is true: GAMS takes one pair of
  quotes off each side (G119), so DUMPSOL YES does reach dumpsol.mod. A
  compile-only program with the six lines and twelve values (GAMS 54.6.1,
  1 Jan 2027) gave the table above; the unit test holds it.
- **L14 governs L15.** `$IF NOT %STAGES%  ==  YES` has nothing after it, so it
  applies to the next line: run with STAGES YES, `Yes` and NO.
- **%STAGES%** is YES under STAGES or SPINES and `Yes` under SENSIS
  (maindrv.mod L33-35). A SENSIS run reads all three options.
- **A run whose reports GAMS skips is not refused:** INTEXT_ONLY YES
  (maindrv.mod L57), and the run's own SOLVE_NOW NO (L114) unless RPOINT is not
  NO (L105). The gate from DD files compiles the harness's copy, whose NO it
  cannot tell from the run's, and refuses.
- **SOLVEDA YES without VDA** was stopped before, by the refusal of a VDA that is
  not YES (change 8): initmty.vda L8 sets VDA YES unless the run hides or
  replaces it. The new message stands beside that one, so this row stops no run
  that went on before. As far as it was run, GAMS does not get to L25 in such a
  run either: each of 11 forms of demo12 with a VDA that is not YES stopped
  earlier, with error 140 (TIMES v4.9.8, GAMS 54.6.1, compile only).
- **Not refused:** SOLVEDA 1 set by the run file (not decided). A BENCOST that is
  not NO also makes pp_clean.mod L24-26 rename a file timesrng.inc before the
  solve; only the refused lines of rpt_objc.rpt use that file.
- `run_switches` refuses nothing, as before, so a check against a GAMS reference
  goes on.

Check: `test/unit/test_m15_report_options.jl`, which also reads every run file and
DD file of the crafted cases for a line that sets one of the options. Once, on
1 Jan 2027, the 129 run files of `reference/crafted.toml` were compiled up to
maindrv.mod, each as `run_model` and as the gate compile it: no refusal.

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

### Left outside change 27

Seen while M1.5 change 27 was built and read, outside that change; for later.

1. `scripts/m15_controls.toml`, SUPZERO: its pending line ("the two refusals it
   rests on are not in src/ yet: M1.6 change 18") is out of date. They are in
   `src/` since change 27.
2. `scripts/m15_controls.toml`, VY and WHTYPE: their notes say "to be refused in
   M1.6 change 18". DUMPSOL YES is refused since change 27.
3. `$SET SOLVE_NOW "NO "`, with a blank: GAMS solves (solve.mod L22 has quotes)
   and then skips the reports (maindrv.mod L114 has none). `run_model` compares
   the value exactly, so it solves too; M1.6 change 18 has to skip the reports
   for this value. Read from the source, not run to a solve.
4. `$SET INTEXT_ONLY "YES "`, with a blank: `run_model` ends with a KeyError
   (AGEJ) in place of a message. The refusal in `src/prep/preppm.jl` compares the
   value without dropping the blank, which GAMS's `$IFI` drops (preppm.mod L10,
   maindrv.mod L57). Found by the second reader; not checked on the commit
   before change 27.
5. SOLVEDA 1 set by the run file: not decided. It goes on with no message. To
   refuse it, or to translate it with the stochastic report (m16-q10). It acts in
   the reports (rptlite.rpt L10) and, under SPINES, in the model (recurrin.stc
   L96, L163).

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
| eqdamage.mod L25, L84 | the damage equations | DAM_BQTY or DAM_TQTY of a climate variable, in a run with a DAM_COST | refused (`cli_unported`) | the same |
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
  step of `PRESOLVE_STEPS` is new. `eq_cli!` comes between `eq_blnd!` and `eq_acteff!`. The two
  variables are declared just before those of ABS (`mod_vars_cli!`, called by `generate!`).
- **OPTION CM_COUPMAP.** ppm_ext.cli L28 (`<=`) makes it (agent, gas, box) and
  coef_ext.cli L51 (`<`) makes it again as (gas, agent, box), the order
  equ_ext.cli L39 reads.
- **CS goes before LAMBDA** (ppm_ext.cli L67-70): CS has a default, so a LAMBDA given
  alone is replaced by GAMMA/CS. A LAMBDA counts only beside CS 0.
- **CM_MAXC is not interpolated** unless an option asks for it (coef_ext.cli L181,
  default -1); a year between two milestone years is a limit on the line
  between them, and a limit in the first period has no term on a concentration.
- **As GAMS has it, worth knowing.** Three places where a term counts for less than a
  reader would expect: UC_CLI on a concentration (D88),
  CH4-MT or N2O-MT as the agent of CM_COUPLE (D89), and five forms of a user constraint that lose
  the term of UC_CLI, UC_T_SUCC alone among them (D90).
- **What still stops a run** (`cli_unported`; each was part of the stop on CLI YES):
  CLI with STAGES, SENSIS, SPINES or TIMESTEP, and a
  damage quantity of a climate variable in a run with a DAM_COST. A stepped run needs more than solve.stp L91 and L149: clearsol.stp L26
  sets the levels of VAR_CLIBOX to 0 between the steps, and the rows of equ_ext.cli run over T, not
  over the periods of the step, beside commodity balances that exist for the step only. A dump that declares the extension without the switch CLI
  in its table stops too, as before. So do two runs that stopped with the rest of CLI: a CLI YES
  in capitals with a blank beside it, for which GAMS loads no extension and then does not
  compile init_ext.vda L129 (`init_ext_vda_unported`), and a run that reads initmty.cli by hand,
  for which GAMS has the global CLI YES and no other file of the extension
  (`controls_unported`, initmty.mod L466).
  CLI named as an argument of initmty.mod (L473) has its own stop, from before this change.
- **Reports.** rpt_ext.cli, rpt_par.cli and rpt_dam.mod L19-20 are not translated
  (M1.6). They read CM_BOXMAP, CM_PHI, CM_STAT0, CM_CONST, CM_CALIB, CM_LED,
  CM_EXOFORC, CM_OFOR, CM_FORCMAP, CM_LINFOR, CM_PPM, CM_TKIND, CM_EMIS, SUPERYR,
  MIYR_1, CM_SIG, CM_SIG1, CM_REBOX and CM_ATMAP, the levels of VAR_CLIBOX and
  VAR_CLITOT, and the marginals of EQ_CLITOT and EQ_CLIMAX; all are in the state and
  the model now.

Proof: the statements of ppm_ext.cli and coef_ext.cli, run by GAMS 54.6.1 on 320
made-up data sets (EPS, zero and absent values among them), give the same 1,359,184
records of 85 symbols at 1e-12 as TIMES.jl, in 640 states; that program is not in the
repository. It did not reach coef_ext.cli L78 (a damage quantity of the forcing) nor a CM_EXOFORC whose values
cancel (L219), where TIMES.jl was wrong: see "After the first reading" below, with the comparison made again. `test/unit/test_m17_cli_data.jl` and
`test_m17_cli_model.jl`: values and rows worked out by hand from the statements;
of 123 deliberate faults in the three source files the two tests found 111 at first and 11
more once they were made stricter, and the one left changes nothing: ppm_ext.cli L53
leaves out CO2-GTC, which L51 has left out already, because of its FORC-CO2 in initmty.cli L74. demo12_cli, demo12_clifor and demo12_cliuc run from their DD files to
the optimum with HiGHS. In demo12_cli the boxes and temperatures of the optimum are those of a
simulation year by year from its emissions, and without its limits the objective is
demo12's own. Against GAMS 54.6.1 with CPLEX (references of
2 Jan 2027, `as_run` and `reduce_off`), layers 1 to 3 pass on the three cases: in each of the
six gates 24 checks of 24 from the DD files and 22 of 22 from the dump, the objectives equal to
1e-14 (relative). Those gates ran on the change before the join below. On the joined code the six gates give the same result.

### After the first reading (2 Jan 2027): conditions on a sum

coef_ext.cli L219 puts the default exogenous forcing where `NOT SUM(T,CM_EXOFORC(T))`. That is the value of
the sum: values at the milestone years that cancel (0.5 and -0.5) count as none given. TIMES.jl asked
whether a record exists; it now adds the values as GAMS does. GAMS 54.6.1, run on a set of four
elements: no value gives 0, which is false; EPS alone gives EPS, which is true; 0.5, -0.5 and then EPS gives EPS;
EPS, 0.5 and then -0.5 gives 0 (the rules of G6, in set order). So a CM_EXOFORC of EPS alone stays.

Every other `$` or IF on a SUM, SMAX, SMIN, PROD or CARD in the climate files, and the two on a sum of two terms:

| GAMS (v4.9.8) | What it tests | TIMES.jl |
| --- | --- | --- |
| coef_ext.cli L54, L63: `NOT SUM(..,CM_PHI)` | the value | the value (`nophi`) |
| coef_ext.cli L219: `NOT SUM(T,CM_EXOFORC(T))` | the value | the value; **was the records** |
| coef_ext.cli L78: `SUM(R$(DAM_BQTY+DAM_BQTY),1)` | inside, the value of the two quantities added; outside, a count of regions | the same |
| ppm_ext.cli L61, L64: `NOT CM_CONST(ITEM)+1$CM_PREDEF(ITEM)` | the value of the two terms added | the records: equal, as only a CM_CONST of -1 for a member of CM_PREDEF could cancel, and L58-59 leave none but EPS there |
| ppm_ext.cli L16; coef_ext.cli L40, L41, L69, L73, L76, L142 | `SUM(..,1)`: a count of records, EPS among them | the records |
| coef_ext.cli L71: `SUM(..,1)+(CARD(CM_EMIS) GT 1)` | a count of records, and a number of members | the same |
| coef_ext.cli L72: `CARD(UC_CLI)` | a number of records, EPS among them | the records |
| equ_ext.cli L94, L106: `SUM(CM_FORCMAP(..),1)` | a count of members | the members |
| equ_ext.cli L110: `SUM(CM_ATMAP(..),YES)+CM_TKIND` | a count of members | the members |
| coef_ext.cli L77; equ_ext.cli under STAGES | a count of records | refused (`cli_unported`) |

The SMAX of ppm_ext.cli L71 and coef_ext.cli L88, the SMIN of L194, the SUMs of L16, L132, L137, L149-151 and
L157-159, and the PRODs of uc_cli.mod L30-33 are values, not conditions. mod_vars.cli and mod_ext.cli have none.

**The stop for damages is narrower.** A DAM_COST of a climate variable without a DAM_TQTY or DAM_BQTY goes on:
eqdamage.mod L25 puts a climate variable in RTC only with a quantity, and L30, L79 and L94 read the costs of RTC alone.
A quantity still stops the run, also without a cost of the same variable and with DAMAGE NO, where GAMS makes no term.
GAMS does not ignore it there: L25 asks for no cost and stands above the `$GOTO FINISH` of L75, so RTC has the
variable afterwards (pp_qack.mod L333 then writes a line of the QA log for each period, when the run sets XTQA or DEBUG
to YES). With DAMAGE NO and a cost that is not zero, L30-69 write RTDAM and DAM_STEP for the variable, DAM_SIZE only
where the quantity is not EPS, and DAM_ELAST only where the user gives one. (The second reader saw this in a GAMS run of
eqdamage.mod without DAM_ELAST data, which wrote no DAM_ELAST; that it is written where the user gives one is read from
L46-47.) `dam_prep!` has no L25. With that one statement between its L22 and L28 the stop can shrink to the runs in
which GAMS makes the term: a cost that is not zero and a quantity, without DAMAGE NO.

Proof: ppm_ext.cli and coef_ext.cli, included whole in a small GAMS 54.6.1 program (not in the repository), on 300 new
made-up states, with values that cancel, EPS and absent values in each parameter that is tested through a sum:
638,104 records of 47 symbols, no difference at 1e-12 in any state. CM_EXOFORC had records at the milestone years with a
sum of 0 in 133 states (interpolated values in some), another sum in 101 and no record in 66; CM_PHI of CO2 had a sum of 0 in
101 states (L54), and that of another gas of the run 125 times (L63); the two damage quantities of a region came to 0
with records 145 times, to another sum 131 times (L78). `test/unit/test_m17_cli_data.jl` has a case of each; the three of L219
in which values cancel failed before the correction.

Two differences the reader saw are left as they are. With extreme numbers TIMES.jl can have a coefficient that is a
rounding residue (4e-21 in EQ_CLICONC, one random state) where GAMS has none. And when all terms of a row cancel, both sides drop the row, but TIMES.jl
keeps the column that stood only there: that is the shared `gconstraint!`, outside this change.

### The join with the day's branch (2 Jan 2027)

The change was built beside the ABS extension (M1.7 change 7) and M1.5 changes 26 and 27. The
conflicts of the merge (C), and the places that merged without one but met in meaning (S):

| | Where | What GAMS does | What was kept |
| --- | --- | --- | --- |
| C | `reference/crafted.toml` | nothing | the cases of both sides |
| C | `coef_ext_unported`, `coef_ext!` (`src/coef/coef_ext.jl`) | coef_ext.cli, .vda, .abs in that order (%EXTEND%, initmty.mod L466-469) | both extensions run, in that order; ETL and MACRO stay refused |
| C | `init_ext_vda_unported` (`src/ext/vda/init_ext.jl`) | L129 is `$IF %CLI%==YES`, without quotes; initmty.mod L466 has `'%CLI%'` | the refusal stays for `"YES "` and `" YES"`, which load no extension and do not compile (errors 120, 140, 170); YES and yes go on |
| C | `prep_ext_unported` (`src/ext/vda/prep_ext.jl`) | there is no prep_ext.cli; prep_ext.abs runs | neither is refused |
| C | `bndmain` (`src/model/bndmain.jl`) | mod_vars.cli before mod_vars.abs (maindrv.mod L78) | `bnd_cli!`, then `bnd_abs!` |
| C | `untranslated_families` (`src/model/generate.jl`) | the switches of initmty.mod L461-470 | neither is refused by its switch; CM_PREDEF or BS_RVT declared without the switch still is |
| S | the order of the columns (`generate!`) | VAR_CLITOT and VAR_CLIBOX are declared before VAR_COMLV and VAR_BSPRS | `mod_vars_cli!` before `abs_vars!`; the merge alone put the climate variables after them |
| S | `cli_yes`, `cli_exact` (`src/ext/cli/ppm_ext.jl`) | a blank or a tab counts in `'%CLI%' == YES` and not in `%CLI%==YES` (G119) | the comparison of change 26 (`gif_equal`); before, `cli_yes` took `"yes "` as YES, where GAMS makes the plain model |
| S | STAGES, SENSIS, SPINES in `cli_unported` | maindrv.mod L33-35, without quotes | `switch_yes`, as in the other refusals of a stochastic run |
| S | the global CLI in change 26's table of source globals (`src/dd/controls.jl`) | initmty.cli L10 sets it also in a run that reads the file by hand, and then %EXTEND% has no CLI | that run stays refused, now by `controls_unported` |
| S | change 26's tests, which expected CLI refused | | the six values of CLI against each reader again; whole runs for YES, yes, `"yes "`, `$DROP CLI` and initmty.cli by hand |
| S | `reference/stages.toml` (which files a stage reads) | | `src/model/eqdamage.jl` counts for every stage: `cli_unported` calls it |
| S | `rpt_dam!`, `stp_unported` | rpt_dam.mod L19-20; solve.stp L149 | looked at, unchanged: both still refuse CLI |

M1.5 change 27 (BENCOST, DUMPSOL, SOLANS and SOLVEDA refused before the solve) has no line about CLI.

**CLI YES and ABS YES in one run.** What one extension reads of what the other writes, by name
over the files of both (the reports left out):

- RC: prep_ext.abs L10 adds the reserves, and ppm_ext.cli L16 and L25 read it. It matters only for
  a reserve that CM_GHGMAP or IRE_CCVT converts to a gas.
- RHS_COMBAL and RCS_COMBAL: coef_ext.cli L166-167 writes them, then coef_ext.abs L87-88 for the
  reserves alone. For a reserve converted to a gas the last word is therefore ABS's. An 'N'
  record of RCS_COMBAL can stay beside it (coef_ext.vda L46-47); it makes no row. EQ_CLITOT reads the
  net production of such a reserve, and of no other.
- RTCS_VARC is read by both and written by neither.
- UNCD7, F and Z are scratch; ABS clears or sets them before it reads them (equ_ext.abs L27-30),
  after the last use in the climate files.

So without such a conversion the two stand side by side. `test_m17_cli_model.jl` generates demo12_cli
with the data of demo12_abs: every row of demo12_abs is there unchanged, what comes with CLI are
the climate rows and the balance of TOTCO2, each as in demo12_cli, and variables and rows stand
in the order of %EXTEND%. A second test converts a reserve to a gas. There is no GAMS reference
with both switches.

## Flagged

- HOLDFIXED and user constraints whose variables are all fixed (found by
  M1.5 change 25; settled by M1.3 change 81, known difference K6). In the
  slack form (VAR_UC YES) an FX right-hand side fixes the slack too
  (bnd_ucv.mod); in the typed form there is no slack, so LO and UP rows are
  reached as well. `holdfixed!` dropped such a row without looking at its
  constant, where GAMS stops the SOLVE (G134).
- **FIXBOH** (a run fixed to an earlier solution up to a year) and
  **REG_FIXT** take their levels from a restart point (SPOINT or LPOINT),
  which TIMES.jl refuses, and no open model has one. Their branches of
  solve.stp stay refused until the restart points are translated (part 2 of
  this plan); a run with them stops with the usual message.
- **STAGES, SPINES and SENSIS** with a stepped run: solve.stp L11-12 aborts
  or takes other branches; refused with the stochastic extension.
- **CLI** (CM_MAXC, L149) and **TM_HSX** (the tolerances of L154): refused
  with their extensions.
- A start from a given solution (L61-66, `VAR_UC.L('SOLVE_STATUS')`): needs
  a restart point; translated for the case without one (no levels).

## Not in this plan

The report of a stepped run (M1.6), timings (Phase 2), and the solver's
advanced basis (`BRATIO=1`, L285: a solver setting that does not change the
LP or its optimum value).

## Gate

**Criteria agreed by James on 2 Dec 2026 ("m15-g1 to g5 and m16-g1 to g5
yes, as recommended"); not passed.** A milestone gate is a rule-level
decision: the gate is passed when James says so, on the evidence listed
under each criterion. It waits for the M1.3 and M1.4 gates (both passed, 25 Nov 2026). Every
reference is made with GAMS 54 and TIMES v4.9.8 @ `7064680`, on James's
workstation, within the run pool. Line numbers in this section are v4.9.8
unless a row says otherwise; the sections above cite v4.9.7.

### Scope: the run options, as found on `main` at `70e14f4` (1 Dec 2026)

A run option is a control variable of the run file (`$SET NAME value`) that
changes the model, the solve or what one run takes from another. "Case" is a
crafted demo12 case in `reference/dd/`; "none found" means no run file there
sets the option, not that the code is wrong.

| Run option | GAMS | State in TIMES.jl | Case |
| --- | --- | --- | --- |
| TIMESTEP (stepped runs), G_OVERLAP | solve.stp, clearsol.stp, coef_alt.lin (the lines of "The changes", v4.9.7) | translated, changes 1 to 7 | demo12_step, step2, step3, steplin, steplino, stepalt1 |
| OBJ AUTO, MOD, ALT, LIN; OBLONG | initmty.mod L421-432; eqobj.mod L59 | translated (M1.1 to M1.3) | the crafted run files (86 set MOD, 1 AUTO, 6 LIN, 2 ALT, 1 OBLONG YES): demo12_alt, demo12_lin, demo12_cumlin, demo12_steplino among them |
| OBJ STD | initmty.mod L421 | read by the code | demo12_optstd (change 17) |
| MID_YEAR, DISCSHIFT | maindrv.mod L71; eqobjinv.mod L19, L76-80 | read by the code (`discshift`, `src/model/eqobjinv_prep.jl`) | MID_YEAR: TIMES-NZ and OTUS9r (their own run files). DISCSHIFT: demo12_optstd (change 17) |
| VARCOST LIN | coef_obj.mod L136; eqobjvar.mod L17; eqbndcst.mod L86-87 | read by the code | TIMES-NZ and OTUS9r (their own run files; no cost bounds there, so eqbndcst.mod L86-87 is not reached) |
| ANNCOST LEV | coef_obj.mod L31-32 (v4.9.7) | translated, M1.3 change 29 | demo12_lev, demo12_levstd |
| The solver option file | none (a solver setting) | `src/solver_options.jl` | to be named in the inventory |
| DSCAUTO, and PGPRIM ACT, which sets it | initmty.mod L453-455 | the DSC extension is loaded (`dsc_loaded`, `src/ext/dsc/init_ext.jl`); retirements with RETIRE YES are translated (prepret.dsc), in blocks too (RCAP_BLK, M1.7 change 2); a model with discrete or semi-continuous capacity data (PRC_DSCNCAP, NCAP_DISC, NCAP_SEMI, PRC_SEMI) is refused | to be named in the inventory |
| OBJANN YES | eqobjann.tm (100 lines); eqobjcst.tm (63 lines); eqobj.mod L70 (v4.9.8) | translated, changes 11 and 22; still refused with a message: with DAM_COST data, which GAMS does not compile (D58); with a demand aggregate that has no MI_ESUB record; in a stepped run with early retirements; with SENSIS YES | demo12_objann, demo12_objannret, demo12_objannsal, demo12_objannagg, demo12_objannstp |
| VINTOPT 1 | fillvint.gms (35 lines); prep_ext.vda L42-43; preppm.mod L245-251 | translated, change 12 | demo12_vintopt1 |
| WAVER YES | fillwave.gms (21 lines); coef_ext.vda L12-17; prep_ext.vda L63; init_ext.vda L60 | translated, change 13 | demo12_waver |
| User constraints with VAR_UC not YES | eqmain.mod L197, L204-207, L229-232; equcwrap.mod L13; equserco.mod L112-114 (v4.9.8) | translated, change 25 (`src/model/equserco.jl`; "Change 25 as built") | demo12_ucnoslk, demo12_ucnot, demo12_ucyes; references made, gate from the DD files with a solve: PASS, both variants |
| GDX_IREBND, GDX_IPRIC (trade bounds and prices from an earlier run) | init_ext.vda L137-152: `$LOAD` of the report parameters PAR_IRE and PAR_IPRIC, with RPC_IREIO and MILESTONYR, from the earlier run's GDX file; bnd_ire.vda (39 lines); equ_ext.vda L67 (v4.9.7) | refused with its message | to make: a base run and a run that reads it |
| SPOINT, LPOINT, RPOINT (restart points) | spoint.mod (87 lines); maindrv.mod L104-105, L123; initmty.mod L441-442 | refused with its message | to make: a run that saves and a run that loads |
| FIXBOH, REG_FIXT | initmty.mod L444-447; solve.stp (v4.9.7: L46-49, L158, L177, L180-181, L186-189, L234-264, L315-317, L330) | refused with its message; needs a restart point | to make, after the restart points |

`CLAUDE.md` says "three M1.5 options read report outputs" (m16-q1). They
are (James, 2 Dec 2026, m15-g4), as the source shows: GDX_IREBND loads PAR_IRE (written by sol_ire.rpt
L13-14); GDX_IPRIC loads PAR_IPRIC (written by cost_ann.rpt L126-152); and
the base prices of an elastic-demand run under ANNCOST LEV, where
wrtbprice.mod L30 reads REG_ACOST (refused in `src/prep/elastic.jl` until
M1.6). A restart point holds levels and marginals, not report output.

### Found by the inventory, 14 Dec 2026

The inventory's second pass (`scripts/m15_controls.toml`) found run options
that the table above does not have. Criterion 2 takes what the inventory
adds. Which of them enter this gate is James's decision (asked in the daily
PR of 16 Dec 2026); until he answers, their states are these.

Read by the translated code, never compared with GAMS as set by a run file
(no crafted case; criterion 3 asks one for an option that has none):

- BOTIME (initsys.mod L35-43; ppmain.mod L215, L221; bnd_cum.mod L13-34)
- DEBUG YES (pp_qack.mod L212)
- DATAGDX YES is in every crafted run file; its GDX loading branch
  (initmty.mod L492-506) stays refused, but the stop does not name the feature

Change 17 (1 Jan 2027) has a crafted case for EOTIME, CUCSCAL, CUFSCAL, DEF_IEBD,
TRIVINT, SHARELAX, SHARETOL, RUNTIMES, GDXPATH and MAXSOW, which were in this list;
layers 1 to 3 pass on all of them, both variants.

Read by GAMS, and on 14 Dec 2026 neither translated nor refused in `src/`.
DAMAGE NO and SOLVE_NOW NO were in this list and are translated since
(changes 9 and 10). Every other item is now refused by the DD reader
(change 8, "Change 8 as built"), but for two that change 18 settled: an
option set where `run_switches` did not read it, which is now read as GAMS
reads it, and a run file's own `$SET DSC YES`, added on 28 Dec 2026, which
is now refused.

- MIXLP, NONLP (solve.mod L24-25, L32), SOLMIP YES without discrete data (solve.mod L31)
- MERGE YES (maindrv.mod L83, L112-113)
- ERR_ABORT NO, a user switch in the source's own words (initsys.mod
  L160-162, L173-174; err_stat.mod L47, L65, L69): to refuse, or a known
  difference (asked)
- GAMS_CGI WWW, a user hook (initsys.mod L175-176; maindrv.mod L50; solve.mod
  L44): the user's www_in.cgi would be included by the DD reader, www_out.cgi
  is never reached
- DATAGDXI YES (initmty.mod L489; setglobs.gms L21)
- POWERFLO set by the run file to a value that is not YES (init_ext.vda L134-135)
- IREAUXBAL set by the run file while POWERFLO is on (cal_ire.mod L30)
- VDA not set or not exactly YES in the run file (pp_qack.mod L213; uc_cap.mod
  L36; eqmain.mod L23), and XTQA with it
- an extension given as an argument of `$BATINCLUDE initmty.mod` (initmty.mod L473)
- an option set where `run_switches` did not read it (`src/run.jl`):
  in the run file behind a `$IF` or second on a dollar line; in an included
  file as a `$SETGLOBAL` only (a `$SET` there is gone when the file ends):
  settled by change 18, read as GAMS reads it ("Change 18 as built")
- a run file's own `$SET DSC YES` on a model without discrete data (found
  28 Dec 2026; DSC's pending line in `scripts/m15_controls.toml`): settled
  by change 18, refused with a message (init_ext.dsc L15-23)
- a name the source sets for itself with `$SETGLOBAL` alone and does not
  guard, set by the run file (17 names, one rule: the header of
  `scripts/m15_controls.toml`): OBMAC, INVLIF, DECLIF, CTST, RTS, CAL_RED,
  UPSCAPS, DFLBL, GG_WN, EXTEND, G2X6, SYSPREFIX, and with no effect on the
  model CL, PL, RL (QA log), PRF (listing), SEMICONT (setglobs.gms L341-374
  guards 14 others)

Criterion 1 names four classes; the script and the class file use five
(`internal` is the fifth, described in the first-pass section).

### Criteria

1. **Inventory, nothing ignored.** A script lists every control variable
   the TIMES source tests (`%NAME%` in a `$IF`, `$IFI` or `$SET` of a file a
   Phase 1 run includes). Each is in one of four classes, recorded in this
   file with its GAMS file and lines: translated; refused with a message
   that names the GAMS file; outside Phase 1 and refused (the list below);
   no effect on the model, the solve or the reports, with the reason. No
   control variable is unclassified, and none is read by GAMS and silently
   ignored by TIMES.jl. Every refusal left in `src/` is listed again, as in
   the M1.3 audit of 18 Nov 2026.
2. **Every option in the table is translated**, and every option the
   inventory adds to it (the table is a starting list), one GAMS file or
   family per commit, each citing its lines, and its refusal is removed.
3. **Each translated option matches GAMS on a crafted case**: layer 1
   (every set and parameter at each checkpoint, 1e-9), layer 2 (rows,
   columns, order, coefficients, right-hand sides and bounds, 1e-9) and
   layer 3 (objective at 1e-6, each optimum cross-evaluated in the other
   model), with REDUCE off and as run, from GAMS's input dump and from the
   DD files (`scripts/m13_gate.jl`, with `--from-dd --solve`). The options
   marked "none found" get a case too. A stepped case is checked per step.
4. **Options that read an earlier run** (restart points, FIXBOH and
   REG_FIXT; GDX_IREBND and GDX_IPRIC, and the base prices under ANNCOST
   LEV, are checked the same way at the M1.6 gate, criterion 11: plan-q26, James,
   27 Dec 2026). TIMES.jl writes and reads an Arrow
   dump folder where GAMS writes and reads a GDX file (m16-q7), so the
   files themselves are not compared. Checked in two ways: (a) fed GAMS's
   base solution, converted by the harness, the follow-up run's data and LP
   equal GAMS's follow-up run at 1e-9; (b) on TIMES.jl's own chain, base
   run then follow-up run, the follow-up objective equals GAMS's at 1e-6.
   The Arrow folder's layout is documented and has a round-trip test.
5. **Nothing else moves.** Every core-tier run and every crafted case still
   passes `scripts/m13_gate.jl` from its DD files, both variants; the LP of
   a run that uses none of the new options is identical. The milestone tier
   is run once on the merged stack (JRC-EU-TIMES-cli_ll: verdicts only).
6. **No suite model stops at a refusal** from its run file to the solve.
7. **CI** runs each new crafted case from its DD files to the model and the
   objective, on fixtures from open models only.
8. **Unreached branches are listed.** A branch of a translated file that no
   open case reaches is named in this file with its lines (as "What
   demo12_step reaches" does) and in `docs/discrepancies.md` (U-rows). It
   gets a crafted case wherever one can be made from demo12 data; a listing
   is enough only where it cannot, because the branch needs a refused
   feature or a private model (m15-g2).
9. **Records.** Discrepancies and known differences logged; the README's
   status and the "Not translated yet" list updated; the stage timings of
   the new cases logged against GAMS, with no figure from a CPLEX run in
   this repository.
10. **Private models.** TIM and OTAI runs are checked on the workstation and
    their results stay there.

### Not in this gate

- VALIDATE, PREP_ANS and INTEXT_ONLY: in Phase 1, before M1.7, but not in
  this gate (plan-q11a, q11b, 15 Dec 2026; this replaces m16-q5 of 27 Nov
  2026). BENCOST: stays refused (m16-q6).
- The mixed-integer parts of the DSC extension, the discrete unit
  commitment, ETL, %SOLMIP%: in Phase 1, before M1.7, but not in this gate
  (plan-q11a, 15 Dec 2026). TIMES-Micro, %DAMAGE% NLP and MACRO: after
  M1.7 (plan-q18, 15 Dec 2026). A run file's own SOLMIP YES is refused
  today only with gas grids or with PTDF data and DSC (the discrete
  features are refused on their data).
- A stepped run with STAGES, SPINES or SENSIS, with CLI, or with TM_HSX:
  with their extensions ("Flagged", above).
- %IREAUXBAL% without %POWERFLO%: stays refused (#149 d1). A run file's
  IREAUXBAL with POWERFLO on is not refused today (found by the inventory).
- The reports of any of these options, the report of a stepped run, and
  user-constraint marginals with VAR_UC not YES (par_uc.rpt): M1.6
  (`docs/m16-plan.md`). The options that read a report parameter of an
  earlier run (GDX_IREBND, GDX_IPRIC, the base prices under ANNCOST LEV)
  are checked once that parameter passes layer 4: those three checks are
  M1.6 gate criterion 11, not criteria of this gate (plan-q26, James,
  27 Dec 2026). They stay refused with their message until M1.6 changes
  11, 22 and 23 translate them.

### Decisions (James, 2 Dec 2026: all five yes, as recommended)

| # | Question | Decided |
| --- | --- | --- |
| m15-g1 | Are these the criteria of the M1.5 gate? Rule-level. | yes |
| m15-g2 | A branch no open case reaches: is "translated as written and listed" enough for the gate, or does each need a crafted case? | A crafted case wherever one can be made from demo12 data; listed where it cannot (it needs a refused feature or a private model). |
| m15-g3 | Restart points: parity as in criterion 4 (the follow-up run compared, not the saved file)? | yes |
| m15-g4 | Which are the "three M1.5 options that read report outputs"? | GDX_IREBND (PAR_IRE), GDX_IPRIC (PAR_IPRIC) and the base prices under ANNCOST LEV (REG_ACOST), as the source shows. These three wait for M1.6's report parameters; the rest of M1.5 does not. |
| m15-g5 | OBJ STD, MID_YEAR, DISCSHIFT and VARCOST LIN are read by the code but have no crafted case: add one each before the gate? | yes; one case may set several |

### The inventory (criterion 1): first pass, 2 Dec 2026

`scripts/m15_inventory.jl <TIMES source> [--md table.md] [--check]` scans
the TIMES source for control variables (`$SET`, `$SETGLOBAL`, `$SETLOCAL`,
`$IF SET NAME`, `%NAME%`), says where each is set, tested and read and
whether `src/` names it, and joins the classes of
`scripts/m15_controls.toml`. It needs no package and runs no model.
`--check` fails while any variable has no class, a candidate class or
something pending, or a `translated` or `refused` one is named nowhere in
`src/`. It fails today, as it should.

On v4.9.8 @ `7064680` it finds 235 control variables. The counts are
provisional:

| Class | Count | How |
| --- | --- | --- |
| internal, candidates | 74 | proposed by the script: in every file that uses the name, an unconditional `$SET` line stands above its first use, and no file tests it with `$IF SET`. Line order only (a `$GOTO` can skip a line): each is confirmed by hand in its file before it counts |
| outside | 25 | 15 proposed by the script (only files of MACRO, CLI, ECB, IER, ETL, ABS or ANSWER use them; eqobjann.tm counts as Phase 1); 10 by hand |
| translated | 19 | by hand, each with its GAMS lines. 6 of them have something pending: a value still refused (VAR_UC, STEPPED, RETIRE, TIMESED) or a report side in M1.6 (ANNCOST, DISCSHIFT). OBJ STD and DISCSHIFT are compared with GAMS on demo12_optstd (change 17), MID_YEAR and VARCOST LIN on TIMES-NZ and OTUS9r |
| refused | 12 | by hand: the M1.5 options and the stochastic switches |
| not classed yet | 105 | to do: macros the source sets in one file for another (SWS, VAR, TPULSE, CTST, ...), and the run options the table above does not have yet (SOLVEDA, DUMPSOL, SOLANS, RPT_OPT, RPT_FLOTS, RPT_TOP, SOLVE_NOW, DATAGDX, DEBUG, XTQA, SHARELAX, SHARETOL, TRIVINT, IREAUXBAL, MERGE, RUNTIMES, ...) |

The script reads names, not meaning: a class says what TIMES.jl does with
the variable, and each hand-made one is checked against the GAMS lines in
its note. A wrong `internal` would be an option TIMES.jl ignores without
saying so, which is what criterion 1 is there to catch. The 105 and the 74
candidates are settled before any new option is translated, so the table
of run options above is complete first.

### The inventory (criterion 1): second pass, 14 Dec 2026

Every control variable now has a class in `scripts/m15_controls.toml`. The
179 that the first pass left (105 without a class, 74 proposed by the
script) were each read twice in the TIMES source (v4.9.8 @ `7064680`) and in
`src/`, and a third time where the two readings disagreed. They were read,
not run: no GAMS run and no TIMES.jl run stands behind a class of this pass.
The 41 tables of the first pass are unchanged. A fresh reader's final check
of the file was then worked in (the fix round, the same day): 15 tables
changed, and the counts below are those after it.

`scripts/m15_inventory.jl` on that source, 235 control variables:

| Class | First pass | Second pass | Of them pending |
| --- | --- | --- | --- |
| translated | 19 | 43 | 33 |
| refused | 12 | 20 | 8 |
| outside | 25 | 32 (17 with a table; 15 still classed by the script from the file extension, not read by hand) | 5 |
| none | 0 | 2 | 1 |
| internal | 74, all candidates | 138, no candidate | 28 |
| not classed | 105 | 0 | |

`--check` still fails, as it should (exit code 1, 88 lines to settle): 75
tables have something pending, and 13 names classed translated or refused
are not named in `src/` yet (BENCOST, DUMPSOL, ERR_ABORT, GAMS_CGI, MAXSOW,
MERGE, OBMAC, PUNITS, RPT_FLOTS, RPT_TOP, SOLANS, SOLVEDA, SOLVE_NOW). Since change 27
BENCOST, DUMPSOL, SOLANS and SOLVEDA are named there.

**Gaps.** 35 pending lines carry "gap:": GAMS reads something of the
variable that TIMES.jl neither translates nor refuses today. The class in
the file is the one the variable should end with; for ERR_ABORT, where that
is James's choice, it is what TIMES.jl does today. None was shown by a run.
The count and the last column are those of 14 Dec 2026, but for the first
row (closed by change 18), the rows DAMAGE NO and SOLVE_NOW NO (closed by
changes 9 and 10), the row on VDA and GAMS_CGI WWW. Change 8 refuses the
other rows since, except the last (the reports, M1.6). On 1 Jan 2027
`--check` has 55 lines to settle.

| What a run file can do | GAMS lines | What changes in GAMS | TIMES.jl today |
| --- | --- | --- | --- |
| Set an option in a form `run_switches` does not read: in the run file behind a `$IF` or second on a dollar line; in an included file as a `$SETGLOBAL` only (a `$SET` there is gone when the file ends: readbprice.mod L23 with maindrv.mod L30; initmty.vda L21 with setglobs.gms L356-357). The other way round, `run_switches` reads a `$SETLOCAL` line of the run file, which the files it includes do not see (G62). Found on BOTIME; it holds for every option the translated code reads through `gswitch` | initsys.mod L35; ppmain.mod L215, L221 | the model | closed by change 18: the translated code reads the table the DD reader compiled (`maindrv_switches`, `src/dd/controls.jl`) |
| DAMAGE NO | eqdamage.mod L73, L75; mod_equa.mod L209-210 | the model: no EQ_DAMAGE, EQ_OBJDAM or VAR_DAM bounds, the damage term out of the objective | closed: translated in change 9; crafted case demo12_damno, layers 1 to 3 pass |
| MIXLP, NONLP | solve.mod L24-25, L32, L37 | the solve: `USING MIP` or `NLP` | an LP, no message |
| SOLMIP YES on a model without discrete data | solve.mod L31; prepret.dsc L45 | the solve: `USING MIP` | an LP, no message |
| MERGE YES | maindrv.mod L83, L112-113; spoint.mod L36 | the MODEL statement and the solve file (solve.mrg, not in the source) | not read |
| SOLVE_NOW NO | solve.mod L22; maindrv.mod L114 | no solve, no reports | closed: translated in change 10; `run_model` ends after the model is generated; crafted case demo12_solvenow |
| ERR_ABORT NO, a user switch in the source's own words | initsys.mod L160-162, L173-174; err_stat.mod L47, L65, L69 | GAMS does not abort after a compile or execution error and goes on to the reports after a solve that is not optimal | behaves as under YES: stops or returns not ok. Class translated (the YES side); refusing NO or a known difference is a question for James |
| GAMS_CGI WWW, a user hook in the source's own words | initsys.mod L175-176; maindrv.mod L50; solve.mod L44 | two files of the user's are included: www_in.cgi before the preprocessing, www_out.cgi after the solve | refused since change 8 (`controls_unported`, `src/dd/controls.jl`). Class refused |
| DATAGDXI YES | initmty.mod L489; setglobs.gms L21 | a second GAMS run with INTEXT_ONLY; DATAGDX YES | no message, no second run; the DATAGDX YES it sets is missed in `src/prep/preppm.jl` and `src/prep/qalog.jl` when the run file has no DATAGDX line |
| POWERFLO set to anything but YES on a model with grid data | init_ext.vda L134-135 | the model: powerflo.vda left out | YES written over it |
| IREAUXBAL set while POWERFLO is on | cal_ire.mod L30; powerflo.vda L221 | the model: the run's text in EQ_COMBAL and EQ_PEAK | powerflo's terms, no message |
| No VDA line (with XTQA or DEBUG YES); VDA `Yes`; VDA any other value | pp_qack.mod L213; uc_cap.mod L36; eqmain.mod L23 | the QA log; the ONLINE term of the RS user constraints; the VDA declarations | no VDA line: closed by change 18, the QA checks run as in GAMS (crafted case demo12_qavda); VDA `Yes` or any other value: refused since change 8 |
| An extension as an argument of `$BATINCLUDE initmty.mod` (ECB, STC) | initmty.mod L473; ppm_ext.ecb L16; initmty.stc L10 | the model: the extension is loaded | not seen: no refusal |
| Set a name the source sets for itself with `$SETGLOBAL` alone and does not guard (17 names, one rule, below) | initmty.mod L20-22, L367, L417, L426-430, L458-473; eqobjinv.mod L23-24; timslice.mod L31, L33; pp_reduce.red L13, L59; coef_ext.vda L30; gasgrids.vda L10; mod_vars.dsc L13; setglobs.gms L316-317 (L341-374 guard 14 other names) | the model or the data: OBMAC, INVLIF, DECLIF, CTST, RTS, CAL_RED, UPSCAPS, DFLBL, GG_WN, EXTEND; the domain filter and the QA log: G2X6; the system labels: SYSPREFIX; only the QA log: CL, PL, RL; only the listing: PRF; nothing in a model TIMES.jl accepts: SEMICONT | the source's value as a constant, no message |
| PUNITS YES; RPT_TOP YES; SOLVEDA 1 set by the run file | solsetv.v3 L183-192, L204-210; rptlite.rpt L10 | the reports only (SOLVEDA 1 with SPINES also the model: recurrin.stc L96, L163) | no report yet; `docs/m16-plan.md` names none of the three |

**One rule for the unguarded names** (the row before last; it is in the
header of the class file). GAMS stops a run file that has set one of 14 of
the source's own names (setglobs.gms L341-374). Every other name the source
sets with `$SETGLOBAL` alone is open to a run file, by G62: the run file's
own `$SET` hides the source's global in every file the run file includes,
and a `$SETGLOBAL` in the run file or a DD file after initmty.mod replaces a
global that initmty.mod has set (DFLBL, EXTEND, PRF, SYSPREFIX, G2X6, OBMAC;
and CTST, which the guard of setglobs.gms L367-369 saves and puts back while it
stops a `$SET`). Each such name with a read that a run TIMES.jl accepts
compiles carries "gap:", however small the effect; its pending line names
the GAMS lines, the constant in `src/` and what changes. Before the fix
round five of them carried it; now all 17 do (16 internal and OBMAC,
refused). One decision closes them all: the DD reader stops when a run file
or a DD file sets one of them. EWISPINE, WITSPINE, VAS and SWD are set the
same way but stay clean: their global is read only under STAGES or SPINES,
which are refused (in a deterministic run VAS and SWD come from a `$SET` of
the source nearer than the run file: equ_ext.vda L73, maindrv.mod L67). A
`$SET` inside an included DD file reaches none of the group. All of it is read from the source and G62, not run.

**To confirm.** MAXSOW (translated): confirmed by demo12_optsow (change 17), which
sets it: ALLSOW and the label order are GAMS's, and layers 1 to 3 pass. SYSPREFIX (internal): what a run file's own value does in a GAMS
run, and whether the TIMES documentation offers it as a user control.

**Report options** (BENCOST, DUMPSOL, SOLANS: refused; RPT_FLOTS, RPT_OPT:
translated; SUPZERO: none) are pending on M1.6 changes 4, 12 and 18, where
`docs/m16-plan.md` already has them. BENCOST, DUMPSOL and SOLANS are refused since M1.5
change 27.

**What the script does not see.** `$SETARGS` and `$SETNAMES` as a set (X1,
X2, P1 to P4, TMP); `SET%4 V VAR` (V); arguments of `$BATINCLUDE`, so the
argument route of initmty.mod L473 is in no row; the locals main_ext.mod
L19-21 set under the name of each extension it loads (`$IF NOT SETLOCAL %1`,
`$SETLOCAL %1 YES`: local to main_ext.mod and never read as `%NAME%`, so
harmless, and in no row). It reads `set by` in a
quoted message as a set of BY (setglobs.gms L340) and the GAMS statement
`SET ITEM` behind a `$IF` as a set of ITEM (initsys.mod L38); both have a
table that says so.

### Evidence

None yet. A table of criterion, evidence and result is added here at the
close-out, as in `docs/m13-plan.md` and `docs/m14-plan.md`.
