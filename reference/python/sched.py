"""The TIMES job scheduler: one queue for every TIMES.jl run on the workstation (James, 2 Dec 2026).

It replaces three mechanisms that did not know of each other: the run pool's fixed reservations
(runlimits.py, pool_run.py), the nightly batch's own loop (at most 4 jobs) and a worker pool for the
JRC solves. The command is ``tq`` (tq.py); this module holds the rules, so that they can be tested
without starting a process.

The rules (James, 2 Dec 2026, q1 to q8):

* **A job is charged for what its phase can use**, not for its class from start to end (q1, q2):
  1 thread while it loads, reads, preprocesses and generates; N threads for a solve, N chosen when
  the solve starts (the *solve gate*: the job asks, the scheduler grants); 2 after barrier; 1 for
  reporting. The class of a model (6 or 12, ``threads``) is the upper limit of N. What a solve is
  seen to use (CPU time of its process tree) lowers its charge while it runs, and is the limit of
  the next grant for that job (``history.json``).
* **A timing run keeps a fixed class** from its start to its end (``fixed``; q3), and may ask for
  the machine to itself (``exclusive``: the quiet window, q7). The queue's jobs are let to end first,
  but for the ``light`` ones (a solve on the GPU); runs outside the queue are waited for 2 hours.
  A solve whose time is compared with others' waits for all its threads (``full_grant``).
* **A GAMS run outside the queue** holds 1 thread while GAMS generates and has its class, or 2 for a
  GAMS/HiGHS solve (tq-q11), earmarked (runlimits.py): only a job of 1 thread that ends within 15
  minutes may start on earmarked threads.
* **What a finished job tells** is kept: its times per stage and commit, the ratio to GAMS per stage
  from a timing record (``record``; it sets ``gap`` for later jobs on the model), how much a timing
  varies (``spread``), and, for a slowdown, the job run again on the commits between
  (``bisect_table``).
* **Runs it does not own are counted as they are measured** (q4): the load and the free RAM of the
  machine, and the entries other programs keep in the run pool's ledger (make_reference.py, the
  cuOpt night).
* **No limit on the number of jobs.** A job starts when its threads and its RAM are free.
* **Order**: James's priority for the day first (``priority``, lower is sooner; given in tens); then
  the cheapest proof (``rung``: demo12 before OTUS9r before JRC); then a job that failed last time;
  then profiles before timings; then the largest gap to the target (``gap``); then the cheapest job.
  Waiting raises a job's priority (ageing), by 9 points at most: it never passes a job James put a
  whole lane ahead.
* **Large jobs do not starve** (q8): the first job that does not fit gets a booked start time, and a
  job behind it starts only if it ends before that time or leaves the booked room alone. A large
  job (``large``, or 100 GB and more) that has waited 2 hours, or whose deadline is near, goes to
  the head. While large jobs wait and none runs, the first of them is at the head. A job James
  sent to the back (``tq bottom``: ``no_promote``) is left where he put it.
* **A job whose code has not changed is skipped** in the daytime (q6): its stages
  (reference/stages.toml) against the files changed since its last pass. ``always`` runs it anyway
  (the night).
* **The same proof is not queued twice**: ``tq add`` refuses a job while another with its key on its
  commit is open (waiting, held or running; ``open_twin``). ``again`` adds it all the same.
* A change of order never stops a running job.

The queue is a folder of JSON files (``default_queue_dir``): ``jobs/`` (waiting and running),
``done/``, ``logs/``, ``gate/`` (the solve gate), ``history.json`` (what each job needed last
time), ``results.jsonl`` (one line per finished job: times, verdicts, the commit) and
``status.json`` (the scheduler's last look). It is changed only under the lock ``pool.lock``. On
James's workstation it is C:\\git\\esma\\local\\queue: it holds names and timings of models that
are not public, and never enters the repository.

Standard library only.
"""

from __future__ import annotations

import ctypes
import fnmatch
import json
import math
import os
import re
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, asdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

from runlimits import (AFTER_BARRIER_THREADS, DEFAULT_KEEP_FREE, DEFAULT_POOL, DEFAULT_RAM_GB,  # noqa: E402
                       DEFAULT_THREADS, _Lock)

REPO = HERE.parent.parent
QUEUE_ENV = "TIMESJL_QUEUE_DIR"
JOB_ENV = "TIMESJL_JOB_ID"            # set for a job: its id in the queue
GATE_ENV = "TIMESJL_GATE_DIR"         # set for a job: where it asks for its solve threads (TIMES.pool_gate)
WAITING, HELD, RUNNING = "waiting", "held", "running"
DONE, FAILED, CANCELLED, SKIPPED = "done", "failed", "cancelled", "skipped"
OPEN_STATES = (WAITING, HELD, RUNNING)
KIND_RANK = {"profile": 0, "timing": 1}       # a profile says where to change the code; then timings; then the rest
MARKER = re.compile(r"^\[timesjl-pool\] phase=([A-Za-z0-9_-]+)\s*$")


def default_queue_dir() -> Path:
    """TIMESJL_QUEUE_DIR; else ``local/queue`` beside the repository if ``local`` is there (James's
    workstation: the folder that is never committed or synced); else a folder in the temp directory."""
    v = os.environ.get(QUEUE_ENV, "").strip()
    if v:
        return Path(v)
    local = REPO.parent / "local"
    return local / "queue" if local.is_dir() else Path(tempfile.gettempdir()) / "timesjl-queue"


@dataclass
class Cfg:
    """The scheduler's settings (``tq serve`` options)."""
    pool: int = DEFAULT_POOL                 # logical CPUs
    keep_free: int = DEFAULT_KEEP_FREE       # CPUs kept free
    overbook: float = 1.5                    # threads promised to solves not yet started, as a share of the pool
    ram_share: float = 0.9                   # of the RAM, the most that jobs may be expected to need together
    large_ram_gb: float = 100.0              # a job of this size or more is large
    protect_after_s: float = 7200.0          # a large job that waited this long goes to the head (q8)
    age_per_hour: float = 5.0                # priority points a waiting job gains per hour ...
    age_max: float = 9.0                     # ... 9 at most: priorities ten apart stay in their order (`tq top`)
    short_s: float = 900.0                   # a job this short may start ahead of a booked job in any case
    default_est_s: float = 1800.0            # the length assumed, for the order, of a job never run
    deadline_margin_s: float = 600.0
    gate_patience_s: float = 600.0           # a solve that waited this long takes the threads there are
    quiet_cpus: float = 4.0                  # an exclusive job starts when fewer CPUs than this are busy
    quiet_patience_s: float = 7200.0         # ... or after this long at the head, once the queue's own jobs are over
    measure_after_s: float = 60.0            # a solve is charged its class for this long, then what it uses
    tick_s: float = 5.0


# ---------------------------------------------------------------- the queue's files

