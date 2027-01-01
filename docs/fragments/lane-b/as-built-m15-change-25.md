kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 25 as built (1 Jan 2027)

User constraints with %VAR_UC% not YES, in `src/model/equserco.jl`.

- The value (`var_uc_value`, G132): the run's own, or YES where
  initmty.mod L447 or eqmain.mod L197 sets it and no `$SET` of the run file
  hides that. `var_uc` compares it in capitals, `var_uc_anycase` without
  regard to case, for pp_qack.mod L53 alone.
- The maps (`uc_setup`, eqmain.mod L206-226): with VAR_UC not YES they carry
  the bound type as one more index.
- The rows (`eq_uc!`): one pass per include of equcwrap.mod that acts
  (`uc_includes`, eqmain.mod L229-232), so EQE_ for FX, EQG_ for LO and EQL_
  for UP, each with its right-hand side as a constant (`uc_rhs!`,
  equserco.mod L114) and the UC_TIME term of the slack form. An N gives no
  row. An infinite right-hand side is GAMS's free row or stop (`uc_row!`,
  G133).
- No longer refused: `uc_unported` and `eqmain_prep_unported` are gone.
- `run_switches` (`src/run.jl`) keeps whether the run file wrote `$SET` or
  `$SETGLOBAL` (`VAR_UC_SCOPE`): with UC_TIME or UC_UCN data GAMS gives two
  different models. A table made by hand that leaves it out is an error in
  such a run.
- A scoped value other than YES stops a stepped run and a stochastic run, as
  solve.stp L14 and stages.stc L21 do (`var_uc_stages!`).
- The records of UC_TIME and UC_UCN are counted before the interpolation
  (`note_uc_card!`, called by `preppm!`), as `$IFE CARD` counts them when
  GAMS compiles. A chain that starts from a later GAMS dump has no such note
  and reads the state: the two differ only where coef_ext.vda L55-57 has
  emptied UC_TIME.

Every read of %VAR_UC% in the source (v4.9.8):

| File | What it does | TIMES.jl |
| --- | --- | --- |
| initmty.mod L446-448 | sets YES in a stepped run, and at licence level 2 | `var_uc_value`; K3, unchanged |
| eqmain.mod L197, L206 | sets YES with UC_TIME or UC_UCN data; the shape of the maps | translated |
| equcwrap.mod L13, equserco.mod L112-114 | the rows | translated |
| eqdeclr.mod L155, mod_equa.mod L167 | declares and lists the EQG_ and EQL_ rows | nothing to translate |
| bndmain.mod L69, dynslite.vda L126 | the bounds of the slack variables; UC_RHSMAP of the slices turned off | translated before; skipped when not YES |
| pp_qack.mod L53 | UC_GMAP_U, any case | translated |
| solve.stp L14 | abort in a stepped run | translated |
| stages.stc L20-21 | sets YES, and aborts with a scoped value | translated |
| spoint.mod L29 | restart points | M1.5, restart points |
| rptmain.rpt L253, rptlite.rpt L161, rptmisc.rpt L166 | the marginals of the user constraints (par_uc.rpt) | M1.6, change 20 |
| rptmain.tm L73, rpt_ext.mlf L91 | the same in MACRO runs | after M1.7 |

Checks: layers 1 and 2 on the three crafted cases, both variants, against
pre-solve and CONVERT runs of GAMS 54.6.1, from the input dump and from the
DD files: PASS at 1e-9 (every symbol, row, column, coefficient, right-hand
side and bound). Within each row family
the order is GAMS's; the families follow the order of equcwrap.mod, as in the
slack form, and not that of eqdeclr.mod. The 67 order fingerprints are
unchanged. Layer 3 waits for the references.
