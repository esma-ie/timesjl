"""tq: the command of the TIMES job scheduler (James, 2 Dec 2026; the rules are in sched.py).

    tq serve                          run the queue (one per machine; leave it running in a terminal)
    tq add --name N [...] -- cmd ...  put one job in the queue        tq add --file jobs.json  (several)
                                      refused (exit code 3) while a job with its key on its commit is open:
                                      --again adds it all the same
    tq list [--all]                   the queue in its order, with why each job waits
    tq prio PATTERN N                 set the priority of waiting jobs (lower is sooner; 50 if not given)
    tq top PATTERN / tq bottom PATTERN   before / behind every other waiting job (a lane of 10 points)
    tq hold PATTERN / tq release PATTERN
    tq cancel PATTERN [--running]     take waiting jobs out; with --running also stop running ones
    tq wait [--group G] [PATTERN ...] return when those jobs are over (exit code 1 if one did not pass)
    tq report [--bisect]              where the time goes, the ratio to GAMS, what got slower or faster, what
                                      fails; --bisect queues the runs that find the commit behind a slowdown
    tq bisect KEY --from A --to B     queue a job again on the commits between A and B
    tq spread [PATTERN]               how much each time varies over repeated runs on one commit (the noise)
    tq alive                          exit code 0 if a scheduler is running on the queue, else 1
    tq stop                           the scheduler ends after its next look; running jobs go on

PATTERN is matched against a job's name and id (``*`` and ``?`` as in file names; no capitals needed).
The queue's folder is TIMESJL_QUEUE_DIR, or ``--queue``; on James's workstation
C:\\git\\esma\\local\\queue. ``tq`` is this file: ``python reference/python/tq.py ...``.

A job runs detached from the scheduler's terminal, its output in ``logs/<id>.log`` (or ``--log``):
closing the terminal, or the scheduler, does not stop it, and a scheduler started again finds it.

Standard library only.
"""

from __future__ import annotations

import argparse
import fnmatch
import json
import os
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sched  # noqa: E402
from runlimits import _Lock, cpus_busy, default_slot_dir, ledger, pid_alive, ram_gb  # noqa: E402
from sched import (CANCELLED, DONE, FAILED, HELD, OPEN_STATES, RUNNING, SKIPPED, WAITING, Cfg, Machine,  # noqa: E402
                   Queue)

STAMP = "%Y-%m-%d %H:%M:%S"


def stamp(t: float | None = None) -> str:
    return time.strftime(STAMP, time.localtime(t))


# ---------------------------------------------------------------- one job's process (tq _run)

def run_job(queue_dir: str, job_id: str) -> int:
    """Run the job's command, its output appended to its log, and leave the exit code in ``jobs/<id>.exit``.
    The scheduler starts this detached; it is the root of the job's process tree."""
    q = Queue(Path(queue_dir))
    job = sched.read_json(q.jobs / f"{job_id}.json")
    if job is None:
        return 2
    log = Path(job.get("log") or q.logs / f"{job_id}.log")
    log.parent.mkdir(parents=True, exist_ok=True)
    t0 = time.time()
    code = 127
    with open(log, "ab") as f:
        f.write(f"## tq {job_id} {job['name']}: started {stamp(t0)}\n".encode())
        f.flush()
        exe = shutil.which(job["cmd"][0])
        if exe is None:
            f.write(f"## tq {job_id}: no program {job['cmd'][0]}\n".encode())
        else:
            try:
                code = subprocess.run([exe, *job["cmd"][1:]], stdout=f, stderr=subprocess.STDOUT,
                                      stdin=subprocess.DEVNULL, cwd=job.get("cwd") or None).returncode
            except OSError as e:
                f.write(f"## tq {job_id}: could not start: {e}\n".encode())
        f.write(f"## tq {job_id} {job['name']}: exit code {code} after {(time.time() - t0) / 60:.1f} min\n".encode())
    sched.write_json(q.jobs / f"{job_id}.exit", {"code": code, "wall_s": round(time.time() - t0, 1)})
    return code


def kill_tree(pid: int) -> None:
    if sys.platform == "win32":
        subprocess.run(["taskkill", "/T", "/F", "/PID", str(pid)], capture_output=True)
    else:
        import signal
        try:
            os.killpg(pid, signal.SIGKILL)
        except OSError:
            pass


# ---------------------------------------------------------------- the scheduler (tq serve)

def disturbs(entry: dict) -> bool:
    """Whether a run outside the queue (its entry in the run pool's ledger) is one a timing run waits for:
    it holds more than 2 threads, or it is a GAMS run in its solve (phase ``solve``, set by GamsWatch).
    A GAMS/HiGHS solve is charged 2 threads (tq-q11), so its threads alone do not tell."""
    return int(entry.get("threads", 0)) > 2 or entry.get("phase") == "solve"


