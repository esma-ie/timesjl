#!/usr/bin/env python3
"""Fragments: small files a lane writes in place of editing a shared document.

The rule (James, 14 Dec 2026): the shared documents (the decision log, the translation guide, the
milestone plans, the GAMS-to-Julia map, the lists of discrepancies, known differences and crafted
cases, README.md, CLAUDE.md, the dashboard, reference/suite.toml) belong to the managing session.
A lane (one agent on one piece of work, in its own branch) never edits them. It writes one small
file per item in ``docs/fragments/<lane>/``, and the managing session puts them into the shared
documents once a day with this tool. ``docs/fragments/README.md`` tells a lane how to write each
kind of fragment, with an example of each.

    python reference/python/fragments.py check
    python reference/python/fragments.py list
    python reference/python/fragments.py assemble --dry-run
    python reference/python/fragments.py assemble [--with-known-differences]

``check``     every fragment is well formed, names a known target and can be placed. Exit code 1
              otherwise. It writes nothing. CI runs it.
``list``      what is waiting, by target document. It writes nothing.
``assemble``  puts each fragment into its document and removes the fragment. All or nothing: if
              one fragment cannot be placed with certainty, the tool says why, writes nothing and
              ends with exit code 1. It never guesses a place.

What ``assemble`` never does:
- It never writes docs/decisions.md. Questions for James are printed as a ready-to-paste
  "Decisions for you" list and decision-log rows; only the managing session writes that file.
- It never adds a known-differences row without ``--with-known-differences``, because such a row
  needs James's explicit yes (CLAUDE.md).
- It never places a ``request`` (a change to README.md, CLAUDE.md, the dashboard, the suite file
  or any other place the tool has no rule for). It prints it for the managing session.
Questions, requests and held known-differences rows stay in the folder until someone removes them.

Standard library only; written for Python 3.12 and later.
"""

from __future__ import annotations

import argparse
import datetime
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
FRAGMENTS = "docs/fragments"

# The shared documents. A fragment's target must be one of them.
SHARED_FILES = (
    "docs/decisions.md",
    "docs/translation-guide.md",
    "docs/gams-julia-map.md",
    "reference/dd/README.md",
    "docs/discrepancies.md",
    "docs/known-differences.md",
    "README.md",
    "CLAUDE.md",
    "reference/suite.toml",
)
PLAN = re.compile(r"docs/m\d+-plan\.md")  # the milestone plans
DASHBOARD = "docs/dashboard/"  # everything below it


@dataclass(frozen=True)
class Table:
    """A table of a shared document that takes one fragment per row."""

    target: str
    header: str  # the table's header line, exactly as in the document
    number: str = ""  # numbered tables: what the first cell must look like (a regular expression)
    unique: bool = False  # the first cell of a new row must not be in the table yet
    remove: bool = False  # a fragment may take a row out
    gated: bool = False  # only with --with-known-differences


TABLES = {
    "map-row": Table(
        "docs/gams-julia-map.md",
        "| GAMS file | Lines | Julia file | Milestone | Status | Parity checked on |",
        remove=True,
    ),
    "unported-path": Table("docs/gams-julia-map.md", "| Path | Trigger in the data | Needed for |", remove=True),
    "discrepancy": Table(
        "docs/discrepancies.md",
        "| # | GAMS source | Documentation | Difference | Found in | Reported |",
        number=r"DP?\d+",
        unique=True,
    ),
    "unconfirmed": Table(
        "docs/discrepancies.md", "| # | Area | Question | How it will be settled |", number=r"U\d+", unique=True
    ),
    "gams-semantics": Table("docs/discrepancies.md", "| # | Behaviour | Used in |", number=r"G\d+", unique=True),
    "crafted-case": Table("reference/dd/README.md", "| Folder | Extends | What it adds | Made for |", unique=True),
    "known-difference": Table(
        "docs/known-differences.md",
        "| # | Component | Test model(s) | Difference | Justification | Approved by |",
        number=r"K\d+",
        unique=True,
        gated=True,
    ),
}

# Lists that take one fragment per item: (document, heading of the section the list ends).
LISTS = {
    "status": ("docs/translation-guide.md", "## Status"),
    "harness-note": ("docs/discrepancies.md", "## Harness notes"),
}

