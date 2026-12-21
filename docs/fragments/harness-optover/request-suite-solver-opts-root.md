kind: request
target: reference/suite.toml
---
Harness 0.3.11 (lane harness-optover, 21 Dec 2026) reads a new optional key,
`solver_opt_override_dir` (reference/README.md, "Solver option files and the
reference override"). Nothing in the suite uses it yet; no line is needed
until the first override file is written. When it is:

1. Once, just above the first `[[model]]` table header (line 134 on
   21 Dec 2026; the header comments also contain the text `[[model]]`, so
   not there), add a table of in-repository roots, resolved against
   `reference/` (tried on a copy of suite.toml, 21 Dec 2026):

       [roots]
       solver_opts = "solver_opts"

2. In the model's `[[model]]` entry, after its `solver_opt_dir` line:

       solver_opt_override_dir = "{solver_opts}/<model name>"

3. Write the override as `reference/solver_opts/<model name>/<solver>.opt`
   (or `.../<model name>/<variant>/<solver>.opt` for one variant only),
   starting with a comment that says what it changes from the model's own
   file and why. A model with `redistribute = "public"` must use this
   in-repository root (`test_suite.py`, `override_problems`); a model that is
   not public may use a local root, e.g. `"{<its root>}/<folder>"`.

4. Add `reference/solver_opts/` and its root to the table of roots in the
   header comment of suite.toml.

The references of that model are then made again (harness 0.3.11), and the
manifest's `solver_options_source` shows `"override": true`.
