kind: request
target: docs/m15-plan.md
---
In the table of "The changes", add this row (a new number, which the kind
`plan-row` does not take):

| 26 | Done, 1 Jan 2027 ("Change 26 as built", below). A repair of change 18: the globals STAGES, ABS, CLI, SPOINT and STEPPED that the TIMES source sets are in the table of controls, so that an extension loaded by hand, or whose control the run drops, is refused; the refusals of a STAGES run see `"YES "`, with a blank; the SOW tags take %STAGES% after maindrv.mod L33-35 | initmty.stc L10; initmty.abs L8; initmty.cli L10; initmty.tm L8; initmty.mlf L10; initmty.mod L435-437, L445-446; maindrv.mod L33-35, L66-67; init_ext.vda L129, L133; solve.stp L149; clearsol.stp L26 | unit tests; the values against GAMS 54.6.1, compile only |

In "Change 18 as built": "six globals the source sets itself" are eleven since
change 26; and in "Still open", the form of a control set in a file that
includes initmty.mod and ends is refused for STAGES, SENSIS, SPINES, TIMESTEP
and FIXBOH since change 26, and stays open for ECB and PGPRIM.
