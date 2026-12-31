kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 12, part 2, as built (31 Dec 2026)

rptmisc.rpt L109-153 and L159-162 (`src/report/rptmisc.jl`,
`rptmisc_part2!`, step `RPTMISC_STEP_2`, not yet in `RPT_STEPS`; it runs
right after `RPTMISC_STEP_1`).

- **The gap: L155-158 are not translated.** They are the marginals of the
  dynamic process bounds (EQN_UCRTP.M, PAR_UCRTP). L157 divides by
  COEF_OBJINV under a condition on it, the shape of the parked point of
  M1.6 change 5; the lines wait for James's answer to plan-q45. Until
  then PAR_UCRTP and the marginal of EQN_UCRTP stay as the dump has them:
  on the two runs of `demo12_ucrt` layer 4 lists both as not translated
  (PAR_UCRTP 0 records against 6, EQN_UCRTP 9 against 13). The step's
  description names the gap.
- **One function per block**, so that a block can be taken out alone:
  `rptmisc_unused!` (L109-112), `rptmisc_tsflows!` (L113-128, L133-134),
  `rptmisc_pout!` (L129-132), `rptmisc_valflo!` (L135-142),
  `rptmisc_comfin!` (L143-148), `rptmisc_cum!` (L149-153),
  `rptmisc_ucmrk!` (L159-162).
- **Compile-time lines.** L114 (`$IFI %RPT_FLOTS%==ANNUAL`) is the whole
  first branch of the IF of L113: it is read from the run file's
  RPT_FLOTS, in any case. L136 (`$IFI %STAGES%==YES`) is not run: the
  state of a run with %STAGES% YES is refused, as in part 1. `%CUFSCAL%`
  (L151-152) is the run file's value, 10 when it sets none (eqmain.mod
  L16).
- **RTTC and RTPC.** solsetv.v3 L203 clears both, but only under its label
  FINISHUP (L195), which rptmain.mod L48 calls after the reports (row 15).
  So at L131 RTPC is as the model generator left it, and P_OUT is written
  for its processes. RTTC keeps the members of L110-112 after this step
  and has none in `final/`: layer 4 shows RTTC as a mismatch on every run
  where L110-112 leave a member (172 of 182) until change 15 is built.
- **RXX on a run with damage costs.** rpt_dam.mod L16 (rptmain.mod L38,
  under `$IF DEFINED DAM_COST`) clears RXX and writes it again, after the
  reports of rptlite.rpt. On the 8 runs with DAM_COST layer 4 shows RXX
  as a mismatch for that reason; on the other 174 it passes.
- **What it writes.** RTTC, RXX, F_IN and F_OUT (at the requested
  timeslices), PAR_COMPRDL, P_OUT, VAL_FLO, PAR_COMNETL, the level of
  VAR_COMNET, PAR_CUMFLOL, PAR_CUMFLOM, PAR_CUMCST, PAR_UCMRK; it leaves
  RCS, RVTPC, F_IOS and F_INOUTS empty.
- **Final after this part**: PAR_COMPRDL, PAR_COMNETL, VAR_COMNET, RXX
  (without damage costs), VAL_FLO, P_OUT, the three cumulative parameters, PAR_UCMRK. F_IN and
  F_OUT are final unless RPT_OPT DEM.3 is set: rptmisc.rpt L269-279
  (change 14) rewrite them then.
- **Divisions.** L131-132 divide a flow by G_YRFR and by the option
  value; L162 divides by COEF_PVT where RX_MARK has no member. The code
  divides where a term is evaluated by the statement as written (a flow
  present; a PAR_UCMRK record outside RX_MARK) and stops with a
  `DomainError` where the divisor is zero, absent or EPS there. G123
  settles the shapes that were run in GAMS (L17, L18, L44). The two shapes
  here are not among them: L131-132 have the `$` on the index of the SUM;
  L162 has a `$` on the right of a quotient in parentheses,
  `(a/b)$cond`, and the nearest shape run is the `$` on a SMIN. Whether
  GAMS evaluates them member by member, as the code does, is open. The
  `_sf_inv` rule of change 5 is not used. L152 multiplies by the constant
  `1/%CUFSCAL%`.
- **The four crafted cases** (references made on 31 Dec 2026, w1) pass
  layer 4 in the same way, at 1e-6 and exact. `demo12_rptmisc`: L112
  with COMPRD.1 above 0, L115-128, and L130-132 in the net form (980
  P_OUT records, 983 with REDUCE off). `demo12_rptannual`: L114.
  `demo12_rptmrk`: L159-162 run, and PAR_UCMRK is empty in `final/` and
  in the state, so the division of L162 has still not been made on a
  record. F_IN and F_OUT pass on `demo12_rptmisc` although DEM.3 is set:
  L269-279 change nothing on that case.
