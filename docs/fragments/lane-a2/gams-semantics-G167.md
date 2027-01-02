kind: gams-semantics
---
+ | G167 | `OPTION a < b, CLEAR=b` with parameters whose domains are the same sets in another order replaces all that `a` held, and copies EPS records (par_uc.rpt L21, L27: PAR_URTS from PAR_RTUS). It adds to G26 that nothing of the old `a` stays. Run with par_uc.rpt of v4.9.8 itself (GAMS 54.6.1, 2 Jan 2027), compared with `par_uc!` on 300 random small states, some with old entries in PAR_URTS: equal. | `par_uc.rpt` L21, L27 (`par_uc!`, src/report/par_uc.jl; M1.6 change 20) |
