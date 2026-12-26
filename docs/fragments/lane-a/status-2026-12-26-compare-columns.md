kind: status
---
- 26 Dec 2026: TIMES.Reference's comparison (`compare_symbol`, `compare_dumps`;
  src/reference/compare.jl) no longer skips a value column it cannot compare:
  a column one side with records lacks is a difference, by name
  (`:column_missing_left` / `:column_missing_right`), and so is a parameter
  without `value` on both sides (`:column_missing`); `columns=()` compares the
  keys alone. No stored open dump lacks a value column (schema scan of the
  references and fixtures), so nothing was hidden.