QUESTION_TARGET = "docs/decisions.md"
DEFAULTS = ("built-in", "not-built", "rule-level")

# The header lines each kind may have: (required, optional).
FIELDS = {
    **{k: ((), ("target",)) for k in TABLES},
    **{k: ((), ("target",)) for k in LISTS},
    "plan-row": (("target",), ()),
    "as-built": (("target", "before"), ()),
    "question": (("id", "title", "recommended", "default"), ("blocking", "target")),
    "request": (("target",), ()),
}
KIND_ORDER = list(FIELDS)

NAME = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]*")
FIELD = re.compile(r"([a-z][a-z-]*):[ \t]*(.*)")
SEPARATOR = re.compile(r"\|( *:?-+:? *\|)+ *")  # the |---|---| line under a table's header
HEADING = re.compile(r"(#{1,6}) \S")
FENCE = re.compile(r"(`{3,}|~{3,})(.*)")  # the line that opens or closes a code block
MONTHS = ("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")
DATE = re.compile(r"\b\d{1,2} (%s) 20\d\d\b" % "|".join(MONTHS))  # a date as the documents write it: 16 Dec 2026
NOT_A_YES = re.compile(r"\b(pending|refused|rejected|declined|not approved|no)\b", re.I)


class Stop(Exception):
    """A fragment cannot be placed with certainty. The message says why."""


@dataclass
class Fragment:
    rel: str  # its path from the repository root
    lane: str  # the folder it is in
    name: str  # its file name
    kind: str = ""
    fields: dict = field(default_factory=dict)
    body: list = field(default_factory=list)  # the text below the '---' line, without blank lines at either end
    minus: str = ""  # row kinds: the row as it stands in the document now
    plus: str = ""  # row kinds: the row to write
    problems: list = field(default_factory=list)

    @property
    def target(self) -> str:
        if self.kind in TABLES:
            return TABLES[self.kind].target
        if self.kind in LISTS:
            return LISTS[self.kind][0]
        if self.kind == "question":
            return QUESTION_TARGET
        return self.fields.get("target", "")

    @property
    def change(self) -> str:
        """What a row fragment does: add, replace or remove."""
        if self.plus and self.minus:
            return "replace"
        return "add" if self.plus else "remove"

    def first_line(self) -> str:
        return self.plus or self.minus or (self.body[0] if self.body else "")


# ---------------------------------------------------------------------------
# Reading and checking the fragments themselves
# ---------------------------------------------------------------------------


def natural(text: str) -> list:
    """Sort key that puts D9 before D10."""
    return [int(t) if t.isdigit() else t.lower() for t in re.split(r"(\d+)", text)]


def split_cells(row: str) -> list:
    """The cells of a table row. A | inside a cell is written \\| and does not split."""
    return [c.strip() for c in re.split(r"(?<!\\)\|", row.strip())[1:-1]]


def is_row(line: str) -> bool:
    s = line.strip()
    return len(s) > 2 and s.startswith("|") and s.endswith("|") and not SEPARATOR.fullmatch(s)


def is_shared(target: str) -> bool:
    return target in SHARED_FILES or bool(PLAN.fullmatch(target)) or target.startswith(DASHBOARD)


