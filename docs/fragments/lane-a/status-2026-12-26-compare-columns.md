kind: status
---
- 26 Dec 2026: TIMES.Reference's comparison (`compare_symbol`, `compare_dumps`;
  src/reference/compare.jl) no longer skips a value column it cannot compare.
  The columns checked are every value column of the symbol's kind and any
  other column either side has, or those `columns` names; a column a side
  with records lacks is a difference, by name (`:column_missing_left` /
  `:column_missing_right`, or `:column_missing` when both sides lack it). A
  parameter compared with a variable of the same name used to pass and now
  fails. `columns=()` compares the keys alone, for every kind. No stored open
  dump or fixture lacks a value column (schema scan), so nothing was hidden.
