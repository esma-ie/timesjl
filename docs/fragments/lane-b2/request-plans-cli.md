kind: request
target: docs/translation-guide.md
---
Where the shared documents say that CLI is refused or outside (L98, L279, and
docs/m12-plan.md, docs/m13-plan.md L35 and L304; docs/gams-julia-map.md, the row of `coef_ext.vda`): CLI YES is translated since M1.7 change 8,
but for the reports (rpt_ext.cli, rpt_par.cli, rpt_dam.mod L19-20) and what
`cli_unported` lists. The row of `equserco.mod` may add L101 (`uc_cli!`). A stepped
run with CLI stays refused, as docs/m15-plan.md says. docs/release-notes.md: its generated
section is written again in this change; its hand-written known issue "CLI and ABS named
there stop with a misleading syntax error" is out of date for CLI (tried 2 Jan 2027: the run stops with
a message that names initmty.mod L473 and L476).
