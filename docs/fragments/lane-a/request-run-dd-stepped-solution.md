kind: request
target: README.md
---
M1.6 change 1 (18 Dec 2026). In the Quick start's list of what `demo12_out`
holds, the `solution/` item could end: "(layout, names and units:
[docs/arrow-v1.md](docs/arrow-v1.md)); a stepped run writes one folder per
step, `steps/<k>/solution/`, in its place."

Outside the shared documents, for the managing session to claim or do:
`scripts/run_dd.jl` L24-26 still says the solution of a stepped run "is not
written to <out>/solution/ yet (M1.6)". Suggested: "with --solve the run is
solved step by step (`solve_stepped!`, solve.stp; one line per step), and the
solution of each step is written to <out>/steps/<k>/solution/
(docs/arrow-v1.md)."
