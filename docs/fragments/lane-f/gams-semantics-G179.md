kind: gams-semantics
---
+ | G179 | A set named whole in the domain of a LOOP, `LOOP(GR_GRID(J,TRACKC), ...)` with TRACKC(R,C), controls the pair of TRACKC, not R and C: inside it `GG_DENS(R,C)$((NOT GG_DENS(R,C))$GR_GRID(J,R,C)) = GG_DENS(TRACKC)` runs over every R and C. GAMS 54.6.1 (2 Jan 2027), gasgrids.vda of v4.9.8 itself in small programs on 680 random grids, compared with `gasgrids_main!`: equal. The same rule as G135. | gasgrids.vda L35 (`gasgrids_main!`, src/ext/vda/gasgrids.jl; M1.3 change 90). Change 61 had read the line as changing nothing |
