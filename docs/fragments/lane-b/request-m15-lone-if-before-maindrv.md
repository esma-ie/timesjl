kind: request
target: docs/discrepancies.md
---
Found at the second reading of M1.5 change 10, older than that change
(the managing session gives the number): a run file with a lone
`$IF <condition>` on the line just before `$BATINCLUDE maindrv.mod`. In
GAMS a `$IF` with nothing after its condition governs the next line, here
the include of maindrv.mod. `run_model` (`solve_now_copy`, `src/run.jl`)
puts its own lines between the two: `$BATINCLUDE tjl_solve_now.inc`, then
`$SET SOLVE_NOW NO`. So the `$IF` now governs the include of
`tjl_solve_now.inc` and not maindrv.mod; before change 10 it governed the
`$SET SOLVE_NOW NO` line. With a false condition GAMS skips maindrv.mod
and TIMES.jl runs it. No run file of the suite or of the crafted cases
has such a line. Not changed.
