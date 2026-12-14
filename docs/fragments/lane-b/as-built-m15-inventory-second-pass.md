kind: as-built
target: docs/m15-plan.md
before: ### Evidence
---
### The inventory (criterion 1): second pass, 14 Dec 2026

Every control variable now has a class in `scripts/m15_controls.toml`. The
179 that the first pass left (105 without a class, 74 proposed by the
script) were each read twice in the TIMES source (v4.9.8 @ `7064680`) and in
`src/`, and a third time where the two readings disagreed. They were read,
not run: no GAMS run and no TIMES.jl run stands behind a class of this pass.
The 41 tables of the first pass are unchanged.

`scripts/m15_inventory.jl` on that source, 235 control variables:

| Class | First pass | Second pass | Of them pending |
| --- | --- | --- | --- |
| translated | 19 | 42 | 32 |
| refused | 12 | 19 | 7 |
| outside | 25 | 32 (17 with a table; 15 still classed by the script from the file extension, not read by hand) | 5 |
| none | 0 | 4 | 2 |
| internal | 74, all candidates | 138, no candidate | 17 |
| not classed | 105 | 0 | |

`--check` still fails, as it should: 63 tables have something pending, and
11 names classed translated or refused are not named in `src/` yet (BENCOST,
DUMPSOL, MAXSOW, MERGE, OBMAC, PUNITS, RPT_FLOTS, RPT_TOP, SOLANS, SOLVEDA,
SOLVE_NOW).

**Gaps.** 23 pending lines carry "gap:": GAMS reads something of the
variable that TIMES.jl neither translates nor refuses today. The class in
the file is the one the variable should end with. None was shown by a run.

| What a run file can do | GAMS lines | What changes in GAMS | TIMES.jl today |
| --- | --- | --- | --- |
| Set an option in a form `run_switches` does not read (behind a `$IF`, second on a dollar line, in a DD file or an include). Found on BOTIME; it holds for every option the translated code reads through `gswitch` | initsys.mod L35; ppmain.mod L215, L221 | the model | the DD reader follows GAMS, the translated code takes the default (`src/run.jl` L79-87, L225) |
| DAMAGE NO | eqdamage.mod L73, L75; mod_equa.mod L209-210 | the model: no EQ_DAMAGE, EQ_OBJDAM or VAR_DAM bounds, the damage term out of the objective | built as if DAMAGE were not set |
| MIXLP, NONLP | solve.mod L24-25, L32, L37 | the solve: `USING MIP` or `NLP` | an LP, no message |
| SOLMIP YES on a model without discrete data | solve.mod L31; prepret.dsc L45 | the solve: `USING MIP` | an LP, no message |
| MERGE YES | maindrv.mod L83, L112-113; spoint.mod L36 | the MODEL statement and the solve file (solve.mrg, not in the source) | not read |
| SOLVE_NOW NO | solve.mod L22; maindrv.mod L114 | no solve, no reports | solved unless `run_model` is called with `solve=false` |
| ERR_ABORT NO | err_stat.mod L47, L65 | GAMS goes on after a solve that is not optimal | stops or returns not ok |
| DATAGDXI YES | initmty.mod L489; setglobs.gms L21 | a second GAMS run with INTEXT_ONLY; DATAGDX YES | no message, no second run; the DATAGDX YES it sets is missed in `src/prep/preppm.jl` and `src/prep/qalog.jl` when the run file has no DATAGDX line |
| POWERFLO set to anything but YES on a model with grid data | init_ext.vda L134-135 | the model: powerflo.vda left out | YES written over it |
| IREAUXBAL set while POWERFLO is on | cal_ire.mod L30; powerflo.vda L221 | the model: the run's text in EQ_COMBAL and EQ_PEAK | powerflo's terms, no message |
| No VDA line (with XTQA or DEBUG YES); VDA `Yes`; VDA any other value | pp_qack.mod L213; uc_cap.mod L36; eqmain.mod L23 | the QA log; the ONLINE term of the RS user constraints; the VDA declarations | the QA checks skipped; as if YES |
| An extension as an argument of `$BATINCLUDE initmty.mod` (ECB, STC) | initmty.mod L473; ppm_ext.ecb L16; initmty.stc L10 | the model: the extension is loaded | not seen: no refusal |
| A name the source sets for itself and does not guard: OBMAC, INVLIF, GG_WN, G2X6, SYSPREFIX | initmty.mod L20-22, L417; eqobjinv.mod L23; gasgrids.vda L10 (setglobs.gms L337-374 guards 14 other names) | the model (OBMAC, INVLIF, GG_WN), the domain filter and the QA log (G2X6), the system labels (SYSPREFIX) | the source's value, no message |
| PUNITS YES; RPT_TOP YES; SOLVEDA 1 set by the run file | solsetv.v3 L183-192, L204-210; rptlite.rpt L10 | the reports only (SOLVEDA 1 with SPINES also the model: recurrin.stc L96, L163) | no report yet; `docs/m16-plan.md` names none of the three |

The same unguarded route as in the row before last holds for other names
classed `internal` whose readers did not count it as a gap (CAL_RED, CL,
DECLIF, DFLBL, PL, PRF, RL, RTS, SEMICONT, UPSCAPS; CTST by a `$SETGLOBAL`
between initmty.mod and maindrv.mod). One rule for the group would close
all of them.

**To confirm.** MAXSOW (translated): the DD reader follows initsys.mod
L37-38 and L107-108 as text, but no case sets it, so nothing was compared
with GAMS. SYSPREFIX (internal): what a run file's own value does in a GAMS
run, and whether the TIMES documentation offers it as a user control.

**Report options** (BENCOST, DUMPSOL, SOLANS: refused; RPT_FLOTS, RPT_OPT:
translated; SUPZERO: none) are pending on M1.6 changes 4, 12 and 18, where
`docs/m16-plan.md` already has them.

**What the script does not see.** `$SETARGS` and `$SETNAMES` as a set (X1,
X2, P1 to P4, TMP); `SET%4 V VAR` (V); arguments of `$BATINCLUDE`, so the
argument route of initmty.mod L473 is in no row. It reads `set by` in a
quoted message as a set of BY (setglobs.gms L340) and the GAMS statement
`SET ITEM` behind a `$IF` as a set of ITEM (initsys.mod L38); both have a
table that says so.
