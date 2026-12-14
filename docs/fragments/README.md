# Fragments: how a lane adds to a shared document

Several agents work on TIMES.jl at once. Each one is a **lane**: one agent on
one piece of work, on its own branch. In November 2026 the merge conflicts
between lanes were almost all in a few documents that every change touches.

The rule (James, 14 Dec 2026): **the shared documents belong to the managing
session**, the one Claude session that briefs the lanes and opens the daily
pull request. **A lane never edits a shared document.** It writes a
**fragment**: one small file per item, in its own folder here. Once a day the
managing session runs a tool that puts every fragment into its document and
removes the fragment.

The shared documents:

- `docs/decisions.md`
- `docs/translation-guide.md`
- the milestone plans (`docs/m13-plan.md`, `docs/m15-plan.md`, `docs/m16-plan.md`, ...)
- `docs/gams-julia-map.md`
- `docs/discrepancies.md`
- `docs/known-differences.md`
- `reference/dd/README.md`
- `README.md`, `CLAUDE.md`
- everything in `docs/dashboard/`
- `reference/suite.toml`

## For a lane: writing a fragment

1. Make a folder with your lane's name: `docs/fragments/<lane>/` (letters,
   digits, `-`, `_` and `.` only, for example `docs/fragments/reports-a/`).
2. Write one file per item. Its name ends with `.md` and has the same
   characters as a folder name. By custom it is `<kind>-<something short>.md`,
   for example `discrepancy-D48.md`; the tool reads the kind from the header,
   not from the name. One row, one note or one question per file.
3. A fragment has a **header** (a few `name: value` lines, one of them
   `kind:`, by custom the first), then a line with only `---`, then the
   **text**.
4. Check it before you commit:

   ```
   python reference/python/fragments.py check
   ```

   It says "all well formed" or names the file and what is wrong with it.
   The same check runs in CI (the automatic checks GitHub runs on every pull
   request).
5. Name your fragments in your handoff note.

Numbers (D48, U9, G64, K5, change numbers, question ids) are given by the
managing session in your brief. Do not pick one yourself. Two questions with
the same id do not pass the check.

### The kinds

| `kind:` | Goes to | What it does | Header lines besides `kind:` |
| --- | --- | --- | --- |
| `map-row` | `docs/gams-julia-map.md`, the main table | adds, changes or takes out a row | none |
| `unported-path` | `docs/gams-julia-map.md`, "Untranslated paths that stop generation" | adds, changes or takes out a row | none |
| `discrepancy` | `docs/discrepancies.md`, the first table (D numbers) | adds or changes a row | none |
| `unconfirmed` | `docs/discrepancies.md`, "Unconfirmed behaviour" (U numbers) | adds or changes a row | none |
| `gams-semantics` | `docs/discrepancies.md`, "GAMS semantics confirmed" (G numbers) | adds or changes a row | none |
| `harness-note` | `docs/discrepancies.md`, "Harness notes" | adds an item at the end of the list | none |
| `crafted-case` | `reference/dd/README.md`, the table of crafted cases | adds or changes a row | none |
| `known-difference` | `docs/known-differences.md` (K numbers) | adds or changes a row, only after James's explicit yes | none |
| `status` | `docs/translation-guide.md`, "Status" | adds an item at the end of the list | none |
| `plan-row` | a milestone plan | changes one row of a table | `target:` |
| `as-built` | a milestone plan | adds a section of its own just before a heading you name | `target:`, `before:` |
| `question` | nowhere: printed for the managing session | a question for James, with its recommendation | `id:`, `title:`, `recommended:`, `default:`; `blocking:` if wanted (`no` when left out) |
| `request` | nowhere: printed for the managing session | any other change to a shared document, in words | `target:` |

### Table rows: `+` and `-`

In the kinds that hold a table row, each line of the text starts with a sign:

- `+ ` is the row to write.
- `- ` is the row **as it stands in the document now**, copied exactly, whole.

A `+` row alone adds a row at the end of the table. A `-` row and a `+` row
together change that row in place. A `-` row alone takes the row out (only
in the two tables of the GAMS-to-Julia map).

