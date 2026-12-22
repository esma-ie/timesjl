"""Timing jobs for the TIMES job scheduler (James, 2 Dec 2026, q7; tq.py, sched.py).

    python reference/python/tq_jobs.py timing --ref <reference dir> --model TIMES-NZ-steady-v308 --quiet
    python reference/python/tq_jobs.py noise  --ref <reference dir> --model TIMES_Demo-demo12 -n 5

``timing`` queues scripts/p2_timing.jl for a model: TIMES.jl's seconds per stage, warm, against GAMS's
(its record is read when the job ends: the times go to ``tq report``, the ratios to GAMS set the order
of later jobs on that model). A timing job keeps one thread from start to end (``fixed``). With
``--quiet`` it runs with the machine to itself (``exclusive``) and not before ``--not-before`` (02:00):
the quiet window of the night. The queue's own jobs are let to end first; runs outside the queue are
waited for 2 hours, then the job runs anyway, and its result says how many CPUs were busy.

``noise`` measures how much a timing varies: the same timing ``-n`` times in the quiet window and
``-n`` times beside whatever else runs. ``tq spread "noise-*"`` then shows the spread of each: the
threshold for ``tq report --noise``, and the answer to whether timings need the quiet window.

Timings of both sides compare only when made on one machine (scripts/p2_timing.jl). The records stay
in the queue's folder (``records/``).

``--data all|used|lazy`` (18 Dec 2026): how p2_timing.jl holds the model's data before the timed steps
(Phase 2 lever 2). The option exists only in the p2_timing.jl of the branch ``phase2-speed``; main's
has none and measures as ``lazy`` (each set or parameter read in the first step that uses it), and
stops on an option it does not know. So the job is built for the commit it times: the scripts/p2_timing.jl
of that commit (``git show <commit>:scripts/p2_timing.jl``; the ``--repo`` checkout's HEAD, 22 Dec 2026),
not whatever file the checkout holds when the job is queued. Where that script takes ``--data``, the mode
is passed (default ``all``, the script's own default); where it does not, the mode is ``lazy`` and nothing
is passed, and asking for ``all`` or ``used`` there is refused. A checkout whose file and commit disagree
on ``--data`` (an uncommitted change) is refused too: the job runs the file and is kept under the commit.
Where git cannot give the commit's file (no git, no such commit), the checkout's file is read.
The modes ``all`` and ``used`` are part of the job's key (``timing-<model>-<variant>[-from-input]-data-<mode>``);
``lazy``, the measure of every record before 18 Dec 2026 and the only one of main's script, keeps the key
it always had (no suffix), so it stays one history and records of different modes never share one.

``--data all,used,lazy`` (22 Dec 2026; p2-q10, p2-q11): a comma list queues one job per mode, each with its
own key and history, ``all`` first. ``all`` is the headline figure: ``tq report`` shows the modes of one
timing together, ``all`` first and marked, and only an ``all`` record sets the model's ratio to GAMS in
``gaps.json`` (the order of later jobs) once there is one.

A bisect (``tq bisect``, ``tq report --bisect``) runs the job on older commits, each built for that commit's
own p2_timing.jl (sched.cmd_at, 22 Dec 2026): a job with ``--data`` is never run on a commit whose script
lacks it (the mode is never swapped: a lazy time does not compare with an ``all`` one), the line starts at
the first commit with ``--data``, and the report says that the change may be older than it.

Standard library only.
"""

from __future__ import annotations

import argparse
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sched  # noqa: E402
import tq  # noqa: E402

STAGES = {"presolve": ["model"], "input": ["prep", "coef", "model"]}
DATA_MODES = sched.DATA_MODES             # ("all", "used", "lazy"): all first, the headline


def script_takes_data(repo: Path, commit: str | None = None) -> bool:
    """Whether scripts/p2_timing.jl takes ``--data`` (phase2-speed's does, main's not yet): that of ``commit`` when
    one is given and git can give its file (sched.takes_data_at), else the checkout's file."""
    if commit:
        at = sched.takes_data_at(repo, commit)
        if at is not None:
            return at
    try:
        return sched.takes_data_text((Path(repo) / sched.P2_TIMING).read_text(encoding="utf-8", errors="replace"))
    except OSError:
        return False


