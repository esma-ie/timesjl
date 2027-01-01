kind: harness-note
---
- `scripts/m13_replay.jl` on Linux (1 Jan 2027). Its GAMS step stopped at compile time (error 282): `scripts/ppmain_replay.jl` gave ppm_ext.vda the argument `VDA`, so its L58 looked for `pp_actef.VDA`, and the file is `pp_actef.vda`. The argument is now `vda`; its only use in ppm_ext.vda is that file name. The harness's own runs are not touched: they use `filecase=4`.