The `-` row must be an exact copy. If another lane has changed the row since
you copied it, the tool stops and says so, and the managing session combines
the two changes by hand. That is on purpose: the tool never overwrites text
it has not been shown.

A `|` inside a cell is written `\|`, as in any Markdown table. The row must
have as many cells as the table has columns.

A changed row keeps its first cell (its number, or the folder of a crafted
case); in the two tables of the map the first cell may change too. For a new
number or folder name, write a `request`.

### One worked example of each kind

The examples show the form. Their content is made up, except the `-` rows,
which are real rows of the documents on 14 Dec 2026.

**A new row in the GAMS-to-Julia map** (`docs/fragments/reports-a/map-row-solsetv.md`):

```text
kind: map-row
---
+ | `solsetv.v3` | L9-194 (rptmain.mod L10-23) | `src/report/solsetv.jl` (`solsetv!`) | M1.6 (3) | done | layer 4 on demo12 reduce_off (CI) |
```

**A changed row in the map** (`docs/fragments/reports-a/map-row-rptmain.md`):

```text
kind: map-row
---
- | `rptmain.mod` | — | — | M1.6 | not started | — |
+ | `rptmain.mod` | L10-23 | `src/report/rptmain.jl` (`rptmain!`) | M1.6 (3) | in progress: the flat sets; the reports themselves follow | layer 4 on demo12 reduce_off (CI) |
```

**A path that no longer stops generation** (`docs/fragments/lane-c/unported-path-var-dem.md`):

```text
kind: unported-path
---
- | `eqcombal.mod` L110, `VAR_DEM` | `RD_NLP` non-empty | — (non-linear) |
```

**A discrepancy between the GAMS code and the documentation** (`docs/fragments/reports-a/discrepancy-D48.md`):

```text
kind: discrepancy
---
+ | D48 | `rptlite.rpt` L140-143 | Part II §3.3, PAR_FLO | (example) Part II describes the flow level per timeslice of the process; GAMS reports it at the timeslice level of the commodity. | M1.6 change 5 | no |
```

**Behaviour that could not be confirmed from the source** (`docs/fragments/reports-a/unconfirmed-U9.md`):

```text
kind: unconfirmed
---
+ | U9 | Reports, cleared symbols | (example) Whether `final/` shows a symbol that the reports fill and clear again. | Settled by M1.6 change 2, on the demo12 reference. |
```

**GAMS language behaviour checked with a small program** (`docs/fragments/reports-a/gams-semantics-G64.md`):

```text
kind: gams-semantics
---
+ | G64 | (example) `x.L(i) $= y(i)` leaves the level alone where `y(i)` is zero, GAMS 54.6.1 (15 Dec 2026, a small program). | `rptlite.rpt` L122-133 (M1.6 change 4). |
```

**A note about the reference harness** (`docs/fragments/harness/harness-note-vd-header.md`). One
list item; its further lines, if any, start with two spaces:

```text
kind: harness-note
---
- (example) `gdx2veda` writes the date of the run in the first line of a `.vd` file; the comparison skips that line (harness 0.3.11, 15 Dec 2026).
```

**A crafted case** (`docs/fragments/reports-a/crafted-case-demo12_rptopt.md`):

```text
kind: crafted-case
---
+ | `demo12_rptopt/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_rptopt.run`: `demo12.run` with the include of `rptopt.dd`. `rptopt.dd`: (example) three RPT_OPT settings | M1.6 change 12, 15 Dec 2026: the report options. |
```

**A known difference from GAMS** (`docs/fragments/reports-a/known-difference-K5.md`). It is
never placed until James has said yes to it; the managing session then writes his
answer into the last cell and assembles it with `--with-known-differences`:

```text
kind: known-difference
---
+ | K5 | (example) The date line of a `.vd` file (`src/report/veda.jl`, M1.6 change 17) | every model | GAMS writes the date and time of its run; TIMES.jl writes its own. | The line holds no model result; every other line is compared at 1e-6. | pending James |
```

**A status line for the translation guide** (`docs/fragments/reports-a/status-2026-12-15-m16-change-03.md`):

