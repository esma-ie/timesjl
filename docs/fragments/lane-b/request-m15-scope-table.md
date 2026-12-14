kind: request
target: docs/m15-plan.md
---
The inventory's second pass (14 Dec 2026, `scripts/m15_controls.toml`) found
run options that the table "Scope: the run options" of the Gate section does
not have. Criterion 2 says the table is a starting list and takes what the
inventory adds. Which of them enter the M1.5 gate is James's decision (the
question in lane B's handoff note); until he answers, please add them to the
table as "found by the inventory, 14 Dec 2026", with these states.

Read by the translated code, never compared with GAMS as set by a run file
(no crafted case; criterion 3 asks one for an option that has none):

- BOTIME, EOTIME (initsys.mod L35-43; ppmain.mod L215, L221; bnd_cum.mod L13-34)
- CUCSCAL, CUFSCAL (eqmain.mod L16-17)
- DEF_IEBD (preppm.mod L55; prepparm.gms L26)
- TRIVINT at a value other than 6 (coef_csv.mod L21, L33)
- SHARELAX, SHARETOL (pp_qafs.mod L41-100)
- DEBUG YES (pp_qack.mod L212), RUNTIMES (initsys.mod L17-19), GDXPATH (initmty.mod L415-416)
- MAXSOW (initsys.mod L38, L107-108): followed by the DD reader as text only
- DATAGDX YES is in every crafted run file; its GDX loading branch
  (initmty.mod L492-506) stays refused, but the stop does not name the feature

Read by GAMS, neither translated nor refused in `src/` today:

- DAMAGE NO (eqdamage.mod L73, L75; mod_equa.mod L209-210)
- MIXLP, NONLP (solve.mod L24-25, L32), SOLMIP YES without discrete data (solve.mod L31)
- MERGE YES (maindrv.mod L83, L112-113)
- SOLVE_NOW NO (solve.mod L22; maindrv.mod L114)
- ERR_ABORT NO, a user switch in the source's own words (initsys.mod L160-162,
  L173-174; err_stat.mod L47, L65, L69): to refuse, or a known difference;
  a question for James
- GAMS_CGI WWW, a user hook (initsys.mod L175-176; maindrv.mod L50; solve.mod
  L44): the user's www_in.cgi would be included by the DD reader, www_out.cgi
  is never reached
- DATAGDXI YES (initmty.mod L489; setglobs.gms L21)
- POWERFLO set by the run file to a value that is not YES (init_ext.vda L134-135)
- IREAUXBAL set by the run file while POWERFLO is on (cal_ire.mod L30)
- VDA not set or not exactly YES in the run file (pp_qack.mod L213; uc_cap.mod L36; eqmain.mod L23), and XTQA with it
- an extension given as an argument of `$BATINCLUDE initmty.mod` (initmty.mod L473)
- an option set where `run_switches` does not read it (`src/run.jl` L79-87):
  in the run file behind a `$IF` or second on a dollar line; in an included
  file as a `$SETGLOBAL` only (a `$SET` there is gone when the file ends)
- a name the source sets for itself with `$SETGLOBAL` alone and does not
  guard, set by the run file (17 names, one rule: the header of
  `scripts/m15_controls.toml`): OBMAC, INVLIF, DECLIF, CTST, RTS, CAL_RED,
  UPSCAPS, DFLBL, GG_WN, EXTEND, G2X6, SYSPREFIX, and with no effect on the
  model CL, PL, RL (QA log), PRF (listing), SEMICONT (setglobs.gms L341-374
  guards 14 others)

In "Not in this gate", two lines could be made exact: a run file's own
SOLMIP YES is refused today only with gas grids or with PTDF data and DSC
(the discrete features are refused on their data), and "%IREAUXBAL% without
%POWERFLO%" leaves a run file's IREAUXBAL with POWERFLO on unrefused.

Criterion 1 names four classes; the script and the class file use five
(`internal` is the fifth, described in the first-pass section). The section
"The inventory (criterion 1): first pass, 2 Dec 2026" keeps its counts as
the record of that day; the as-built fragment of this lane adds the second
pass before "### Evidence".
