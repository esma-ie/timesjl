kind: request
target: docs/m15-plan.md
---
M1.5 change 22 (OBJANN YES with DAM_COST, with TIMESED and MI_DMAS, and
in a stepped run) does not fit one change. Split it by combination, each
waiting for the GAMS reference of its crafted case:
(a) with DAM_COST: `demo12_objanndam`. By reading, GAMS stops at compile
time (U35), so there may be nothing to translate: the refusal stays and
its message says that GAMS does not run it. No source change until the
run.
(b) with TIMESED and MI_DMAS: `demo12_objannagg`. One term on the
right-hand side of EQ_ANNVAR (eqobjcst.tm L57-61), then the refusal goes,
as its own commit.
(c) in a stepped run: `demo12_objannstp`. Needs `src/model/solve_stp.jl`
(claimed from the managing session) and a per-step reference first:
COEF_OBINV and COEF_OBFIX are computed once, before the loop of
solve.stp, at a point where eqobsalv.mod L23-25 has cleared SALV_INV and
skipped L26-83 (so COR_SALVD is not yet assigned when eqobjann.tm L59-60
reads it), and the three row families are over R,T.
