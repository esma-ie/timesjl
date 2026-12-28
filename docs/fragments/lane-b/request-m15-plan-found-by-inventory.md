kind: request
target: docs/m15-plan.md
---
In "Found by the inventory, 14 Dec 2026", list "Read by GAMS, neither
translated nor refused in `src/` today": every item but three is now
refused by the DD reader (M1.5 change 8, "Change 8 as built"): DAMAGE NO
and SOLVE_NOW NO wait for changes 9 and 10, and "an option set where
`run_switches` does not read it" stays open, moved to change 18 by the
split of 28 Dec 2026 (James: "Yes Change 8 split"). Add to that list a
run file's own `$SET DSC YES` on a model without discrete data (found
28 Dec 2026, DSC's pending line in `scripts/m15_controls.toml`; change 18). The table
of "The changes" has rows 1 to 7 only: add rows 8 to 17 as the brief of
27 Dec 2026 numbers them, with 8 marked done, and row 18, "run switches
read as GAMS compiles them" (the split of change 8, James, 28 Dec 2026: an
option the translated code takes from `run_switches` set in a form GAMS reads
otherwise, TIMESED's `$SETGLOBAL` reset by setglobs.gms L339 among them). README.md, "Not translated
yet": the run options change 8 refuses (`scripts/release_refusals.jl`
lists them from `src/dd/controls.jl`).
