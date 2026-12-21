kind: harness-note
---
- Harness 0.3.11 (21 Dec 2026; q1 of 18 Dec 2026, answered no by James on 21 Dec 2026): a solve run whose GAMS solve is not model status 1 and solve status 1 (`solveinfo`, and every SOLVE in `solves` or `steps`), or has no codes recorded, makes the reference CHECK, with the raw codes on the status line (`solve_status_problems`). Until then the codes were only printed (18 Dec 2026). A case made to abort (`expect_abort`) is judged by its abort check alone.
