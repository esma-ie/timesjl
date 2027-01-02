"""Tests for runlimits.py: the threads rewrite, the machine-wide run pool and the GAMS phase watch."""

import json
import os
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import runlimits  # noqa: E402
from runlimits import (AFTER_BARRIER_THREADS, DEFAULT_RAM_GB, FIRST_SAMPLES_FOR_S, FIRST_SAMPLES_S,  # noqa: E402
                       HIGHS_SOLVE_THREADS, MIN_RAM_GB, GamsWatch, PeakRam, PoolRun, _Lock, first_ram_gb, ledger,
                       limit_threads, model_threads, pid_alive, ram_known, ram_need, runfile_solves_once, solve_hold, tree_memory)

NL = chr(10)

PSI_CPLEX = "preind 1\r\naggind 50\r\nlpmethod 4 \r\nthreads -1\r\npredual -1\r\n*  threads 2\r\nsolutiontype 2"


class LimitThreadsTests(unittest.TestCase):
    def test_rewrites_threads_line_keeps_comments_and_line_ends(self):
        text, changes = limit_threads(PSI_CPLEX, 12)
        self.assertIn("\r\nthreads 12\r\n", text)
        self.assertIn("*  threads 2", text)       # comment untouched
        self.assertTrue(text.endswith("solutiontype 2"))
        self.assertEqual(changes, ["threads -1 -> threads 12"])

    def test_equals_form_and_case(self):
        text, changes = limit_threads("Threads = 48\nsolver ipm\n", 12)
        self.assertEqual(text, "threads 12\nsolver ipm\n")
        self.assertEqual(len(changes), 1)

    def test_no_threads_line(self):
        text, changes = limit_threads("lpmethod 4\n", 12)
        self.assertEqual((text, changes), ("lpmethod 4\n", []))

    def test_already_at_limit(self):
        self.assertEqual(limit_threads("threads 12\n", 12), ("threads 12\n", []))


def dead_pid() -> int:
    p = subprocess.run([sys.executable, "-c", "import os; print(os.getpid())"], capture_output=True, text=True)
    pid = int(p.stdout.strip())
    assert not pid_alive(pid)
    return pid


def pool(label, threads, folder, **kw):
    kw.setdefault("pool", 48)
    kw.setdefault("keep_free", 2)
    kw.setdefault("measure", False)
    return PoolRun(label, threads, 1.0, slot_dir=folder, **kw)


