"""The relative gap of a mixed-integer reference solve (harness 0.3.12; plan-q38, James, 30 Dec 2026):
zero, or ETL's own 1e-6, set by reference/gams/equ_ext.tjlref, read back from the solver's log and
recorded in the manifest (mixed_integer); any other gap in force makes the reference CHECK.

No GAMS needed; runs in CI with the other harness tests. The listings and logs are made up.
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

from make_reference import (MIP_RULE_FILE, finish, gap_problems, mixed_integer_record,  # noqa: E402
                            solve_types, solver_gaps, solver_problems)

GAMS = HERE.parent / "gams"


def summary(kind, solver):
    return ("               S O L V E      S U M M A R Y\n\n     MODEL   TIMES               OBJECTIVE  OBJZ\n"
            f"     TYPE    {kind:<8}            DIRECTION  MINIMIZE\n     SOLVER  {solver:<8}            FROM LINE  7\n\n"
            "**** SOLVER STATUS     1 Normal Completion\n")


def cplex(rel=None, opt="0"):
    return ("--- Executing CPLEX (Solvelink=2): elapsed 0:00:00.003\nCPXPARAM_Threads                       4\n"
            f"CPXPARAM_MIP_Tolerances_AbsMIPGap                {opt}\n"
            + (f"CPXPARAM_MIP_Tolerances_MIPGap                   {rel}\n" if rel else "")
            + "--- Reading solution for model TIMES\n--- Executing after solve: elapsed 0:00:00.029\n")


def highs(rel=None):
    return ("--- Executing HIGHS (Solvelink=2): elapsed 0:00:00.003\n"
            + (f"  mip_rel_gap          = {rel}\n" if rel else "") + "  mip_abs_gap          = 0\n"
            "--- Executing after solve: elapsed 0:00:00.029\n")


class MipGapTests(unittest.TestCase):

    def record(self, lst, log, rule=None, tag="solve_cplex", solver="CPLEX"):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            (d / f"tjl_{tag}.lst").write_text(lst)
            (d / f"tjl_{tag}.log").write_text(log)
            if rule:
                (d / MIP_RULE_FILE).write_text(rule + "\n")
            return mixed_integer_record(d, tag, solver)

    def test_an_lp_run_records_nothing(self):
        self.assertIsNone(self.record(summary("LP", "CPLEX"), cplex()))
        self.assertEqual(gap_problems({"solve_cplex": {"returncode": 0}}), [])

    def test_the_gap_in_force_is_read_from_the_log(self):
        rec = self.record(summary("MIP", "CPLEX"), cplex("0"), "zero")
        self.assertEqual(rec, {"solver_asked": "CPLEX", "rule": "zero", "optcr_required": 0.0, "solves": [
            {"step": 1, "type": "MIP", "solver": "CPLEX", "optcr": 0.0, "optca": 0.0}]})
        self.assertEqual(gap_problems({"solve_cplex": {"mixed_integer": rec}}), [])
        rec = self.record(summary("MIP", "HIGHS"), highs("0"), "zero", "solve_highs")
        self.assertEqual((rec["solves"][0]["optcr"], rec["solves"][0]["optca"]), (0.0, 0.0))

    def test_etl_keeps_its_own(self):
        # CPLEX prints GAMS's 0.000001 as the nearest binary number
        for lst, log in ((summary("MIP", "CPLEX"), cplex("9.9999999999999995e-07")), (summary("MIP", "HIGHS"), highs("1e-06"))):
            rec = self.record(lst, log, "etl")
            self.assertEqual(rec["optcr_required"], 1e-6)
            self.assertEqual(gap_problems({"solve_cplex": {"mixed_integer": rec}}), [])
        rec = self.record(summary("MIP", "CPLEX"), cplex("0.01"), "etl")
        self.assertEqual(gap_problems({"solve_cplex": {"mixed_integer": rec}}),
                         ["solve_cplex solve 1 (CPLEX): optcr 0.01, 1e-06 required"])

    def test_another_gap_in_force_is_a_problem(self):
        def problems(log, rule="zero"):
            return gap_problems({"solve_cplex": {"mixed_integer": self.record(summary("MIP", "CPLEX"), log, rule)}})
        self.assertEqual(problems(cplex("0.02")), ["solve_cplex solve 1 (CPLEX): optcr 0.02, 0 required"])
        # not shown: the solver's own default, 1e-4
        self.assertEqual(problems(cplex()), ["solve_cplex solve 1 (CPLEX): optcr 0 required, none shown in the log"])
        self.assertEqual(problems(cplex("0", opt="20")), ["solve_cplex solve 1 (CPLEX): optca 20, 0 required"])
        self.assertEqual(problems(cplex("0"), None),
                         ["solve_cplex solve 1 (CPLEX): MIP, but the run named no rule for its gap"])
        self.assertEqual(problems("")[0], "solve_cplex solve 1 (CPLEX): optcr 0 required, none shown in the log")

    def test_every_solve_of_a_run(self):
        lst = summary("MIP", "CPLEX") + summary("LP", "CPLEX") + summary("MIP", "CPLEX")
        rec = self.record(lst, cplex("0") + cplex() + cplex("0.02"), "zero")
        self.assertEqual([(s["step"], s["optcr"]) for s in rec["solves"]], [(1, 0.0), (3, 0.02)])

    def test_another_solver_than_the_one_asked_for_is_a_problem(self):
        # LP=HIGHS on the command line does not choose the solver of a MIP
        def problems(ran, asked, tag, log=""):
            rec = self.record(summary("MIP", ran), log, "zero", tag, asked)
            return solver_problems({tag: {"mixed_integer": rec}})
        self.assertEqual(problems("CPLEX", "HIGHS", "solve_highs"),
                         ["solve_highs solve 1 (MIP): CPLEX ran, HIGHS was asked for"])
        self.assertEqual(problems("CPLEX", "CONVERT", "convert"),
                         ["convert solve 1 (MIP): CPLEX ran, CONVERT was asked for"])
        self.assertEqual(problems("HIGHS", "highs", "solve_highs") + problems("CONVERT", "CONVERT", "convert"), [])
        self.assertEqual(solver_problems({"solve_cplex": {"returncode": 0}}), [])
        # CONVERT solves nothing, so it has no gap to check
        rec = self.record(summary("MIP", "CONVERT"), "", "zero", "convert", "CONVERT")
        self.assertEqual(gap_problems({"convert": {"mixed_integer": rec}}), [])

    def test_another_solver_is_check(self):
        for asked, want in (("CPLEX", "OK"), ("HIGHS", "CHECK")):
            run = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0},
                   "mixed_integer": self.record(summary("MIP", "CPLEX"), cplex("0"), "zero", solver=asked)}
            out = io.StringIO()
            with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
                self.assertEqual(finish(Path(d), {"runs": {"solve_x": run}, "dumps": {"final": {}}}, "m", "v"), want)
            self.assertEqual("not the solver asked for: solve_x solve 1 (MIP): CPLEX ran" in out.getvalue(), want == "CHECK")

    def test_parsers_without_a_file(self):
        self.assertEqual((solve_types(Path("none.lst")), solver_gaps(Path("none.log"))), ([], []))
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "x.log"
            f.write_text("--- Executing XPRESS (Solvelink=2): elapsed\n")
            self.assertEqual(solver_gaps(f), [{"solver": "XPRESS", "optcr": None, "optca": None}])

    def test_another_gap_is_check(self):
        for log, want in ((cplex("0"), "OK"), (cplex("0.02"), "CHECK")):
            run = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0},
                   "mixed_integer": self.record(summary("MIP", "CPLEX"), log, "zero")}
            out = io.StringIO()
            with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(out):
                self.assertEqual(finish(Path(d), {"runs": {"solve_cplex": run}, "dumps": {"final": {}}}, "m", "v"), want)
                written = json.loads((Path(d) / "manifest.json").read_text())
            self.assertEqual(written["runs"]["solve_cplex"]["mixed_integer"]["optcr_required"], 0.0)
            self.assertEqual("not the required gap: solve_cplex solve 1" in out.getvalue(), want == "CHECK")

    def test_the_hook_leaves_an_lp_run_before_its_statement(self):
        code = [ln.strip() for ln in (GAMS / "equ_ext.tjlref").read_text().splitlines() if ln.strip() and not ln.startswith("*")]
        stop = code.index("$IFI NOT '%TJL_MIXLP%'==MI $EXIT")
        self.assertEqual(code[-1], "OPTION OPTCR = 0;")
        etl = code.index("$IF '%ETL%' == YES $EXIT")                # ETL keeps its own
        self.assertTrue(stop < etl < len(code) - 1)
        # before the exit: the checkpoint of stepped runs and compile-time settings, nothing else
        self.assertTrue(all(ln.startswith("$") for ln in code[:stop]))
        self.assertEqual([ln for ln in code[:stop] if "execute_unload" in ln],
                         ["$IF SET TJL_CHECKPOINTS $IF SET STEPPED execute_unload 'tjl_equ.gdx';"])
        solver = code.index("$IFI '%TJL_MIXLP%%TJL_NONLP%P'==MIP OPTION MIP = %gams.lp%;")
        self.assertTrue(stop < solver < etl)                       # under ETL too, never in an LP run
        self.assertIn(f"$ECHO zero > {MIP_RULE_FILE}", code)


if __name__ == "__main__":
    unittest.main()