def parse_fragment(text: str, rel: str, lane: str, name: str, root: Path) -> Fragment:
    """Read one fragment file. What is wrong with it goes into its ``problems``."""
    f = Fragment(rel=rel, lane=lane, name=name)
    bad = f.problems.append
    lines = text.split("\n")
    if "---" not in [ln.rstrip() for ln in lines]:
        bad("no line '---' between the header (kind: ...) and the text")
        return f
    cut = [ln.rstrip() for ln in lines].index("---")
    for ln in lines[:cut]:
        if not ln.strip():
            continue
        m = FIELD.fullmatch(ln.rstrip())
        if not m:
            bad(f"header line not of the form 'name: value': {ln.strip()!r}")
        elif m.group(1) in f.fields or m.group(1) == "kind" and f.kind:
            bad(f"header line '{m.group(1)}' is given twice")
        elif m.group(1) == "kind":
            f.kind = m.group(2).strip()
        else:
            f.fields[m.group(1)] = m.group(2).strip()
    body = [ln.rstrip() for ln in lines[cut + 1 :]]
    while body and not body[0]:
        body.pop(0)
    while body and not body[-1]:
        body.pop()
    f.body = body
    if f.kind not in FIELDS:
        bad(f"kind {f.kind!r} is not one of: {', '.join(KIND_ORDER)}" if f.kind else "no 'kind:' line in the header")
        return f
    required, optional = FIELDS[f.kind]
    for k in required:
        if not f.fields.get(k):
            bad(f"header line '{k}:' is missing or empty")
    for k in f.fields:
        if k not in required + optional:
            bad(f"header line '{k}:' is not used by kind {f.kind}")
    if not body:
        bad("no text below the '---' line")
    if f.problems:
        return f
    _check_target(f, root)
    if f.kind in TABLES or f.kind == "plan-row":
        _check_rows(f)
    elif f.kind in LISTS:
        if not body[0].startswith("- "):
            bad("the text starts with '- ' (one item of the list)")
        if any(ln and not ln.startswith("  ") for ln in body[1:]) or "" in body:
            bad("one item only: its further lines start with two spaces, and it has no empty line")
    elif f.kind == "as-built":
        if not HEADING.match(body[0]):
            bad("the text starts with its own heading line (for example '## Change 3 as built (15 Dec 2026)')")
        if not HEADING.match(f.fields["before"]):
            bad("'before:' holds a heading line of the document, with its # signs (for example '## Gate')")
    elif f.kind == "question":
        if f.fields["default"] not in DEFAULTS:
            bad(f"'default:' is one of: {', '.join(DEFAULTS)}")
        if f.fields.get("blocking", "no") not in ("yes", "no"):
            bad("'blocking:' is yes or no")
    return f


def _check_target(f: Fragment, root: Path) -> None:
    bad = f.problems.append
    given = f.fields.get("target")
    if f.kind in TABLES or f.kind in LISTS or f.kind == "question":
        if given and given != f.target:
            bad(f"kind {f.kind} goes to {f.target}, not to {given!r} (leave 'target:' out)")
    elif f.kind in ("plan-row", "as-built"):
        if not PLAN.fullmatch(given):
            bad(f"target {given!r} is not a milestone plan (docs/m13-plan.md, docs/m15-plan.md, ...)")
        elif not (root / given).is_file():
            bad(f"target {given} does not exist")
    elif not is_shared(given):
        bad(f"target {given!r} is not a shared document (the list is in docs/fragments/README.md)")
    elif not given.startswith(DASHBOARD) and not (root / given).is_file():
        bad(f"target {given} does not exist")


def _check_rows(f: Fragment) -> None:
    """A row fragment: '+ | row |' is the row to write, '- | row |' the row as it stands now."""
    bad = f.problems.append
    table = TABLES.get(f.kind)
    for ln in f.body:
        if not ln:
            continue
        sign, row = ln[:2], ln[2:].strip()
        if sign not in ("+ ", "- "):
            bad("each line of the text starts with '+ ' (the row to write) or '- ' (the row as it stands now)")
            return
        if not is_row(row):
            bad(f"not a table row (it starts and ends with |): {row[:60]!r}")
            return
        if sign == "+ " and f.plus or sign == "- " and f.minus:
            bad("one row per fragment: at most one '+ ' line and one '- ' line")
            return
        if sign == "+ ":
            f.plus = row
        else:
            f.minus = row
    if f.plus == f.minus:
        bad("the '+ ' row and the '- ' row are the same")
    if f.kind == "plan-row" and f.change != "replace":
        bad("a plan-row changes a row that exists: it needs the '- ' row and the '+ ' row")
    if table and f.change == "remove" and not table.remove:
        bad(f"a {f.kind} row is never taken out; change it with a '- ' row and a '+ ' row")
    if table and f.plus:
        cells, want = split_cells(f.plus), len(split_cells(table.header))
        if len(cells) != want:
            bad(f"the row has {len(cells)} cells and the table has {want} (write a | inside a cell as \\|)")
        elif table.number and not re.fullmatch(table.number, cells[0]):
            bad(f"the first cell {cells[0]!r} is not a number of this table (it looks like {table.number})")
        elif not cells[0]:
            bad("the first cell is empty")
        elif table.unique and f.minus and split_cells(f.minus)[:1] != cells[:1]:
            was = "".join(split_cells(f.minus)[:1])
            bad(
                f"a changed row keeps its first cell: the '- ' row has {was!r} and the '+ ' row has "
                f"{cells[0]!r} (for a new number or name, write a request)"
            )


