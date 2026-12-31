kind: crafted-case
---
+ | `demo12_qavda/` | `demo12_qa/` | `demo12_qavda.run`: `demo12_qa.run` without its `$SET VDA YES` line. It reads `qa.dd` from `demo12_qa/` | M1.5 change 18, 31 Dec 2026: VDA is YES from initmty.vda L8, so the extended QA checks run in GAMS (pp_qack.mod L212-213) and, since this change, in TIMES.jl: the model and the QA log of demo12_qa. The run file the refusal of #223 d1 stopped until then. Reference to make |
