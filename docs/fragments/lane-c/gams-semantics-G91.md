kind: gams-semantics
---
+ | G91 | In `X(...,LL--ORD(LL),...) $= X(...,LL,...)` every year's record is written to the one record at year '0' (G31): the record of the last LL in the order of the set that has one wins, as in a loop over LL. Confirmed on GAMS's coef dump of demo12_stc (v4.9.8, GAMS 54.6.1): S_COM_PROJ('REG1','0','DTCAR','2','1') = 1.2, the value of 2050 (2020: 1.05, 2030: 1.1); the same for SOW 3 (0.92, of 2050). | `fillsow.stc` L27, L36 (`fillsow_stc!`); `stages.stc` L269 (`post_stc!`; there every period of the crafted case has the same value). M1.3 change 72. |
