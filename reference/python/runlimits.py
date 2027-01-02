"""Limits for local TIMES runs: a machine-wide thread pool (James, 26 Nov 2026).

On James's workstation (48 logical CPUs) runs share a pool of threads, in the
manner of a Slurm scheduler. The rule replaces "at most 12 threads per run and
at most 4 CPU-heavy runs at a time" (James, 29 Oct 2026):

* A run reserves its thread class from its start: 6 threads for the small
  models, 12 for the large ones (``threads`` in ``reference/suite.toml``,
  default 12). Runs that never solve (the pre-solve and CONVERT runs) reserve 1.
* From 2 Dec 2026 (James; the job scheduler, sched.py) a GAMS run that solves holds 1 thread while
  GAMS compiles and generates, which is one thread's work, and has its class *earmarked*
  (``earmark``): it takes the class when the log shows the solver starting, without waiting, because
  GAMS was given its threads on the command line. Every other run of the pool counts earmarked
  threads as taken, so the solve starts on threads that are free. (The job scheduler lets a job of
  1 thread that ends within 15 minutes start on them: sched.py.)
* A GAMS/HiGHS solve is charged ``HIGHS_SOLVE_THREADS`` (2) instead of its class (tq-q11, James,
  31 Dec 2026: it was measured to use about 1 CPU for the whole solve). GAMS is still given the
  class as its thread count; a CPLEX solve keeps its class (``solve_hold``). The run holds the 2 from
  its first solve to its end: the next rule reads CPLEX's log only.
* When its barrier ends the run keeps fewer: ``AFTER_BARRIER_THREADS`` while
  crossover runs, then 1 for reporting. A run with several solves (myopic)
  keeps its class until it ends, and so does a run whose solver log is not
  recognised; nothing is ever re-acquired.
* A new run starts only when its class is free: the reserved threads plus its
  own within the pool less ``keep_free`` (48 - 2), the measured load leaving
  ``keep_free`` CPUs idle, and the RAM it needs (``ram_need``) free, both as
  reserved and as measured. There is no limit on the number of runs.
* Timing runs follow the same rule.

The pool is a ledger of JSON files, one per run, in one directory, changed
only under a lock file (``pool.lock``); an entry whose process no longer exists
is cleared. Lock files of the earlier rule (``slot<k>.lock``) count as
``LEGACY_SLOT_THREADS`` threads each. Runs outside the ledger (Veda, scripts
that do not use this module) are seen only through the measured load and RAM.

``limit_threads`` rewrites the ``threads`` line of a solver option file (CPLEX
``cplex.opt``, GAMS/HiGHS ``highs.opt``, ...). Option files without a
``threads`` line are left alone; the GAMS ``threads=`` command-line option
covers them.

Standard library only.
"""

from __future__ import annotations

import ctypes
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path

DEFAULT_THREADS = 12          # the large-model class, and the class of a model with no ``threads``
SMALL_THREADS = 6             # the small-model class (James, 26 Nov 2026)
AFTER_BARRIER_THREADS = 2     # kept from barrier's end to the solve's end (crossover); the busy threads were
                              # measured locally (James, 27 Nov 2026, #207 d6b)
HIGHS_SOLVE_THREADS = 2       # charged for a GAMS/HiGHS solve, whatever its class (tq-q11, James, 31 Dec 2026)
DEFAULT_POOL = 48             # logical CPUs of James's workstation
DEFAULT_KEEP_FREE = 2         # CPUs kept free (James, 26 Nov 2026)
DEFAULT_MAX_PARALLEL = 0      # no limit on the number of runs (James, 26 Nov 2026); > 0 adds one
DEFAULT_RAM_GB = 16.0         # RAM reserved by a run that has no measured peak (first_ram_gb)
RAM_GB_BY_TIER = {"crafted": 4.0}    # ... by a model of this tier: the crafted cases are demo12 with a few records
                              # more, and their reference jobs, the harness included, held 0.45 GB at most