class Queue:
    """The queue folder. Every change is made under ``lock()``."""

    def __init__(self, folder: Path | None = None):
        self.dir = Path(folder) if folder else default_queue_dir()
        self.jobs, self.done, self.logs, self.gate = (self.dir / n for n in ("jobs", "done", "logs", "gate"))

    def init(self) -> "Queue":
        for d in (self.jobs, self.done, self.logs, self.gate):
            d.mkdir(parents=True, exist_ok=True)
        return self

    def lock(self) -> _Lock:
        return _Lock(self.dir)

    def next_id(self, name: str) -> str:
        seq = self.dir / "seq.txt"
        try:
            n = int(seq.read_text().strip()) + 1
        except (OSError, ValueError):
            n = 1
        seq.write_text(str(n))
        slug = re.sub(r"[^A-Za-z0-9_.-]+", "-", name).strip("-")[:60] or "job"
        return f"j{n:05d}-{slug}"

    def load(self, done: bool = False) -> list[dict]:
        out = []
        for p in sorted((self.done if done else self.jobs).glob("*.json")):
            j = read_json(p)
            if j is not None:
                out.append(j)
        return out

    def path(self, job: dict) -> Path:
        return (self.jobs if job["state"] in OPEN_STATES else self.done) / f"{job['id']}.json"

    def save(self, job: dict) -> None:
        """Write the job to ``jobs/`` or, once it is over, to ``done/``."""
        target = self.path(job)
        write_json(target, job)
        other = (self.done if target.parent == self.jobs else self.jobs) / target.name
        if other.exists():
            try:
                other.unlink()
            except OSError:
                pass

    def history(self) -> dict:
        return read_json(self.dir / "history.json") or {}

    def save_history(self, h: dict) -> None:
        write_json(self.dir / "history.json", h)


def read_json(path: Path):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return None


def write_json(path: Path, obj) -> None:
    """Whole or not at all. On Windows a file another program has open cannot be replaced: try again."""
    path = Path(path)
    tmp = path.with_name(path.name + f".{os.getpid()}.tmp")
    tmp.write_text(json.dumps(obj, indent=1), encoding="utf-8")
    for k in range(100):
        try:
            os.replace(tmp, path)
            return
        except OSError:
            if k == 99:
                raise
            time.sleep(0.05)


# ---------------------------------------------------------------- a job

def new_job(name: str, cmd: list[str], **kw) -> dict:
    """A job as it is kept in the queue. See the module text for what the fields mean."""
    job = {
        "id": "", "name": name, "key": kw.pop("key", None) or name, "cmd": list(cmd), "cwd": None, "env": {},
        "log": None, "state": WAITING, "priority": 50, "rung": 2, "kind": "check", "gap": 0.0,
        "threads": DEFAULT_THREADS, "gate": False, "fixed": False, "exclusive": False, "self_pooled": False,
        "ram_gb": None, "ram_guess_gb": None, "est_s": None, "large": False, "after": [], "group": None, "ladder": False,
        "deadline": None, "not_before": None, "model": None, "stages": [], "commit": None, "always": False,
        "failed_before": False, "no_promote": False, "protect_after_s": None, "submitted": time.time(), "note": "",
        "full_grant": False, "record": None, "repo": None, "bisect": None, "light": False, "bisectable": False,
    }
    unknown = set(kw) - set(job)
    if unknown:
        raise ValueError(f"job {name}: no field {', '.join(sorted(unknown))}")
    job.update(kw)
    job["threads"] = max(1, int(job["threads"]))
    return job


_COMMIT_ID = re.compile(r"[0-9a-f]{7,40}")


def same_commit(a: str | None, b: str | None) -> bool:
    """Whether two jobs' commits are the same: the same text, or a short and a full id of one commit (one is
    the start of the other, 7 characters at least). False when either job has no commit: it cannot be told
    what code such a job runs on."""
    if not a or not b:
        return False
    a, b = str(a).strip().lower(), str(b).strip().lower()
    if a == b:
        return True
    short, full = sorted((a, b), key=len)
    return bool(_COMMIT_ID.fullmatch(short) and _COMMIT_ID.fullmatch(full) and full.startswith(short))


def open_twin(job: dict, jobs: list[dict]) -> dict | None:
    """The job among ``jobs`` that is open (waiting, held or running) with the key of ``job`` on its commit:
    the same proof on the same code, already in the queue. None if there is none, and for a job with no
    commit. ``tq add`` refuses a job that has one (tq.py, ``add_job``)."""
    for j in jobs:
        if (j.get("state") in OPEN_STATES and j.get("id") != job.get("id") and (j.get("key") or j.get("name")) == job["key"]
                and same_commit(j.get("commit"), job.get("commit"))):
            return j
    return None


def job_ram(job: dict, hist: dict) -> float:
    """The RAM a job is expected to need: what was given (``ram_gb``); else its last peak and a tenth; else
    a guess given for a job never run (``ram_guess_gb``); else 16 GB."""
    if job.get("ram_gb") is not None:
        return float(job["ram_gb"])
    peak = (hist.get(job["key"]) or {}).get("peak_ram_gb")
    if peak:
        return round(float(peak) * 1.1 + 0.5, 1)
    return float(job["ram_guess_gb"]) if job.get("ram_guess_gb") is not None else DEFAULT_RAM_GB


def job_est(job: dict, hist: dict) -> float | None:
    """How long the job is expected to run, in seconds: what was given, else its last runs; None if unknown."""
    if job.get("est_s") is not None:
        return float(job["est_s"])
    return (hist.get(job["key"]) or {}).get("wall_s")


def solve_limit(job: dict, hist: dict) -> int:
    """The most threads a solve of this job is granted: its class, or less if its last solve used less (q2).
    A solve that used nine tenths of its grant is given twice as many next time, up to the class."""
    cap = int(job["threads"])
    h = hist.get(job["key"]) or {}
    used, granted = h.get("solve_cpus"), h.get("solve_grant")
    if not used or not granted:
        return cap
    if used >= 0.9 * granted:
        return min(cap, max(2, int(granted) * 2))
    return min(cap, max(2, math.ceil(used * 1.25)))


def is_large(job: dict, hist: dict, cfg: Cfg) -> bool:
    return bool(job.get("large")) or job_ram(job, hist) >= cfg.large_ram_gb


def start_charge(job: dict) -> int:
    """Threads a job is charged from its start: 1 if it asks at the solve gate; its class if it is a
    timing run or cannot ask; 0 if it keeps its own entry in the run pool's ledger."""
    if job.get("self_pooled"):
        return 0
    if job.get("fixed") or not job.get("gate"):
        return int(job["threads"])
    return 1


def promise(job: dict, hist: dict) -> int:
    """Threads the job will want at most while it runs (for the limit on promised threads)."""
    if job.get("self_pooled"):
        return 0
    return int(job["threads"]) if job.get("fixed") or not job.get("gate") else solve_limit(job, hist)


