"""Produce GAMS reference dumps for TIMES.jl parity tests.

For each test model and variant this runs TIMES v4.9.8 under GAMS twice and
writes, under ``<out>/<model>/<variant>/``:

    manifest.json   provenance, settings, timings, solve information
    ppm/            all symbols after preprocessing        (layer 1)
    coef/           all symbols after coefficients          (layer 1)
    presolve/       all symbols just before SOLVE          (model input, M1.1)
    input/, init/,  M1.3 checkpoints, from the pre-solve run: the state before
    prep/, prelv/   maindrv.mod, after init_ext (maindrv.mod L55), at prep_ext
                    (preppm.mod L217) and at pp_prelv (ppmain.mod L615)
    postsolve/      all symbols after the SOLVE, before the reports (solve.mod L44):
                    the solution and the state the report code reads (layer 4 input)
    final/          all symbols at the end of the run       (layers 3-4)
    vd/             gdx2veda's files from the end-of-run GDX (.vd, .vde, .vds; layer 4)
    matrix/         CONVERT DumpGDX + DictMap               (layer 2)
    steps/<k>/      stepped (myopic) runs only: final/, matrix/ and
                    matrix_dictmap/ of step k, in place of matrix/
    raw/            CONVERT dictionary and MPS, listings, logs, profile, and
                    each run's patched run file (tjl_<run>.run)

Run 1 solves with the reference solver (CPLEX by default) and dumps through
the TJLREF hooks; a pre-solve run (SOLVE_NOW=NO) dumps the state the equations
are generated from and the M1.3 checkpoints; the last run calls CONVERT to export
the scalar model. Every extra solver in ``--solvers`` adds one more solve run
(final dump only).

A stepped run (TIMESTEP or FIXBOH) solves one model per step in the loop of
solve.stp, each built on the levels of the step before. The first solve run
dumps every symbol and a point file after each step; the CONVERT run exports
each step's model and then loads that step's point, so its next step is the
solve run's (reference/gams/www_in.cgi, www_out.cgi).

postsolve/, final/ and vd/ come from one GAMS process, the first solve run (the
other solvers' runs give final_<solver>/ and vd_<solver>/): layer 4 feeds
postsolve/ to TIMES.jl's report code and compares the result with final/ and the
.vd file, so the three must hold the same optimum. There is no ``--only`` pass
for them; a reference made before harness 0.3.10 gets them by a full rerun.
A stepped, stochastic (STAGES, SENSIS, SPINES) or MACRO run has no postsolve/
(``postsolve_skipped`` in the manifest says why; www_out.cgi), and a stochastic
or MACRO run no vd/ (``vd_skipped``).

``--only presolve`` runs just the pre-solve run and adds its dumps to an existing
reference (the manifest's other runs and dumps are kept); where the reference
has no ppm/ or coef/ yet, the pre-solve run writes those too. It needs no solve,
so it works for every model under the GAMS demo licence.

``--only convert`` runs just the CONVERT run (``matrix/``, ``matrix_dictmap/``
and ``raw/tjl_model.mps.gz``) and adds it to a reference in the same way; it
needs no solve, but CONVERT generates the model, so it needs a licence for the
model's size. ``--only presolve,convert`` runs both.

Example (from the TIMES.jl repository root):

    python reference/python/make_reference.py \\
        --suite reference/suite.toml --out ../timesjl-reference \\
        --root times_source=../TIMES_model --root times_demo=../TIMES_Demo \\
        --model TIMES_Demo-demo12
"""

from __future__ import annotations

import argparse
import datetime as dt
import gzip
import hashlib
import json
import math
import os
import platform
import re
import shutil
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
REPO = HERE.parent.parent
sys.path.insert(0, str(HERE))

from runfile import build_dd_run, patch_run  # noqa: E402
from runlimits import (DEFAULT_RAM_GB, GamsWatch, PoolRun, default_max_parallel, default_pool,  # noqa: E402
                       default_slot_dir, first_ram_gb, limit_threads, model_threads, ram_known, ram_need, runfile_solves_once, solve_hold, threads_override)
from gdx2arrow import convert_gdx, gams_system_directory  # noqa: E402

HARNESS_VERSION = "0.3.14"  # 0.3.14 (1 Jan 2027): peak_ram_gb of a run is measured from its first tenths of a second, to the MB, null when it was not measured (never 0.0), what is known of each run's RAM is carried from manifest to manifest (ram_known), and wall_s of every run ends when GAMS ends, not at the next look 2 s later; 0.3.13 (1 Jan 2027): MIP= and RMIP= on the command line beside LP=, what was asked (solvers_asked) and the solver GAMS ran for every SOLVE (solvers_ran) recorded, another one than asked for is CHECK, in an LP run too, and the indicator constraints of a discrete unit commitment run (indicators); 0.3.12 (1 Jan 2027): a solve without an objective (GAMS writes NA) is recorded with none and is CHECK; a mixed-integer solve is made with a zero relative gap (equ_ext.tjlref; ETL keeps 1e-6), by the solver asked for, and the gap in force and the solver are recorded (mixed_integer) and checked; a GAMS/HiGHS solve holds 2 threads of the run pool (solve_hold); 0.3.11 (21 Dec 2026): solver_opt_override_dir, the reference override option file, and solver_options_source in each solve run; 0.3.10 (27 Nov 2026): M1.6, postsolve/ (the solution before the reports, www_out.cgi) and vd/ (gdx2veda's files); 0.3.9 (26 Nov 2026): the run pool (runlimits.py: thread classes, phases, peak RAM); 0.3.8 (26 Nov 2026): TIMES v4.9.8; a --only pass refuses a reference made with another TIMES commit; 0.3.7 (20 Nov 2026): $ONIMPLICITASSIGN in the pre-solve run of a SENSIS run (runfile.py); 0.3.6 (19 Nov 2026): work_files, files copied into the work folder (the base prices of elastic demand); 0.3.5 (15 Nov 2026): parse_solves reads MODEL STATISTICS with "N projected"; 0.3.4 (14 Nov 2026): steps/<k>/ of stepped runs (www_in.cgi, www_out.cgi); 0.3.3 (14 Nov 2026): equ/, the checkpoint of stepped runs (equ_ext.tjlref); 0.3.2 (9 Nov 2026): raw/tjl_presolve_qa_check.log; 0.3.1 (5 Nov 2026): --only convert; 0.3.0 (31 Oct 2026): M1.3 checkpoints, --only presolve; 0.2.4 (29 Oct 2026): run limits (threads, parallel runs); 0.2.3: model overrides; 0.2.2: raw/tjl_<run>.run; 0.2.1: extra_dd_dirs; 0.2.0: pre-solve run
EXPECTED_TIMES_VERSION = "4.9.8"  # v4.9.7 @ d9a6a25 until 26 Nov 2026 (CLAUDE.md, Baseline)
EXPECTED_TIMES_COMMIT = "7064680"
VARIANTS = {"reduce_off": {"REDUCE": "NO"}, "as_run": {}}
# M1.3 checkpoints in execution order (tjl_<name>.gdx -> <name>/), dumped by the
# pre-solve run with --TJL_CHECKPOINTS=1: runfile.py INPUT_BLOCK (before
# maindrv.mod), reference/gams/init_ext.tjlref, prep_ext.tjlref, pp_prelv.tjlref.
# ppm/ (ppm_ext.tjlref) closes the last segment.
CHECKPOINTS = ["input", "init", "prep", "prelv"]
# A stepped (myopic) run (TIMESTEP or FIXBOH) has one more, equ/ (equ_ext.tjlref: after eqmain.mod
# and the extensions' equ_ext, maindrv.mod L79-80). Its presolve/ is not a pre-solve state: with
# SOLVE_NOW=NO the run still goes through the loop of solve.stp (maindrv.mod L109-113), every step
# without a solve, so the end-of-run dump holds the state after the last step.
STEPPED_CHECKPOINT = "equ"
# The steps of a stepped run (harness 0.3.4). TIMES includes www_in.cgi (maindrv.mod L50) and, after
# every SOLVE, www_out.cgi (solve.mod L44) when GAMS_CGI is WWW; the harness's two files act only
# when %STEPPED% is set, so GAMS decides whether a run is stepped and every other run is unchanged.
# DUMP (the first solve run): after the SOLVE of step k, tjl_step<k>.gdx (every symbol) and the point
# file <model>_p<k>.gdx (OPTION SAVEPOINT=2). LOAD (the CONVERT run): CONVERT returns no solution, so
# after step k the point of that step is loaded, and step k+1 reads its own option file (OPTFILEID).
STEP_DUMP_FLAGS = ["--GAMS_CGI=WWW", "--TJL_STEPS=DUMP"]
STEP_LOAD_FLAGS = ["--GAMS_CGI=WWW", "--TJL_STEPS=LOAD"]
# M1.6 (harness 0.3.10; James, 27 Nov 2026, m16-q2): the solution before GAMS's report code runs.
# The first solve run gets POSTSOLVE_FLAG with --GAMS_CGI=WWW, and www_out.cgi (solve.mod L44: after
# the SOLVE of L37 and its status check of L41; the next statements executed are the reports',
# maindrv.mod L120) writes every symbol to tjl_postsolve.gdx -> postsolve/. GAMS decides when that
# point is not the state the reports read and writes the reason to tjl_postsolve_skip.txt instead:
POSTSOLVE_FLAG = "--TJL_POSTSOLVE=1"
POSTSOLVE_SKIPS = {
    "stepped": "TIMESTEP or FIXBOH: solve.stp changes levels and marginals after its last SOLVE "
               "(L299-301, L325-330); each step's solution is in steps/<k>/final",
    "stages": "STAGES, SENSIS or SPINES: solve.stc has several SOLVEs, and SENSIS reports after each one (L56, L86)",
    "macro": "MACRO (YES, MSA, CSA or MLF): its own solves and reports (rptmain.tm, rpt_ext.msa, rpt_ext.mlf)",
    "ecb": "ECB (BENCOST): rpt_ext.ecb L67 solves again after the reports, which would replace the dump",
}
# The Veda files (m16-q2 b). No file of the TIMES source calls gdx2veda: it is run after GAMS, on the
# end-of-run GDX, with times2veda.vdd of the TIMES source. The harness does that for each solve run's
# tjl_final.gdx. Not for a stochastic run (which of times2veda.vdd and times2veda_stc.vdd applies
# to STAGES, SENSIS and SPINES is not in the TIMES source) or a MACRO run.
VDD_FILE = "times2veda.vdd"
VD_SKIPS = ("stages", "macro")

