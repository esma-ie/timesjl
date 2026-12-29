kind: status
---
- 26 Dec 2026: M1.6 change 2: the layer 4 tool. `postsolve/` loaded as the
  state the reports start from (`postsolve_state`, without loss), the
  translated reports run on it, the result compared with `final/` at 1e-6
  (`layer4`), the record order included, in GAMS's label order from the
  reference's pre-solve GDX file (m16-q13 (b), G71); the Veda files parsed and compared (`read_veda`,
  `compare_veda`); the command `scripts/layer4.jl`. With no report
  translated, the work list on demo12 is 70 symbols (`reduce_off`) and 72
  (`as_run`).