MIN_RAM_GB = 0.5              # the least a run reserves, however small its last peak was
UNMEASURED_GB = 0.01          # a recorded peak up to this is none: harness 0.3.13 and earlier wrote 0.0 or 0.01 for
                              # a run of under 2 s; GAMS alone takes more, so the rule needs no harness version
FIRST_SAMPLES_S, FIRST_SAMPLES_FOR_S = 0.1, 10.0     # RAM samples: this far apart, for this long (PeakRam)
PROC = Path("/proc")          # the tests put a made-up process tree here
LEGACY_SLOT_THREADS = 12      # a slot<k>.lock of the earlier rule

_THREADS_LINE = re.compile(r"^(?P<indent>\s*)threads(?:\s*=\s*|\s+)(?P<value>\S+)\s*$", re.IGNORECASE)


def _env_int(name: str, default: int) -> int:
    v = os.environ.get(name, "").strip()
    return int(v) if v else default


def default_threads() -> int:
    """TIMESJL_THREADS if set, else ``DEFAULT_THREADS``."""
    return _env_int("TIMESJL_THREADS", DEFAULT_THREADS)


def threads_override() -> int:
    """TIMESJL_THREADS if set (one thread count for every run), else 0: each model's class."""
    return _env_int("TIMESJL_THREADS", 0)


def default_max_parallel() -> int:
    return _env_int("TIMESJL_MAX_PARALLEL", DEFAULT_MAX_PARALLEL)


def default_pool() -> int:
    return _env_int("TIMESJL_POOL", DEFAULT_POOL)


def default_keep_free() -> int:
    return _env_int("TIMESJL_KEEP_FREE", DEFAULT_KEEP_FREE)


def default_slot_dir() -> Path:
    return Path(os.environ.get("TIMESJL_SLOT_DIR", Path(tempfile.gettempdir()) / "timesjl-run-slots"))


def model_threads(model: dict) -> int:
    """A suite model's thread class: its ``threads`` (6 or 12), default ``DEFAULT_THREADS``."""
    t = int(model.get("threads", DEFAULT_THREADS))
    if t not in (SMALL_THREADS, DEFAULT_THREADS):
        raise ValueError(f"{model.get('name', '?')}: threads = {t}; the classes are "
                         f"{SMALL_THREADS} and {DEFAULT_THREADS}")
    return t


def solve_hold(solver: str, threads: int) -> int:
    """Threads the pool charges a GAMS solve run of class ``threads``: the class, but at most
    ``HIGHS_SOLVE_THREADS`` with HiGHS (tq-q11). What GAMS is told (``threads=``) does not change."""
    return min(threads, HIGHS_SOLVE_THREADS) if solver.upper() == "HIGHS" else threads


def limit_threads(text: str, threads: int) -> tuple[str, list[str]]:
    """Set every non-comment ``threads`` option line to ``threads``.

    Returns the new text and the lines changed (``"old -> new"``). Comment lines
    (starting with ``*``) are kept as they are.
    """
    out, changes = [], []
    for ln in text.splitlines(keepends=True):
        body = ln.rstrip("\r\n")
        eol = ln[len(body):]
        m = _THREADS_LINE.match(body)
        if m and not body.lstrip().startswith("*"):
            new = f"{m.group('indent')}threads {threads}"
            if body != new:
                changes.append(f"{body.strip()} -> {new.strip()}")
            out.append(new + eol)
        else:
            out.append(ln)
    return "".join(out), changes


def pid_alive(pid: int) -> bool:
    if pid <= 0:
        return False
    if sys.platform == "win32":
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        handle = kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return ctypes.get_last_error() == 5  # access denied: the process exists
        try:
            code = ctypes.c_ulong()
            kernel32.GetExitCodeProcess(handle, ctypes.byref(code))
            return code.value == 259  # STILL_ACTIVE
        finally:
            kernel32.CloseHandle(handle)
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    return True


# ---- the machine: measured load and RAM (Windows and Linux)

