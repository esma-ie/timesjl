"""Tests for fragments.py: the small files a lane writes in place of editing a shared document.

No GAMS and no Julia. Every test works in a folder of its own that holds small copies of the shared
documents (reference/python/testdata/fragments: the real headings and tables with a few real rows).
The live documents are only read, by the last class, to see that the tables and headings the tool
looks for are still there.
"""

import contextlib
import io
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import fragments  # noqa: E402

DATA = HERE / "testdata" / "fragments"
REPO = HERE.parents[1]

MAP = "docs/gams-julia-map.md"
DISC = "docs/discrepancies.md"
KNOWN = "docs/known-differences.md"
CRAFTED = "reference/dd/README.md"
GUIDE = "docs/translation-guide.md"
M13, M15, M16 = "docs/m13-plan.md", "docs/m15-plan.md", "docs/m16-plan.md"

D48 = "| D48 | `a.mod` L1 | Part II §1 | GAMS does one thing, Part II says another. | M1.6 change 5 | no |"
D49 = "| D49 | `b.mod` L2 | Part II §2 | A second finding. | M1.6 change 6 | no |"
D50 = "| D50 | `c.mod` L3 | Part II §3 | A third finding. | M1.6 change 7 | no |"
K5 = "| K5 | The date line of a `.vd` file | every model | GAMS writes its date. | No model result. | %s |"


def readme_examples():
    """The worked examples of docs/fragments/README.md: every ```text block that starts with 'kind:'."""
    text = (REPO / "docs" / "fragments" / "README.md").read_text(encoding="utf-8")
    return [b for b in re.findall(r"```text\n(.*?)```", text, flags=re.S) if b.startswith("kind:")]


class Case(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name) / "repo"
        shutil.copytree(DATA, self.root)

    def put(self, lane, name, text):
        path = self.root / "docs" / "fragments" / lane / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def run_tool(self, *args):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = fragments.main(["--root", str(self.root), *args])
        return code, out.getvalue()

    def lines(self, rel):
        return (self.root / rel).read_text(encoding="utf-8").split("\n")

    def row(self, rel, start):
        """The one line of a document that starts with ``start``."""
        hits = [ln for ln in self.lines(rel) if ln.startswith(start)]
        self.assertEqual(len(hits), 1, start)
        return hits[0]

    def edit(self, rel, old, new):
        path = self.root / rel
        text = path.read_text(encoding="utf-8")
        self.assertIn(old, text)
        path.write_text(text.replace(old, new), encoding="utf-8")

    def documents(self):
        """Every document's bytes, to see that nothing changed."""
        return {
            str(p.relative_to(self.root)): p.read_bytes()
            for p in sorted(self.root.rglob("*"))
            if p.is_file() and "fragments" not in p.relative_to(self.root).parts
        }

    def waiting(self):
        folder = self.root / "docs" / "fragments"
        return sorted(str(p.relative_to(folder)) for p in folder.rglob("*.md")) if folder.is_dir() else []

    def assemble_ok(self, *args):
        code, out = self.run_tool("assemble", *args)
        self.assertEqual(code, 0, out)
        return out

    def stopped(self, *needles):
        """assemble stops with exit code 1, names what is wrong, writes nothing and removes nothing."""
        before, waiting = self.documents(), self.waiting()
        code, out = self.run_tool("assemble")
        self.assertEqual(code, 1, out)
        for needle in needles:
            self.assertIn(needle, out)
        self.assertIn("Nothing was written", out)
        self.assertEqual(self.documents(), before)
        self.assertEqual(self.waiting(), waiting)
        self.assertEqual(self.run_tool("check")[0], 1)
        return out


