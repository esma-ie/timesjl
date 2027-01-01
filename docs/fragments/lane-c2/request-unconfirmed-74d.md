kind: request
target: docs/discrepancies.md
---
A U number is needed for the stochastic bounds that no GAMS reference
reaches (M1.3 change 74d; v4.9.8). They are translated from the text and have
unit tests only:

- S_CAP_BND LO and FX (bnd_set.mod L31, L33); only UP has records.
- S_FLO_CUM LO, FX and negative (bnd_cum.mod L12, L16, L23), and the
  modifier FLO_CUM 'N' on an uncertain limit (L23-24).
- S_COM_CUM on PRD, LO and FX (L30, L39), a range that starts after the
  horizon (L31), -INF from a negative COM_BNDNET or COM_BNDPRD (L38), and the
  modifier COM_CUM 'N' (L39-40).
- The shift of the period by SUC_L (bnd_ucw.mod L12): SUC_L is empty in every
  case. TIMES.jl reads `TT(T-SUC_L(R,UC_N))` as G90 has it.
- S_UC_RHSR, S_UC_RHST, S_UC_RHSTS and S_UC_RHSRTS, and LO and FX of S_UC_RHS and
  S_UC_RHSRT (bnd_ucv.mod L50-52); S_UC_RHS UP.
- The families without a region, VAS_UCT and VAS_UCTS, inside `LOOP(R, ...)`
  (bnd_ucv.mod L27-32): a SOW gets the bound when any region gives it. VAS_UC
  too, but for the count on demo12_tradeoff: solve.stc changes its bounds
  there before the dump, so the check leaves it out.
- An uncertain bound that overwrites a deterministic one of another value, for
  S_CAP_BND: no stochastic case has a CAP_BND.
- SW_PHASE -2 (L48) and the count made EPS in bnd_ucw.mod L24.

An EPS record under `$=` is not on the list: G10 settles it.

One crafted case could reach all but the last line: demo12_stc with such
records added, and a dynamic user constraint of the LHS type.
