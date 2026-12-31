kind: request
target: docs/discrepancies.md
---
For G118's "Used in" cell, after M1.3 change 80 (lane C cannot change a row
that is not on its branch: G118 comes with change 78).

Add: `prep_ext.stc` L26-27 (`cum_stc!`, src/ext/stc/prep_ext.jl; M1.3
change 80); the cases are in `test/unit/test_m13_prep_ext_cum_order.jl`.

And to the behaviour cell, one sentence: prep_ext.stc L26-27
(S_COM_CUMNET and S_COM_CUMPRD into S_COM_CUM) follow the same rule with
BD, J and the SOW as extra indexes after the commodity; records under
another stage or SOW do not meet (run on GAMS 54.6.1, 31 Dec 2026, for
change 80 and again by its second reader, L26-29 verbatim).
