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

from make_reference import (check_override_roots, find_solver_opts, load_suite, prepare_workdir,  # noqa: E402
                            solver_options_source)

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


class OverrideRootTests(unittest.TestCase):
    """check_override_roots: --root may not move a public model's override out of the repository."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        t = Path(self.tmp.name)
        self.repo = t / "repo"
        (self.repo / "reference" / "solver_opts" / "toy").mkdir(parents=True)
        (t / "elsewhere" / "toy").mkdir(parents=True)
        self.elsewhere = t / "elsewhere"
        self.toml = self.repo / "reference" / "suite.toml"
        self.toml.write_text(
            '[roots]\nsolver_opts = "solver_opts"\n\n'
            '[[model]]\nname = "pub"\nredistribute = "public"\nsolver_opt_override_dir = "{solver_opts}/toy"\n\n'
            '[[model]]\nname = "priv"\nredistribute = "private"\nsolver_opt_override_dir = "{solver_opts}/toy"\n\n'
            '[[model]]\nname = "plain"\nredistribute = "public"\nsolver_opt_dir = "{solver_opts}/toy"\n')

    def tearDown(self):
        self.tmp.cleanup()

    def test_the_suites_own_root_passes(self):
        check_override_roots(load_suite(self.toml, {}), ["pub", "priv", "plain"], self.repo)

    def test_a_root_given_on_the_command_line_is_refused_for_a_public_model(self):
        suite = load_suite(self.toml, {"solver_opts": str(self.elsewhere)})
        with self.assertRaises(SystemExit) as cm:
            check_override_roots(suite, ["pub", "priv", "plain"], self.repo)
        self.assertIn("pub: its override option folder {solver_opts}/toy resolves to", str(cm.exception))
        self.assertIn("outside the repository", str(cm.exception))
        self.assertNotIn("priv", str(cm.exception))      # not public: a local root is allowed
        self.assertNotIn("plain", str(cm.exception))     # no override key
        check_override_roots(suite, ["priv", "plain"], self.repo)

    def test_a_root_inside_the_repository_passes(self):
        suite = load_suite(self.toml, {"solver_opts": str(self.repo / "reference" / "solver_opts")})
        check_override_roots(suite, ["pub"], self.repo)

    def test_the_real_suite_passes(self):
        # no model uses the key yet; this keeps the check in step with suite.toml when one does
        real = HERE.parent / "suite.toml"
        import re
        roots = {r: f"/roots/{r}" for r in set(re.findall(r"\{([a-z_]+)\}", real.read_text()))
                 if r != "solver_opts"}
        suite = load_suite(real, roots)
        check_override_roots(suite, list(suite["models"]))


if __name__ == "__main__":
    unittest.main()
