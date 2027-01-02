kind: request
target: docs/discrepancies.md
---
Two rows for "GAMS semantics confirmed", numbers open (GAMS 54.6.1, 2 Jan 2027, par_uc.rpt of v4.9.8
itself included after random small states):

1. Where GAMS evaluates `x(..)*(1/a(r,t))` with `x` a parameter (par_uc.rpt L23, L28:
`PAR_URTS(..)*(1/COEF_PVT(R,T))`): with `a` absent, a division by zero only where `x` has an entry (an
EPS entry too); with `a` EPS, a division by zero at every member of the statement's domain at that
(r,t), also where `x` has no entry, and the target is UNDF there. This is the rule G113 has for a
variable's attribute, without its case of a column at its defaults. 400 states with one or two such
divisors: 339 with the error in both GAMS and `par_uc!`, 61 without in both, equal. Used by `par_uc!`
(src/report/par_uc.jl).

2. `OPTION a < b, CLEAR=b` with parameters whose domains are the same sets in another order replaces
all that `a` held, and copies EPS records (par_uc.rpt L21, L27: PAR_URTS from PAR_RTUS). It adds to
G26 that nothing of the old `a` stays. 300 states, some with old entries in PAR_URTS: equal.

And an addition to G69, whose condition "with VAR_UC not YES, par_uc.rpt ... clears `PAR_RTUS` and
`PAR_URTS`" had no run behind it: on the 6 runs of demo12_ucnoslk, demo12_ucnot and demo12_ucyes
both are empty in `final/`.