def load_fragments(root: Path) -> tuple:
    """Every fragment below docs/fragments, in a stable order, and the files that do not belong there."""
    folder = root / FRAGMENTS
    fragments, strays = [], []
    if not folder.is_dir():
        return fragments, strays
    for lane in sorted(folder.iterdir()):
        rel = f"{FRAGMENTS}/{lane.name}"
        if lane.name.startswith(".") or lane.name == "README.md" and lane.is_file():
            continue
        if not lane.is_dir():
            strays.append(f"{rel}: a fragment belongs in a lane's folder, {FRAGMENTS}/<lane>/")
            continue
        if not NAME.fullmatch(lane.name):
            strays.append(f"{rel}: a lane's folder name has letters, digits, '.', '-' and '_' only")
            continue
        for path in sorted(lane.iterdir()):
            frel = f"{rel}/{path.name}"
            if path.name.startswith("."):
                continue
            if path.is_dir() or not path.name.endswith(".md") or not NAME.fullmatch(path.name):
                strays.append(f"{frel}: a lane's folder holds fragment files only, named <name>.md")
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except UnicodeDecodeError:
                strays.append(f"{frel}: not a UTF-8 text file")
                continue
            fragments.append(parse_fragment(text, frel, lane.name, path.name, root))
    fragments.sort(key=order_key)
    ids = {}
    for f in fragments:
        if f.kind == "question" and not f.problems:
            first = ids.setdefault(f.fields["id"], f)
            if first is not f:
                f.problems.append(f"the question id {f.fields['id']!r} is also used by {first.rel}; each question has its own")
    return fragments, strays


def order_key(f: Fragment) -> tuple:
    """The order fragments are placed in: by document and kind, then numbered rows by their number
    and everything else by file name, then by lane. It does not depend on who ran the tool or when."""
    kind = KIND_ORDER.index(f.kind) if f.kind in FIELDS else len(KIND_ORDER)
    table = TABLES.get(f.kind)
    cells = split_cells(f.plus) if table and table.number and f.change == "add" else []
    by = cells[0] if cells else f.name  # a row without cells is reported by the check; here it must only sort
    return (f.target, kind, natural(by), f.lane, f.name)


# ---------------------------------------------------------------------------
# Finding the place in a document
# ---------------------------------------------------------------------------


def in_code(lines: list, rel: str) -> list:
    """For each line, whether it is inside a code block (where a # or | is not Markdown).

    A code block starts with a "fence": a line of three or more ` (or ~), with at most a word such
    as ``text`` after them. It ends at the next line that holds only a fence of the same sign, at
    least as long. So a block opened with four ` may show a line of three, and a line such as
    ```x``` (code inside a sentence) opens nothing. A block that is never closed makes every later
    heading uncertain, so the tool stops there.
    """
    flags, sign, length, opened = [], "", 0, 0
    for i, ln in enumerate(lines):
        m = FENCE.match(ln.strip())
        if not sign:
            opens = bool(m) and not (m.group(1)[0] == "`" and "`" in m.group(2))
            flags.append(opens)
            if opens:
                sign, length, opened = m.group(1)[0], len(m.group(1)), i
        else:
            flags.append(True)
            if m and m.group(1)[0] == sign and len(m.group(1)) >= length and not m.group(2).strip():
                sign = ""
    if sign:
        raise Stop(
            f"{rel}: the code block opened at line {opened + 1} ({sign * length}) is not closed, "
            f"so the tool cannot tell text from code below it; close the block first"
        )
    return flags