class PoolTests(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())

    def held(self):
        return sum(r["threads"] for r in ledger(self.dir))

    def test_reserve_and_release(self):
        with pool("a", 12, self.dir) as r:
            info = json.loads(r.path.read_text())
            self.assertEqual((info["label"], info["threads"], info["phase"]), ("a", 12, "start"))
            self.assertEqual(self.held(), 12)
        self.assertEqual(list(self.dir.glob("run-*.json")), [])

    def test_no_run_count_limit_only_threads(self):
        # 46 threads (48 less 2 kept free): seven runs of 6, then 4 left: a run of 6 waits, nothing else counts
        runs = [pool(str(k), 6, self.dir).__enter__() for k in range(7)]
        self.assertEqual(self.held(), 42)
        with self.assertRaises(TimeoutError):
            with pool("x", 6, self.dir, poll_s=0.05, timeout_s=0.2):
                pass
        with pool("y", 4, self.dir) as y:   # 4 fits
            self.assertIsNotNone(y.path)
        for r in runs:
            r.__exit__()

    def test_lowering_frees_threads_for_a_waiting_run(self):
        a = pool("a", 12, self.dir).__enter__()
        b = pool("b", 12, self.dir).__enter__()
        c = pool("c", 12, self.dir).__enter__()       # 36 held, 10 free: a fourth 12 waits
        threading.Timer(0.3, lambda: a.set(1, "reporting")).start()
        t0 = time.monotonic()
        with pool("d", 12, self.dir, poll_s=0.05, timeout_s=5) as d:
            self.assertGreaterEqual(time.monotonic() - t0, 0.25)
            self.assertGreater(d.waited_s, 0.2)
            self.assertEqual(self.held(), 1 + 12 + 12 + 12)
        for r in (a, b, c):
            r.__exit__()

    def test_earmarked_threads_count_as_taken(self):
        def run(label, threads, earmark=0, **kw):
            return PoolRun(label, threads, 1.0, pool=48, keep_free=2, slot_dir=self.dir, measure=False, earmark=earmark, **kw)
        gen = [run(str(k), 1, 12).__enter__() for k in range(3)]       # three GAMS runs generating: 3 held, 33 more earmarked
        self.assertEqual(self.held(), 3)
        with self.assertRaises(TimeoutError):                          # a fourth would pass 46 once they all solve
            with run("x", 1, 12, poll_s=0.05, timeout_s=0.2):
                pass
        with self.assertRaises(TimeoutError):
            with run("y", 12, poll_s=0.05, timeout_s=0.2):
                pass
        ones = [run(f"one{k}", 1).__enter__() for k in range(10)]     # 36 + 10 = 46: full
        with self.assertRaises(TimeoutError):                          # a run of 1 thread does not start on earmarked threads
            with run("one more", 1, poll_s=0.05, timeout_s=0.2):
                pass
        gen[0].raise_to("solve")                                       # its solve starts on threads kept for it
        self.assertEqual(self.held(), 12 + 2 + 10)
        gen[0].set(1, "reporting")                                     # its solve is over: 11 threads are free again
        with run("z", 6, poll_s=0.05, timeout_s=2):
            self.assertEqual(self.held(), 1 + 2 + 10 + 6)
        for r in gen + ones:
            r.__exit__()

    def test_set_never_raises_the_hold(self):
        with pool("a", 6, self.dir) as a:
            a.set(4, "crossover")
            a.set(12, "barrier again")
            self.assertEqual(json.loads(a.path.read_text())["threads"], 4)

    def test_clears_entries_of_finished_processes_and_counts_old_slots(self):
        dead = dead_pid()
        (self.dir / f"run-{dead}-00000000.json").write_text(json.dumps({"pid": dead, "threads": 12}))
        (self.dir / "slot0.lock").write_text(json.dumps({"pid": os.getpid(), "label": "earlier rule"}))
        runs = ledger(self.dir)
        self.assertEqual([r["threads"] for r in runs], [12])          # the old slot, as 12 threads
        self.assertFalse((self.dir / f"run-{dead}-00000000.json").exists())

    def test_stale_lock_of_a_finished_process(self):
        (self.dir / "pool.lock").write_text(str(dead_pid()))
        with pool("a", 6, self.dir, timeout_s=2) as a:
            self.assertIsNotNone(a.path)

    def test_lock_is_removed_although_a_reader_has_it_open(self):
        # Windows: a file open in another program cannot be removed; left behind, the lock of a process
        # that lives on would stop every other run. (Elsewhere the file is removed at once.)
        with pool("a", 6, self.dir) as a:
            reader = []
            threading.Timer(0.3, lambda: reader.pop().close()).start()
            with _Lock(self.dir) as lock:
                reader.append(open(lock.path))
            self.assertFalse(lock.path.exists())
            a.set(1, "reporting")                       # the lock is free again
            self.assertEqual(self.held(), 1)

    def test_optional_run_count_limit(self):
        with pool("a", 1, self.dir, max_parallel=1):
            with self.assertRaises(TimeoutError):
                with pool("b", 1, self.dir, max_parallel=1, poll_s=0.05, timeout_s=0.2):
                    pass

    def test_disabled(self):
        with pool("a", 12, self.dir, pool=0) as a:
            self.assertIsNone(a.path)

    def test_waits_for_ram(self):
        # a run that needs more RAM than the machine has never starts (measured RAM, as on the workstation)
        with self.assertRaises(TimeoutError) as e:
            with PoolRun("big", 1, 1e9, slot_dir=self.dir, pool=48, poll_s=0.05, timeout_s=0.2):
                pass
        self.assertIn("RAM", str(e.exception))

    def test_measured_checks_run(self):
        # with measure=True the run starts on an idle-enough machine; the message names what is short otherwise
        r = PoolRun("m", 1, 0.0, slot_dir=self.dir, pool=48)
        why = r._fits([])
        self.assertTrue(why == "" or "busy" in why or "RAM" in why)


