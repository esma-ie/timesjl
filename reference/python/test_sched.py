"""Tests for the TIMES job scheduler: the rules (sched.py) and the command and scheduler (tq.py).

No GAMS and no Julia. The rules are tested on made-up jobs and a made-up machine. The scheduler is
tested with small Python commands, one look (``tick``) at a time, in a queue folder and a ledger folder
of the test's own; the load and RAM of the machine are not measured.
"""

import contextlib
import io
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import sched  # noqa: E402
import tq  # noqa: E402
import tq_jobs  # noqa: E402
from sched import Cfg, Machine, Queue, new_job  # noqa: E402

NOW = 1_800_000_000.0


def job(name, k=0, **kw):
    j = new_job(name, ["x"], **kw)
    j["id"] = f"j{k:05d}-{name}"
    j["submitted"] = kw.get("submitted", NOW)
    return j


def machine(**kw):
    d = dict(cap=46, used=0, promised=0, free_measured=46, ram_total=500.0, ram_reserved=0.0, ram_avail=480.0)
    d.update(kw)
    return Machine(**d)


def names(jobs):
    return [j["name"] for j in jobs]


# ---------------------------------------------------------------- the stage table against the source
# reference/stages.toml says which stages a changed file counts for. The folders of src/ follow the GAMS
# files, not who calls whom, so a file of one stage's folder can hold a helper that another stage calls.
# `stage_crossings` reads the Julia source for such calls; the test below fails on any the table misses.
# It reads names only (no Julia is run): the names a file defines at the start of a line (functions,
# constants, types), and the files in other folders in which such a name appears in the code (not in
# comments, descriptions or other text between quotes). So the same word used for something else (a
# local variable of that name, say) is reported too: list that under SAME_WORD.
# What it cannot see: a definition that does not start its line (one inside a block such as `if` or
# `begin`), one made by a macro of the code's own or by `@eval`, and a call through `getfield` or a name
# built as text. So it helps to keep the table true; it does not prove it.

_N = r"[A-Za-z_][A-Za-z0-9_]*!?"
_MAC = r"(?:(?:[A-Za-z_][A-Za-z0-9_]*\.)*@[A-Za-z_][A-Za-z0-9_.]*\s+)*"      # @inline, Base.@kwdef, ... before a definition
_JL_DEF = tuple(re.compile(x, re.M) for x in (
    rf"^{_MAC}function\s+(?:TIMES\.)?({_N})\s*(?:[({{]|end\b|$)",              # function f(...), function f{T}(...), function f end
    rf"^{_MAC}(?:mutable\s+)?struct\s+({_N})", rf"^{_MAC}abstract\s+type\s+({_N})", rf"^{_MAC}primitive\s+type\s+({_N})",
    rf"^macro\s+({_N})",
    rf"^({_N})\s*(?:::[^=\n]+?)?\s*=(?![=>])"))                                # name = ...: a global without `const`
_JL_ONE_LINE = re.compile(rf"^{_MAC}(?:TIMES\.)?({_N})(?:\{{[^}}\n]*\}})?\(", re.M)   # f(...) = ...: the brackets are followed below
_JL_AFTER_ARGS = re.compile(r"\s*(?:::[^=\n]+?)?\s*(?:where\b[^=\n]*)?=(?![=>])")
_JL_CONST = re.compile(r"^const\s+([^=\n]+)=(?!=)", re.M)                      # const A = ..., const A, B = ..., const A::T = ...
_JL_ENUM = re.compile(r"^@enum\s+([^\n]+)", re.M)                              # @enum Name A B = 2 C: the type and its values
_JL_WORD = re.compile(_N)
_JL_SPECIAL = re.compile(r"""#|"|'""")
_JL_CHAR = re.compile(r"'(?:\\.[^'\n]{0,9}|[^'\\\n])'")
# the files that start each stage in turn: what they call says nothing about which stage calls it
STAGE_DRIVERS = ("src/TIMES.jl", "src/run.jl")
# (file, name): a file in another folder uses this word, but for something else; the text says why.
SAME_WORD = {
    ("src/dd/compile.jl", "gput!"): "the DD reader's own gput!, for its own types; the other stages call the state writer's (src/coef/state.jl)",
    ("src/coef/coef_shp.jl", "shape"): "a local variable there, the table SHAPE (src/prep/ppmain_dflt.jl, src/model/eqobj.jl, src/model/eqobjels.jl); "
                                       "the function shape is called in src/coef only",
    ("src/model/eqobjels.jl", "bdsig"): "a local variable there, the table BDSIG (src/coef/coef_ext.jl, src/coef/coef_obj.jl, src/ext/vda/resloadc.jl); "
                                        "the function bdsig is called in src/model only",
}


def _close(text: str, i: int) -> int:
    """The place just after the bracket that closes the round bracket opened before ``i`` (the end of the
    text if none does). Text between quotes is passed over."""
    depth, n = 1, len(text)
    while i < n:
        c = text[i]
        if c == "\\":
            i += 1
        elif c == '"':
            q = '"""' if text.startswith('"""', i) else '"'
            i += len(q)
            while i < n and not text.startswith(q, i):
                i += 2 if text[i] == "\\" else 1
            i += len(q) - 1
        elif c == "(":
            depth += 1
        elif c == ")":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return n


def julia_code(text: str) -> str:
    """A Julia file with its comments and its text between quotes taken out (descriptions, messages, the
    names of GAMS symbols), line for line. What a text takes from the code stays: ``"$name"`` and
    ``"$(f(x))"`` use ``name`` and ``f``."""
    out, i, n = [], 0, len(text)
    while i < n:
        m = _JL_SPECIAL.search(text, i)
        if not m:
            out.append(text[i:])
            break
        out.append(text[i:m.start()])
        i = m.start()
        if text.startswith("#=", i):                         # a comment over several lines: #= ... =#
            j = text.find("=#", i + 2)
            j = n if j < 0 else j + 2
            out.append("\n" * text.count("\n", i, j))
            i = j
        elif text[i] == "#":                                 # a comment: to the end of the line
            j = text.find("\n", i)
            i = n if j < 0 else j
        elif text[i] == "'":                                 # a character ('a'), or the transpose sign (x')
            c = _JL_CHAR.match(text, i)
            if c and not (i and (text[i - 1].isalnum() or text[i - 1] in "_)]}'.")):
                out.append("' '")
                i = c.end()
            else:
                out.append("'")
                i += 1
        else:                                                # text between quotes: "..." or """..."""
            q = '"""' if text.startswith('"""', i) else '"'
            as_written = bool(i) and (text[i - 1].isalnum() or text[i - 1] == "_")      # r"...", raw"...": no $ inside
            i += len(q)
            out.append('"')
            while i < n and not text.startswith(q, i):
                c = text[i]
                if c == "\\":
                    out.append("\n" if text[i + 1:i + 2] == "\n" else "")
                    i += 2
                elif c == "$" and not as_written and text[i + 1:i + 2] == "(":
                    j = _close(text, i + 2)
                    out.append(" " + julia_code(text[i + 2:j - 1]) + " ")
                    i = j
                elif c == "$" and not as_written and _JL_WORD.match(text, i + 1):
                    w = _JL_WORD.match(text, i + 1)
                    out.append(" " + w.group(0).rstrip("!") + " ")
                    i = w.end() - (1 if w.group(0).endswith("!") else 0)
                else:
                    out.append("\n" if c == "\n" else "")
                    i += 1
            out.append('"')
            i += len(q)
    return "".join(out)


def julia_names(text: str) -> tuple[set[str], set[str]]:
    """The names a Julia file defines at the start of a line, and every name its code uses. Comments and
    text between quotes are left out (``julia_code``); ``x.name`` (a field) and ``:name`` (a symbol) are
    not uses."""
    code = julia_code(text)
    defined = {m.group(1) for d in _JL_DEF for m in d.finditer(code)}
    for m in _JL_ONE_LINE.finditer(code):                    # f(x; y=1) = ..., f(x)::T = ..., f(x) where T = ...
        if _JL_AFTER_ARGS.match(code, _close(code, m.end())):
            defined.add(m.group(1))
    for m in _JL_CONST.finditer(code):
        defined.update(_JL_WORD.findall(re.sub(r"::[^,)=]+", "", m.group(1))))
    for m in _JL_ENUM.finditer(code):
        defined.update(w for w in _JL_WORD.findall(re.sub(r"::\s*[A-Za-z_0-9.{}]+", "", m.group(1))) if w != "begin")
    used = set()
    for m in _JL_WORD.finditer(code):
        before = code[max(0, m.start() - 6):m.start()]
        if (before.endswith(".") and not before.endswith("TIMES.")) or (before.endswith(":") and not before.endswith("::")):
            continue
        used.add(m.group(0))
    return defined, used


def stage_crossings(repo: Path, table: dict, same_word: dict | None = None) -> list[str]:
    """What the stage table misses: one line for each file of src/ that counts for some stages only while a
    file in another folder, which counts for other stages (or for all: shared code), uses a name it defines."""
    same_word = SAME_WORD if same_word is None else same_word
    names = {p.relative_to(repo).as_posix(): julia_names(p.read_text(encoding="utf-8")) for p in sorted((repo / "src").rglob("*.jl"))}
    said = []
    for f, (defined, _) in names.items():
        mine = sched.stages_of([f], table)
        if "*" in mine or not mine:
            continue                                         # it counts for every stage already (or is ignored)
        for g, (_, used) in names.items():
            if g in STAGE_DRIVERS or g.rsplit("/", 1)[0] == f.rsplit("/", 1)[0]:
                continue
            theirs = sched.stages_of([g], table)
            if "*" not in theirs and theirs <= mine:
                continue
            for name in sorted((defined & used) - {n for (ff, n) in same_word if ff == f}):
                who = "shared code, every stage" if "*" in theirs else "stage " + ", ".join(sorted(theirs))
                said.append(f"{f} counts for {', '.join(sorted(mine))} only, but {g} ({who}) uses its `{name}`")
    return said


class ChargeTests(unittest.TestCase):
    def test_what_a_job_is_charged_from_its_start(self):
        self.assertEqual(sched.start_charge(job("a", threads=12, gate=True)), 1)        # asks at the solve gate
        self.assertEqual(sched.start_charge(job("a", threads=12)), 12)                  # cannot ask
        self.assertEqual(sched.start_charge(job("a", threads=6, gate=True, fixed=True)), 6)   # a timing run
        self.assertEqual(sched.start_charge(job("a", threads=12, self_pooled=True)), 0)

    def test_grant(self):
        cfg = Cfg()
        self.assertEqual(sched.grant(12, 12, 20, 0, cfg), 12)
        self.assertEqual(sched.grant(12, 6, 20, 0, cfg), 6)              # the class, or what it used last time
        self.assertEqual(sched.grant(12, 12, 7, 0, cfg), 7)              # half or more: take it
        self.assertEqual(sched.grant(12, 12, 5, 0, cfg), 0)              # wait
        self.assertEqual(sched.grant(12, 12, 5, cfg.gate_patience_s, cfg), 5)
        self.assertEqual(sched.grant(12, 12, 0, cfg.gate_patience_s, cfg), 1)

    def test_the_next_grant_follows_what_the_solve_used(self):
        j = job("a", threads=12, gate=True)
        self.assertEqual(sched.solve_limit(j, {}), 12)
        self.assertEqual(sched.solve_limit(j, {"a": {"solve_cpus": 3.1, "solve_grant": 12}}), 4)
        self.assertEqual(sched.solve_limit(j, {"a": {"solve_cpus": 3.9, "solve_grant": 4}}), 8)     # it used its grant: more
        self.assertEqual(sched.solve_limit(j, {"a": {"solve_cpus": 11.5, "solve_grant": 12}}), 12)
        self.assertEqual(sched.solve_limit(j, {"a": {"solve_cpus": 0.4, "solve_grant": 12}}), 2)

    def test_a_solve_is_charged_what_it_uses(self):
        cfg = Cfg()
        self.assertEqual(sched.solve_charge(12, 1.2, 10, False, cfg), 12)      # the first minute: its grant
        self.assertEqual(sched.solve_charge(12, 1.2, 120, False, cfg), 3)
        self.assertEqual(sched.solve_charge(12, 11.7, 120, False, cfg), 12)
        self.assertEqual(sched.solve_charge(12, 1.2, 120, True, cfg), 12)      # a timing run keeps its class


