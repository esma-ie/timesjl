kind: status
---
- 1 Jan 2027: M1.7 change 7: the ABS extension, ancillary balancing services
  (init_ext.abs, prep_ext.abs, coef_ext.abs, mod_vars.abs, equ_ext.abs,
  mod_ext.abs, uc_cap.mod L44-50, eqlducs.vda L60-61; `src/ext/abs/`). A run with
  `$SET ABS YES` is no longer refused. Checked by hand-worked rows and values and
  by solves with HiGHS on three crafted cases, `demo12_abs`, `demo12_abstso` and
  `demo12_absstp`; with no reserve data the LP is that of the run without ABS.
  Against GAMS 54, layers 1 to 3 pass on `demo12_abs` in both variants, from the
  dump and from the DD files. The first gates of the other two failed on faults
  older than the change (M1.3 change 86: `demo12_absstp`, layer 2; M1.3 change 85:
  `demo12_abstso`, layer 1); with the two changes both pass layers 1 to 3. ABS with STAGES YES, DUC YES or
  another VDA value than YES stays refused. The reserve lines of rptlite.rpt
  L172-173 belong to M1.6.