# The relative gap of a mixed-integer solve (harness 0.3.12; plan-q38, James, 30 Dec 2026): equ_ext.tjlref
# sets OPTCR to 0 in such a run and names the rule in tjl_mip.txt. ETL keeps the value TIMES gives it
# (initmty.etl L9, v4.9.8).
MIP_RULE_FILE = "tjl_mip.txt"
# The solver of a run (harness 0.3.13): LP=, MIP= and RMIP= on the command line, since LP= does not choose
# the solver of a MIP. equ_ext.tjlref still sets OPTION MIP in a mixed-integer run, after any OPTION MIP of
# the run file, which would go before the command line. What GAMS then ran is read from the listing
# (ran_record) and checked (solver_problems). The solvers that take LP but not MIP, or not RMIP, get no
# parameter for that type: GAMS stops on one. Both lists are all there are in gmscmpun.txt of GAMS 54.6.1.
SOLVER_TYPES = ("LP", "MIP", "RMIP")
NO_RMIP_SOLVERS = ("DECISC", "DECISM")
NO_MIP_SOLVERS = ("CONOPT", "CONOPT3", "CONOPT4", "IPOPT", "IPOPTH", "KNITRO", "MINOS", "PATHNLP", "QUADMINOS", "SNOPT",
                  "SOPLEX", *NO_RMIP_SOLVERS)
MIP_OPTCR = {"zero": 0.0, "etl": 1e-6}
MIP_TYPES = ("MIP", "MINLP", "MIQCP")
# The gap a solver says it runs with, from its part of the GAMS log: (relative, absolute). A solver
# option file goes before GAMS's OPTCR, and the model attribute reads NA, so only the log tells. Both
# solvers print a gap only when it is not their own default, which is 1e-4 (relative) and 1e-6 (absolute)
# for both. GAMS passes 0 for an OPTCR or OPTCA of 0, its OPTCA unless a run sets one, so a solve with zero
# gaps prints both lines, and a line that is missing means the solver's default, never 0.
GAP_LINES = {
    "CPLEX": (r"^CPXPARAM_MIP_Tolerances_MIPGap[ \t]+(\S+)", r"^CPXPARAM_MIP_Tolerances_AbsMIPGap[ \t]+(\S+)"),
    "HIGHS": (r"^[ \t]*mip_rel_gap[ \t]*=[ \t]*(\S+)", r"^[ \t]*mip_abs_gap[ \t]*=[ \t]*(\S+)"),
}


# The indicator constraints of the discrete unit commitment (DUC YES; harness 0.3.13). They are not in the
# model GAMS generates: eqlducs.vda (v4.9.8) writes them at run time to INDIC.TXT (L145-152; lower case
# under filecase=4) as option file lines, "indic eq_sdind_0(...)$var_onind(...) 0", sets OPTFILEID to 2
# (L152), so that the solver reads <solver>.op2 (solve.mod L14), and makes that file as
# "cat cplex.opt indic.txt > cplex.op2", only for CPLEX and Xpress and only if the .opt file is in the work
# folder when GAMS compiles the line (L153-154). Without it, or with another solver, eq_sdind_0 and
# eq_sdind_1 (L158-175) are both ordinary rows: another model is solved, and it may well end 1/1.
INDIC_FILE = "indic.txt"
INDIC_SOLVERS = ("CPLEX", "XPRESS")
INDIC_BASE = "* TIMES.jl reference harness: no options; eqlducs.vda L153-154 (v4.9.8) needs the file to add its indicators\n"
_DUC_SET = re.compile(r"^\s*\$\s*set(?:global|local)?\s+DUC\s+'?YES'?\s*$", re.IGNORECASE | re.MULTILINE)


def sets_duc(run_text: str, gams_args: list[str] = ()) -> bool:
    """Whether a run file (or a suite entry's gams_args) sets DUC YES in a line of its own. Three forms that
    GAMS accepts are not seen here: a DUC set in a file the run file includes, one in double quotes
    (``$SET DUC "YES"``) and one behind a condition (``$IFI 1==1 $SET DUC YES``). A solve of such a run whose
    option file lacks the indicators ends with CHECK (indicator_problems)."""
    return bool(_DUC_SET.search(run_text)) or any(a.upper() == "--DUC=YES" for a in gams_args)


def place_indicator_base(work: Path, solver: str) -> str | None:
    """Before a solve run with DUC YES: the <solver>.opt that TIMES adds its indicators to (INDIC_SOLVERS).
    Where the model has none, a file with one comment line. A last line without an end would run into
    the first indicator under ``cat``, so it gets one. Returns whose file it is, ``harness`` or ``model``."""
    if solver.upper() not in INDIC_SOLVERS:
        return None
    f = work / optfile_name(solver, 1)
    if not f.exists():
        f.write_text(INDIC_BASE)
        return "harness"
    text = f.read_text()
    if text and not text.endswith("\n"):
        f.write_text(text + "\n")
    return "model"


def indicator_record(work: Path, tag: str, solver: str, base: str | None = None) -> dict | None:
    """The indicators of a run, None when TIMES wrote none: its ``lines`` (INDIC_FILE, also kept as
    raw/tjl_<tag>_indic.txt), the ``option_file`` the solver reads, its text (``option_text``, None when it
    is not there), whether every line is in it (``in_option_file``) and whose options it starts with
    (``base``, place_indicator_base). CONVERT has no option for an indicator (optconvert.def, GAMS 54), so
    its convert.op2 never holds them: matrix/ has the rows eq_sdind_0 and eq_sdind_1 as ordinary ones, and
    ``lines`` says which column switches each of them on."""
    f = work / INDIC_FILE
    if not f.exists():
        return None
    shutil.copy(f, work / f"tjl_{tag}_{INDIC_FILE}")
    lines = [ln.strip() for ln in f.read_text(errors="replace").splitlines() if ln.strip()]
    op2 = work / optfile_name(solver, 2)
    text = op2.read_text(errors="replace") if op2.exists() else None
    held = [ln.strip() for ln in (text or "").splitlines()]
    return {"lines": lines, "option_file": op2.name, "option_text": text,
            "in_option_file": bool(lines) and all(ln in held for ln in lines), "base": base}


def indicator_problems(runs: dict) -> list[str]:
    """The solve runs whose solver was not given the indicators TIMES wrote: they solved another model."""
    return [f"{tag}: {r['indicators']['option_file']} does not hold the indicators TIMES wrote"
            for tag, r in runs.items()
            if tag.startswith("solve_") and r.get("indicators") and not r["indicators"]["in_option_file"]]


def check_indicator_solvers(suite: dict, models: list[str], solvers: list[str]) -> None:
    """Stop before any GAMS run if a model with DUC YES is to be solved by a solver that TIMES writes no
    indicators for (INDIC_SOLVERS)."""
    bad = [s for s in solvers if s.upper() not in INDIC_SOLVERS]
    problems = []
    for m in models if bad else []:
        model = suite["fill"](suite["models"][m])
        f = Path(model.get("run_file", ""))
        duc = next((str(v) for k, v in model.get("overrides", {}).items() if k.upper() == "DUC"), None)
        if (duc.strip("'").upper() == "YES" if duc is not None else
                sets_duc(f.read_text(errors="replace") if f.is_file() else "", model.get("gams_args", []))):
            problems.append(f"{m}: DUC YES, and TIMES writes its indicator constraints only for "
                            f"{' and '.join(INDIC_SOLVERS)} (eqlducs.vda L153-154), not for {', '.join(bad)}, "
                            f"which would solve another model")
    if problems:
        raise SystemExit("cannot start:\n  " + "\n  ".join(problems))


def optfile_name(solver: str, k: int) -> str:
    """The option file GAMS reads for <model>.optfile = k: <solver>.opt, .op2 to .op9, .o10 to .o99, .100 to .999."""
    if not 1 <= k <= 999:
        raise ValueError(f"no option file number {k}")
    ext = "opt" if k == 1 else f"op{k}" if k < 10 else f"o{k}" if k < 100 else str(k)
    return f"{solver.lower()}.{ext}"


def step_convert_opt(base: str, k: int) -> str:
    """convert.opt for step k of a stepped run: the same options, each output file named for the step
    (tjl_matrix.gdx -> tjl_matrix_step<k>.gdx)."""
    return re.sub(r"\btjl_(\w+)\.(gdx|txt|mps)\b", rf"tjl_\1_step{k}.\2", base)


def numbered_files(folder: Path, pattern: str) -> list[Path]:
    """The files of ``folder`` whose name matches ``pattern`` (one group: the number), for 1, 2, ...
    as far as they go without a gap."""
    found = {}
    if folder.is_dir():
        for f in folder.iterdir():
            m = re.fullmatch(pattern, f.name, flags=re.I)
            if m:
                found[int(m.group(1))] = f
    out = []
    while len(out) + 1 in found:
        out.append(found[len(out) + 1])
    return out


def finite(x) -> float | None:
    """A GAMS number as a float; None where it is none. GAMS writes the objective of a solve that
    returned no solution as NA (an infeasible model; also INF, UNDF), and GAMS Transfer reads NA as a
    NaN, which json would write as ``NaN``, not valid JSON."""
    try:
        v = float(x)
    except (TypeError, ValueError):
        return None
    return v if math.isfinite(v) else None