```text
kind: status
---
- 15 Dec 2026: (example) M1.6 change 3: the flat sets and descriptions for
  Veda (rptmain.mod L10-23, solsetv.v3 L9-194). Layer 4 PASS on demo12,
  both variants.
```

**A changed row in a milestone plan** (`docs/fragments/reports-a/plan-row-m16-change-20.md`):

```text
kind: plan-row
target: docs/m16-plan.md
---
- | 20 | par_uc.rpt, with VAR_UC not YES; after M1.5 translates that option | par_uc.rpt (29; rptlite.rpt L161-164) | layer 4 on M1.5's crafted case |
+ | 20 | Done, 15 Dec 2026 ("Change 20 as built", below). par_uc.rpt, with VAR_UC not YES | par_uc.rpt (29; rptlite.rpt L161-164) | layer 4 on M1.5's crafted case |
```

**An "as built" note in a milestone plan** (`docs/fragments/reports-a/as-built-m16-change-20.md`).
The text starts with its own heading. `before:` is a heading that is already in
the plan, copied exactly with its `#` signs; the note goes just above it:

```text
kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 20 as built (15 Dec 2026)

(example) `par_uc!` in `src/report/par_uc.jl` follows par_uc.rpt L1-29 line
for line. It runs only when VAR_UC is not YES.

Check: layer 4 on the crafted case, both variants.
```

**A question for James** (`docs/fragments/reports-a/question-m16-q12.md`). Every question
carries a recommendation. `default:` says what a merge means for it:
`built-in` (the change already does what is recommended, so merging accepts it),
`not-built` (nothing is built: it stays open until James answers) or
`rule-level` (a known difference, a licence or test-data question, or a departure
from the rules or the plan: it needs his explicit yes, and a merge never counts).
`blocking:` is `yes` when other work waits for the answer:

```text
kind: question
id: m16-q12
title: The date line of a .vd file
recommended: yes, as known difference K5
default: rule-level
blocking: no
---
(example) GAMS writes the date and time of its own run in the first line of
a `.vd` file. May TIMES.jl write its own date there, and the comparison skip
that line?
```

**Anything else** (`docs/fragments/reports-a/request-readme-reports.md`): a change to
`README.md`, `CLAUDE.md`, the dashboard, `reference/suite.toml` or any place
this page has no kind for. Say in words what should change; the managing
session does it by hand:

```text
kind: request
target: README.md
---
(example) In "What works today", add one line: the Veda `.vd` files are
written by `run_model` from M1.6 change 18 on.
```

## For the managing session: assembling

```
python reference/python/fragments.py list
python reference/python/fragments.py assemble --dry-run
python reference/python/fragments.py assemble
git diff
```

- `list` shows what is waiting, by document. It changes nothing.
- `assemble --dry-run` says what would be done. It changes nothing.
- `assemble` puts each fragment into its document and removes the fragment
  file. Then read `git diff` and commit.

What the tool does and does not do:

- **All or nothing.** If one fragment cannot be placed with certainty (a
  table or heading it needs is missing or is there twice, a number is
  taken, a `-` row is no longer in the document as written, a code block of
  the document is opened and not closed), the tool says which file and why,
  writes nothing and removes nothing. It never guesses a place.
- **A stable order.** Fragments are placed document by document: numbered
  rows by their number (D48 before D49), everything else by file name, then
  by lane. The result does not depend on who runs the tool or when.
- **Running it twice changes nothing more.** A fragment whose row, whole
  list item or whole section is already in the document is only removed.
- **Questions are never written to `docs/decisions.md`.** The tool prints
  them as a "Decisions for you" list for the pull request and as rows for
  the decision log, ready to paste. Only the managing session writes that
  file.
- **A known difference is never placed without
  `--with-known-differences`**, and then only if its "Approved by" cell says
  who approved it and when (a date written as 16 Dec 2026, and no "pending",
  "refused" or "no"). It needs James's explicit yes (`CLAUDE.md`).
- **Requests are printed, not placed.**
- Questions, requests and known differences that were not placed stay in the
  folder. Remove each one with `git rm` when it is pasted, done, or approved
  and assembled.

The tool is `reference/python/fragments.py` (Python's standard library
only); its tests are `reference/python/test_fragments.py`.