if sys.platform == "win32":
    class _FILETIME(ctypes.Structure):
        _fields_ = [("lo", ctypes.c_uint32), ("hi", ctypes.c_uint32)]

    class _MEMSTATUS(ctypes.Structure):
        _fields_ = [("dwLength", ctypes.c_uint32), ("dwMemoryLoad", ctypes.c_uint32),
                    ("ullTotalPhys", ctypes.c_uint64), ("ullAvailPhys", ctypes.c_uint64),
                    ("ullTotalPageFile", ctypes.c_uint64), ("ullAvailPageFile", ctypes.c_uint64),
                    ("ullTotalVirtual", ctypes.c_uint64), ("ullAvailVirtual", ctypes.c_uint64),
                    ("ullAvailExtendedVirtual", ctypes.c_uint64)]


def _cpu_times() -> tuple[float, float] | None:
    """(idle, total) CPU time summed over all logical CPUs, in arbitrary units."""
    try:
        if sys.platform == "win32":
            idle, kern, user = _FILETIME(), _FILETIME(), _FILETIME()
            if not ctypes.windll.kernel32.GetSystemTimes(ctypes.byref(idle), ctypes.byref(kern), ctypes.byref(user)):
                return None
            def v(f): return (f.hi << 32) | f.lo
            return float(v(idle)), float(v(kern) + v(user))  # kernel time includes idle time
        with open("/proc/stat") as f:
            parts = [float(x) for x in f.readline().split()[1:]]
        return parts[3] + (parts[4] if len(parts) > 4 else 0.0), sum(parts)
    except (OSError, ValueError, AttributeError):
        return None


def cpus_busy(sample_s: float = 1.0) -> float | None:
    """Logical CPUs busy on average over ``sample_s`` seconds (None if it cannot be measured)."""
    a = _cpu_times()
    if a is None:
        return None
    time.sleep(sample_s)
    b = _cpu_times()
    if b is None or b[1] <= a[1]:
        return None
    return (1.0 - (b[0] - a[0]) / (b[1] - a[1])) * (os.cpu_count() or 1)


def ram_gb() -> tuple[float, float] | None:
    """(total, available) physical RAM in GB (None if it cannot be measured)."""
    try:
        if sys.platform == "win32":
            m = _MEMSTATUS()
            m.dwLength = ctypes.sizeof(_MEMSTATUS)
            if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m)):
                return None
            return m.ullTotalPhys / 1e9, m.ullAvailPhys / 1e9
        info = {}
        with open("/proc/meminfo") as f:
            for ln in f:
                k, v = ln.split(":", 1)
                info[k] = float(v.split()[0]) * 1024
        return info["MemTotal"] / 1e9, info["MemAvailable"] / 1e9
    except (OSError, ValueError, KeyError, AttributeError):
        return None


def tree_memory(root_pid: int) -> tuple[float | None, float | None]:
    """(resident memory of a process and all its descendants together, the largest peak that one of them
    alone has had since it started), in GB. (None, None) if nothing could be read: the process has ended.
    The second is the kernel's own record (``VmHWM``), so it holds a peak between two calls; None on Windows.

    A process that ends while the tree is read is left out, and the rest is still measured."""
    if sys.platform == "win32":
        try:
            return _win_tree_ram(root_pid) or None, None
        except (OSError, ValueError):
            return None, None
    pids, todo, now, top = set(), [root_pid], 0, 0
    while todo:
        p = todo.pop()
        if p in pids:
            continue
        pids.add(p)
        try:
            status = dict(ln.split(":", 1) for ln in (PROC / str(p) / "status").read_text().splitlines() if ":" in ln)
            now += int(status.get("VmRSS", "0").split()[0]) * 1024        # no Vm lines: ended, not yet waited for
            top = max(top, int(status.get("VmHWM", "0").split()[0]) * 1024)
            for t in (PROC / str(p) / "task").glob("*/children"):
                try:
                    todo += [int(c) for c in t.read_text().split()]
                except OSError:
                    pass                                                  # this thread has ended
        except (OSError, ValueError):
            pass
    return (now / 1e9, top / 1e9) if now else (None, None)