class Daemon:
    """One look at the queue per ``tick``: close what ended, measure, serve the solve gates, start what fits."""

    def __init__(self, q: Queue, cfg: Cfg, slot_dir: Path | None = None, measure: bool = True, say=None):
        self.q, self.cfg, self.slot_dir, self.measure = q.init(), cfg, slot_dir, measure
        self.say = say or (lambda msg: print(msg, flush=True))      # at once, also into a file
        self.rt: dict[str, dict] = {}            # per running job: what is not kept in its file
        self.procs: dict[str, subprocess.Popen] = {}
        self.last_status: dict = {}

    # -- the machine

    def _others(self, own: set[str]) -> list[dict]:
        if self.slot_dir is None or not Path(self.slot_dir).is_dir():
            return []
        try:
            with _Lock(Path(self.slot_dir), timeout_s=10.0):
                return [r for r in ledger(Path(self.slot_dir)) if r["file"] not in own]
        except (TimeoutError, OSError):
            return []

    def _ledger_name(self, job: dict) -> str:
        return f"run-{job['pid']}-{job['id'].split('-')[0]}.json"

    def _ledger_write(self, job: dict) -> None:
        """Show the job's charge in the run pool's ledger, so that runs outside the queue see it (runlimits.py)."""
        if self.slot_dir is None or job.get("self_pooled"):
            return
        try:
            Path(self.slot_dir).mkdir(parents=True, exist_ok=True)
            sched.write_json(Path(self.slot_dir) / self._ledger_name(job), {
                "pid": job["pid"], "label": f"tq {job['name']}", "threads": int(job.get("charge", 1)),
                "ram_gb": round(sched.job_ram(job, self.hist), 1), "phase": job.get("phase", "start"),
                "since": time.strftime("%Y-%m-%dT%H:%M:%S")})
        except OSError:
            pass

    def _ledger_clear(self, job: dict) -> None:
        if self.slot_dir is not None and job.get("pid"):
            try:
                (Path(self.slot_dir) / self._ledger_name(job)).unlink()
            except OSError:
                pass

    def machine(self, running: list[dict], busy: float, mem) -> Machine:
        cfg, hist = self.cfg, self.hist
        others = self._others({self._ledger_name(j) for j in running if j.get("pid")})
        own = [j for j in running if not j.get("self_pooled")]
        used = sum(j.get("charge", 1) for j in own) + sum(int(r.get("threads", 0)) for r in others)
        promised = sum(max(0, sched.promise(j, hist) - j.get("charge", 1)) for j in own if j.get("phase") != "reporting")
        total, avail = mem if mem else (1e6, 1e6)
        still = sum(max(0.0, sched.job_ram(j, hist) - self.rt.get(j["id"], {}).get("ram", 0.0)) for j in running)
        ncpu = os.cpu_count() or cfg.pool
        return Machine(cap=cfg.pool - cfg.keep_free, used=used, promised=promised,
                       free_measured=(ncpu - cfg.keep_free - busy) if self.measure else 1e6,
                       ram_total=total, ram_reserved=sum(sched.job_ram(j, hist) for j in own) + sum(float(r.get("ram_gb", 0)) for r in others),
                       ram_avail=avail - still, others=sum(1 for r in others if disturbs(r)), busy=busy,
                       exclusive_running=any(j.get("exclusive") for j in running), running=len(running),
                       heavy=sum(1 for j in running if not j.get("light")),
                       earmarked=sum(max(0, int(r.get("earmark", 0)) - int(r.get("threads", 0))) for r in others))

    # -- running jobs

    def _measure(self, job: dict, now: float) -> None:
        rt = self.rt.setdefault(job["id"], {"pos": None, "cpu": {}, "t": now, "rate": None, "ram": 0.0})
        cpu, ram = sched.tree_stats(job["pid"])
        dt = now - rt["t"]
        if rt["cpu"] and dt > 0:
            r = sched.cpu_rate(rt["cpu"], cpu, dt)
            job["cpu_s"] = round(job.get("cpu_s", 0.0) + r * dt, 1)      # kept in the job's file: a scheduler started again goes on
            a = min(1.0, dt / 30.0)
            rt["rate"] = r if rt["rate"] is None else (1 - a) * rt["rate"] + a * r
        rt["cpu"], rt["t"], rt["ram"] = cpu, now, ram
        if round(ram, 3) > 0:          # 0.0: tree_stats could not measure; not a peak (runlimits.ram_known)
            job["peak_ram_gb"] = round(max(job.get("peak_ram_gb") or 0.0, ram), 3)

    def _markers(self, job: dict, now: float) -> None:
        """Phase markers in the job's output lower its charge (TIMES.pool_phase)."""
        rt = self.rt[job["id"]]
        log = Path(job.get("log") or self.q.logs / f"{job['id']}.log")
        try:
            size = log.stat().st_size
            if rt["pos"] is None:                 # a job found running: from here on
                rt["pos"] = size if job.get("phases") else 0
            if size <= rt["pos"]:
                return
            with open(log, "rb") as f:
                f.seek(rt["pos"])
                chunk = f.read()
        except OSError:
            return
        end = chunk.rfind(b"\n") + 1
        rt["pos"] += end
        for ln in chunk[:end].decode("utf-8", "replace").splitlines():
            m = sched.MARKER.match(ln)
            c = sched.phase_charge(job, m.group(1)) if m else None
            if c is not None:
                self._phase(job, m.group(1), min(job.get("charge", c), c), now)      # a marker never raises the charge

    def _phase(self, job: dict, phase: str, charge: int, now: float) -> None:
        job["phase"], job["charge"] = phase, int(charge)
        job.setdefault("phases", []).append([round(now - job["started"], 1), phase, int(charge)])

    def _gate(self, job: dict, m: Machine, now: float) -> None:
        """The solve gate: the job asks (``gate/<id>.req``), the scheduler grants (``.grant``), the job gives
        back (``.rel``). TIMES.pool_gate and TIMES.pool_release write and read these."""
        rt, g = self.rt[job["id"]], self.q.gate
        req = sched.read_json(g / f"{job['id']}.req")
        rel = sched.read_json(g / f"{job['id']}.rel")
        seq = job.get("gate_seq", 0)
        if job.get("phase") == "solve" and rel and rel.get("seq") == seq:
            m.used -= job["charge"] - 1
            self._phase(job, "after-solve", 1, now)
            rt["solve_since"] = None
            return
        if not req or req.get("seq", 0) <= seq or job.get("phase") == "solve":
            return
        rt.setdefault("asked", now)
        limit = int(job["threads"]) if job.get("fixed") else sched.solve_limit(job, self.hist)
        held = job.get("charge", 1)
        free = min(m.cap - m.used - m.earmarked, m.free_measured) + held
        n = (int(job["threads"]) if job.get("fixed") or job.get("self_pooled") else
             sched.grant(int(req.get("want", limit)), limit, free, now - rt["asked"], self.cfg, full=bool(job.get("full_grant"))))
        if n <= 0:
            job["waiting_gate"] = True
            return
        sched.write_json(g / f"{job['id']}.grant", {"seq": req["seq"], "threads": n})
        m.used += n - held
        m.free_measured -= max(0, n - held)
        job["gate_seq"], job["solve_grant"] = req["seq"], max(n, job.get("solve_grant", 0))
        job.pop("waiting_gate", None)
        job["gate_wait_s"] = round(job.get("gate_wait_s", 0.0) + now - rt.pop("asked"), 1)
        rt["solve_since"], rt["grant"] = now, n
        self._phase(job, "solve", n, now)
        self.say(f"{stamp(now)} solve    {job['name']}: {n} threads")

    def _recharge(self, job: dict, now: float) -> None:
        """What the job's processes are seen to use lowers its charge, and is kept for its next grant."""
        rt = self.rt[job["id"]]
        if job.get("fixed") or job.get("self_pooled") or rt["rate"] is None:
            return
        if job.get("phase") == "solve" and rt.get("solve_since"):
            t = now - rt["solve_since"]
            if t >= 30.0:
                job["solve_cpus"] = round(max(job.get("solve_cpus", 0.0), rt["rate"]), 2)
            job["charge"] = sched.solve_charge(rt["grant"], rt["rate"], t, False, self.cfg)
        elif not job.get("gate") and job.get("phase", "start") == "start":
            job["charge"] = sched.solve_charge(int(job["threads"]), rt["rate"], now - job["started"], False, self.cfg)

    def _finish(self, job: dict, code, now: float, jobs: list[dict], state: str | None = None) -> None:
        job["state"] = state or (DONE if code == 0 else FAILED)
        job["exit"], job["ended"] = code, now
        job["wall_s"] = round(now - job["started"], 1)
        log = Path(job.get("log") or self.q.logs / f"{job['id']}.log")
        try:
            with open(log, "rb") as f:
                text = f.read().decode("utf-8", "replace")
            k = text.rfind(f"## tq {job['id']} {job['name']}: started")
            times, verdicts = sched.log_metrics(text[max(k, 0):])
        except OSError:
            times, verdicts = {}, {}
        job["fail_lines"] = verdicts.get("FAIL", 0)             # exit code 0 with FAIL lines: done, not passed
        # a record of p2_timing.jl: seconds per stage, ratio to GAMS
        if job.get("record") and job["state"] == DONE and sched.timed({**job, "verdicts": verdicts}):
            rtimes, ratios, model = sched.record_metrics(Path(job["record"]))
            times.update(rtimes)
            if ratios and model:
                job["ratios"] = ratios
                gaps = sched.read_json(self.q.dir / "gaps.json") or {}
                entry = {"ratios": ratios, "commit": job.get("commit"), "date": stamp(now), "job": job["name"],
                         "data": sched.record_data_mode(Path(job["record"]))}
                gaps[model] = sched.gap_entry(gaps.get(model), entry)
                sched.write_json(self.q.dir / "gaps.json", gaps)
        sched.record_history(self.hist, job, verdicts)
        self.q.save_history(self.hist)
        with open(self.q.dir / "results.jsonl", "a", encoding="utf-8") as f:
            f.write(json.dumps(sched.result_line(job, times, verdicts)) + "\n")
        self._ledger_clear(job)
        for ext in ("exit", "req", "grant", "rel"):
            for p in ((self.q.jobs if ext == "exit" else self.q.gate) / f"{job['id']}.{ext}",):
                try:
                    p.unlink()
                except OSError:
                    pass
        self.q.save(job)
        self.rt.pop(job["id"], None)
        p = self.procs.pop(job["id"], None)
        if p is not None:
            try:
                p.wait(timeout=5)
            except subprocess.TimeoutExpired:
                pass
        self.say(f"{stamp(now)} {job['state']:<8} {job['name']} in {job['wall_s'] / 60:.1f} min (exit {code}"
                 + (f", {job['fail_lines']} FAIL lines)" if job["fail_lines"] else ")"))
        if job["state"] == FAILED or (job["state"] == DONE and not sched.passed(job)):
            for j in sched.after_failure(job, jobs):
                j["state"], j["note"], j["ended"] = CANCELLED, f"{job['name']} did not pass", now
                self.q.save(j)
                self.say(f"{stamp(now)} cancelled {j['name']}: {job['name']} did not pass")

    def _start(self, job: dict, now: float) -> None:
        job.update(state=RUNNING, started=now, phase="start", charge=sched.start_charge(job),
                   waited_s=round(now - job["submitted"], 1), phases=[], busy_at_start=round(self.busy, 1))
        env = dict(os.environ)
        env.update({k: str(v) for k, v in (job.get("env") or {}).items()})
        env[sched.JOB_ENV], env[sched.GATE_ENV] = job["id"], str(self.q.gate)
        env["TIMESJL_POOL_MARKERS"] = "1"
        if not job.get("self_pooled"):
            env["TIMESJL_THREADS"] = str(job["threads"])
        self.q.save(job)                                    # the job's process reads it
        flags = 0x00000200 | 0x08000000 if sys.platform == "win32" else 0     # its own process group, no window
        p = subprocess.Popen([sys.executable, str(HERE / "tq.py"), "_run", str(self.q.dir), job["id"]], env=env,
                             stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                             creationflags=flags, start_new_session=sys.platform != "win32")
        job["pid"] = p.pid
        self.procs[job["id"]] = p
        self.q.save(job)
        self._ledger_write(job)
        self.say(f"{stamp(now)} started  {job['name']} ({job['id']}; {job['charge']} of {job['threads']} threads, "
                 f"{sched.job_ram(job, self.hist):.0f} GB)")

    # -- one look

    def tick(self, now: float | None = None) -> dict:
        busy = (cpus_busy(1.0) or 0.0) if self.measure else 0.0
        mem = ram_gb() if self.measure else None
        now = time.time() if now is None else now
        self.busy = busy
        with self.q.lock():
            jobs = self.q.load()
            self.hist = self.q.history()
            for j in [j for j in jobs if j["state"] == RUNNING]:
                before = json.dumps(j, sort_keys=True)
                if j["id"] in self.procs:
                    self.procs[j["id"]].poll()
                done = sched.read_json(self.q.jobs / f"{j['id']}.exit")
                if done is None and not pid_alive(int(j.get("pid", 0))):
                    time.sleep(0.2)
                    done = sched.read_json(self.q.jobs / f"{j['id']}.exit") or {"code": None}
                if j.get("cancel") and done is None:
                    kill_tree(int(j["pid"]))
                    self._finish(j, None, now, jobs, CANCELLED)
                elif done is not None:
                    self._finish(j, done.get("code"), now, jobs)
                else:
                    self._measure(j, now)
                    self._markers(j, now)
                    self._recharge(j, now)
                    if json.dumps(j, sort_keys=True) != before:
                        self.q.save(j)
            jobs = [j for j in jobs if j["state"] in OPEN_STATES]
            running = [j for j in jobs if j["state"] == RUNNING]
            m = self.machine(running, busy, mem)
            for j in sorted(running, key=lambda j: sched.sort_key(j, now, self.hist, self.cfg)):
                before = (j.get("charge"), j.get("phase"), j.get("waiting_gate"))
                self._gate(j, m, now)
                if (j.get("charge"), j.get("phase"), j.get("waiting_gate")) != before:
                    self.q.save(j)
            for j in running:
                self._ledger_write(j)
            stop = (self.q.dir / "STOP").exists()
            starts, why, booked = ([], {}, None) if stop else sched.plan(jobs, m, now, self.hist, self.cfg)
            for j in starts:
                self._start(j, now)
            order = sorted((j for j in jobs if j["state"] in (WAITING, HELD)), key=lambda j: sched.sort_key(j, now, self.hist, self.cfg))
            status = {
                "time": stamp(now), "heartbeat": now, "pid": os.getpid(), "stopping": stop,
                "threads": {"cap": m.cap, "charged": m.used, "promised": m.promised, "busy_measured": round(busy, 1)},
                "ram_gb": {"total": round(m.ram_total), "expected": round(m.ram_reserved), "free_after_running": round(m.ram_avail)},
                "others_in_ledger": m.others,
                "running": [{"id": j["id"], "name": j["name"], "phase": j.get("phase"), "charge": j.get("charge"),
                             "threads": j["threads"], "cpus": round(self.rt.get(j["id"], {}).get("rate") or 0.0, 1),
                             "ram_gb": round(self.rt.get(j["id"], {}).get("ram", 0.0), 1),
                             "min": round((now - j["started"]) / 60, 1), "gate": bool(j.get("waiting_gate"))}
                            for j in jobs if j["state"] == RUNNING],
                "waiting": [{"id": j["id"], "name": j["name"], "priority": j.get("priority"), "state": j["state"],
                             "why": why.get(j["id"], j["state"])} for j in order],
                "booked": booked}
            sched.write_json(self.q.dir / "status.json", status)
        self.last_status = status
        return status

    def serve(self) -> int:
        d = sched.read_json(self.q.dir / "daemon.json")
        if d and d.get("pid") != os.getpid() and pid_alive(int(d.get("pid", 0))):
            self.say(f"a scheduler is running already (process {d['pid']}) on {self.q.dir}")
            return 2
        sched.write_json(self.q.dir / "daemon.json", {"pid": os.getpid(), "started": stamp()})
        try:
            (self.q.dir / "STOP").unlink()
        except OSError:
            pass
        self.say(f"TIMES job scheduler on {self.q.dir}: {self.cfg.pool} threads, {self.cfg.keep_free} kept free. "
                 f"Ctrl+C or `tq stop` ends it; running jobs go on.")
        try:
            while True:
                try:
                    st = self.tick()
                except KeyboardInterrupt:
                    raise
                except Exception as e:                      # a lock held too long, a file in use: look again
                    self.say(f"{stamp()} this look failed ({type(e).__name__}: {e}); looking again")
                    time.sleep(self.cfg.tick_s)
                    continue
                if st["stopping"]:
                    self.say("stopped: no new job starts; running jobs go on and are found again by the next `tq serve`")
                    return 0
                time.sleep(max(0.0, self.cfg.tick_s - 1.0))
        except KeyboardInterrupt:
            self.say("interrupted: running jobs go on and are found again by the next `tq serve`")
            return 0
        finally:
            try:
                (self.q.dir / "daemon.json").unlink()
            except OSError:
                pass


