kind: request
target: docs/discrepancies.md
---
A row for the "Unconfirmed behaviour" table, whose U number the managing
session gives: "Stochastic model: the uncertain data of the equation files
that no GAMS matrix holds (M1.3 change 74e)". Translated from the v4.9.8
text, compared with GAMS as data statements on random sets, and in unit tests:
(a) until demo12_stcdat has its reference: COM_FRMX, RTP_FFCS, S_DAM_COST, and
COEF_AFMX in EQ_CAPLOAD and EQL_CAFLAC; (b) after it still: COM_FR%MX% in
bnd_elas.mod L24 and eqobjels.mod L50, the nodes of DELTA-ATM (eqdamage.mod
L69, L95), COEF_AFMX in EQE_CAPACT and EQE_CAFLAC. U11 (DAM_COST made DEFINED
by prep_ext.stc L39) is now translated: `dam_prep!` is entered there and L29
gives DAM_COST its records.

Also: the map row of eqobjvar.mod in lane-c says that the SOW index of
the shape factor in L83 is left to change 74e. It is done here (`ffcs_at`).

And the map row of eqdamage.mod, which a fragment of lane-b changes too: add to
its status "; the lines of a stochastic run (L29, L69, L95, L107): M1.3 change
74e (`src/ext/stc/eq_ext.jl`), a STAGES run still refused".
