kind: request
target: docs/discrepancies.md
---
A new row in "Unconfirmed behaviour" (number open): the PTDF rows in a
stochastic run, powerflo.vda L247 and L264-288 (M1.3 change 74f). Translated
from the v4.9.8 text, with the expanded texts of L231, L283 confirmed in GAMS
54 and the rows tested with values by hand; no GAMS matrix has them under
STAGES, as demo12_stcgrid has a reactance grid. One crafted case would settle
it: demo12_stc with `pf.dd`, `pfa.dd`, `pfd.dd` and `ptdf.dd`.

A new row in "GAMS semantics confirmed" (number open): with %STAGES% YES,
init_ext.vda L133 clears GG_KGF at compile time and gasgrids.vda exits at L8 at
each include, so a stochastic run has no gas grid (GAMS 54.6.1, compile only,
2 Jan 2027).

In docs/m13-plan.md, "Left open by changes 74a and 74b", the row 74f can go:
`powerflo_vars!` is done, `bnd_powerflo!` follows from it (and is rewritten by
change 87), and `gg_ire!` is never reached in a stochastic run.

For a new row in the first table (D number open), if the managing session wants
it: the optimum of a model with GR_XBND can depend on REDUCE. EQ_GR_XBND
(powerflo.vda L349-358) counts a line's capacity only under PRC_CAP, and
pp_reduce.red L20-28 takes PRC_CAP from a process without capacity data. No
deterministic case shows it (demo12_pfx has one optimum); demo12_stcgrid does
in TIMES.jl, and GAMS's two optima will confirm it or not.
