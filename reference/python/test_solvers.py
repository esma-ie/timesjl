"""The solver of each model type on GAMS's command line (harness 0.3.13): LP=, MIP= and RMIP= in every run,
the rest of the command line as harness 0.3.12 wrote it. In the manifest: what was asked (solvers_asked) and
what GAMS ran (solvers_ran, from the listing), and CHECK where they differ.

No GAMS needed: a stand-in takes its place, and its listings and logs are made up.
"""

import contextlib
import io
import json
import os
import re
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import make_reference  # noqa: E402
from make_reference import command_line_solvers, finish, run_gams, solver_args, solver_problems  # noqa: E402
from runfile import patch_run  # noqa: E402


class Gams:
    """subprocess.Popen in run_gams: ends at once with return code 0, with the listing and the log of one SOLVE
    per entry of ``types``. Its solver is chosen as GAMS does it: an OPTION of the run file, or of the
    harness's hook (``OPTION MIP = %gams.lp%``, equ_ext.tjlref), before the last parameter of the command line."""

    types = ["LP"]
    silent = False          # OPTION SOLPRINT=SILENT: no SOLVE SUMMARY

    def __init__(self, cmd, cwd, **kw):
        self.pid, self.returncode = os.getpid(), 0
        named = dict(a.upper().split("=", 1) for a in cmd if re.match(r"(?i)(LP|MIP|RMIP)=", a))
        code = re.sub(r"(?m)^\*.*$", "", (Path(cwd) / cmd[1]).read_text())
        option = {t.upper(): s.upper() for t, s in re.findall(r"(?i)\b(LP|MIP)\s*=\s*(\w+)", code)}
        if "MIP" in self.types:
            option["MIP"] = named["LP"]
        ran = [(t, {**named, **option}[t]) for t in self.types]
        tag = next(a for a in cmd if a.startswith("o="))[2:-4]
        (Path(cwd) / f"{tag}.lst").write_text("".join(
            "               S O L V E      S U M M A R Y\n\n     MODEL   TIMES               OBJECTIVE  OBJZ\n"
            f"     TYPE    {t:<8}            DIRECTION  MINIMIZE\n     SOLVER  {s:<8}            FROM LINE  7\n\n"
            for t, s in ran if not self.silent))
        (Path(cwd) / f"{tag}.log").write_text("".join(
            f"--- Executing {s} (Solvelink=2): elapsed 0:00:00.003\n--- Executing after solve: elapsed\n" for _, s in ran))

    def poll(self):
        self.looks = getattr(self, "looks", 0) + 1
        return None if self.looks == 1 else 0

    def wait(self, timeout):
        return 0


def command_0312(solver, tag, extra, threads, final_gdx):
    """The command line of harness 0.3.12, written out."""
    return ["gams", "t.run", "idir1=a", "idir2=b", "filecase=4", f"LP={solver}", f"o=tjl_{tag}.lst", "lo=2",
            f"logFile=tjl_{tag}.log", "profile=1", f"profileFile=tjl_{tag}_profile.txt", "stepSum=1",
            *(["gdx=tjl_final"] if final_gdx else []), f"threads={threads}", *extra]


