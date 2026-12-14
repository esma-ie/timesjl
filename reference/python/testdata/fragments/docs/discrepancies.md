# Discrepancies

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

Places where the TIMES GAMS code (v4.9.8, `7064680`; v4.9.7, `d9a6a25`, for
the entries before 28 Nov 2026) and the TIMES
Documentation disagree. The GAMS code is authoritative; each entry is
reported to ETSAP.

The findings concern the GAMS code and stand on their own. Some were first
seen on reference runs of models without an open licence, which are not
published (`docs/test-models.md`); entries say "no open-model check yet"
until an open model reaches the same code.

| # | GAMS source | Documentation | Difference | Found in | Reported |
| --- | --- | --- | --- | --- | --- |
| D4 | `eqptrans.mod` L19-21 | Part II §6.3.34, domain | Part II generates EQ_PTRANS for `rp_flo(r,p)`. GAMS requires `RP_STD(R,P)` (no trade or storage processes; L20 "all STG excluded"), a `RPCC_FFUNC(R,P,cg1,cg2)` tuple, and at least one `COEF_PTRAN(R,V,P,cg1,C,cg2,TS)` with `RPC(R,P,C)` and `RS_TREE(R,S,TS)`. | M1.1 EQ_PTRANS | no |
| D46 | `timslice.mod` L113-121 | Part II does not describe RJ_SL, RS_UP, JS or JS_CCL (the cycles used by the ramping and start-up equations); not searched further | JS(J,S) (L119, `OPTION JS < RS_UP`) has no region index, so L121 `JS_CCL(R,JS(J,S)) = MAX(1/G_YRFR(R,S),365/TS_CYCLE(R,S))` runs over every region R and every slice S that any region has in a cycle. When the regions have different timeslice trees, a slice of one region reaches the other, where G_YRFR(R,S) is 0, and GAMS stops with "division by zero" (an execution error; the run ends with "ERRORS IN GAMS EXECUTION"). It only runs with ramping or start-up data (L110: CARD(RP_UPR)+CARD(RP_UPT)). Seen with GAMS 54.6.1 on 19 Nov 2026: demo12_disp and demo12_uc with demo12_tsoff's second tree in REG1 only (AD and AN reach REG2). The crafted cases demo12_tsoff_disp and demo12_tsoff_uc therefore give REG2 the same tree (tsoff2.dd). A likely fault of v4.9.7 (the statement wants JS_CCL(R,J,S) only where RS_UP(R,S,J,...) holds). TIMES.jl follows the code: it stops there too, with an error naming the line (`timslice.jl`, "timslice.mod L121: division by zero"); with the same trees in every region both run | M1.3 change 67, demo12_tsoff_disp and demo12_tsoff_uc | not yet; approved by James, 21 Nov 2026 (#176 d2), to go with the other reports |
| D47 | `prepret.dsc` L107 (v4.9.8) | Part II §6.3.36, EQL_SCAP: the cumulative activity is divided by PRC_CAPACT(r,p) × NCAP_OLIFE(r,v,p) (text of the PDF searched 28 Nov 2026) | Since v4.9.8 the code divides by `PRC_CAPACT(R,P)` and `MAX(1,NCAP_OLIFE(RTP))` (Version.log 4.9.8: "divide by zero prevention"), so an operating life under one year counts as one year; v4.9.7 divided by NCAP_OLIFE as the documentation has it. The two agree for NCAP_OLIFE of 1 or more. TIMES.jl follows the v4.9.8 code (`eq_scap!`, `src/ext/dsc/prepret.jl`). | The v4.9.8 diff, 28 Nov 2026; the crafted case demo12_v498 (NCAP_OLIFE 0.5), matrix against GAMS v4.9.8 | no |

## Unconfirmed behaviour

Behaviour that could not be confirmed from the source and awaits a
reference run.