class PeakRam:
    """The peak RAM of a process and its descendants, from samples (``sample``) taken ``wait_s()`` apart:
    every ``FIRST_SAMPLES_S`` seconds at first, so that a run of a second or two is measured while it works,
    then every ``poll_s``. Until harness 0.3.13 the samples were 2 s apart from the start, the first one just
    after the process was made: a run of under 2 s had that one alone, which rounded to 0.00 GB.

    ``gb`` is None while nothing was measured, never 0."""

    def __init__(self, pid: int, poll_s: float = 2.0):
        self.pid, self.poll_s = pid, poll_s
        self.peak: float | None = None
        self._t0 = time.monotonic()

    def sample(self) -> None:
        self.peak = max((x for x in (self.peak, *tree_memory(self.pid)) if x is not None), default=None)

    def wait_s(self) -> float:
        return min(FIRST_SAMPLES_S, self.poll_s) if time.monotonic() - self._t0 < FIRST_SAMPLES_FOR_S else self.poll_s

    @property
    def gb(self) -> float | None:
        """In GB, to the MB."""
        return round(self.peak, 3) or None if self.peak is not None else None


def first_ram_gb(model: dict) -> float:
    """The RAM to reserve for a model's run that has no measured peak: the suite entry's ``ram_gb``, else its
    tier's (``RAM_GB_BY_TIER``), else ``DEFAULT_RAM_GB``."""
    if "ram_gb" not in model:
        return RAM_GB_BY_TIER.get(model.get("tier"), DEFAULT_RAM_GB)
    g = model["ram_gb"]
    if isinstance(g, bool) or not isinstance(g, (int, float)) or not 0 < g < float("inf"):
        raise ValueError(f"{model.get('name', '?')}: ram_gb = {g!r}; it is a number of GB above 0")
    return float(g)


def ram_known(before: dict, run: dict, ok: bool) -> dict:
    """What is known of a run's RAM once it has ended, from what was known before (``before``, {} for nothing)
    and its record: ``ok_gb``, the peak of its last run that was OK (the harness's own judgement, not GAMS's
    return code alone: make_reference.runs_ok), and ``failed_gb``, the largest peak of the runs since then that
    were not. A run that is not OK may have stopped before its peak, so it never replaces ``ok_gb``. A run
    without a measured peak (``UNMEASURED_GB``) changes nothing."""
    peak = run.get("peak_ram_gb")
    if not peak or peak <= UNMEASURED_GB:
        return before
    return {"ok_gb": peak} if ok else {**before, "failed_gb": max(peak, before.get("failed_gb", 0.0))}


def ram_need(known: dict, first: float) -> float:
    """The RAM to reserve for a run, in GB, from what is known of it (``ram_known``): the peak of its last OK run
    and a tenth, ``MIN_RAM_GB`` at least, or ``first`` (``first_ram_gb``) when it has none. The runs since then
    that were not OK can raise it, never lower it."""
    need = lambda peak: max(MIN_RAM_GB, round(1.1 * peak, 1))  # noqa: E731
    return max(need(known["ok_gb"]) if "ok_gb" in known else first,
               need(known["failed_gb"]) if "failed_gb" in known else 0.0)


