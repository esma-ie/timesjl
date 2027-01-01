kind: request
target: docs/discrepancies.md
---
U11 (DAM_COST made DEFINED by prep_ext.stc L39) is now translated: `dam_prep!`
is entered there and L29 gives DAM_COST its records. demo12_stcdat has such a
commodity (REG1 TRACO2), and its RTDAM and DAM_COST equal GAMS's.

The map row of eqobjvar.mod in lane-c says that the SOW index of
the shape factor in L83 is left to change 74e. It is done here (`ffcs_at`).

The map row of eqdamage.mod, which a fragment of lane-b changes too: add to
its status "; the lines of a stochastic run (L29, L69, L95, L107): M1.3 change
74e (`src/ext/stc/eq_ext.jl`), a STAGES run still refused".