def find_table(lines: list, header: str, rel: str) -> tuple:
    """(index of the header line, index just after the last row) of the one table with this header."""
    code = in_code(lines, rel)
    hits = [
        i
        for i, ln in enumerate(lines[:-1])
        if not code[i] and ln.rstrip() == header and SEPARATOR.fullmatch(lines[i + 1].rstrip())
    ]
    if len(hits) != 1:
        raise Stop(f"{rel} has {len(hits)} tables with the header {header!r}; the tool needs exactly one")
    end = hits[0] + 2
    while end < len(lines) and lines[end].startswith("|"):
        end += 1
    after = end
    while after < len(lines) and not lines[after].strip():
        after += 1
    if end < after < len(lines) and lines[after].startswith("|"):
        if not (after + 1 < len(lines) and SEPARATOR.fullmatch(lines[after + 1].rstrip())):
            raise Stop(
                f"{rel}: the table {header!r} is broken by an empty line at line {end + 1} "
                f"(more rows follow it); take the empty line out first"
            )
    return hits[0], end


def find_line(lines: list, wanted: str, rel: str, what: str) -> int:
    """Index of the one line equal to ``wanted`` outside code blocks."""
    code = in_code(lines, rel)
    hits = [i for i, ln in enumerate(lines) if not code[i] and ln.rstrip() == wanted]
    if len(hits) != 1:
        raise Stop(f"{rel} has {len(hits)} lines equal to {what} {wanted!r}; the tool needs exactly one")
    return hits[0]


def blocks_at(lines: list, block: list) -> list:
    """Where ``block`` stands in ``lines``: the index just after each copy of it."""
    n = len(block)
    return [i + n for i in range(len(lines) - n + 1) if [ln.rstrip() for ln in lines[i : i + n]] == block]


def holds_item(lines: list, item: list) -> bool:
    """The list item is there, whole: not as the first lines of a longer item (whose further lines
    start with two spaces)."""
    return any(not lines[end : end + 1] or not lines[end].startswith("  ") for end in blocks_at(lines, item))


def holds_section(lines: list, section: list, code: list) -> bool:
    """The section is there, whole: after its text comes the next heading or the end of the document,
    not more text of a longer section."""
    for end in blocks_at(lines, section):
        while end < len(lines) and not lines[end].strip():
            end += 1
        if end == len(lines) or not code[end] and HEADING.match(lines[end]):
            return True
    return False


def place_row(lines: list, f: Fragment, table: Table) -> str:
    rel = table.target
    head, end = find_table(lines, table.header, rel)
    rows = range(head + 2, end)
    new = [i for i in rows if f.plus and lines[i].rstrip() == f.plus]
    old = [i for i in rows if f.minus and lines[i].rstrip() == f.minus]
    if f.change == "add":
        if new:
            return "already in the document"
        key = split_cells(f.plus)[0]
        if table.unique and any(split_cells(lines[i])[:1] == [key] for i in rows):
            raise Stop(f"{rel} already has a row {key!r} with other text; a new row needs a new first cell")
        lines.insert(end, f.plus)
        return "row added at the end of the table"
    if len(old) > 1:
        raise Stop(f"{rel} holds the '- ' row {len(old)} times; the tool needs exactly one")
    if f.change == "remove":
        if not old:
            raise Stop(f"the row to take out is not in {rel}: it was taken out already or its text has changed")
        del lines[old[0]]
        return "row taken out"
    if not old and new:
        return "already in the document"
    if not old:
        raise Stop(
            f"the '- ' row is not in {rel} as written: the row has changed since the fragment was written "
            f"(if two fragments change the same row, make one fragment of them by hand)"
        )
    if new:
        raise Stop(f"{rel} already holds the '+ ' row beside the '- ' row")
    lines[old[0]] = f.plus
    return "row changed"


def place_plan_row(lines: list, f: Fragment) -> str:
    rel = f.target
    code = in_code(lines, rel)
    new = [i for i, ln in enumerate(lines) if not code[i] and ln.rstrip() == f.plus]
    old = [i for i, ln in enumerate(lines) if not code[i] and ln.rstrip() == f.minus]
    if not old and len(new) == 1:
        return "already in the document"
    if len(old) != 1 or new:
        raise Stop(
            f"{rel} holds the '- ' row {len(old)} times and the '+ ' row {len(new)} times; "
            f"the tool needs the '- ' row once and the '+ ' row not at all"
        )
    top = old[0]
    while top > 0 and lines[top - 1].startswith("|"):
        top -= 1
    if top + 1 >= len(lines) or not SEPARATOR.fullmatch(lines[top + 1].rstrip()):
        raise Stop(f"{rel}: no header found above the row at line {old[0] + 1}")
    want, got = len(split_cells(lines[top])), len(split_cells(f.plus))
    if want != got:
        raise Stop(f"the '+ ' row has {got} cells and its table in {rel} has {want} (write a | inside a cell as \\|)")
    lines[old[0]] = f.plus
    return "row changed"


