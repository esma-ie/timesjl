kind: gams-semantics
---
+ | G168 | `$IFI EXIST gamssave\nul` on Linux, GAMS 54.6.1 (1 Jan 2027, small programs). False with a folder `gamssave`, empty or with a file `nul` in it; true only when a file is named `gamssave\nul`, backslash included. So on Linux GDXPATH stays empty whether the folder is there or not. | initmty.mod L416 (`src/dd/compile.jl`, which does not follow it; `test/unit/test_m15_options.jl`; M1.5 change 17). |
