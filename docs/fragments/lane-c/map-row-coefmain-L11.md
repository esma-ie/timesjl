kind: map-row
---
- | `coefmain.mod` | L11 | `src/coef/coef_cpt.jl` (`coef_cpt!`) | M1.2 | done (STAGES refused) | SOW, SW_T on every reference run |
+ | `coefmain.mod` | L11 | `src/coef/coef_cpt.jl` (`coef_cpt!`) | M1.2; M1.3 (72) | done; under %STAGES% YES in any case L11 is not compiled (`$IFI NOT %STAGES%==YES`) and `coef_cpt!` calls `stages_stc!` in its place (maindrv.mod L65, v4.9.8; M1.3 change 72) | SOW, SW_T on every reference run; under STAGES, see `stages.stc` |
