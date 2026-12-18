kind: status
---
- 18 Dec 2026: harness, `qa_compare` (`src/prep/qalog.jl`): "\r\n" and "\n"
  end a line alike, so the QA log of a reference made on Linux compares.
  `scripts/m13_gate.jl` on the Linux-made reference of demo12_dambase: QA
  log PASS (identical) at ppm and presolve, both variants. Order
  fingerprints unchanged (67 fixtures IDENTICAL).
