kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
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
