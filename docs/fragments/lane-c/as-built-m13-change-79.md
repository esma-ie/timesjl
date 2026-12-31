kind: as-built
target: docs/m13-plan.md
before: ### Time
---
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
  (`run_switches`); double quotes are not. What GAMS does with a quoted
  value was not run (U42). `stages_stc` drops quotes from SPINES and
  STAGES, as it did.
- L36 is the only line of TIMES v4.9.8 that sets SENSIS, and it comes
  before coef_ext.vda (maindrv.mod L72 coefmain, L73 main_ext.mod
  coef_ext). RPCG_PTRAN is filled in preprocessing; nothing between the
  ppm checkpoint and L75 adds to it.

Check (host w1, Ubuntu): `test/unit/test_m13_coef_ext_sensis.jl`, 16 switch
combinations on the demo12 ppm state with one RPCG_PTRAN record put in by
hand; with the old read the three with SENSIS and SPINES fail. The expected
values are the lines as read, not a GAMS run. Every run compiles L75, but
no reference can show the change: RPCG_PTRAN has no record at the prelv,
ppm, coef or presolve checkpoint of demo12_sensis, demo12_spines,
demo12_tradeoff and the five demo12_stc cases, both variants, and none
sets SENSIS beside SPINES.
