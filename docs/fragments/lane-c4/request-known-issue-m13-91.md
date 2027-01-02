kind: request
target: docs/translation-guide.md
---
For `docs/release-notes.md`, "Known issues", v27.0.0 (`gsubst` and `ginclude!` of the tag, checked with its own reader; corrected by M1.3 change 91). Text:

"- If your run file or data files set an end-of-line comment sign (`$EOLCOM !`), do not put such a comment on a line that starts with `$`.
  In `$SETGLOBAL DSC YES ! lumpy` TIMES.jl takes `YES ! lumpy` as the value, GAMS takes `YES`: an option can then be off without a message, or the run stops.
  Also, `%0`, `%01` and `%$` stay as written where GAMS replaces them. No run file of the test suite does either."
