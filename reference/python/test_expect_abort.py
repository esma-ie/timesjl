"""Crafted cases made to abort (``expect_abort`` in reference/crafted.toml; make_reference.py, finish).

No GAMS needed; runs in CI with the other harness tests. ``finish`` is checked on made-up manifests.
"""

import json
import sys
import tempfile
import tomllib
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from make_reference import abort_lines, check_expect_abort, expected_abort, finish  # noqa: E402

# the end of the pre-solve listing of demo12_v498q (GAMS 54.6.1, TIMES v4.9.8)
LISTING = """\
----  39521 *** FATAL QA ERROR - Check the QA_CHECK.LOG file for details ***
**** Exec Error at line 39521: Execution halted: abort$1 '*** FATAL QA ERROR - Check the QA_CHECK.LOG file for details ***'

**** USER ERROR(S) ENCOUNTERED
"""
LINE = LISTING.splitlines()[1]
EXPECT = {"returncode": 3, "message": "*** FATAL QA ERROR"}


def manifest(rc=3, lines=(LINE,), expect=EXPECT, dumps=None, tag="presolve") -> dict:
    run = {"returncode": rc}
    if lines is not None:
        run["abort_lines"] = list(lines)
    entry = {"name": "TIMES_Demo-demo12_v498q"}
    if expect is not None:
        entry["expect_abort"] = expect
    return {"model": "TIMES_Demo-demo12_v498q", "suite_entry": entry, "runs": {tag: run},
            "dumps": dumps if dumps is not None else {"presolve": {"dir": "presolve"}}}


class ExpectAbortTests(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.out = Path(self._tmp.name)
        (self.out / "raw").mkdir()

    def tearDown(self):
        self._tmp.cleanup()

    def finish(self, m) -> tuple[str, dict]:
        status = finish(self.out, m, "M", "reduce_off")
        return status, json.loads((self.out / "manifest.json").read_text())

    def test_the_expected_abort_is_ok_and_recorded(self):
        status, written = self.finish(manifest())
        self.assertEqual(status, "OK")
        self.assertEqual(written["status"], "OK")
        ac = written["abort_check"]
        self.assertTrue(ac["as_expected"])
        self.assertEqual(ac["expected"], EXPECT)
        self.assertEqual(ac["runs"]["presolve"], {"returncode": 3, "line": LINE, "matched": True})

    def test_a_run_that_does_not_abort_is_check(self):
        status, written = self.finish(manifest(rc=0, lines=[]))
        self.assertEqual(status, "CHECK")
        self.assertFalse(written["abort_check"]["runs"]["presolve"]["matched"])

    def test_another_return_code_is_check(self):
        self.assertEqual(self.finish(manifest(rc=2))[0], "CHECK")

    def test_another_message_is_check(self):
        other = "**** Exec Error at line 12: Execution halted: abort '*** something else'"
        status, written = self.finish(manifest(lines=[other]))
        self.assertEqual(status, "CHECK")
        self.assertIsNone(written["abort_check"]["runs"]["presolve"]["line"])

    def test_every_run_must_abort_as_expected(self):
        m = manifest()
        m["runs"]["convert"] = {"returncode": 0, "abort_lines": []}
        self.assertEqual(self.finish(m)[0], "CHECK")

    def test_a_missing_dump_is_still_check(self):
        self.assertEqual(self.finish(manifest(dumps={"presolve": None}))[0], "CHECK")

    def test_the_listing_is_read_when_the_manifest_has_no_abort_lines(self):
        # a reference made before abort_lines was recorded: raw/tjl_<run>.lst
        (self.out / "raw" / "tjl_presolve.lst").write_text(LISTING)
        self.assertEqual(self.finish(manifest(lines=None))[0], "OK")
        (self.out / "raw" / "tjl_presolve.lst").write_text("nothing\n")
        self.assertEqual(self.finish(manifest(lines=None))[0], "CHECK")

    def test_without_expect_abort_nothing_changes(self):
        status, written = self.finish(manifest(expect=None))
        self.assertEqual(status, "CHECK")                       # a non-zero return code, as before
        self.assertNotIn("abort_check", written)
        self.assertEqual(self.finish(manifest(rc=0, lines=[], expect=None))[0], "OK")

    def test_a_malformed_expect_abort_stops(self):
        for bad in (True, {"returncode": 3}, {"message": "x"}, {"returncode": "3", "message": "x"}):
            with self.subTest(bad=bad), self.assertRaises(SystemExit):
                expected_abort(manifest(expect=bad))

    def test_a_malformed_expect_abort_stops_before_any_run(self):
        # checked when the suite is loaded (main, check_expect_abort), before GAMS runs
        suite = {"models": {"A": {"name": "A"}, "B": {"name": "B", "expect_abort": {"returncode": "3", "message": "x"}},
                            "C": {"name": "C", "expect_abort": EXPECT}}}
        check_expect_abort(suite, ["A", "C"])
        with self.assertRaises(SystemExit):
            check_expect_abort(suite, ["A", "B"])

    def test_the_manifest_is_kept_when_finish_stops(self):
        # a bad entry reaching finish all the same: the manifest of the runs is on disk before it stops
        m = manifest(expect={"returncode": "3", "message": "x"})
        with self.assertRaises(SystemExit):
            finish(self.out, m, "M", "reduce_off")
        written = json.loads((self.out / "manifest.json").read_text())
        self.assertEqual(written["runs"]["presolve"]["returncode"], 3)

    def test_abort_lines(self):
        f = self.out / "x.lst"
        f.write_text(LISTING)
        self.assertEqual(abort_lines(f), [LINE])
        self.assertEqual(abort_lines(self.out / "none.lst"), [])

    def test_crafted_toml(self):
        # the cases made to abort, and nothing else: each with a return code and a message
        crafted = tomllib.loads((HERE.parent / "crafted.toml").read_text())
        marked = {m["name"]: m["expect_abort"] for m in crafted["model"] if "expect_abort" in m}
        self.assertEqual(set(marked), {"TIMES_Demo-demo12_v498q"})
        for name, e in marked.items():
            self.assertEqual(expected_abort({"model": name, "suite_entry": {"expect_abort": e}}), e)
            self.assertIn(e["message"], LINE)


if __name__ == "__main__":
    unittest.main()