class PlanTests(unittest.TestCase):
    def test_no_limit_on_the_number_of_jobs(self):
        jobs = [job(f"p{k}", k, gate=True, ram_gb=4) for k in range(30)]
        starts, why, booked = sched.plan(jobs, machine(), NOW, {}, Cfg(overbook=100))
        self.assertEqual(len(starts), 30)
        self.assertIsNone(booked)

    def test_threads_promised_to_solves_are_limited(self):
        jobs = [job(f"p{k}", k, gate=True, threads=12, ram_gb=4) for k in range(30)]
        starts, why, _ = sched.plan(jobs, machine(), NOW, {}, Cfg(overbook=1.5))
        self.assertEqual(len(starts), 5)                      # 5 x 12 promised <= 69; the sixth would pass it
        self.assertIn("promised", why[jobs[5]["id"]])

    def test_order(self):
        jobs = [job("late", 1, priority=60), job("big", 2, rung=4), job("small", 3, rung=0), job("first", 4, priority=10),
                job("failed", 5, failed_before=True), job("profile", 6, kind="profile"), job("timing-gap", 7, kind="timing", gap=9.0),
                job("timing", 8, kind="timing", gap=2.0)]
        order = sorted(jobs, key=lambda j: sched.sort_key(j, NOW, {}, Cfg()))
        self.assertEqual(names(order), ["first", "small", "failed", "profile", "timing-gap", "timing", "big", "late"])

    def test_waiting_raises_the_priority_within_its_lane(self):
        old = job("old", 1, priority=55, submitted=NOW - 2 * 3600)      # 9 points at most
        new = job("new", 2, priority=50)
        self.assertEqual(names(sorted([new, old], key=lambda j: sched.sort_key(j, NOW, {}, Cfg()))), ["old", "new"])
        # a job left from the night, however long it waited, does not pass a job a whole lane ahead
        left = job("left", 3, priority=70, submitted=NOW - 30 * 3600)
        today = job("today", 4, priority=60)
        self.assertEqual(names(sorted([left, today], key=lambda j: sched.sort_key(j, NOW, {}, Cfg()))), ["today", "left"])

    def test_a_large_job_sent_to_the_back_stays_there(self):
        cfg = Cfg()
        big = job("big", 1, ram_gb=300, priority=90, submitted=NOW - 9000, no_promote=True)
        self.assertFalse(sched.protected(big, NOW, {}, cfg))
        starts, _, _ = sched.plan([big, job("s1", 2, ram_gb=8), job("s2", 3, ram_gb=8)], machine(), NOW, {}, cfg)
        self.assertEqual(names(starts), ["s1", "s2", "big"])

    def test_a_large_job_is_booked_and_small_jobs_only_fill_the_gap(self):
        hist = {"A": {"wall_s": 1000.0}, "quick": {"wall_s": 100.0}, "long": {"wall_s": 5000.0}}
        a = job("A", 1, ram_gb=250, gate=True)
        a.update(state="running", started=NOW - 500, charge=1)
        m = machine(used=1, ram_reserved=250.0, ram_avail=230.0, running=1)       # 200 GB free now; 450 when A ends
        large = job("L", 2, ram_gb=300, gate=True, priority=10)
        jobs = [a, large, job("quick", 3, ram_gb=20, gate=True, priority=15), job("long", 4, ram_gb=170, gate=True, priority=20),
                job("unknown-small", 5, ram_gb=10, gate=True, priority=30), job("unknown-big", 6, ram_gb=160, gate=True, priority=40)]
        starts, why, booked = sched.plan(jobs, m, NOW, hist, Cfg())
        self.assertEqual(booked["name"], "L")
        self.assertAlmostEqual(booked["at"], NOW + 500)
        self.assertEqual(names(starts), ["quick", "unknown-small"])     # ends in time; leaves the booked room alone
        self.assertEqual(why[jobs[3]["id"]], "would delay L")           # both fit now, and would still hold L's RAM when A ends
        self.assertEqual(why[jobs[5]["id"]], "would delay L")

    def test_room_held_by_runs_outside_the_queue_only_short_jobs_pass(self):
        hist = {"quick": {"wall_s": 100.0}, "hour": {"wall_s": 3600.0}}
        m = machine(ram_avail=100.0)                                   # others hold the RAM: no running job frees it
        jobs = [job("L", 1, ram_gb=300, priority=10), job("quick", 2, ram_gb=10), job("hour", 3, ram_gb=10), job("unknown", 4, ram_gb=10)]
        starts, why, booked = sched.plan(jobs, m, NOW, hist, Cfg())
        self.assertIsNone(booked["at"])
        self.assertEqual(names(starts), ["quick"])

    def test_a_large_job_that_waited_two_hours_is_at_the_head(self):
        cfg = Cfg()
        big = job("big", 1, ram_gb=300, priority=90, submitted=NOW - 7300)
        self.assertTrue(sched.protected(big, NOW, {}, cfg))
        self.assertFalse(sched.protected(job("small", 2, ram_gb=8, submitted=NOW - 7300), NOW, {}, cfg))
        self.assertFalse(sched.protected(dict(big, protect_after_s=0), NOW, {}, cfg))      # switched off for this job
        order = sorted([job("top", 4, priority=1), big], key=lambda j: sched.sort_key(j, NOW, {}, cfg))
        self.assertEqual(names(order), ["big", "top"])

    def test_a_deadline_protects_any_job(self):
        j = job("d", 1, est_s=3600, deadline=NOW + 4000)
        self.assertTrue(sched.protected(j, NOW, {}, Cfg()))                       # 4000 - 3600 - 600 < 0
        self.assertFalse(sched.protected(job("d", 1, est_s=600, deadline=NOW + 4000), NOW, {}, Cfg()))

    def test_while_large_jobs_wait_and_none_runs_the_first_is_at_the_head(self):
        jobs = [job(f"s{k}", k, ram_gb=100.0 if k == 0 else 8, priority=20) for k in range(1, 4)] + [job("L", 9, ram_gb=300, priority=80)]
        starts, _, _ = sched.plan(jobs, machine(), NOW, {}, Cfg())
        self.assertEqual(names(starts)[0], "L")
        # one runs already: the order is the queue's
        r = job("R", 10, ram_gb=150)
        r.update(state="running", started=NOW, charge=1)
        jobs2 = [job("s", 1, priority=20, ram_gb=8), job("L2", 2, ram_gb=120, priority=80), r]
        starts, _, _ = sched.plan(jobs2, machine(used=1, ram_reserved=150, ram_avail=330, running=1), NOW, {}, Cfg())
        self.assertEqual(names(starts), ["s", "L2"])

    def test_a_timing_run_with_the_machine_to_itself(self):
        cfg = Cfg()
        t = job("t", 1, exclusive=True, fixed=True, threads=6, priority=1)
        self.assertEqual(sched.fits(t, machine(), {}, cfg), "")
        self.assertIn("to itself", sched.fits(t, machine(running=1), {}, cfg))
        self.assertIn("to itself", sched.fits(t, machine(others=1), {}, cfg))
        self.assertIn("to itself", sched.fits(t, machine(busy=9.0), {}, cfg))
        self.assertIn("to itself", sched.fits(job("x", 2), machine(exclusive_running=True), {}, cfg))
        # it waits for the running job; nothing long starts ahead of it
        r = job("R", 3, est_s=600)
        r.update(state="running", started=NOW, charge=1)
        starts, why, booked = sched.plan([r, t, job("long", 4, est_s=7200, gate=True), job("short", 5, est_s=60, gate=True)],
                                         machine(used=1, running=1), NOW, {}, cfg)
        self.assertEqual(booked["name"], "t")
        self.assertEqual(names(starts), ["short"])

    def test_the_quiet_window(self):
        cfg = Cfg()
        t = job("t", 1, exclusive=True, fixed=True, threads=1, priority=90)
        self.assertTrue(sched.protected(t, NOW, {}, cfg))                    # at the head once its time has come
        # runs outside the queue: it waits for them 2 hours, then runs anyway; the queue's own jobs it always waits for
        self.assertIn("outside the queue", sched.fits(t, machine(others=1), {}, cfg, NOW + 60))
        self.assertIn("CPUs busy", sched.fits(t, machine(busy=20.0), {}, cfg, NOW + 60))
        self.assertEqual(sched.fits(t, machine(others=1, busy=20.0), {}, cfg, NOW + cfg.quiet_patience_s + 1), "")
        self.assertIn("jobs of the queue", sched.fits(t, machine(running=1), {}, cfg, NOW + cfg.quiet_patience_s + 1))
        late = job("late", 2, exclusive=True, not_before=NOW + 3600)         # its patience starts when the window opens
        self.assertIn("outside the queue", sched.fits(late, machine(others=1), {}, cfg, NOW + cfg.quiet_patience_s + 1))

    def test_threads_earmarked_by_gams_runs_outside_the_queue(self):
        cfg = Cfg()
        m = machine(used=22, earmarked=24)                                   # nothing free beyond what GAMS will take
        self.assertEqual(sched.fits(job("short", 1, gate=True, est_s=600), m, {}, cfg), "")    # 1 thread, ends soon: may start on them
        self.assertIn("46 of 46 threads charged, 1 needed", sched.fits(job("long", 2, gate=True, est_s=7200), m, {}, cfg))
        self.assertIn("46 of 46 threads charged, 1 needed", sched.fits(job("unknown", 3, gate=True), m, {}, cfg))
        self.assertIn("46 of 46 threads charged, 6 needed", sched.fits(job("six", 4, threads=6, est_s=60), m, {}, cfg))

    def test_a_solve_whose_time_is_compared_waits_for_all_its_threads(self):
        cfg = Cfg()
        self.assertEqual(sched.grant(12, 12, 7, 0, cfg, full=True), 0)
        self.assertEqual(sched.grant(12, 12, 7, cfg.gate_patience_s * 10, cfg, full=True), 0)
        self.assertEqual(sched.grant(12, 12, 12, 0, cfg, full=True), 12)

    def test_after_and_not_before(self):
        a, b = job("a", 1), job("b", 2, after=["a"])
        c = job("c", 3, not_before=NOW + 60)
        starts, why, _ = sched.plan([a, b, c], machine(), NOW, {}, Cfg())
        self.assertEqual(names(starts), ["a"])
        self.assertEqual(why[b["id"]], "after a")
        self.assertIn("not before", why[c["id"]])
        starts, _, _ = sched.plan([b, c], machine(), NOW + 61, {}, Cfg())           # a is over
        self.assertEqual(names(starts), ["b", "c"])

    def test_the_same_proof_on_the_same_commit_is_seen_while_it_is_open(self):
        full = "890cfe1" + "a" * 33
        self.assertTrue(sched.same_commit(full, full))
        self.assertTrue(sched.same_commit("890cfe1", full) and sched.same_commit(full.upper(), "890cfe1"))   # a short and a full id
        self.assertFalse(sched.same_commit("890cfe", full))                # too short to tell
        self.assertFalse(sched.same_commit("890cfe2", full))
        self.assertFalse(sched.same_commit("feature", "feature-x"))        # names are compared as they are written
        self.assertTrue(sched.same_commit("main", "main"))
        self.assertFalse(sched.same_commit(None, None) or sched.same_commit("", full) or sched.same_commit(full, None))
        new = job("gate-demo12-again", 9, key="gate-demo12", commit=full)
        other = [job("gate-demo12", 1, key="gate-demo12", commit="1234567" + "b" * 33),            # another commit
                 job("gate-otus", 2, key="gate-otus", commit=full),                                # another key
                 job("gate-demo12", 3, key="gate-demo12"),                                         # no commit: cannot be told
                 job("gate-demo12", 4, key="gate-demo12", commit=full, state="done")]              # over
        self.assertIsNone(sched.open_twin(new, other))
        for state in ("waiting", "held", "running"):
            twin = job("gate-demo12", 5, key="gate-demo12", commit="890cfe1", state=state)
            self.assertIs(sched.open_twin(new, other + [twin]), twin)
        self.assertIsNone(sched.open_twin(new, [new]))                                             # not its own twin
        self.assertIsNone(sched.open_twin(job("x", 6, key="gate-demo12"), [job("y", 7, key="gate-demo12", commit=full)]))

    def test_a_failure_cancels_the_higher_rungs_of_its_ladder(self):
        f = job("demo", 1, group="c1", ladder=True, rung=0)
        jobs = [job("otus", 2, group="c1", ladder=True, rung=3), job("jrc", 3, group="c1", ladder=True, rung=4),
                job("other", 4, group="c2", ladder=True, rung=4), job("same-rung", 5, group="c1", ladder=True, rung=0)]
        self.assertEqual(names(sched.after_failure(f, jobs)), ["otus", "jrc"])
        self.assertEqual(sched.after_failure(job("demo", 1, group="c1", rung=0), jobs), [])