def parse_when(text: str | None, now: float) -> float | None:
    """``HH:MM`` (the next time the clock shows it), or an ISO date and time, as seconds since 1970."""
    if not text:
        return None
    if re.fullmatch(r"\d{1,2}:\d{2}", text):
        lt = time.localtime(now)
        h, m = (int(x) for x in text.split(":"))
        t = time.mktime((lt.tm_year, lt.tm_mon, lt.tm_mday, h, m, 0, 0, 0, -1))
        return t if t > now else t + 86400
    return time.mktime(time.strptime(text[:19].replace("T", " "), "%Y-%m-%d %H:%M:%S" if len(text) > 16 else "%Y-%m-%d %H:%M"))


# ---------------------------------------------------------------- the order and the plan

def protected(job: dict, now: float, hist: dict, cfg: Cfg) -> bool:
    """A job nothing may delay: a large job that waited ``protect_after_s`` (its own, or the scheduler's),
    or any job whose deadline less its length is near."""
    limit = job.get("protect_after_s")
    limit = cfg.protect_after_s if limit is None else limit
    if is_large(job, hist, cfg) and limit and not job.get("no_promote") and now - job["submitted"] >= limit:
        return True
    if job.get("exclusive"):            # the quiet window: the queue drains for it (its time: ``not_before``)
        return True
    if job.get("deadline"):
        est = job_est(job, hist) or cfg.default_est_s
        return now >= float(job["deadline"]) - est - cfg.deadline_margin_s
    return False


def sort_key(job: dict, now: float, hist: dict, cfg: Cfg) -> tuple:
    waited = max(0.0, now - job["submitted"])
    prot = protected(job, now, hist, cfg)
    est = job_est(job, hist) or cfg.default_est_s
    return (0 if prot else 1,
            -waited if prot else 0.0,
            job.get("priority", 50) - min(cfg.age_max, cfg.age_per_hour * waited / 3600.0),
            job.get("rung", 2),
            0 if job.get("failed_before") else 1,
            KIND_RANK.get(job.get("kind"), 2),
            -float(job.get("gap") or 0.0),
            est * max(1, promise(job, hist)),
            job["id"])


def eligible(job: dict, jobs: list[dict], now: float) -> str:
    """Empty if the job may start as far as the queue is concerned, else why not: it is held, its time
    has not come, or a job it comes after is still in the queue."""
    if job["state"] != WAITING:
        return job["state"]
    if job.get("not_before") and now < float(job["not_before"]):
        return "not before " + time.strftime("%H:%M", time.localtime(float(job["not_before"])))
    open_names = {j["name"] for j in jobs if j["state"] in OPEN_STATES and j["id"] != job["id"]}
    for a in job.get("after") or []:
        if a in open_names:
            return f"after {a}"
    return ""


@dataclass
class Machine:
    """What is free, as the scheduler sees it at one moment."""
    cap: int                     # threads of the pool less those kept free
    used: float                  # threads charged to running jobs, and held by others in the ledger
    promised: float              # threads running jobs may still ask for, beyond what they are charged
    free_measured: float         # CPUs idle as measured, less those kept free
    ram_total: float
    ram_reserved: float          # expected RAM of the running jobs, and of others in the ledger
    ram_avail: float             # RAM free as measured, less what running jobs are still expected to take
    others: int = 0              # runs in the ledger that are not the scheduler's
    busy: float = 0.0            # CPUs busy as measured
    exclusive_running: bool = False
    running: int = 0
    earmarked: float = 0.0       # threads GAMS runs outside the queue take when their solve starts (runlimits.py)
    heavy: int | None = None     # running jobs that disturb a timing run: all but the light ones (a solve on the GPU)


def fits(job: dict, m: Machine, hist: dict, cfg: Cfg, now: float | None = None) -> str:
    """Empty if the job can start now, else why not."""
    if m.exclusive_running:
        return "a timing run has the machine to itself"
    if job.get("exclusive"):
        heavy = m.running if m.heavy is None else m.heavy
        if heavy:
            return f"needs the machine to itself: {heavy} jobs of the queue run"
        since = max(float(job.get("not_before") or 0.0), job["submitted"])
        patient = now is None or now - since < cfg.quiet_patience_s
        if patient and m.others:                 # runs outside the queue may last days: it does not wait for ever
            return f"needs the machine to itself: {m.others} runs outside the queue"
        if patient and m.busy > cfg.quiet_cpus:
            return f"needs the machine to itself: {m.busy:.0f} CPUs busy"
    c, ram = start_charge(job), job_ram(job, hist)
    # threads earmarked by GAMS runs outside the queue are taken, but for a job of 1 thread that ends soon
    est = job_est(job, hist)
    borrows = c <= 1 and est is not None and est <= cfg.short_s
    taken = m.used + (0 if borrows else m.earmarked)
    if taken + c > m.cap:
        return f"{taken:.0f} of {m.cap} threads charged, {c} needed"
    if c > m.free_measured:
        return f"{m.busy:.0f} CPUs busy (measured), {c} needed"
    if m.running and m.used + m.promised + promise(job, hist) > cfg.overbook * m.cap:
        return f"{m.used + m.promised:.0f} threads promised to solves, {promise(job, hist)} more would pass {cfg.overbook * m.cap:.0f}"
    if m.ram_reserved + ram > cfg.ram_share * m.ram_total:
        return f"{m.ram_reserved:.0f} of {cfg.ram_share * m.ram_total:.0f} GB RAM expected in use, {ram:.0f} GB needed"
    if ram > m.ram_avail:
        return f"{max(m.ram_avail, 0):.0f} GB RAM free, {ram:.0f} GB needed"
    return ""


def _take(job: dict, m: Machine, hist: dict) -> None:
    c, ram = start_charge(job), job_ram(job, hist)
    m.used += c
    m.promised += max(0, promise(job, hist) - c)
    m.free_measured -= c
    m.ram_reserved += ram
    m.ram_avail -= ram
    m.running += 1
    if m.heavy is not None and not job.get("light"):
        m.heavy += 1
    m.exclusive_running = m.exclusive_running or bool(job.get("exclusive"))


def booking(head: dict, running: list[dict], m: Machine, now: float, hist: dict, cfg: Cfg):
    """When the job at the head will fit, from the expected ends of the running jobs: the time, and the
    threads and RAM left over then. (None, 0, 0) if their ends do not free enough: others hold the machine."""
    c, ram = start_charge(head), job_ram(head, hist)
    thr = min(m.cap - m.used, m.free_measured)
    mem = min(cfg.ram_share * m.ram_total - m.ram_reserved, m.ram_avail)
    ends = []
    for r in running:
        est = job_est(r, hist)
        elapsed = now - r.get("started", now)
        left = max(est - elapsed, 0.1 * est) if est else max(elapsed, 3600.0)     # no history: as long again, an hour at least
        ends.append((now + left, r))
    ends.sort(key=lambda e: e[0])
    if head.get("exclusive"):
        return (ends[-1][0] if ends else now), 0.0, 0.0
    for t, r in ends:
        thr += r.get("charge", start_charge(r))
        mem += job_ram(r, hist)
        if thr >= c and mem >= ram:
            return t, thr - c, mem - ram
    return None, 0.0, 0.0