class SolverTests(unittest.TestCase):

    def run_one(self, solver, tag, extra=(), final_gdx=True, text="* nothing\n", **gams):
        with tempfile.TemporaryDirectory() as d:
            work = Path(d) / "M" / "as_run" / tag
            work.mkdir(parents=True)
            (work / "t.run").write_text(text)
            with mock.patch.object(make_reference.subprocess, "Popen", type("Stand", (Gams,), gams)), \
                    mock.patch.object(make_reference.PoolRun, "_fits", lambda self, runs: ""):
                return run_gams("gams", work, "t.run", ["a", "b"], solver, list(extra), tag, final_gdx,
                                limits={"threads": 6, "pool": 48, "slot_dir": Path(d) / "slots", "ram_needs": {tag: 0.5}})

    def test_only_mip_and_rmip_are_new_on_the_command_line(self):
        for solver, tag, extra, gdx in (("CPLEX", "solve_cplex", ["--GAMS_CGI=WWW"], True),
                                        ("HIGHS", "solve_highs", ["--TJL_NODUMP=1"], True),
                                        ("CPLEX", "presolve", ["--TJL_CHECKPOINTS=1"], True),
                                        ("CONVERT", "convert", ["--ERR_ABORT=NO"], False)):
            cmd = self.run_one(solver, tag, extra, gdx)["command"]
            added = [f"MIP={solver}", f"RMIP={solver}"]
            self.assertEqual([a for a in cmd if a in added], added)
            self.assertEqual([a for a in cmd if a not in added], command_0312(solver, tag, extra, 6, gdx))

    def finish(self, runs):
        """(status, what finish printed, the runs of the manifest it wrote); every run ended 1/1."""
        ended = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}
        with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()) as text:
            status = finish(Path(d), {"runs": {t: {**ended, **r} for t, r in runs.items()}, "dumps": {"final": {}}}, "m", "v")
            return status, text.getvalue(), json.loads((Path(d) / "manifest.json").read_text())["runs"]

    def test_the_run_records_what_was_asked_and_what_ran(self):
        res = self.run_one("HIGHS", "solve_highs", types=["LP", "LP"])
        self.assertEqual(res["solvers_asked"], {"run": "HIGHS", "command_line": {"LP": "HIGHS", "MIP": "HIGHS", "RMIP": "HIGHS"}})
        self.assertEqual(res["solvers_ran"], {"solve_summaries": 2, "solver_calls": 2, "solves": [
            {"step": 1, "type": "LP", "solver": "HIGHS"}, {"step": 2, "type": "LP", "solver": "HIGHS"}]})
        # nothing else is new in the record of a run
        self.assertEqual(set(res) - {"solvers_asked", "solvers_ran"}, {"command", "returncode", "wall_s", "slot_wait_s", "pool_threads",
                                                  "pool_phases", "peak_ram_gb", "stdout_tail", "stderr_tail"})

    def test_the_peak_ram_is_null_when_it_was_not_measured(self):
        self.assertGreater(self.run_one("CPLEX", "solve_cplex")["peak_ram_gb"], 0)       # the stand-in's pid is ours
        with mock.patch("runlimits.tree_memory", lambda _: (None, None)):
            res = self.run_one("CPLEX", "solve_cplex")
        self.assertIn("peak_ram_gb", res)
        self.assertIsNone(res["peak_ram_gb"])

    def test_it_reaches_the_manifest(self):
        runs = {"solve_cplex": self.run_one("CPLEX", "solve_cplex"), "presolve": self.run_one("CPLEX", "presolve", types=[]),
                "convert": self.run_one("CONVERT", "convert")}
        status, _, written = self.finish(runs)
        self.assertEqual(status, "OK")
        for tag, ran in (("solve_cplex", ["CPLEX"]), ("presolve", []), ("convert", ["CONVERT"])):
            self.assertEqual([s["solver"] for s in written[tag]["solvers_ran"]["solves"]], ran)
            self.assertEqual(written[tag]["solvers_asked"], runs[tag]["solvers_asked"])

    def test_an_lp_option_that_patch_run_leaves_is_check(self):
        # GAMS takes LP=cplex of such a line before the command line's LP=HIGHS
        run = "{}\n$BATINCLUDE initsys.mod\n$BATINCLUDE initmty.mod\n$BATINCLUDE maindrv.mod mod\n"
        for line, left in (("option reslim=100, LP=cplex;", True), ("option LP=cplex;", False)):
            text, report = patch_run(run.format(line))
            self.assertEqual((line in text.splitlines(), report.removed_lp_options), (left, [] if left else [line]))
            for solver, want in (("HIGHS", "CHECK" if left else "OK"), ("CPLEX", "OK")):
                tag = f"solve_{solver.lower()}"
                status, out, written = self.finish({tag: self.run_one(solver, tag, text=text)})
                self.assertEqual(status, want)
                self.assertEqual("(not the solver asked for: solve_highs solve 1 (LP): CPLEX ran, HIGHS was asked for)" in out,
                                 want == "CHECK")
                self.assertEqual(written[tag]["solvers_ran"]["solves"][0]["solver"], "CPLEX" if left else solver)
        # in the CONVERT run such a line means no matrix
        status, out, _ = self.finish({"convert": self.run_one("CONVERT", "convert", text="option reslim=100, LP=cplex;\n")})
        self.assertEqual(status, "CHECK")
        self.assertIn("convert solve 1 (LP): CPLEX ran, CONVERT was asked for", out)

    def test_a_repeated_parameter_in_gams_args(self):
        # the suite entry's MIP=HIGHS: the hook gives the MIP to the run's own solver all the same
        res = self.run_one("CPLEX", "solve_cplex", ["MIP=HIGHS"], types=["MIP"])
        self.assertEqual(res["solvers_asked"], {"run": "CPLEX", "command_line": {"LP": "CPLEX", "MIP": "HIGHS", "RMIP": "CPLEX"}})
        self.assertEqual(res["solvers_ran"]["solves"], [{"step": 1, "type": "MIP", "solver": "CPLEX"}])
        status, out, _ = self.finish({"solve_cplex": res})
        self.assertEqual(status, "CHECK")
        self.assertIn("not the solver asked for: solve_cplex solve 1 (MIP): CPLEX ran, CPLEX and HIGHS were asked for", out)
        # an LP= there does choose the solver, and the run is then not the one it is named after
        res = self.run_one("CPLEX", "solve_cplex", ["lp=highs"])
        self.assertEqual(solver_problems({"solve_cplex": res}),
                         ["solve_cplex solve 1 (LP): HIGHS ran, CPLEX and HIGHS were asked for"])
        # a parameter of a type that is not solved changes nothing
        self.assertEqual(self.finish({"solve_cplex": self.run_one("CPLEX", "solve_cplex", ["MIP=HIGHS"])})[0], "OK")

    def test_every_solve_is_checked(self):
        res = self.run_one("CPLEX", "solve_cplex", types=["LP"] * 3)
        self.assertEqual(solver_problems({"solve_cplex": res}), [])
        res["solvers_ran"]["solves"][1]["solver"] = "HIGHS"
        self.assertEqual(solver_problems({"solve_cplex": res}), ["solve_cplex solve 2 (LP): HIGHS ran, CPLEX was asked for"])

    def test_a_solver_that_was_not_read_is_check(self):
        for types, silent, why in ((["LP"], True, "0 solves in the listing, 1 solver calls in the log"),
                                   ([], False, "no solve in the listing")):
            for solver, tag in (("CPLEX", "solve_cplex"), ("CONVERT", "convert")):
                status, out, _ = self.finish({tag: self.run_one(solver, tag, types=types, silent=silent)})
                self.assertEqual(status, "CHECK")
                self.assertIn(f"not the solver asked for: {tag}: {why}", out)
        # the pre-solve run makes no solve
        self.assertEqual(self.finish({"presolve": self.run_one("CPLEX", "presolve", types=[])})[0], "OK")

    def test_a_run_of_an_older_harness_is_not_judged_on_it(self):
        # what an --only pass keeps: a solve run without the record, beside a new run with it
        new = {"convert": self.run_one("CONVERT", "convert")}
        self.assertEqual(self.finish({"solve_cplex": {}, "solve_highs": {}, **new})[0], "OK")
        # the mixed-integer record of harness 0.3.12 is still checked
        mip = {"rule": "zero", "optcr_required": 0.0, "solve_summaries": 1, "solver_calls": 1, "solver_asked": "HIGHS",
               "solves": [{"step": 1, "type": "MIP", "solver": "CPLEX", "optcr": 0.0, "optca": 0.0}]}
        self.assertEqual(solver_problems({"solve_highs": {"mixed_integer": mip}}),
                         ["solve_highs solve 1 (MIP): CPLEX ran, HIGHS was asked for"])

    def test_a_solver_without_mip_gets_no_mip(self):
        self.assertEqual(solver_args("IPOPT"), ["LP=IPOPT", "RMIP=IPOPT"])
        self.assertEqual(command_line_solvers(["gams", *solver_args("IPOPT")]), {"LP": "IPOPT", "RMIP": "IPOPT"})
        self.assertEqual(solver_args("conopt4"), ["LP=conopt4", "RMIP=conopt4"])
        self.assertEqual(solver_args("DECISM"), ["LP=DECISM"])                # no RMIP either

    def test_the_last_one_named_is_what_was_asked(self):
        # a suite entry's gams_args come after the harness's own; a --name=value is a control variable
        self.assertEqual(command_line_solvers([*solver_args("CPLEX"), "mip=XPRESS", "--LP=NO", "o=x.lst"]),
                         {"LP": "CPLEX", "MIP": "XPRESS", "RMIP": "CPLEX"})


if __name__ == "__main__":
    unittest.main()