def parse_solves(lst: Path) -> list[dict]:
    """One entry per SOLVE of a GAMS listing, in order: rows, columns, nonzeros (MODEL STATISTICS),
    solver status, model status and objective (SOLVE SUMMARY). GAMS adds "N projected" after the
    number of single variables when it moved N starting levels onto their bounds (in a stepped run the
    levels of an earlier step can lie outside a bound by a rounding). A solve that returned no
    solution has the objective None (``finite``)."""
    if not lst.exists():
        return []
    text = lst.read_text(errors="replace")
    num = lambda s: int(s.replace(",", ""))  # noqa: E731
    stats = [{"rows": num(r), "columns": num(c), "nonzeros": num(n)} for r, c, n in re.findall(
        r"^MODEL STATISTICS\s+BLOCKS OF EQUATIONS\s+[\d,]+\s+SINGLE EQUATIONS\s+([\d,]+)\s+"
        r"BLOCKS OF VARIABLES\s+[\d,]+\s+SINGLE VARIABLES\s+([\d,]+)(?:[ \t]+[\d,]+[ \t]+projected)?\s+NON ZERO ELEMENTS\s+([\d,]+)", text, flags=re.M)]
    sums = [{"solver_status": int(s), "model_status": int(m), "objective": finite(o)}
            for s, m, o in re.findall(
        r"^\*\*\*\* SOLVER STATUS\s+(\d+)[^\n]*\n\*\*\*\* MODEL STATUS\s+(\d+)[^\n]*\n"
        r"(?:\*\*\*\* OBJECTIVE VALUE\s+(\S+))?", text, flags=re.M)]
    return [{"step": k + 1, **st, **(sums[k] if k < len(sums) else {})} for k, st in enumerate(stats)]


def solve_types(lst: Path) -> list[tuple[str, str]]:
    """(model type, solver) of every SOLVE of a GAMS listing, in order, from its SOLVE SUMMARY."""
    if not lst.exists():
        return []
    return re.findall(r"^[ \t]+S O L V E[ \t]+S U M M A R Y[ \t]*\n\s*MODEL[ \t][^\n]*\n[ \t]+TYPE[ \t]+(\S+)[^\n]*\n"
                      r"[ \t]+SOLVER[ \t]+(\S+)", lst.read_text(errors="replace"), flags=re.M)


def ran_record(lst: Path, log: Path) -> dict:
    """What GAMS ran (``solvers_ran`` of a run, harness 0.3.13): per SOLVE of the listing, of any model type,
    the type and the solver of its SOLVE SUMMARY (``solves``), with the number of SOLVE SUMMARYs
    (``solve_summaries``) and of solver calls in the log (``solver_calls``), which tells whether the listing
    shows every solve (unseen_solves)."""
    types = solve_types(lst)
    return {"solve_summaries": len(types), "solver_calls": len(solver_gaps(log)),
            "solves": [{"step": k, "type": t, "solver": s} for k, (t, s) in enumerate(types, start=1)]}


def solver_gaps(log: Path) -> list[dict]:
    """For every solver call of a GAMS log, in order: the solver, and the relative and absolute gap it
    says it runs with (GAP_LINES), None where it prints none. The first value of a call counts."""
    if not log.exists():
        return []
    parts = re.split(r"^--- Executing (?!after\b)(\S+)[^\n]*\n", log.read_text(errors="replace"), flags=re.M)
    out = []
    for solver, text in zip(parts[1::2], parts[2::2]):
        hits = [re.search(p, text, flags=re.M) for p in GAP_LINES.get(solver.upper(), ())] or [None, None]
        out.append({"solver": solver, "optcr": finite(hits[0][1]) if hits[0] else None,
                    "optca": finite(hits[1][1]) if hits[1] else None})
    return out


def mixed_integer_record(work: Path, tag: str, solver: str) -> dict | None:
    """The gap and the solver of a run's mixed-integer solves (harness 0.3.12), None for a run that is
    not mixed-integer (no rule named, no such solve in its listing): ``solver_asked`` (the harness's
    ``solver``; CONVERT in the CONVERT run), ``rule`` (tjl_mip.txt, equ_ext.tjlref), ``optcr_required``
    (MIP_OPTCR), the number of SOLVE SUMMARYs in the listing (``solve_summaries``) and of solver calls in
    the log (``solver_calls``), of any model type, and ``solves``: per mixed-integer SOLVE its type, the
    solver GAMS ran, and ``optcr`` and ``optca`` in force in that solver (None: not shown in its log). The
    pre-solve run of a mixed-integer model names the rule too, and has no solves."""
    note = work / MIP_RULE_FILE
    rule = note.read_text(errors="replace").strip().lower() if note.exists() else None
    types = solve_types(work / f"tjl_{tag}.lst")
    if rule is None and not any(t in MIP_TYPES for t, _ in types):
        return None
    gaps = solver_gaps(work / f"tjl_{tag}.log")
    paired = len(gaps) == len(types) and all(g["solver"].upper() == s.upper() for g, (_, s) in zip(gaps, types))
    return {"solver_asked": solver, "rule": rule, "optcr_required": MIP_OPTCR.get(rule),
            "solve_summaries": len(types), "solver_calls": len(gaps),
            "solves": [{"step": k + 1, "type": t, "solver": s, "optcr": gaps[k]["optcr"] if paired else None,
                        "optca": gaps[k]["optca"] if paired else None}
                       for k, (t, s) in enumerate(types) if t in MIP_TYPES]}


def load_suite(path: Path, roots: dict) -> dict:
    import tomllib

    suite = tomllib.loads(path.read_text())
    merged = {k: str((path.parent / v).resolve()) for k, v in suite.get("roots", {}).items()}
    merged.update(roots)

    def fill(x):
        if isinstance(x, str):
            for k, v in merged.items():
                x = x.replace("{" + k + "}", v)
            if re.search(r"\{[a-z_]+\}", x):
                raise SystemExit(f"unresolved root in '{x}'; pass --root name=path")
            return x
        if isinstance(x, list):
            return [fill(i) for i in x]
        if isinstance(x, dict):
            return {k: fill(v) for k, v in x.items()}
        return x

    models = {m["name"]: m for m in suite["model"]}
    return {"roots": merged, "models": models, "fill": fill}


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def check_source(source: Path, allow_other: bool) -> dict:
    first = (source / "initsys.mod").read_text(errors="replace").splitlines()[0]
    m = re.search(r"VERSION\s+([\d.]+)", first)
    version = m.group(1) if m else "?"
    commit = None
    try:
        commit = subprocess.run(["git", "-C", str(source), "rev-parse", "HEAD"], capture_output=True, text=True,
                                check=True).stdout.strip()
    except Exception:
        pass
    ok = version == EXPECTED_TIMES_VERSION and (commit is None or commit.startswith(EXPECTED_TIMES_COMMIT))
    if not ok and not allow_other:
        raise SystemExit(f"TIMES source is v{version} @ {commit}; expected v{EXPECTED_TIMES_VERSION} @ "
                         f"{EXPECTED_TIMES_COMMIT}. Use --allow-other-version to override.")
    return {"version": version, "commit": commit, "path": str(source)}


def check_same_times(out: Path, source_info: dict, label: str) -> None:
    """A reference holds the dumps of one TIMES source. Refuse to extend (--only) or replace
    (a full run) a reference made with another TIMES version or commit: the v4.9.7 references
    stay as they are, and v4.9.8 ones go to another --out folder (harness 0.3.8, 26 Nov 2026)."""
    mf = out / "manifest.json"
    if not mf.exists():
        return
    old = json.loads(mf.read_text()).get("times") or {}
    oc, nc = (old.get("commit") or "")[:7], (source_info.get("commit") or "")[:7]
    same = (oc == nc) if (oc and nc) else (old.get("version") == source_info.get("version"))
    if not same:
        raise SystemExit(f"{label}: the reference in {out} was made with TIMES v{old.get('version')} @ "
                         f"{oc or '?'}; this source is v{source_info.get('version')} @ {nc or '?'}. "
                         f"Write it to another --out folder, or delete that folder first.")


def gams_version_line(lst: Path) -> str:
    if not lst.exists():
        return ""
    for ln in lst.read_text(errors="replace").splitlines()[:5]:
        if "GAMS" in ln:
            return ln.strip()
    return ""


def abort_lines(lst: Path, most: int = 5) -> list[str]:
    """The lines of a GAMS listing that say why the run stopped: GAMS's ``**** Exec Error ...`` lines
    (an ``abort`` statement writes "Execution halted: abort ... '<its text>'"). Empty if none."""
    if not lst.exists():
        return []
    hits = [ln.strip() for ln in lst.read_text(errors="replace").splitlines()
            if ln.startswith("****") and ("Exec Error" in ln or "Execution halted" in ln)]
    return hits[:most]


def solver_args(solver: str) -> list[str]:
    """The command-line parameters that give every model type of SOLVER_TYPES that it takes to ``solver``."""
    without = {"MIP": NO_MIP_SOLVERS, "RMIP": NO_RMIP_SOLVERS}
    return [f"{t}={solver}" for t in SOLVER_TYPES if solver.upper() not in without.get(t, ())]


def command_line_solvers(cmd: list[str]) -> dict:
    """The solver a GAMS command line names per model type (``{"LP": "CPLEX", "MIP": ...}``): the last one,
    so that a parameter of the suite's ``gams_args`` is recorded and not hidden. This is what was asked; an
    OPTION statement of the run file or of a hook goes before it, so what ran is read from the listing
    (ran_record)."""
    pairs = (a.split("=", 1) for a in cmd if "=" in a and not a.startswith("--"))
    return {k.upper(): v for k, v in pairs if k.upper() in SOLVER_TYPES}


