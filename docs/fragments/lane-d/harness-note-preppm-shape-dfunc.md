kind: harness-note
---
- A step's symbol list must leave out a scratch scalar that a later step of the same checkpoint segment assigns again, or the probe compares it too early: with %POWERFLO% YES, powerflo.vda (pp_prelv.vda L114) sets DFUNC at L45 on every run, so `preppm_shape_symbols` leaves DFUNC out as it already left out MY_F, and the pp_prelv step checks both at prelv (lane D, 19 Dec 2026; seen on TIMES_Demo-demo12_gg, where gasgrids.vda L76 gives DFUNC .233).
