kind: status
---
- 22 Dec 2026: M1.3 change 77b: elastic demand (%TIMESED% YES) in a stepped
  run is translated and no longer refused: VAR_ELAST of the periods already
  solved fixed at their levels (solve.stp L211), of the pending ones at zero
  (L276), and bndmain.mod L20-21 again after each step (L319). Still refused:
  a stepped run with a demand aggregate (MI_DMAS, RD_AGG) and one with damage
  costs (change 77c). New crafted case demo12_steped; its GAMS reference and
  per-step gate are to come.