def _win_tree_ram(root_pid: int) -> float | None:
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

    k32 = ctypes.WinDLL("kernel32", use_last_error=True)
    psapi = ctypes.WinDLL("psapi", use_last_error=True)
    k32.CreateToolhelp32Snapshot.restype = wintypes.HANDLE
    k32.OpenProcess.restype = wintypes.HANDLE
    psapi.GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD]
    k32.CloseHandle.argtypes = [wintypes.HANDLE]
    snap = k32.CreateToolhelp32Snapshot(0x2, 0)  # TH32CS_SNAPPROCESS
    if not snap or snap == ctypes.c_void_p(-1).value:
        return None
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
    tot = 0
    for p in pids:
        h = k32.OpenProcess(0x1000 | 0x0010, False, p)  # QUERY_LIMITED_INFORMATION | VM_READ
        if not h:
            continue
        try:
            c = PMC()
            c.cb = ctypes.sizeof(PMC)
            if psapi.GetProcessMemoryInfo(h, ctypes.byref(c), c.cb):
                tot += c.WorkingSetSize
        finally:
            k32.CloseHandle(h)
    return tot / 1e9


# ---- the pool

class _Lock:
    """A machine-wide mutex: ``pool.lock`` created exclusively, cleared if its process is gone."""

    def __init__(self, folder: Path, timeout_s: float = 120.0):
        self.path = folder / "pool.lock"
        self.timeout_s = timeout_s

    def __enter__(self) -> "_Lock":
        t0 = time.monotonic()
        while True:
            try:
                fd = os.open(self.path, os.O_CREAT | os.O_EXCL | os.O_WRONLY)
                with os.fdopen(fd, "w") as f:
                    f.write(str(os.getpid()))
                return self
            except FileExistsError:
                try:
                    pid = int(self.path.read_text().strip() or 0)
                except (OSError, ValueError):
                    pid = 0  # being written
                if pid > 0 and not pid_alive(pid):
                    try:
                        self.path.unlink()
                    except OSError:
                        pass
                    continue
                if time.monotonic() - t0 > self.timeout_s:
                    raise TimeoutError(f"{self.path} held for over {self.timeout_s} s")
                time.sleep(0.05)

    def __exit__(self, *exc) -> None:
        # On Windows the file cannot be removed while another process has it open (a waiting run reading
        # the pid): try again for a moment, or the lock would stay for as long as this process lives.
        for _ in range(200):
            try:
                self.path.unlink()
                return
            except FileNotFoundError:
                return
            except OSError:
                time.sleep(0.01)


def _read_json(path: Path) -> dict | None:
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return None


def ledger(folder: Path) -> list[dict]:
    """The runs holding threads now; entries of finished processes are removed. Call under the lock."""
    out = []
    for path in sorted(folder.glob("run-*.json")) + sorted(folder.glob("slot*.lock")):
        info = _read_json(path)
        if info is None:
            continue
        if not pid_alive(int(info.get("pid", 0))):
            try:
                path.unlink()
            except OSError:
                pass
            continue
        if path.name.startswith("slot"):
            info = {**info, "threads": LEGACY_SLOT_THREADS, "ram_gb": 0.0, "phase": "slot of the earlier rule"}
        out.append({**info, "file": path.name})
    return out


