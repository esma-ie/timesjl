kind: map-row
---
+ | `times2veda.vdd` | L1-163: the definition file of GAMS's tool `gdx2veda` for the `.vd`, `.vde` and `.vds` files | `src/report/vdwrite.jl` (`TIMES2VEDA`, `write_veda`, `write_vd`, `write_vde`, `write_vds`, `veda_errors`) | M1.6 (17) | built, not called by `run_model` yet (change 18); times2veda_stc.vdd is m16-q10 | from GAMS's `final/`, against `vd/` and `vd_highs/` on the 495 sets of files there on 1 Jan 2027 (crafted cases and open models): no difference, `.vd` byte for byte (workstation, not CI); a hand-made case against what `gdx2veda` wrote for it (CI) |