def run_gams(gams: str, workdir: Path, runfile: str, idirs: list[str], solver: str, extra: list[str],
             tag: str, final_gdx: bool, gdx_name: str = "tjl_final", limits: dict | None = None) -> dict:
    limits = limits or {}
    cmd = [gams, runfile]
    cmd += [f"idir{i}={d}" for i, d in enumerate(idirs, start=1)]
    cmd += ["filecase=4", *solver_args(solver), f"o=tjl_{tag}.lst", "lo=2", f"logFile=tjl_{tag}.log",
            "profile=1", f"profileFile=tjl_{tag}_profile.txt", "stepSum=1"]
    if final_gdx:
        cmd.append(f"gdx={gdx_name}")
    if limits.get("threads", 0) > 0:
        cmd.append(f"threads={limits['threads']}")
    cmd += extra
    # The machine-wide run pool (runlimits.py, James, 26 Nov 2026): a run that solves reserves its
    # model's thread class, any other (pre-solve, CONVERT) 1 thread, and the RAM it needs (ram_need, first_ram_gb).
    # A GAMS/HiGHS solve reserves 2 (solve_hold; tq-q11): GAMS still gets the class, threads= above.
    # From 2 Dec 2026 (James; the job scheduler) a run that solves holds 1 thread while GAMS compiles
    # and generates, with its class earmarked, and takes the class when the solver starts.
    # GamsWatch raises the hold then, lowers it after barrier and records this run's peak RAM. The
    # wait to start is not part of wall_s.
    solves = solver.upper() != "CONVERT" and tag != "presolve"
    hold = solve_hold(solver, limits["threads"]) if solves and limits.get("threads", 0) > 0 else 1
    need_gb = (limits.get("ram_needs") or {}).get(tag) or limits.get("first_ram_gb") or DEFAULT_RAM_GB
    single = runfile_solves_once((workdir / runfile).read_text(errors="replace"))
    with PoolRun(f"{workdir.parent.parent.name}/{workdir.parent.name} {tag}", 1, need_gb,
                 pool=limits.get("pool"), max_parallel=limits.get("max_parallel", 0),
                 slot_dir=limits.get("slot_dir"), earmark=hold) as run:
        out_f, err_f = workdir / f"tjl_{tag}.stdout", workdir / f"tjl_{tag}.stderr"
        t0 = time.perf_counter()
        with open(out_f, "w") as so, open(err_f, "w") as se:
            proc = subprocess.Popen(cmd, cwd=workdir, stdout=so, stderr=se, text=True)
            watch = GamsWatch(run, workdir / f"tjl_{tag}.log", proc.pid, single_solve=single and solves)
            watch.follow(proc)
        wall = time.perf_counter() - t0
    tail = lambda f: f.read_text(errors="replace")[-2000:] if f.exists() else ""  # noqa: E731
    return {"command": cmd, "solvers_asked": {"run": solver, "command_line": command_line_solvers(cmd)},
            "solvers_ran": ran_record(workdir / f"tjl_{tag}.lst", workdir / f"tjl_{tag}.log"),
            "returncode": proc.returncode, "wall_s": round(wall, 3), "slot_wait_s": round(run.waited_s, 1), "pool_threads": hold, "pool_phases": watch.phases,
            "peak_ram_gb": watch.peak_ram_gb,          # null: not measured (ram_known)
            "stdout_tail": tail(out_f), "stderr_tail": tail(err_f)}


def prepare_workdir(work: Path, model: dict, overrides: dict, solver_opts: dict,
                    threads: int = 0) -> tuple[str, dict]:
    if work.exists():
        shutil.rmtree(work)
    work.mkdir(parents=True)
    for pattern in ("*.tjlref", "*.cgi"):
        for f in (REPO / "reference" / "gams").glob(pattern):
            shutil.copy(f, work / f.name)
    if model["kind"] == "dd":
        text = build_dd_run((REPO / "reference" / "templates" / "scenario.run").read_text(),
                            model["dd_files"], model["name"])
    else:
        text = Path(model["run_file"]).read_text(errors="replace")
    patched, report = patch_run(text, overrides)
    (work / "tjl_reference.run").write_text(patched)
    # work_files (harness 0.3.6): files a run reads from GAMS's working folder, such as the base prices of
    # elastic demand (com_bprice.gdx, readbprice.mod L8-12), copied in before each run
    for f in model.get("work_files", []):
        shutil.copy(f, work / Path(f).name)
    report = report.__dict__
    for name, path in solver_opts.items():
        opt = Path(path).read_text(errors="replace")
        if threads > 0 and name.lower() != "convert.opt":
            opt, changes = limit_threads(opt, threads)
            if changes:
                report.setdefault("solver_option_changes", {})[name] = changes
        (work / name).write_text(opt)
    return "tjl_reference.run", report


def find_solver_opts(model: dict, solver: str, variant: str | None = None, raw: dict | None = None) -> dict:
    """The solver option file of a solve run: ``{name: {"file": Path, "override": bool, "path": str}}``,
    or ``{}`` when there is none.

    The reference override (harness 0.3.11; James, 21 Dec 2026): a reference solve must be optimal, so
    where the model's own option file does not get there, the suite names a corrected one in
    ``solver_opt_override_dir`` and the model's file stays as its authors set it. Looked up in order:
    ``<solver_opt_override_dir>/<variant>/<solver>.opt``, ``<solver_opt_override_dir>/<solver>.opt``,
    then the model's own ``<solver_opt_dir>/<solver>.opt``.

    ``path`` is where the file was found, written from ``raw`` (the suite entry before its ``{root}``
    placeholders are filled), so a manifest never holds an absolute path; without ``raw``, the name.
    """
    name = f"{solver.lower()}.opt"
    places = []
    if model.get("solver_opt_override_dir"):
        if variant:
            places.append(("solver_opt_override_dir", f"{variant}/{name}", True))
        places.append(("solver_opt_override_dir", name, True))
    if model.get("solver_opt_dir"):
        places.append(("solver_opt_dir", name, False))
    for key, rel, override in places:
        p = Path(model[key]) / rel
        if p.is_file():
            where = f"{raw[key].rstrip('/')}/{rel}" if raw and raw.get(key) else name
            return {name: {"file": p, "override": override, "path": where}}
    return {}


def solver_options_source(opts: dict) -> dict:
    """The manifest's record of where each option file of a solve run came from (find_solver_opts):
    ``{name: {"override": bool, "path": "{root}/..."}}``, no machine path."""
    return {n: {"override": o["override"], "path": o["path"]} for n, o in opts.items()}


def convert(gdx: Path, out: Path, sysdir: str | None) -> dict | None:
    if not gdx.exists():
        return None
    m = convert_gdx(gdx, out, system_directory=sysdir)
    return {"symbols": len(m["symbols"]), "dir": out.name}


def read_solveinfo(gdx: Path, sysdir: str | None) -> dict:
    if not gdx.exists():
        return {}
    import gams.transfer as gt

    c = gt.Container(load_from=str(gdx), system_directory=sysdir)
    df = c["TJL_SOLVEINFO"].records
    if df is None:
        return {}
    return {str(r.iloc[0]): finite(r["value"]) for _, r in df.iterrows()}


RAM_KNOWN_FILE = "ram_known.json"      # in the work folder, while a reference is made again and has no manifest


def known_ram(out: Path, work_root: Path) -> dict[str, dict]:
    """What is known of the RAM of each run of a reference (``ram_known``, by run name), before it is made again:
    what its manifest carried from the runs before (``ram_known``; none from harness 0.3.13 and earlier), and the
    manifest's own runs, each judged by runs_ok. Without a manifest, because the last pass was interrupted: what
    that pass had carried (RAM_KNOWN_FILE)."""
    mf, kept = out / "manifest.json", work_root / RAM_KNOWN_FILE
    if not mf.exists():
        return json.loads(kept.read_text()) if kept.exists() else {}
    manifest = json.loads(mf.read_text())
    known = dict(manifest.get("ram_known") or {})
    ok = runs_ok(out, manifest)
    for tag, r in (manifest.get("runs") or {}).items():
        known[tag] = ram_known(known.get(tag, {}), r, ok[tag])
    return {t: k for t, k in known.items() if k}