def place_item(lines: list, f: Fragment) -> str:
    """One more item at the end of the list that ends a section (a status line, a harness note)."""
    rel, heading = LISTS[f.kind]
    start = find_line(lines, heading, rel, "the heading")
    level, code = len(heading) - len(heading.lstrip("#")), in_code(lines, rel)
    end = len(lines)
    for i in range(start + 1, len(lines)):
        m = None if code[i] else HEADING.match(lines[i])
        if m and len(m.group(1)) <= level:
            end = i
            break
    if holds_item(lines[start:end], f.body):
        return "already in the document"
    last = end - 1
    while last > start and not lines[last].strip():
        last -= 1
    first = last
    while first > start and lines[first].startswith("  "):
        first -= 1
    if not lines[first].startswith("- "):
        raise Stop(f"{rel}: the section {heading!r} does not end with a list item, so the place is not certain")
    lines[last + 1 : last + 1] = f.body
    return f"item added at the end of {heading!r}"


def place_section(lines: list, f: Fragment) -> str:
    """A section of its own (an "as built" note) just before a named heading of a milestone plan."""
    rel, before = f.target, f.fields["before"]
    at = find_line(lines, before, rel, "the 'before:' heading")
    code = in_code(lines, rel)
    if holds_section(lines, f.body, code):
        return "already in the document"
    if any(not code[i] and ln.rstrip() == f.body[0] for i, ln in enumerate(lines)):
        raise Stop(f"{rel} already has a section {f.body[0]!r} with other text")
    new = f.body + [""]
    if at > 0 and lines[at - 1].strip():
        new = [""] + new
    lines[at:at] = new
    return f"section added before {before!r}"


def place(lines: list, f: Fragment) -> str:
    if f.kind in TABLES:
        return place_row(lines, f, TABLES[f.kind])
    if f.kind == "plan-row":
        return place_plan_row(lines, f)
    if f.kind in LISTS:
        return place_item(lines, f)
    return place_section(lines, f)


# ---------------------------------------------------------------------------
# The whole job
# ---------------------------------------------------------------------------


@dataclass
class Work:
    placed: list = field(default_factory=list)  # (fragment, what was done)
    kept: list = field(default_factory=list)  # (fragment, why it stays in the folder)
    stops: list = field(default_factory=list)  # messages: why nothing can be written
    texts: dict = field(default_factory=dict)  # document -> its new text, for the documents that change


def work_out(root: Path, fragments: list, with_known_differences: bool = False, trial: bool = False) -> Work:
    """Place every fragment in memory. Nothing is written here.

    ``trial`` is for ``check``: every fragment is tried, the known-differences rows too, to see that
    each has a certain place.
    """
    work, docs, before = Work(), {}, {}
    for f in fragments:
        if f.kind == "question":
            work.kept.append((f, "a question for James: printed above, never written to docs/decisions.md"))
            continue
        if f.kind == "request":
            work.kept.append((f, f"a change to {f.target} for the managing session to make by hand"))
            continue
        gated = f.kind in TABLES and TABLES[f.kind].gated
        if gated and not with_known_differences and not trial:
            work.kept.append((f, "a known difference needs James's explicit yes: --with-known-differences"))
            continue
        try:
            if gated and not trial and f.plus:
                approved = split_cells(f.plus)[-1]
                if not DATE.search(approved) or NOT_A_YES.search(approved):
                    raise Stop(
                        "its 'Approved by' cell must say who approved it and when, with the date written as "
                        f"16 Dec 2026 (it is empty, pending, a refusal or has no date: {approved!r})"
                    )
            if f.target not in docs:
                path = root / f.target
                if not path.is_file():
                    raise Stop(f"{f.target} does not exist")
                try:
                    text = path.read_bytes().decode("utf-8")
                except UnicodeDecodeError:
                    raise Stop(f"{f.target} is not a UTF-8 text file; the tool does not handle it") from None
                if "\r" in text:
                    raise Stop(f"{f.target} has Windows line endings; the tool does not handle them")
                docs[f.target], before[f.target] = text.split("\n"), text
            work.placed.append((f, place(docs[f.target], f)))
        except Stop as e:
            work.stops.append(f"{f.rel}: {e}")
    for target, lines in docs.items():
        if "\n".join(lines) != before[target]:
            work.texts[target] = "\n".join(lines)
    return work


