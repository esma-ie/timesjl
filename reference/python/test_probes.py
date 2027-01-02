"""run_probes.py with a stand-in for GAMS: what a result file holds, and what it must not hold."""

import contextlib
import io
import re
import stat
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "probes"))

import run_probes  # noqa: E402

# writes the listing and the result a GAMS run would, and prints to both streams as GAMS does with a log
FAKE = f"""#!{sys.executable}
import sys
from pathlib import Path
print("Licensee: Somebody"); print("Licensee: Somebody", file=sys.stderr)
solver = next((a[4:] for a in sys.argv if a.startswith("MIP=")), "DEFAULT1")
Path("probe.lst").write_text("GAMS 54.6.1  abc Dec 1, 2026  LEX-LEG x86 64bit/Linux\\nLicensee: Somebody\\n"
    "               S O L V E      S U M M A R Y\\n\\n     MODEL   m    OBJECTIVE  z\\n     TYPE    MIP    DIRECTION  MINIMIZE\\n"
    "     SOLVER  " + solver + "    FROM LINE  7\\n RESOURCE USAGE, LIMIT 0.123 50000.0\\n")
assert "lo=0" in sys.argv and "o=probe.lst" in sys.argv and "threads=1" in sys.argv
if solver == "HIGHS":
    sys.exit(3)
if solver == "CONVERT":
    assert "DumpGDX tjl_matrix.gdx" in Path("convert.opt").read_text()
    Path("tjl_matrix.gdx").write_text("")
else:
    Path("result.txt").write_text("objective 9.000000   \\n")
"""


class ProbeTests(unittest.TestCase):

    def run_all(self, *probes):
        with tempfile.TemporaryDirectory() as d:
            exe = Path(d) / "gams"
            exe.write_text(FAKE)
            exe.chmod(exe.stat().st_mode | stat.S_IXUSR)
            symbols = [("jb", "Set", "binary variables", ["j"], [["b3"]]), ("js1", "Set", "sos1 variables", [], []),
                       ("A", "Parameter", "jacobian", ["i", "j", "value"], [["e1", "b3", "2.0"]])]
            shown = io.StringIO()
            with mock.patch.object(run_probes, "gdx_symbols", lambda path, sysdir: symbols), contextlib.redirect_stdout(shown):
                self.assertEqual(run_probes.main(["--out", f"{d}/out", "--gams", str(exe),
                                                  *(x for p in probes for x in ("--probe", p))]), 0)
            files = {f.name: f.read_text() for f in (Path(d) / "out").iterdir()}
            for text in (*files.values(), shown.getvalue()):
                self.assertNotRegex(text, r"(?i)licen|somebody|0\.123|" + re.escape(d) + "|" + re.escape(tempfile.gettempdir()))
            return files

    @unittest.skipIf(sys.platform == "win32", "the stand-in is a script with a #! line")
    def test_result_files(self):
        files = self.run_all()
        self.assertEqual(set(files), {f"probe_{p}.txt" for p in run_probes.PROBES})
        text = files["probe_default_mip_solver.txt"]
        self.assertIn("GAMS 54.6.1", text.splitlines()[0])
        self.assertIn("== default_mip.gms (no solver named)\nGAMS return code 0; solver that ran: DEFAULT1 (MIP)\nobjective 9.000000\n", text)
        self.assertIn("== default_mip.gms LP=HIGHS\nGAMS return code 0; solver that ran: DEFAULT1 (MIP)", text)
        # a run that stops leaves its line, and the next cases still run
        self.assertIn("== mip_marginals.gms LP=HIGHS MIP=HIGHS RMIP=HIGHS\nGAMS return code 3; solver that ran: HIGHS (MIP)\n"
                      "no result: the run stopped before the probe wrote one", files["probe_mip_marginals.txt"])
        # who asks for the marginals of a MIP: nobody, TIMES's own settings, GAMS's option, CPLEX's option
        cases = [ln.split(" ", 2)[2] for ln in files["probe_mip_marginals.txt"].splitlines() if ln.startswith("== ")]
        cplex, highs = "LP=CPLEX MIP=CPLEX RMIP=CPLEX", "LP=HIGHS MIP=HIGHS RMIP=HIGHS"
        self.assertEqual(cases, [f"{s}{more}" for s in (cplex, highs) for more in
                                 ("", " --TIMES=YES", " --TIMES=YES requestMarginals=1")] + [f"{cplex} --TIMES=YES --FINAL=YES"])
        types = files["probe_convert_types.txt"]
        self.assertIn("  jb (Set, 'binary variables'): 1 records, columns j\n    b3\n  js1 (Set, 'sos1 variables'): no records\n", types)
        self.assertIn("tjl_dictmap.gdx: not written", types)
        self.assertNotIn("jacobian", types)

    def test_every_case_has_its_file(self):
        for cases in run_probes.PROBES.values():
            for f, _ in cases:
                self.assertTrue((run_probes.HERE / f).is_file(), f)


if __name__ == "__main__":
    unittest.main()
