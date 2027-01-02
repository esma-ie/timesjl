kind: request
target: docs/m13-plan.md
---
In "Left open by changes 74a and 74b", the row 74f can go: `powerflo_vars!` is
done, `bnd_powerflo!` follows from it (and is rewritten by change 87), and
`gg_ire!` is never reached in a stochastic run.

D99 adds to D44 (Report 5), which already says that the bound differs with
REDUCE; only the two different optima are new. It can be a note in D44's row
instead, if the managing session prefers one row.