class WellFormed(Case):
    def test_no_fragments(self):
        self.assertEqual(self.run_tool("check")[0], 0)
        self.assertIn("No fragments are waiting", self.run_tool("list")[1])
        self.assertIn("Nothing to do", self.assemble_ok())

    def test_every_readme_example_is_well_formed_and_has_a_place(self):
        examples = readme_examples()
        kinds = {e.split("\n")[0].split(":")[1].strip() for e in examples}
        self.assertEqual(kinds, set(fragments.FIELDS), "the README has one worked example of each kind")
        for n, text in enumerate(examples):
            self.put("readme", f"ex{n:02d}.md", text)
        code, out = self.run_tool("check")
        self.assertEqual(code, 0, out)
        self.assertIn(f"{len(examples)} fragment(s): all well formed", out)

    def test_every_readme_example_assembles(self):
        examples = readme_examples()
        for n, text in enumerate(examples):
            self.put("readme", f"ex{n:02d}.md", text)
        before = self.documents()
        out = self.assemble_ok("--date", "15 Dec 2026")
        after = self.documents()
        changed = {rel for rel in after if after[rel] != before[rel]}
        self.assertEqual(changed, {MAP, DISC, CRAFTED, GUIDE, M16})  # not the known differences
        # the question, the request and the known difference stay; everything else is gone
        left = [self.lines("docs/fragments/readme/" + n.split("/")[1])[0] for n in self.waiting()]
        self.assertEqual(sorted(left), ["kind: known-difference", "kind: question", "kind: request"])
        self.assertIn("## Decisions for you", out)
        self.assertIn("By hand, in README.md", out)
        self.assertIn("--with-known-differences", out)
        self.assertEqual(self.run_tool("check")[0], 0)

    def bad(self, text, *needles, name="x.md", lane="lane-a"):
        self.put(lane, name, text)
        code, out = self.run_tool("check")
        self.assertEqual(code, 1, out)
        self.assertIn(f"docs/fragments/{lane}/{name}", out)
        for needle in needles:
            self.assertIn(needle, out)
        self.stopped()
        (self.root / "docs" / "fragments" / lane / name).unlink()

    def test_malformed_header(self):
        self.bad(f"kind: discrepancy\n+ {D48}\n", "no line '---'")
        self.bad(f"---\n+ {D48}\n", "no 'kind:' line")
        self.bad(f"kind: finding\n---\n+ {D48}\n", "kind 'finding' is not one of")
        self.bad(f"kind: discrepancy\nkind: status\n---\n+ {D48}\n", "given twice")
        self.bad(f"kind: discrepancy\nthis is not a header line\n---\n+ {D48}\n", "not of the form")
        self.bad(f"kind: discrepancy\nbefore: ## Gate\n---\n+ {D48}\n", "'before:' is not used by kind discrepancy")
        self.bad("kind: discrepancy\n---\n\n\n", "no text below")

    def test_malformed_rows(self):
        self.bad(f"kind: discrepancy\n---\n{D48}\n", "starts with '+ '")
        self.bad(f"kind: discrepancy\n---\n+ {D48}\n+ {D49}\n", "one row per fragment")
        self.bad("kind: discrepancy\n---\n+ D48 without bars\n", "not a table row")
        self.bad("kind: discrepancy\n---\n+ | D48 | only | three |\n", "has 3 cells and the table has 6")
        self.bad(f"kind: discrepancy\n---\n+ {D48.replace('one thing', 'a|b')}\n", "has 7 cells", "\\|")
        self.bad(f"kind: unconfirmed\n---\n+ {D48}\n", "has 6 cells and the table has 4")
        self.bad("kind: unconfirmed\n---\n+ | D48 | a | b | c |\n", "'D48' is not a number of this table")
        self.bad(f"kind: discrepancy\n---\n- {D48}\n", "never taken out")
        self.bad(f"kind: discrepancy\n---\n- {D48}\n+ {D48}\n", "are the same")
        self.bad(f"kind: plan-row\ntarget: {M16}\n---\n+ | 22 | a | b | c |\n", "needs the '- ' row and the '+ ' row")
        # a row whose only closing bar is escaped has no cells: named like any other fault, in all three commands
        self.bad("kind: discrepancy\n---\n+ |D48\\|\n", "has 0 cells")
        self.put("lane-a", "x.md", "kind: discrepancy\n---\n+ |D48\\|\n")
        self.assertIn("NOT WELL FORMED", self.run_tool("list")[1])

    def test_a_changed_row_keeps_its_number(self):
        old = self.row(DISC, "| D47 |")
        self.bad(f"kind: discrepancy\n---\n- {old}\n+ {old.replace('| D47 |', '| D46 |')}\n", "keeps its first cell", "'D47'", "'D46'")
        self.bad(f"kind: discrepancy\n---\n- {old}\n+ {old.replace('| D47 |', '| D99 |')}\n", "keeps its first cell")
        lev = self.row(CRAFTED, "| `demo12_lev/` |")
        self.bad(f"kind: crafted-case\n---\n- {lev}\n+ {lev.replace('demo12_lev/', 'demo12_levstd/')}\n", "keeps its first cell")
        self.assertEqual(len([ln for ln in self.lines(DISC) if ln.startswith("| D46 |")]), 1)

    def test_an_escaped_bar_is_not_a_cell_border(self):
        row = D48.replace("one thing", "a" + chr(92) + "|b")  # a\|b: still six cells
        self.put("lane-a", "x.md", f"kind: discrepancy\n---\n+ {row}\n")
        self.assertEqual(self.run_tool("check")[0], 0)

    def test_a_fragment_saved_with_windows_line_endings_is_read_the_same(self):
        self.put("lane-a", "x.md", f"kind: discrepancy\r\n---\r\n+ {D48}\r\n")
        self.assemble_ok()
        self.assertIn(D48, self.lines(DISC))
        self.assertNotIn("\r", (self.root / DISC).read_bytes().decode("utf-8"))

    def test_malformed_text_kinds(self):
        self.bad("kind: status\n---\n15 Dec 2026: no dash.\n", "starts with '- '")
        self.bad("kind: status\n---\n- one\n- two\n", "one item only")
        self.bad("kind: status\n---\n- one\n\n  after an empty line\n", "one item only")
        self.bad(f"kind: as-built\ntarget: {M16}\nbefore: ## Gate\n---\nNo heading.\n", "its own heading line")
        self.bad(f"kind: as-built\ntarget: {M16}\nbefore: Gate\n---\n## A\n\ntext\n", "'before:' holds a heading")
        self.bad(f"kind: as-built\ntarget: {M16}\n---\n## A\n\ntext\n", "'before:' is missing")
        q = "kind: question\nid: q1\ntitle: T\nrecommended: yes\ndefault: %s\n%s---\nMay we?\n"
        self.bad(q % ("maybe", ""), "'default:' is one of")
        self.bad(q % ("built-in", "blocking: perhaps\n"), "'blocking:' is yes or no")
        self.bad("kind: question\nid: q1\ntitle: T\ndefault: built-in\n---\nMay we?\n", "'recommended:' is missing")

    def test_two_questions_with_the_same_id(self):
        q = "kind: question\nid: m16-q12\ntitle: %s\nrecommended: yes\ndefault: built-in\n---\nMay we?\n"
        self.put("lane-a", "question-a.md", q % "One")
        self.assertEqual(self.run_tool("check")[0], 0)
        self.put("lane-b", "question-b.md", q % "Two")
        self.stopped("docs/fragments/lane-b/question-b.md", "'m16-q12' is also used by docs/fragments/lane-a/question-a.md")

    def test_unknown_targets(self):
        self.bad("kind: request\ntarget: docs/test-models.md\n---\nChange it.\n", "not a shared document")
        self.bad("kind: request\ntarget: src/TIMES.jl\n---\nChange it.\n", "not a shared document")
        self.bad("kind: request\n---\nChange it.\n", "'target:' is missing")
        self.bad(f"kind: plan-row\ntarget: {MAP}\n---\n- | a |\n+ | b |\n", "not a milestone plan")
        self.bad("kind: as-built\ntarget: docs/m99-plan.md\nbefore: ## Gate\n---\n## A\n\nt\n", "does not exist")
        self.bad(f"kind: discrepancy\ntarget: {MAP}\n---\n+ {D48}\n", "goes to docs/discrepancies.md")

    def test_known_targets_of_a_request(self):
        (self.root / "README.md").write_text("# TIMES.jl\n", encoding="utf-8")
        for n, target in enumerate(["README.md", "docs/dashboard/index.html", M15, DISC]):
            self.put("lane-a", f"request-{n}.md", f"kind: request\ntarget: {target}\n---\nPlease change it.\n")
        code, out = self.run_tool("check")
        self.assertEqual(code, 0, out)

    def test_files_in_the_wrong_place(self):
        self.put("lane-a", "ok.md", f"kind: discrepancy\n---\n+ {D48}\n")
        (self.root / "docs" / "fragments" / "README.md").write_text("how to\n", encoding="utf-8")  # allowed
        self.assertEqual(self.run_tool("check")[0], 0)
        stray = self.root / "docs" / "fragments" / "loose.md"
        stray.write_text(f"kind: discrepancy\n---\n+ {D49}\n", encoding="utf-8")
        self.stopped("docs/fragments/loose.md", "belongs in a lane's folder")
        stray.unlink()
        self.put("lane-a", "notes.txt", "x")
        self.stopped("docs/fragments/lane-a/notes.txt", "fragment files only")

    def test_a_folder_named_readme_is_read_like_any_lane(self):
        self.put("README.md", "x.md", "kind: status\n---\nno dash\n")
        self.stopped("docs/fragments/README.md/x.md", "starts with '- '")