def plan(jobs: list[dict], m: Machine, now: float, hist: dict, cfg: Cfg) -> tuple[list[dict], dict[str, str], dict | None]:
    """The jobs to start now, in order; why each of the others waits; and the booking of the first job that
    does not fit ({"id", "at", ...}). ``jobs`` are the open jobs; ``m`` is changed as jobs are taken."""
    running = [j for j in jobs if j["state"] == RUNNING]
    why: dict[str, str] = {}
    cand = []
    for j in jobs:
        if j["state"] == RUNNING:
            continue
        w = eligible(j, jobs, now)
        if w:
            why[j["id"]] = w
        else:
            cand.append(j)
    cand.sort(key=lambda j: sort_key(j, now, hist, cfg))
    # while large jobs wait and none runs, the first of them is at the head: small jobs cannot take every night
    if cand and not any(is_large(r, hist, cfg) for r in running):
        k = next((i for i, j in enumerate(cand) if is_large(j, hist, cfg) and not j.get("no_promote")), None)
        if k:
            cand.insert(0, cand.pop(k))
    starts, booked = [], None
    spare_thr = spare_ram = 0.0
    for j in cand:
        w = fits(j, m, hist, cfg, now)
        if w:
            why[j["id"]] = w
            if booked is None:                                    # the first job that does not fit is booked
                at, spare_thr, spare_ram = booking(j, running + starts, m, now, hist, cfg)
                booked = {"id": j["id"], "name": j["name"], "at": at, "why": w}
            continue
        if booked is not None:
            est = job_est(j, hist)
            c, ram = start_charge(j), job_ram(j, hist)
            in_time = est is not None and (est <= cfg.short_s or (booked["at"] is not None and now + est <= booked["at"]))
            beside = booked["at"] is not None and c <= spare_thr and ram <= spare_ram
            if not in_time and not beside:
                why[j["id"]] = f"would delay {booked['name']}"
                continue
            if not in_time:
                spare_thr -= c
                spare_ram -= ram
        _take(j, m, hist)
        starts.append(j)
    return starts, why, booked


def grant(want: int, limit: int, free: float, waited_s: float, cfg: Cfg, full: bool = False) -> int:
    """Threads for a solve that asks for ``want``: all of them if they are free; what is free if that is half
    or more; after ``gate_patience_s`` whatever is free, 1 at least; else 0: wait. ``free`` counts the 1 thread
    the job is charged already. ``full``: all of them or wait (a solve whose time is compared with others')."""
    want = max(1, min(int(want), int(limit)))
    free = int(math.floor(free))
    if free >= want:
        return want
    if full:
        return 0
    if free >= max(1, math.ceil(want / 2)):
        return free
    if waited_s >= cfg.gate_patience_s:
        return max(1, free)
    return 0


def after_failure(failed: dict, jobs: list[dict]) -> list[dict]:
    """The waiting jobs to cancel when ``failed`` did not pass: the higher rungs of its ladder (the same
    ``group``, ``ladder`` set). A change that fails on a small model is not run on the large ones."""
    if not failed.get("ladder") or not failed.get("group"):
        return []
    return [j for j in jobs if j["state"] in (WAITING, HELD) and j.get("group") == failed["group"]
            and j.get("ladder") and j.get("rung", 2) > failed.get("rung", 2)]


# ---------------------------------------------------------------- skip what cannot have changed (q6)

def load_stages(path: Path | None = None) -> dict:
    import tomllib
    with open(path or HERE.parent / "stages.toml", "rb") as f:
        return tomllib.load(f)


def _under(f: str, pats: list[str]) -> bool:
    """The file is under one of the entries: a prefix (a folder, or a whole path), or a pattern with ``*``."""
    return any(f.startswith(p) or fnmatch.fnmatch(f, p) for p in pats)


def stages_of(files: list[str], table: dict) -> set[str]:
    """The stages the changed files belong to; ``*`` if one of them counts for every stage. In this order:
    a file under ``every_stage`` counts for every stage, whatever folder it is in (helpers that several
    stages call); a file under ``ignore`` changes no job; a file under the lists of ``stage`` counts for
    those stages; any other file is shared code and counts for every stage."""
    out: set[str] = set()
    for f in files:
        f = f.replace("\\", "/")
        if _under(f, table.get("every_stage", [])):
            return {"*"}
        if _under(f, table.get("ignore", [])):
            continue
        hit = {s for s, pats in table.get("stage", {}).items() if _under(f, pats)}
        if not hit:
            return {"*"}
        out |= hit
    return out


