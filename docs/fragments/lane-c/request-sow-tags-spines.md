kind: request
target: docs/m13-plan.md
---
`src/model/sow_tags.jl`, two points found while building M1.3 change 74a.

1. Done in round 2 of change 74a (31 Dec 2026; the file was given to lane C
   for this). `sow_tags` tested the STAGES switch as the run file wrote it.
   GAMS tests it at maindrv.mod L66 (v4.9.8), after L33-35 have set it. It
   now reads `stages_switch(switches)`, those three lines.
2. Open, for the last part of change 74. The tags are built once, when the
   model object is made, from SW_T, SW_TSW and SOW as the data then holds
   them. In a run from the DD files or from an early checkpoint these are
   empty until `stages_stc!` has built them (maindrv.mod L65, then the tags
   at L66). The tags need filling again after `stages_stc!`, before the
   model is generated. This matters when the refusal of a STAGES run at
   init_ext goes; from GAMS's pre-solve dump, as in the check of 74a, the
   data is there when the object is made.