def takes_data_for(repo: Path, commit: str | None) -> bool:
    """Whether the timing of ``commit`` takes ``--data``, from that commit's own scripts/p2_timing.jl (the queue-time
    check of 22 Dec 2026); the checkout's file where git cannot give it. Raises ValueError where ``commit`` is the
    checkout's HEAD and the checkout's file says otherwise (an uncommitted change): the job would run the file and
    be kept under the commit."""
    at = sched.takes_data_at(repo, commit) if commit else None
    if at is None:
        return script_takes_data(repo)
    if not sched.same_commit(head_commit(repo), commit):
        return at
    try:
        here = sched.takes_data_text((Path(repo) / sched.P2_TIMING).read_text(encoding="utf-8", errors="replace"))
    except OSError:
        here = at
    if here != at:
        raise ValueError(f"{sched.P2_TIMING} in {repo} {'takes' if here else 'has no'} --data, but at its commit "
                         f"{commit[:7]} it {'takes' if at else 'has none'}: an uncommitted change. Commit it or set it aside, "
                         "then queue the timing")
    return at


def data_modes(text: str | None) -> list[str | None]:
    """The modes of ``--data``: one, or a comma list (``all,used,lazy``), in the order all, used, lazy, each once;
    ``[None]`` when the option is not given (the default of the script)."""
    if text is None:
        return [None]
    asked = [x.strip() for x in str(text).split(",") if x.strip()]
    bad = [x for x in asked if x not in DATA_MODES]
    if bad or not asked:
        raise ValueError(f"--data {text}: one of {', '.join(DATA_MODES)}, or a comma list of them")
    return [m for m in DATA_MODES if m in asked]


def data_mode(data: str | None, takes_data: bool) -> str:
    """The data mode a timing measures: ``data`` (default ``all``) where the script takes ``--data``, else
    ``lazy``, the only one it measures; ``all`` or ``used`` asked of such a script is refused."""
    if data is not None and data not in DATA_MODES:
        raise ValueError(f"--data {data}: one of {', '.join(DATA_MODES)}")
    if takes_data:
        return data or "all"
    if data not in (None, "lazy"):
        raise ValueError(f"--data {data}: this checkout's scripts/p2_timing.jl has no --data option and measures "
                         "lazy only (the option is on the branch phase2-speed); time that checkout (--repo) or use --data lazy")
    return "lazy"


def head_commit(repo: Path) -> str | None:
    try:
        p = subprocess.run(["git", "-C", str(repo), "rev-parse", "HEAD"], capture_output=True, text=True, timeout=30)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return p.stdout.strip() if p.returncode == 0 else None


def timing_specs(records: Path, ref: str, model: str, *, repo: Path = sched.REPO, variant: str = "reduce_off",
                 start: str = "presolve", roots: list[str] | None = None, repeats: int = 3, count: int = 1,
                 quiet: bool = False, not_before: str | None = "02:00", prefix: str = "timing", priority: int = 60,
                 always: bool = False, julia: str = "julia", commit: str | None = None, extra: list[str] | None = None,
                 data: str | None = None, takes_data: bool | None = None) -> list[dict]:
    """The job specs of ``count`` runs of scripts/p2_timing.jl on one model. ``data``: the data mode, one (see the
    module's text; ``data_modes`` splits a comma list); ``takes_data``: whether the script takes ``--data`` (None:
    read from ``commit``'s scripts/p2_timing.jl in ``repo``, else the checkout's file)."""
    if start not in STAGES:
        raise ValueError(f"--from {start}: presolve or input")
    commit = commit or head_commit(repo)
    takes_data = takes_data_for(repo, commit) if takes_data is None else takes_data
    mode = data_mode(data, takes_data)
    key = f"{prefix}-{model}-{variant}" + ("" if start == "presolve" else f"-from-{start}") + ("" if mode == "lazy" else f"-data-{mode}")
    specs = []
    for k in range(1, count + 1):
        name = key if count == 1 else f"{key}-{k}"
        record = Path(records) / f"{name}-{(commit or 'nocommit')[:12]}.json"
        cmd = [julia, "-t", "1", f"--project={repo / 'test'}", str(repo / "scripts" / "p2_timing.jl"), str(ref),
               "--variant", variant, "--from", start, "--repeats", str(repeats), "--threads", "1"]
        if takes_data:
            cmd += ["--data", mode]
        for r in roots or []:
            cmd += ["--root", r]
        cmd += list(extra or []) + ["--out", str(record), model]
        spec = {"name": name, "key": key, "cmd": cmd, "kind": "timing", "threads": 1, "fixed": True, "model": model,
                "stages": STAGES[start], "commit": commit, "repo": str(repo), "record": str(record), "priority": priority,
                "always": always, "cwd": str(repo), "bisectable": True}       # it writes its log and its record only
        if quiet:
            spec["exclusive"] = True
            if not_before:
                spec["not_before"] = not_before
        specs.append(spec)
    return specs