class PoolRun:
    """Hold threads (and RAM) of the machine-wide pool while a run lasts.

    ``threads`` is the run's class (``model_threads``), or 1 for a run that does not solve.
    ``ram_gb`` is the RAM it needs: ``ram_need`` of its earlier runs, or ``first_ram_gb``.
    ``set(threads, phase)`` lowers what the run holds (after barrier, for reporting).
    ``earmark`` (more than ``threads``) is what the run will take when its solve starts
    (``raise_to``): other runs count it as taken from the run's start.
    ``pool <= 0`` disables the pool: the run starts at once and holds nothing.
    ``waited_s`` is the time spent waiting to start (not part of the run's wall time).
    ``measure=False`` leaves out the measured load and RAM (tests).
    """

    def __init__(self, label: str, threads: int, ram_gb: float = DEFAULT_RAM_GB, *, pool: int | None = None,
                 keep_free: int | None = None, max_parallel: int | None = None, slot_dir: Path | None = None,
                 poll_s: float = 30.0, timeout_s: float | None = None, measure: bool = True, earmark: int = 0):
        self.label = label
        self.threads = max(1, int(threads))
        self.earmark = max(0, int(earmark))
        self.ram_gb = max(0.0, float(ram_gb))
        self.pool = default_pool() if pool is None else pool
        self.keep_free = default_keep_free() if keep_free is None else keep_free
        self.max_parallel = default_max_parallel() if max_parallel is None else max_parallel
        self.slot_dir = Path(slot_dir) if slot_dir else default_slot_dir()
        self.poll_s = poll_s
        self.timeout_s = timeout_s
        self.measure = measure
        self.path: Path | None = None
        self.waited_s = 0.0
        self.phase = "start"

    def _fits(self, runs: list[dict]) -> str:
        """Empty if the run can start now, else why not."""
        held = sum(int(r.get("threads", 0)) for r in runs)
        need = max(self.threads, self.earmark)
        held += sum(max(0, int(r.get("earmark", 0)) - int(r.get("threads", 0))) for r in runs)    # earmarked: taken
        if held + need > self.pool - self.keep_free:
            return f"{held} of {self.pool - self.keep_free} threads reserved, {need} needed"
        if self.max_parallel > 0 and len(runs) >= self.max_parallel:
            return f"{len(runs)} runs (limit {self.max_parallel})"
        if not self.measure:
            return ""
        mem = ram_gb()
        if mem is not None:
            reserved = sum(float(r.get("ram_gb", 0.0)) for r in runs)
            if reserved + self.ram_gb > 0.9 * mem[0]:
                return f"{reserved:.0f} of {0.9 * mem[0]:.0f} GB RAM reserved, {self.ram_gb:g} GB needed"
            if mem[1] < self.ram_gb:
                return f"{mem[1]:.0f} GB RAM free, {self.ram_gb:g} GB needed"
        busy = cpus_busy(1.0)
        n = os.cpu_count() or self.pool
        if busy is not None and busy + need + self.keep_free > n:
            return f"{busy:.0f} of {n} CPUs busy (measured), {need} + {self.keep_free} needed"
        return ""

    def _write(self) -> None:
        info = {"pid": os.getpid(), "label": self.label, "threads": self.threads, "ram_gb": round(self.ram_gb, 1),
                "phase": self.phase, "since": time.strftime("%Y-%m-%dT%H:%M:%S")}
        if self.earmark > self.threads:
            info["earmark"] = self.earmark
        tmp = self.path.with_name(self.path.stem + ".tmp")
        tmp.write_text(json.dumps(info))
        os.replace(tmp, self.path)

    def __enter__(self) -> "PoolRun":
        if self.pool <= 0:
            return self
        self.slot_dir.mkdir(parents=True, exist_ok=True)
        t0 = time.monotonic()
        announced = ""
        while True:
            with _Lock(self.slot_dir):
                why = self._fits(ledger(self.slot_dir))
                if not why:
                    self.path = self.slot_dir / f"run-{os.getpid()}-{uuid.uuid4().hex[:8]}.json"
                    self._write()
                    self.waited_s = time.monotonic() - t0
                    return self
            if self.timeout_s is not None and time.monotonic() - t0 > self.timeout_s:
                raise TimeoutError(f"{self.label}: no room in the run pool after {self.timeout_s} s ({why})")
            if why != announced:
                print(f"  waiting for the run pool: {why} ({self.slot_dir})", flush=True)
                announced = why
            time.sleep(self.poll_s)

    def set(self, threads: int, phase: str) -> None:
        """Lower what the run holds; it never rises here. Its earmark ends: the solve it was for is over."""
        self.threads, self.phase, self.earmark = max(1, min(int(threads), self.threads)), phase, 0
        if self.path is not None:
            with _Lock(self.slot_dir):
                self._write()

    def raise_to(self, phase: str) -> None:
        """Take the earmarked threads: the solve starts. Nothing changes for a run without an earmark."""
        if self.earmark <= self.threads:
            return
        self.threads, self.phase = self.earmark, phase
        if self.path is not None:
            with _Lock(self.slot_dir):
                self._write()

    def __exit__(self, *exc) -> None:
        if self.path is not None:
            try:
                self.path.unlink()
            except OSError:
                pass
            self.path = None


