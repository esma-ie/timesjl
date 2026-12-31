kind: request
target: docs/discrepancies.md
---
A row for the table of things not confirmed, for M1.6 change 12, part 2 (rptmisc.rpt L109-153
and L159-162). The lane had no number left for it (U40 is part 1's): please give one, or add
the text to U40.

Title: Reports, rptmisc.rpt L109-163: the lines no reference exercises, the divisions, and what
part 2 leaves open (M1.6 change 12, part 2).

What was checked, on the 174 runs of TIMES_Demo demo12 and its crafted cases (31 Dec 2026), and
what on a hand-made dump only:

- (a) Not exercised by any run: L112 with RPT_OPT COMPRD.1 above 0; L114 (RPT_FLOTS ANNUAL);
  L130-132 (P_OUT: no energy type has an option 1); L159-162 (no run sets COMPRD.4; 4 runs
  have market-share marginals). The crafted cases `demo12_rptmisc` (COMPRD.1, ELC.1, ELC.3 = 2),
  `demo12_rptannual` and `demo12_rptmrk` are written for them; their references are still to
  make. Exercised by few runs: L115 to L128 by 4 (`demo12_rptopt`, `demo12_rptflots`); L135-141
  by 2 (`demo12_rptopt`); L153 with a record by 2 (`demo12_bndcst`); the RPC_CAPFLO term of
  L146 has members on 8 runs.
- (b) L155-158 are not translated (plan-q45). PAR_UCRTP and the marginal of EQN_UCRTP differ
  from `final/` on the two runs of `demo12_ucrt` only.
- (c) Divisions. L131-132 (`F_OUT/G_YRFR/RPT_OPT(U2,'1')`, and the same with F_IN) are
  evaluated per flow present (the loop's own condition keeps the option value from zero). L162 (`PAR_UCMRK/COEF_PVT` under
  `$(NOT SUM(RX_MARK...))`) is evaluated per PAR_UCMRK record outside RX_MARK. The code stops
  with a `DomainError` where the divisor is zero, absent or EPS in such a term. G123 settles
  the shapes run in GAMS (a scalar, a `$` on the left, a `$` on a SMIN on the right); these two
  are not among them: L131-132 have the `$` on the index of the SUM, and L162 is a `$` on the
  right of a quotient in parentheses, `(a/b)$cond`, whose nearest shape run is the SMIN one.
  Whether GAMS evaluates them member by member is open; no run has such a divisor, and no run
  reaches either line.
- (d) L131: `NRG_TMAP(R,NRG_TYPE,C)` inside `LOOP(NRG_TYPE(U2)$...)` is read as the loop's
  current member, as RTTC is in `PROD(RTTC(R,T,C),COM_IE(RTTC,S))` at L146. Read from the
  source; not run in GAMS, and no run reaches it.
- (e) RTTC: this part leaves the members of L110-112 in it; `final/` has none, since solsetv.v3
  L203 clears it under FINISHUP (rptmain.mod L48, M1.6 change 15). Layer 4 shows RTTC as a
  mismatch on the 164 runs where it has a member, until that change is built. RTPC is cleared by
  the same line, after L131 has read it. RXX differs on the 8 runs with DAM_COST: rpt_dam.mod
  L16 (rptmain.mod L38) writes it again after the reports of rptlite.rpt.
- (f) F_IN and F_OUT with RPT_OPT DEM.3 set are rewritten by rptmisc.rpt L269-279 (M1.6 change
  14): on `demo12_rptmisc` (DEM.3 = -1) part 2 alone cannot prove them against `final/`.
- (g) As in U40 (g): the proof supplies the symbols of rpt_obj.rpt, rpt_objc.rpt and
  cost_ann.rpt. Part 2 reads none of them itself; it reads what part 1 wrote.
- (h) `demo12_rptmrk`: on `demo12_flomrk` the one market-share marginal that is not zero lies
  in RX_MARK, so L162 removes it. Whether `demo12_rptmrk` (with `demo12_ips`) leaves a
  PAR_UCMRK record, and so exercises the division, is known only when its reference is made.

How it will be settled: (a), (f), (h): layer 4 on the four references once made, and for (f)
with change 14; (b): with James's answer to plan-q45; (c): a small GAMS program for each of the two shapes, or
the managing session rules that G123 covers them; (d): a small GAMS run, or it stays read from the source; (e): when M1.6
change 15 is built.