def make_one(args, suite, model_name: str, variant: str, source_info: dict):
    model = suite["fill"](suite["models"][model_name])
    # Switch overrides: the variant's, then the model's own (suite `overrides`,
    # e.g. OBLONG NO for a crafted case), which may not touch the variant's.
    overrides = dict(VARIANTS[variant])
    for k, v in model.get("overrides", {}).items():
        if k.upper() in (x.upper() for x in overrides):
            raise SystemExit(f"{model_name}: suite override {k} clashes with variant {variant}")
        overrides[k.upper()] = str(v)
    out = args.out / model_name / variant
    only = parse_only(getattr(args, "only", None))     # empty: the full reference
    old_manifest = None
    check_same_times(out, source_info, f"{model_name}/{variant}")
    # The run pool (runlimits.py): this model's thread class (suite `threads`, 6 or 12; TIMESJL_THREADS or
    # --threads sets one count for every model) and the RAM each of its runs needs, from its peak the last
    # time it was OK, or more if it took more since (ram_known, read before the old reference is removed). A
    # run without one reserves the model's (suite `ram_gb`, else by tier: first_ram_gb).
    limits = dict(args.limits)
    limits["threads"] = args.limits["threads"] or model_threads(model)
    work_root = args.work / model_name / variant
    known = known_ram(out, work_root)
    limits["first_ram_gb"] = first = first_ram_gb(model)
    limits["ram_needs"] = {t: ram_need(k, first) for t, k in known.items()}
    args = argparse.Namespace(**{**vars(args), "limits": limits})
    if only and (out / "manifest.json").exists():
        old_manifest = json.loads((out / "manifest.json").read_text())
    elif out.exists():
        # no manifest until this reference is finished: kept here for the next one if this is interrupted
        work_root.mkdir(parents=True, exist_ok=True)
        (work_root / f"{RAM_KNOWN_FILE}.new").write_text(json.dumps(known))
        (work_root / f"{RAM_KNOWN_FILE}.new").replace(work_root / RAM_KNOWN_FILE)
        shutil.rmtree(out)
    (out / "raw").mkdir(parents=True, exist_ok=True)

    if model["kind"] == "dd":
        # extra_dd_dirs: crafted DD files kept in this repo (reference/dd/), searched
        # after dd_dir, so their names must not clash with files there.
        dd_dirs = [model["dd_dir"], *model.get("extra_dd_dirs", [])]
        idirs = [source_info["path"], *dd_dirs]
        inputs = [next((Path(d) / f"{f}.dd" for d in dd_dirs if (Path(d) / f"{f}.dd").exists()),
                       Path(dd_dirs[0]) / f"{f}.dd") for f in ["ts", *model["dd_files"], "milestonyr"]]
    else:
        idirs = [source_info["path"], *model.get("idirs", [])]
        inputs = [Path(model["run_file"])]
    extra = [f"--run_name={model_name}", *model.get("gams_args", [])]

    manifest = {
        "harness_version": HARNESS_VERSION, "model": model_name, "variant": variant, "overrides": overrides,
        "created_utc": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
        "host": {"platform": platform.platform(), "machine": platform.machine(), "cpus": os.cpu_count()},
        "times": source_info, "suite_entry": model, "runs": {}, "dumps": {},
        "inputs": {str(p): sha256(p) for p in inputs if p.exists()},
        "limits": {"threads": args.limits["threads"], "pool": args.limits["pool"],
                   "max_parallel": args.limits["max_parallel"]},
        "ram_known": known,      # from the runs before this pass; its own are in `runs` (known_ram adds them)
    }

    if old_manifest is not None:
        # keep what the reference already has; this pass adds its runs' dumps
        for key in ("runs", "dumps", "patch", "presolve_pass", "convert_pass", "postsolve_skipped", "vd", "vd_skipped"):
            if key in old_manifest:
                manifest[key] = old_manifest[key]
        manifest["harness_version"] = old_manifest.get("harness_version")
        manifest["created_utc"] = old_manifest.get("created_utc")
        for o in only:
            manifest[f"{o}_pass"] = {"harness_version": HARNESS_VERSION,
                                     "created_utc": dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds"),
                                     "host": manifest["host"], "inputs": manifest["inputs"]}
        manifest["host"] = old_manifest.get("host", manifest["host"])
        manifest["inputs"] = old_manifest.get("inputs", manifest["inputs"])
        if old_manifest.get("overrides", overrides) != overrides:
            raise SystemExit(f"{model_name}/{variant}: the reference was made with overrides "
                             f"{old_manifest.get('overrides')}, not {overrides}; rerun it in full")

    # Run 1..n: solves. The first solver also writes the ppm/coef dumps.
    for k, solver in enumerate([] if only else args.solvers):
        tag = f"solve_{solver.lower()}"
        work = work_root / tag
        opts = find_solver_opts(model, solver, variant, suite["models"][model_name])
        runfile, report = prepare_workdir(work, model, overrides, {n: o["file"] for n, o in opts.items()},
                                          args.limits["threads"])
        shutil.copy(work / runfile, out / "raw" / f"tjl_{tag}.run")
        manifest["patch"] = report
        base = place_indicator_base(work, solver) if sets_duc((work / runfile).read_text(), extra) else None
        extra_k = [*extra, *STEP_DUMP_FLAGS, POSTSOLVE_FLAG] if k == 0 else [*extra, "--TJL_NODUMP=1"]
        print(f"[{model_name}/{variant}] GAMS solve with {solver} ...", flush=True)
        res = run_gams(args.gams, work, runfile, idirs, solver, extra_k, tag, final_gdx=True, limits=args.limits)
        res["gams_version"] = gams_version_line(work / f"tjl_{tag}.lst")
        res["abort_lines"] = abort_lines(work / f"tjl_{tag}.lst")
        # GAMS's raw solver status and model status of every SOLVE of the run, from its listing (solveinfo
        # holds the last SOLVE's): a solve that is not 1/1 is recorded as GAMS gave it, not judged here
        res["solves"] = parse_solves(work / f"tjl_{tag}.lst")
        mip = mixed_integer_record(work, tag, solver)
        if mip is not None:
            res["mixed_integer"] = mip
        indic = indicator_record(work, tag, solver, base)
        if indic is not None:
            res["indicators"] = indic
        res["solveinfo"] = read_solveinfo(work / "tjl_solveinfo.gdx", args.sysdir)
        res["solver_options"] = {n: (work / n).read_text() for n in opts}
        res["solver_options_source"] = solver_options_source(opts)
        manifest["runs"][tag] = res
        if k == 0:
            manifest["dumps"]["ppm"] = convert(work / "tjl_ppm.gdx", out / "ppm", args.sysdir)
            manifest["dumps"]["coef"] = convert(work / "tjl_coef.gdx", out / "coef", args.sysdir)
        final_dir = "final" if k == 0 else f"final_{solver.lower()}"
        manifest["dumps"][final_dir] = convert(work / "tjl_final.gdx", out / final_dir, args.sysdir)
        if k == 0:
            keep_steps(work, out, manifest, tag, args.sysdir)
            keep_postsolve(work, out, manifest, args.sysdir)
        keep_vd(args.sysdir, work, out, manifest, "vd" if k == 0 else f"vd_{solver.lower()}",
                Path(source_info["path"]) / VDD_FILE, model_name, args.limits)
        for f in work.glob(f"tjl_{tag}*"):
            shutil.copy(f, out / "raw" / f.name)
        if res["returncode"] != 0:
            print(f"  GAMS returned {res['returncode']}; see {out / 'raw'}", flush=True)

    # Pre-solve state: SOLVE_NOW=NO makes solve.mod L22 skip the SOLVE
    # statement and maindrv.mod L114 skip reporting, so the end-of-run dump is
    # every symbol exactly as equation generation sees it, after eqmain,
    # bndmain, pp_qack and pp_clean (maindrv.mod L79-113, v4.9.7). pp_qack
    # changes sets the equations use (e.g. RTP_VNTBYR, RTPCS_VARF), so this,
    # not coef/, is the input for building the model from GAMS data. No model
    # is generated, so demo-licence size limits do not apply.
    # The same run writes the M1.3 checkpoints (TJL_CHECKPOINTS, CHECKPOINTS
    # above). In a --only presolve pass it also writes ppm/ and coef/ where the
    # reference has none. A --only pass runs only the runs it names.
    if not only or "presolve" in only:
        presolve_run(args, model, overrides, idirs, extra, out, work_root, manifest, model_name, variant,
                     ppm_coef_here=bool(only) and not ((out / "ppm").is_dir() and (out / "coef").is_dir()))
    if not only or "convert" in only:
        convert_run(args, model, overrides, idirs, extra, out, work_root, manifest, model_name, variant)
    status = finish(out, manifest, model_name, variant)
    (work_root / RAM_KNOWN_FILE).unlink(missing_ok=True)          # the manifest holds it now
    return status


def keep_steps(work: Path, out: Path, manifest: dict, tag: str, sysdir: str | None) -> int:
    """The steps of a stepped run, after its first solve run: steps/<k>/final (every symbol after the
    SOLVE of step k, tjl_step<k>.gdx) and raw/tjl_point<k>.gdx (GAMS's point file of that SOLVE, which
    the CONVERT run loads). Nothing for a run that is not stepped."""
    dumps = numbered_files(work, r"tjl_step(\d+)\.gdx")
    points = numbered_files(work, r"(?!tjl_).+_p(\d+)\.gdx")
    if not dumps:
        return 0
    if len(points) != len(dumps):
        raise SystemExit(f"{work}: {len(dumps)} step dumps but {len(points)} point files")
    for k, (d, p) in enumerate(zip(dumps, points), start=1):
        manifest["dumps"][f"steps/{k}/final"] = convert(d, out / "steps" / str(k) / "final", sysdir)
        shutil.copy(p, out / "raw" / f"tjl_point{k}.gdx")
    manifest["steps"] = len(dumps)
    manifest["runs"][tag]["steps"] = parse_solves(work / f"tjl_{tag}.lst")
    return len(dumps)


def keep_postsolve(work: Path, out: Path, manifest: dict, sysdir: str | None) -> str | None:
    """postsolve/ after the first solve run: every symbol at solve.mod L44 (tjl_postsolve.gdx, written
    by www_out.cgi), or, where GAMS wrote tjl_postsolve_skip.txt instead, ``postsolve_skipped`` in the
    manifest with the reason (POSTSOLVE_SKIPS) and no dump. Returns the reason, None for a dump. A run
    with neither (it ended before its SOLVE) has a missing dump, so the reference ends with CHECK."""
    note = work / "tjl_postsolve_skip.txt"
    if note.exists():
        reason = note.read_text(errors="replace").strip().lower()
        manifest["postsolve_skipped"] = {"reason": reason, "why": POSTSOLVE_SKIPS.get(reason, "")}
        return reason
    manifest["dumps"]["postsolve"] = convert(work / "tjl_postsolve.gdx", out / "postsolve", sysdir)
    return None


def vd_records(path: Path) -> int:
    """The records of one of gdx2veda's files: its lines, less the empty ones and the header lines
    (``*`` first) of a .vd file."""
    with open(path, errors="replace") as f:
        return sum(1 for ln in f if ln.strip() and not ln.startswith("*"))