def noise_specs(records: Path, ref: str, model: str, n: int = 5, **kw) -> list[dict]:
    """``n`` timings in the quiet window and ``n`` beside whatever runs, each always run."""
    kw = {**kw, "always": True, "count": n}
    return (timing_specs(records, ref, model, quiet=True, prefix="noise-quiet", **kw)
            + timing_specs(records, ref, model, quiet=False, prefix="noise-busy", **kw))


def main(argv=None) -> int:
    p = argparse.ArgumentParser(prog="tq_jobs.py", description="Queue timing jobs (scripts/p2_timing.jl) in the TIMES job scheduler.")
    p.add_argument("what", choices=("timing", "noise"))
    p.add_argument("--queue", type=Path, default=None, help="the queue's folder (default as tq)")
    p.add_argument("--ref", required=True, help="the reference folder (timesjl-reference)")
    p.add_argument("--model", required=True, action="append", help="a model of reference/suite.toml (may repeat)")
    p.add_argument("--variant", default="reduce_off")
    p.add_argument("--from", dest="start", default="presolve", choices=tuple(STAGES),
                   help="presolve: generation only; input: preprocessing, coefficients and generation")
    p.add_argument("--root", action="append", default=[], metavar="NAME=PATH", help="as scripts/p2_timing.jl (may repeat)")
    p.add_argument("--data", default=None, metavar="all|used|lazy[,...]",
                   help="how p2_timing.jl holds the data before the timed steps; default all where the timed commit's "
                        "p2_timing.jl takes --data (phase2-speed), else lazy, the only mode it has. A comma list "
                        "(all,used,lazy) queues one job per mode; all is the headline")
    p.add_argument("--repeats", type=int, default=3, help="warm repeats inside one run (default 3)")
    p.add_argument("-n", "--count", type=int, default=None, help="runs: 1 for timing, 5 each for noise")
    p.add_argument("--quiet", action="store_true", help="timing: the machine to itself, in the quiet window")
    p.add_argument("--not-before", default="02:00", help="when the quiet window opens (default 02:00; '' for now)")
    p.add_argument("--priority", type=int, default=60)
    p.add_argument("--always", action="store_true", help="run it even if the stages did not change since its last pass")
    p.add_argument("--again", action="store_true",
                   help="queue them even if the same timing on this commit is waiting, held or running (refused otherwise). "
                        "A daytime timing and a --quiet timing of one model have the same key: the second needs --again "
                        "while the first is open")
    p.add_argument("--repo", type=Path, default=sched.REPO, help="the checkout to time (default: this one)")
    p.add_argument("--julia", default="julia")
    p.add_argument("--plan", action="store_true", help="print the jobs, queue nothing")
    a = p.parse_args(argv)
    commit = head_commit(a.repo)              # the commit timed: its own p2_timing.jl says whether --data is taken
    try:
        modes = data_modes(a.data)
        takes = takes_data_for(a.repo, commit)
        for m in modes:                       # every mode checked before any job is queued
            data_mode(m, takes)
    except ValueError as e:
        p.error(str(e))
    q = sched.Queue(a.queue).init()
    records = q.dir / "records"
    specs = []
    for model in a.model:
        for mode in modes:                    # all first: the headline (p2-q10)
            kw = dict(repo=a.repo, variant=a.variant, start=a.start, roots=a.root, repeats=a.repeats, not_before=a.not_before or None,
                      priority=a.priority, julia=a.julia, data=mode, commit=commit, takes_data=takes)
            if a.what == "noise":
                specs += noise_specs(records, a.ref, model, n=a.count or 5, **kw)
            else:
                specs += timing_specs(records, a.ref, model, count=a.count or 1, quiet=a.quiet, always=a.always, **kw)
    if a.plan:
        for s in specs:
            print(s["name"], "|", " ".join(s["cmd"]))
        return 0
    records.mkdir(parents=True, exist_ok=True)
    refused = 0
    with q.lock():
        # The repeats of one call share a key and a commit on purpose (`tq spread` compares them), so each job is
        # checked against the jobs that were open before this call, not against its own repeats.
        before = q.load()
        for s in specs:
            twin = None if a.again else sched.open_twin({"key": s["key"], "commit": s.get("commit")}, before)
            if twin is not None:
                refused += 1
                print(f"tq_jobs: {tq.Refused(s, twin)}", file=sys.stderr)
                continue
            j = tq.add_job(q, s, a.repo, again=True)
            print(f"{j['id']}  {j['state']}  {j['note']}".rstrip())
    return tq.EXIT_REFUSED if refused else 0


if __name__ == "__main__":
    sys.exit(main())
