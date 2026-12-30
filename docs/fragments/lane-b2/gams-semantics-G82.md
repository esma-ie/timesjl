kind: gams-semantics
---
+ | G82 | maindrv.mod L33-36 by case: L34 (`$IFI %SENSIS% == YES $SET STAGES Yes`) sets `Yes`, and L36 (`$IF %STAGES% == YES`, without the I) compares case-exact, so OBJANN is set to NO under STAGES or SPINES YES and not under SENSIS YES alone. Read from the source; no run was made with STAGES, SPINES or SENSIS and OBJANN (TIMES.jl refuses all three switches today), so the three cases are not seen in a reference (U20 holds the SENSIS one) | `objann_on` (M1.5 change 11) |
