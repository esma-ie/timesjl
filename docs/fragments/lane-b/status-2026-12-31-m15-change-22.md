kind: status
---
- 31 Dec 2026: M1.5 change 22, first part: three crafted cases for the
  OBJANN YES combinations that change 11 refuses (demo12_objanndam,
  demo12_objannagg, demo12_objannstp), each an existing case plus one
  switch. With DAM_COST data GAMS stops at compile time (eqobjcst.tm L56
  reaches eqdamage.mod L96-104 before its declarations; read first, then
  run on demo12_objanndam: G107, U35), so D58's double count never
  arises and the refusal stays; that run file is kept outside the crafted
  list.