class LearningTests(unittest.TestCase):
    TABLE = {"ignore": ["docs/", "*.md"], "stage": {"dd": ["src/dd/"], "prep": ["src/prep/"], "model": ["src/model/"]}}

    def test_stages_of_changed_files(self):
        t = self.TABLE
        self.assertEqual(sched.stages_of(["docs/x.html", "README.md"], t), set())
        self.assertEqual(sched.stages_of(["src/dd/compile.jl", "docs/a.md"], t), {"dd"})
        self.assertEqual(sched.stages_of(["src/dd/compile.jl", "src/run.jl"], t), {"*"})        # shared code: every stage
        self.assertEqual(sched.stages_of(["src\\prep\\interp.jl"], t), {"prep"})

    def test_a_file_that_every_stage_uses_counts_for_every_stage(self):
        t = {**self.TABLE, "every_stage": ["src/model/gams_data.jl", "docs/shared.md"]}
        self.assertEqual(sched.stages_of(["src/model/gams_data.jl"], t), {"*"})                 # not "model" only
        self.assertEqual(sched.stages_of(["src/model/eqcombal.jl"], t), {"model"})              # its neighbours as before
        self.assertEqual(sched.stages_of(["docs/shared.md"], t), {"*"})                         # it wins over `ignore` too
        self.assertEqual(sched.stages_of(["docs/x.md", "src\\model\\gams_data.jl"], t), {"*"})

    def test_the_stage_table_of_the_repository_loads(self):
        t = sched.load_stages()
        self.assertEqual(sched.stages_of(["src/coef/coef_ext.jl"], t), {"coef"})
        self.assertEqual(sched.stages_of(["src/prep/ppmain_flo.jl"], t), {"prep"})
        self.assertEqual(sched.stages_of(["src/model/eqcombal.jl"], t), {"model"})
        self.assertEqual(sched.stages_of(["scripts/m13_gate.jl"], t), {"*"})
        self.assertEqual(sched.stages_of(["docs/decisions.md"], t), set())
        # the data layer and the state writer are called by every stage, whatever folder they are in
        self.assertEqual(sched.stages_of(["src/model/gams_data.jl"], t), {"*"})
        self.assertEqual(sched.stages_of(["src/coef/state.jl"], t), {"*"})
        # the reports are the last stage: a change there reaches no other stage
        self.assertEqual(sched.stages_of(["src/report/report.jl", "src/report/rpt_obj.jl"], t), {"report"})
        self.assertEqual(sched.stages_of(["src/model/solution.jl"], t), {"model", "solve", "report"})

    def test_a_job_whose_stages_did_not_change_is_skipped(self):
        with tempfile.TemporaryDirectory() as d:
            def git(*a):
                return subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                      capture_output=True, text=True, check=True).stdout.strip()
            git("init", "-q")
            for f in ("src/dd/a.jl", "src/prep/b.jl", "src/run.jl", "docs/x.md"):
                (Path(d) / f).parent.mkdir(parents=True, exist_ok=True)
                (Path(d) / f).write_text("1")
            git("add", "."), git("commit", "-q", "-m", "c0")
            c0 = git("rev-parse", "HEAD")
            (Path(d) / "src/dd/a.jl").write_text("2"), (Path(d) / "docs/x.md").write_text("2")
            git("commit", "-q", "-am", "c1")
            c1 = git("rev-parse", "HEAD")
            (Path(d) / "src/run.jl").write_text("2")
            git("commit", "-q", "-am", "c2")
            c2 = git("rev-parse", "HEAD")
            hist = {"p": {"last_pass_commit": c0}}
            def why(stages, commit, **kw):
                return sched.unchanged_since(job("p", stages=stages, commit=commit, **kw), hist, Path(d), self.TABLE)
            self.assertIn("no change in prep", why(["prep"], c1))
            self.assertEqual(why(["dd", "prep"], c1), "")                  # the DD reader changed
            self.assertEqual(why(["prep"], c2), "")                        # shared code changed
            self.assertIn("already", why(["prep"], c0))
            self.assertEqual(why(["prep"], c1, always=True), "")           # the night
            self.assertEqual(why([], c1), "")                              # no stages given: run
            self.assertEqual(sched.unchanged_since(job("q", stages=["prep"], commit=c1), hist, Path(d), self.TABLE), "")   # never passed
            self.assertEqual(why(["prep"], "0" * 40), "")                  # git cannot tell: run

    def test_helpers_of_every_stage_and_the_report_stage_in_the_repository_table(self):
        """With reference/stages.toml as it is: a change to the state writer (in src/coef/) re-runs a
        preprocessing job; a change to the reports re-runs report jobs only; a change to an equation file
        re-runs a model job and a whole run with its reports, not a job of the reports alone."""
        table = sched.load_stages()
        with tempfile.TemporaryDirectory() as d:
            def git(*a):
                return subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                      capture_output=True, text=True, check=True).stdout.strip()
            def commit(*files):
                for f in files:
                    (Path(d) / f).parent.mkdir(parents=True, exist_ok=True)
                    with open(Path(d) / f, "a") as g:
                        g.write("1\n")
                git("add", "."), git("commit", "-q", "-m", "c")
                return git("rev-parse", "HEAD")
            git("init", "-q")
            everything = ("src/coef/state.jl", "src/coef/coef_ext.jl", "src/prep/ppmain_flo.jl", "src/model/eqcombal.jl",
                          "src/report/report.jl")
            c0 = commit(*everything)
            hist = {"p": {"last_pass_commit": c0}}
            def skipped(stages, c):
                return bool(sched.unchanged_since(job("p", stages=stages, commit=c), hist, Path(d), table))
            c = commit("src/coef/coef_ext.jl")                             # a file of the coefficients alone
            self.assertEqual((skipped(["prep"], c), skipped(["coef"], c)), (True, False))
            git("reset", "-q", "--hard", c0)
            c = commit("src/coef/state.jl")                                # the state writer: every stage calls it
            self.assertEqual([skipped([s], c) for s in ("dd", "prep", "coef", "model", "solve", "report")], [False] * 6)
            git("reset", "-q", "--hard", c0)
            c = commit("src/report/report.jl")                             # the reports: no model proof runs again
            self.assertEqual([skipped(s, c) for s in (["prep"], ["coef"], ["model"], ["prep", "coef", "model", "solve"])], [True] * 4)
            self.assertEqual((skipped(["report"], c), skipped(["model", "solve", "report"], c)), (False, False))
            git("reset", "-q", "--hard", c0)
            c = commit("src/model/eqcombal.jl")                            # an equation file
            self.assertEqual((skipped(["model"], c), skipped(["dd", "prep", "coef", "model", "solve", "report"], c)), (False, False))
            self.assertTrue(skipped(["report"], c))                        # the reports on GAMS's own solution build no model

    LOG = ("== OTCGEN-gc_ref/reduce_off DD files -> input: PASS (824 sets and parameters, 10441 labels; compiled in 11.6 s, written in 27.1 s, 0 compile warnings)\n"
           "== OTCGEN-gc_ref/reduce_off input -> ppm: PASS (823 symbols, 11652425 GAMS records; prelv -> ppm in 102.9 s)\n"
           "== OTCGEN-gc_ref/reduce_off QA log at presolve: FAIL (line 1: TIMES.jl \"x\", GAMS \"y\")\n"
           "== OTCGEN-gc_ref/reduce_off model vs GAMS's matrix: PASS (1257132 rows, 1507223 columns; generated in 651.0 s)\n"
           "== OTCGEN-gc_ref/reduce_off: whole run 3029.9 s (wall time)\nanother line in 5 s\n")

    def test_times_and_verdicts_of_a_log(self):
        times, verdicts = sched.log_metrics(self.LOG)
        self.assertEqual(verdicts, {"PASS": 3, "FAIL": 1, "REFUSED": 0})
        self.assertEqual(times["OTCGEN-gc_ref/reduce_off DD files -> input | compiled"], 11.6)
        self.assertEqual(times["OTCGEN-gc_ref/reduce_off DD files -> input | written"], 27.1)
        self.assertEqual(times["OTCGEN-gc_ref/reduce_off input -> ppm | prelv -> ppm"], 102.9)
        self.assertEqual(times["OTCGEN-gc_ref/reduce_off model vs GAMS's matrix | generated"], 651.0)
        self.assertEqual(times["OTCGEN-gc_ref/reduce_off | whole run"], 3029.9)
        self.assertEqual(len(times), 5)
        # run_model's lines: no verdict; the folder before "in 17.2 s" is not a step
        times, verdicts = sched.log_metrics("== demo12: compiled in 6.2 s (0 compile warnings), input written to C:\Temp\jl_XcnCkm in 17.2 s\n"
                                            "== demo12: model generated in 13.3 s: 3233 rows, 4485 columns\n"
                                            "== demo12: HiGHS OPTIMAL in 2.0 s, objective 2.39e7\n")
        self.assertEqual(times, {"demo12 | compiled": 6.2, "demo12 | model generated": 13.3, "demo12 | HiGHS OPTIMAL": 2.0})
        self.assertEqual(sum(verdicts.values()), 0)

    def test_report(self):
        def res(k, commit, gen, ppm, state="done", fail=0):
            return {"id": f"j{k}", "key": "dd-X", "state": state, "exit": 0, "commit": commit, "wall_s": 100.0 + k, "ended": k,
                    "times": {"X | generated": gen, "X | ppm": ppm}, "verdicts": {"FAIL": fail}}
        r = sched.report([res(1, "aaa", 600.0, 100.0), res(2, "bbb", 300.0, 103.0), res(3, "bbb", 310.0, 130.0, fail=1)])
        self.assertEqual([x["what"] for x in r["hot"]], ["X | generated", "X | ppm"])
        self.assertEqual([(x["what"], x["was_s"], x["now_s"]) for x in r["slower"]], [("X | ppm", 100.0, 130.0)])   # against commit aaa
        self.assertEqual([(x["what"], x["change"]) for x in r["faster"]], [("X | generated", -0.483)])
        self.assertEqual(r["failing"][0]["fail"], 1)
        self.assertEqual(sched.report([res(1, "aaa", 600.0, 100.0), res(2, "bbb", 630.0, 101.0)])["slower"], [])    # within the noise

    def test_a_timing_record_gives_seconds_and_ratios_to_gams(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "r.json"
            f.write_text(json.dumps({"meta": {"model": "M"}, "ratio": {"generate": 3.0},
                                     "julia": {"prep_s": {"min": 40.0, "median": 44.0}, "coef_s": {"min": 9.0}, "generate_s": {"min": 30.0}},
                                     "gams": {"prep_s": 10.0, "coef_s": None, "generate_s": 10.0}}))
            times, ratios, model = sched.record_metrics(f)
            self.assertEqual((times, ratios, model), ({"M | prep": 40.0, "M | coef": 9.0, "M | model": 30.0}, {"prep": 4.0, "model": 3.0}, "M"))
            f.write_text("{}")
            self.assertEqual(sched.record_metrics(f), ({}, {}, None))
            self.assertEqual(sched.record_metrics(Path(d) / "none.json"), ({}, {}, None))
        gaps = {"M": {"ratios": {"prep": 4.0, "model": 3.0}}}
        self.assertEqual(sched.gap_for(job("a", model="M", stages=["model", "solve"]), gaps), 3.0)
        self.assertEqual(sched.gap_for(job("a", model="M"), gaps), 4.0)                 # no stages named: the largest
        self.assertEqual(sched.gap_for(job("a", model="other"), gaps), 0.0)

    # the last line of scripts/gate_exit.jl, as test/unit/test_gate_exit.jl has it
    GATE_END = "g.jl: exit code 1 (a comparison failed): 2 comparisons passed, 1 failed, 0 refused [job j1]\n"
    GATE_BROKE = "g.jl: exit code 1 (a comparison failed; the script ended in an error): 2 comparisons passed, 1 failed, 0 refused, 1 error [job j1]\n"

    def test_the_last_line_of_a_gate_script(self):
        self.assertNotIn("exit_line", sched.log_metrics(self.LOG)[1])                     # an older log
        times, verdicts = sched.log_metrics(self.LOG + self.GATE_END + "[pool_run] exit code 1\n")
        self.assertEqual((len(times), verdicts), (5, {"PASS": 3, "FAIL": 1, "REFUSED": 0, "exit_line": {"j1": 1}}))
        self.assertEqual(sched.log_metrics(self.LOG + self.GATE_BROKE + "ERROR: boom\n")[1]["exit_line"], {"j1": "error"})
        two = self.GATE_END + self.GATE_END.replace("code 1", "code 4").replace("j1", "j2") + self.GATE_END.replace(" [job j1]", "")
        self.assertEqual(sched.log_metrics(two)[1]["exit_line"], {"j1": 1, "j2": 4, "": 1})     # two jobs on one log; one run by hand

    def test_a_line_without_a_compared_symbol_is_no_verdict(self):
        """scripts/m13_gate.jl and m13_probe.jl where a dump holds none of the symbols (test/unit/test_gate_exit.jl)."""
        times, verdicts = sched.log_metrics(
            "== M/reduce_off input -> presolve: no symbol compared (0 symbols, 823 of the start dump are not in this one, 0 GAMS records; coef -> presolve in 0.1 s)\n"
            "== M/reduce_off: M1.3 chain PASS to presolve (TIMES.jl 0.4 s; no symbol compared at presolve)\n"
            "== M/reduce_off bnd_data: no symbol compared (0 symbols, 0 GAMS records at presolve, 0.02 s)\n"
            "== M/reduce_off input -> coef: PASS (949 symbols, 3 of the start dump are not in this one, 9 GAMS records; ppm -> coef in 0.3 s)\n")
        self.assertEqual(verdicts, {"PASS": 1, "FAIL": 0, "REFUSED": 0})
        self.assertEqual(times, {"M/reduce_off input -> presolve | coef -> presolve": 0.1, "M/reduce_off input -> coef | ppm -> coef": 0.3})

    def test_the_times_of_a_job_count_if_its_script_came_to_its_own_end(self):
        def res(state, code, said=None, fail=0):
            return {"id": "j1", "state": state, "exit": code, "verdicts": {"FAIL": fail, **({} if said is None else {"exit_line": {"j1": said}})}}
        for code in (1, 4, 5):
            self.assertTrue(sched.timed(res("failed", code, code)))                         # 1 without a FAIL line too: a CHECK line
        self.assertTrue(sched.timed(res("done", 0, 0)) and sched.timed({"state": "done", "exit": 0}))
        self.assertFalse(sched.timed(res("failed", 1, "error", fail=1)))                    # broke off after a FAIL line
        self.assertFalse(sched.timed(res("failed", 1, fail=1)))                             # the same, before gate_exit or in another script
        self.assertFalse(sched.timed(res("failed", None, fail=1)) or sched.timed(res("failed", -9, 1, fail=1)))   # killed
        self.assertFalse(sched.timed(res("failed", 4)) or sched.timed(res("failed", 5)))    # a code alone says nothing
        self.assertFalse(sched.timed(res("cancelled", None, 1, fail=1)))
        other = {"FAIL": 1, "exit_line": {"j2": 1}}                                         # another job's line in the same log
        self.assertFalse(sched.timed({"id": "j1", "state": "failed", "exit": 1, "verdicts": other}))
        self.assertTrue(sched.timed({"id": "j1", "state": "done", "exit": 0, "verdicts": other}))

    def test_a_job_that_broke_off_is_in_no_table(self):
        """The case of the first reading: cut off at 30 s after a FAIL line, between two whole runs."""
        rs = [{"id": f"j{k}", "key": "chain-M", "state": "failed", "exit": 1, "commit": "c1", "times": {"M | ppm": t},
               "verdicts": {"FAIL": 1, "exit_line": {f"j{k}": said}}} for k, (said, t) in enumerate([(1, 10.0), (1, 10.2), ("error", 99.0)])]
        self.assertEqual([x["n"] for x in sched.spread(rs)], [2])
        bis = {"key": "chain-M", "what": "whole job", "from": "a", "to": "c", "order": ["b"]}
        rs = [{"id": c, "key": "bisect:chain-M" if c == "b" else "chain-M", "state": "failed", "exit": 1, "commit": c, "times": {},
               "wall_s": t, "ended": k, "verdicts": {"FAIL": 1, "exit_line": {c: "error" if c == "b" else 1}},
               "bisect": bis if c == "b" else None} for k, (c, t) in enumerate([("a", 210.0), ("b", 30.0), ("c", 300.0)])]
        (t,) = [t for t in sched.bisect_table(rs) if t["what"] == "whole job"]
        self.assertEqual(([x["s"] for x in t["rows"]], t["first_slower"], t["open"]), ([210.0, None, 300.0], "c", 1))

    def test_a_job_that_broke_off_is_not_in_the_report_of_times(self):
        """The case of the second reading: whole 300 s, broken off at 30 s, whole 301 s, on three commits."""
        def res(k, s, said, commit):
            return {"id": f"j{k}", "key": "chain-M", "state": "failed", "exit": 1, "commit": commit, "wall_s": s, "ended": k,
                    "times": {"M | ppm": s - 10}, "verdicts": {"FAIL": 1, "exit_line": {f"j{k}": said}}}
        rs = [res(1, 300.0, 1, "a"), res(2, 30.0, "error", "b"), res(3, 301.0, 1, "c")]
        for some, last in ((rs, 291.0), (rs[:2], 290.0)):                                   # the broken one between, and last
            r = sched.report(some)
            self.assertEqual((r["faster"], r["slower"]), ([], []))
            self.assertEqual([x["s"] for x in r["hot"]], [last])
        self.assertEqual([(x["state"], x["exit"], x["commit"]) for x in r["failing"]], [("failed", 1, "b")])      # listed, without a time
        r = sched.report([rs[0], rs[1], res(3, 400.0, 1, "c")])
        self.assertEqual([(x["what"], x["was_s"], x["now_s"], x["from"]) for x in r["slower"]],
                         [("M | ppm", 290.0, 390.0, "a"), ("whole job", 300.0, 400.0, "a")])       # against the last whole run

    def test_spread(self):
        def res(k, key, s, commit="c1", busy=0.0, state="done"):
            return {"id": f"j{k}", "key": key, "state": state, "commit": commit, "times": {"M | model": s}, "busy_at_start": busy}
        rs = [res(1, "noise-quiet-M", 10.0), res(2, "noise-quiet-M", 10.2), res(3, "noise-quiet-M", 10.4),
              res(4, "noise-busy-M", 10.0, busy=30), res(5, "noise-busy-M", 13.0, busy=40), res(6, "noise-busy-M", 99.0, state="failed"),
              res(7, "once", 5.0), res(8, "noise-quiet-M", 50.0, commit="c2")]
        rows = {x["job"]: x for x in sched.spread(rs)}
        self.assertEqual(set(rows), {"noise-quiet-M", "noise-busy-M"})                  # run twice or more on one commit
        self.assertEqual((rows["noise-quiet-M"]["n"], rows["noise-quiet-M"]["median_s"], rows["noise-quiet-M"]["spread"]), (3, 10.2, 0.039))
        self.assertEqual((rows["noise-busy-M"]["spread"], rows["noise-busy-M"]["busy_cpus"]), (0.261, 35.0))
        self.assertEqual([x["job"] for x in sched.spread(rs, ["*quiet*"])], ["noise-quiet-M"])

    def test_which_commit_made_it_slower(self):
        b = {"key": "dd-X", "what": "X | generated", "from": "a0", "to": "a4", "order": ["a1", "a2", "a3", "a4"]}
        def res(k, commit, s, bisect=None):
            return {"id": f"j{k}", "key": "bisect:dd-X" if bisect else "dd-X", "state": "done", "commit": commit, "ended": k,
                    "times": {"X | generated": s}, "wall_s": 1.0, "bisect": bisect}
        rs = [res(1, "a0", 100.0), res(2, "a4", 150.0), res(3, "a1", 101.0, b), res(4, "a3", 149.0, b)]
        (t,) = sched.bisect_table(rs)
        self.assertEqual([(x["commit"], x["s"]) for x in t["rows"]], [("a0", 100.0), ("a1", 101.0), ("a2", None), ("a3", 149.0), ("a4", 150.0)])
        self.assertEqual((t["first_slower"], t["open"]), ("a3", 1))
        self.assertEqual(sched.bisect_table(rs[:2]), [])
        # another time of the job that is slower on the last commit gets its table too
        for r, other in zip(rs, (5.0, 9.0, 8.9, 9.1)):
            r["times"]["X | prep"] = other
        tables = {t["what"]: t for t in sched.bisect_table(rs)}
        self.assertEqual(set(tables), {"X | generated", "X | prep"})
        self.assertEqual(tables["X | prep"]["first_slower"], "a1")

    def test_a_command_is_pointed_at_another_checkout_only_where_the_checkout_is_named(self):
        repo, wt = "C:\\git\\esma\\TIMESjl", "C:\\q\\wt\\abc"
        r = lambda arg: sched.repoint(arg, repo, wt)
        self.assertEqual(r("--project=C:\\git\\esma\\TIMESjl\\test"), "--project=C:\\q\\wt\\abc\\test")
        self.assertEqual(r("C:\\git\\esma\\timesjl\\scripts\\p2_timing.jl"), "C:\\q\\wt\\abc\\scripts\\p2_timing.jl")   # no capitals needed
        self.assertEqual(r("C:/git/esma/TIMESjl/scripts/x.jl"), "C:\\q\\wt\\abc/scripts/x.jl")
        self.assertEqual(r("C:\\git\\esma\\TIMESjl"), wt)
        for beside in ("C:\\git\\esma\\timesjl-reference", "C:\\git\\esma\\timesjl-sources\\TIMES_Demo",
                       "times_demo=C:\\git\\esma\\timesjl-sources\\TIMES_Demo", "C:\\git\\esma\\TIMESjl-nightly\\x", "TIMES_Demo-demo12"):
            self.assertEqual(r(beside), beside)

    def test_commits_between(self):
        with tempfile.TemporaryDirectory() as d:
            def git(*a):
                return subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                      capture_output=True, text=True, check=True).stdout.strip()
            git("init", "-q")
            cs = []
            for k in range(6):
                (Path(d) / "f").write_text(str(k))
                git("add", "."), git("commit", "-q", "-m", f"c{k}")
                cs.append(git("rev-parse", "HEAD"))
            line, inner = sched.commits_between(Path(d), cs[0], cs[5])
            self.assertEqual((line, inner), (cs[1:], cs[1:5]))
            self.assertEqual(sched.commits_between(Path(d), cs[0], cs[5], most=2)[1], [cs[1], cs[4]])
            self.assertEqual(sched.commits_between(Path(d), cs[0], cs[1]), ([cs[1]], []))       # nothing between: it is the one
            self.assertEqual(sched.commits_between(Path(d), "0" * 40, cs[1]), ([], []))

    def test_timing_and_noise_jobs(self):
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=Path("repo"), quiet=True, commit="abcdef0123456789", roots=["a=b"])
        # "repo" has no scripts/p2_timing.jl with --data: the mode is lazy (the key as before 18 Dec 2026), no --data passed
        self.assertEqual((s["name"], s["kind"], s["fixed"], s["exclusive"], s["not_before"], s["threads"], s["stages"]),
                         ("timing-M-reduce_off", "timing", True, True, "02:00", 1, ["model"]))
        self.assertEqual(s["cmd"][-3:], ["--out", str(Path("R") / "timing-M-reduce_off-abcdef012345.json"), "M"])
        self.assertNotIn("--data", s["cmd"])
        self.assertIn("--root", s["cmd"])
        self.assertEqual(s["record"], s["cmd"][-2])
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=Path("repo"), start="input", commit="c")
        self.assertEqual((s["stages"], "exclusive" in s, s["key"]), (["prep", "coef", "model"], False, "timing-M-reduce_off-from-input"))
        ns = tq_jobs.noise_specs(Path("R"), "ref", "M", n=3, repo=Path("repo"), commit="c")
        self.assertEqual([x["name"] for x in ns], [f"noise-quiet-M-reduce_off-{k}" for k in (1, 2, 3)] +
                         [f"noise-busy-M-reduce_off-{k}" for k in (1, 2, 3)])
        self.assertEqual({x["key"] for x in ns}, {"noise-quiet-M-reduce_off", "noise-busy-M-reduce_off"})
        self.assertTrue(all(x["always"] and x["fixed"] for x in ns))
        self.assertEqual([bool(x.get("exclusive")) for x in ns], [True] * 3 + [False] * 3)
        self.assertEqual(len({x["record"] for x in ns}), 6)

    def test_timing_data_mode(self):
        # a checkout whose p2_timing.jl takes --data (phase2-speed's): the mode is passed and is in the key
        with tempfile.TemporaryDirectory() as d:
            repo = Path(d)
            (repo / "scripts").mkdir()
            script = repo / "scripts" / "p2_timing.jl"
            script.write_text('for o in ("--variant", "--from", "--data")\n')
            self.assertTrue(tq_jobs.script_takes_data(repo))
            (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c")
            self.assertEqual(s["key"], "timing-M-reduce_off-data-all")            # the default, as the script's
            self.assertEqual(s["cmd"][s["cmd"].index("--data") + 1], "all")
            (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c", data="used", start="input")
            self.assertEqual(s["key"], "timing-M-reduce_off-from-input-data-used")
            self.assertEqual(s["cmd"][s["cmd"].index("--data") + 1], "used")
            (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c", data="lazy")
            self.assertEqual((s["key"], s["cmd"][s["cmd"].index("--data") + 1]), ("timing-M-reduce_off", "lazy"))   # lazy: the old key
            # main's p2_timing.jl, with no --data: lazy only, nothing passed, and all or used refused
            script.write_text('for o in ("--variant", "--from")\n')
            self.assertFalse(tq_jobs.script_takes_data(repo))
            (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c")
            self.assertEqual(s["key"], "timing-M-reduce_off")
            self.assertNotIn("--data", s["cmd"])
            for mode in ("all", "used"):
                with self.subTest(mode=mode), self.assertRaises(ValueError):
                    tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c", data=mode)
            with self.assertRaises(ValueError):
                tq_jobs.timing_specs(Path("R"), "ref", "M", repo=repo, commit="c", data="eager", takes_data=True)
        # told outright, without reading a checkout
        (s,) = tq_jobs.timing_specs(Path("R"), "ref", "M", repo=Path("repo"), commit="c", takes_data=True)
        self.assertEqual(s["key"], "timing-M-reduce_off-data-all")
        # the two modes are two histories
        keys = {tq_jobs.timing_specs(Path("R"), "ref", "M", repo=Path("repo"), commit="c", takes_data=True, data=m)[0]["key"]
                for m in tq_jobs.DATA_MODES}
        self.assertEqual(keys, {"timing-M-reduce_off-data-all", "timing-M-reduce_off-data-used", "timing-M-reduce_off"})

    def test_history(self):
        h = {}
        j = job("a", commit="c1")
        j.update(state="done", wall_s=100.0, peak_ram_gb=10.0, solve_cpus=3.0, solve_grant=12)
        sched.record_history(h, j)
        j2 = dict(j, state="failed", wall_s=200.0, peak_ram_gb=4.0, commit="c2")
        sched.record_history(h, j2)
        self.assertEqual(h["a"]["wall_s"], 100.0)                      # it broke off: its length is not in the mean
        self.assertEqual(h["a"]["peak_ram_gb"], 8.0)
        self.assertEqual((h["a"]["last_commit"], h["a"]["last_pass_commit"], h["a"]["last_state"], h["a"]["runs"]), ("c2", "c1", "failed", 2))
        self.assertEqual(sched.job_ram(job("a"), h), 9.3)
        self.assertEqual(sched.job_est(job("a"), h), 100.0)
        self.assertEqual(sched.job_ram(job("a", ram_gb=40), h), 40.0)
        self.assertEqual(sched.job_ram(job("a", ram_guess_gb=120), h), 9.3)          # a guess only for a job never run
        self.assertEqual(sched.job_ram(job("new", ram_guess_gb=120), h), 120.0)
        whole = {"FAIL": 1, "exit_line": {j["id"]: 1}}
        sched.record_history(h, dict(j, state="failed", exit=1, wall_s=200.0), whole)           # a comparison failed, a whole run
        self.assertEqual(h["a"]["wall_s"], 150.0)
        sched.record_history(h, dict(j, state="failed", exit=1, wall_s=2.0), {"FAIL": 1, "exit_line": {j["id"]: "error"}})
        self.assertEqual(h["a"]["wall_s"], 150.0)
        g = {}
        sched.record_history(g, dict(j, state="failed", exit=1, wall_s=2.0))                    # never whole: no length known
        self.assertEqual((sched.job_est(job("a"), g), g["a"]["last_state"]), (None, "failed"))

    def test_an_unmeasured_peak_is_left_out(self):
        # tree_stats gives 0.0 GB when it cannot read the job's processes: no peak is kept, and the job's
        # next run is planned as one never measured
        with tempfile.TemporaryDirectory() as d:
            daemon = tq.Daemon(sched.Queue(Path(d) / "q"), Cfg(), slot_dir=None, measure=False, say=lambda *_: None)
            j = dict(job("a"), pid=1)
            for ram, want in ((0.0, None), (0.0271, 0.027), (0.0, 0.027), (1.5, 1.5), (0.2, 1.5)):
                with mock.patch.object(sched, "tree_stats", lambda _: ({}, ram)):
                    daemon._measure(j, 100.0)
                self.assertEqual(j.get("peak_ram_gb"), want)
                self.assertEqual("peak_ram_gb" in j, want is not None)


# The command of a test job: each argument is one step.
CHILD = r"""
import json, os, sys, time
gate, me = os.environ.get("TIMESJL_GATE_DIR"), os.environ.get("TIMESJL_JOB_ID")
def put(ext, obj):
    tmp = os.path.join(gate, me + "." + ext + ".tmp")
    with open(tmp, "w") as f:
        json.dump(obj, f)
    os.replace(tmp, os.path.join(gate, me + "." + ext))
for step in sys.argv[1:]:
    what, _, arg = step.partition(":")
    if what == "end":                         # as scripts/gate_exit.jl ends a log: the line with the job's id
        print("%s [job %s]" % (arg, me), flush=True)
    elif what == "say":
        print(arg, flush=True)
    elif what == "wait":
        while not os.path.exists(arg):
            time.sleep(0.02)
    elif what == "env":
        print(arg + "=" + os.environ.get(arg, "unset"), flush=True)
    elif what == "ask":                       # the solve gate: ask for <arg> threads, wait for the grant
        seq, want = arg.split(",")
        put("req", {"seq": int(seq), "want": int(want)})
        while True:
            try:
                with open(os.path.join(gate, me + ".grant")) as f:
                    g = json.load(f)
                if g["seq"] == int(seq):
                    break
            except (OSError, ValueError):
                pass
            time.sleep(0.02)
        print("granted=%d" % g["threads"], flush=True)
    elif what == "rel":
        put("rel", {"seq": int(arg)})
    elif what == "exit":
        sys.exit(int(arg))
"""


class StageTableTests(unittest.TestCase):
    """reference/stages.toml against the Julia source of this repository."""

    def test_names_of_a_julia_file(self):
        defined, used = julia_names(
            'const UC_COST = ("COST",)\n"A description that names other_fn."\nfunction shape(tab, x)\n    y = lead(ax, x)   # not circlead\n'
            '    return tm.data, :sym, TIMES.write_solution(y), z::YearAxis\nend\nstepped(tm) = gswitch(tm, "TIMESTEP", "") != ""\n'
            'struct OrdAxis\n    pos::Dict\nend\n"""\nMore text: hidden_fn.\n"""\nfunction Base.show(io::IO, x::OrdAxis)\nend\n')
        self.assertEqual(defined, {"UC_COST", "shape", "stepped", "OrdAxis"})
        self.assertTrue({"lead", "gswitch", "write_solution", "YearAxis", "tm"} <= used)
        self.assertFalse({"other_fn", "hidden_fn", "circlead", "data", "sym"} & used)

    def test_the_ways_a_julia_file_defines_a_name(self):
        defined, used = julia_names(
            'timesed_on(tm; strict=false) = gswitch(tm, "TIMESED", "NO") == "YES"\n'      # a default value inside the brackets
            'ctst(tm)::String = "x"\n'                                                    # a return type
            'pick(a::T, b = (1, 2);\n     kw = "s") where {T} = a\n'                      # over two lines
            '@noinline function afs_solve(tm)\nend\nBase.@propagate_inbounds function fast(x)\nend\n'
            'function TIMES.var_uc(tm) end\nfunction later end\n'
            'Base.@kwdef struct BoundTable\n    recs::Dict = Dict()\nend\n@kwdef mutable struct Opts\nend\n'
            '@enum SpecialValue::Int8 SV_NONE = 0 SV_EPS = 1\n'
            'plain_global = 3\nconst NO4, NO6 = (), ()\nconst GEPS::Float64 = 1e-300\n'
            'function Base.show(io::IO, x::Opts)\nend\n'                                  # a method of Base's function: not a name of this file
            'check(x) == 3 || error("no")\npair(x) => 4\n'                                # a comparison and a pair: not definitions
            'function outer()\n    inner(x) = x\n    local_var = 1\nend\n')               # inside a function: not seen, and not wanted
        self.assertEqual(defined, {"timesed_on", "ctst", "pick", "afs_solve", "fast", "var_uc", "later", "BoundTable", "Opts", "SpecialValue",
                                   "SV_NONE", "SV_EPS", "plain_global", "NO4", "NO6", "GEPS", "outer"})
        self.assertTrue({"gswitch", "check", "pair", "error"} <= used)

    def test_text_between_quotes_is_not_code(self):
        code = julia_code('x = gput!(tm, "UC_COST # no comment", y)   # a comment with hidden_fn\n'
                          'msg = "the group $grp has $(count_of(tm, "A)")) rows, not \\$dollar or \\"quoted_fn\\""; after_fn()\n'
                          'c = \'"\'; d = a\' * b\'; r = r"\\d+$"; w = raw"$(as_written)"\n'
                          '#= several lines\nblock_fn() =#\n"""\nA description: doc_fn(x) = 1\n"""\nlast_fn()\n')
        self.assertEqual(code.count("\n"), 9)                                   # line for line
        words = set(re.findall(r"[A-Za-z_][A-Za-z0-9_]*!?", code))
        self.assertTrue({"gput!", "tm", "y", "grp", "count_of", "after_fn", "a", "b", "last_fn"} <= words)
        self.assertFalse({"UC_COST", "hidden_fn", "dollar", "quoted_fn", "rows", "as_written", "block_fn", "doc_fn", "several"} & words)
        defined, used = julia_names('"""\n    doc_fn(x) = 1\nnot_global = 2\n"""\nreal_fn(x) = "$(inside_fn(x))"\n')
        self.assertEqual((defined, "inside_fn" in used, "doc_fn" in used), ({"real_fn"}, True, False))

    def test_a_helper_called_from_another_stage_is_found(self):
        with tempfile.TemporaryDirectory() as d:
            def write(f, text):
                (Path(d) / f).parent.mkdir(parents=True, exist_ok=True)
                (Path(d) / f).write_text(text)
            write("src/coef/state.jl", "function gput!(tm, name, vals)\nend\n")
            write("src/coef/coef_ext.jl", "function coef_ext!(tm)\n    gput!(tm, \"A\", 1)\nend\n")
            write("src/prep/ppmain_flo.jl", "function ppmain_flo!(tm)\n    gput!(tm, \"B\", 2)\nend\n")
            write("src/model/eqcapact.jl", "afs_solve(tm) = 1\n")
            write("src/ext/vda/eqcaflac.jl", "function eq_caflac!(tm)\n    afs_solve(tm)\nend\n")
            write("src/report/rpt.jl", "rpt!(tm) = coef_ext!(tm)\n")
            write("src/run.jl", "run_model() = (coef_ext!(1); ppmain_flo!(1); rpt!(1))\n")     # the driver: not a use
            t = {"stage": {"dd": ["src/dd/"], "prep": ["src/prep/"], "coef": ["src/coef/"], "model": ["src/model/"], "report": ["src/report/"]}}
            self.assertEqual(stage_crossings(Path(d), t, {}), [
                "src/coef/coef_ext.jl counts for coef only, but src/report/rpt.jl (stage report) uses its `coef_ext!`",
                "src/coef/state.jl counts for coef only, but src/prep/ppmain_flo.jl (stage prep) uses its `gput!`",
                "src/model/eqcapact.jl counts for model only, but src/ext/vda/eqcaflac.jl (shared code, every stage) uses its `afs_solve`"])
            t["every_stage"] = ["src/coef/state.jl", "src/model/eqcapact.jl"]
            t["stage"]["report"].append("src/coef/coef_ext.jl")            # or: the file counted for the one other stage too
            self.assertEqual(stage_crossings(Path(d), t, {}), [])
            # another function of the same name, in another folder: reported, until it is listed as the same word only
            write("src/dd/compile.jl", "function gput!(g, s, key)\nend\n")
            self.assertEqual(stage_crossings(Path(d), t, {}), [
                "src/dd/compile.jl counts for dd only, but src/coef/coef_ext.jl (stage coef, report) uses its `gput!`",
                "src/dd/compile.jl counts for dd only, but src/coef/state.jl (shared code, every stage) uses its `gput!`",
                "src/dd/compile.jl counts for dd only, but src/prep/ppmain_flo.jl (stage prep) uses its `gput!`"])
            self.assertEqual(stage_crossings(Path(d), t, {("src/dd/compile.jl", "gput!"): "the DD reader's own"}), [])

    def test_every_file_under_every_stage_exists(self):
        gone = [f for f in sched.load_stages().get("every_stage", []) if not (sched.REPO / f).is_file()]
        self.assertEqual(gone, [], "reference/stages.toml, every_stage: no such file (renamed or removed?). Take the entry "
                                   "out, and list the file that holds its helpers now.")

    def test_no_file_is_called_from_another_stage_without_counting_for_it(self):
        found = stage_crossings(sched.REPO, sched.load_stages())
        self.assertEqual(found, [], "\n\nreference/stages.toml no longer fits the source. A job is skipped in the daytime when no file of "
                         "its stages changed, so each file below must count for the stages that use it:\n  " + "\n  ".join(found) +
                         "\n\nFor each file: add its path to `every_stage` in reference/stages.toml (a change to it then re-runs every "
                         "job), or, if only one more stage uses it, to that stage's list under [stage]. If the name is only the same word "
                         "(a local variable, or another function of that name), add (file, name) to SAME_WORD in "
                         "reference/python/test_sched.py with the reason.")


class DaemonTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.d = Path(self.tmp.name)
        self.child = self.d / "child.py"
        self.child.write_text(CHILD)
        self.q = Queue(self.d / "queue").init()
        self.said = []
        self.daemon = tq.Daemon(self.q, Cfg(pool=10, keep_free=2, overbook=10), slot_dir=self.d / "slots", measure=False,
                                say=self.said.append)
        self.addCleanup(self.stop_all)

    def stop_all(self):
        for j in self.q.load():
            if j["state"] == "running" and j.get("pid"):
                tq.kill_tree(int(j["pid"]))

    def add(self, name, *steps, **kw):
        with self.q.lock():
            return tq.add_job(self.q, {"name": name, "cmd": [sys.executable, str(self.child), *steps], "threads": 1, **kw})

    def job(self, j):
        for folder in (self.q.jobs, self.q.done):
            x = sched.read_json(folder / f"{j['id']}.json")
            if x is not None:
                return x
        raise AssertionError(f"no job {j['id']}")

    def until(self, cond, what, timeout=30.0):
        t0 = time.monotonic()
        while time.monotonic() - t0 < timeout:
            self.daemon.tick()
            if cond():
                return
            time.sleep(0.05)
        raise AssertionError(f"not reached in {timeout} s: {what}; scheduler said {self.said}")

    def flag(self, name):
        (self.d / name).write_text("go")

    def log(self, j):
        return (self.q.logs / f"{j['id']}.log").read_text()

    def test_a_job_runs_and_its_result_is_kept(self):
        j = self.add("ok", "env:TIMESJL_THREADS", "env:TIMESJL_JOB_ID", "say:== m/v step: PASS (made in 2.5 s)", threads=6, commit="abc")
        self.until(lambda: self.job(j)["state"] == "done", "done")
        x = self.job(j)
        self.assertEqual((x["exit"], x["threads"]), (0, 6))
        self.assertIn("TIMESJL_THREADS=6", self.log(j))
        self.assertIn(f"TIMESJL_JOB_ID={j['id']}", self.log(j))
        res = [json.loads(ln) for ln in (self.q.dir / "results.jsonl").read_text().splitlines()]
        self.assertEqual(res[0]["times"], {"m/v step | made": 2.5})
        self.assertEqual(res[0]["verdicts"]["PASS"], 1)
        self.assertEqual(self.q.history()["ok"]["last_pass_commit"], "abc")
        self.assertFalse((self.q.jobs / f"{j['id']}.json").exists())
        self.assertEqual(list((self.d / "slots").glob("run-*.json")), [])            # its ledger entry is gone

    def test_a_failure_cancels_the_ladder_and_is_remembered(self):
        a = self.add("small", "exit:3", group="g", ladder=True, rung=0)
        b = self.add("large", "say:never", group="g", ladder=True, rung=3, after=["small"])
        self.until(lambda: self.job(b)["state"] == "cancelled", "the higher rung cancelled")
        self.assertEqual((self.job(a)["state"], self.job(a)["exit"]), ("failed", 3))
        self.assertTrue(self.add("small", "exit:0")["failed_before"])

    def test_exit_code_0_with_a_FAIL_line_is_not_a_pass(self):
        a = self.add("gate", "say:== m/v matrix: PASS (generated in 1.0 s)", "say:== m/v QA log: FAIL (line 1)", "exit:0",
                     group="g", ladder=True, rung=0, commit="c1", stages=["prep"])
        b = self.add("large", "say:never", group="g", ladder=True, rung=3, after=["gate"])
        self.until(lambda: self.job(b)["state"] == "cancelled", "the higher rung cancelled")
        x = self.job(a)
        self.assertEqual((x["state"], x["exit"], x["fail_lines"]), ("done", 0, 1))
        h = self.q.history()["gate"]
        self.assertEqual((h["last_state"], h.get("last_pass_commit")), ("failed", None))       # not skipped as unchanged next time
        self.assertTrue(self.add("gate", "exit:0")["failed_before"])

    def test_the_codes_of_the_gate_scripts_are_not_a_pass(self):
        """scripts/gate_exit.jl: 1 with FAIL lines, 4 where TIMES.jl refuses a run, 5 where nothing was compared."""
        for code, said in ((1, "FAIL (1 symbols)"), (4, "not translated"), (5, "no reference")):
            a = self.add(f"gate{code}", f"say:== m/v: {said}", f"exit:{code}", group=f"g{code}", ladder=True, rung=0, commit="c1")
            b = self.add("large", "say:never", group=f"g{code}", ladder=True, rung=3, after=[f"gate{code}"])
            c = self.add(f"next{code}", "exit:0", group=f"g{code}", after=[f"gate{code}"])
            self.until(lambda: self.job(b)["state"] == "cancelled" and self.job(c)["state"] == "done",
                       "the ladder's higher rung cancelled, a job that only comes after it run")
            self.assertEqual((self.job(a)["state"], self.job(a)["exit"]), ("failed", code))
            self.assertIsNone(self.q.history()[f"gate{code}"].get("last_pass_commit"))

    def test_the_daemon_keeps_what_the_last_line_says(self):
        """From the log of a real job to ``timed``: what its script said of its own end is in results.jsonl."""
        fail = "say:== m/v ppm: FAIL (1 symbols; ppm in 9.0 s)"
        end, broke = (f"end:{ln.split(' [job')[0]}" for ln in (LearningTests.GATE_END, LearningTests.GATE_BROKE))
        check = "end:g.jl: exit code 1 (a reference step is unusable): 2 comparisons passed, 0 failed, 0 refused, 1 stopped by the reference"
        want = {}
        for name, cmd, counts in (("whole", (fail, end, "exit:1"), True), ("check", (check, "exit:1"), True),
                                  ("broke", (fail, broke, "exit:1"), False), ("early", (fail, "exit:1"), False),
                                  ("old", (fail, "exit:0"), True), ("killed", (fail, end, "exit:137"), False)):
            j = self.add(name, *cmd)
            self.until(lambda: self.job(j)["state"] in ("done", "failed"), f"{name} over")
            want[name] = counts
        res = [json.loads(ln) for ln in (self.q.dir / "results.jsonl").read_text().splitlines()]
        self.assertEqual({r["name"]: sched.timed(r) for r in res}, want)
        self.assertEqual({n: "wall_s" in h for n, h in self.q.history().items()}, want)      # the length that orders the queue

    def test_jobs_that_share_a_log_keep_their_own_last_lines(self):
        """Three jobs given one log (``--log``; the gate and probe jobs of a full check have their own): a job that
        broke off without a line of its own is not taken for the one that ended beside it, and a job of an older commit still
        counts. Only the last lines are kept apart, not the step times and FAIL lines (``log_metrics``)."""
        log, go = str(self.d / "shared.log"), str(self.d / "go")
        end = f"end:{LearningTests.GATE_END.split(' [job')[0]}"
        early = self.add("early", f"wait:{go}", "exit:1", log=log)
        old = self.add("old", f"wait:{go}", "exit:0", log=log)
        self.until(lambda: all(self.job(j)["state"] == "running" for j in (early, old)), "both running")
        whole = self.add("whole", end, "exit:1", log=log)
        self.until(lambda: self.job(whole)["state"] == "failed", "the third over")
        Path(go).touch()
        self.until(lambda: self.job(early)["state"] == "failed" and self.job(old)["state"] == "done", "the others over")
        res = [json.loads(ln) for ln in (self.q.dir / "results.jsonl").read_text().splitlines()]
        self.assertEqual({r["name"]: sched.timed(r) for r in res}, {"early": False, "old": True, "whole": True})

    def test_the_solve_gate_raises_and_lowers_the_charge(self):
        g1, g2, e1, e2 = (str(self.d / n) for n in ("g1", "g2", "e1", "e2"))
        a = self.add("a", f"wait:{g1}", "ask:1,6", f"wait:{e1}", "rel:1", f"wait:{e2}", threads=6, gate=True)
        b = self.add("b", f"wait:{g2}", "ask:1,6", f"wait:{e2}", threads=6, gate=True)
        self.until(lambda: self.job(a)["state"] == "running" and self.job(b)["state"] == "running", "both run")
        self.assertEqual((self.job(a)["charge"], self.job(b)["charge"]), (1, 1))        # generation: 1 thread each
        led = {json.loads(p.read_text())["label"]: json.loads(p.read_text())["threads"] for p in (self.d / "slots").glob("run-*.json")}
        self.assertEqual(led, {"tq a": 1, "tq b": 1})                                   # and the run pool's ledger shows it
        self.flag("g1")
        self.until(lambda: self.job(a).get("phase") == "solve", "a solves")
        self.assertEqual(self.job(a)["charge"], 6)
        self.flag("g2")                                                                # 8 threads: 6 + 1 charged, b asks for 6
        self.until(lambda: self.job(b).get("waiting_gate"), "b waits at the gate")
        self.assertEqual(self.job(b)["charge"], 1)
        self.flag("e1")                                                                # a's solve is over
        self.until(lambda: self.job(b).get("phase") == "solve", "b solves")
        self.assertEqual((self.job(a)["charge"], self.job(a)["phase"], self.job(b)["charge"]), (1, "after-solve", 6))
        self.until(lambda: "granted=6" in self.log(b), "b has its grant")
        self.flag("e2")
        self.until(lambda: self.job(a)["state"] == "done" and self.job(b)["state"] == "done", "both done")
        self.assertEqual([p[1:] for p in self.job(a)["phases"]], [["solve", 6], ["after-solve", 1]])
        self.assertEqual(self.job(a)["solve_grant"], 6)

    def test_part_of_the_threads_and_patience_at_the_gate(self):
        g, e = str(self.d / "g"), str(self.d / "e")
        hold = self.add("hold", f"wait:{e}", threads=4)                                  # cannot ask: 4 from its start
        a = self.add("a", f"wait:{g}", "ask:1,6", f"wait:{e}", threads=6, gate=True)
        self.until(lambda: self.job(a)["state"] == "running" and self.job(hold)["state"] == "running", "both run")
        self.assertEqual(self.job(hold)["charge"], 4)
        self.flag("g")                                                                 # 8 - 4 = 4 free with its own: half of 6 or more
        self.until(lambda: self.job(a).get("phase") == "solve", "a solves")
        self.assertEqual(self.job(a)["charge"], 4)
        self.until(lambda: "granted=4" in self.log(a), "the job has its grant")
        self.flag("e")

    def test_markers_lower_the_charge_of_a_job_that_cannot_ask(self):
        s1, s2 = str(self.d / "s1"), str(self.d / "s2")
        j = self.add("old", f"wait:{s1}", "say:[timesjl-pool] phase=after-barrier", f"wait:{s2}", "say:[timesjl-pool] phase=reporting",
                     f"wait:{s1}x", threads=6)
        self.until(lambda: self.job(j)["state"] == "running", "runs")
        self.assertEqual(self.job(j)["charge"], 6)
        self.flag("s1")
        self.until(lambda: self.job(j).get("phase") == "after-barrier", "after barrier")
        self.assertEqual(self.job(j)["charge"], 2)
        self.flag("s2")
        self.until(lambda: self.job(j).get("phase") == "reporting", "reporting")
        self.assertEqual(self.job(j)["charge"], 1)
        fixed = self.add("timing", f"wait:{s1}x", "say:[timesjl-pool] phase=reporting", f"wait:{s2}x", threads=4, fixed=True, gate=True)
        self.until(lambda: self.job(fixed)["state"] == "running", "the timing run runs")
        self.flag("s1x")
        self.until(lambda: self.job(j)["state"] == "done", "old done")
        self.daemon.tick(), self.daemon.tick()
        self.assertEqual((self.job(fixed)["charge"], self.job(fixed)["phase"]), (4, "start"))     # a timing run keeps its class
        self.flag("s2x")

    def test_threads_decide_what_starts_and_a_running_job_is_never_stopped_by_the_order(self):
        e = str(self.d / "e")
        a = self.add("a", f"wait:{e}", threads=6)
        b = self.add("b", f"wait:{e}", threads=6)                                       # 6 + 6 > 8
        c = self.add("c", f"wait:{e}", threads=2)
        self.until(lambda: self.job(c)["state"] == "running", "c fills the room")
        self.assertEqual((self.job(a)["state"], self.job(b)["state"]), ("running", "waiting"))
        st = self.daemon.tick()
        self.assertEqual(st["booked"]["name"], "b")
        self.assertIn("threads charged", st["waiting"][0]["why"])
        with contextlib.redirect_stdout(io.StringIO()):
            tq.main(["--queue", str(self.q.dir), "top", "b"])
        self.daemon.tick()
        self.assertEqual(self.job(a)["state"], "running")
        self.flag("e")
        self.until(lambda: self.job(b)["state"] == "done", "b done")

    def test_a_timing_record_is_read_and_sets_the_order_of_later_jobs(self):
        rec = self.d / "rec.json"
        rec.write_text(json.dumps({"meta": {"model": "M"}, "julia": {"generate_s": {"min": 30.0}}, "gams": {"generate_s": 5.0}}))
        j = self.add("timing-M", "exit:0", record=str(rec), kind="timing", fixed=True, model="M", commit="c1")
        self.until(lambda: self.job(j)["state"] == "done", "done")
        res = [json.loads(ln) for ln in (self.q.dir / "results.jsonl").read_text().splitlines()]
        self.assertEqual((res[0]["times"], res[0]["ratios"]), ({"M | model": 30.0}, {"model": 6.0}))
        self.assertEqual(sched.read_json(self.q.dir / "gaps.json")["M"]["ratios"], {"model": 6.0})
        self.assertEqual(self.add("chain-M", "exit:0", model="M", stages=["model"])["gap"], 6.0)
        self.assertEqual(self.add("chain-N", "exit:0", model="N")["gap"], 0.0)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            tq.main(["--queue", str(self.q.dir), "report"])
        self.assertIn("M: model 6.0", out.getvalue())

    def test_a_solve_that_must_have_all_its_threads_waits_for_them(self):
        g, e = str(self.d / "g"), str(self.d / "e")
        hold = self.add("hold", f"wait:{e}", threads=4)
        a = self.add("a", f"wait:{g}", "ask:1,6", "rel:1", threads=6, gate=True, full_grant=True)
        self.until(lambda: self.job(a)["state"] == "running" and self.job(hold)["state"] == "running", "both run")
        self.flag("g")
        self.until(lambda: self.job(a).get("waiting_gate"), "a waits: 4 of its 6 are free")
        self.flag("e")
        self.until(lambda: self.job(a)["state"] == "done", "a done")
        self.assertEqual(self.job(a)["solve_grant"], 6)

    def test_a_slowdown_is_followed_up_on_the_commits_between(self):
        repo = self.d / "repo"
        repo.mkdir()
        def git(*a):
            return subprocess.run(["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                  capture_output=True, text=True, check=True).stdout.strip()
        git("init", "-q")
        cs = []
        for k in range(4):                                    # the job prints the time its commit's file holds
            (repo / "t.txt").write_text("== X step: PASS (made in %d.0 s)\n" % (10 if k < 2 else 20))
            (repo / "k.txt").write_text(str(k))
            (repo / "show.py").write_text("import sys; print(open(sys.argv[1]).read(), end='')\n")
            git("add", "."), git("commit", "-q", "-m", f"c{k}")
            cs.append(git("rev-parse", "HEAD"))
        def run_on(commit):
            git("checkout", "-q", commit)
            with self.q.lock():
                j = tq.add_job(self.q, {"name": "show", "cmd": [sys.executable, str(repo / "show.py"), str(repo / "t.txt")],
                                        "threads": 1, "commit": commit, "repo": str(repo), "bisectable": True})
            self.until(lambda: self.job(j)["state"] == "done", f"done on {commit[:7]}")
        run_on(cs[0]), run_on(cs[3])
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            tq.main(["--queue", str(self.q.dir), "report", "--bisect"])
        self.assertIn("queued", out.getvalue())
        queued = [j for j in self.q.load() if j.get("bisect")]
        self.assertEqual(sorted(j["commit"] for j in queued), sorted(cs[1:3]))
        self.until(lambda: not self.q.load(), "the runs on the commits between are over", timeout=90)
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            tq.main(["--queue", str(self.q.dir), "report", "--bisect"])
        text = out.getvalue()
        self.assertIn(f"first slower on {cs[2][:7]}", text)
        self.assertIn("queued or run already", text)                                 # asked again: nothing new
        self.assertEqual(self.q.load(), [])
        self.assertEqual(git("worktree", "list").count("\n"), 0)                     # the worktrees of the runs are removed

    def test_only_a_job_marked_for_it_is_run_on_another_commit_with_its_own_record(self):
        def done(name, **kw):
            j = new_job(name, ["julia", "C:\\r\\scripts\\p2_timing.jl", "--out", "C:\\q\\records\\t.json", "M"], **kw)
            j.update(id=f"j1-{name}", state="done", ended=1.0)
            return j
        with tempfile.TemporaryDirectory() as d:
            def git(*a):
                return subprocess.run(["git", "-C", d, "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                      capture_output=True, text=True, check=True).stdout.strip()
            git("init", "-q")
            cs = []
            (Path(d) / "scripts").mkdir()
            for k in range(3):
                (Path(d) / "f").write_text(str(k))
                (Path(d) / "scripts" / "p2_timing.jl").write_text("# the timing script, with no --data\n")   # each commit has it
                git("add", "."), git("commit", "-q", "-m", f"c{k}")
                cs.append(git("rev-parse", "HEAD"))
            specs, why = tq.bisect_specs(self.q, done("dash", repo=d), "whole job", cs[0], cs[2])
            self.assertEqual(specs, [])
            self.assertIn("not marked as safe", why)                   # a job that writes results elsewhere is never rerun by itself
            specs, why = tq.bisect_specs(self.q, done("gams", repo=d, bisectable=True, self_pooled=True), "whole job", cs[0], cs[2])
            self.assertEqual(specs, [])
            (s,) = tq.bisect_specs(self.q, done("timing", repo=d, bisectable=True, record="C:\\q\\records\\t.json", ram_gb=300),
                                   "M | model", cs[0], cs[2])[0]
            rec = str(self.q.dir / "records" / f"bisect-timing-{cs[1][:12]}.json")
            self.assertEqual((s["record"], s["commit"], s["no_promote"], s["priority"]), (rec, cs[1], True, 80))
            self.assertEqual(s["cmd"][-3:], ["--out", rec, "M"])       # its own record: the original's is not written over
            self.assertNotIn("C:\\q\\records\\t.json", s["cmd"])

    def test_waiting_for_a_job_does_not_wait_for_ever(self):
        j = self.add("never", "exit:0", threads=99)                    # does not fit
        self.daemon.tick()
        self.assertEqual(tq.wait_job(self.q, j["id"], start_timeout_s=0.3, poll_s=0.05), ("cancelled", None))
        self.assertEqual(self.job(j)["note"], "not started in time")
        k = self.add("ok", "exit:4")
        self.until(lambda: self.job(k)["state"] == "failed", "over")
        self.assertEqual(tq.wait_job(self.q, k["id"], poll_s=0.05), ("failed", 4))
        # the scheduler is gone (it last looked long ago): a waiting job is cancelled, not waited for
        w = self.add("waits", "exit:0", threads=99)
        st = sched.read_json(self.q.dir / "status.json")
        sched.write_json(self.q.dir / "status.json", dict(st, heartbeat=time.time() - 3600))
        self.assertEqual(tq.wait_job(self.q, w["id"], poll_s=0.05), ("cancelled", None))
        self.assertEqual(self.job(w)["note"], "no scheduler is running")

    def test_cancel_a_running_job(self):
        j = self.add("r", f"wait:{self.d / 'never'}")
        self.until(lambda: self.job(j)["state"] == "running", "runs")
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            tq.main(["--queue", str(self.q.dir), "cancel", "r"])                        # without --running: not touched
            self.assertIn("no job matches", out.getvalue())
            tq.main(["--queue", str(self.q.dir), "cancel", "r", "--running"])
        self.until(lambda: self.job(j)["state"] == "cancelled", "cancelled")
        self.assertFalse(tq.pid_alive(int(self.job(j)["pid"])))

    def test_a_scheduler_started_again_finds_its_jobs(self):
        e = str(self.d / "e")
        j = self.add("r", f"wait:{e}", "exit:0")
        self.until(lambda: self.job(j)["state"] == "running", "runs")
        self.daemon = tq.Daemon(self.q, Cfg(pool=10, keep_free=2), slot_dir=self.d / "slots", measure=False, say=self.said.append)
        self.daemon.tick()
        self.assertEqual(self.job(j)["state"], "running")
        self.flag("e")
        self.until(lambda: self.job(j)["state"] == "done", "done")
        self.assertEqual(self.job(j)["exit"], 0)

    def test_runs_outside_the_queue_count(self):
        (self.d / "slots").mkdir()
        (self.d / "slots" / "run-1-x.json").write_text(json.dumps({"pid": os.getpid(), "threads": 6, "ram_gb": 1.0}))
        j = self.add("j", "exit:0", threads=4)
        st = self.daemon.tick()
        self.assertEqual((st["others_in_ledger"], st["threads"]["charged"]), (1, 6))
        self.assertEqual(self.daemon.machine([], 0.0, None).others, 1)
        self.assertEqual(self.job(j)["state"], "waiting")                               # 6 + 4 > 8
        (self.d / "slots" / "run-1-x.json").unlink()
        self.until(lambda: self.job(j)["state"] == "done", "done")


class CommandTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.qd = str(Path(self.tmp.name) / "q")
        # The commit ids in these tests are made up: keep `tq add` from looking them up in the checkout the tests
        # run in (a short one could be found there). test_a_commit_given_by_name_is_kept_as_its_full_id looks up.
        self.real_full_commit = tq.full_commit
        patch = mock.patch.object(tq, "full_commit", lambda commit, repo: commit)
        patch.start()
        self.addCleanup(patch.stop)

    def tq(self, *args):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            rc = tq.main(["--queue", self.qd, *args])
        return rc, out.getvalue()

    def tq2(self, *args, main=None):
        """As ``tq``, with what the command says on the error stream: (exit code, output, errors)."""
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = (main or tq.main)(["--queue", self.qd, *args])
        return rc, out.getvalue(), err.getvalue()

    def end_all(self, state="done"):
        """The open jobs are over: moved to ``done/``, as the scheduler does when a job ends."""
        q = Queue(Path(self.qd))
        for j in q.load():
            j.update(state=state, ended=time.time())
            q.save(j)

    def jobs(self):
        return {j["name"]: j for j in Queue(Path(self.qd)).load()}

    def test_add_reorder_hold_list(self):
        self.assertEqual(self.tq("add", "--name", "probe-demo12", "--model", "TIMES_Demo-demo12", "--rung", "0", "--priority", "0",
                                 "--gate", "--stages", "dd,prep", "--env", "A=1", "--", "julia", "x.jl", "--solve")[0], 0)
        self.tq("add", "--name", "chain-otus", "--ram-gb", "40", "--est-min", "30", "--", "julia", "y.jl")
        j = self.jobs()["probe-demo12"]
        self.assertEqual((j["threads"], j["rung"], j["priority"], j["gate"], j["stages"], j["env"], j["cmd"]),
                         (6, 0, 0, True, ["dd", "prep"], {"A": "1"}, ["julia", "x.jl", "--solve"]))       # the model's class
        self.assertEqual(self.jobs()["chain-otus"]["est_s"], 1800.0)
        self.tq("prio", "chain-*", "5")
        self.assertEqual(self.jobs()["chain-otus"]["priority"], 5)
        self.tq("top", "CHAIN-OTUS")
        self.assertEqual(self.jobs()["chain-otus"]["priority"], -10)                   # a whole lane ahead: ageing cannot undo it
        self.tq("bottom", "chain-otus")
        self.assertEqual((self.jobs()["chain-otus"]["priority"], self.jobs()["chain-otus"]["no_promote"]), (10, True))
        self.tq("prio", "chain-otus", "1")
        self.assertEqual((self.jobs()["chain-otus"]["priority"], self.jobs()["chain-otus"]["no_promote"]), (1, False))
        self.tq("hold", "probe-*")
        self.assertEqual(self.jobs()["probe-demo12"]["state"], "held")
        rc, out = self.tq("list")
        self.assertIn("scheduler NOT running", out)
        self.assertLess(out.index("probe-demo12"), out.index("chain-otus"))        # priority 0 before 1
        self.assertIn("held", out)
        self.tq("release", "probe-*")
        self.tq("cancel", "*")
        self.assertEqual(self.jobs(), {})
        self.assertIn("cancelled", self.tq("list", "--all")[1])

    def test_add_from_a_file_and_wait(self):
        f = Path(self.tmp.name) / "jobs.json"
        f.write_text(json.dumps([{"name": "a", "cmd": ["x"], "group": "night", "not_before": "23:05", "est_min": 5},
                                 {"name": "b", "cmd": ["y"], "group": "night", "after": ["a"]}]))
        rc, out = self.tq("add", "--file", str(f))
        self.assertEqual((rc, len(out.splitlines())), (0, 2))
        a = self.jobs()["a"]
        self.assertGreater(a["not_before"], time.time())
        self.assertEqual(a["est_s"], 300.0)
        self.tq("cancel", "*")
        rc, out = self.tq("wait", "--group", "night", "--poll-s", "0.01")
        self.assertEqual(rc, 1)                                                        # cancelled: not passed
        self.assertEqual(self.tq("add", "--name", "x")[0], 2)

    C1, C2 = "890cfe1" + "a" * 33, "d766fb7" + "b" * 33

    def test_the_same_key_on_the_same_commit_is_refused_while_the_first_is_open(self):
        add = ("add", "--name", "gate-demo12", "--commit", self.C1, "--stages", "prep")
        rc, out, err = self.tq2(*add, "--", "julia", "x.jl")
        self.assertEqual((rc, err), (0, ""))
        first = out.split()[0]
        rc, out, err = self.tq2(*add, "--", "julia", "x.jl")                              # by mistake, a second time
        self.assertEqual((rc, out), (tq.EXIT_REFUSED, ""))
        self.assertIn(f"refused gate-demo12: the job {first} (waiting) is in the queue already", err)
        self.assertIn('the key "gate-demo12" on the commit 890cfe1', err)
        self.assertIn("--again", err)
        # the key and the commit decide, not the name; a short id of the same commit is the same commit
        self.assertEqual(self.tq2("add", "--name", "lane-a-gate", "--key", "gate-demo12", "--commit", "890cfe1", "--", "x")[0], 3)
        self.assertEqual(self.tq2(*add, "--always", "--", "julia", "x.jl")[0], 3)         # --always is about unchanged code only
        self.tq("hold", "gate-*")
        self.assertIn("(held)", self.tq2(*add, "--", "julia", "x.jl")[2])                 # a held job is open too
        self.assertEqual(len(Queue(Path(self.qd)).load()), 1)                             # nothing was added
        # another commit, another key, or no commit at all: added
        self.assertEqual(self.tq2("add", "--name", "gate-demo12", "--commit", self.C2, "--", "x")[0], 0)
        self.assertEqual(self.tq2("add", "--name", "gate-otus", "--commit", self.C1, "--", "x")[0], 0)
        self.assertEqual([self.tq2("add", "--name", "by-hand", "--", "x")[0] for _ in (1, 2)], [0, 0])
        self.assertEqual(len(Queue(Path(self.qd)).load()), 5)
        # --again: on purpose
        rc, out, err = self.tq2(*add, "--again", "--", "julia", "x.jl")
        self.assertEqual((rc, err, len(Queue(Path(self.qd)).load())), (0, "", 6))
        # once the open ones are over (done, failed or cancelled), the job is added as before
        self.assertEqual(self.tq2(*add, "--", "julia", "x.jl")[0], 3)
        self.tq("cancel", "*")
        self.assertEqual(self.tq2(*add, "--", "julia", "x.jl")[0], 0)
        self.end_all("failed")
        self.assertEqual(self.tq2(*add, "--", "julia", "x.jl")[0], 0)

    def test_a_commit_given_by_name_is_kept_as_its_full_id(self):
        """`--commit HEAD` (or a branch, or a short id) is looked up when the job is added: two jobs on HEAD before
        and after a new commit are on different code, and HEAD and the id of the same commit are the same code."""
        repo = Path(self.tmp.name) / "repo"
        repo.mkdir()
        def git(*a):
            return subprocess.run(["git", "-C", str(repo), "-c", "user.name=t", "-c", "user.email=t@t", *a],
                                  capture_output=True, text=True, check=True).stdout.strip()
        def commit():
            with open(repo / "f", "a") as g:
                g.write("1\n")
            git("add", "."), git("commit", "-q", "-m", "c")
            return git("rev-parse", "HEAD")
        git("init", "-q")
        c1 = commit()
        self.assertEqual(self.real_full_commit("HEAD", repo), c1)
        self.assertEqual(self.real_full_commit(c1[:8], repo), c1)
        self.assertEqual(self.real_full_commit("no-such-branch", repo), "no-such-branch")              # git cannot tell: as given
        self.assertEqual(self.real_full_commit("HEAD", Path(self.tmp.name) / "no-such-folder"), "HEAD")
        add = ("add", "--name", "gate-demo12", "--repo", str(repo), "--commit")
        with mock.patch.object(tq, "full_commit", self.real_full_commit):
            self.assertEqual(self.tq2(*add, "HEAD", "--", "x")[0], 0)
            self.assertEqual(self.jobs()["gate-demo12"]["commit"], c1)                                  # the id, not the name
            self.assertEqual(self.tq2(*add, c1, "--", "x")[0], tq.EXIT_REFUSED)                         # HEAD and its id: the same code
            self.assertEqual(self.tq2(*add, "HEAD", "--", "x")[0], tq.EXIT_REFUSED)
            c2 = commit()
            self.assertEqual(self.tq2(*add, "HEAD", "--", "x")[0], 0)                                   # HEAD has moved: other code
            self.assertEqual(sorted(j["commit"] for j in Queue(Path(self.qd)).load()), sorted([c1, c2]))
            f = Path(self.tmp.name) / "jobs.json"                                                       # a job file: the same
            f.write_text(json.dumps([{"name": "gate-nz", "cmd": ["x"], "commit": "HEAD", "repo": str(repo)},
                                     {"name": "gate-otus", "cmd": ["x"], "commit": "made-up"}]))
            self.assertEqual(self.tq2("add", "--file", str(f))[0], 0)
            self.assertEqual((self.jobs()["gate-nz"]["commit"], self.jobs()["gate-otus"]["commit"]), (c2, "made-up"))

    def test_a_job_file_adds_the_others_and_names_the_refused(self):
        self.tq("add", "--name", "gate-demo12", "--commit", self.C1, "--", "x")
        f = Path(self.tmp.name) / "jobs.json"
        f.write_text(json.dumps([{"name": "gate-nz", "cmd": ["x"], "commit": self.C1},
                                 {"name": "gate-demo12", "cmd": ["x"], "commit": self.C1},                 # open already
                                 {"name": "gate-otus", "cmd": ["x"], "commit": self.C1},
                                 {"name": "gate-nz-2", "key": "gate-nz", "cmd": ["x"], "commit": self.C1},  # twice in this file
                                 {"name": "noise-2", "key": "gate-nz", "cmd": ["x"], "commit": self.C1, "again": True}]))
        rc, out, err = self.tq2("add", "--file", str(f))
        self.assertEqual(rc, tq.EXIT_REFUSED)
        self.assertEqual([ln.split("  ")[1] for ln in out.splitlines()], ["waiting"] * 3)                   # gate-nz, gate-otus, noise-2
        self.assertEqual(sorted(self.jobs()), ["gate-demo12", "gate-nz", "gate-otus", "noise-2"])
        self.assertIn("refused gate-demo12:", err)
        self.assertIn("refused gate-nz-2:", err)
        self.assertIn("2 of 5 jobs refused (named above), 3 added", err)
        rc, out, err = self.tq2("add", "--file", str(f), "--again")                                         # all of them, on purpose
        self.assertEqual((rc, err, len(out.splitlines())), (0, "", 5))

    def test_two_nights_on_one_commit(self):
        """The nightly batch adds its jobs from a file: a group per night, always, one commit for all, the key
        of each job its name. A night after a night that is over is added whole, also on the same commit."""
        def night(k):
            names = ["probe-demo12", "chain-demo12", "gams-nz-1", "gams-nz", "dd-otus"]
            f = Path(self.tmp.name) / f"night{k}.json"
            f.write_text(json.dumps([{"name": n, "key": n, "group": f"nightly-{k}", "always": True, "commit": self.C1, "cmd": ["x"],
                                      "stages": ["prep"], "after": ["gams-nz-1"] if n == "gams-nz" else []} for n in names]))
            return self.tq2("add", "--file", str(f))
        rc, out, err = night(1)
        self.assertEqual((rc, err, len(out.splitlines())), (0, "", 5))            # five names, five keys: none is another's twin
        rc, out, err = night(2)                                                   # the first night still open: nothing is run twice
        said = err.splitlines()
        self.assertEqual((rc, out, len(said)), (tq.EXIT_REFUSED, "", 6))
        self.assertEqual([ln.startswith("tq add: refused ") for ln in said], [True] * 5 + [False])    # one line a job, then the count
        self.assertIn("5 of 5 jobs refused (named above), 0 added", said[-1])
        self.assertEqual(len(Queue(Path(self.qd)).load()), 5)
        q = Queue(Path(self.qd))
        hist = q.history()
        for j in q.load():                                                        # the first night is over, and it passed
            j.update(state="done", exit=0, ended=time.time())
            sched.record_history(hist, j)
            q.save(j)
        q.save_history(hist)
        rc, out, err = night(2)
        self.assertEqual((rc, err), (0, ""))
        self.assertEqual([ln.split("  ")[1] for ln in out.splitlines()], ["waiting"] * 5)     # always: not skipped as unchanged either
        self.assertEqual({j["group"] for j in Queue(Path(self.qd)).load()}, {"nightly-2"})

    def test_repeated_timings_are_one_call_and_a_second_call_is_refused(self):
        args = ("noise", "--ref", "R", "--model", "TIMES_Demo-demo12", "-n", "2")
        with mock.patch.object(tq_jobs, "head_commit", lambda repo: self.C1):
            rc, out, err = self.tq2(*args, main=tq_jobs.main)
            self.assertEqual((rc, err, len(out.splitlines())), (0, "", 4))        # 2 quiet and 2 busy: the repeats share key and commit
            self.assertEqual(len({(j["key"], j["commit"]) for j in Queue(Path(self.qd)).load()}), 2)
            rc, out, err = self.tq2(*args, main=tq_jobs.main)                     # the same measurement again while it is open
            self.assertEqual((rc, out, [ln.startswith("tq_jobs: refused ") for ln in err.splitlines()]), (tq.EXIT_REFUSED, "", [True] * 4))
            self.assertEqual(self.tq2(*args, "--again", main=tq_jobs.main)[0], 0)
            self.assertEqual(len(Queue(Path(self.qd)).load()), 8)
            self.end_all()
            self.assertEqual(self.tq2(*args, main=tq_jobs.main)[0], 0)

    def test_stop_and_report(self):
        self.assertEqual(self.tq("stop")[0], 0)
        self.assertTrue((Path(self.qd) / "STOP").exists())
        rc, out = self.tq("report")
        self.assertIn("0 finished jobs", out)


if __name__ == "__main__":
    unittest.main()
