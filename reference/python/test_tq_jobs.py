"""Tests for the timing jobs of the TIMES job scheduler (tq_jobs.py) and their bisect (tq.py, sched.py),
22 Dec 2026 (tq-q1, p2-q10, p2-q11).

A small git repository of the test's own stands for TIMES.jl: five commits, the first two with a
scripts/p2_timing.jl that has no ``--data`` (main's before phase2-speed), the last three with one that
takes it. No Julia is run, no job is started, and every queue is a folder of the test's own: the live
queue is never touched.
"""

import contextlib
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sched  # noqa: E402
import tq  # noqa: E402
import tq_jobs  # noqa: E402
from sched import Queue, new_job  # noqa: E402

OLD_SCRIPT = 'for o in ("--variant", "--from", "--repeats", "--threads", "--out")\n'               # no --data
NEW_SCRIPT = 'for o in ("--variant", "--from", "--repeats", "--threads", "--out", "--data")\n'     # phase2-speed's


class Repo:
    """A git repository with a scripts/p2_timing.jl per commit."""

    def __init__(self, folder: Path):
        self.dir = Path(folder)
        self.dir.mkdir(parents=True, exist_ok=True)
        self.git("init", "-q")
        (self.dir / "scripts").mkdir(exist_ok=True)
        self.commits = []

    def git(self, *a):
        return subprocess.run(["git", "-C", str(self.dir), "-c", "user.name=t", "-c", "user.email=t@t", *a],
                              capture_output=True, text=True, check=True).stdout.strip()

    def commit(self, script: str | None, k: int) -> str:
        p = self.dir / "scripts" / "p2_timing.jl"
        if script is None:
            if p.exists():
                p.unlink()
        else:
            p.write_text(script)
        (self.dir / "k.txt").write_text(str(k))
        self.git("add", "-A"), self.git("commit", "-q", "-m", f"c{k}")
        self.commits.append(self.git("rev-parse", "HEAD"))
        return self.commits[-1]


def run(main, *args):
    out, err = io.StringIO(), io.StringIO()
    with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
        try:
            rc = main(list(args))
        except SystemExit as e:
            rc = e.code
    return rc, out.getvalue(), err.getvalue()


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = Path(self.tmp.name)
        self.repo = Repo(self.d / "repo")
        self.c = [self.repo.commit(OLD_SCRIPT if k < 2 else NEW_SCRIPT, k) for k in range(5)]   # c0 c1: no --data
        self.q = Queue(self.d / "queue").init()

    def tearDown(self):
        self.tmp.cleanup()

    def timing_job(self, mode: str | None, commit: str) -> dict:
        """A finished timing job of the model M, as tq_jobs.py queues it on ``commit``, kept in the queue."""
        (s,) = tq_jobs.timing_specs(self.q.dir / "records", "ref", "M", repo=self.repo.dir, commit=commit, data=mode)
        with self.q.lock():
            j = tq.add_job(self.q, {**s, "always": True}, self.repo.dir)
        j.update(state="done", ended=1.0, exit=0)
        self.q.save(j)
        return j


