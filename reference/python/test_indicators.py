"""The indicator constraints of a discrete unit commitment run (DUC YES; harness 0.3.13): the option file
TIMES adds them to (eqlducs.vda L145-154, v4.9.8), CONVERT's option file 2, the record and its CHECK.

No GAMS needed: a stand-in does what eqlducs.vda does with the files of the work folder.
"""

import argparse
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import make_reference  # noqa: E402
from make_reference import (INDIC_BASE, check_indicator_solvers, finish, indicator_record,  # noqa: E402
                            place_indicator_base, sets_duc)

LINES = ["indic eq_sdind_0(r,v,t,p,tsl,s,ips,l)$var_onind(r,v,t,p,s,l) 0",
         "indic eq_sdind_1(r,v,t,p,tsl,s,ips,l)$var_onind(r,v,t,p,s,l) 1"]
RUN = "$SET {duc}\n$BATINCLUDE initsys.mod\n$BATINCLUDE initmty.mod\n$BATINCLUDE maindrv.mod mod\n"


def times(work):
    """eqlducs.vda L150-154: INDIC.TXT, and <solver>.op2 for each of the two .opt files that is there."""
    (work / "indic.txt").write_text("".join(ln + "\n" for ln in LINES))
    for name in ("cplex", "xpress"):
        if (work / f"{name}.opt").exists():
            (work / f"{name}.op2").write_text((work / f"{name}.opt").read_text() + (work / "indic.txt").read_text())


