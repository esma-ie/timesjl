kind: unported-path
---
- | `eqobjcst.tm` L55-56 (eqdamage.mod E in EQ_ANNVAR), L57-61 (the MI_DMAS term); `eqobjann.tm` in a stepped run; OBJANN with SENSIS (maindrv.mod L34, L36) | OBJANN YES with DAM_COST data, with TIMESED YES and MI_DMAS, with TIMESTEP, or with SENSIS YES (`objann_unported`) | — (no suite model sets OBJANN) |
+ | `eqobjcst.tm` L55-56 (eqdamage.mod E in EQ_ANNVAR), L57-61 where an aggregate of MI_DMAS has no MI_ESUB (no reference; the term itself is translated, M1.5 change 22 b); `eqobjann.tm` in a stepped run; OBJANN with SENSIS (maindrv.mod L34, L36) | OBJANN YES with DAM_COST data, with TIMESED YES and an aggregate of MI_DMAS without MI_ESUB, with TIMESTEP, or with SENSIS YES (`objann_unported`) | — (no suite model sets OBJANN) |
