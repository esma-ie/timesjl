"""Windows side of the local cuOpt nightly (James's workstation).

Run by the scheduled task that register_nightly.ps1 creates:

    python scripts\\cuopt\\wsl2\\nightly_task.py [--distro Ubuntu-26.04] [--dir ~/git/TIMESjl]

It runs scripts/cuopt/wsl2/nightly_local.sh inside WSL2 and appends everything to
%LOCALAPPDATA%\\timesjl\\cuopt-nightly.log, holding 2 threads for the whole night (James,
27 Nov 2026, #207 d10: a cuOpt run on the GPU has no CPU-thread limit and reserves 2):

* When the TIMES job scheduler is running (James, 2 Dec 2026; reference/python/tq.py), the night
  is a job of its queue: 2 threads from start to end, and "light", so that a timing run in the
  quiet window does not wait for it. This script queues it and waits for it.
* Otherwise it reserves the 2 threads in the run pool itself (reference/python/runlimits.py,
  the pool make_reference.py uses) and waits until they are free, as before.

The reservation is made on the Windows side because WSL processes cannot
hold one: the pool's ledger records a Windows process id. Standard library only.
"""

from __future__ import annotations

import argparse
import datetime
import os
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO / "reference" / "python"))
from runlimits import PoolRun  # noqa: E402
import sched  # noqa: E402
import tq  # noqa: E402


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--distro", default="Ubuntu-26.04", help="WSL distribution (default Ubuntu-26.04)")
    ap.add_argument("--dir", default="~/git/TIMESjl", help="the TIMESjl checkout inside WSL (default ~/git/TIMESjl)")
    ap.add_argument("--wsl", default="wsl.exe", help=argparse.SUPPRESS)  # tests pass a stand-in
    ap.add_argument("--log", default=None, help="log file (default %%LOCALAPPDATA%%\\timesjl\\cuopt-nightly.log)")
    ap.add_argument("--threads", type=int, default=2,
                    help="threads reserved in the run pool for the night (default 2, a cuOpt run on the GPU)")
    ap.add_argument("--ram-gb", type=float, default=16.0, help="RAM reserved for the night (default 16 GB)")
    ap.add_argument("--slot-timeout-hours", type=float, default=6.0,
                    help="give up if the run pool has no room in this time (default 6)")
    ap.add_argument("--queue", default=None, help="the job scheduler's queue folder (default as tq)")
    ap.add_argument("--no-queue", action="store_true", help="reserve in the run pool even if a scheduler is running")
    ap.add_argument("--poll-s", type=float, default=30.0, help=argparse.SUPPRESS)
    a = ap.parse_args(argv)

    log = Path(a.log) if a.log else Path(os.environ.get("LOCALAPPDATA", str(Path.home()))) / "timesjl" / "cuopt-nightly.log"
    log.parent.mkdir(parents=True, exist_ok=True)
    script = f"bash {a.dir.rstrip('/')}/scripts/cuopt/wsl2/nightly_local.sh"
    cmd = [a.wsl, "-d", a.distro, "--", "bash", "-lc", script]

    def note(msg: str) -> None:
        with log.open("a", encoding="utf-8") as g:
            g.write(f"{datetime.datetime.now():%Y-%m-%d %H:%M:%S} [task] {msg}\n")

    q = sched.Queue(Path(a.queue) if a.queue else None)
    if not a.no_queue and tq.alive(q):
        with q.lock():
            job = tq.add_job(q, {"name": "cuopt-night", "cmd": cmd, "threads": a.threads, "fixed": True, "light": True,
                                 "ram_gb": a.ram_gb, "log": str(log), "always": True, "priority": 30, "env": {"WSL_UTF8": "1"}})
        note(f"job scheduler: queued as {job['id']} in {q.dir}, {a.threads} threads; running {' '.join(cmd)}")
        # as with the run pool: give up if it has not started in --slot-timeout-hours, or the scheduler is gone
        state, code = tq.wait_job(q, job["id"], start_timeout_s=a.slot_timeout_hours * 3600, poll_s=a.poll_s)
        if state == "cancelled":
            note(f"not run: cancelled in the queue (not started within {a.slot_timeout_hours:g} h, no scheduler, or by hand)")
            return 3
        note(f"exit code {code}")
        return int(code) if isinstance(code, int) else 1

    with log.open("a", encoding="utf-8") as f:
        def say(msg: str) -> None:
            f.write(f"{datetime.datetime.now():%Y-%m-%d %H:%M:%S} [task] {msg}\n")
            f.flush()

        try:
            with PoolRun("cuOpt nightly (WSL2)", a.threads, a.ram_gb, timeout_s=a.slot_timeout_hours * 3600) as slot:
                where = f"run pool {slot.path.name}, {a.threads} threads" if slot.path else "no run pool"
                say(f"{where} (waited {slot.waited_s:.0f} s); running {' '.join(cmd)}")
                env = dict(os.environ, WSL_UTF8="1")
                try:
                    p = subprocess.run(cmd, stdout=f, stderr=subprocess.STDOUT, env=env)
                except OSError as e:
                    say(f"could not start WSL: {e}")
                    return 2
                say(f"exit code {p.returncode}")
                return p.returncode
        except TimeoutError as e:
            say(str(e))
            return 3


if __name__ == "__main__":
    sys.exit(main())