class ClassAndStepTests(unittest.TestCase):
    def test_model_threads(self):
        self.assertEqual(model_threads({}), 12)
        self.assertEqual(model_threads({"threads": 6}), 6)
        with self.assertRaises(ValueError):
            model_threads({"name": "m", "threads": 8})

    def test_runfile_solves_once(self):
        self.assertTrue(runfile_solves_once("$SET REDUCE YES" + NL))
        self.assertTrue(runfile_solves_once("$ SET TIMESTEP 0" + NL))
        self.assertFalse(runfile_solves_once("$ SET TIMESTEP 1" + NL))
        self.assertFalse(runfile_solves_once("$SET FIXBOH 2030" + NL))


class GamsWatchTests(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.log = self.dir / "run.log"

    def test_phases_of_a_cplex_barrier_run(self):
        with pool("a", 12, self.dir) as run:
            w = GamsWatch(run, self.log, os.getpid(), single_solve=True)
            self.log.write_text(NL.join(["--- Generating LP model TIMES", "  3   1.3e+09", ""]))
            w.poll()
            self.assertEqual(run.threads, 12)
            with self.log.open("a") as f:
                f.write(NL.join(["Barrier time = 1 sec. (1000 ticks)", "Dual crossover.", ""]))
            w.poll()
            self.assertEqual((run.threads, run.phase), (AFTER_BARRIER_THREADS, "crossover"))
            with self.log.open("a") as f:
                f.write("--- Reading solution for model TIMES" + NL)
            w.poll()
            self.assertEqual((run.threads, run.phase), (1, "reporting"))
            self.assertGreater(w.peak_ram_gb, 0.0)
            self.assertEqual([p[1] for p in w.phases], ["crossover", "reporting"])

    def test_a_run_with_an_earmark_takes_its_class_when_the_solver_starts(self):
        run = PoolRun("a", 1, 1.0, pool=48, keep_free=2, slot_dir=self.dir, measure=False, earmark=12).__enter__()
        try:
            self.assertEqual(json.loads(run.path.read_text())["earmark"], 12)
            w = GamsWatch(run, self.log, os.getpid(), single_solve=True)
            self.log.write_text(NL.join(["--- Starting compilation", "--- Generating LP model TIMES", ""]))
            w.poll()
            self.assertEqual((run.threads, run.phase), (1, "start"))           # GAMS generates: one thread's work
            with self.log.open("a") as f:
                f.write("--- Executing CPLEX (Solvelink=2): elapsed 0:00:01.000" + NL)
            w.poll()
            self.assertEqual((run.threads, run.phase), (12, "solve"))
            self.assertNotIn("earmark", json.loads(run.path.read_text()))
            with self.log.open("a") as f:
                f.write(NL.join(["Barrier time = 1 sec.", "--- Reading solution for model TIMES",
                                 "--- Executing after solve: elapsed 0:01:00", ""]))
            w.poll()
            self.assertEqual((run.threads, run.phase), (1, "reporting"))       # "Executing after solve" starts no solver
            self.assertEqual([p[1:] for p in w.phases], [("solve", 12), ("crossover", AFTER_BARRIER_THREADS), ("reporting", 1)])
        finally:
            run.__exit__()

    def test_a_stepped_run_with_an_earmark_keeps_its_class_from_its_first_solve(self):
        run = PoolRun("a", 1, 1.0, pool=48, keep_free=2, slot_dir=self.dir, measure=False, earmark=6).__enter__()
        try:
            w = GamsWatch(run, self.log, os.getpid(), single_solve=False)
            self.log.write_text(NL.join(["--- Executing CPLEX (Solvelink=2)", "Barrier time = 1 sec.",
                                         "--- Reading solution for model TIMES", "--- Executing CPLEX (Solvelink=2)", ""]))
            w.poll()
            self.assertEqual(run.threads, 6)
        finally:
            run.__exit__()

    def test_stepped_run_keeps_its_class(self):
        with pool("a", 12, self.dir) as run:
            w = GamsWatch(run, self.log, os.getpid(), single_solve=False)
            self.log.write_text(NL.join(["Barrier time = 1 sec.", "--- Reading solution for model TIMES", ""]))
            w.poll()
            self.assertEqual(run.threads, 12)

    def test_a_highs_solve_is_charged_two_threads(self):
        # tq-q11 (James, 31 Dec 2026); CPLEX keeps its class, and a class below 2 is not raised
        self.assertEqual([solve_hold("HIGHS", 12), solve_hold("highs", 6), solve_hold("HIGHS", 1)],
                         [HIGHS_SOLVE_THREADS, 2, 1])
        self.assertEqual([solve_hold("CPLEX", 12), solve_hold("CPLEX", 6)], [12, 6])

    def test_run_gams_charges_highs_two_and_tells_gams_its_class(self):
        # run_gams with a stand-in for GAMS that writes the solver's start to the log and waits
        import make_reference
        seen = {}
        for solver in ("HIGHS", "CPLEX"):
            work = self.dir / "M" / "reduce_off" / f"solve_{solver.lower()}"
            work.mkdir(parents=True)
            (work / "t.run").write_text("* nothing" + NL)
            ledger_dir = self.dir / f"ledger_{solver}"
            entries = []

            class Watch(GamsWatch):
                def poll(self):
                    entries.append(json.loads(self.run.path.read_text()))
                    super().poll()
                    entries.append(json.loads(self.run.path.read_text()))

            class Proc:
                def __init__(self, cmd, cwd, **kw):
                    self.cmd, self.pid, self.returncode, self.n = cmd, os.getpid(), 0, 0
                    (Path(cwd) / f"tjl_solve_{solver.lower()}.log").write_text(f"--- Executing {solver} (Solvelink=2): elapsed{NL}")

                def poll(self):
                    self.n += 1
                    return None if self.n == 1 else 0

                def wait(self, timeout):
                    return 0

            limits = {"threads": 12, "pool": 48, "slot_dir": ledger_dir, "first_ram_gb": 4.0}
            if solver == "HIGHS":
                limits["ram_needs"] = {"solve_highs": 0.7, "convert": 99.0}
            with mock.patch.object(make_reference, "GamsWatch", Watch), \
                    mock.patch.object(make_reference.subprocess, "Popen", Proc), \
                    mock.patch.object(make_reference.PoolRun, "_fits", lambda self, runs: ""):
                res = make_reference.run_gams("gams", work, "t.run", [], solver, [], f"solve_{solver.lower()}",
                                              False, limits=limits)
            self.assertIn("threads=12", res["command"])
            self.assertEqual((entries[0]["threads"], entries[0]["earmark"]), (1, res["pool_threads"]))
            # the RAM: what the run needs by its last peak, else the model's
            seen[solver] = (res["pool_threads"], entries[1]["threads"], entries[0]["ram_gb"])
        self.assertEqual(seen, {"HIGHS": (2, 2, 0.7), "CPLEX": (12, 12, 4.0)})

    def test_unrecognised_solver_log_keeps_its_class(self):
        with pool("a", 6, self.dir) as run:
            w = GamsWatch(run, self.log, os.getpid(), single_solve=True)
            self.log.write_text(NL.join(["Running IPX", "--- Reading solution for model TIMES", ""]))
            w.poll()
            self.assertEqual(run.threads, 6)


def fake_proc(root: Path, tree: dict) -> Path:
    """A made-up /proc: ``{pid: (resident kB, peak kB, [children])}``; None for the sizes: ended, not waited for."""
    for pid, (rss, hwm, children) in tree.items():
        (root / str(pid) / "task" / str(pid)).mkdir(parents=True, exist_ok=True)
        (root / str(pid) / "status").write_text(
            f"Name:\tgams{NL}" + ("" if rss is None else f"VmHWM:\t{hwm} kB{NL}VmRSS:\t{rss} kB{NL}"))
        (root / str(pid) / "task" / str(pid) / "children").write_text(" ".join(map(str, children)) + " ")
    return root


@unittest.skipIf(sys.platform == "win32", "reads /proc")
class PeakRamTests(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.dir = Path(t.name)

    def memory(self, tree, pid=1):
        for f in sorted(self.dir.rglob("*"), reverse=True):
            f.rmdir() if f.is_dir() else f.unlink()
        with mock.patch.object(runlimits, "PROC", fake_proc(self.dir, tree)):
            return tuple(None if x is None else round(x * 1e9 / 1024) for x in tree_memory(pid))

    def test_the_whole_tree_together_and_the_largest_peak_of_one(self):
        # gams, its shell, the solver below it, and a process that is not theirs
        tree = {1: (1000, 4000, [2]), 2: (200, 300, [3]), 3: (5000, 9000, []), 7: (80000, 90000, [])}
        self.assertEqual(self.memory(tree), (6200, 9000))

    def test_a_process_that_ends_meanwhile_does_not_lose_the_rest(self):
        self.assertEqual(self.memory({1: (1000, 4000, [8, 2, 9]), 2: (200, 300, []), 9: (None, None, [])}), (1200, 4000))

    def test_a_thread_that_ends_meanwhile_does_not_lose_the_others(self):
        for t in ("10", "12"):                      # unreadable, on either side of the thread with the child
            (self.dir / "1" / "task" / t / "children").mkdir(parents=True)
        with mock.patch.object(runlimits, "PROC", fake_proc(self.dir, {1: (1000, 1000, []), 2: (200, 300, [])})):
            (self.dir / "1" / "task" / "11").mkdir()
            (self.dir / "1" / "task" / "11" / "children").write_text("2 ")
            with mock.patch.object(Path, "glob", lambda p, _: [p / t / "children" for t in ("10", "11", "12")]):
                self.assertEqual(round(tree_memory(1)[0] * 1e9 / 1024), 1200)

    def test_nothing_read_is_not_measured(self):
        self.assertEqual(self.memory({}), (None, None))
        self.assertEqual(self.memory({1: (None, None, [])}), (None, None))

    def test_the_peak_over_the_samples(self):
        ram = PeakRam(1)
        self.assertIsNone(ram.gb)
        for now, top, want in ((None, None, None), (0.0004, 0.0004, None), (0.0271, 0.03, 0.03), (0.0412, 0.03, 0.041),
                               (0.01, 0.01, 0.041), (None, None, 0.041)):
            with mock.patch.object(runlimits, "tree_memory", lambda _: (now, top)):
                ram.sample()
            self.assertEqual(ram.gb, want)

    def test_samples_are_close_at_first(self):
        ram = PeakRam(1, poll_s=2.0)
        self.assertEqual(ram.wait_s(), FIRST_SAMPLES_S)
        self.assertLessEqual(FIRST_SAMPLES_S, 0.1)
        ram._t0 -= FIRST_SAMPLES_FOR_S
        self.assertEqual(ram.wait_s(), 2.0)
        self.assertEqual(PeakRam(1, poll_s=0.05).wait_s(), 0.05)

    def test_a_run_shorter_than_the_poll_is_measured(self):
        # half a second, with 64 MB held from a tenth of a second on, in a child: the first sample misses it
        child = "import time; time.sleep(.1); b = bytearray(64 << 20); time.sleep(.4)"
        code = f"import subprocess, sys; subprocess.run([sys.executable, '-c', {child!r}])"
        looks = []

        class Watch(GamsWatch):
            def poll(self):
                looks.append(self.run.threads)
                super().poll()

        with pool("a", 6, self.dir) as run:
            t0 = time.monotonic()
            proc = subprocess.Popen([sys.executable, "-c", code])
            w = Watch(run, self.dir / "none.log", proc.pid, single_solve=True, poll_s=30.0)
            w.follow(proc)
        self.assertEqual(proc.returncode, 0)
        self.assertLess(time.monotonic() - t0, 15.0)            # it ends with the run, not at the next look
        self.assertEqual(len(looks), 1)                         # the log is read every poll_s, as before
        self.assertGreater(w.peak_ram_gb, 0.064)
        self.assertLess(w.peak_ram_gb, 1.0)


class RamNeedTests(unittest.TestCase):
    def test_a_first_run_by_model(self):
        for model, want in (({"tier": "crafted"}, 4.0), ({"tier": "crafted", "ram_gb": 30}, 30.0), ({"tier": "core"}, DEFAULT_RAM_GB),
                            ({"tier": "milestone", "ram_gb": 0.8}, 0.8), ({}, 16.0)):
            self.assertEqual(first_ram_gb(model), want, model)
        for bad in (0, -1, True, "4", None, float("nan"), float("inf")):
            with self.assertRaisesRegex(ValueError, "m: ram_gb = "):
                first_ram_gb({"name": "m", "ram_gb": bad})

    def test_a_later_run_by_what_is_known(self):
        for known, want in (({}, 4.0), ({"ok_gb": 20.0}, 22.0), ({"ok_gb": 2.5}, 2.8), ({"ok_gb": 0.027}, MIN_RAM_GB),
                            # runs that were not OK: no proof of a small need, but of a large one
                            ({"failed_gb": 0.2}, 4.0), ({"failed_gb": 20.0}, 22.0), ({"ok_gb": 20.0, "failed_gb": 0.2}, 22.0),
                            ({"ok_gb": 20.0, "failed_gb": 30.0}, 33.0), ({"ok_gb": 1.0, "failed_gb": 0.2}, 1.1)):
            self.assertEqual(ram_need(known, 4.0), want, known)
        self.assertGreater(MIN_RAM_GB, 0.0)

    def test_what_is_known_after_a_run(self):
        both = {"ok_gb": 60.0, "failed_gb": 70.0}
        for before, peak, ok, want in (({}, 60.0, True, {"ok_gb": 60.0}), ({}, 0.2, False, {"failed_gb": 0.2}),
                                       (both, 50.0, True, {"ok_gb": 50.0}), (both, 0.2, False, both),
                                       (both, 80.0, False, {"ok_gb": 60.0, "failed_gb": 80.0}), (both, 0.011, True, {"ok_gb": 0.011}),
                                       # not measured: null, and 0.0 or 0.01 from harness 0.3.13 and earlier
                                       *((both, x, ok, both) for x in (None, 0.0, 0.01) for ok in (True, False))):
            self.assertEqual(ram_known(before, {"peak_ram_gb": peak}, ok), want, (before, peak, ok))
        self.assertEqual(ram_known(both, {}, True), both)

    def test_the_wait_names_a_small_need(self):
        with mock.patch.object(runlimits, "ram_gb", lambda: (100.0, 50.0)):
            why = PoolRun("a", 1, 0.5, pool=48, keep_free=2)._fits([{"threads": 1, "ram_gb": 90.0}])
        self.assertEqual(why, "90 of 90 GB RAM reserved, 0.5 GB needed")


CUT_SHORT = {"modelstat": 7.0, "solvestat": 3.0}          # GAMS returns 0 and the solve ran into its time limit
TAGS = ("solve_cplex", "presolve", "convert")


class RamOfTheNextRunTests(unittest.TestCase):
    """The RAM each run of a reference reserves when the reference is made again: make_one and finish, with
    stand-ins for the GAMS process, its peak and the GDX files."""

    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.dir = Path(t.name)
        self.out = self.dir / "ref" / "m" / "as_run"
        self.mf = self.out / "manifest.json"
        self.kept = self.dir / "work" / "m" / "as_run" / "ram_known.json"
        (self.dir / "m.run").write_text(NL.join(["$BATINCLUDE initsys.mod", "$BATINCLUDE initmty.mod", "$BATINCLUDE maindrv.mod mod", ""]))

    def make(self, want="OK", tier="core", only=None, expect=None, **runs):
        """One pass; ``runs``: per run its peak, or what differs from a good run. Returns the GB each run reserved."""
        import argparse
        import contextlib
        import io
        import types
        import make_reference
        plan = {t: {"peak": 1.0, "rc": 0, "info": {"modelstat": 1.0, "solvestat": 1.0}, "gone": (), "lst": "", "stop": False,
                    **(r if isinstance(r, dict) else {"peak": r})} for t, r in {**dict.fromkeys(TAGS, {}), **runs}.items()}
        held = {}

        class Pool(PoolRun):
            def __init__(self, label, threads, ram, **kw):
                self.tag = label.split()[-1]
                held[self.tag] = ram
                super().__init__(label, threads, ram, **kw)

        class Proc:
            pid = 1

            def __init__(self, cmd, cwd=None, **_):
                run = plan[cwd.name]
                if run["stop"]:
                    raise KeyboardInterrupt
                self.returncode = run["rc"]
                (cwd / f"tjl_{cwd.name}.lst").write_text(run["lst"])

        class Watch:
            phases = []

            def __init__(self, run, *_, **__):
                self.peak_ram_gb = plan[run.tag]["peak"]

            def follow(self, proc):
                pass

        model = {"kind": "run", "tier": tier, "run_file": str(self.dir / "m.run"), **({"expect_abort": expect} if expect else {})}
        args = argparse.Namespace(gams="gams", solvers=["CPLEX"], sysdir=None, only=only, out=self.dir / "ref", work=self.dir / "work",
                                  limits={"threads": 6, "pool": 0, "max_parallel": 0})
        with mock.patch.multiple(make_reference, PoolRun=Pool, GamsWatch=Watch, keep_vd=lambda *_: None, keep_postsolve=lambda *_: None,
                                 ran_record=lambda *_: None, convert=lambda gdx, *_: None if gdx.stem in plan[gdx.parent.name]["gone"] else {},
                                 read_solveinfo=lambda gdx, _: plan[gdx.parent.name]["info"]), \
                mock.patch.object(make_reference, "subprocess", types.SimpleNamespace(Popen=Proc)), contextlib.redirect_stdout(io.StringIO()):
            try:
                status = make_reference.make_one(args, {"models": {"m": model}, "fill": lambda m: m}, "m", "as_run",
                                                 {"path": str(self.dir), "version": "x"})
            except KeyboardInterrupt:
                status = "interrupted"
        self.assertEqual(status, want)
        return held

    def edit(self, change):
        m = json.loads(self.mf.read_text())
        change(m)
        self.mf.write_text(json.dumps(m))

    def test_a_failed_run_does_not_lower_the_next(self):
        self.assertEqual(self.make(solve_cplex=60.0, convert=3.0), {"solve_cplex": 16.0, "presolve": 16.0, "convert": 16.0})
        self.assertEqual(self.make("CHECK", solve_cplex={"peak": 0.2, "rc": 3}), {"solve_cplex": 66.0, "presolve": 1.1, "convert": 3.3})
        self.assertEqual(self.make(solve_cplex=50.0), {"solve_cplex": 66.0, "presolve": 1.1, "convert": 1.1})
        self.assertEqual(self.make()["solve_cplex"], 55.0)                          # a good run does lower it

    def test_several_failures_in_a_row(self):
        self.make(solve_cplex=60.0)
        for peak, need in ((0.2, 66.0), (80.0, 66.0), (None, 88.0), (0.2, 88.0), (0.3, 88.0)):
            self.assertEqual(self.make("CHECK", solve_cplex={"peak": peak, "rc": 3})["solve_cplex"], need)
        self.assertEqual(self.make(solve_cplex=50.0)["solve_cplex"], 88.0)
        self.assertEqual(self.make()["solve_cplex"], 55.0)

    def test_a_first_run_that_fails(self):
        for tier, first in (("crafted", 4.0), ("core", 16.0)):                      # the first figure is not kept
            self.assertEqual(self.make("CHECK", tier=tier, solve_cplex={"peak": 0.2, "rc": 3})["solve_cplex"], first)
        self.make("CHECK", solve_cplex={"peak": 20.0, "rc": 3})
        self.assertEqual(self.make()["solve_cplex"], 22.0)

    def test_a_run_that_returns_0_and_is_not_ok_is_a_failed_one(self):
        solve, step = "solve_cplex", "**** SOLVER STATUS     3 x\n**** MODEL STATUS      7 x\n"
        size = ("MODEL STATISTICS\n\nBLOCKS OF EQUATIONS  1  SINGLE EQUATIONS  1\nBLOCKS OF VARIABLES  1  SINGLE VARIABLES  1\n"
                "NON ZERO ELEMENTS  1\n")
        for tag, how in ((solve, {"info": CUT_SHORT}), (solve, {"info": {}}), (solve, {"lst": size + step}), (solve, {"gone": ("tjl_final",)}),
                         (solve, {"gone": ("tjl_coef",)}), ("presolve", {"gone": ("tjl_presolve",)}), ("presolve", {"gone": ("tjl_prep",)}),
                         ("convert", {"gone": ("tjl_matrix",)}), ("convert", {"gone": ("tjl_dictmap",)})):
            with self.subTest(tag=tag, how=how):
                self.make(**dict.fromkeys(TAGS, 60.0))
                self.make("CHECK", **{t: 20.0 for t in TAGS if t != tag}, **{tag: {"peak": 0.2, **how}})
                held = self.make()
                self.assertEqual(held.pop(tag), 66.0)
                if how.get("gone") != ("tjl_coef",):                                # either run may have owed it
                    self.assertEqual(set(held.values()), {22.0})                    # the runs beside it were OK

    def test_every_rule_of_finish_counts_for_its_own_run(self):
        from make_reference import runs_ok
        good = {"returncode": 0, "solveinfo": {"modelstat": 1.0, "solvestat": 1.0}}
        ran = lambda s: {"solvers_asked": {"run": "CPLEX", "command_line": {}}, "solvers_ran": {  # noqa: E731
            "solve_summaries": 1, "solver_calls": 1, "solves": [{"step": 1, "type": "LP", "solver": s}]}}
        gap = lambda g: {"mixed_integer": {"solver_asked": "CPLEX", "optcr_required": 0.0, "solve_summaries": 1, "solver_calls": 1,  # noqa: E731
                                           "solves": [{"step": 1, "type": "MIP", "solver": "CPLEX", "optcr": g, "optca": 0.0}]}}
        for tag, right, wrong in (("solve_cplex", ran("CPLEX"), ran("HIGHS")), ("solve_cplex", gap(0.0), gap(0.1)),
                                  ("solve_cplex", *({"indicators": {"option_file": "cplex.op2", "in_option_file": x}} for x in (True, False))),
                                  ("convert", {"steps_match_solve": True}, {"steps_match_solve": False})):
            for more, ok in ((right, True), (wrong, False)):
                runs = {"solve_cplex": dict(good), "convert": dict(good), "presolve": {"returncode": 0}}
                runs[tag].update(more)
                self.assertEqual(runs_ok(self.dir, {"runs": runs}), {**dict.fromkeys(runs, True), tag: ok}, more)
        two = {"solve_cplex": good, "solve_highs": good}
        for name, bad in (("vd_highs", ["solve_highs"]), ("final_highs", ["solve_highs"]), ("vd", list(two)), ("steps/1/final", list(two))):
            m = {"runs": two, **({"vd": {name: {"returncode": 2}}} if name.startswith("vd") else {"dumps": {name: None}})}
            self.assertEqual([t for t, ok in runs_ok(self.dir, m).items() if not ok], bad, name)

    def test_a_case_made_to_abort_is_measured_when_it_aborts_so(self):
        abort = {"rc": 3, "lst": "**** Exec Error at line 1: Execution halted: abort 'as meant'\n"}
        kw = {"expect": {"returncode": 3, "message": "as meant"}}
        self.make(**kw, **{t: {**abort, "peak": 60.0} for t in TAGS})
        self.make("CHECK", **kw, **{t: {**abort, "peak": 20.0} for t in TAGS[1:]}, solve_cplex={"peak": 0.2, "rc": 2})
        self.assertEqual(self.make("CHECK", **kw), {"solve_cplex": 66.0, "presolve": 22.0, "convert": 22.0})

    def test_an_interrupted_pass_keeps_what_was_known(self):
        self.make(solve_cplex=60.0, convert=3.0)
        for _ in range(2):
            self.assertEqual(self.make("interrupted", solve_cplex=0.2, convert={"stop": True})["solve_cplex"], 66.0)
            self.assertFalse(self.mf.exists())
            self.assertTrue(self.kept.exists())
        self.assertEqual(self.make(solve_cplex=50.0), {"solve_cplex": 66.0, "presolve": 1.1, "convert": 3.3})
        self.assertFalse(self.kept.exists())
        self.kept.write_text(json.dumps({"solve_cplex": {"ok_gb": 99.0}}))           # a manifest goes before it
        self.assertEqual(self.make()["solve_cplex"], 55.0)

    def test_an_only_pass(self):
        self.make(solve_cplex=60.0)
        self.make("CHECK", solve_cplex={"peak": 0.2, "rc": 3})
        self.assertEqual(self.make("CHECK", only="presolve", presolve={"peak": 9.0}), {"presolve": 1.1})
        self.assertEqual(self.make("CHECK", only="presolve", presolve={"peak": 0.2, "rc": 3}), {"presolve": 9.9})
        self.assertEqual(self.make(), {"solve_cplex": 66.0, "presolve": 9.9, "convert": 1.1})

    def test_a_manifest_of_an_older_harness(self):
        def older(m):
            del m["ram_known"]
            m.update(harness_version="0.3.9", status="OK")                         # its status was blind to the solve

        self.make(solve_cplex=60.0, presolve=0.01, convert=0.0)
        self.edit(older)
        self.assertEqual(self.make("CHECK", solve_cplex={"peak": 0.2, "info": CUT_SHORT}), {"solve_cplex": 66.0, "presolve": 16.0, "convert": 16.0})
        self.edit(older)                                                           # it carried nothing: the first figure
        self.assertEqual(self.make()["solve_cplex"], 16.0)


if __name__ == "__main__":
    unittest.main()
