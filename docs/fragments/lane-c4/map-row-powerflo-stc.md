kind: map-row
---
+ | `powerflo.vda` and `gasgrids.vda` under STAGES | powerflo.vda L209-219, L224, L231, L247, L254-370, L398-434; init_ext.vda L133 (v4.9.8) | `src/ext/vda/powerflo.jl` (`powerflo_vars!`), `src/ext/vda/cstbal.jl` (`eq_objbal!`) | M1.3 (74f; the tags of the rows: 73) | done for a model with the stochastic tags; a STAGES run stays refused. gasgrids.vda has no rows there (GG_KGF is cleared). Left: the reports (L437-459), a SENSIS run (change 76) | `test/unit/test_stc_grid.jl`; the crafted case demo12_stcgrid, its GAMS reference to be made |