class TheCommitsOwnScript(Base):
    """Item 1: each commit of a bisect is asked whether its own scripts/p2_timing.jl takes the job's command."""

    def test_cmd_at(self):
        old, new = self.c[0], self.c[4]
        base = ["julia", f"{self.repo.dir}/scripts/p2_timing.jl", "ref", "--out", "r.json", "M"]
        with_all = base[:3] + ["--data", "all"] + base[3:]
        with_lazy = base[:3] + ["--data", "lazy"] + base[3:]
        self.assertEqual(sched.cmd_at(with_all, self.repo.dir, new), (with_all, ""))
        cmd, why = sched.cmd_at(with_all, self.repo.dir, old)
        self.assertIsNone(cmd)
        self.assertIn("has no --data", why)
        self.assertIsNone(sched.cmd_at(with_lazy, self.repo.dir, old)[0])        # never another mode, lazy included
        self.assertEqual(sched.cmd_at(base, self.repo.dir, old), (base, ""))      # no --data, a script without it
        cmd, _ = sched.cmd_at(base, self.repo.dir, new)                            # its default is all: lazy is pinned
        self.assertEqual(sched.option_value(cmd, "--data"), "lazy")
        self.assertEqual(cmd[-3:], ["--out", "r.json", "M"])
        other = ["python", "x.py", "--data", "all"]                                # not a timing: as it is
        self.assertEqual(sched.cmd_at(other, self.repo.dir, old), (other, ""))
        gone = self.repo.commit(None, 9)                                           # a commit without the script
        self.assertIsNone(sched.cmd_at(base, self.repo.dir, gone)[0])
        self.assertTrue(sched.runs_p2_timing(["julia", "C:\\r\\scripts\\p2_timing.jl"]))

    def test_no_bisect_run_on_a_commit_without_data(self):
        job = self.timing_job("all", self.c[4])
        self.assertEqual(job["key"], "timing-M-reduce_off-data-all")
        specs, why = tq.bisect_specs(self.q, job, "M | model", self.c[0], self.c[4])
        self.assertEqual([s["commit"] for s in specs], self.c[2:4])                # c1 is not run, nor c0
        for s in specs:
            self.assertEqual(s["cmd"][s["cmd"].index("--data") + 1], "all")         # the mode is the job's
            self.assertEqual(s["bisect"]["bound"], self.c[2])
            self.assertEqual(s["bisect"]["left_out"], 2)
            self.assertEqual(s["bisect"]["order"], self.c[2:])
        self.assertIn(f"the first commit with --data in scripts/p2_timing.jl is {self.c[2][:7]}", why)
        self.assertIn("the change may be older", why)

    def test_the_bound_is_kept_within_most(self):
        more = [self.repo.commit(NEW_SCRIPT, k) for k in range(5, 12)]
        job = self.timing_job("used", more[-1])
        specs, _ = tq.bisect_specs(self.q, job, "M | model", self.c[0], more[-1], most=3)
        got = [s["commit"] for s in specs]
        self.assertEqual(len(got), 3)
        self.assertEqual(got[0], self.c[2])                                        # the first commit that can run it
        self.assertFalse(set(got) & set(self.c[:2]))

    def test_nothing_to_run_before_the_bound(self):
        job = self.timing_job("all", self.c[2])
        specs, why = tq.bisect_specs(self.q, job, "M | model", self.c[0], self.c[2])
        self.assertEqual(specs, [])
        self.assertIn(f"the first commit with --data in scripts/p2_timing.jl is {self.c[2][:7]}", why)
        self.assertIn("may be older", why)

    def test_a_line_that_has_data_throughout_is_as_before(self):
        job = self.timing_job("all", self.c[4])
        specs, why = tq.bisect_specs(self.q, job, "M | model", self.c[2], self.c[4])
        self.assertEqual([s["commit"] for s in specs], [self.c[3]])
        self.assertEqual(why, "")
        self.assertNotIn("bound", specs[0]["bisect"])                               # the record has the old shape

    def test_tq_bisect_queues_nothing_on_the_old_commits(self):
        self.timing_job("all", self.c[4])
        rc, out, _ = run(tq.main, "--queue", str(self.q.dir), "bisect", "timing-M-reduce_off-data-all",
                         "--from", self.c[0], "--to", self.c[4], "--what", "M | model")
        self.assertEqual(rc, 0)
        queued = [j for j in self.q.load() if j.get("bisect")]
        self.assertEqual(sorted(j["commit"] for j in queued), sorted(self.c[2:4]))
        self.assertIn("the change may be older", out)
        for j in queued:                                                            # each runs on its commit, --data all
            self.assertEqual(j["cmd"][j["cmd"].index("_at") + 2], j["commit"])
            self.assertEqual(j["cmd"][j["cmd"].index("--data") + 1], "all")

    def test_tq_bisect_takes_a_short_id_and_a_branch(self):
        self.timing_job("all", self.c[4])
        branch = self.repo.git("rev-parse", "--abbrev-ref", "HEAD")
        rc, out, _ = run(tq.main, "--queue", str(self.q.dir), "bisect", "timing-M-reduce_off-data-all",
                         "--from", self.c[0][:7], "--to", branch, "--what", "M | model")
        self.assertEqual(rc, 0)
        queued = [j for j in self.q.load() if j.get("bisect")]
        self.assertEqual(sorted(j["commit"] for j in queued), sorted(self.c[2:4]))     # not c4 itself, nor c0, c1
        self.assertEqual({j["bisect"]["to"] for j in queued}, {self.c[4]})
        self.assertIn("the change may be older", out)

    def test_the_report_says_where_the_line_starts(self):
        job = self.timing_job("all", self.c[4])
        specs, _ = tq.bisect_specs(self.q, job, "M | model", self.c[0], self.c[4])
        results = [{"id": "j1", "key": job["key"], "kind": "timing", "state": "done", "commit": self.c[0], "ended": 1,
                    "times": {"M | model": 10.0}, "wall_s": 30.0},
                   {"id": "j2", "key": job["key"], "kind": "timing", "state": "done", "commit": self.c[4], "ended": 2,
                    "times": {"M | model": 20.0}, "wall_s": 40.0}]
        for k, s in enumerate(specs):                       # the time is already 20 s on the first commit with --data
            results.append({"id": f"b{k}", "key": s["key"], "kind": "timing", "state": "done", "commit": s["commit"],
                            "ended": 3 + k, "times": {"M | model": 20.0}, "wall_s": 40.0, "bisect": s["bisect"]})
        (self.q.dir / "results.jsonl").write_text("".join(json.dumps(r) + "\n" for r in results))
        (t,) = [t for t in sched.bisect_table(results) if t["what"] == "M | model"]
        self.assertEqual([x["commit"] for x in t["rows"]], self.c[2:])               # from the bound; c0, c1 not in it
        self.assertEqual((t["first_slower"], t["open"], t["bound"], t["left_out"]), (None, 0, self.c[2], 2))
        rc, out, _ = run(tq.main, "--queue", str(self.q.dir), "report")
        self.assertEqual(rc, 0)
        self.assertIn("not slower on any commit run", out)
        self.assertIn(f"the first commit with --data in scripts/p2_timing.jl is {self.c[2][:7]} "
                      "(the 2 commits before it in the line were not run); the change may be older", out)

    def test_no_bisect_for_a_job_that_broke_off(self):
        """Whole 300 s, broken off at 30 s, whole 301 s: no slowdown, so nothing is queued; a real one still is."""
        job = self.timing_job("all", self.c[4])
        def res(k, s, said, commit):
            return {"id": f"r{k}", "key": job["key"], "kind": "timing", "state": "failed", "exit": 1, "commit": commit, "ended": k,
                    "times": {"M | model": s}, "wall_s": s, "verdicts": {"FAIL": 1, "exit_line": {f"r{k}": said}}}
        def report(*rs):
            (self.q.dir / "results.jsonl").write_text("".join(json.dumps(r) + "\n" for r in rs))
            rc, out, _ = run(tq.main, "--queue", str(self.q.dir), "report", "--bisect")
            self.assertEqual(rc, 0)
            return out, [j["commit"] for j in self.q.load() if j.get("bisect")]
        out, queued = report(res(1, 300.0, 1, self.c[1]), res(2, 30.0, "error", self.c[2]), res(3, 301.0, 1, self.c[4]))
        self.assertEqual(queued, [])
        self.assertIn("slower than on the commit before (by more than 10%): none", out)
        self.assertIn("faster than on the commit before (by more than 10%): none", out)
        out, queued = report(res(1, 30.0, 1, self.c[2]), res(3, 301.0, 1, self.c[4]))
        self.assertEqual(queued, [self.c[3]])

    def test_old_bisect_records_read_as_before(self):
        b = {"key": "K", "what": "X", "from": "a", "to": "z", "order": ["m", "z"]}
        rs = [{"id": "1", "key": "K", "state": "done", "commit": "a", "ended": 1, "times": {"X": 10.0}, "wall_s": 1.0},
              {"id": "2", "key": "K", "state": "done", "commit": "z", "ended": 2, "times": {"X": 20.0}, "wall_s": 1.0},
              {"id": "3", "key": "bisect:K", "state": "done", "commit": "m", "ended": 3, "times": {"X": 20.0}, "wall_s": 1.0,
               "bisect": b}]
        (t,) = [t for t in sched.bisect_table(rs) if t["what"] == "X"]
        self.assertEqual(([x["commit"] for x in t["rows"]], t["first_slower"], t["left_out"]), (["a", "m", "z"], "m", 0))
        self.assertEqual(sched.bound_note(t["bound"], t["left_out"], t["need"], t["first_slower"]), "")


