kind: status
---
- 31 Dec 2026: M1.5 change 22 b: the term of the demand aggregates in
  EQ_ANNVAR (eqobjcst.tm L57-61, OBJANN YES with TIMESED YES) is
  translated (`annvar_dmas!`), and the refusal of OBJANN YES with MI_DMAS
  is narrowed to an aggregate with no MI_ESUB record (EPS is a record),
  which GAMS would generate with an empty term: refused by choice, for
  want of a reference. CI checks the term on demo12_edagg's fixture; the reference of
  demo12_objannagg and layers 1 to 3 are to come. The term seems to count
  a cost that EQ_OBJELS already holds (D73, a candidate).
