# cuOpt lane: layer 3 on the GPU

[NVIDIA cuOpt](https://github.com/NVIDIA/cuopt) (Apache-2.0, a COIN-OR
project) solves LPs on the GPU with PDLP and barrier. This lane solves the
model TIMES.jl generates with cuOpt and checks the optimum against GAMS, with
the layer-3 tolerances of `docs/translation-guide.md`:

- the objective within 1e-6 (relative) of every GAMS optimum of the run;
- cuOpt's optimum feasible in GAMS's matrix (1e-6).

It is **informational**. No pull request waits on it, and it changes nothing
TIMES.jl generates (Phase 1). Layer 2 runs first: a run whose matrix differs
from GAMS's is reported as *skipped*, so a cuOpt result is never read against
a translation error. GPU solving belongs to Phase 2 (`docs/phase2-notes.md`,
P2-4); the lane collects the evidence early.

It runs every night in two places (James, 10 Nov 2026):

| Where | What | Results |
| --- | --- | --- |
| GitHub, GPU runner (Tesla T4) | public CI fixtures, at 25, 50 and 100% of the GPU | job summary and a 30-day artifact |
| James's workstation, WSL2 (Quadro RTX 4000) | fixtures and local reference runs (TIM allowed), at 100% | `~/timesjl-cuopt/nightly/` in WSL; never leaves the machine |

## What is pinned, and why

| Setting | Value | Why |
| --- | --- | --- |
| cuOpt | 26.10 (wheel `libcuopt-mathopt-cu12==26.10.*`; `-cu13` with `--cuda 13`) | cuOpt.jl 0.5.0 loads only 26.10; `Project.toml` pins `cuOpt = "=0.5.0"`. Change the two together. |
| Method | `barrier` and `pdlp`, one solve each, both with crossover; `dual_simplex` on request | cuOpt's default, *concurrent*, returns whichever method finishes first, so two nights would not compare. Crossover gives a vertex, as CPLEX's crossover does for the references. |
| PDLP tolerances | 1e-6 (`--pdlp-tol`) | cuOpt's default is 1e-4, too loose for a 1e-6 objective check. |
| Barrier | cuDSS deterministic mode | The same factorisation every night. |
| CPU threads | no limit for `barrier` and `pdlp`, which solve on the GPU; `TIMESJL_THREADS`, default 12 (4 on the GitHub runner), for `dual_simplex`, which solves on the CPU | James, 27 Nov 2026 (#207 d10). A GPU run's CPU side (presolve, the host side of barrier's factorisation, crossover) keeps cuOpt's default thread count; a CPU solve keeps the local run limit (CLAUDE.md). |
| GPU share | 100% unless `sweep.sh` sets a lower one | See below. |
| Gate | `barrier` (`--gate`); the GitHub nightly gates on `pdlp` (variable `CUOPT_GATE`) | Only its failures set the exit code; the other method is reported, as evidence for Phase 2. The nightly's gate is PDLP with crossover (James, 27 Nov 2026, issue #100). |
| Expected failures | `expected_failures.toml` (`--expected-failures`; `none` reads no list) | A listed run and method is still solved and reported, as "expected fail", but does not gate. The list holds the two PDLP failures of every night since 27 Nov 2026, `demo12_bndcst` and `demo12_tsoff_gg2` (James, 28 Dec 2026). When a listed case passes, the job summary says so: take it off the list. |

Everything else keeps cuOpt's defaults (including its LP presolve). The
report records every parameter set, the cuOpt version, the GPU, the driver,
the GPU share and the CPU threads.

## GPU-share sweep

`sweep.sh` runs `cuopt_layer3.jl` once per GPU share, one level at a time,
and `sweep_summary.py` puts the levels side by side:

```bash
scripts/cuopt/sweep.sh --out sweep --shares "25 50 100" -- --only demo12_off --quiet
```

- **How a share is set.** NVIDIA MPS (Multi-Process Service) caps a process
  to a percentage of the GPU's threads (Volta and newer); in practice that is
  a share of the SMs, about 10 of a T4's 40 at 25%. Each level gets
  its own MPS daemon with `set_default_active_thread_percentage`, set before
  the run's CUDA context exists; with MPS the 100% level runs under MPS too,
  so the cap is the only thing that changes.
- **Where.** MPS needs native Linux. NVIDIA does not ship it for WSL2, so on
  the workstation only 100% runs; levels below are recorded as *skipped*,
  never run uncapped under their label.
- **What is compared.** cuOpt's own solve time (not Julia start-up or model
  generation), the speed-up of the full GPU over each smaller share, and
  whether the objective is the same at every share. nvidia-smi is sampled
  every second (utilisation, memory, SM clock, power, temperature), and the
  compute processes every two seconds to show that the MPS server carried
  the run.