def keep_vd(sysdir: str | None, work: Path, out: Path, manifest: dict, name: str, vdd: Path, run_name: str,
            limits: dict | None = None) -> dict | None:
    """<name>/ (vd/, vd_<solver>/): the files gdx2veda writes from a solve run's end-of-run GDX:
    ``gdx2veda tjl_final.gdx <TIMES source>/times2veda.vdd <run name>`` (its usage text), run in its own
    folder and kept whole (<run name>.vd the values, .vde the descriptions of the elements, .vds the
    set memberships). The manifest's ``vd.<name>`` records the command, the return code, the SHA-256
    of the .vdd file and each file's size and records. Nothing for a run whose ``postsolve_skipped``
    reason is in VD_SKIPS (``vd_skipped``). A run without tjl_final.gdx, a return code other than 0
    or no .vd file ends the reference with CHECK (finish)."""
    reason = (manifest.get("postsolve_skipped") or {}).get("reason")
    if reason in VD_SKIPS:
        manifest["vd_skipped"] = {"reason": reason, "why": "times2veda.vdd is the deterministic layout"}
        return None
    limits = limits or {}
    rec = {"dir": name, "run": run_name, "vdd": vdd.name, "returncode": None, "files": {}}
    manifest.setdefault("vd", {})[name] = rec
    gdx = work / "tjl_final.gdx"
    exe = shutil.which("gdx2veda", path=sysdir) if sysdir else shutil.which("gdx2veda")
    if not gdx.exists() or not vdd.exists() or exe is None:
        rec["error"] = "no tjl_final.gdx" if not gdx.exists() else f"no {vdd}" if not vdd.exists() else "gdx2veda not found"
        return rec
    rec["vdd_sha256"] = sha256(vdd)
    folder = work / name
    if folder.exists():
        shutil.rmtree(folder)
    folder.mkdir()
    cmd = [exe, str(gdx), str(vdd), run_name]
    # one thread of the run pool: gdx2veda reads the GDX and writes text, without a solver
    with PoolRun(f"{work.parent.parent.name}/{work.parent.name} {name}", 1, 1.0, pool=limits.get("pool"),
                 max_parallel=limits.get("max_parallel", 0), slot_dir=limits.get("slot_dir")):
        proc = subprocess.run(cmd, cwd=folder, capture_output=True, text=True, errors="replace")
    rec.update(command=cmd, returncode=proc.returncode, stdout_tail=proc.stdout[-2000:], stderr_tail=proc.stderr[-2000:])
    dest = out / name
    if dest.exists():
        shutil.rmtree(dest)
    dest.mkdir(parents=True)
    for f in sorted(folder.iterdir()):
        shutil.copy(f, dest / f.name)
        rec["files"][f.name] = {"bytes": f.stat().st_size, "records": vd_records(f)}
    return rec


def presolve_run(args, model, overrides, idirs, extra, out, work_root, manifest, model_name, variant, ppm_coef_here):
    """The pre-solve run (comment in make_one): presolve/ and the M1.3 checkpoints, and ppm/, coef/ if asked."""
    tag = "presolve"
    work = work_root / tag
    runfile, _ = prepare_workdir(work, model, {**overrides, "SOLVE_NOW": "NO"}, {})
    shutil.copy(work / runfile, out / "raw" / f"tjl_{tag}.run")
    flags = ["--TJL_CHECKPOINTS=1", *([] if ppm_coef_here else ["--TJL_NODUMP=1"])]
    print(f"[{model_name}/{variant}] GAMS pre-solve state and M1.3 checkpoints ...", flush=True)
    res = run_gams(args.gams, work, runfile, idirs, args.solvers[0], [*extra, *flags], tag,
                   final_gdx=True, gdx_name="tjl_presolve", limits=args.limits)
    res["gams_version"] = gams_version_line(work / f"tjl_{tag}.lst")
    res["abort_lines"] = abort_lines(work / f"tjl_{tag}.lst")
    # no solve, but the hook names the rule: it tells a --only pass that the kept solve runs are mixed-integer
    mip = mixed_integer_record(work, tag, args.solvers[0])
    if mip is not None:
        res["mixed_integer"] = mip
    manifest["runs"][tag] = res
    manifest["dumps"]["presolve"] = convert(work / "tjl_presolve.gdx", out / "presolve", args.sysdir)
    for name in CHECKPOINTS:
        manifest["dumps"][name] = convert(work / f"tjl_{name}.gdx", out / name, args.sysdir)
    if (work / f"tjl_{STEPPED_CHECKPOINT}.gdx").exists():
        manifest["dumps"][STEPPED_CHECKPOINT] = convert(work / f"tjl_{STEPPED_CHECKPOINT}.gdx", out / STEPPED_CHECKPOINT,
                                                        args.sysdir)
    if ppm_coef_here:
        manifest["dumps"]["ppm"] = convert(work / "tjl_ppm.gdx", out / "ppm", args.sysdir)
        manifest["dumps"]["coef"] = convert(work / "tjl_coef.gdx", out / "coef", args.sysdir)
    for f in work.glob(f"tjl_{tag}*"):
        shutil.copy(f, out / "raw" / f.name)
    keep_qa_log(work, out / "raw" / f"tjl_{tag}_qa_check.log")


def keep_qa_log(work: Path, dest: Path) -> bool:
    """The QA log (QA_CHECK.LOG, written by pp_qaput.mod) of a run, as GAMS left it: M1.3 change 25b
    compares TIMES.jl's log with it. GAMS writes it lower case under filecase=4."""
    qa = next((f for f in work.iterdir() if f.name.lower() == "qa_check.log"), None)
    if qa is None:
        return False
    shutil.copy(qa, dest)
    return True


def convert_run(args, model, overrides, idirs, extra, out, work_root, manifest, model_name, variant):
    """Last run: CONVERT for the matrix (matrix/, matrix_dictmap/) and the MPS file (raw/tjl_model.mps.gz).

    A stepped run (raw/tjl_point<k>.gdx from its solve run, keep_steps) gets them per step instead:
    steps/<k>/matrix, steps/<k>/matrix_dictmap, raw/tjl_model_step<k>.mps.gz, raw/tjl_dict_step<k>.txt.
    One CONVERT run goes through the loop of solve.stp; each step writes through its own option file
    and then loads the levels GAMS found at that step (www_out.cgi), so the next step's model is the
    solve run's. It has no matrix/ of its own: a stepped run has no single model."""
    tag = "convert"
    work = work_root / tag
    base_opt = REPO / "reference" / "gams" / "convert.opt"
    points = numbered_files(out / "raw", r"tjl_point(\d+)\.gdx")
    runfile, _ = prepare_workdir(work, model, overrides, {} if points else {"convert.opt": base_opt})
    for k, p in enumerate(points, start=1):
        shutil.copy(p, work / p.name)
        (work / optfile_name("convert", k)).write_text(step_convert_opt(base_opt.read_text(), k))
    if not points and sets_duc((work / runfile).read_text(), extra):
        # DUC YES makes CONVERT read option file 2 (INDIC_FILE above). Not built for a stepped run, whose
        # convert.op2 is step 2's: step 1 would write step 2's files, and its missing matrix is CHECK.
        (work / optfile_name("convert", 2)).write_text(base_opt.read_text())
    if points:
        extra = [*extra, *STEP_LOAD_FLAGS]
    shutil.copy(work / runfile, out / "raw" / f"tjl_{tag}.run")
    print(f"[{model_name}/{variant}] GAMS CONVERT ..." + (f" ({len(points)} steps)" if points else ""), flush=True)
    # CONVERT returns model status 14 (no solution), which err_stat.mod L63-69
    # (v4.9.7) turns into an ABORT unless ERR_ABORT=NO (default YES at
    # initsys.mod L174). The matrix dump is written by CONVERT before that
    # check, so disabling the abort only lets the run end cleanly; the model
    # generated is unchanged.
    res = run_gams(args.gams, work, runfile, idirs, "CONVERT", [*extra, "--TJL_NODUMP=1", "--ERR_ABORT=NO"], tag,
                   final_gdx=False, limits=args.limits)
    res["gams_version"] = gams_version_line(work / f"tjl_{tag}.lst")
    res["abort_lines"] = abort_lines(work / f"tjl_{tag}.lst")
    res["solveinfo"] = read_solveinfo(work / "tjl_solveinfo.gdx", args.sysdir)
    mip = mixed_integer_record(work, tag, "CONVERT")
    if mip is not None:
        res["mixed_integer"] = mip
    indic = indicator_record(work, tag, "CONVERT")
    if indic is not None:
        res["indicators"] = indic
    manifest["runs"][tag] = res
    if points:
        # each step's model must have the size it had in the solve run: the check that the loaded
        # levels gave CONVERT the solve run's models
        res["steps"] = parse_solves(work / f"tjl_{tag}.lst")
        solved = next((r["steps"] for t, r in manifest["runs"].items() if t.startswith("solve_") and r.get("steps")), [])
        size = lambda steps: [(s["rows"], s["columns"], s["nonzeros"]) for s in steps]  # noqa: E731
        res["steps_match_solve"] = bool(solved) and size(solved) == size(res["steps"])
    # (suffix of the work files, folder of the dumps): one pair, or one per step
    for sfx, dest in ([(f"_step{k}", f"steps/{k}/") for k in range(1, len(points) + 1)] if points else [("", "")]):
        manifest["dumps"][f"{dest}matrix"] = convert(work / f"tjl_matrix{sfx}.gdx", out / f"{dest}matrix", args.sysdir)
        manifest["dumps"][f"{dest}matrix_dictmap"] = convert(work / f"tjl_dictmap{sfx}.gdx",
                                                             out / f"{dest}matrix_dictmap", args.sysdir)
        if (work / f"tjl_dict{sfx}.txt").exists():
            shutil.copy(work / f"tjl_dict{sfx}.txt", out / "raw" / f"tjl_dict{sfx}.txt")
        if (work / f"tjl_model{sfx}.mps").exists():
            with open(work / f"tjl_model{sfx}.mps", "rb") as fi, \
                    gzip.open(out / "raw" / f"tjl_model{sfx}.mps.gz", "wb") as fo:
                shutil.copyfileobj(fi, fo)
    for f in work.glob(f"tjl_{tag}*"):
        shutil.copy(f, out / "raw" / f.name)


ONLY_RUNS = ("presolve", "convert")