class IndicatorTests(unittest.TestCase):

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.work = Path(t.name)

    def test_which_run_files_set_it(self):
        for text, want in (("$SET DUC YES\n", True), ("$   setglobal duc 'yes'  \n", True), ("$SET DUC YES\r\n", True),
                           ("*$SET DUC YES\n", False), ("$SET DUC NO\n", False), ("$SET REDUCE YES\n", False), ("", False)):
            self.assertEqual(sets_duc(text), want, text)
        # GAMS takes these two as well; the README says that they are not seen beforehand
        self.assertFalse(sets_duc('$SET DUC "YES"\n') or sets_duc("$IFI 1==1 $SET DUC YES\n"))
        self.assertTrue(sets_duc("", ["--DUC=YES"]))

    def test_times_finds_an_option_file_to_add_to(self):
        for model, base, start in ((None, "harness", INDIC_BASE), ("epgap 0\n", "model", "epgap 0\n"),
                                   ("threads 6", "model", "threads 6\n")):       # no end of line: cat would join two
            for f in self.work.iterdir():
                f.unlink()
            if model:
                (self.work / "cplex.opt").write_text(model)
            self.assertEqual(place_indicator_base(self.work, "CPLEX"), base)
            times(self.work)
            rec = indicator_record(self.work, "solve_cplex", "CPLEX", base)
            self.assertEqual(rec, {"lines": LINES, "option_file": "cplex.op2", "in_option_file": True, "base": base,
                                   "option_text": start + "\n".join(LINES) + "\n"})
            self.assertTrue((self.work / "tjl_solve_cplex_indic.txt").exists())       # goes to raw/ with tjl_<tag>*
        self.assertIsNone(place_indicator_base(self.work, "HIGHS"))

    def test_a_solve_without_them_is_check(self):
        times(self.work)                                  # no cplex.opt: no cplex.op2
        ended = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}
        for solver in ("CPLEX", "HIGHS"):
            tag, out = f"solve_{solver.lower()}", io.StringIO()
            rec = indicator_record(self.work, tag, solver)
            self.assertEqual((rec["in_option_file"], rec["option_text"]), (False, None))
            runs = {tag: {**ended, "indicators": rec}}
            with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
                self.assertEqual(finish(Path(d), {"runs": runs, "dumps": {}}, "m", "v"), "CHECK")
            self.assertIn(f"solved without its indicator constraints: {tag}: {solver.lower()}.op2", out.getvalue())

    def test_an_option_file_with_one_of_the_two_lines_is_check(self):
        times(self.work)
        ended = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}
        for held, whole in ((LINES[:1], False), (LINES[1:], False), (LINES, True)):
            (self.work / "cplex.op2").write_text("threads 6\n" + "\n".join(held) + "\n")
            rec = indicator_record(self.work, "solve_cplex", "CPLEX", "model")
            self.assertEqual((rec["lines"], rec["in_option_file"]), (LINES, whole), held)
            with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()):
                status = finish(Path(d), {"runs": {"solve_cplex": {**ended, "indicators": rec}}, "dumps": {}}, "m", "v")
            self.assertEqual(status, "OK" if whole else "CHECK", held)

    def test_a_run_without_them_records_nothing(self):
        self.assertIsNone(indicator_record(self.work, "solve_cplex", "CPLEX"))
        self.assertEqual(list(self.work.iterdir()), [])

    def convert(self, duc):
        """A CONVERT run with a stand-in for GAMS: the files of its work folder, its record, the status."""
        run = self.work / "m.run"
        run.write_text(RUN.format(duc=duc))
        out = self.work / "out"
        (out / "raw").mkdir(parents=True, exist_ok=True)
        seen = {}

        def gams(_gams, work, *_, **__):
            seen.update({f.name: f.read_text() for f in work.glob("convert.*")})
            if "YES" in duc:
                times(work)
            return {"returncode": 0}

        manifest = {"runs": {}, "dumps": {}}
        args = argparse.Namespace(gams="gams", solvers=["CPLEX"], limits={}, sysdir=None)
        with mock.patch.multiple(make_reference, run_gams=gams, convert=lambda *_: {}), contextlib.redirect_stdout(io.StringIO()):
            make_reference.convert_run(args, {"kind": "run", "run_file": str(run)}, {}, [], [], out, self.work / "w",
                                       manifest, "m", "v")
            return seen, manifest["runs"]["convert"], finish(out, manifest, "m", "v")

    def test_convert_reads_its_options_as_file_2(self):
        seen, rec, status = self.convert("DUC YES")
        self.assertEqual(set(seen), {"convert.opt", "convert.op2"})
        self.assertEqual(seen["convert.op2"], seen["convert.opt"])              # and no indicator line in it
        self.assertEqual((rec["indicators"]["lines"], rec["indicators"]["in_option_file"], status), (LINES, False, "OK"))
        seen, rec, status = self.convert("DUC NO")
        self.assertEqual((set(seen), "indicators" in rec, status), ({"convert.opt"}, False, "OK"))

    def test_a_solve_run_from_end_to_end(self):
        # make_one with stand-ins for GAMS, the GDX reader and the two runs after the solve
        run = self.work / "m.run"
        for duc, base in (("DUC YES", "harness"), ("DUC NO", None)):
            run.write_text(RUN.format(duc=duc))

            def gams(_gams, work, *_, **__):
                self.assertEqual((work / "cplex.opt").exists(), base is not None)
                if base:
                    times(work)
                return {"returncode": 0}

            args = argparse.Namespace(gams="gams", solvers=["CPLEX"], sysdir=None, only=None, out=self.work / duc,
                                      work=self.work / f"{duc}_work", limits={"threads": 6, "pool": 0, "max_parallel": 0})
            suite = {"models": {"m": {"kind": "run", "run_file": str(run)}}, "fill": lambda m: m}
            with mock.patch.multiple(make_reference, run_gams=gams, convert=lambda *_: {}, keep_vd=lambda *_: None,
                                     read_solveinfo=lambda *_: {"modelstat": 1.0, "solvestat": 1.0},
                                     presolve_run=lambda *_, **__: None, convert_run=lambda *_: None), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(make_reference.make_one(args, suite, "m", "as_run", {"path": str(self.work)}), "OK")
            out = self.work / duc / "m" / "as_run"
            rec = json.loads((out / "manifest.json").read_text())["runs"]["solve_cplex"]
            self.assertEqual(rec["solver_options"], {})                 # the model has no option file of its own
            self.assertEqual((rec.get("indicators") or {}).get("base"), base)
            self.assertEqual((out / "raw" / "tjl_solve_cplex_indic.txt").exists(), base is not None)

    def test_another_solver_is_refused_before_the_run(self):
        run = self.work / "m.run"
        run.write_text(RUN.format(duc="DUC YES"))
        models = {"uc": {"run_file": str(run)}, "off": {"run_file": str(run), "overrides": {"DUC": "NO"}},
                  "dd": {"kind": "dd"}, "over": {"kind": "dd", "overrides": {"duc": "YES"}}}
        suite = {"models": models, "fill": lambda m: m}
        check_indicator_solvers(suite, list(models), ["CPLEX"])
        check_indicator_solvers(suite, ["dd", "off"], ["CPLEX", "HIGHS"])
        for m in ("uc", "over"):
            with self.assertRaisesRegex(SystemExit, f"{m}: DUC YES.*not for HIGHS"):
                check_indicator_solvers(suite, [m], ["CPLEX", "HIGHS"])

    def test_main_refuses_it_before_the_first_run(self):
        run = self.work / "m.run"
        run.write_text(RUN.format(duc="DUC YES"))
        (self.work / "suite.toml").write_text(f"[[model]]\nname = 'uc'\nkind = 'run'\nrun_file = '{run.as_posix()}'\n")
        made = []

        def main(*more):
            with mock.patch.multiple(make_reference, gams_system_directory=lambda _: "sys", check_source=lambda *_: {},
                                     make_one=lambda _a, _s, m, v, _i: made.append((m, v)) or "OK"), \
                    contextlib.redirect_stdout(io.StringIO()):
                return make_reference.main(["--suite", str(self.work / "suite.toml"), "--out", str(self.work / "out"),
                                            "--root", f"times_source={self.work}", "--variant", "as_run", *more])

        with self.assertRaisesRegex(SystemExit, "uc: DUC YES.*not for HIGHS"):
            main("--solvers", "CPLEX,HIGHS")
        self.assertEqual(made, [])
        self.assertEqual(main("--solvers", "CPLEX"), 0)
        self.assertEqual(main("--solvers", "HIGHS", "--only", "presolve"), 0)      # nothing is solved
        self.assertEqual(made, [("uc", "as_run")] * 2)


if __name__ == "__main__":
    unittest.main()
