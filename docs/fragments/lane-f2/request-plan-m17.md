kind: request
target: docs/m15-plan.md
---
There is no plan document for M1.7, so this change has no row to fill in. The
as-built note goes to docs/m15-plan.md, before "## Flagged", until it has a place.
Row text, if a table is made:

| 7 | Translated 1 Jan 2027; layers 1 to 3 pass on demo12_abs, the gates of demo12_abstso and demo12_absstp to be run again after M1.3 changes 85 and 86. The ABS extension | init_ext.abs, prep_ext.abs, coef_ext.abs, mod_vars.abs, equ_ext.abs, mod_ext.abs, uc_cap.mod L44-50, eqlducs.vda L60-61 | layers 1 to 3 on demo12_abs, demo12_abstso and demo12_absstp |

docs/m16-plan.md needs the report lines rptlite.rpt L172-173 (reserve provision in
PAR_POUT under RPT_OPT('RATE','1')), which are not built. They read VAR_BSPRS.L; in a
stepped run clearsol.stp L27 sets that level to 0 between the steps.