def parse_only(only: str | None) -> tuple[str, ...]:
    """``--only`` as a tuple of run names (``presolve``, ``convert``); empty for a full reference."""
    if not only:
        return ()
    runs = tuple(dict.fromkeys(x.strip().lower() for x in only.split(",") if x.strip()))
    bad = [x for x in runs if x not in ONLY_RUNS]
    if bad or not runs:
        raise SystemExit(f"--only takes {', '.join(ONLY_RUNS)} or both, comma-separated; not '{only}'")
    return runs


def expected_abort(manifest: dict) -> dict | None:
    """The abort a crafted case is made to end with (``expect_abort`` of reference/crafted.toml, kept in
    the manifest's ``suite_entry``): ``{"returncode": <GAMS's return code>, "message": <text of the
    abort line>}``, or None for a run that should end cleanly."""
    e = (manifest.get("suite_entry") or {}).get("expect_abort")
    if not e:
        return None
    if not isinstance(e, dict) or not isinstance(e.get("returncode"), int) or not e.get("message"):
        raise SystemExit(f"{manifest.get('model')}: expect_abort takes {{ returncode = <int>, message = \"<text>\" }}, not {e!r}")
    return {"returncode": e["returncode"], "message": str(e["message"])}


def check_expect_abort(suite: dict, models: list[str]) -> None:
    """Stop before any GAMS run if a model's ``expect_abort`` is not well formed (expected_abort)."""
    for m in models:
        expected_abort({"model": m, "suite_entry": suite["models"][m]})


def abort_check(out: Path, manifest: dict, expect: dict) -> dict:
    """Each run of a case made to abort against ``expect``: it matches when GAMS returned the expected
    code and an abort line of its listing (``abort_lines``; else raw/tjl_<run>.lst) holds the expected
    message. A run that returned 0 did not abort, so it does not match either."""
    runs = {}
    for tag, r in manifest["runs"].items():
        lines = r.get("abort_lines")
        if lines is None:
            lines = abort_lines(out / "raw" / f"tjl_{tag}.lst")
        line = next((ln for ln in lines if expect["message"] in ln), None)
        rc = r.get("returncode")
        runs[tag] = {"returncode": rc, "line": line,
                     "matched": rc != 0 and rc == expect["returncode"] and line is not None}
    return {"expected": expect, "runs": runs,
            "as_expected": bool(runs) and all(x["matched"] for x in runs.values())}


def missing_outputs(manifest: dict) -> list[str]:
    """The dumps and Veda files that the runs of a reference should have given and did not."""
    # gdx2veda (harness 0.3.10): each solve run it was called for must have given a .vd file
    return [k for k, v in (manifest.get("dumps") or {}).items() if v is None] + [
        k for k, v in manifest.get("vd", {}).items()
        if v.get("returncode") != 0 or not any(f.lower().endswith(".vd") for f in v.get("files", {}))]


def solve_problems(runs: dict) -> dict[str, list[str]]:
    """What is wrong with the solves of a reference, by kind; each text starts with the name of its run."""
    return {"not optimal": solve_status_problems(runs), "not the required gap": gap_problems(runs),
            "not the solver asked for": solver_problems(runs),
            "solved without its indicator constraints": indicator_problems(runs)}


def writers(output: str, tags: list[str]) -> list[str]:
    """The runs, of ``tags``, that a missing output (missing_outputs) is held against. Where the name does not
    tell which solve run should have written it, all of them."""
    solves = [t for t in tags if t.startswith("solve_")]
    if output.rsplit("/", 1)[-1] in ("matrix", "matrix_dictmap"):
        return ["convert"]
    if output in ("presolve", *CHECKPOINTS, STEPPED_CHECKPOINT):
        return ["presolve"]
    if output in ("ppm", "coef"):                     # the first solve run, or the pre-solve run of a --only pass
        return [*solves, "presolve"]
    if output.startswith(("final_", "vd_")):
        return [f"solve_{output.split('_', 1)[1]}"]
    return solves


def runs_ok(out: Path, manifest: dict) -> dict[str, bool]:
    """Whether each run of a reference was OK, by the rules ``finish`` gives the whole reference its status with,
    applied to the run alone (ram_known): its return code, its solves, its outputs; for a case made to abort, the
    abort it should end with. Judged from the records, not from a stored ``status``: harness 0.3.10 and earlier
    called a reference OK whose solve was not optimal."""
    runs = manifest.get("runs") or {}
    expect = expected_abort(manifest)
    if expect is None:
        found = [p for ps in solve_problems(runs).values() for p in ps]
        ok = {t: r.get("returncode") == 0 and not any(p.startswith((f"{t}:", f"{t} ")) for p in found)
              for t, r in runs.items()}
    else:
        ok = {t: x["matched"] for t, x in abort_check(out, manifest, expect)["runs"].items()}
    bad = {t for o in missing_outputs(manifest) for t in writers(o, list(runs))}
    return {t: ok[t] and t not in bad and r.get("steps_match_solve", True) for t, r in runs.items()}


def finish(out: Path, manifest: dict, model_name: str, variant: str) -> str:
    # written first, so that nothing below can lose the record of the GAMS runs; again with the status
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1, default=str))
    missing = missing_outputs(manifest)
    runs = manifest["runs"].values()
    # A crafted case made to stop (expect_abort, reference/crafted.toml; e.g. a FATAL QA error): its runs
    # must abort as stated. An abort that matches counts as a clean end; another abort, or no abort, is CHECK.
    expect = expected_abort(manifest)
    # A reference solve must be optimal (harness 0.3.11; q1 of 18 Dec 2026, answered no by James on
    # 21 Dec 2026): a solve run not 1/1 is CHECK. A case made to abort has no solve to judge: its abort
    # check stands in for the return codes and for this rule alike.
    problems = {}
    if expect is None:
        ended = all(r["returncode"] == 0 for r in runs)
        problems = solve_problems(manifest["runs"])
    else:
        manifest["abort_check"] = abort_check(out, manifest, expect)
        ended = manifest["abort_check"]["as_expected"]
    status = "OK" if (not missing and ended and not any(problems.values())
                      and all(r.get("steps_match_solve", True) for r in runs)) else "CHECK"
    manifest["status"] = status
    (out / "manifest.json").write_text(json.dumps(manifest, indent=1, default=str))
    note = []
    if missing:
        note.append(f"missing: {', '.join(missing)}")
    note += [f"{what}: {'; '.join(found)}" for what, found in problems.items() if found]
    if expect is not None:
        ac = manifest["abort_check"]
        note.append("aborted as expected" if ac["as_expected"] else
                    "not the expected abort: " + ", ".join(f"{t} returned {x['returncode']}" + ("" if x["line"] else ", no matching abort line")
                                                          for t, x in ac["runs"].items() if not x["matched"]))
    print(f"[{model_name}/{variant}] {status}" + (f" ({'; '.join(note)})" if note else ""), flush=True)
    for line in raw_status_lines(manifest):
        print(f"[{model_name}/{variant}]   {line}", flush=True)
    return status


def raw_status_lines(manifest: dict) -> list[str]:
    """GAMS's raw codes of each solve that did not end with solver status 1 and model status 1 (``solves``
    of a run, else its ``solveinfo``), e.g. CPLEX's "optimal with unscaled infeasibilities", solver status
    4 with model status 1 or 7. Printed for the record, under the status line; from harness 0.3.11 such a
    solve of a solve run also makes the reference CHECK (solve_status_problems)."""
    lines = []
    for tag, r in manifest["runs"].items():
        solves = r.get("solves") or r.get("steps")
        if solves:
            codes = [(s.get("step"), s.get("solver_status"), s.get("model_status")) for s in solves]
        elif r.get("solveinfo") and "solvestat" in r["solveinfo"]:
            codes = [(None, r["solveinfo"].get("solvestat"), r["solveinfo"].get("modelstat"))]
        else:
            continue
        for k, ss, ms in codes:
            if ss is None and ms is None:
                continue
            if (ss, ms) != (1, 1) and not (tag == "convert"):
                lines.append(f"{tag}{'' if k is None or len(codes) == 1 else f' solve {k}'}: GAMS solver status "
                             f"{int(ss) if ss is not None else '?'}, model status {int(ms) if ms is not None else '?'}")
    return lines


def solve_status_problems(runs: dict) -> list[str]:
    """The solve runs (``solve_<solver>``) whose GAMS solve is not optimal, with the raw codes: a reference
    solve must end with model status 1 (Optimal) and solve status 1 (Normal Completion), or the
    reference is CHECK, never OK (q1 of 18 Dec 2026, answered no by James on 21 Dec 2026). Checked:
    TJL_SOLVEINFO's codes (``solveinfo``: modelstat, solvestat; the run's last SOLVE), and every SOLVE
    of the run's listing (``solves``, else a stepped run's ``steps``: model_status, solver_status of
    each SOLVE SUMMARY). A SOLVE recorded without an objective (``objective`` None, harness 0.3.12) is
    listed whatever its codes say. A solve run with no codes recorded is not shown optimal, so it is listed too.
    The pre-solve and CONVERT runs solve nothing and are not checked here; neither is a case made to
    abort (finish, expect_abort)."""
    code = lambda x: "?" if x is None else (int(x) if float(x).is_integer() else x)  # noqa: E731
    out = []
    for tag, r in runs.items():
        if not tag.startswith("solve_"):
            continue
        si = r.get("solveinfo") or {}
        m, s = si.get("modelstat"), si.get("solvestat")
        if m is None or s is None:
            out.append(f"{tag}: no solve status recorded (modelstat {code(m)}, solvestat {code(s)})")
        elif (m, s) != (1, 1):
            out.append(f"{tag}: modelstat {code(m)}, solvestat {code(s)}")
        solves = r.get("solves") or r.get("steps") or []
        for st in solves:
            m, s = st.get("model_status"), st.get("solver_status")
            if (m, s) != (1, 1):
                out.append(f"{tag} solve {st.get('step', '?')}: model status {code(m)}, solver status {code(s)}")
            if "objective" in st and st["objective"] is None:
                out.append(f"{tag} solve {st.get('step', '?')}: no objective value")
    return out


