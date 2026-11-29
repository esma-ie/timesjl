"""M14_DD rows for the public board from the dd-*.log files of a workstation pass (open models only)."""
import glob, json, os, re, sys

parts = sys.argv[1]
OPEN = ("TIMES_Demo-demo12", "TIMES-NZ-steady-v308", "TIMES-NZ-shift-v308", "OTCGEN-gc_ref", "OTNYC-s1_nyc_ref",
        "OTUS9r-reference", "OTUS9r-tax1_wo_mou")
rows = []
for model in OPEN:
    f = os.path.join(parts, f"dd-{model}.log")
    r = {"model": model}
    if not os.path.exists(f):
        print("missing", f); continue
    for s in open(f, encoding="utf-8", errors="replace"):
        m = re.match(r"^\W*== (\S+)/(reduce_off|as_run)[: ](.*)$", s.strip())
        if not m or m.group(1) != model:
            continue
        v, t = ("off" if m.group(2) == "reduce_off" else "as"), m.group(3)
        d = r.setdefault(v, {})
        st = "pass" if "PASS" in t else "fail" if ("FAIL" in t or "REFUSED" in t) else None
        if "M1.3 chain from DD files" in t:
            d["chain"] = st
        elif "model vs GAMS's matrix" in t:
            d["matrix"] = st
            k = re.search(r"\((\d+) rows", t)
            if k: d["rows"] = int(k.group(1))
        elif "HiGHS solve vs GAMS" in t:
            d["obj"] = st
            k = re.search(r"relative difference ([0-9.eE+-]+)", t)
            if k: d["rel"] = float(k.group(1))
        elif "cross" in t.lower() and st:
            d.setdefault("cross", st)
    rows.append(r)
for r in rows:
    print("    " + json.dumps(r, separators=(",", ":")) + ",")
