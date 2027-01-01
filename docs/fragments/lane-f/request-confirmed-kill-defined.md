kind: request
target: docs/discrepancies.md
---
A row in "GAMS semantics confirmed" (G number to be given), from a small
compile-only program:
| G? | `$KILL x` takes DEFINED away, also when an assignment to x was compiled before it; `$CLEAR x` does not. After `PARAMETER X(R) //; $KILL X`, `$IF DEFINED X` is false with no further statement and after a declaration alone (`PARAMETER X(R);`), and true after a data statement with no record (`//`, or `/` and `/` on two lines), with zeros alone (with or without `$ONEPS`) or with other records (GAMS 54.6.1, compile only, 1 Jan 2027; extends G40 and G125). | initmty.mod L202, L455 and init_ext.dsc L19 (RCAP_BLK; `dsc_empty_blocks!`, M1.7 change 2); the DD reader's `$KILL` (src/dd/compile.jl). |