class Placing(Case):
    """Each kind lands at the right place of a copy of its real document."""

    def test_map_row_added_at_the_end_of_the_main_table(self):
        new = "| `solsetv.v3` | L9-194 | `src/report/solsetv.jl` | M1.6 (3) | done | layer 4 on demo12 (CI) |"
        self.put("reports", "map-row-solsetv.md", f"kind: map-row\n---\n+ {new}\n")
        before = self.lines(MAP)
        self.assemble_ok()
        after = self.lines(MAP)
        at = after.index(new)
        self.assertTrue(after[at - 1].startswith("| `rptmain.mod` |"))
        self.assertEqual(after[at + 1 : at + 3], ["", "Rows for the remaining files are added as each is translated."])
        self.assertEqual(after[:at] + after[at + 1 :], before)  # one line more, nothing else touched

    def test_map_row_changed_in_place(self):
        old = self.row(MAP, "| `rptmain.mod` |")
        new = "| `rptmain.mod` | L10-23 | `src/report/rptmain.jl` | M1.6 (3) | in progress | layer 4 on demo12 (CI) |"
        self.put("reports", "map-row-rptmain.md", f"kind: map-row\n---\n- {old}\n+ {new}\n")
        before = self.lines(MAP)
        self.assemble_ok()
        after = self.lines(MAP)
        self.assertEqual(after.index(new), before.index(old))
        self.assertEqual(len(after), len(before))
        self.assertNotIn(old, after)

    def test_unported_path_taken_out_and_added(self):
        old = self.row(MAP, "| `eqcombal.mod` L110")
        new = "| `eqfoo.mod` L1-9, a new refusal | `FOO` non-empty | after M1.7 |"
        self.put("lane-c", "unported-path-var-dem.md", f"kind: unported-path\n---\n- {old}\n")
        self.put("lane-c", "unported-path-foo.md", f"kind: unported-path\n---\n+ {new}\n")
        self.assemble_ok()
        after = self.lines(MAP)
        self.assertNotIn(old, after)
        self.assertEqual(after[-2:], [new, ""])  # the last row of the last table; the file still ends with a newline
        main_end = after.index("Rows for the remaining files are added as each is translated.")
        self.assertGreater(after.index(new), main_end)  # not in the main table

    def test_discrepancy_tables_each_take_their_own_rows(self):
        u9 = "| U9 | Reports | Is it so? | By change 2. |"
        g64 = "| G64 | A behaviour. | `rptlite.rpt` L122. |"
        self.put("reports", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("reports", "unconfirmed-U9.md", f"kind: unconfirmed\n---\n+ {u9}\n")
        self.put("reports", "gams-semantics-G64.md", f"kind: gams-semantics\n---\n+ {g64}\n")
        self.put("reports", "harness-note-x.md", "kind: harness-note\n---\n- A new note\n  on two lines.\n")
        self.assemble_ok()
        after = self.lines(DISC)
        self.assertTrue(after[after.index(D48) - 1].startswith("| D47 |"))
        self.assertEqual(after[after.index(D48) + 1 : after.index(D48) + 3], ["", "## Unconfirmed behaviour"])
        self.assertTrue(after[after.index(u9) - 1].startswith("| U8 |"))
        self.assertEqual(after[after.index(u9) + 1 : after.index(u9) + 3], ["", "## Settled"])  # not the Settled table
        self.assertTrue(after[after.index(g64) - 1].startswith("| G63 |"))
        self.assertEqual(after[-3:], ["- A new note", "  on two lines.", ""])
        self.assertTrue(after[-4].startswith("- The pre-solve run of a SENSIS run"))

    def test_discrepancy_row_changed(self):
        old = self.row(DISC, "| D47 |")
        new = old[: old.rindex("| no |")] + "| yes, 15 Dec 2026 |"
        self.assertNotEqual(old, new)
        self.put("lane-a", "discrepancy-D47.md", f"kind: discrepancy\n---\n- {old}\n+ {new}\n")
        self.assemble_ok()
        self.assertIn(new, self.lines(DISC))
        self.assertNotIn(old, self.lines(DISC))

    def test_crafted_case(self):
        new = "| `demo12_rptopt/` | TIMES_Demo demo12 (CC BY 4.0) | `rptopt.dd`: three settings | M1.6 change 12 |"
        self.put("reports", "crafted-case-demo12_rptopt.md", f"kind: crafted-case\n---\n+ {new}\n")
        self.assemble_ok()
        after = self.lines(CRAFTED)
        at = after.index(new)
        self.assertTrue(after[at - 1].startswith("| `demo12_tradeoff/` |"))
        self.assertEqual(after[at + 1 : at + 3], ["", "Make a crafted reference with the harness's `--suite` option, for example:"])

    def test_status_line_at_the_end_of_the_status_section(self):
        item = ["- 15 Dec 2026: M1.6 change 3: the flat sets", "  (rptmain.mod L10-23). Layer 4 PASS."]
        self.put("reports", "status-2026-12-15.md", "kind: status\n---\n" + "\n".join(item) + "\n")
        self.assemble_ok()
        after = self.lines(GUIDE)
        self.assertEqual(after[-3:], item + [""])
        self.assertEqual(after[-4], "  local board.")

    def test_status_line_when_another_section_follows(self):
        with (self.root / GUIDE).open("a", encoding="utf-8") as f:
            f.write("\n## Afterword\n\nSome text.\n\n```\n## Status\n# not a heading: this is code\n```\n")
        self.put("reports", "status-x.md", "kind: status\n---\n- 15 Dec 2026: a new line.\n")
        self.assemble_ok()
        after = self.lines(GUIDE)
        at = after.index("- 15 Dec 2026: a new line.")
        self.assertEqual(after[at - 1], "  local board.")
        self.assertEqual(after[at + 1 : at + 3], ["", "## Afterword"])

    def test_status_line_when_the_code_marks_do_not_pair_up(self):
        """Three ` on a line do not always open or close a code block: the next section is still seen."""
        shown = {
            "a line that only shows code": ["  ```x``` is code inside a sentence."],
            "a block of four that shows a line of three": ["  ````", "  ```", "  ````"],
            "a block of ~ that shows a line of `": ["  ~~~text", "  ```", "  ~~~"],
        }
        for what, more in shown.items():
            with self.subTest(what):
                shutil.rmtree(self.root)
                shutil.copytree(DATA, self.root)
                with (self.root / GUIDE).open("a", encoding="utf-8") as f:
                    f.write("- 14 Dec 2026: an item.\n" + "\n".join(more) + "\n\n## Afterword\n\n- Not a status line.\n")
                self.put("reports", "status-x.md", "kind: status\n---\n- 15 Dec 2026: a new line.\n")
                self.assertIn("item added at the end of '## Status'", self.assemble_ok())
                after = self.lines(GUIDE)
                at = after.index("- 15 Dec 2026: a new line.")
                self.assertEqual(after[at - 1], more[-1])
                self.assertEqual(after[at + 1 :], ["", "## Afterword", "", "- Not a status line.", ""])

    def test_plan_row_changed_in_place(self):
        old = self.row(M16, "| 20 |")
        new = old.replace("| 20 | par_uc.rpt", '| 20 | Done, 15 Dec 2026 ("Change 20 as built", below). par_uc.rpt')
        self.put("reports", "plan-row-20.md", f"kind: plan-row\ntarget: {M16}\n---\n- {old}\n+ {new}\n")
        before = self.lines(M16)
        self.assemble_ok()
        after = self.lines(M16)
        self.assertEqual(after.index(new), before.index(old))
        self.assertEqual(len(after), len(before))

    def test_plan_row_with_the_wrong_number_of_cells(self):
        old = self.row(M16, "| 20 |")
        self.put("reports", "plan-row-20.md", f"kind: plan-row\ntarget: {M16}\n---\n- {old}\n+ | 20 | Done | x |\n")
        self.stopped("has 3 cells and its table in docs/m16-plan.md has 4")

    def as_built(self, target, before, heading, text="What was built.\n\nCheck: layer 4."):
        return f"kind: as-built\ntarget: {target}\nbefore: {before}\n---\n{heading}\n\n{text}\n"

    def test_as_built_note_in_each_plan(self):
        self.put("reports", "as-built-m16-20.md", self.as_built(M16, "## Gate", "## Change 20 as built (15 Dec 2026)"))
        anchor15 = "## What demo12_step reaches, and what it does not"
        self.put("lane-c", "as-built-m15-8.md", self.as_built(M15, anchor15, "## Change 8 as built (15 Dec 2026)"))
        self.put("lane-d", "as-built-m13-71.md", self.as_built(M13, "### Time", "### Change 71 as built (15 Dec 2026)"))
        self.assemble_ok()
        for rel, heading, anchor, above in (
            (M16, "## Change 20 as built (15 Dec 2026)", "## Gate", "changes that need them"),
            (M15, "## Change 8 as built (15 Dec 2026)", anchor15, "and demo12_step2 do not have:"),
            (M13, "### Change 71 as built (15 Dec 2026)", "### Time", "builder asks them where its GAMS file"),
        ):
            after = self.lines(rel)
            at = after.index(heading)
            self.assertEqual(after[at : at + 6], [heading, "", "What was built.", "", "Check: layer 4.", ""])
            self.assertEqual(after[at + 6], anchor)
            self.assertEqual(after[at - 1], "")
            self.assertIn(above, after[at - 2])
            self.assertEqual(after.count(anchor), 1)

    def test_known_difference_needs_the_flag_and_the_approval(self):
        self.put("lane-a", "known-difference-K5.md", f"kind: known-difference\n---\n+ {K5 % 'pending James'}\n")
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        known = self.lines(KNOWN)
        out = self.assemble_ok()  # the discrepancy is placed, the known difference waits
        self.assertIn("needs James's explicit yes", out)
        self.assertEqual(self.lines(KNOWN), known)
        self.assertEqual(self.waiting(), ["lane-a/known-difference-K5.md"])
        self.assertIn(D48, self.lines(DISC))
        code, out = self.run_tool("assemble", "--with-known-differences")  # yes, but nobody wrote down whose
        self.assertEqual(code, 1)
        self.assertIn("'Approved by' cell", out)
        self.assertEqual(self.lines(KNOWN), known)
        for cell in ("", "James Glynn", "refused by James, 16 Dec 2026", "James: no, 16 Dec 2026", "not approved, 16 Dec 2026"):
            self.put("lane-a", "known-difference-K5.md", f"kind: known-difference\n---\n+ {K5 % cell}\n")
            self.assertEqual(self.run_tool("check")[0], 0, cell)  # well formed, with a certain place
            code, out = self.run_tool("assemble", "--with-known-differences")
            self.assertEqual(code, 1, cell)
            self.assertIn("'Approved by' cell", out)
            self.assertEqual(self.lines(KNOWN), known)
        approved = K5 % "James Glynn, 16 Dec 2026 (explicit yes, #221 d2)"
        self.put("lane-a", "known-difference-K5.md", f"kind: known-difference\n---\n+ {approved}\n")
        self.assemble_ok("--with-known-differences")
        after = self.lines(KNOWN)
        self.assertEqual(after[-2:], [approved, ""])
        self.assertTrue(after[-3].startswith("| K3 |"))
        self.assertEqual(self.waiting(), [])


class NeverGuess(Case):
    """A fragment without a certain place stops the whole run; nothing is written."""

    def test_all_or_nothing(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("lane-b", "as-built-x.md", f"kind: as-built\ntarget: {M16}\nbefore: ## No such heading\n---\n## A\n\nt\n")
        out = self.stopped("docs/fragments/lane-b/as-built-x.md", "0 lines equal to the 'before:' heading")
        self.assertNotIn("lane-a", out.split("Stopped")[0])  # the good fragment is not blamed

    def test_table_header_missing_or_twice(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        header = fragments.TABLES["discrepancy"].header
        self.edit(DISC, header, header.replace("Reported", "Sent"))
        self.stopped("has 0 tables with the header")
        self.edit(DISC, header.replace("Reported", "Sent"), header)
        with (self.root / DISC).open("a", encoding="utf-8") as f:
            f.write(f"\n{header}\n| --- | --- | --- | --- | --- | --- |\n| D1 | a | b | c | d | e |\n")
        self.stopped("has 2 tables with the header")

    def test_a_table_shown_inside_a_code_block_does_not_count(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        header = fragments.TABLES["discrepancy"].header
        with (self.root / DISC).open("a", encoding="utf-8") as f:
            f.write(f"\n```\n{header}\n| --- | --- | --- | --- | --- | --- |\n| D1 | a | b | c | d | e |\n```\n")
        self.assemble_ok()
        after = self.lines(DISC)
        self.assertTrue(after[after.index(D48) - 1].startswith("| D47 |"))

    def test_table_broken_by_an_empty_line(self):
        new = "| `demo12_x/` | TIMES_Demo demo12 | `x.dd` | M1.6 |"
        self.put("lane-a", "crafted-case-x.md", f"kind: crafted-case\n---\n+ {new}\n")
        first = self.row(CRAFTED, "| `demo12_lev/` |")
        self.edit(CRAFTED, first + "\n", first + "\n\n")
        self.stopped("broken by an empty line at line", "take the empty line out first")

    def test_number_already_taken(self):
        self.put("lane-a", "discrepancy-D47.md", f"kind: discrepancy\n---\n+ {D48.replace('D48', 'D47')}\n")
        self.stopped("already has a row 'D47' with other text")

    def test_two_lanes_with_the_same_number(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("lane-b", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D49.replace('D49', 'D48')}\n")
        self.stopped("docs/fragments/lane-b/discrepancy-D48.md", "already has a row 'D48'")

    def test_crafted_case_folder_already_listed(self):
        self.put("lane-a", "crafted-case-lev.md", "kind: crafted-case\n---\n+ | `demo12_lev/` | a | b | c |\n")
        self.stopped("already has a row '`demo12_lev/`'")

    def test_row_to_change_is_not_there_as_written(self):
        stale = self.row(MAP, "| `rptmain.mod` |").replace("not started", "started")
        self.put("lane-a", "map-row-rptmain.md", f"kind: map-row\n---\n- {stale}\n+ | `rptmain.mod` | a | b | c | d | e |\n")
        self.stopped("the row has changed since the fragment was written")

    def test_two_fragments_change_the_same_row(self):
        old = self.row(MAP, "| `rptmain.mod` |")
        for lane, word in (("lane-a", "first"), ("lane-b", "second")):
            new = f"| `rptmain.mod` | L1 | — | M1.6 | {word} | — |"
            self.put(lane, "map-row-rptmain.md", f"kind: map-row\n---\n- {old}\n+ {new}\n")
        self.stopped("docs/fragments/lane-b/map-row-rptmain.md", "the row has changed")

    def test_row_to_change_or_take_out_stands_twice(self):
        old = self.row(MAP, "| `eqcombal.mod` L110")
        self.edit(MAP, old + "\n", old + "\n" + old + "\n")
        self.put("lane-a", "unported-path-x.md", f"kind: unported-path\n---\n- {old}\n")
        self.stopped("holds the '- ' row 2 times")
        self.put("lane-a", "unported-path-x.md", f"kind: unported-path\n---\n- {old}\n+ | `eqcombal.mod` | a | b |\n")
        self.stopped("holds the '- ' row 2 times")

    def test_row_to_take_out_is_not_there(self):
        self.put("lane-a", "unported-path-x.md", "kind: unported-path\n---\n- | `nowhere.mod` | never | — |\n")
        self.stopped("the row to take out is not in docs/gams-julia-map.md")

    def test_row_of_the_wrong_table(self):
        old = self.row(MAP, "| `eqcombal.mod` L110")  # a row of the second table, named as a map-row
        self.put("lane-a", "map-row-x.md", f"kind: map-row\n---\n- {old}\n")
        self.stopped("the row to take out is not in docs/gams-julia-map.md")

    def test_plan_row_not_there_or_twice(self):
        old = self.row(M16, "| 20 |")
        self.put("lane-a", "plan-row-20.md", f"kind: plan-row\ntarget: {M16}\n---\n- {old} \n+ | 20 | Done | a | b |\n")
        with (self.root / M16).open("a", encoding="utf-8") as f:
            f.write(f"\n| # | Change | GAMS (v4.9.8) | Parity check |\n| --- | --- | --- | --- |\n{old}\n")
        self.stopped("holds the '- ' row 2 times")
        self.put("lane-a", "plan-row-20.md", f"kind: plan-row\ntarget: {M16}\n---\n- | 99 | a | b | c |\n+ | 99 | d | e | f |\n")
        self.stopped("holds the '- ' row 0 times")

    def test_before_heading_twice_or_only_in_code(self):
        self.put("lane-a", "as-built-x.md", f"kind: as-built\ntarget: {M16}\nbefore: ## Gate\n---\n## A\n\nt\n")
        with (self.root / M16).open("a", encoding="utf-8") as f:
            f.write("\n```\n## Gate\n```\n")
        self.assertEqual(self.run_tool("check")[0], 0)  # the copy inside the code block does not count
        with (self.root / M16).open("a", encoding="utf-8") as f:
            f.write("\n## Gate\n")
        self.stopped("has 2 lines equal to the 'before:' heading '## Gate'")

    def test_a_code_block_that_is_not_closed(self):
        self.put("lane-a", "status-x.md", "kind: status\n---\n- 15 Dec 2026: a new line.\n")
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("lane-a", "as-built-x.md", f"kind: as-built\ntarget: {M16}\nbefore: ## Gate\n---\n## A\n\nt\n")
        self.put("lane-a", "plan-row-20.md", f"kind: plan-row\ntarget: {M15}\n---\n- | 1 | a |\n+ | 1 | b |\n")
        for rel in (GUIDE, DISC, M16, M15):
            n = len(self.lines(rel))
            with (self.root / rel).open("a", encoding="utf-8") as f:
                f.write("\n```text\nshown as code\n\n## Afterword\n\n- An item.\n")
            self.stopped(f"{rel}: the code block opened at line {n + 1} (```) is not closed")
            self.edit(rel, "\n```text\nshown as code\n", "\n```text\nshown as code\n```\n")
        self.stopped("docs/fragments/lane-a/plan-row-20.md")  # the blocks are closed: only the made-up row is left

    def test_a_longer_section_with_the_same_first_lines_is_other_text(self):
        anchor = "## What demo12_step reaches, and what it does not"
        text = f"kind: as-built\ntarget: {M15}\nbefore: {anchor}\n---\n## Change 8 as built\n\nText.\n"
        self.put("lane-a", "as-built-8.md", text)
        self.edit(M15, anchor, "## Change 8 as built\n\nText.\n\nMore text, written by hand.\n\n" + anchor)
        self.stopped("already has a section '## Change 8 as built' with other text")

    def test_section_heading_already_there_with_other_text(self):
        anchor = "## What demo12_step reaches, and what it does not"
        text = f"kind: as-built\ntarget: {M15}\nbefore: {anchor}\n---\n## Change 7 as built (15 Nov 2026)\n\nOther text.\n"
        self.put("lane-a", "as-built-7.md", text)
        self.stopped("already has a section '## Change 7 as built (15 Nov 2026)' with other text")

    def test_list_section_missing_or_not_ending_with_a_list(self):
        self.put("lane-a", "harness-note-x.md", "kind: harness-note\n---\n- A note.\n")
        with (self.root / DISC).open("a", encoding="utf-8") as f:
            f.write("\nA closing paragraph.\n")
        self.stopped("does not end with a list item")
        self.edit(DISC, "## Harness notes", "## Notes on the harness")
        self.stopped("has 0 lines equal to the heading '## Harness notes'")

    def test_target_that_is_not_utf8(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        path = self.root / DISC
        path.write_bytes(path.read_bytes() + b"caf\xe9\n")
        self.stopped("docs/discrepancies.md is not a UTF-8 text file")

    def test_target_with_windows_line_endings(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        path = self.root / DISC
        path.write_bytes(path.read_bytes().replace(b"\n", b"\r\n"))
        self.stopped("has Windows line endings")


class TwiceAndOrder(Case):
    def test_dry_run_writes_nothing(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        before, waiting = self.documents(), self.waiting()
        out = self.assemble_ok("--dry-run")
        self.assertIn("would be: row added", out)
        self.assertIn("Nothing was written", out)
        self.assertEqual(self.documents(), before)
        self.assertEqual(self.waiting(), waiting)

    def test_running_twice_changes_nothing_more(self):
        for n, text in enumerate(readme_examples()):
            self.put("readme", f"ex{n:02d}.md", text)
        self.assemble_ok()
        once, waiting = self.documents(), self.waiting()
        out = self.assemble_ok()
        self.assertIn("0 fragment(s) placed", out)
        self.assertEqual(self.documents(), once)
        self.assertEqual(self.waiting(), waiting)

    def test_a_fragment_that_comes_back_is_only_removed(self):
        """A fragment whose text is already in the document (it came back with a merge) adds nothing."""
        old = self.row(MAP, "| `rptmain.mod` |")
        anchor = "## What demo12_step reaches, and what it does not"
        again = {
            "discrepancy-D48.md": f"kind: discrepancy\n---\n+ {D48}\n",
            "map-row-rptmain.md": f"kind: map-row\n---\n- {old}\n+ | `rptmain.mod` | L1 | — | M1.6 | begun | — |\n",
            "plan-row-20.md": f"kind: plan-row\ntarget: {M16}\n---\n- {self.row(M16, '| 20 |')}\n+ | 20 | Done | a | b |\n",
            "status-x.md": "kind: status\n---\n- 15 Dec 2026: a line\n  of two.\n",
            "harness-note-x.md": "kind: harness-note\n---\n- A note.\n",
            "as-built-8.md": f"kind: as-built\ntarget: {M15}\nbefore: {anchor}\n---\n## Change 8 as built\n\nText.\n",
        }
        for name, text in again.items():
            self.put("lane-a", name, text)
        self.assemble_ok()
        once = self.documents()
        self.assertEqual(self.waiting(), [])
        self.assertFalse((self.root / "docs" / "fragments" / "lane-a").exists())  # the empty folder goes too
        for name, text in again.items():
            self.put("lane-a", name, text)
        self.assertEqual(self.run_tool("check")[0], 0)
        out = self.assemble_ok()
        self.assertEqual(out.count("already in the document"), len(again))
        self.assertEqual(self.documents(), once)
        self.assertEqual(self.waiting(), [])

    def test_an_item_that_is_the_first_line_of_a_longer_item_is_still_placed(self):
        with (self.root / GUIDE).open("a", encoding="utf-8") as f:
            f.write("- 15 Dec 2026: a line\n  of two.\n")
        self.put("lane-a", "status-x.md", "kind: status\n---\n- 15 Dec 2026: a line\n")
        self.assertIn("item added", self.assemble_ok())
        self.assertEqual(self.lines(GUIDE)[-4:], ["- 15 Dec 2026: a line", "  of two.", "- 15 Dec 2026: a line", ""])
        self.put("lane-a", "status-x.md", "kind: status\n---\n- 15 Dec 2026: a line\n")  # it comes back
        self.assertIn("already in the document", self.assemble_ok())
        self.assertEqual(self.lines(GUIDE)[-4:], ["- 15 Dec 2026: a line", "  of two.", "- 15 Dec 2026: a line", ""])

    def test_numbered_rows_go_in_by_number_whatever_the_file_or_lane_is_called(self):
        self.put("lane-a", "discrepancy-zz.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("lane-z", "discrepancy-aa.md", f"kind: discrepancy\n---\n+ {D50}\n")
        self.put("lane-m", "discrepancy-mm.md", f"kind: discrepancy\n---\n+ {D49}\n")
        self.put("lane-b", "discrepancy-D100.md", f"kind: discrepancy\n---\n+ {D48.replace('D48', 'D100')}\n")
        self.assemble_ok()
        firsts = [ln.split("|")[1].strip() for ln in self.lines(DISC) if ln.startswith("| D")]
        self.assertEqual(firsts, ["D4", "D46", "D47", "D48", "D49", "D50", "D100"])

    def test_other_items_go_in_by_file_name_then_lane(self):
        self.put("lane-b", "status-2026-12-15-a.md", "kind: status\n---\n- second\n")
        self.put("lane-a", "status-2026-12-16.md", "kind: status\n---\n- fourth\n")
        self.put("lane-a", "status-2026-12-15-a.md", "kind: status\n---\n- first\n")
        self.put("lane-c", "status-2026-12-15-b.md", "kind: status\n---\n- third\n")
        anchor = "## Gate"
        for n in (10, 9):
            self.put("lane-b", f"as-built-change-{n}.md", f"kind: as-built\ntarget: {M16}\nbefore: {anchor}\n---\n## Change {n} as built\n\nT.\n")
        self.assemble_ok()
        self.assertEqual(self.lines(GUIDE)[-5:], ["- first", "- second", "- third", "- fourth", ""])
        plan = self.lines(M16)
        self.assertLess(plan.index("## Change 9 as built"), plan.index("## Change 10 as built"))
        self.assertLess(plan.index("## Change 10 as built"), plan.index(anchor))

    def test_the_result_does_not_depend_on_the_order_the_files_were_written(self):
        files = [("lane-b", "discrepancy-D49.md", D49), ("lane-a", "discrepancy-D48.md", D48), ("lane-c", "discrepancy-D50.md", D50)]
        results = []
        for order in (files, files[::-1]):
            shutil.rmtree(self.root)
            shutil.copytree(DATA, self.root)
            for lane, name, row in order:
                self.put(lane, name, f"kind: discrepancy\n---\n+ {row}\n")
            self.assemble_ok()
            results.append(self.documents())
        self.assertEqual(results[0], results[1])

    def test_natural_order(self):
        self.assertLess(fragments.natural("D9"), fragments.natural("D10"))
        self.assertLess(fragments.natural("as-built-change-9.md"), fragments.natural("as-built-change-10.md"))


class Questions(Case):
    Q = "kind: question\nid: %s\ntitle: %s\nrecommended: %s\ndefault: %s\nblocking: %s\n---\n%s\n"

    def setUp(self):
        super().setUp()
        self.log = self.root / "docs" / "decisions.md"
        self.log.write_text("# Decision log\n\n## Open decisions\n", encoding="utf-8")
        self.put("lane-a", "question-m16-q12.md", self.Q % ("m16-q12", "The date line", "yes", "built-in", "no", "May the comparison\nskip the date line?"))
        self.put("lane-b", "question-m16-q13.md", self.Q % ("m16-q13", "A or B", "(a)", "not-built", "yes", "Which of (a) | (b)?"))
        self.put("lane-b", "question-m16-q14.md", self.Q % ("m16-q14", "K5", "yes, as K5.", "rule-level", "no", "Accept K5?"))

    def test_questions_are_printed_and_never_written(self):
        log = self.log.read_text(encoding="utf-8")
        for args in (("--dry-run",), ()):
            out = self.assemble_ok("--date", "15 Dec 2026", *args)
            self.assertIn("3 question(s) for James", out)
            self.assertIn("## Decisions for you", out)
            self.assertIn("1. **The date line.** (m16-q12) May the comparison skip the date line? Recommended: yes. Built in: merging accepts it.", out)
            self.assertIn("2. **A or B.** (m16-q13) Which of (a) | (b)? Recommended: (a). Not built in: your call.", out)
            self.assertIn("3. **K5.** (m16-q14) Accept K5? Recommended: yes, as K5. Rule-level: it needs your explicit yes", out)
            self.assertIn("| # | Question | Decided | How |", out)
            self.assertIn("| 1 | m16-q12: May the comparison skip the date line? Recommended: yes. Built in. | open | a merge accepts it |", out)
            self.assertIn("| 2 | m16-q13: Which of (a) \\| (b)? Recommended: (a). No built-in default. | open |", out)
            self.assertIn('Rows for "Open decisions", Blocking', out)
            self.assertIn("| 15 Dec 2026 | #PRNUM d2 | m16-q13: Which of (a) \\| (b)? | (a). | Open; not built. |", out)
            self.assertIn('Rows for "Open decisions", Not blocking', out)
            self.assertIn("| 15 Dec 2026 | #PRNUM d3 | m16-q14: Accept K5? | yes, as K5. | Open; needs James's explicit yes. |", out)
            self.assertNotIn("#PRNUM d1", out)  # built in: a merge decides, so it is not an open decision
            self.assertIn("#PRNUM stands for the pull request's number", out)
            self.assertEqual(self.log.read_text(encoding="utf-8"), log)
            self.assertEqual(len(self.waiting()), 3)  # the questions stay until someone removes them
            self.assertIn("git rm", out)

    def test_every_printed_row_has_the_cells_of_its_table(self):
        out = self.assemble_ok("--date", "15 Dec 2026")
        rows = [ln for ln in out.split("\n") if ln.startswith("| ") and "---" not in ln]
        self.assertEqual(sorted({len(fragments.split_cells(r)) for r in rows}), [4, 5])
        self.assertEqual(sum(1 for r in rows if len(fragments.split_cells(r)) == 5), 2)

    def test_default_date_is_today(self):
        self.assertRegex(fragments.today(), r"^\d{1,2} [A-Z][a-z]{2} \d{4}$")


class Listing(Case):
    def test_list_by_target(self):
        self.put("lane-a", "discrepancy-D48.md", f"kind: discrepancy\n---\n+ {D48}\n")
        self.put("lane-b", "harness-note-x.md", "kind: harness-note\n---\n- A note.\n")
        self.put("lane-b", "status-x.md", "kind: status\n---\n- A line.\n")
        self.put("lane-b", "broken.md", "no header\n")
        before = self.documents()
        code, out = self.run_tool("list")
        self.assertEqual(code, 0)
        self.assertIn("docs/discrepancies.md: 2", out)
        self.assertIn("docs/translation-guide.md: 1", out)
        self.assertIn("discrepancy add", out)
        self.assertIn("NOT WELL FORMED", out)
        self.assertIn("run 'fragments.py check'", out)
        self.assertEqual(self.documents(), before)
        self.assertEqual(len(self.waiting()), 4)


class LiveDocuments(unittest.TestCase):
    """The real shared documents are read, never written: the places the tool looks for are there."""

    def lines(self, rel):
        return (REPO / rel).read_text(encoding="utf-8").split("\n")

    def test_each_table_header_is_there_once(self):
        for kind, table in fragments.TABLES.items():
            lines = self.lines(table.target)
            hits = [i for i, ln in enumerate(lines[:-1]) if ln.rstrip() == table.header and fragments.SEPARATOR.fullmatch(lines[i + 1])]
            self.assertEqual(len(hits), 1, f"{kind}: {table.header!r} in {table.target}")

    def test_each_list_heading_is_there_once_and_its_section_ends_with_a_list(self):
        for kind, (rel, heading) in fragments.LISTS.items():
            lines = self.lines(rel)
            self.assertEqual(fragments.find_line(lines, heading, rel, "the heading"), lines.index(heading), kind)
            probe = fragments.Fragment(rel="probe", lane="probe", name="probe.md", kind=kind, body=["- probe"])
            self.assertIn("item added", fragments.place_item(list(lines), probe))

    # Live tables the tool cannot add to yet, with the reason it gives. The managing session mends
    # the document, then takes the entry out here (the test says so when the table is mended).
    TO_MEND = {"crafted-case": "broken by an empty line"}

    def test_a_new_row_has_a_certain_place_in_each_table(self):
        for kind, table in fragments.TABLES.items():
            lines = self.lines(table.target)
            cells = [f"probe{n}" for n in range(len(fragments.split_cells(table.header)))]
            probe = fragments.Fragment(rel="probe", lane="probe", name="probe.md", kind=kind, plus="| " + " | ".join(cells) + " |")
            with self.subTest(kind):
                if kind in self.TO_MEND:
                    with self.assertRaises(fragments.Stop, msg=f"{table.target} is mended: take {kind!r} out of TO_MEND") as stop:
                        fragments.place_row(lines, probe, table)
                    self.assertIn(self.TO_MEND[kind], str(stop.exception))
                else:
                    self.assertEqual(fragments.place_row(lines, probe, table), "row added at the end of the table")
                    at = lines.index(probe.plus)
                    self.assertTrue(lines[at - 1].startswith("|"), "the row above is a row of the table")
                    self.assertFalse(lines[at + 1].startswith("|"), "the table ends with the new row")

    def test_no_code_block_is_left_open(self):
        plans = sorted(str(p.relative_to(REPO)) for p in (REPO / "docs").glob("m*-plan.md"))
        for rel in sorted({t.target for t in fragments.TABLES.values()} | {rel for rel, _ in fragments.LISTS.values()}) + plans:
            with self.subTest(rel):
                fragments.in_code(self.lines(rel), rel)  # raises Stop, naming the line, if a block is not closed

    def test_the_test_copies_have_the_headers_of_the_real_documents(self):
        for table in fragments.TABLES.values():
            self.assertIn(table.header, (DATA / table.target).read_text(encoding="utf-8").split("\n"))

    def test_the_fragments_waiting_in_this_clone_are_well_formed(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            code = fragments.main(["check"])
        self.assertEqual(code, 0, out.getvalue())


if __name__ == "__main__":
    unittest.main()