# ---------------------------------------------------------------- the commands

def alive(q: Queue, within_s: float = 120.0) -> bool:
    """A scheduler looked at the queue in the last ``within_s`` seconds."""
    st = sched.read_json(q.dir / "status.json") or {}
    return time.time() - float(st.get("heartbeat", 0)) < within_s and not st.get("stopping")


def wait_for(q: Queue, ids: set[str], poll_s: float = 15.0, timeout_s: float | None = None) -> list[dict] | None:
    """Wait until the jobs with these ids are over; returns them, or None after ``timeout_s``."""
    t0 = time.time()
    while {j["id"] for j in q.load()} & ids:
        if timeout_s and time.time() - t0 > timeout_s:
            return None
        time.sleep(poll_s)
    return [j for j in q.load(done=True) if j["id"] in ids]


def wait_job(q: Queue, job_id: str, start_timeout_s: float | None = None, poll_s: float = 30.0) -> tuple[str, object]:
    """Wait for one job, without waiting for ever: its state and exit code when it is over. If it has not
    started within ``start_timeout_s``, or the scheduler is gone while it waits, it is cancelled:
    ("cancelled", None). If the scheduler is gone while it runs, its exit code is read from the job's own
    process when that ends: ("done" or "failed", code)."""
    t0 = time.time()
    while True:
        j = sched.read_json(q.done / f"{job_id}.json")
        if j is not None:
            return j["state"], j.get("exit")
        j = sched.read_json(q.jobs / f"{job_id}.json")
        if j is None:
            time.sleep(0.5)                                  # being moved to done/
            if sched.read_json(q.done / f"{job_id}.json") is None and sched.read_json(q.jobs / f"{job_id}.json") is None:
                return CANCELLED, None
            continue
        if j["state"] in (WAITING, HELD):
            late = start_timeout_s is not None and time.time() - t0 > start_timeout_s
            if late or not alive(q, 600.0):
                with q.lock():
                    j = sched.read_json(q.jobs / f"{job_id}.json")
                    if j is not None and j["state"] in (WAITING, HELD):
                        j.update(state=CANCELLED, ended=time.time(),
                                 note="not started in time" if late else "no scheduler is running")
                        q.save(j)
                        return CANCELLED, None
        elif j["state"] == RUNNING and not alive(q, 600.0):
            done = sched.read_json(q.jobs / f"{job_id}.exit")
            if done is not None:
                return (DONE if done.get("code") == 0 else FAILED), done.get("code")
            if not pid_alive(int(j.get("pid", 0))):
                return FAILED, None
        time.sleep(poll_s)


