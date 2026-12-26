kind: unconfirmed
---
+ | U12 | Reports, new variable records | GAMS's default attributes of a variable record that a report statement creates, for the types integer, sos1, sos2, semicont and semiint (demo12 declares `VAR_DNCAP` sos1 and `VAR_SNCAP` semicont, the DSC features), and of an equation record with a right-hand side other than 0. `rpt_put_attr!` refuses to create such a record and layer 4 counts a missing one as a difference. | To be confirmed with a small program when a report change first needs it (the DSC reports). |
