"""GAMS's raw solver and model status of every solve in the manifest (make_reference.py: ``solves``,
raw_status_lines). Only recorded and printed: the status OK or CHECK is unchanged.

No GAMS needed; runs in CI with the other harness tests.
"""

import json
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from make_reference import finish, parse_solves, raw_status_lines  # noqa: E402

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

    def test_the_status_is_unchanged(self):
        # a solve with status 4 and return code 0 stays OK; the codes are printed only
        m = {"model": "M", "suite_entry": {}, "dumps": {"final": {"dir": "final"}},
             "runs": {"solve_cplex": {"returncode": 0, "solves": [{"step": 1, "solver_status": 4, "model_status": 1}]}}}
        with tempfile.TemporaryDirectory() as d:
            self.assertEqual(finish(Path(d), m, "M", "reduce_off"), "OK")
            written = json.loads((Path(d) / "manifest.json").read_text())
        self.assertEqual(written["runs"]["solve_cplex"]["solves"][0]["solver_status"], 4)


if __name__ == "__main__":
    unittest.main()
