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
MERGE, OBMAC, PUNITS, RPT_FLOTS, RPT_TOP, SOLANS, SOLVEDA, SOLVE_NOW).

**Gaps.** 35 pending lines carry "gap:": GAMS reads something of the
variable that TIMES.jl neither translates nor refuses today. The class in
the file is the one the variable should end with; for ERR_ABORT, where that
is James's choice, it is what TIMES.jl does today. None was shown by a run.

| What a run file can do | GAMS lines | What changes in GAMS | TIMES.jl today |
| --- | --- | --- | --- |
| Set an option in a form `run_switches` does not read: in the run file behind a `$IF` or second on a dollar line; in an included file as a `$SETGLOBAL` only (a `$SET` there is gone when the file ends: readbprice.mod L23 with maindrv.mod L30; initmty.vda L21 with setglobs.gms L356-357). The other way round, `run_switches` reads a `$SETLOCAL` line of the run file, which the files it includes do not see (G62). Found on BOTIME; it holds for every option the translated code reads through `gswitch` | initsys.mod L35; ppmain.mod L215, L221 | the model | the DD reader follows GAMS, the translated code takes the default (`src/run.jl` L79-87, L225) |
| DAMAGE NO | eqdamage.mod L73, L75; mod_equa.mod L209-210 | the model: no EQ_DAMAGE, EQ_OBJDAM or VAR_DAM bounds, the damage term out of the objective | built as if DAMAGE were not set |
| MIXLP, NONLP | solve.mod L24-25, L32, L37 | the solve: `USING MIP` or `NLP` | an LP, no message |
| SOLMIP YES on a model without discrete data | solve.mod L31; prepret.dsc L45 | the solve: `USING MIP` | an LP, no message |
| MERGE YES | maindrv.mod L83, L112-113; spoint.mod L36 | the MODEL statement and the solve file (solve.mrg, not in the source) | not read |
| SOLVE_NOW NO | solve.mod L22; maindrv.mod L114 | no solve, no reports | solved unless `run_model` is called with `solve=false` |
| ERR_ABORT NO, a user switch in the source's own words | initsys.mod L160-162, L173-174; err_stat.mod L47, L65, L69 | GAMS does not abort after a compile or execution error and goes on to the reports after a solve that is not optimal | behaves as under YES: stops or returns not ok. Class translated (the YES side); refusing NO or a known difference is a question for James |
| GAMS_CGI WWW, a user hook in the source's own words | initsys.mod L175-176; maindrv.mod L50; solve.mod L44 | two files of the user's are included: www_in.cgi before the preprocessing, www_out.cgi after the solve | neither translated nor refused: the DD reader would include www_in.cgi and never reach www_out.cgi, since `run_model` compiles with SOLVE_NOW NO (`src/run.jl` L211-217; solve.mod L22). Class refused |
| DATAGDXI YES | initmty.mod L489; setglobs.gms L21 | a second GAMS run with INTEXT_ONLY; DATAGDX YES | no message, no second run; the DATAGDX YES it sets is missed in `src/prep/preppm.jl` and `src/prep/qalog.jl` when the run file has no DATAGDX line |
| POWERFLO set to anything but YES on a model with grid data | init_ext.vda L134-135 | the model: powerflo.vda left out | YES written over it |
| IREAUXBAL set while POWERFLO is on | cal_ire.mod L30; powerflo.vda L221 | the model: the run's text in EQ_COMBAL and EQ_PEAK | powerflo's terms, no message |
| No VDA line (with XTQA or DEBUG YES); VDA `Yes`; VDA any other value | pp_qack.mod L213; uc_cap.mod L36; eqmain.mod L23 | the QA log; the ONLINE term of the RS user constraints; the VDA declarations | the QA checks skipped; as if YES |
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

**To confirm.** MAXSOW (translated): the DD reader follows initsys.mod
L37-38 and L107-108 as text, but no case sets it, so nothing was compared
with GAMS. SYSPREFIX (internal): what a run file's own value does in a GAMS
run, and whether the TIMES documentation offers it as a user control.

**Report options** (BENCOST, DUMPSOL, SOLANS: refused; RPT_FLOTS, RPT_OPT:
translated; SUPZERO: none) are pending on M1.6 changes 4, 12 and 18, where
`docs/m16-plan.md` already has them.

**What the script does not see.** `$SETARGS` and `$SETNAMES` as a set (X1,
X2, P1 to P4, TMP); `SET%4 V VAR` (V); arguments of `$BATINCLUDE`, so the
argument route of initmty.mod L473 is in no row; the locals main_ext.mod
L19-21 set under the name of each extension it loads (`$IF NOT SETLOCAL %1`,
`$SETLOCAL %1 YES`: local to main_ext.mod and never read as `%NAME%`, so
harmless, and in no row). It reads `set by` in a
quoted message as a set of BY (setglobs.gms L340) and the GAMS statement
`SET ITEM` behind a `$IF` as a set of ITEM (initsys.mod L38); both have a
table that says so.
