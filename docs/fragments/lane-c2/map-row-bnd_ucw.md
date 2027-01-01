kind: map-row
---
- | `bnd_ucw.mod`, `bnd_ucv.mod` | bnd_ucw L2-12, bnd_ucv L2-18 | `src/model/bndmain.jl` (`bnd_ucw!`) | M1.1 | done for the six VAR_UC* families; STAGES parts refused | demo12 reduce_off (CI), through the whole-matrix check (layer 2) |
+ | `bnd_ucw.mod`, `bnd_ucv.mod` | bnd_ucw L13-21, bnd_ucv L22-35 | `src/model/bndmain.jl` (`bnd_ucw!`) | M1.1 | done for the six VAR_UC* families; the STAGES parts (bnd_ucw L12, L23-25; bnd_ucv L37-54) translated in M1.3 change 74d (`src/ext/stc/bounds.jl`), a STAGES run still refused | demo12 reduce_off (CI), through the whole-matrix check (layer 2) |