| # | Area | Question | How it will be settled |
| --- | --- | --- | --- |
| U7 | Stepped runs, bounds | Branches of the bounds of a step that no open stepped case reaches (M1.5 change 3; list in docs/m15-plan.md, "Change 3 as built"; demo12_step2 reaches the CAP_BND, VAR_CUMCOM and slack rows since, "Change 5 as built"). demo12_step3 reaches the fixes of VAR_SIN, VAR_SOUT, VAR_UPS, VAR_UPT, VAR_UDP, VAR_SCAP and VAR_BLND and RVPRL since ("Change 7 as built"), and settles the one that looked unintended, the blending fix of solve.stp L281 that no statement lifts: GAMS keeps it (D43). Still open: the copy-backs of L177, L180-181 and L186-189 (REG_FIXT); L178-179 (a user constraint summed over the regions with a UC_CAP coefficient); EQE_UCRS; the fixes at zero of the storage flows of pending periods (L271-272), which show in no LP. Translated as written. | A crafted case for L178-179 and for EQE_UCRS (TODO, a later release); the REG_FIXT branches with the restart points (M1.5 part 2). |
| U8 | EQ_ACTFLO, a zero coefficient | eqactflo.mod L25-29 divides the flow terms by PRC_ACTFLO(R,V,P,C). With an infinite PRC_ACTFLO the coefficient is exactly zero. From M1.3 change 73 on, TIMES.jl adds every term of the row through `addterm!` (`src/model/equations.jl`), which skips a term whose coefficient is exactly zero, so the VAR_FLO or VAR_IRE column is not created from this row; before, the term was added with coefficient 0. Whether GAMS keeps such a column in the LP it generates is not confirmed. No suite or crafted case has an infinite PRC_ACTFLO, so no LP differs (the full test suite passes unchanged). Accepted by James on 27 Nov 2026 (#207 d1). | A crafted case with PRC_ACTFLO = INF, if a model ever needs it: the CONVERT export shows whether GAMS has the column. |

## Settled

| # | Area | Question | Answer (GAMS 54.6.0 demo system, 18 Oct 2026) |
| --- | --- | --- | --- |
| U4 | Scope | Does `DSCAUTO YES` add DSC rows/columns without discrete-capacity data? | No. With `DSCAUTO YES` and no discrete-capacity data: no `*DSC*` equation or variable family in the DictMap and no populated DSC symbol in the final dump. TIMES_Demo demo12 has no NCAP_DISC or NCAP_SEMI data, so it does not depend on DSC. |

## GAMS semantics confirmed

Language behaviour the translation relies on, each checked with a minimal
program on GAMS 54.6.0 (PyPI demo system), 20 Oct 2026.

| # | Behaviour | Used in |
| --- | --- | --- |
| G4 | `power(0,0) = 1`. | `eqcapact.mod` L50 for storage processes. |
| G63 | `$GOTO`, `$LABEL` and `$EOLCOM`, GAMS 54.6.1 (20 Nov 2026, small files with `$log`): `$GOTO name` goes to the first line from the top of the file that is `$LABEL name`, with `%...%` in the label substituted (`$label %P1%` is found as Y when P1 is Y); a label further down with the same name is not reached. The dollar commands after the label's name run, both when the line is reached in order and after a jump to it (`$label X shift`). `$EOLCOM` takes one marker and the rest of the line runs. TIMES relies on all three in solsysd.v3 L7-14, which rptlite.rpt L12-13 call (the report writer, compiled under SENSIS by solve.stc L7); no other TIMES file has a substituted label, a label name twice, or commands after a label on a translated path. | `ginclude!`, `gdollar!` (`src/dd/compile.jl`; M1.3 change 70); `test/unit/test_ddsource.jl` ("$GOTO and $LABEL, G63"); demo12_sensis. |

Also found: `AFS` (`eqcapact.mod` L18) is cleared after the solve
(`solsetv.v3` L203), so it cannot be compared with a dump; the generated
CAPACT rows check it instead.

## Harness notes

- `initmty.mod` L448 sets `VAR_UC YES` when the GAMS licence level is 2 (demo or community licence). A run file that does not set VAR_UC therefore generates the slack form of the user constraints (EQE_UC* = VAR_UC*) under the demo licence and the typed form (EQ(l)_UC* with the right-hand side) under a full licence. demo12 sets `VAR_UC YES`, so its references agree under either licence; for other models, compare references from the same kind of licence.
- A label byte that is not valid UTF-8 is stored in the dumps as the four characters `\xNN` (rptlite.rpt L53, `SET PASTCV / '0','¤' /` with the Latin-1 byte 0xA4: the label `\xa4` in the input dump of demo12_sensis). The DD reader reads TIMES's files the same way (`gread`, `src/dd/compile.jl`; M1.3 change 70).
- The pre-solve run of a SENSIS run (harness 0.3.7, 20 Nov 2026): SENSIS sets STAGES to `Yes` (maindrv.mod L34), so maindrv.mod L110 takes solve.stc, whose L7 (`$IF NOT %STAGES%==YES`, case-exact) compiles rptlite.rpt. With SOLVE_NOW NO no SOLVE statement is compiled (solve.mod L22), the report's solution levels are never assigned, and GAMS stops on error 141 before any checkpoint. The harness puts `$ONIMPLICITASSIGN` before maindrv.mod in that run only (`runfile.py` `patch_run`); it turns off that check and nothing else. The solve runs are not changed.
