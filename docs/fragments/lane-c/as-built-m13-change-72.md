kind: as-built
target: docs/m13-plan.md
before: ### Time
---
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
  SUPERYR.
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
record at year '0' leave the last year's value (G91).

Not in the lane's commit: the call. `stages_stc!` is reached from the
coefficient stage, at the top of `coef_cpt!` in place of coefmain.mod L11,
and `coef_cpt_unported` loses its STAGES line; `src/coef/coef_cpt.jl` is not
the lane's file, so that change (four lines added, one removed) is claimed in the handoff. A
STAGES run stays refused at init_ext.vda L133 and in the model until
change 74.

Check (host w1, Ubuntu; v4.9.8 references made under Windows). Layer 1 at
the coef checkpoint from GAMS's ppm dump, on demo12_stc, stc3, stcmx,
stclam, stcext, tradeoff, spines and sensis, reduce_off and as_run: the 50
symbols the two files leave changed, straight after `stages_stc!`: PASS;
with the call in `coef_cpt!` applied, every set and parameter of the
ppm -> coef segment (1,012 to 1,016 a run): PASS, none differs. From the
input fixtures through TIMES.jl's own steps, demo12_stc, stc3 and tradeoff
pass on the same symbols against the as_run coef dump; demo12_stcmx stops
at ppm_ext.vda L76-83 as before (change 71b). Unit tests
(`test/unit/test_stc_stages.jl`, CI): GAMS's coef values on demo12_stc,
stc3, tradeoff and sensis from their input fixtures and on demo12_stcmx
without its S_FLO_FUNC record; the branches no crafted case reaches on
states set by hand (U25). L214-232 (RTP_FFCS from S_FLO_FUNC) has no test in
CI until change 71b lets demo12_stcmx reach ppm: it is checked by the
reference run only (demo12_stcmx, both variants).

