"""GAMS's raw solver and model status of every solve in the manifest (make_reference.py: ``solves``,
raw_status_lines), and the rule on them (solve_status_problems, harness 0.3.11): a reference solve
must be optimal, model status 1 and solve status 1, or the reference is CHECK (q1 of 18 Dec 2026,
answered no by James on 21 Dec 2026; until then the codes were only recorded and printed).

No GAMS needed; runs in CI with the other harness tests.
"""

import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from make_reference import finish, finite, parse_solves, raw_status_lines, solve_status_problems  # noqa: E402

# a made-up listing: CPLEX ending "optimal with unscaled infeasibilities" (solver status 4, model status 1)
LISTING = """\
MODEL STATISTICS

BLOCKS OF EQUATIONS         104     SINGLE EQUATIONS        5,921
BLOCKS OF VARIABLES          27     SINGLE VARIABLES        6,717
NON ZERO ELEMENTS        20,736

               S O L V E      S U M M A R Y

     MODEL   TIMES               OBJECTIVE  OBJZ
**** SOLVER STATUS     4 Terminated By Solver
**** MODEL STATUS      1 Optimal
**** OBJECTIVE VALUE         12397965.9863
"""


class RawStatusTests(unittest.TestCase):
    def test_parse_solves_keeps_the_raw_codes(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "x.lst"
            f.write_text(LISTING)
            (s,) = parse_solves(f)
        self.assertEqual((s["solver_status"], s["model_status"]), (4, 1))

    def test_lines_for_solves_not_1_1(self):
        m = {"runs": {
            "solve_cplex": {"returncode": 0, "solves": [{"step": 1, "solver_status": 4, "model_status": 1}],
                            "solveinfo": {"modelstat": 1.0, "solvestat": 4.0}},
            "solve_highs": {"returncode": 0, "solves": [{"step": 1, "solver_status": 1, "model_status": 1}]},
            "convert": {"returncode": 0, "solveinfo": {"modelstat": 14.0, "solvestat": 1.0}},   # CONVERT: always 14
            "presolve": {"returncode": 0},
        }}
        self.assertEqual(raw_status_lines(m), ["solve_cplex: GAMS solver status 4, model status 1"])

    def test_steps_and_solveinfo(self):
        # a stepped run's steps (keep_steps), and a reference made before ``solves``: its solveinfo
        m = {"runs": {"solve_cplex": {"steps": [{"step": 1, "solver_status": 1, "model_status": 1},
                                                {"step": 2, "solver_status": 4, "model_status": 7}]},
                      "solve_highs": {"solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}}}
        self.assertEqual(raw_status_lines(m), ["solve_cplex solve 2: GAMS solver status 4, model status 7"])
        m["runs"]["solve_highs"]["solveinfo"] = {"modelstat": 7.0, "solvestat": 4.0}
        self.assertEqual(raw_status_lines(m)[1], "solve_highs: GAMS solver status 4, model status 7")

    def test_a_solve_not_1_1_is_check(self):
        # harness 0.3.11 (q1, 21 Dec 2026): a solve with status 4 and return code 0 is CHECK, no longer OK;
        # the codes are still recorded as GAMS gave them
        m = {"model": "M", "suite_entry": {}, "dumps": {"final": {"dir": "final"}},
             "runs": {"solve_cplex": {"returncode": 0, "solves": [{"step": 1, "solver_status": 4, "model_status": 1}],
                                      "solveinfo": {"modelstat": 1.0, "solvestat": 4.0}}}}
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(finish(Path(d), m, "M", "reduce_off"), "CHECK")
            written = json.loads((Path(d) / "manifest.json").read_text())
        self.assertEqual(written["status"], "CHECK")
        self.assertEqual(written["runs"]["solve_cplex"]["solves"][0]["solver_status"], 4)

    def test_a_solve_without_an_objective(self):
        # harness 0.3.12: GAMS writes NA for the objective of an infeasible model; float("NA") stopped the harness
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()) as text:
            f = Path(d) / "x.lst"
            f.write_text(LISTING.replace("STATUS     4 Terminated By Solver", "STATUS     1 Normal Completion")
                         .replace("STATUS      1 Optimal", "STATUS     19 Infeasible - No Solution")
                         .replace("12397965.9863", "           NA"))
            solves = parse_solves(f)
            self.assertEqual([(s["solver_status"], s["model_status"], s["objective"]) for s in solves], [(1, 19, None)])
            # err_stat.mod L69 then aborts the run, so there is no tjl_solveinfo.gdx
            m = {"model": "M", "suite_entry": {}, "dumps": {"final": {}},
                 "runs": {"solve_cplex": {"returncode": 3, "solves": solves, "solveinfo": {}}}}
            self.assertEqual(finish(Path(d), m, "M", "reduce_off"), "CHECK")
            written = json.loads((Path(d) / "manifest.json").read_text())
        self.assertIsNone(written["runs"]["solve_cplex"]["solves"][0]["objective"])
        self.assertIn("solve_cplex solve 1: model status 19, solver status 1", text.getvalue())
        self.assertIn("solve_cplex solve 1: no objective value", text.getvalue())

    def test_no_objective_is_never_a_pass(self):
        # also where the codes read 1/1; an entry made before harness 0.3.12 may lack the key
        st = {"step": 1, "solver_status": 1, "model_status": 1}
        self.assertEqual(solve_status_problems({"solve_cplex": solve(solves=[{**st, "objective": None}])}),
                         ["solve_cplex solve 1: no objective value"])
        self.assertEqual(solve_status_problems({"solve_cplex": solve(solves=[st, {**st, "objective": 0.0}])}), [])

    def test_finite(self):
        for x in ("NA", "UNDF", "+INF", "-INF", "", None, float("nan"), float("inf")):
            self.assertIsNone(finite(x), x)
        self.assertEqual((finite("-1395.0000"), finite(0.0)), (-1395.0, 0.0))


def solve(m=1.0, s=1.0, **kw):
    return {"returncode": 0, "solveinfo": {"modelstat": m, "solvestat": s, "objval": 1.0}, **kw}


class SolveStatusTests(unittest.TestCase):

    def finish(self, runs):
        out = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
            status = finish(Path(d), {"runs": runs, "dumps": {"final": {}}}, "m", "v")
        return status, out.getvalue()

    def test_optimal_is_ok(self):
        runs = {"presolve": {"returncode": 0}, "solve_cplex": solve(), "solve_highs": solve(),
                "convert": {"returncode": 0, "solveinfo": {"modelstat": 14.0, "solvestat": 1.0}}}
        self.assertEqual(self.finish(runs), ("OK", "[m/v] OK\n"))

    def test_not_optimal_is_check_with_the_raw_codes(self):
        status, text = self.finish({"solve_cplex": solve(m=7.0, s=3.0), "convert": {"returncode": 0}})
        self.assertEqual(status, "CHECK")
        self.assertIn("not optimal: solve_cplex: modelstat 7, solvestat 3", text)

    def test_second_solver_counts_too(self):
        status, text = self.finish({"solve_cplex": solve(), "solve_highs": solve(m=1.0, s=3.0)})
        self.assertEqual(status, "CHECK")
        self.assertIn("solve_highs: modelstat 1, solvestat 3", text)
        self.assertNotIn("solve_cplex:", text)

    def test_no_status_recorded_is_check(self):
        status, text = self.finish({"solve_cplex": {"returncode": 0, "solveinfo": {}}})
        self.assertEqual(status, "CHECK")
        self.assertIn("solve_cplex: no solve status recorded (modelstat ?, solvestat ?)", text)

    def test_convert_and_presolve_are_not_solves(self):
        # CONVERT returns model status 14 (no solution) by design; the pre-solve run solves nothing.
        runs = {"presolve": {"returncode": 0}, "convert": {"returncode": 0, "solveinfo": {"modelstat": 14.0}}}
        self.assertEqual(solve_status_problems(runs), [])

    def test_each_step_of_a_stepped_run(self):
        steps = [{"step": 1, "rows": 9, "columns": 9, "nonzeros": 9, "solver_status": 1, "model_status": 1},
                 {"step": 2, "rows": 9, "columns": 9, "nonzeros": 9, "solver_status": 1, "model_status": 14}]
        self.assertEqual(solve_status_problems({"solve_cplex": solve(steps=steps)}),
                         ["solve_cplex solve 2: model status 14, solver status 1"])
        steps[1]["model_status"] = 1
        self.assertEqual(solve_status_problems({"solve_cplex": solve(steps=steps)}), [])
        # a step whose listing has no SOLVE SUMMARY
        steps.append({"step": 3, "rows": 9, "columns": 9, "nonzeros": 9})
        self.assertEqual(solve_status_problems({"solve_cplex": solve(steps=steps)}),
                         ["solve_cplex solve 3: model status ?, solver status ?"])

    def test_solves_from_the_listing(self):
        # every SOLVE of the listing (``solves``), not only the last one (solveinfo)
        solves = [{"step": 1, "solver_status": 4, "model_status": 7}, {"step": 2, "solver_status": 1, "model_status": 1}]
        self.assertEqual(solve_status_problems({"solve_cplex": solve(solves=solves)}),
                         ["solve_cplex solve 1: model status 7, solver status 4"])

    def test_a_case_made_to_abort_is_not_judged_on_its_solves(self):
        # expect_abort (finish): the abort check stands in for the return codes and for this rule
        expect = {"returncode": 3, "message": "*** FATAL QA ERROR"}
        line = "**** Exec Error at line 1: Execution halted: abort$1 '*** FATAL QA ERROR - Check the QA_CHECK.LOG'"
        m = {"model": "M", "suite_entry": {"name": "M", "expect_abort": expect}, "dumps": {},
             "runs": {"solve_cplex": {"returncode": 3, "abort_lines": [line], "solveinfo": {}}}}
        out = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
            self.assertEqual(finish(Path(d), m, "M", "v"), "OK")
        self.assertNotIn("not optimal", out.getvalue())
        # the same run without expect_abort: CHECK, on its return code and on its missing codes
        m["suite_entry"] = {"name": "M"}
        out = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
            self.assertEqual(finish(Path(d), m, "M", "v"), "CHECK")
        self.assertIn("not optimal: solve_cplex: no solve status recorded", out.getvalue())

    def test_missing_dumps_and_not_optimal_both_named(self):
        out = io.StringIO()
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
            status = finish(Path(d), {"runs": {"solve_cplex": solve(m=2.0)}, "dumps": {"final": None}}, "m", "v")
        self.assertEqual(status, "CHECK")
        self.assertIn("missing: final; not optimal: solve_cplex: modelstat 2, solvestat 1", out.getvalue())


if __name__ == "__main__":
    unittest.main()
