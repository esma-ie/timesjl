kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## The QA log compare on Linux, as built (18 Dec 2026)

`qa_text` writes "\r\n" at each line end, as GAMS does on Windows. GAMS
54.6.1 on Linux writes "\n", so `qa_compare` (`src/prep/qalog.jl`), which
split both texts on "\r\n", failed every reference made on Linux on line 1.
It now treats the two line endings alike, in the prefix branch ("GAMS's log
goes on") too. What `qa_text` writes is unchanged, and so is the generated
LP.

Check: `test/unit/test_qalog.jl` (an "\n"-only log, complete and not; a
mismatch named by line); `scripts/m13_gate.jl` on the Linux-made reference
of demo12_dambase, from GAMS's input dump: QA log PASS (identical) at ppm
and presolve, both variants; `scripts/order_fingerprints.jl --check`: 67
fixtures IDENTICAL.