def unchanged_since(job: dict, hist: dict, repo: Path, table: dict | None = None) -> str:
    """Why the job need not run, or empty: it passed on this commit, or no file of its stages changed since
    the commit it last passed on. Empty whenever that cannot be told."""
    if job.get("always") or not job.get("stages") or not job.get("commit"):
        return ""
    last = (hist.get(job["key"]) or {}).get("last_pass_commit")
    if not last:
        return ""
    if last == job["commit"]:
        return f"passed on {last[:7]} already"
    try:
        p = subprocess.run(["git", "-C", str(repo), "diff", "--name-only", last, job["commit"]],
                           capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    if p.returncode != 0:
        return ""
    changed = stages_of([ln for ln in p.stdout.splitlines() if ln.strip()], table or load_stages())
    if "*" in changed or changed & set(job["stages"]):
        return ""
    return f"no change in {', '.join(job['stages'])} since its pass on {last[:7]}"


# ---------------------------------------------------------------- what a finished job tells

_STEP = re.compile(r"^== (.+?): (.*)$")
_TIMED = re.compile(r"(?:^|[(;,]\s*)([A-Za-z][A-Za-z0-9>. \-]*?) in ([0-9]+(?:\.[0-9]+)?) s\b")
_WHOLE = re.compile(r"^whole run ([0-9]+(?:\.[0-9]+)?) s\b")
# the last line of scripts/gate_exit.jl: the code the script is about to end with, why, and the job it ran in
EXIT_LINE = re.compile(r"^\S+\.jl: exit code (\d+) \((.*?)\): \d+ comparisons passed, .*?(?: \[job (\S+)\])?$")


def log_metrics(text: str) -> tuple[dict[str, float], dict]:
    """The times and verdicts in a job's log: the lines ``== <step>: PASS (... generated in 651.0 s)`` of the
    probe and gate scripts and ``== <model>: model generated in 13.3 s`` of run_model. Times in seconds, by
    ``<step> | <what>``; verdicts counted. A time counts where it starts the text or follows ``(``, ``;``
    or ``,``, so that a folder name before "in" is not taken for a step. Where the log holds last lines of
    scripts/gate_exit.jl, the verdicts get ``exit_line``: for each job id they name, the code, or ``error`` if
    the script broke off; of several such lines of one job, the last. The limit: one log per job. Only these
    last lines are told apart by job. When two queue jobs write to one log, the times and verdicts that one
    writes while the other runs are counted for the other too, also those of a job that broke off."""
    times: dict[str, float] = {}
    verdicts = {"PASS": 0, "FAIL": 0, "REFUSED": 0}
    for ln in text.splitlines():
        e = EXIT_LINE.match(ln)
        if e:
            said = "error" if "ended in an error" in e.group(2) else int(e.group(1))
            verdicts.setdefault("exit_line", {})[e.group(3) or ""] = said
            continue
        m = _STEP.match(ln)
        if not m:
            continue
        step, rest = m.group(1), m.group(2)
        v = rest.split(" ", 1)[0]
        if v in verdicts:
            verdicts[v] += 1
            rest = rest[len(v):].lstrip()
        w = _WHOLE.match(rest)
        if w:
            times[f"{step} | whole run"] = float(w.group(1))
        for t in _TIMED.finditer(rest):
            times[f"{step} | {t.group(1).strip()}"] = float(t.group(2))
    return times, verdicts


def passed(job: dict) -> bool:
    """A job passed if it ended with exit code 0 and its log has no FAIL line. The gate and probe scripts end
    with their own code since 1 Jan 2027 (scripts/gate_exit.jl: 1 a comparison failed, 4 TIMES.jl refuses a
    run, 5 something asked for was not compared), but other scripts (m11_probe.jl, m11_large.jl) and older
    commits, which a bisect runs, end with 0 also when a comparison with GAMS fails: the FAIL lines still count."""
    return job["state"] == DONE and not job.get("fail_lines")


def timed(result: dict) -> bool:
    """Whether the times of a finished job (a line of results.jsonl) count: its script came to its own end. The
    gate and probe scripts say so in their last line (``exit_line`` of ``log_metrics``), which names this job,
    and the job must have ended with the code of that line: 1, 4 and 5 count too, since a comparison that
    failed takes as long as one that passed. A job that was killed, or whose script broke off in an error, does
    not count, whatever its log said before. Without such a line (an older commit, another script): only ``done``
    counts. Two limits. Of a job that runs several of these scripts only the last one's line is kept
    (``log_metrics``), so an error of an earlier one is not seen here. And this judges the job, not each time in
    its result: with a log shared by two jobs, a step time of the one that broke off can be in the other's
    result, and is counted there (``report``, ``spread``, a bisect)."""
    said = ((result.get("verdicts") or {}).get("exit_line") or {}).get(result.get("id"))
    if said is None:
        return result.get("state") == DONE
    return result.get("state") in (DONE, FAILED) and said == result.get("exit")


def record_history(hist: dict, job: dict, verdicts: dict | None = None) -> None:
    """Keep what the finished job needed, for the next time: its length, its peak RAM, what its solve used,
    and whether it passed (``last_state``: ``failed`` also for exit code 0 with FAIL lines). Its length, a mean
    that orders the queue, only if the job came to its own end (``timed``, from the ``verdicts`` of its log)."""
    h = hist.setdefault(job["key"], {})
    ok = passed(job)
    if job.get("wall_s") and timed({**job, "verdicts": verdicts}):
        h["wall_s"] = round(job["wall_s"] if "wall_s" not in h else 0.5 * h["wall_s"] + 0.5 * job["wall_s"], 1)
    if job.get("peak_ram_gb"):
        h["peak_ram_gb"] = round(max(job["peak_ram_gb"], 0.8 * h.get("peak_ram_gb", 0.0)), 2)
    if job.get("solve_cpus") and job.get("solve_grant"):
        h["solve_cpus"], h["solve_grant"] = round(job["solve_cpus"], 2), job["solve_grant"]
    h["runs"] = h.get("runs", 0) + 1
    h["last_state"] = FAILED if job["state"] == DONE and not ok else job["state"]
    if job.get("commit"):
        h["last_commit"] = job["commit"]
        if ok:
            h["last_pass_commit"] = job["commit"]


def result_line(job: dict, times: dict, verdicts: dict) -> dict:
    keep = ("id", "name", "key", "model", "stages", "kind", "commit", "state", "exit", "fail_lines", "wall_s", "cpu_s",
            "busy_at_start", "exclusive", "fixed", "bisect", "ratios",
            "peak_ram_gb", "waited_s", "threads", "solve_grant", "solve_cpus", "phases", "started", "ended")
    return {**{k: job.get(k) for k in keep}, "times": times, "verdicts": verdicts}


def report(results: list[dict], noise: float = 0.10, min_s: float = 2.0, top: int = 15) -> dict:
    """From the finished jobs: where the time goes now (``hot``), and what got slower or faster than on the
    commit before (``slower``, ``faster``: by more than ``noise`` and ``min_s`` seconds), and what fails. Only the
    times that count (``timed``) are in the first three; a job that broke off is in ``failing``, with its state."""
    series: dict[tuple[str, str], list[dict]] = {}
    for r in sorted(results, key=lambda r: r.get("ended") or 0):
        if not timed(r):
            continue
        for what, s in {**(r.get("times") or {}), "whole job": r.get("wall_s")}.items():
            if s is not None:
                series.setdefault((r["key"], what), []).append({"s": float(s), "commit": r.get("commit"), "id": r["id"]})
    hot, slower, faster = [], [], []
    for (key, what), runs in series.items():
        last = runs[-1]
        if what != "whole job":
            hot.append({"job": key, "what": what, "s": last["s"], "commit": last["commit"]})
        before = next((x for x in reversed(runs[:-1]) if x["commit"] != last["commit"]), None)
        if before is None or not before["s"]:
            continue
        d = last["s"] - before["s"]
        if abs(d) >= min_s and abs(d) > noise * before["s"]:
            (slower if d > 0 else faster).append({"job": key, "what": what, "was_s": before["s"], "now_s": last["s"],
                                                  "change": round(d / before["s"], 3), "from": before["commit"], "to": last["commit"]})
    latest: dict[str, dict] = {}
    for r in sorted(results, key=lambda r: r.get("ended") or 0):
        latest[r["key"]] = r
    failing = [{"job": k, "state": r.get("state"), "exit": r.get("exit"), "fail": (r.get("verdicts") or {}).get("FAIL", 0),
                "commit": r.get("commit")} for k, r in latest.items()
               if r.get("state") == FAILED or (r.get("verdicts") or {}).get("FAIL", 0)]
    return {"hot": sorted(hot, key=lambda x: -x["s"])[:top], "slower": sorted(slower, key=lambda x: -x["change"]),
            "faster": sorted(faster, key=lambda x: x["change"]), "failing": failing, "modes": data_modes_table(results)}


# ---------------------------------------------------------------- the data modes of a timing (p2-q10, p2-q11)

DATA_MODES = ("all", "used", "lazy")          # all first: the headline (James, 22 Dec 2026; p2-q10)
_DATA_SUFFIX = re.compile(r"^(?P<base>.+)-data-(?P<mode>all|used)$")


def key_data_mode(key: str) -> tuple[str, str]:
    """A timing key without its data mode, and the mode: ``-data-all`` and ``-data-used`` end the key of those
    modes; ``lazy`` keeps the key it had before 18 Dec 2026, with no suffix (tq_jobs.py)."""
    m = _DATA_SUFFIX.match(key)
    return (m["base"], m["mode"]) if m else (key, "lazy")


def data_modes_table(results: list[dict]) -> list[dict]:
    """The timings (``kind`` timing, not a bisect run, not a noise measurement) with the modes of one model,
    variant and start together: the last run of each mode whose times count (``timed``), ``all`` first. A mode
    where every run broke off has the last of them, with its state and no times or ratios. Only timings that have
    a mode besides ``lazy``: one with ``lazy`` alone (every timing before 18 Dec 2026) is in the lists above."""
    last: dict[str, dict[str, dict]] = {}
    for r in sorted(results, key=lambda r: r.get("ended") or 0):
        key = r.get("key") or ""
        if r.get("kind") != "timing" or r.get("bisect") or key.startswith(("bisect:", "noise-")) or r.get("state") not in (DONE, FAILED):
            continue
        base, mode = key_data_mode(key)
        seen = last.setdefault(base, {})
        if timed(r) or not timed(seen.get(mode) or {}):
            seen[mode] = r
    out = []
    for base, modes in sorted(last.items()):
        if set(modes) == {"lazy"}:
            continue
        rows = []
        for mode in DATA_MODES:
            r = modes.get(mode)
            if r is not None:
                rows.append({"data": mode, "headline": mode == "all", "commit": r.get("commit"), "state": r.get("state"),
                             "times": {w.split(" | ", 1)[-1]: float(v) for w, v in (r.get("times") or {}).items()
                                       if " | " in w and v is not None and timed(r)},
                             "ratios": (r.get("ratios") or {}) if timed(r) else {}})
        out.append({"timing": base, "rows": rows})
    return out


def record_data_mode(path: Path) -> str:
    """The data mode of a record of scripts/p2_timing.jl (``meta.data``); ``lazy`` for a record that has none
    (every record before 18 Dec 2026, and main's script, measure lazy)."""
    rec = read_json(path)
    mode = ((rec.get("meta") or {}).get("data") if isinstance(rec, dict) else None)
    return mode if mode in DATA_MODES else "lazy"


def gap_entry(old: dict | None, new: dict) -> dict:
    """The entry of ``gaps.json`` for a model after the timing record ``new`` (its ``ratios``, ``commit``, ``date``,
    ``job``, ``data``). The entry's own fields are those of the last ``all`` record, the headline (p2-q10): a
    ``used`` or ``lazy`` record sets them only while the model has no ``all`` record (an entry written before
    22 Dec 2026 has no ``data``: it was lazy). ``by_data`` keeps the last record of each mode beside them."""
    old = dict(old or {})
    by_data = dict(old.get("by_data") or {})
    by_data[new.get("data") or "lazy"] = {k: v for k, v in new.items() if k != "by_data"}
    if new.get("data") == "all" or old.get("data") != "all":
        return {**{k: v for k, v in new.items() if k != "by_data"}, "by_data": by_data}
    return {**old, "by_data": by_data}


# ---------------------------------------------------------------- what a job's processes use

def tree_stats(root_pid: int) -> tuple[dict[int, float], float]:
    """CPU seconds used so far by each living process of the tree under ``root_pid``, and the RAM they hold
    together, in GB. Empty and 0 if it cannot be measured."""
    try:
        if sys.platform == "win32":
            return _win_tree_stats(root_pid)
        pids, todo = set(), [root_pid]
        while todo:
            p = todo.pop()
            if p in pids:
                continue
            pids.add(p)
            for t in Path(f"/proc/{p}/task").glob("*/children"):
                todo += [int(c) for c in t.read_text().split()]
        cpu, ram, tick, page = {}, 0, os.sysconf("SC_CLK_TCK"), os.sysconf("SC_PAGE_SIZE")
        for p in pids:
            try:
                f = Path(f"/proc/{p}/stat").read_text().rsplit(")", 1)[1].split()
                cpu[p] = (int(f[11]) + int(f[12])) / tick
                ram += int(Path(f"/proc/{p}/statm").read_text().split()[1]) * page
            except (OSError, IndexError, ValueError):
                pass
        return cpu, ram / 1e9
    except (OSError, ValueError):
        return {}, 0.0


def _win_tree_stats(root_pid: int) -> tuple[dict[int, float], float]:
    from ctypes import wintypes

    class PROCESSENTRY32(ctypes.Structure):
        _fields_ = [("dwSize", wintypes.DWORD), ("cntUsage", wintypes.DWORD), ("th32ProcessID", wintypes.DWORD),
                    ("th32DefaultHeapID", ctypes.c_size_t), ("th32ModuleID", wintypes.DWORD),
                    ("cntThreads", wintypes.DWORD), ("th32ParentProcessID", wintypes.DWORD),
                    ("pcPriClassBase", ctypes.c_long), ("dwFlags", wintypes.DWORD), ("szExeFile", ctypes.c_char * 260)]

    class PMC(ctypes.Structure):
        _fields_ = [("cb", wintypes.DWORD), ("PageFaultCount", wintypes.DWORD),
                    ("PeakWorkingSetSize", ctypes.c_size_t), ("WorkingSetSize", ctypes.c_size_t),
                    ("QuotaPeakPagedPoolUsage", ctypes.c_size_t), ("QuotaPagedPoolUsage", ctypes.c_size_t),
                    ("QuotaPeakNonPagedPoolUsage", ctypes.c_size_t), ("QuotaNonPagedPoolUsage", ctypes.c_size_t),
                    ("PagefileUsage", ctypes.c_size_t), ("PeakPagefileUsage", ctypes.c_size_t)]

    class FILETIME(ctypes.Structure):
        _fields_ = [("lo", wintypes.DWORD), ("hi", wintypes.DWORD)]

    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    psapi = ctypes.WinDLL("psapi", use_last_error=True)
    k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    k32.OpenProcess.restype = wintypes.HANDLE
    k32.CloseHandle.argtypes = [wintypes.HANDLE]
    k32.GetProcessTimes.argtypes = [wintypes.HANDLE] + [ctypes.c_void_p] * 4
    psapi.GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD]
    snap = k32.CreateToolhelp32Snapshot(0x2, 0)
    if not snap or snap == ctypes.c_void_p(-1).value:
        return {}, 0.0
    children: dict[int, list[int]] = {}
    try:
        e = PROCESSENTRY32()
        e.dwSize = ctypes.sizeof(PROCESSENTRY32)
        ok = k32.Process32First(wintypes.HANDLE(snap), ctypes.byref(e))
        while ok:
            children.setdefault(e.th32ParentProcessID, []).append(e.th32ProcessID)
            ok = k32.Process32Next(wintypes.HANDLE(snap), ctypes.byref(e))
    finally:
        k32.CloseHandle(snap)
    pids, todo = set(), [root_pid]
    while todo:
        p = todo.pop()
        if p in pids:
            continue
        pids.add(p)
        todo += children.get(p, [])
    cpu, ram = {}, 0
    for p in pids:
        h = k32.OpenProcess(0x1000 | 0x0010, False, p)
        if not h:
            continue
        try:
            c, x, kt, ut = FILETIME(), FILETIME(), FILETIME(), FILETIME()
            if k32.GetProcessTimes(h, ctypes.byref(c), ctypes.byref(x), ctypes.byref(kt), ctypes.byref(ut)):
                cpu[p] = (((kt.hi << 32) | kt.lo) + ((ut.hi << 32) | ut.lo)) / 1e7
            m = PMC()
            m.cb = ctypes.sizeof(PMC)
            if psapi.GetProcessMemoryInfo(h, ctypes.byref(m), m.cb):
                ram += m.WorkingSetSize
        finally:
            k32.CloseHandle(h)
    return cpu, ram / 1e9


