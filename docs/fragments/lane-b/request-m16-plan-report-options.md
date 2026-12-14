kind: request
target: docs/m16-plan.md
---
The M1.5 inventory's second pass (14 Dec 2026, `scripts/m15_controls.toml`)
found three report options that GAMS reads and this plan does not name.
None changes the model or the solve of a deterministic run. Please name
each in the change that holds its lines, as translated with a crafted case
or as refused with a message:

- PUNITS YES: solsetv.v3 L183-192 fill the set PRC_UNITS and add default
  entries to G_UNCA. The lines are inside change 3 (solsetv.v3 L9-194). No
  `.vdd` file lists either symbol, so they show only in `final/`.
- RPT_TOP YES: solsetv.v3 L204-210 add the attribute PAR_Top and fill
  PAR_TOP (times2veda.vdd L60). The lines are inside change 15 (solsetv.v3
  L195-210). If translated, RPT_TOP YES could join the crafted
  report-options case of gate criterion 3.
- SOLVEDA 1 set by the run file: rptlite.rpt L10 then keeps its three SOW
  arguments, and a deterministic run writes the SOW-indexed report
  parameters (rpt_dam.mod L11; solsetv.v3 L15-16). rptmain.mod L17 sets its
  own 1 with `$SETLOCAL`, which the files it includes do not see (G62). The
  plan covers SOLVEDA YES without VDA (change 18) but not this value; with
  SPINES it also changes the model (recurrin.stc L96, L163), which belongs
  to the stochastic changes 71 to 76.

Two smaller points for change 18. BENCOST, DUMPSOL and SOLANS are named
nowhere in `src/` today, so a run file that sets one runs without a word
until that change is in; SUPZERO's class (`none`) rests on the refusals of
SOLANS and of SOLVEDA YES without VDA. For change 4: `run_model` compiles
with SOLVE_NOW NO (`src/run.jl` L211-217), so its compile never reaches the
RPT_OPT data statement of rptlite.rpt L16; and a non-empty SYSPREFIX
(initmty.mod L417, not guarded by GAMS) would change the system labels of
changes 4, 6, 11, 13 and 14.
