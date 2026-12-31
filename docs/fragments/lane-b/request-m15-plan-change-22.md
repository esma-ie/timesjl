kind: request
target: docs/m15-plan.md
---
M1.5 change 22 (OBJANN YES with DAM_COST, with TIMESED and MI_DMAS, and
in a stepped run) does not fit one change. Split it by combination, each
waiting for the GAMS reference of its crafted case:
(a) with DAM_COST: the run file `demo12_objanndam`. GAMS stops at compile
time (run on 31 Dec 2026: G107), so there is nothing to translate: the
refusal stays, and whether it is lasting and how its message reads is
James's (m15-q3). No source change.
(b) with TIMESED and MI_DMAS: `demo12_objannagg`. Translated on 31 Dec
2026 (`annvar_dmas!`; the refusal narrowed to an aggregate without
MI_ESUB, as its own commit); its reference and layers 1 to 3 are owed.
(c) in a stepped run: `demo12_objannstp`. Needs `src/model/solve_stp.jl`
(claimed from the managing session) and a per-step reference first:
COEF_OBINV and COEF_OBFIX are computed once, before the loop of
solve.stp, at a point where eqobsalv.mod L23-25 has cleared SALV_INV and
skipped L26-83 (so COR_SALVD is not yet assigned when eqobjann.tm L59-60
reads it), and the three row families are over R,T.
