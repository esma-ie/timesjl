"""Run the small GAMS probes of this folder and write a plain result file for each.

    python reference/probes/run_probes.py --out <folder> [--gams gams] [--probe <name> ...]

They ask GAMS what its documentation does not say (reference/README.md, "Probes of GAMS and its solvers").
Each case is a GAMS process of its own, on one thread, in a temporary folder that is deleted afterwards with
its listing. A result file holds the GAMS version, the command-line parameters of each case, the solver that
ran and what the probe wrote: no licence line, no path and no time.
"""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "python"))

from gdx2arrow import gams_system_directory  # noqa: E402
from make_reference import gams_version_line, solve_types, solver_args  # noqa: E402

# probe -> its cases: (GAMS file, command-line parameters)
BOTH = [solver_args("CPLEX"), solver_args("HIGHS")]     # CPLEX first, as the control
PROBES = {
    "sos1_semicontinuous": [(f, [*s, *more]) for s in BOTH for f, more in
                            (("sos1.gms", []), ("semicont.gms", ["--UP=10"]), ("semicont.gms", ["--UP=INF"]))],
    "default_mip_solver": [("default_mip.gms", a) for a in ([], ["LP=CPLEX"], ["LP=HIGHS"], solver_args("HIGHS"))],
    "mip_marginals": [("mip_marginals.gms", [*s, *more]) for s in BOTH for more in
                      ([], ["--TIMES=YES"], ["--TIMES=YES", "requestMarginals=1"])]
                     + [("mip_marginals.gms", [*BOTH[0], "--TIMES=YES", "--FINAL=YES"])],     # HiGHS has no such option
    "convert_types": [("convert_types.gms", solver_args("CONVERT"))],
}
# the GDX files of convert_types and the symbols not worth printing: the rows and the coefficients
CONVERT_GDX = ("tjl_matrix.gdx", "tjl_dictmap.gdx")
SKIP = ("A", "ANl", "e", "i")


def gdx_symbols(path: Path, sysdir: str | None) -> list[tuple]:
    """(name, kind, description, column names, records) of every symbol of a GDX file."""
    import gams.transfer as gt

    c = gt.Container(load_from=str(path), system_directory=sysdir)
    out = []
    for name, sym in c.data.items():
        df = sym.records
        out.append((name, type(sym).__name__, sym.description, [] if df is None else [str(x) for x in df.columns],
                    [] if df is None else [[str(v) for v in row] for row in df.itertuples(index=False)]))
    return out


def gdx_lines(work: Path, sysdir: str | None) -> list[str]:
    lines = []
    for name in CONVERT_GDX:
        if not (work / name).exists():
            lines.append(f"{name}: not written")
            continue
        lines.append(f"{name}:")
        for sym, kind, text, columns, records in gdx_symbols(work / name, sysdir):
            if sym in SKIP:
                continue
            lines.append(f"  {sym} ({kind}, '{text}'): " + (f"{len(records)} records, columns {', '.join(columns)}" if records else "no records"))
            lines += ["    " + " | ".join(r) for r in records]
    return lines


def run_case(gams: str, sysdir: str | None, file: str, params: list[str]) -> tuple[str, list[str]]:
    """(GAMS version, result lines) of one case."""
    with tempfile.TemporaryDirectory(prefix="tjl_probe_") as d:
        work = Path(d)
        shutil.copy(HERE / file, work / file)
        shutil.copy(HERE.parent / "gams" / "convert.opt", work / "convert.opt")     # read by convert_types only
        # lo=0: no log, which would hold the licence; the listing stays in this folder
        rc = subprocess.run([gams, file, *params, "threads=1", "lo=0", "o=probe.lst"], cwd=work, stdout=subprocess.DEVNULL,
                            stderr=subprocess.DEVNULL).returncode
        lst, result = work / "probe.lst", work / "result.txt"
        version = re.search(r"\b\d+\.\d+\.\d+\b", gams_version_line(lst))
        ran = ", ".join(f"{s} ({t})" for t, s in solve_types(lst)) or "none (no SOLVE SUMMARY)"
        lines = [f"GAMS return code {rc}; solver that ran: {ran}"]
        if result.exists():
            lines += [ln.rstrip() for ln in result.read_text(errors="replace").splitlines()]
        elif "convert_types" not in file:
            lines.append("no result: the run stopped before the probe wrote one")
        if "convert_types" in file:
            lines += gdx_lines(work, sysdir)
        return version.group(0) if version else "?", lines


def main(argv=None) -> int:
    p = argparse.ArgumentParser(description="Run the GAMS probes of reference/probes")
    p.add_argument("--out", type=Path, required=True, help="folder for the result files (probe_<name>.txt)")
    p.add_argument("--gams", default="gams", help="GAMS executable")
    p.add_argument("--probe", action="append", choices=list(PROBES), default=[], help="default: all of them")
    a = p.parse_args(argv)
    exe = shutil.which(a.gams)
    if exe is None:
        raise SystemExit("GAMS not found; pass --gams <path to gams>")
    gams = str(Path(exe).resolve())          # each case runs in another folder
    sysdir = gams_system_directory(gams)
    a.out.mkdir(parents=True, exist_ok=True)
    for name in a.probe or PROBES:
        cases = [(f, params, *run_case(gams, sysdir, f, params)) for f, params in PROBES[name]]
        text = [f"TIMES.jl probe {name}, GAMS {', '.join(sorted({c[2] for c in cases}))}"]
        for f, params, _, lines in cases:
            text += ["", f"== {f} {' '.join(params) or '(no solver named)'}", *lines]
        (a.out / f"probe_{name}.txt").write_text("\n".join(text) + "\n")
        print("\n".join(text) + "\n", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