def cpu_rate(before: dict[int, float], after: dict[int, float], dt: float) -> float:
    """CPUs busy between two ``tree_stats``, from the processes in both."""
    if dt <= 0:
        return 0.0
    return max(0.0, sum(after[p] - before[p] for p in after if p in before)) / dt


def solve_charge(grant_threads: int, rate: float | None, in_solve_s: float, fixed: bool, cfg: Cfg) -> int:
    """Threads a solve is charged: its grant at first; after ``measure_after_s`` what its processes use and
    one more, the grant at most (a solver that works on 2 threads does not lock 12). A timing run: its grant."""
    if fixed or rate is None or in_solve_s < cfg.measure_after_s:
        return int(grant_threads)
    return max(1, min(int(grant_threads), math.ceil(rate) + 1))


def phase_charge(job: dict, phase: str) -> int | None:
    """The charge a phase marker in the job's output lowers it to (None: no change)."""
    if job.get("fixed") or job.get("self_pooled"):
        return None
    return {"after-barrier": AFTER_BARRIER_THREADS, "reporting": 1}.get(phase)


def cfg_dict(cfg: Cfg) -> dict:
    return asdict(cfg)


# ---------------------------------------------------------------- timing records: the ratio to GAMS per stage

RECORD_STAGES = (("prep", "prep_s"), ("coef", "coef_s"), ("model", "generate_s"))     # stage of stages.toml, key of the record


