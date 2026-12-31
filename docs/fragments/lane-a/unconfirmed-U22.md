kind: unconfirmed
---
+ | U22 | Reports, SALV_INV of past investments (M1.6 change 4) | rptlite.rpt L124 assigns nothing on any demo12 reference: OBJ_SUMS has no member at a PASTMILE year there (156 runs, 30 Dec 2026), so `rptlite_salv!` is checked on a hand-made dump only (the factor `(1-0%CTST%)`, the sum over the currencies with an OBJ_PASTI entry, EPS). | Layer 4 on a model with a past investment that has a salvage value (the core tier, or a crafted demo12 case with a long-lived past investment), with %CTST% empty for the factor 1. |
