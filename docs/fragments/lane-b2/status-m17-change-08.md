kind: status
---
- M1.7 change 8 (2 Jan 2027, lane B2): the climate extension, run option CLI
  YES, refused before: its data (ppm_ext.cli, coef_ext.cli), variables, bounds and
  equations (mod_vars.cli, equ_ext.cli) and the climate terms of user constraints
  (uc_cli.mod), v4.9.8, in `src/ext/cli/`. The DD reader now reads a two-index
  TABLE. Checked by running the GAMS statements themselves on 320 made-up states
  (1,359,184 records) and, after the first reading, on 300 more with values that cancel
  (638,104 records), no difference at 1e-12, by rows worked out by hand, and by
  a year-by-year simulation of the climate beside the optimum of demo12_cli.
  demo12_cli, demo12_clifor and demo12_cliuc passed layers 1 to 3 against GAMS in both
  variants, from the dump and from the DD files, before the join with the ABS
  extension and M1.5 changes 26 and 27. Gate results on the joined code: to be added
  by the managing session. Still
  refused: CLI with a stochastic or a stepped run, and a damage
  quantity of a climate variable in a run with a damage cost; the climate reports belong to M1.6.