def record_metrics(path: Path) -> tuple[dict[str, float], dict[str, float], str | None]:
    """From a record of scripts/p2_timing.jl (``--out``): TIMES.jl's seconds per stage (the minimum of the warm
    repeats), their ratio to GAMS's where GAMS's time is recorded, and the model. Empty if there is none."""
    rec = read_json(path)
    if not isinstance(rec, dict) or not isinstance(rec.get("julia"), dict):
        return {}, {}, None
    model = (rec.get("meta") or {}).get("model")
    julia, gams = rec["julia"], rec.get("gams") or {}
    times, ratios = {}, {}
    for stage, key in RECORD_STAGES:
        mine = julia.get(key)
        mine = mine.get("min") if isinstance(mine, dict) else mine
        if not isinstance(mine, (int, float)):
            continue
        times[f"{model} | {stage}"] = float(mine)
        theirs = gams.get(key)
        if isinstance(theirs, (int, float)) and theirs > 0:
            ratios[stage] = round(float(mine) / float(theirs), 2)
    return times, ratios, model


def gap_for(job: dict, gaps: dict) -> float:
    """How far the job's model is from GAMS, for the order: the largest ratio among the job's stages (all
    stages if it names none), from the last timing record of the model; 0 if there is none."""
    g = (gaps.get(job.get("model") or "") or {}).get("ratios") or {}
    stages = [s for s in (job.get("stages") or []) if s in g] or list(g)
    return max((float(g[s]) for s in stages), default=0.0)


# ---------------------------------------------------------------- how much a timing varies