class TheTimedCommit(Base):
    """Item 2: the queue-time check reads the timed commit's file, not the checkout's."""

    def test_the_commit_decides(self):
        # the checkout is at c4 (its file takes --data); a timing of c1 is built for c1's script
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=self.repo.dir, commit=self.c[1])
        self.assertEqual(s["key"], "timing-M-reduce_off")
        self.assertNotIn("--data", s["cmd"])
        with self.assertRaises(ValueError):
            tq_jobs.timing_specs(Path("R"), "ref", "M", repo=self.repo.dir, commit=self.c[1], data="all")
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=self.repo.dir, commit=self.c[4])
        self.assertEqual(s["key"], "timing-M-reduce_off-data-all")
        # and the other way round: the checkout at c1, a timing of c4
        self.repo.git("checkout", "-q", self.c[1])
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=self.repo.dir, commit=self.c[4], data="used")
        self.assertEqual(s["cmd"][s["cmd"].index("--data") + 1], "used")
        self.assertFalse(tq_jobs.script_takes_data(self.repo.dir))
        self.assertTrue(tq_jobs.script_takes_data(self.repo.dir, self.c[4]))

    def test_an_uncommitted_change_is_refused(self):
        (self.repo.dir / "scripts" / "p2_timing.jl").write_text(OLD_SCRIPT)          # HEAD c4 takes it, the file not
        with self.assertRaises(ValueError) as e:
            tq_jobs.timing_specs(Path("R"), "ref", "M", repo=self.repo.dir, commit=self.c[4])
        self.assertIn("uncommitted", str(e.exception))
        rc, _, err = run(tq_jobs.main, "timing", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                         "--repo", str(self.repo.dir), "--plan")
        self.assertEqual(rc, 2)
        self.assertIn("uncommitted", err)

    def test_main_reads_the_head_commit(self):
        self.repo.git("checkout", "-q", self.c[1])
        rc, out, err = run(tq_jobs.main, "timing", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                           "--repo", str(self.repo.dir), "--data", "all", "--plan")
        self.assertEqual(rc, 2)
        self.assertIn("no --data option", err)