def today() -> str:
    d = datetime.date.today()
    return f"{d.day} {MONTHS[d.month - 1]} {d.year}"


def sentence(text: str) -> str:
    """The text on one line, ending with a full stop if it has no end mark."""
    s = " ".join(text.split())
    return s if s.rstrip("\"')`*")[-1:] in (".", "?", "!") else s + "."


def cell(text: str) -> str:
    """Text made safe for a table cell: a | becomes \\|."""
    return re.sub(r"(?<!\\)\|", r"\\|", text)


def questions_text(questions: list, date: str) -> str:
    """The ready-to-paste text for the questions: the pull request's list and the decision-log rows."""
    tails = {
        "built-in": ("Built in: merging accepts it.", "Built in.", "a merge accepts it"),
        "not-built": (
            "Not built in: your call.",
            "No built-in default.",
            'a merge does not count; on "Open decisions" until James answers',
        ),
        "rule-level": (
            "Rule-level: it needs your explicit yes; a merge does not count.",
            "Rule-level: needs an explicit yes.",
            'a merge does not count; on "Open decisions" until James answers',
        ),
    }
    status = {"not-built": "Open; not built.", "rule-level": "Open; needs James's explicit yes."}
    out = ["## Decisions for you", ""]
    log = ["| # | Question | Decided | How |", "| --- | --- | --- | --- |"]
    waiting = {"yes": [], "no": []}
    for n, q in enumerate(questions, 1):
        x = q.fields
        ask, rec, tail = sentence(" ".join(q.body)), sentence(x["recommended"]), tails[x["default"]]
        out.append(f"{n}. **{sentence(x['title'])}** ({x['id']}) {ask} Recommended: {rec} {tail[0]}")
        log.append(f"| {n} | {cell(x['id'])}: {cell(ask)} Recommended: {cell(rec)} {tail[1]} | open | {tail[2]} |")
        if x["default"] != "built-in":
            waiting[x.get("blocking", "no")].append(
                f"| {date} | #PRNUM d{n} | {cell(x['id'])}: {cell(ask)} | {cell(rec)} | {status[x['default']]} |"
            )
    out += ["", "Rows for the pull request's section of docs/decisions.md:", ""] + log
    for answer, title in (("yes", "Blocking"), ("no", "Not blocking")):
        if waiting[answer]:
            out += ["", f'Rows for "Open decisions", {title} (| Asked | Where | Question | Recommended | Status |):', ""]
            out += waiting[answer]
    if waiting["yes"] or waiting["no"]:
        out += ["", "#PRNUM stands for the pull request's number: put the number in. If the pull request's"]
        out += ["list has other questions too, renumber 1, 2, ... and d1, d2, ... to match it."]
    return "\n".join(out)


def report_problems(fragments: list, strays: list) -> int:
    """Print what is wrong with the fragment files themselves. Returns the number of problems."""
    lines = list(strays) + [f"{f.rel}: {p}" for f in fragments for p in f.problems]
    for ln in lines:
        print(ln)
    return len(lines)


def cmd_check(root: Path) -> int:
    fragments, strays = load_fragments(root)
    bad = report_problems(fragments, strays)
    work = work_out(root, [f for f in fragments if not f.problems], trial=True)
    for s in work.stops:
        print(s)
    bad += len(work.stops)
    if bad:
        print(f"\n{bad} problem(s) in {len(fragments)} fragment(s). See {FRAGMENTS}/README.md.")
        return 1
    print(f"{len(fragments)} fragment(s): all well formed, each with a known target and a certain place.")
    return 0