# ---- GAMS runs: the phase from the log

_SOLVER_START = re.compile(r"^--- Executing (?!after\b)\S+")                      # "--- Executing CPLEX (Solvelink=2): ..."
_BARRIER_END = re.compile(r"^\s*Barrier time\s*=", re.IGNORECASE)                 # CPLEX
_SOLVE_END = re.compile(r"^--- (Reading solution|Executing after solve|Restarting execution)", re.IGNORECASE)
_STEPPED = re.compile(r"^\s*\$\s*SET\s+(TIMESTEP|FIXBOH)\s+'?(\d+)", re.IGNORECASE | re.MULTILINE)


def runfile_solves_once(text: str) -> bool:
    """False for a stepped run, which solves once per step: ``$SET TIMESTEP <n>`` or ``$SET FIXBOH <n>``
    with n > 0 (the stepped runs of make_reference.py)."""
    return not any(int(m.group(2)) > 0 for m in _STEPPED.finditer(text))


class GamsWatch:
    """Follows a GAMS run: lowers the pool hold at the phases the log shows, and records the peak RAM.

    A run with an earmark (``PoolRun(earmark=...)``) takes it when the log shows a solver starting
    ("--- Executing <SOLVER>"), at its first solve.
    For a run with one SOLVE and CPLEX's log: at "Barrier time =" the run keeps
    ``AFTER_BARRIER_THREADS``, and when GAMS reads the solution back it keeps 1.
    Any other run (several SOLVEs, another solver) keeps what it took from its first solve to the end:
    its class, but ``HIGHS_SOLVE_THREADS`` with GAMS/HiGHS, whose earmark is that (``solve_hold``) and
    whose log has no such barrier line.
    """

    def __init__(self, run: PoolRun, log: Path, pid: int, single_solve: bool, poll_s: float = 2.0):
        self.run, self.log, self.pid = run, log, pid
        self.single_solve, self.poll_s = single_solve, poll_s
        self.ram = PeakRam(pid, poll_s)
        self.phases: list[tuple[float, str, int]] = []
        self._pos = 0
        self._after_barrier = False
        self._t0 = time.monotonic()

    def _mark(self, threads: int, phase: str) -> None:
        self.run.set(threads, phase)
        self.phases.append((round(time.monotonic() - self._t0, 1), phase, self.run.threads))

    @property
    def peak_ram_gb(self) -> float | None:
        """The run's peak RAM in GB, None if it was not measured."""
        return self.ram.gb

    def follow(self, proc) -> None:
        """Until ``proc`` (a Popen) ends: ``poll`` every ``poll_s`` seconds, and RAM samples in between."""
        while proc.poll() is None:
            self.poll()
            end = time.monotonic() + self.poll_s
            while (left := end - time.monotonic()) > 0:
                try:
                    proc.wait(timeout=min(left, self.ram.wait_s()))
                    return
                except subprocess.TimeoutExpired:
                    self.ram.sample()

    def poll(self) -> None:
        self.ram.sample()
        if not self.log.exists() or not (self.single_solve or self.run.earmark > self.run.threads):
            return
        try:
            with open(self.log, "r", errors="replace") as f:
                f.seek(self._pos)
                chunk = f.read()
                self._pos = f.tell()
        except OSError:
            return
        for ln in chunk.splitlines():
            if self.run.earmark > self.run.threads and _SOLVER_START.match(ln):
                self.run.raise_to("solve")
                self.phases.append((round(time.monotonic() - self._t0, 1), "solve", self.run.threads))
            if not self.single_solve:
                continue
            if not self._after_barrier and _BARRIER_END.match(ln):
                self._after_barrier = True
                self._mark(AFTER_BARRIER_THREADS, "crossover")
            elif self._after_barrier and _SOLVE_END.match(ln) and self.run.phase != "reporting":
                self._mark(1, "reporting")
