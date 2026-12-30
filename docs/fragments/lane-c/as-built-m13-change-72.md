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

Check (host w1, Ubuntu; v4.9.8 references made under Windows). Layer 1 at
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