def unseen_solves(rec: dict, what: str = "mixed-integer solve") -> str | None:
    """Why the ``solves`` of a record (``mixed_integer``, or ``solvers_ran`` with ``what`` = solve) cannot be
    all of the run's, None when they can: the listing has another number of SOLVE SUMMARYs than the log has
    solver calls (OPTION SOLPRINT=SILENT leaves them out), or it has no such solve."""
    n, calls = rec.get("solve_summaries"), rec.get("solver_calls")
    if n is None or n != calls:
        return f"{'?' if n is None else n} solves in the listing, {'?' if calls is None else calls} solver calls in the log"
    return None if rec["solves"] else f"no {what} in the listing"


def gap_problems(runs: dict) -> list[str]:
    """The mixed-integer solves (``mixed_integer``, mixed_integer_record) not made with the gap their rule
    requires: relative 0, and then an absolute gap of 0 too, or ETL's relative 1e-6 (plan-q38). A gap the
    log does not show is listed too: it is the solver's default or unknown, not the required one. So is a
    solve run with solves that its record does not show (unseen_solves), and, when any run of the
    reference is mixed-integer, a solve run without a record (one kept by a --only pass from harness
    0.3.11 or earlier). Only the solve runs: CONVERT and the pre-solve run solve nothing.

    Open: under ETL's rule an absolute gap above 0 is recorded (``optca``) and not judged."""
    out = []
    mixed = [tag for tag, r in runs.items() if r.get("mixed_integer")]
    for tag, r in runs.items():
        if not tag.startswith("solve_"):
            continue
        mip = r.get("mixed_integer")
        if not mip:
            if mixed:
                out.append(f"{tag}: no record of its gap and solver, but the reference is mixed-integer ({', '.join(mixed)})")
            continue
        unseen = unseen_solves(mip)
        if unseen:
            out.append(f"{tag}: {unseen}")
        need = mip.get("optcr_required")
        for st in mip["solves"]:
            got, where = st["optcr"], f"{tag} solve {st['step']} ({st['solver']})"
            if need is None:
                out.append(f"{where}: {st['type']}, but the run named no rule for its gap")
            elif got is None:
                out.append(f"{where}: optcr {need:g} required, none shown in the log")
            elif not math.isclose(got, need, rel_tol=1e-9):
                out.append(f"{where}: optcr {got:g}, {need:g} required")
            elif need == 0 and st["optca"] is None:
                out.append(f"{where}: optca 0 required, none shown in the log")
            elif need == 0 and st["optca"] != 0:
                out.append(f"{where}: optca {st['optca']:g}, 0 required")
    return out


def solver_problems(runs: dict) -> list[str]:
    """The solves, of any model type, that GAMS gave to another solver than the one asked for, in any case
    of its name. The solver of each SOLVE SUMMARY (``solvers_ran``) must be the run's own
    (``solvers_asked.run``: a run called solve_highs must not hold a CPLEX solve; in the CONVERT run
    another solver means that no matrix was written) and the one the command line names last for that model
    type (``solvers_asked.command_line``: a ``MIP=`` of the suite's ``gams_args`` that an OPTION statement
    overrides must not pass unnoticed). A run with solves that its record does not show, or with none, is
    listed too (unseen_solves). Not the pre-solve run, which has no SOLVE.

    A run without ``solvers_ran`` was made by an older harness and kept by a --only pass: nothing is known of
    the solver of its LP solves, and it is not listed for that. Its ``mixed_integer`` record, if it has one
    (harness 0.3.12), is checked as that harness did; a solve run without that one is in gap_problems."""
    out = []
    for tag, r in runs.items():
        ran, mip = r.get("solvers_ran"), r.get("mixed_integer")
        if tag == "presolve" or not (ran or mip):
            continue
        unseen = (unseen_solves(ran, "solve") if ran else None) or (unseen_solves(mip) if mip else None)
        if unseen:
            out.append(f"{tag}: {unseen}")
        asked = r["solvers_asked"] if ran else {"run": mip["solver_asked"], "command_line": {}}
        for st in (ran or mip)["solves"]:
            want = dict.fromkeys(s.upper() for s in (asked["run"], asked["command_line"].get(st["type"], asked["run"])))
            if list(want) != [st["solver"].upper()]:
                out.append(f"{tag} solve {st['step']} ({st['type']}): {st['solver']} ran, {' and '.join(want)} "
                           f"{'was' if len(want) == 1 else 'were'} asked for")
    return out


def check_override_roots(suite: dict, models: list[str], repo: Path = REPO) -> None:
    """Stop before any GAMS run if a public model's reference override option file
    (``solver_opt_override_dir``, harness 0.3.11) would be read from outside this repository, e.g.
    because ``--root solver_opts=<elsewhere>`` replaced the suite's own root: anyone must be able to
    make a public model's reference again from the repository (test_suite.py, override_problems)."""
    problems = []
    for m in models:
        raw = suite["models"].get(m, {})
        value = raw.get("solver_opt_override_dir")
        if value is None or raw.get("redistribute") != "public":
            continue
        folder = Path(suite["fill"](value)).resolve()
        if not folder.is_relative_to(Path(repo).resolve()):
            problems.append(f"{m}: its override option folder {value} resolves to {folder}, outside the "
                            f"repository; a public model's override must be the repository's own (drop the --root)")
    if problems:
        raise SystemExit("cannot start:\n  " + "\n  ".join(problems))


def check_roots(suite: dict, models: list[str]) -> None:
    """Fail before any GAMS run if a requested model is unknown or needs a --root
    that was not given, so a long batch never stops halfway through."""
    problems = []
    for m in models:
        if m not in suite["models"]:
            problems.append(f"unknown model '{m}'")
            continue
        try:
            suite["fill"](suite["models"][m])
        except SystemExit as e:
            problems.append(f"{m}: {e}")
    if problems:
        raise SystemExit("cannot start:\n  " + "\n  ".join(problems))


def main(argv=None):
    p = argparse.ArgumentParser(description="Produce GAMS reference dumps for TIMES.jl")
    p.add_argument("--suite", type=Path, default=REPO / "reference" / "suite.toml")
    p.add_argument("--out", type=Path, required=True, help="reference output directory")
    p.add_argument("--work", type=Path, default=None, help="scratch directory for GAMS runs (default <out>/_work)")
    p.add_argument("--root", action="append", default=[], help="name=path for {name} placeholders in the suite")
    p.add_argument("--model", action="append", default=[], help="model name(s) from the suite; default all")
    p.add_argument("--tier", choices=["core", "milestone"], default=None,
                   help="without --model: only the models of this suite tier (default: every model)")
    p.add_argument("--variant", action="append", choices=list(VARIANTS), default=[])
    p.add_argument("--solvers", default="CPLEX", help="comma-separated; the first is the reference solver")
    p.add_argument("--gams", default="gams", help="GAMS executable")
    p.add_argument("--allow-other-version", action="store_true")
    p.add_argument("--only", default=None,
                   help="presolve: only the pre-solve run (M1.3 checkpoints, pre-solve dump; ppm/coef where "
                        "missing); convert: only the CONVERT run (matrix, dictionary, MPS); presolve,convert: "
                        "both. Added to an existing reference; no solve")
    # Local run limits: the machine-wide run pool (James, 26 Nov 2026; runlimits.py).
    p.add_argument("--threads", type=int, default=threads_override(),
                   help="solver threads per run, for every model: GAMS threads= and the threads line of solver "
                        "option files (default: each model's class, suite `threads`, 6 or 12; or TIMESJL_THREADS)")
    p.add_argument("--pool", type=int, default=default_pool(),
                   help="threads of the machine-wide run pool, 2 of them kept free (default 48, or TIMESJL_POOL; "
                        "0 disables the pool)")
    p.add_argument("--max-parallel", type=int, default=default_max_parallel(),
                   help="an optional limit on the number of GAMS runs at a time (default 0: none; or "
                        "TIMESJL_MAX_PARALLEL)")
    p.add_argument("--slot-dir", type=Path, default=default_slot_dir(),
                   help="directory of the run pool's ledger files (default <temp>/timesjl-run-slots, or "
                        "TIMESJL_SLOT_DIR)")
    a = p.parse_args(argv)
    parse_only(a.only)
    a.solvers = [s.strip().upper() for s in a.solvers.split(",") if s.strip()]
    a.work = a.work or (a.out / "_work")
    a.limits = {"threads": a.threads, "pool": a.pool, "max_parallel": a.max_parallel, "slot_dir": a.slot_dir}
    a.sysdir = gams_system_directory(a.gams)
    if a.sysdir is None:
        raise SystemExit(f"GAMS executable '{a.gams}' not found; pass --gams <path to gams>")
    roots = dict(r.split("=", 1) for r in a.root)
    roots = {k: str(Path(v).resolve()) for k, v in roots.items()}
    suite = load_suite(a.suite, roots)
    if "times_source" not in suite["roots"]:
        raise SystemExit("pass --root times_source=<path to TIMES_model @ 7064680>")
    source_info = check_source(Path(suite["roots"]["times_source"]), a.allow_other_version)
    models = a.model or [n for n, m in suite["models"].items() if a.tier is None or m.get("tier", "core") == a.tier]
    variants = a.variant or list(VARIANTS)
    check_roots(suite, models)
    check_override_roots(suite, models)
    check_expect_abort(suite, models)
    if not parse_only(a.only):
        check_indicator_solvers(suite, models, a.solvers)
    results = {}
    for m in models:
        for v in variants:
            results[f"{m}/{v}"] = make_one(a, suite, m, v, source_info)
    print(json.dumps(results, indent=1))
    return 0 if all(s == "OK" for s in results.values()) else 1


if __name__ == "__main__":
    sys.exit(main())
