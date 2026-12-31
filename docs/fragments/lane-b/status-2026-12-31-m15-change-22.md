kind: status
---
- 31 Dec 2026: M1.5 change 22, first part: three crafted cases for the
  OBJANN YES combinations that change 11 refuses (demo12_objanndam,
  demo12_objannagg, demo12_objannstp), each an existing case plus one
  switch; no reference yet and no change to the translation. Read from the
  source: with DAM_COST data GAMS probably stops at compile time
  (eqobjcst.tm L56 reaches eqdamage.mod L96-104 before its declarations;
  U35), so D58's double count may never arise. The GAMS run of
  demo12_objanndam settles both.
