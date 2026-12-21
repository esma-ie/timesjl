"""The solver option file of a reference solve run, and its reference override (harness 0.3.11;
James, 21 Dec 2026): find_solver_opts, prepare_workdir, the manifest's solver_options_source.

No GAMS needed; runs in CI with the other harness tests.
"""

import json
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from make_reference import find_solver_opts, load_suite, prepare_workdir, solver_options_source  # noqa: E402

RUN = """\
$TITLE toy
$BATINCLUDE initsys.mod
$BATINCLUDE initmty.mod
$BATINCLUDE maindrv.mod mod
"""


class SolverOptTests(unittest.TestCase):

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.own = t / "src" / "dd" / "case"
        self.over = t / "repo" / "reference" / "solver_opts" / "toy"
        for d in (self.own, self.over / "reduce_off"):
            d.mkdir(parents=True)
        (self.own / "cplex.opt").write_text("* the model's own\nthreads -1\nlpmethod 6\n")
        (self.own / "highs.opt").write_text("threads -1\n")
        (self.own / "case.run").write_text(RUN)
        (self.over / "cplex.opt").write_text("* override\nthreads 0\nlpmethod 4\nscaind 1\n")
        (self.over / "reduce_off" / "cplex.opt").write_text("* override, reduce_off\nthreads 0\nlpmethod 2\n")
        (t / "repo" / "reference" / "suite.toml").write_text(
            '[roots]\nsolver_opts = "solver_opts"\n\n'
            '[[model]]\nname = "toy"\nkind = "run"\nredistribute = "public"\n'
            'run_file = "{src}/dd/case/case.run"\nsolver_opt_dir = "{src}/dd/case"\n'
            'solver_opt_override_dir = "{solver_opts}/toy"\n\n'
            '[[model]]\nname = "plain"\nkind = "run"\nredistribute = "public"\n'
            'run_file = "{src}/dd/case/case.run"\nsolver_opt_dir = "{src}/dd/case"\n')
        self.suite = load_suite(t / "repo" / "reference" / "suite.toml", {"src": str(t / "src")})
        self.work = t / "work"

    def tearDown(self):
        self.tmp.cleanup()

    def opts(self, name, solver, variant=None, raw=True):
        model = self.suite["fill"](self.suite["models"][name])
        return find_solver_opts(model, solver, variant, self.suite["models"][name] if raw else None)

    def test_override_wins(self):
        o = self.opts("toy", "CPLEX", "as_run")["cplex.opt"]
        self.assertEqual(o["file"], self.over / "cplex.opt")
        self.assertTrue(o["override"])

    def test_variant_subfolder_wins(self):
        o = self.opts("toy", "CPLEX", "reduce_off")["cplex.opt"]
        self.assertEqual(o["file"], self.over / "reduce_off" / "cplex.opt")
        self.assertEqual(o["path"], "{solver_opts}/toy/reduce_off/cplex.opt")

    def test_missing_override_falls_back_to_the_models_file(self):
        o = self.opts("toy", "HIGHS", "reduce_off")["highs.opt"]
        self.assertEqual(o["file"], self.own / "highs.opt")
        self.assertEqual(o, {"file": self.own / "highs.opt", "override": False, "path": "{src}/dd/case/highs.opt"})

    def test_without_override_key_the_old_behaviour(self):
        o = self.opts("plain", "CPLEX", "as_run")
        self.assertEqual(list(o), ["cplex.opt"])
        self.assertEqual(o["cplex.opt"]["file"], self.own / "cplex.opt")
        self.assertFalse(o["cplex.opt"]["override"])
        self.assertEqual(self.opts("plain", "XPRESS", "as_run"), {})

    def test_provenance_holds_no_absolute_path(self):
        for name, solver, variant in [("toy", "CPLEX", "as_run"), ("toy", "CPLEX", "reduce_off"),
                                      ("toy", "HIGHS", "as_run"), ("plain", "CPLEX", "as_run")]:
            o = self.opts(name, solver, variant)[f"{solver.lower()}.opt"]
            self.assertTrue(o["path"].startswith("{"), o["path"])
            self.assertNotIn(self.tmp.name, o["path"])
        self.assertEqual(self.opts("toy", "CPLEX", "as_run")["cplex.opt"]["path"], "{solver_opts}/toy/cplex.opt")
        # without the raw entry, only the file name
        self.assertEqual(self.opts("toy", "CPLEX", "as_run", raw=False)["cplex.opt"]["path"], "cplex.opt")

    def test_manifest_record(self):
        rec = solver_options_source(self.opts("toy", "CPLEX", "reduce_off"))
        self.assertEqual(json.loads(json.dumps(rec)),
                         {"cplex.opt": {"override": True, "path": "{solver_opts}/toy/reduce_off/cplex.opt"}})
        self.assertEqual(solver_options_source(self.opts("plain", "CPLEX", "as_run")),
                         {"cplex.opt": {"override": False, "path": "{src}/dd/case/cplex.opt"}})
        self.assertEqual(solver_options_source({}), {})

    def test_thread_limit_applies_to_the_override(self):
        model = self.suite["fill"](self.suite["models"]["toy"])
        opts = self.opts("toy", "CPLEX", "as_run")
        _, report = prepare_workdir(self.work, model, {}, {n: o["file"] for n, o in opts.items()}, threads=6)
        text = (self.work / "cplex.opt").read_text()
        self.assertIn("* override\nthreads 6\nlpmethod 4\nscaind 1\n", text)
        self.assertEqual(report["solver_option_changes"], {"cplex.opt": ["threads 0 -> threads 6"]})
        # the override itself is never changed
        self.assertIn("threads 0", (self.over / "cplex.opt").read_text())


if __name__ == "__main__":
    unittest.main()
