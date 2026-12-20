kind: status
---
- 19 Dec 2026: M1.3 change 77, step 1: a stepped run with elastic demand
  (%TIMESED% YES) or damage costs (DAM_COST data) is refused (`stp_unported`,
  solve.stp L211, L276 and L212 not translated), where it used to run and
  differ from GAMS silently. Step 2 (translating those lines) is not started:
  it is larger than the three lines (bndmain.mod L20-21 again after each
  step, the point store); G64 confirms that L212 is live with DAM_COST
  data and %DAMAGE% not NO.
