kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 71 as built (26 Dec 2026)

`prep_ext_stc!` (`src/ext/stc/prep_ext.jl`) is prep_ext.stc L10-56 of
v4.9.8, line by line. `prep_ext!` calls it first, as preppm.mod L216 comes
before main_ext.mod at L217, so the scratch of the interpolation macros
goes on from it into prep_ext.vda. It runs when `%STAGES%` is YES in any
case: a STAGES, SPINES or SENSIS run (`stages_stc`, from maindrv.mod L33-35
and initmty.stc L10). The STAGES entry of `prep_ext_unported` is gone; a
STAGES run is still refused at init_ext.vda L133 and in the model.

- L10-21: the uncertain attributes interpolated on the milestone years with
  the existing `fillparm!` and `prepparm!`, the arguments as written.
  S_DAM_COST, S_FLO_FUNC, S_NCAP_AFS and S_COM_FR only when they have
  records (G35, U10).
- L26-30 (`cum_stc!`): S_COM_CUMNET and S_COM_CUMPRD moved from BOH and EOH
  into S_COM_CUM, as ppmain.mod does for COM_CUM; an EPS lower limit
  dropped; RC_CUMCOM.
- L31, L34, L37: OBJ1 as a user constraint on each taxed commodity
  (UC_COM), RP_FFSGG projected from S_FLO_FUNC, RTP_VARP for an uncertain
  capacity bound.
- L42-56 (`uc_flags_stc!`): OBJZ and OBJ1 in UC_R_SUM, UC_R_EACH and
  UC_T_SUM; the 'N' limit of S_UCOBJ; SW_PARM; an UP limit of INF where only
  a SOW bounds a user constraint (an EPS limit stays, G25); UC_DYNBND
  ('OBJ1','N').
- L23 and L39-40 are compile-time. recurrin.stc MXPAR (L13-50) defines
  macros only: `mxpar_stc` says which ones the later files expand, for
  change 74, and `rtcs_fr_target_stc` which parameter ppmain.mod L742
  assigns (RTCS_FRMX when S_COM_FR makes it one, L47).

Three fixes outside the two new files came with it. `equcrtp_prep_ext!`
and `ppm_ext!` loop over UC_DYNBND only where its second label is in BD, as
`LOOP(UC_DYNBND(UCN,BD))` does at equcrtp.vda L61 and L66-69 (G65), so the
('OBJ1','N') record of L56 adds no UC_T_SUCC, UC_ON or UC_R_SUM record.
`ppmain_tsattr!` assigns RTCS_FRMX, not RTCS_FR, when S_COM_FR makes it a
parameter (ppmain.mod L739 and L742 with recurrin.stc L47). `preppm_symbols`
leaves out, under %STAGES% YES, the symbols prep_ext.stc assigns again later
in the segment (`prep_ext_stc_writes`).

Check. Layer 1 at the prep checkpoint, every set and parameter, from GAMS's
init dump, on the v4.9.8 references of all eight stochastic crafted cases,
both variants: PASS. The prelv -> ppm segment passes on every symbol for
seven cases, both variants. demo12_stcmx stops at ppm_ext.vda L76-83
(RP_FFSGG with the MX macros): that part is change 71b, after change 72,
with its own crafted state, and stcmx stays refused at ppm until then. With
the refusal stepped round on a scratch copy, every other symbol of stcmx
passes at ppm. Unit tests
(`test/unit/test_stc_prep_ext.jl`, CI): GAMS's prep values on demo12_stc,
stc3 and stcmx from their input fixtures, and the branches no crafted case
reaches on states set by hand (L18, L27, L29, L45 with a limit set, and the
INF limits of L50-55: no crafted case writes one).
