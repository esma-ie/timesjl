"""The solver of each model type on GAMS's command line and in the manifest (harness 0.3.13): LP=, MIP= and
RMIP= in every run, the rest of the command line as harness 0.3.12 wrote it.

No GAMS needed: a stand-in takes its place.
"""

import contextlib
import io
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import make_reference  # noqa: E402
from make_reference import finish, run_gams, solver_args, solvers_asked  # noqa: E402


class Gams:
    """subprocess.Popen in run_gams: ends at once with return code 0."""

    def __init__(self, cmd, cwd, **kw):
        self.pid, self.returncode = os.getpid(), 0

    def poll(self):
        return 0


def command_0312(solver, tag, extra, threads, final_gdx):
    """The command line of harness 0.3.12, written out."""
    return ["gams", "t.run", "idir1=a", "idir2=b", "filecase=4", f"LP={solver}", f"o=tjl_{tag}.lst", "lo=2",
            f"logFile=tjl_{tag}.log", "profile=1", f"profileFile=tjl_{tag}_profile.txt", "stepSum=1",
            *(["gdx=tjl_final"] if final_gdx else []), f"threads={threads}", *extra]


class SolverTests(unittest.TestCase):

    def run_one(self, solver, tag, extra=(), final_gdx=True):
        with tempfile.TemporaryDirectory() as d:
            work = Path(d) / "M" / "as_run" / tag
            work.mkdir(parents=True)
            (work / "t.run").write_text("* nothing\n")
            with mock.patch.object(make_reference.subprocess, "Popen", Gams), \
                    mock.patch.object(make_reference.PoolRun, "_fits", lambda self, runs: ""):
                return run_gams("gams", work, "t.run", ["a", "b"], solver, list(extra), tag, final_gdx,
                                limits={"threads": 6, "pool": 48, "slot_dir": Path(d) / "slots", "peaks": {tag: 0.1}})

    def test_only_mip_and_rmip_are_new_on_the_command_line(self):
        for solver, tag, extra, gdx in (("CPLEX", "solve_cplex", ["--GAMS_CGI=WWW"], True),
                                        ("HIGHS", "solve_highs", ["--TJL_NODUMP=1"], True),
                                        ("CPLEX", "presolve", ["--TJL_CHECKPOINTS=1"], True),
                                        ("CONVERT", "convert", ["--ERR_ABORT=NO"], False)):
            cmd = self.run_one(solver, tag, extra, gdx)["command"]
            added = [f"MIP={solver}", f"RMIP={solver}"]
            self.assertEqual([a for a in cmd if a in added], added)
            self.assertEqual([a for a in cmd if a not in added], command_0312(solver, tag, extra, 6, gdx))

    def test_the_run_records_the_solver_of_each_type(self):
        res = self.run_one("HIGHS", "solve_highs")
        self.assertEqual(res["solvers"], {"LP": "HIGHS", "MIP": "HIGHS", "RMIP": "HIGHS"})
        # nothing else is new in the record of a run
        self.assertEqual(set(res) - {"solvers"}, {"command", "returncode", "wall_s", "slot_wait_s", "pool_threads",
                                                  "pool_phases", "peak_ram_gb", "stdout_tail", "stderr_tail"})

    def test_it_reaches_the_manifest(self):
        run = {**self.run_one("CPLEX", "solve_cplex"), "solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(finish(Path(d), {"runs": {"solve_cplex": run}, "dumps": {"final": {}}}, "m", "v"), "OK")
            written = json.loads((Path(d) / "manifest.json").read_text())["runs"]["solve_cplex"]
        self.assertEqual(written["solvers"], {"LP": "CPLEX", "MIP": "CPLEX", "RMIP": "CPLEX"})

    def test_a_solver_without_mip_gets_no_mip(self):
        self.assertEqual(solver_args("IPOPT"), ["LP=IPOPT", "RMIP=IPOPT"])
        self.assertEqual(solvers_asked(["gams", *solver_args("IPOPT")]), {"LP": "IPOPT", "RMIP": "IPOPT"})

    def test_the_last_one_named_is_recorded(self):
        # a suite entry's gams_args come after the harness's own; a --name=value is a control variable
        self.assertEqual(solvers_asked([*solver_args("CPLEX"), "mip=XPRESS", "--LP=NO", "o=x.lst"]),
                         {"LP": "CPLEX", "MIP": "XPRESS", "RMIP": "CPLEX"})


if __name__ == "__main__":
    unittest.main()