class ThreeModes(Base):
    """Item 3: ``--data all,used,lazy`` queues one job per mode; ``tq report`` shows them together, all first."""

    def test_data_modes(self):
        self.assertEqual(tq_jobs.data_modes(None), [None])
        self.assertEqual(tq_jobs.data_modes("lazy,all, used"), ["all", "used", "lazy"])
        self.assertEqual(tq_jobs.data_modes("used,used"), ["used"])
        for bad in ("eager", "all,eager", ","):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                tq_jobs.data_modes(bad)

    def test_three_jobs(self):
        rc, out, err = run(tq_jobs.main, "timing", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                           "--repo", str(self.repo.dir), "--data", "all,used,lazy", "--quiet")
        self.assertEqual((rc, err), (0, ""))
        jobs = sorted(self.q.load(), key=lambda j: j["id"])
        self.assertEqual([j["key"] for j in jobs],
                         ["timing-M-reduce_off-data-all", "timing-M-reduce_off-data-used", "timing-M-reduce_off"])
        self.assertEqual([j["cmd"][j["cmd"].index("--data") + 1] for j in jobs], ["all", "used", "lazy"])
        self.assertEqual({j["commit"] for j in jobs}, {self.c[4]})
        self.assertEqual(len({j["record"] for j in jobs}), 3)                          # three histories, three records
        self.assertTrue(all(j["exclusive"] and j["bisectable"] for j in jobs))
        # the same again while they are open: all three refused, nothing added
        rc, _, err = run(tq_jobs.main, "timing", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                         "--repo", str(self.repo.dir), "--data", "all,used,lazy", "--quiet")
        self.assertEqual((rc, err.count("refused")), (tq.EXIT_REFUSED, 3))
        self.assertEqual(len(self.q.load()), 3)

    def test_one_mode_as_before(self):
        rc, out, _ = run(tq_jobs.main, "noise", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                         "--repo", str(self.repo.dir), "--data", "used", "-n", "2", "--plan")
        self.assertEqual(rc, 0)
        self.assertEqual([ln.split(" | ")[0] for ln in out.splitlines()],
                         [f"noise-quiet-M-reduce_off-data-used-{k}" for k in (1, 2)] +
                         [f"noise-busy-M-reduce_off-data-used-{k}" for k in (1, 2)])

    def test_a_list_on_a_script_without_data_is_refused_whole(self):
        self.repo.git("checkout", "-q", self.c[1])
        rc, _, err = run(tq_jobs.main, "timing", "--queue", str(self.q.dir), "--ref", "ref", "--model", "M",
                         "--repo", str(self.repo.dir), "--data", "all,used,lazy")
        self.assertEqual(rc, 2)
        self.assertIn("no --data option", err)
        self.assertEqual(self.q.load(), [])                                            # not even lazy alone

    def test_the_report_shows_the_modes_together(self):
        def res(k, key, s, **kw):
            return {"id": f"j{k}", "key": key, "kind": "timing", "state": "done", "commit": self.c[4], "ended": k,
                    "times": {"M | model": s}, "wall_s": 3 * s, "ratios": {"model": s / 2}, **kw}
        results = [res(1, "timing-M-reduce_off", 9.0), res(2, "timing-M-reduce_off-data-used", 6.0),
                   res(3, "timing-M-reduce_off-data-all", 4.0), res(4, "noise-quiet-M-reduce_off-data-all", 1.0),
                   res(5, "timing-N-reduce_off", 7.0),                                  # lazy alone: no table of modes
                   res(6, "timing-M-reduce_off-from-input-data-all", 5.0)]
        t = sched.data_modes_table(results)
        self.assertEqual([x["timing"] for x in t], ["timing-M-reduce_off", "timing-M-reduce_off-from-input"])
        self.assertEqual([r["data"] for r in t[0]["rows"]], ["all", "used", "lazy"])
        self.assertEqual([r["headline"] for r in t[0]["rows"]], [True, False, False])
        self.assertEqual(t[0]["rows"][0]["times"], {"model": 4.0})
        (self.q.dir / "results.jsonl").write_text("".join(json.dumps(r) + "\n" for r in results))
        rc, out, _ = run(tq.main, "--queue", str(self.q.dir), "report")
        self.assertEqual(rc, 0)
        block = out[out.index("the data modes of each timing"):]
        lines = [ln.strip() for ln in block.splitlines()[1:5]]
        self.assertEqual(lines[0], "timing-M-reduce_off")
        self.assertTrue(lines[1].startswith("all   (headline)  model 4.0 s"))
        self.assertTrue(lines[2].startswith("used") and "headline" not in lines[2])
        self.assertTrue(lines[3].startswith("lazy"))

    def test_a_mode_that_broke_off_gives_no_times(self):
        def res(k, mode, s, state="done"):
            return {"id": f"j{k}", "key": f"timing-M-reduce_off-data-{mode}", "kind": "timing", "state": state, "commit": f"c{k}",
                    "ended": k, "times": {"M | model": s}, "ratios": {"model": s}}
        (t,) = sched.data_modes_table([res(1, "all", 4.0), res(2, "all", 1.0, "failed"), res(3, "used", 2.0, "failed"),
                                       res(4, "used", 3.0, "failed")])
        self.assertEqual([(r["data"], r["commit"], r["state"], r["times"], r["ratios"]) for r in t["rows"]],
                         [("all", "c1", "done", {"model": 4.0}, {"model": 4.0}),            # the last whole run
                          ("used", "c4", "failed", {}, {})])                                # never whole: its state, no time

    def test_only_all_sets_the_ratio_to_gams(self):
        lazy = {"ratios": {"model": 9.0}, "commit": "c", "date": "d", "job": "timing-M", "data": "lazy"}
        alls = {"ratios": {"model": 4.0}, "commit": "c", "date": "d", "job": "timing-M-data-all", "data": "all"}
        used = {"ratios": {"model": 6.0}, "commit": "c", "date": "d", "job": "timing-M-data-used", "data": "used"}
        old = {"ratios": {"model": 12.0}, "commit": "b", "date": "d0", "job": "timing-M"}       # before 22 Dec 2026
        g = sched.gap_entry(old, lazy)
        self.assertEqual(g["ratios"], {"model": 9.0})                                  # no all yet: lazy stands
        g = sched.gap_entry(g, alls)
        g = sched.gap_entry(g, used)
        g = sched.gap_entry(g, lazy)
        self.assertEqual((g["ratios"], g["data"]), ({"model": 4.0}, "all"))            # all is the headline
        self.assertEqual({m: x["ratios"]["model"] for m, x in g["by_data"].items()}, {"lazy": 9.0, "all": 4.0, "used": 6.0})
        self.assertEqual(sched.gap_for({"model": "M", "stages": ["model"]}, {"M": g}), 4.0)
        rec = self.d / "rec.json"
        rec.write_text(json.dumps({"meta": {"model": "M", "data": "used"}, "julia": {}}))
        self.assertEqual(sched.record_data_mode(rec), "used")
        rec.write_text(json.dumps({"meta": {"model": "M"}, "julia": {}}))
        self.assertEqual(sched.record_data_mode(rec), "lazy")


if __name__ == "__main__":
    unittest.main()
