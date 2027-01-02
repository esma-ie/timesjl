"""The runs outside the queue that a timing run waits for (tq.py, ``disturbs``): a GAMS/HiGHS reference
solve started by hand is one of them, although the run pool charges it 2 threads (tq-q11, 1 Jan 2027).

The ledger and the queue are folders of the test's own; no GAMS is run and no job is started.
"""

import os
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sched  # noqa: E402
import tq  # noqa: E402
from runlimits import GamsWatch, PoolRun, solve_hold  # noqa: E402
from sched import Cfg, Queue, new_job  # noqa: E402


class OthersTests(unittest.TestCase):

    def test_a_gams_solve_counts_whatever_its_charge(self):
        cfg = Cfg(pool=48, keep_free=2)
        timing = new_job("t", ["x"], exclusive=True, submitted=1000.0)
        for solver, hold in (("HIGHS", 2), ("CPLEX", 12)):
            with tempfile.TemporaryDirectory() as d:
                d = Path(d)
                daemon = tq.Daemon(Queue(d / "q"), cfg, slot_dir=d / "slots", measure=False, say=lambda *_: None)
                daemon.tick()                                   # reads the queue's history
                log = d / "run.log"
                # as make_reference.py runs GAMS (run_gams): 1 thread, the charge of the solve earmarked
                with PoolRun("m", 1, 0.1, pool=48, keep_free=2, slot_dir=d / "slots", measure=False,
                             earmark=solve_hold(solver, 12)) as run:
                    watch = GamsWatch(run, log, os.getpid(), single_solve=True)
                    log.write_text("--- Generating LP model TIMES\n")
                    watch.poll()
                    self.assertEqual(daemon.machine([], 0.0, None).others, 0, solver)      # GAMS generates, as before
                    with log.open("a") as f:
                        f.write(f"--- Executing {solver} (Solvelink=2): elapsed\n")
                    watch.poll()
                    m = daemon.machine([], 0.0, None)
                    self.assertEqual((m.used, m.others), (hold, 1), solver)
                    self.assertIn("1 runs outside the queue", sched.fits(timing, m, {}, cfg, 1001.0))
                self.assertEqual(daemon.machine([], 0.0, None).others, 0, solver)

    def test_other_entries_as_before(self):
        self.assertEqual([tq.disturbs(e) for e in ({"threads": 6}, {"threads": 12, "phase": "slot of the earlier rule"},
                                                   {"threads": 2, "phase": "start"}, {"threads": 2, "phase": "crossover"},
                                                   {"threads": 1, "phase": "reporting"}, {})],
                         [True, True, False, False, False, False])


if __name__ == "__main__":
    unittest.main()
