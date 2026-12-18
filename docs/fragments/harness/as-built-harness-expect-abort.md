kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
## Crafted cases made to abort, as built (18 Dec 2026)

`make_reference.py`'s `finish` marked CHECK on any non-zero GAMS return
code, so a crafted case made to stop with a FATAL QA error was CHECK on
every run. A case of `reference/crafted.toml` may now say how it must end:
`expect_abort = { returncode = 3, message = "*** FATAL QA ERROR" }`. Every
run of it must return that code, with an abort line of its listing
(`**** Exec Error ...`) holding the message; then it counts as a clean end.
Another code, another message, or a run that does not abort is CHECK, and a
missing dump is still CHECK. Each run records its abort lines
(`abort_lines`), the manifest the check (`abort_check`) and the status.
Only demo12_v498q is marked.

Check: `reference/python/test_expect_abort.py` (made-up manifests);
`finish` on a copy of demo12_v498q's v4.9.8 reference: CHECK without the
field, OK (aborted as expected) with it.
