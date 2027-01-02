kind: request
target: docs/m13-plan.md
---
A new row in the table of changes (columns as in the row of change 61), for M1.3 change 90:

| 90 | Two faults of change 61 in the gas grids, built with M1.7 change 3: a grid node without GG_DENS takes the density of the first node of its grid that has one (L35, read before as changing nothing), and explicit zeros (EPS) in the GG_* data stay where GAMS keeps them. With them, the compile-time count of GG_KGF (L8): the block runs also when GG_KGF is emptied later | gasgrids.vda 8, 35, 46-94 | gasgrids.vda itself run by GAMS on random grids (test/unit/test_gasgrids_mip.jl); demo12_gg and demo12_gg2 unchanged ("Change 90 as built") |