EXIT_REFUSED = 3                 # tq add: a job (or an entry of a job file) was refused; the other entries were added


class Refused(Exception):
    """``tq add`` does not queue the same proof twice: ``twin`` is open with the key of ``job`` on its commit."""

    def __init__(self, job: dict, twin: dict):
        self.job, self.twin = job, twin
        super().__init__(f"refused {job['name']}: the job {twin['id']} ({twin['state']}) is in the queue already with the key "
                         f"\"{job['key']}\" on the commit {str(job['commit'])[:7]}. Wait for it (tq wait {twin['id']}), take it out "
                         f"(tq cancel {twin['id']}), or add this one all the same with --again.")


def full_commit(commit: str, repo: Path | str) -> str:
    """The full id of a commit given as a short id or as a name (``HEAD``, a branch, a tag), read in the
    checkout ``repo`` at this moment; as given when git cannot tell (no such checkout, or no such commit
    in it). A name moves with its branch, so two jobs on ``HEAD`` can be on different commits: the queue
    keeps the id, which says what code a job runs on."""
    try:
        p = subprocess.run(["git", "-C", str(repo), "rev-parse", "--verify", "--quiet", f"{commit}^{{commit}}"],
                           capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return commit
    out = p.stdout.strip()
    return out if p.returncode == 0 and out else commit


def add_job(q: Queue, spec: dict, repo: Path | None = None, again: bool = False) -> dict:
    """Put one job in the queue (under the lock). A job whose stages did not change is kept as skipped.

    Raises ``Refused``, and adds nothing, while another job with its key on its commit is open (waiting, held
    or running): the same proof on the same code. ``always`` does not change that (it is about skipping
    unchanged code, and every job of the night has it); ``again`` does, given here or as ``"again": true``
    in the spec (an entry of a job file). A job with no commit is never refused."""
    now = time.time()
    spec = dict(spec)
    again = bool(spec.pop("again", False)) or again
    name, cmd = spec.pop("name"), spec.pop("cmd")
    for k in ("deadline", "not_before"):
        if isinstance(spec.get(k), str):
            spec[k] = sched.parse_when(spec[k], now)
    if spec.get("est_min") is not None:
        spec["est_s"] = float(spec.pop("est_min")) * 60
    spec.pop("est_min", None)
    if spec.get("model") and "threads" not in spec:
        import pool_run
        spec["threads"] = pool_run.suite_threads(spec["model"])
    job = sched.new_job(name, cmd, **spec)
    twin = None if again else sched.open_twin(job, q.load())
    if twin is not None:
        raise Refused(job, twin)
    hist = q.history()
    job["id"] = q.next_id(name)
    job["failed_before"] = (hist.get(job["key"]) or {}).get("last_state") == FAILED
    if not job.get("gap"):
        job["gap"] = sched.gap_for(job, sched.read_json(q.dir / "gaps.json") or {})
    if repo is not None and not job.get("repo"):
        job["repo"] = str(repo)
    why = sched.unchanged_since(job, hist, repo or sched.REPO)
    if why:
        job.update(state=SKIPPED, note=why, ended=now)
    q.save(job)
    return job


def match(jobs: list[dict], patterns: list[str], group: str | None = None) -> list[dict]:
    out = []
    for j in jobs:
        if group is not None and j.get("group") != group:
            continue
        if patterns and not any(fnmatch.fnmatch(j["name"].lower(), p.lower()) or fnmatch.fnmatch(j["id"].lower(), p.lower())
                                for p in patterns):
            continue
        out.append(j)
    return out


def cmd_add(a, cmd: list[str]) -> int:
    q = Queue(a.queue).init()
    if a.file:
        specs = json.loads(Path(a.file).read_text(encoding="utf-8-sig"))
    else:
        if not a.name or not cmd:
            print("tq add: give --name and the command after `--`, or --file", file=sys.stderr)
            return 2
        specs = [{k: v for k, v in {
            "name": a.name, "cmd": cmd, "key": a.key, "priority": a.priority, "rung": a.rung, "kind": a.kind, "gap": a.gap,
            "threads": a.threads, "gate": a.gate, "fixed": a.fixed, "exclusive": a.exclusive, "self_pooled": a.self_pooled,
            "ram_gb": a.ram_gb, "est_min": a.est_min, "large": a.large, "after": a.after, "group": a.group, "ladder": a.ladder,
            "deadline": a.deadline, "not_before": a.not_before, "model": a.model, "stages": a.stages, "commit": a.commit,
            "always": a.always, "cwd": a.cwd, "log": a.log, "env": dict(e.split("=", 1) for e in a.env),
            "full_grant": a.full_grant, "record": a.record, "light": a.light, "bisectable": a.bisectable,
        }.items() if not (v is None or v is False or v == [] or v == {})}]
    ids: dict[tuple[str, str], str] = {}
    for s in specs:                              # --commit HEAD, a branch or a short id: the queue keeps the full id
        if s.get("commit"):
            k = (str(s["commit"]), str(s.get("repo") or a.repo or sched.REPO))
            if k not in ids:
                ids[k] = full_commit(*k)
            s["commit"] = ids[k]
    refused = 0
    with q.lock():
        for s in specs:
            try:
                j = add_job(q, s, Path(a.repo) if a.repo else None, again=a.again)
            except Refused as e:                 # the same proof on the same commit is open: say so, go on with the others
                refused += 1
                print(f"tq add: {e}", file=sys.stderr)
                continue
            print(f"{j['id']}  {j['state']}  {j['note']}".rstrip())
    if refused and a.file:
        print(f"tq add: {a.file}: {refused} of {len(specs)} jobs refused (named above), {len(specs) - refused} added",
              file=sys.stderr)
    return EXIT_REFUSED if refused else 0


def _change(a, states, fn) -> int:
    q = Queue(a.queue).init()
    with q.lock():
        jobs = q.load()
        hit = [j for j in match(jobs, a.pattern, getattr(a, "group", None)) if j["state"] in states]
        for j in hit:
            fn(j, jobs)
            q.save(j)
            print(f"{j['id']}  {j['name']}: {j['state']}, priority {j.get('priority')}")
    if not hit:
        print("no job matches")
    return 0


def cmd_prio(a) -> int:
    return _change(a, (WAITING, HELD), lambda j, jobs: j.update(priority=a.n, no_promote=False))


def cmd_top(a) -> int:
    def fn(j, jobs):
        others = [x.get("priority", 50) for x in jobs if x["state"] == WAITING and x["id"] != j["id"]]
        j.update(priority=(min(others) if others else j.get("priority", 50)) - 10, no_promote=False, protect_after_s=None)
    return _change(a, (WAITING, HELD), fn)


def cmd_bottom(a) -> int:
    def fn(j, jobs):
        others = [x.get("priority", 50) for x in jobs if x["state"] == WAITING and x["id"] != j["id"]]
        # behind every other job, and it stays there: no head of the queue for its size or its wait
        j.update(priority=(max(others) if others else j.get("priority", 50)) + 10, no_promote=True)
    return _change(a, (WAITING, HELD), fn)


def cmd_hold(a) -> int:
    return _change(a, (WAITING,), lambda j, jobs: j.update(state=HELD))


def cmd_release(a) -> int:
    return _change(a, (HELD,), lambda j, jobs: j.update(state=WAITING))


def cmd_cancel(a) -> int:
    def fn(j, jobs):
        if j["state"] == RUNNING:
            j["cancel"] = True                               # the scheduler stops it at its next look
        else:
            j.update(state=CANCELLED, ended=time.time(), note="cancelled by hand")
    return _change(a, (WAITING, HELD) + ((RUNNING,) if a.running else ()), fn)


def cmd_list(a) -> int:
    q = Queue(a.queue).init()
    st = sched.read_json(q.dir / "status.json") or {}
    alive = bool(st) and time.time() - st.get("heartbeat", 0) < 120
    jobs = q.load()
    if a.json:
        print(json.dumps({"scheduler": "running" if alive else "not running", "status": st if alive else None,
                          "jobs": jobs + (q.load(done=True) if a.all else [])}, indent=1))
        return 0
    if alive:
        t, r = st["threads"], st["ram_gb"]
        print(f"scheduler running (looked {st['time']}): {t['charged']:.0f} of {t['cap']} threads charged, {t['busy_measured']:.0f} CPUs busy; "
              f"RAM {r['expected']} of {r['total']} GB expected in use; {st['others_in_ledger']} runs outside the queue in the ledger")
    else:
        print(f"scheduler NOT running on {q.dir} (start it: python {HERE / 'tq.py'} serve)")
    live = {x["id"]: x for x in st.get("running", [])} if alive else {}
    why = {x["id"]: x["why"] for x in st.get("waiting", [])} if alive else {}
    hist = q.history()
    run = [j for j in jobs if j["state"] == RUNNING]
    if run:
        print("\nrunning:")
        for j in sorted(run, key=lambda j: j["started"]):
            x = live.get(j["id"], {})
            print(f"  {j['id'][:6]} {j['name']:<44} {j.get('phase', ''):<13} charged {j.get('charge', '?'):>2} of {j['threads']:>2}, "
                  f"using {x.get('cpus', 0):>4} CPUs, {x.get('ram_gb', 0):>5} GB, {(time.time() - j['started']) / 60:>6.0f} min"
                  + ("  (waits at the solve gate)" if j.get("waiting_gate") else ""))
    wait = sorted((j for j in jobs if j["state"] in (WAITING, HELD)), key=lambda j: sched.sort_key(j, time.time(), hist, Cfg()))
    if wait:
        print("\nwaiting, in order:")
        for j in wait:
            est = sched.job_est(j, hist)
            print(f"  {j['id'][:6]} {j['name']:<44} prio {j.get('priority', 50):>3} rung {j.get('rung', 2)} "
                  f"{j['threads']:>2} thr {sched.job_ram(j, hist):>4.0f} GB {'~%3.0f min' % (est / 60) if est else '   ? min'}  "
                  f"{why.get(j['id'], j['state'] if j['state'] == HELD else '')}")
    if alive and st.get("booked"):
        b = st["booked"]
        print(f"\nbooked: {b['name']} " + (f"for about {stamp(b['at'])[11:16]}" if b.get("at") else "(the room is held by runs outside the queue)"))
    if a.all:
        print("\nover (the last 40):")
        for j in sorted(q.load(done=True), key=lambda j: j.get("ended") or 0)[-40:]:
            print(f"  {j['id'][:6]} {j['name']:<44} {j['state']:<9} {('%.1f min' % (j['wall_s'] / 60)) if j.get('wall_s') else '':<10} {j.get('note', '')}")
    if not run and not wait:
        print("the queue is empty")
    return 0


def cmd_wait(a) -> int:
    q = Queue(a.queue).init()
    ids = {j["id"] for j in match(q.load(), a.pattern, a.group)}
    ids |= {j["id"] for j in match(q.load(done=True), a.pattern, a.group)} if a.group else set()
    over = wait_for(q, ids, a.poll_s, a.timeout_hours * 3600 if a.timeout_hours else None)
    if over is None:
        print(f"{len({j['id'] for j in q.load()} & ids)} jobs still open after {a.timeout_hours} h")
        return 3
    bad = [j for j in over if j["state"] in (FAILED, CANCELLED)]
    for j in bad:
        print(f"{j['id']}  {j['name']}: {j['state']} (exit {j.get('exit')}) {j.get('note', '')}")
    return 1 if bad else 0


def cmd_report(a) -> int:
    q = Queue(a.queue).init()
    results = []
    try:
        for ln in (q.dir / "results.jsonl").read_text(encoding="utf-8").splitlines():
            if ln.strip():
                results.append(json.loads(ln))
    except OSError:
        pass
    r = sched.report(results, noise=a.noise, top=a.top)
    r["gams"] = sched.read_json(q.dir / "gaps.json") or {}
    r["bisect"] = sched.bisect_table(results, noise=a.noise)
    if a.bisect:              # only slowdowns clear of the noise: each costs the job again on up to --most commits
        r["queued"] = queue_bisects(q, [x for x in r["slower"] if x["change"] >= a.bisect_over], results, most=a.most)
    if a.json:
        print(json.dumps(r, indent=1))
        return 0
    print(f"{len(results)} finished jobs in {q.dir / 'results.jsonl'}")
    print("\nwhere the time goes (latest run of each job):")
    for x in r["hot"]:
        print(f"  {x['s']:>8.1f} s  {x['job']}: {x['what']}  ({(x['commit'] or '?')[:7]})")
    for title, rows in (("slower than on the commit before", r["slower"]), ("faster than on the commit before", r["faster"])):
        print(f"\n{title} (by more than {a.noise:.0%}):" + ("" if rows else " none"))
        for x in rows:
            print(f"  {x['change']:+.0%}  {x['was_s']:.1f} -> {x['now_s']:.1f} s  {x['job']}: {x['what']}  ({(x['from'] or '?')[:7]} -> {(x['to'] or '?')[:7]})")
    print("\nnot passing:" + ("" if r["failing"] else " none"))
    for x in r["failing"]:
        print(f"  {x['job']}: {x['state']}, exit {x['exit']}, {x['fail']} FAIL lines  ({(x['commit'] or '?')[:7]})")
    print("\nTIMES.jl / GAMS per stage (the last timing record of each model, --data all where there is one; "
          "the target is 5 or less):" + ("" if r["gams"] else " none yet"))
    for model, g in sorted(r["gams"].items(), key=lambda kv: -max(kv[1]["ratios"].values(), default=0)):
        print(f"  {model}: " + ", ".join(f"{s} {v}" for s, v in g["ratios"].items())
              + f"  ({(g.get('commit') or '?')[:7]}, {g.get('date', '')[:10]}" + (f", data {g['data']}" if g.get("data") else "") + ")")
    if r["modes"]:
        print("\nthe data modes of each timing (all: the headline, every set and parameter held before the timer; "
              "used and lazy beside it; the last whole run of each):")
    for t in r["modes"]:
        print(f"  {t['timing']}")
        for x in t["rows"]:
            times = ", ".join(f"{w} {v:.1f} s" for w, v in x["times"].items()) or "no times"
            ratios = (" | to GAMS: " + ", ".join(f"{k} {v}" for k, v in x["ratios"].items())) if x["ratios"] else ""
            print(f"    {x['data']:<5}{' (headline)' if x['data'] == 'all' else '           '}  {times}{ratios}  "
                  f"({(x['commit'] or '?')[:7]}{'' if x['state'] == DONE else ', ' + str(x['state'])})")
    if r["bisect"]:
        print("\nwhich commit made it slower:")
    for b in r["bisect"]:
        line = "  ".join(f"{x['commit'][:7]} {'%.1f s' % x['s'] if x['s'] is not None else '...'}" for x in b["rows"])
        verdict = (f"first slower on {b['first_slower'][:7]}" if b["first_slower"] else "not slower on any commit run") + \
                  (f"; {b['open']} runs still to come" if b["open"] else "")
        print(f"  {b['job']}: {b['what']}\n      {line}\n      {verdict}")
        note = sched.bound_note(b.get("bound"), b.get("left_out") or 0, b.get("need"), b.get("first_slower"))
        if note:
            print(f"      {note}")
    for line in r.get("queued", []):
        print(line)
    return 0


def find_job(q: Queue, key: str) -> dict | None:
    """The last finished job kept under ``key``."""
    hit = [j for j in q.load(done=True) if j.get("key") == key and not j.get("bisect")]
    return max(hit, key=lambda j: j.get("ended") or 0) if hit else None


def bisect_specs(q: Queue, job: dict, what: str, a: str, z: str, most: int = 8) -> tuple[list[dict], str]:
    """The jobs that run ``job`` again on the commits between ``a`` and ``z``; and why there are none, or what was
    left out. Each commit is asked whether it can run the job's command as the job ran (``sched.cmd_at``: a timing
    with ``--data`` runs only where that commit's scripts/p2_timing.jl takes ``--data``); the commits that cannot
    are left out before the ``most`` are chosen, and the line then starts at the first that can (``bound``)."""
    repo = job.get("repo")
    if not job.get("bisectable") or job.get("self_pooled"):
        # a job run again on an older commit must write nothing but its log (and its timing record): asked for per job
        return [], f"{job['key']}: not marked as safe to run on another commit (tq add --bisectable)"
    if not repo:
        return [], f"{job['key']}: its checkout is not recorded (tq add --repo), so it cannot be run on another commit"
    a, z = full_commit(a, repo), full_commit(z, repo)        # a short id or a name (tq bisect): the ids of the line
    line, _ = sched.commits_between(Path(repo), a, z, 0)
    if not line:
        return [], f"{job['key']}: git does not give the commits between {a[:7]} and {z[:7]} in {repo}"
    runs, left = {}, []
    for c in [a, *line]:
        cmd, why = sched.cmd_at(job["cmd"], repo, c)
        if cmd is None:
            left.append((c, why))
        else:
            runs[c] = cmd
    if z not in runs:
        return [], f"{job['key']}: " + next((w for c, w in left if c == z), f"{z[:7]} is not in the line") + \
                   ": the job cannot run there as it ran"
    order = [c for c in line if c in runs]
    bound = None if a in runs else order[0]
    need = (f"{sched.DATA_OPTION} in {sched.P2_TIMING}" if sched.option_value(job["cmd"], sched.DATA_OPTION) is not None
            else sched.P2_TIMING)
    note = sched.bound_note(bound, len(left), need)
    inner = sched.spread_evenly([c for c in order if c != z], most)     # the first that can run it is always among them
    if not inner:
        return [], f"{job['key']}: " + (note if left else f"{z[:7]} is the only commit after {a[:7]}: it is the one")
    have = {(j.get("bisect") or {}).get("key") + "@" + (j.get("commit") or "") for j in q.load() + q.load(done=True) if j.get("bisect")}
    bis = {"key": job["key"], "what": what, "from": a, "to": z, "order": order}
    if left:                                     # old records have none of these: bisect_table reads them as nothing left out
        bis.update(bound=bound, left_out=len(left), need=need)
    specs = []
    for c in inner:
        if f"{job['key']}@{c}" in have:
            continue
        spec = {k: job[k] for k in ("threads", "gate", "fixed", "full_grant", "self_pooled", "ram_gb", "ram_guess_gb", "model",
                                    "stages", "rung", "kind", "env", "repo") if job.get(k) not in (None, [], {}, False)}
        cmd = runs[c]
        if job.get("record"):                    # its own timing record: the original's is not written over
            rec = str(q.dir / "records" / f"bisect-{job['key']}-{c[:12]}.json")
            cmd = [rec if x == job["record"] else x for x in cmd]
            spec["record"] = rec
        # behind the day's work, and it stays there (no head of the queue for its size)
        spec.update(name=f"bisect-{job['key']}-{c[:7]}", key=f"bisect:{job['key']}", commit=c, always=True, priority=80,
                    no_promote=True, group=f"bisect-{job['key']}", bisect=dict(bis),
                    cmd=[sys.executable, str(HERE / "tq.py"), "--queue", str(q.dir), "_at", repo, c, "--", *cmd])
        specs.append(spec)
    why = "" if specs else f"{job['key']}: the commits between {a[:7]} and {z[:7]} are queued or run already"
    return specs, "; ".join(x for x in (why, f"{job['key']}: {note}" if note else "") if x)


def queue_bisects(q: Queue, slower: list[dict], results: list[dict], most: int = 8) -> list[str]:
    """For each slowdown of ``tq report``: queue the job on the commits between. Returns what was done, as lines."""
    said = []
    with q.lock():
        for x in slower:
            if not x.get("from") or not x.get("to"):
                continue
            job = find_job(q, x["job"])
            if job is None:
                said.append(f"  {x['job']}: no finished job to run again")
                continue
            specs, why = bisect_specs(q, job, x["what"], x["from"], x["to"], most)
            for s in specs:
                j = add_job(q, s, again=True)    # bisect_specs left out the commits queued or run already
                said.append(f"  queued {j['id']} ({x['what']})")
            if why:
                said.append("  " + why)
    return ["\nruns to find the commit:"] + said if said else []


def cmd_bisect(a) -> int:
    q = Queue(a.queue).init()
    with q.lock():
        job = find_job(q, a.key)
        if job is None:
            print(f"no finished job with the key {a.key}")
            return 1
        specs, why = bisect_specs(q, job, a.what, a.from_, a.to, a.most)
        for s in specs:
            print(add_job(q, s, again=True)["id"])           # bisect_specs left out the commits queued or run already
    if why:
        print(why)
    return 0


def cmd_spread(a) -> int:
    q = Queue(a.queue).init()
    results = []
    try:
        results = [json.loads(ln) for ln in (q.dir / "results.jsonl").read_text(encoding="utf-8").splitlines() if ln.strip()]
    except OSError:
        pass
    rows = sched.spread(results, a.pattern)
    if a.json:
        print(json.dumps(rows, indent=1))
        return 0
    print("how much each time varies over repeated runs on one commit (spread: most less least, over the median):" + ("" if rows else " no job has run twice on one commit"))
    for x in rows:
        print(f"  {x['spread']:>6.1%}  n={x['n']:<2} {x['min_s']:.1f} / {x['median_s']:.1f} / {x['max_s']:.1f} s  "
              f"{x['job']}: {x['what']}  ({(x['commit'] or '?')[:7]}; {x['busy_cpus']:.0f} CPUs busy at the start)")
    if rows:
        print(f"the largest spread is {max(x['spread'] for x in rows):.1%}: a slowdown below it is not told from noise "
              f"(tq report --noise)")
    return 0


def run_at(queue_dir: Path, repo: str, commit: str, cmd: list[str]) -> int:
    """Run ``cmd`` on another commit: in a worktree of ``repo`` at ``commit`` (under the queue's ``wt/``), with
    the paths of ``repo`` in the command pointing into it; a Julia test environment there is set up first. The
    worktree is removed at the end."""
    wt = Path(queue_dir) / "wt" / f"{commit[:12]}-{os.getpid()}"
    wt.parent.mkdir(parents=True, exist_ok=True)
    p = subprocess.run(["git", "-C", repo, "worktree", "add", "--detach", str(wt), commit])
    if p.returncode != 0:
        return p.returncode or 1
    try:
        cmd = [sched.repoint(x, str(Path(repo)), str(wt)) for x in cmd]
        if (wt / "test" / "Project.toml").exists() and shutil.which("julia"):
            print(f"## tq _at {commit[:7]}: setting up {wt / 'test'}", flush=True)
            subprocess.run(["julia", f"--project={wt / 'test'}", "-e", "using Pkg; Pkg.resolve(); Pkg.instantiate()"])
        print(f"## tq _at {commit[:7]}: {' '.join(cmd)}", flush=True)
        exe = shutil.which(cmd[0])
        if exe is None:
            print(f"## tq _at: no program {cmd[0]}", flush=True)
            return 127
        return subprocess.run([exe, *cmd[1:]], cwd=str(wt)).returncode
    finally:
        subprocess.run(["git", "-C", repo, "worktree", "remove", "--force", str(wt)], capture_output=True)


def cmd_alive(a) -> int:
    q = Queue(a.queue)
    ok = alive(q)
    print(f"a scheduler is running on {q.dir}" if ok else f"no scheduler is running on {q.dir}")
    return 0 if ok else 1


def cmd_stop(a) -> int:
    q = Queue(a.queue).init()
    (q.dir / "STOP").write_text(stamp())
    print("the scheduler ends after its next look; running jobs go on")
    return 0


def cmd_serve(a) -> int:
    cfg = Cfg(pool=a.pool, keep_free=a.keep_free, tick_s=a.tick, overbook=a.overbook, protect_after_s=a.protect_hours * 3600)
    return Daemon(Queue(a.queue), cfg, slot_dir=a.slot_dir, measure=not a.no_measure).serve()


def main(argv=None) -> int:
    argv = list(sys.argv[1:] if argv is None else argv)
    if argv[:1] == ["_run"]:
        return run_job(argv[1], argv[2])
    if "_at" in argv and "--" in argv and argv.index("_at") < argv.index("--"):      # tq [--queue Q] _at REPO COMMIT -- cmd
        k, d = argv.index("_at"), argv.index("--")
        qd = Path(argv[argv.index("--queue") + 1]) if "--queue" in argv[:k] else sched.default_queue_dir()
        return run_at(qd, argv[k + 1], argv[k + 2], argv[d + 1:])
    cmd = []
    if "--" in argv:
        i = argv.index("--")
        argv, cmd = argv[:i], argv[i + 1:]
    p = argparse.ArgumentParser(prog="tq", description="The TIMES job scheduler's command (reference/python/sched.py).")
    p.add_argument("--queue", type=Path, default=None, help="the queue's folder (default: TIMESJL_QUEUE_DIR, or local/queue beside the repository)")
    sub = p.add_subparsers(dest="command", required=True)

    s = sub.add_parser("serve", help="run the queue")
    s.add_argument("--pool", type=int, default=sched.DEFAULT_POOL)
    s.add_argument("--keep-free", type=int, default=sched.DEFAULT_KEEP_FREE)
    s.add_argument("--overbook", type=float, default=Cfg.overbook)
    s.add_argument("--protect-hours", type=float, default=Cfg.protect_after_s / 3600)
    s.add_argument("--tick", type=float, default=Cfg.tick_s)
    s.add_argument("--slot-dir", type=Path, default=default_slot_dir(), help="the run pool's ledger (runlimits.py)")
    s.add_argument("--no-measure", action="store_true", help=argparse.SUPPRESS)
    s.set_defaults(fn=cmd_serve)

    s = sub.add_parser("add", help="put a job in the queue")
    s.add_argument("--file", default=None, help="a JSON list of jobs ({\"name\", \"cmd\", ...}: the fields of sched.new_job)")
    s.add_argument("--name")
    s.add_argument("--key", help="the name its history is kept under (default: --name)")
    s.add_argument("--priority", type=int, help="lower is sooner (default 50)")
    s.add_argument("--rung", type=int, help="0 the smallest model ... (default 2): cheapest proof first")
    s.add_argument("--kind", help="check (default), timing or profile")
    s.add_argument("--gap", type=float, help="how far from the target, e.g. the ratio to GAMS: largest first")
    s.add_argument("--threads", type=int, help="the most threads of its solve (default: the class of --model, or 12)")
    s.add_argument("--model", help="a model of reference/suite.toml")
    s.add_argument("--gate", action="store_true", help="the command asks for its threads when it solves (TIMES.pool_gate): charged 1 until then")
    s.add_argument("--fixed", action="store_true", help="a timing run: --threads from start to end")
    s.add_argument("--exclusive", action="store_true", help="the machine to itself (the quiet window)")
    s.add_argument("--full-grant", action="store_true", help="its solve waits for all its threads (a solve whose time is compared)")
    s.add_argument("--light", action="store_true", help="a run that leaves the CPUs alone (a solve on the GPU): a timing run does not wait for it")
    s.add_argument("--bisectable", action="store_true",
                   help="safe to run again on an older commit (tq report --bisect): it writes nothing but its log and its --record")
    s.add_argument("--record", help="a JSON record the command writes (scripts/p2_timing.jl --out): its times and ratios to GAMS are kept")
    s.add_argument("--self-pooled", action="store_true", help="the command reserves in the run pool itself (make_reference.py)")
    s.add_argument("--ram-gb", type=float)
    s.add_argument("--est-min", type=float, help="how long it is expected to run (default: as last time)")
    s.add_argument("--large", action="store_true")
    s.add_argument("--after", action="append", default=[], help="start after the job of this name is over (may repeat)")
    s.add_argument("--group")
    s.add_argument("--ladder", action="store_true", help="if it fails, the higher rungs of its --group are cancelled")
    s.add_argument("--deadline", help="HH:MM or 'YYYY-MM-DD HH:MM'")
    s.add_argument("--not-before", help="HH:MM or 'YYYY-MM-DD HH:MM'")
    s.add_argument("--stages", type=lambda v: [x for x in v.split(",") if x], help="e.g. dd,prep,coef,model,solve (reference/stages.toml)")
    s.add_argument("--commit", help="the commit the job runs on: an id, or a name such as HEAD (kept as the full id it has now)")
    s.add_argument("--repo", help="the checkout --commit is in (default: this one)")
    s.add_argument("--always", action="store_true", help="run it even if its stages did not change")
    s.add_argument("--again", action="store_true",
                   help="add it even if a job with the same key on the same commit is waiting, held or running (refused otherwise)")
    s.add_argument("--cwd")
    s.add_argument("--log")
    s.add_argument("--env", action="append", default=[], metavar="NAME=VALUE")
    s.set_defaults(fn=None)

    for name, fn, hlp in (("top", cmd_top, "before every other waiting job"), ("bottom", cmd_bottom, "behind every other waiting job"),
                          ("hold", cmd_hold, "do not start"), ("release", cmd_release, "may start again")):
        s = sub.add_parser(name, help=hlp)
        s.add_argument("pattern", nargs="+")
        s.add_argument("--group", help="only jobs of this group")
        s.set_defaults(fn=fn)
    s = sub.add_parser("prio", help="set the priority of waiting jobs")
    s.add_argument("pattern", nargs="+")
    s.add_argument("n", type=int)
    s.add_argument("--group", help="only jobs of this group")
    s.set_defaults(fn=cmd_prio)
    s = sub.add_parser("cancel", help="take jobs out of the queue")
    s.add_argument("pattern", nargs="+")
    s.add_argument("--group", help="only jobs of this group")
    s.add_argument("--running", action="store_true", help="also stop running jobs")
    s.set_defaults(fn=cmd_cancel)
    s = sub.add_parser("list", help="the queue")
    s.add_argument("--all", action="store_true")
    s.add_argument("--json", action="store_true")
    s.set_defaults(fn=cmd_list)
    s = sub.add_parser("wait", help="return when the jobs are over")
    s.add_argument("pattern", nargs="*")
    s.add_argument("--group")
    s.add_argument("--timeout-hours", type=float, default=0.0)
    s.add_argument("--poll-s", type=float, default=15.0)
    s.set_defaults(fn=cmd_wait)
    s = sub.add_parser("report", help="hot spots, the ratio to GAMS, regressions, failures")
    s.add_argument("--noise", type=float, default=0.10, help="a change below this share is not reported (default 0.10; see tq spread)")
    s.add_argument("--top", type=int, default=15)
    s.add_argument("--bisect", action="store_true", help="queue the runs that find the commit behind each slowdown")
    s.add_argument("--most", type=int, default=8, help="the most commits to run per slowdown (default 8)")
    s.add_argument("--bisect-over", type=float, default=0.25,
                   help="with --bisect: follow up only slowdowns of this share or more (default 0.25; tq bisect for any other)")
    s.add_argument("--json", action="store_true")
    s.set_defaults(fn=cmd_report)
    s = sub.add_parser("bisect", help="queue a finished job again on the commits between two")
    s.add_argument("key")
    s.add_argument("--from", dest="from_", required=True, metavar="COMMIT")
    s.add_argument("--to", required=True, metavar="COMMIT")
    s.add_argument("--what", default="whole job", help="the time to follow (default: the whole job)")
    s.add_argument("--most", type=int, default=8)
    s.set_defaults(fn=cmd_bisect)
    s = sub.add_parser("spread", help="how much each time varies over repeated runs (the noise)")
    s.add_argument("pattern", nargs="*")
    s.add_argument("--json", action="store_true")
    s.set_defaults(fn=cmd_spread)
    s = sub.add_parser("alive", help="exit code 0 if a scheduler is running on the queue")
    s.set_defaults(fn=cmd_alive)
    s = sub.add_parser("stop", help="end the scheduler; running jobs go on")
    s.set_defaults(fn=cmd_stop)

    a = p.parse_args(argv)
    if a.command == "add":
        return cmd_add(a, cmd)
    return a.fn(a)


if __name__ == "__main__":
    sys.exit(main())
