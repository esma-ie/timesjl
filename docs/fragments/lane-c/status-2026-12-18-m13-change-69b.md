kind: status
---
- 18 Dec 2026: M1.3 change 69b: damage costs as elastic supply curves
  from a base run (DAM_ELAST 'N'; wrtbprice.mod L21-25, readbprice.mod
  L24-25 and L37-45, v4.9.8), carried in the base-price Arrow folder; the
  two refusals removed. Crafted cases demo12_dambase and demo12_damed;
  unit tests and the chain of the two runs from their DD files with
  TIMES.jl alone pass (`test/unit/test_elastic_dam.jl`). The GAMS
  references of both cases, and layers 1 to 3 on demo12_damed, follow.