- **Read with care.** "GPU busy" is the share of *time* a kernel ran, not of
  SMs; a capped level can still read near 100%. A small model (demo12 has
  8,695 rows) cannot fill even a quarter of a GPU, so its times hardly change
  with the share: it measures the fixed costs. Scaling shows on models of
  hundreds of thousands of rows and up.

## Running it by hand

From the repository root on a Linux machine with an NVIDIA GPU (compute
capability 7.0+; 7.5+ for CUDA 13), with `libcuopt_mathopt.so` on
`LD_LIBRARY_PATH` (`wsl2/setup_cuopt.sh` does all of this):

```bash
julia --project=scripts/cuopt -e 'using Pkg; Pkg.resolve(); Pkg.instantiate()'

# the public CI fixtures (test/fixtures/public_fixtures.toml); --only demo12_off for one
julia --project=scripts/cuopt scripts/cuopt/cuopt_layer3.jl cuopt.json --only all --summary cuopt.md

# a reference run on the workstation (as scripts/parity_report.jl --ref)
julia --project=scripts/cuopt scripts/cuopt/cuopt_layer3.jl otus.json --ref ~/timesjl-reference --root otus=../OTUS9r OTUS9r-reference
```

The JSON has the record shape of `scripts/parity_report.jl` (`meta.lane =
"cuopt"`), one layer-3 record per GAMS solver and cuOpt method. It is not
embedded in the dashboard. A report of a model that is not
`redistribute = "public"` (TIM) stays on James's machine: never commit,
attach or publish it.

## Nightly on GitHub

`.github/workflows/nightly-gpu.yml`, at 02:17 UTC and on demand, on the GPU
larger runner named by the repository variable `GPU_RUNNER` (default
`gpu-t4`: Linux, 4 vCPU, Tesla T4 16 GB, NVIDIA GPU-optimised image). On
since 10 Nov 2026; the variable `CUOPT_NIGHTLY=false` switches it off.

What it runs comes from the workflow inputs (manual runs), else these
repository variables, else the defaults:

| Variable | Default | Example |
| --- | --- | --- |
| `CUOPT_FIXTURES` | `demo12_off` | `all` (every public fixture with a GAMS optimum) |
| `CUOPT_GPU_SHARES` | `25 50 100` | `100` |
| `CUOPT_METHODS` | `barrier pdlp` | `barrier pdlp dual_simplex` |

The job summary is `sweep.md`; the whole output directory is kept as an
artifact for 30 days.

### Open reference runs on the GitHub runner

The runner has no GAMS and cannot see the workstation's reference folder, so
the open models' reference runs reach it as release assets (James, 22 Nov
2026: yes to publishing them; rule-level, test data). On the workstation,
`make_ref_bundle.py` packs the reduce_off run of each model, keeping only what
`cuopt_layer3.jl --ref` reads, then publishes them as a pre-release:

```powershell
C:\git\esma\.timesjl-venv\Scripts\python.exe scripts\cuopt\make_ref_bundle.py `
  --ref ..\timesjl-reference --sources ..\timesjl-sources --out D:\workspace\timesjl-cuopt-bundle `
  --release cuopt-ref-2026-11-22 `
  TIMES-NZ-steady-v308 TIMES-NZ-shift-v308 OTCGEN-gc_ref OTNYC-s1_nyc_ref OTUS9r-reference OTUS9r-tax1_wo_mou