def spread(results: list[dict], patterns: list[str] | None = None, min_s: float = 0.5) -> list[dict]:
    """For each job and each of its times, over the runs on one commit: how many, the least, the median, the
    most, and the spread (most less least, over the median). The noise a slowdown must pass to count."""
    series: dict[tuple, list[float]] = {}
    busy: dict[tuple, list[float]] = {}
    for r in results:
        if not timed(r):
            continue
        if patterns and not any(fnmatch.fnmatch(r["key"].lower(), p.lower()) for p in patterns):
            continue
        for what, s in (r.get("times") or {}).items():
            k = (r["key"], what, r.get("commit"))
            series.setdefault(k, []).append(float(s))
            busy.setdefault(k, []).append(float(r.get("busy_at_start") or 0.0))
    out = []
    for (key, what, commit), xs in series.items():
        xs = sorted(xs)
        med = xs[len(xs) // 2] if len(xs) % 2 else 0.5 * (xs[len(xs) // 2 - 1] + xs[len(xs) // 2])
        if len(xs) < 2 or med < min_s:
            continue
        b = busy[(key, what, commit)]
        out.append({"job": key, "what": what, "commit": commit, "n": len(xs), "min_s": xs[0], "median_s": round(med, 3),
                    "max_s": xs[-1], "spread": round((xs[-1] - xs[0]) / med, 3), "busy_cpus": round(sum(b) / len(b), 1)})
    return sorted(out, key=lambda x: (x["job"], x["what"]))


# ---------------------------------------------------------------- which commit made it slower

def commits_between(repo: Path, a: str, b: str, most: int = 8) -> tuple[list[str], list[str]]:
    """The commits of the first-parent line after ``a`` up to ``b`` (``b`` last), and those of them to run to
    find where a time changed: all before ``b``, or ``most`` spread evenly if there are more. Empty if git
    cannot tell."""
    try:
        p = subprocess.run(["git", "-C", str(repo), "rev-list", "--first-parent", "--reverse", f"{a}..{b}"],
                           capture_output=True, text=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return [], []
    if p.returncode != 0:
        return [], []
    line = [c for c in p.stdout.split() if c]
    return line, spread_evenly(line[:-1], most)


def spread_evenly(commits: list[str], most: int) -> list[str]:
    """``commits``, or ``most`` of them spread evenly (the first and the last always among them) if there are
    more; all of them when ``most`` is 0."""
    if len(commits) > most > 0:
        commits = ([commits[round(k * (len(commits) - 1) / (most - 1))] for k in range(most)] if most > 1
                   else [commits[len(commits) // 2]])
        commits = list(dict.fromkeys(commits))
    return list(commits)


# A script that takes an option only from some commit on (tq_jobs.py, 18 Dec 2026): scripts/p2_timing.jl takes
# --data from phase2-speed's c2709b0 on and stops on it before. A job run on another commit (a bisect) is built
# for that commit's own script (``cmd_at``): never a command the commit cannot take, and never another data mode.
P2_TIMING = "scripts/p2_timing.jl"
DATA_OPTION = "--data"
DATA_DEFAULT_BEFORE = "lazy"      # what a p2_timing.jl with no --data measures (and what its key without a suffix means)


def takes_data_text(text: str) -> bool:
    """Whether the text of a scripts/p2_timing.jl takes ``--data``: it names the option, quoted, among those it
    reads (phase2-speed's ``for o in (..., "--data")``)."""
    return f'"{DATA_OPTION}"' in text


def file_at(repo: Path | str, commit: str, rel: str) -> str | None:
    """The text of the file ``rel`` (a path inside the repository, with ``/``) at ``commit``, read with ``git
    show``; None if git cannot give it (no such commit, no such file at it, no git)."""
    try:
        p = subprocess.run(["git", "-C", str(repo), "show", f"{commit}:{rel}"], capture_output=True, timeout=60)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return p.stdout.decode("utf-8", "replace") if p.returncode == 0 else None


def takes_data_at(repo: Path | str, commit: str) -> bool | None:
    """Whether scripts/p2_timing.jl at ``commit`` takes ``--data``; None if git cannot give that file."""
    text = file_at(repo, commit, P2_TIMING)
    return None if text is None else takes_data_text(text)


def runs_p2_timing(cmd: list[str]) -> bool:
    """Whether the command runs scripts/p2_timing.jl (of any checkout)."""
    return any(str(x).replace("\\", "/").endswith("/" + P2_TIMING) or str(x).replace("\\", "/") == P2_TIMING for x in cmd)


def option_value(cmd: list[str], opt: str) -> str | None:
    """The value given to ``opt`` in the command (the argument after it), None if it is not there."""
    for k, x in enumerate(cmd[:-1]):
        if x == opt:
            return cmd[k + 1]
    return None


def cmd_at(cmd: list[str], repo: Path | str, commit: str) -> tuple[list[str] | None, str]:
    """The command of a job, to run on ``commit``; None, with the reason, where that commit cannot run it as
    the job ran. Only a command of scripts/p2_timing.jl is looked at (any other is returned as it is):
    with ``--data`` it runs only on a commit whose script takes ``--data``; without it, on a commit whose
    script takes ``--data`` it gets ``--data lazy`` (that script's default is ``all``: without it, the run would
    measure another mode under the job's key); and not on a commit where the script is not there at all."""
    if not runs_p2_timing(cmd):
        return list(cmd), ""
    takes = takes_data_at(repo, commit)
    if takes is None:
        return None, f"{P2_TIMING} is not in {str(commit)[:7]}"
    mode = option_value(cmd, DATA_OPTION)
    if mode is not None and not takes:
        return None, f"the {P2_TIMING} of {str(commit)[:7]} has no {DATA_OPTION} (the job measures {DATA_OPTION} {mode})"
    if mode is None and takes:
        k = cmd.index("--out") if "--out" in cmd else len(cmd)
        return [*cmd[:k], DATA_OPTION, DATA_DEFAULT_BEFORE, *cmd[k:]], ""
    return list(cmd), ""


def repoint(arg: str, repo: str, there: str) -> str:
    """``arg`` with the folder ``repo`` replaced by ``there`` where it stands as a whole path element: at the
    start of ``arg`` or after ``=``, and followed by a separator or the end. ``C:\\x\\TIMESjl`` in
    ``--project=C:\\x\\TIMESjl\\test`` is replaced; in ``C:\\x\\timesjl-reference`` it is not."""
    for old in dict.fromkeys((repo, repo.replace("\\", "/"), repo.replace("/", "\\"))):
        low, k = arg.lower(), -1
        while True:
            k = low.find(old.lower(), k + 1)
            if k < 0:
                break
            end = k + len(old)
            if (k == 0 or arg[k - 1] == "=") and (end == len(arg) or arg[end] in "\\/"):
                return arg[:k] + there + arg[end:]
    return arg


def bisect_table(results: list[dict], noise: float = 0.10, min_s: float = 2.0) -> list[dict]:
    """For each slowdown that was followed up (jobs with ``bisect``): the time on each commit from the one
    before to the one after, in the commits' order, and the first commit on which it is slower than on the
    first by more than ``noise``. One table for the time that was asked about, and one for every other time
    of the job that is slower on the last commit than on the first."""
    def times_of(r: dict) -> dict:
        return {**(r.get("times") or {}), "whole job": r.get("wall_s")}

    asked: dict[tuple, dict] = {}
    for r in results:
        b = r.get("bisect")
        if isinstance(b, dict):
            asked.setdefault((b["key"], b["from"], b["to"]), {"order": b.get("order") or [], "whats": [], "bound": b.get("bound"),
                                                             "left_out": b.get("left_out") or 0,
                                                             "need": b.get("need")})["whats"].append(b["what"])
    out = []
    for (key, a, z), b in asked.items():
        bound = b.get("bound")         # the first commit that can run the job; the commits before it were not run
        order = list(dict.fromkeys(([] if bound else [a]) + list(b["order"]) + [z]))
        seen: dict[str, dict] = {}
        for r in sorted(results, key=lambda r: r.get("ended") or 0):
            mine = r["key"] == key or (isinstance(r.get("bisect"), dict) and r["bisect"].get("key") == key)
            if mine and timed(r) and r.get("commit") in order:
                seen[r["commit"]] = times_of(r)
        first, last = seen.get(a, {}), seen.get(z, {})
        whats = list(dict.fromkeys(b["whats"] + [w for w, s0 in first.items() if s0 and last.get(w) is not None
                                                 and last[w] - s0 >= min_s and last[w] > s0 * (1 + noise)]))
        for what in whats:
            rows = [{"commit": c, "s": (seen.get(c) or {}).get(what)} for c in order]
            base = rows[0]["s"]
            slower = next((x["commit"] for x in rows[1:] if base and x["s"] is not None and x["s"] > base * (1 + noise)), None)
            out.append({"job": key, "what": what, "rows": rows, "first_slower": slower,
                        "open": sum(1 for x in rows if x["s"] is None), "bound": bound, "left_out": b["left_out"],
                        "need": b["need"]})
    return out


def bound_note(bound: str | None, left_out: int, need: str | None = None, first_slower: str | None = None) -> str:
    """What the report says of the commits a bisect could not run (``bisect_specs``, ``cmd_at``): the first commit
    of the line that can (``bound``), and that the change may be older than it. ``need``: what those commits lack
    (``--data in scripts/p2_timing.jl``)."""
    if not left_out:
        return ""
    need = need or "what the job needs"
    if not bound:
        return f"{left_out} commits between have no {need} and were not run"
    older = "; the change may be older" if not first_slower else "; a change older than it does not show here"
    return f"the first commit with {need} is {bound[:7]} (the {left_out} commits before it in the line were not run){older}"
