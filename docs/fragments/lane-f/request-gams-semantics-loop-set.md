kind: request
target: docs/discrepancies.md
---
A row for "GAMS semantics confirmed", with a G number of the managing session's choice:

| G.. | A set named in the domain of a LOOP, `LOOP(GR_GRID(J,TRACKC), ...)` with TRACKC(R,C), controls the pair of TRACKC, not R and C: an assignment inside it to `GG_DENS(R,C)$((NOT GG_DENS(R,C))$GR_GRID(J,R,C)) = GG_DENS(TRACKC)` runs over every R and C. Run with gasgrids.vda of v4.9.8 itself (GAMS 54.6.1, 2 Jan 2027) on 160 random grids, compared with `gasgrids_main!`: equal. | gasgrids.vda L35 (`gasgrids_main!`, src/ext/vda/gasgrids.jl; M1.7 change 3). M1.3 change 61 had read it as changing nothing |
