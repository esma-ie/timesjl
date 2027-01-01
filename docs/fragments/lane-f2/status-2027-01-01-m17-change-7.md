kind: status
---
- 1 Jan 2027: M1.7 change 7: the ABS extension, ancillary balancing services
  (init_ext.abs, prep_ext.abs, coef_ext.abs, mod_vars.abs, equ_ext.abs,
  mod_ext.abs, uc_cap.mod L44-50, eqlducs.vda L60-61; `src/ext/abs/`). A run with
  `$SET ABS YES` is no longer refused. Checked by hand-worked rows and values and
  by solves with HiGHS on three crafted cases, `demo12_abs`, `demo12_abstso` and
  `demo12_absstp`; with no reserve data the LP is that of the run without ABS. No
  GAMS reference yet: layers 1 to 3 are open. ABS with STAGES YES, DUC YES or
  another VDA value than YES stays refused. The reserve lines of rptlite.rpt
  L172-173 belong to M1.6.
