kind: request
target: docs/m15-plan.md
---
After M1.5 change 10 (SOLVE_NOW NO, "Change 10 as built"): in "Found by
the inventory, 14 Dec 2026", take "SOLVE_NOW NO (solve.mod L22; maindrv.mod
L114)" out of the list "Read by GAMS, neither translated nor refused in
`src/` today"; in the table of gaps of the second pass, the row "SOLVE_NOW
NO" is closed (its last cell: translated in change 10, `run_model` ends
after generation; crafted case demo12_solvenow, reference still to make),
and the count of pending lines that carry "gap:" goes down by one. In "The
changes", row 10: done. The row "GAMS_CGI WWW" of the same table cites
`src/run.jl` L211-217 for the SOLVE_NOW NO line of `run_model`: that line
is now in `solve_now_copy` (`src/run.jl`). `docs/m16-plan.md` L134 cites
the same lines.