```

- **What is in each zip.** `<model>-reduce_off.zip` holds the `presolve`,
  `matrix`, `matrix_dictmap` and `final` dumps, the run file, a cut-down
  `manifest.json` (return codes, model status, objective and size of each GAMS
  run; no paths, host, commands or timings: GAMS timings are for the local
  board only), the model's `LICENSE` and a `NOTICE.md`. `SHA256SUMS` lists the
  zips. The script refuses a model that is not `redistribute = "public"`, and
  a zip that still holds a local path or the user's name.
- **Running it.** Actions → Nightly GPU (cuOpt) → Run workflow, with
  `ref_release` set to the tag. `ref_models` picks models (default `all`),
  `shares` defaults to `100` here, and `time_limit` caps each solve (default
  1800 s). One job per model, each on its own GPU runner (at most 3 at a
  time), so one model running out of memory or time does not stop the
  others. Each job's summary and artifact (`cuopt-ref-<model>-<run id>`) hold
  its results. The nightly schedule is unchanged.
- **Only from `main`.** The runner group `gpu` takes this workflow from `main`
  only, so a change to the workflow is tested after its merge. The workflow
  has no `pull_request` trigger, so forks cannot run code on the paid runner.
- **Only after a local pass.** No run with `ref_release` (or of any model or
  fixture beyond the nightly's) starts until the same models pass in the
  local WSL2 nightly (James, 22 Nov 2026). The first full run on the T4 (run
  45055717888, 22 Nov 2026) solved none of the six: barrier ended with a
  numerical error or the time limit, PDLP with the time limit or outside
  1e-6. That is issue #100. The scheduled nightly (demo12_off) is not paused
  (James, 25 Nov 2026).

## On James's workstation (Windows 11, Quadro RTX 4000): WSL2

cuOpt runs on Linux only, and on Windows 11 through WSL2. `wsl2/` sets that up
without touching Windows, GAMS, CPLEX or the reference runs, and registers the
local nightly:

```powershell
# from the Windows checkout's root, as administrator the first time
powershell -ExecutionPolicy Bypass -File scripts\cuopt\wsl2\setup_wsl2.ps1 -RegisterNightly
```

1. `setup_wsl2.ps1` (Windows): checks the driver (527.41+ for CUDA 12) and
   the GPU, installs Ubuntu 26.04 in WSL (24.04 if WSL does not offer it),
   then runs the Linux half. A new distribution asks for a Linux user first;
   run the script again after that. It writes no `.wslconfig` unless
   `-Processors` or `-Memory` is given.
2. `setup_cuopt.sh` (Ubuntu; also works on a native Ubuntu): Julia, the cuOpt
   wheel in `~/.venvs/cuopt`, `~/.config/timesjl/cuopt.env` (sourced from
   `~/.bashrc`), `~/.config/timesjl/cuopt-nightly.conf`, a TIMESjl checkout
   in `~/git/TIMESjl`, a small LP on the GPU (objective 205) and demo12.
3. With `-RegisterNightly`, `register_nightly.ps1` registers the Windows
   scheduled task "TIMESjl cuOpt nightly (WSL2)", every night at 01:17
   (`-NightlyAt`). It runs `nightly_task.py`, which reserves 2 threads in the
   workstation's run pool (`reference/python/runlimits.py`, as
   `make_reference.py` does) and runs `nightly_local.sh` in WSL. The task wakes
   the computer, runs while James is logged on, and catches up after a
   missed night. `-Until <date>` sets the last night it may start. James
   (11 Nov 2026): it runs until 8 Dec 2026, then it is stopped and reassessed
   (`register_nightly.ps1 -Distro Ubuntu-24.04 -Until 2026-12-08`).

`nightly_local.sh` moves the WSL checkout to `main` (unless it has local
changes), then solves what `~/.config/timesjl/cuopt-nightly.conf` lists:
`FIXTURES` (default `demo12_off`; `all` for every fixture) and `REF_MODELS`
(reference runs, copied from `C:\git\esma\timesjl-reference` to the Linux
side first). Edit that file to change the set; no commit is needed. Results:
`~/timesjl-cuopt/nightly/<date>/`, `latest` pointing at the newest, 30 nights
kept; from Windows, `\\wsl.localhost\Ubuntu-26.04\home\<user>\timesjl-cuopt\nightly\latest\`.
The task's own log is `%LOCALAPPDATA%\timesjl\cuopt-nightly.log`.

Notes for the workstation:

- **Never install a Linux NVIDIA driver inside WSL.** The Windows driver
  provides the GPU there; the script warns if it finds one.
- **Keep data on the Linux side.** `/mnt/c` is slow; the nightly copies
  reference runs with `rsync` before solving them.
- **Run limits.** A cuOpt run on the GPU has no limit on its CPU threads; a
  cuOpt run that solves on the CPU (`dual_simplex`) uses at most 12. The scheduled
  nightly reserves 2 threads in the Windows run pool (James, 27 Nov 2026); a run started by hand
  in WSL does not, so the pool sees it only through the measured load.
- **Timings from WSL are indicative.** Compare them only with each other.
- **The Quadro RTX 4000 has 8 GB.** PDLP needs little memory; barrier's
  factorisation is the part that may not fit on the largest models.

## MPS files shared with NVIDIA (B200)

Apart from the lane, NVIDIA's cuOpt team solves some of the open models on
B200 GPUs. Nothing here depends on it: no nightly, no gate.

- **15 Oct 2026:** first contact with NVIDIA.
- **From 11 Nov 2026:** James sent the GAMS CONVERT MPS files (variant
  `as_run`, from the reference runs) of five open runs: TIMES_Demo demo12
  (CC BY 4.0), OTCGEN gc_ref, OTNYC s1_nyc_ref, OTUS9r reference and OTUS9r
  tax1_wo_mou (CC BY-SA 4.0). CONVERT writes generic row and column names
  (`e1`, `x1`, ...). TIMES-NZ was not in the set. Nothing from TIM,
  JRC-EU-TIMES or any model without an open licence left the workstation.
- **From about 16 Nov 2026:** NVIDIA solved them on B200s and sent back a
  summary of its results.

The results are not published in this repository until publishing is agreed
with NVIDIA (James, 26 Nov 2026). They are kept on James's workstation.
