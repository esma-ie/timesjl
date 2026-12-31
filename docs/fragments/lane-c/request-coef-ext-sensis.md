kind: request
target: docs/m12-plan.md
---
A follow-up change, outside lane C's paths (found by the second reader of
M1.3 change 72; the managing session numbers it).

`src/coef/coef_ext.jl` L385 translates coef_ext.vda L75,
`$IFI NOT %SENSIS%==YES OPTION CLEAR=RPCG_PTRAN;`, with the SENSIS switch as
the run file wrote it. GAMS reads it after maindrv.mod L33-36 (v4.9.8):
L36, `$IF %STAGES% == YES $SET SENSIS 'NO'`, sets SENSIS to NO whenever
%STAGES% is exactly YES by then, which is so in a STAGES or SPINES run (L33,
L35), also when the run file sets SENSIS YES beside one of them. In a run
with SENSIS alone %STAGES% is `Yes` (L34), L36 does not fire and SENSIS stays
as written, so the case-blind `$IFI` holds.

So the test should be: SENSIS is YES in any case and `stages_stc(tm)` is not
exactly "YES" (src/ext/stc/recurrin.jl). `sensis_stc` (src/ext/stc/stages.jl)
is the case-exact form of the same thing, for stages.stc L16 and L220 (`$IF`);
coef_ext.vda L75 uses `$IFI`, so it needs the case-blind one. Today the two
readings differ only for a run file that sets SENSIS YES together with
STAGES YES or SPINES YES: GAMS clears RPCG_PTRAN there, TIMES.jl keeps it.
No crafted case does that. Check: a unit test of the three switch
combinations on a demo12 state at ppm.