def cmd_list(root: Path) -> int:
    fragments, strays = load_fragments(root)
    if not fragments and not strays:
        print("No fragments are waiting.")
        return 0
    target = None
    for f in fragments:
        if f.target != target:
            target = f.target
            count = sum(1 for g in fragments if g.target == target)
            print(f"\n{target or '(no known target)'}: {count}")
        what = f.kind + (" " + f.change if f.plus or f.minus else "") if not f.problems else "NOT WELL FORMED"
        print(f"  {what:24} {f.rel}")
        print(f"  {'':24} {f.first_line()[:90]}")
    if report_problems([], strays) or any(f.problems for f in fragments):
        print("\nSome files are not well formed: run 'fragments.py check' for the reasons.")
    return 0


def cmd_assemble(root: Path, dry_run: bool, with_known_differences: bool, date: str) -> int:
    fragments, strays = load_fragments(root)
    bad = report_problems(fragments, strays)
    work = work_out(root, [f for f in fragments if not f.problems], with_known_differences)
    for s in work.stops:
        print(s)
    if bad or work.stops:
        print(f"\nStopped: {bad + len(work.stops)} problem(s). Nothing was written and no fragment was removed.")
        return 1
    if not fragments:
        print("No fragments are waiting. Nothing to do.")
        return 0
    would = "would be: " if dry_run else ""
    target = None
    for f, done in work.placed:
        if f.target != target:
            target = f.target
            print(f"\n{target}")
        print(f"  {would}{done}: {f.rel}")
    if not dry_run:
        for target, text in work.texts.items():
            (root / target).write_bytes(text.encode("utf-8"))
        for f, _ in work.placed:
            (root / f.rel).unlink()
        for lane in {f.lane for f, _ in work.placed}:
            folder = root / FRAGMENTS / lane
            if not any(folder.iterdir()):
                folder.rmdir()
    questions = [f for f, _ in work.kept if f.kind == "question"]
    if questions:
        print(f"\n{len(questions)} question(s) for James. Paste them; the tool does not write {QUESTION_TARGET}.\n")
        print(questions_text(questions, date))
    for f, _ in work.kept:
        if f.kind == "request":
            print(f"\nBy hand, in {f.target} (from {f.rel}):")
            print("\n".join("  " + ln for ln in f.body))
    if work.kept:
        print("\nStill in the folder (the tool never removes these):")
        for f, why in work.kept:
            print(f"  {f.rel}: {why}")
        print("When each is pasted, done or approved and assembled, remove it: git rm <file>")
    n, changed = len(work.placed), len(work.texts)
    if dry_run:
        print(f"\nDry run: {n} fragment(s) would be placed in {changed} document(s). Nothing was written.")
    else:
        print(f"\n{n} fragment(s) placed and removed; {changed} document(s) changed. Review with: git diff")
    return 0


def main(argv=None) -> int:
    p = argparse.ArgumentParser(
        prog="fragments.py",
        description="Check, list and assemble the fragments lanes write for the shared documents "
        f"({FRAGMENTS}/README.md).",
    )
    p.add_argument("--root", type=Path, default=REPO, help="the repository folder (default: this clone)")
    sub = p.add_subparsers(dest="command", required=True)
    sub.add_parser("check", help="every fragment is well formed and has a certain place; exit code 1 otherwise")
    sub.add_parser("list", help="what is waiting, by target document")
    a = sub.add_parser("assemble", help="put each fragment into its document, then remove the fragment")
    a.add_argument("--dry-run", action="store_true", help="say what would be done; write nothing")
    a.add_argument(
        "--with-known-differences",
        action="store_true",
        help="also place the known-differences rows (only after James's explicit yes to each)",
    )
    a.add_argument("--date", default=None, help="the date printed in the decision-log rows (default: today)")
    args = p.parse_args(argv)
    root = args.root.resolve()
    if args.command == "check":
        return cmd_check(root)
    if args.command == "list":
        return cmd_list(root)
    return cmd_assemble(root, args.dry_run, args.with_known_differences, args.date or today())


if __name__ == "__main__":
    sys.exit(main())
