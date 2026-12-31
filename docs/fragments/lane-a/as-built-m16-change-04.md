kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 4 as built (30 Dec 2026)

rptlite.rpt L10-134 and solsysd.v3 (`src/report/rptlite.jl`). The lines are
of two kinds, and only one needed new code.

- **Compile time: nothing new.** GAMS compiles the whole run before it runs
  a statement, so what L12-120 declare and the data of their data
  statements are in GAMS's memory before the solve, and `postsolve/` has
  them: SYSUC (27 labels) and SYSUCMAP (16: the first solsysd.v3 call only,
  G83), the alias WW, the data of `$SET RPT_OPT` (L16), PASTCV, RPM, SUCMAP,
  RNGMAP, OBJVAL_1, OBJVAL_2, SYSONE: 97 symbols declared in all (G84).
  TIMES.jl's compile phase (`compile_run`) already reads these lines as GAMS
  does when a compile reaches them (M1.4; M1.3 change 70 for solsysd.v3).
  `run_model` compiles with SOLVE_NOW NO, which skips the report files:
  giving its compile these lines is change 18's.
- **Execution: `rptlite!`**, one function per statement, in GAMS's order:
  `rptlite_opt!` (L17-19: RPT_FLOTS COM sets RPT_OPT FLO.1, the EPS entries
  are removed, FLO.3 gives FLO.1), `rptlite_rnglim!` (L57: RNGLIM, the
  projection of RNGMAP), `rptlite_salv!` (L124: SALV_INV of the past
  investments, with `rpt_ctst` for `(1-0%CTST%)`: initmty.mod L426-430 as
  GAMS resolves them, a run file's own `$SET OBLONG` read before the global
  that L427 sets under OBJ MOD, G85; `ctst(tm)` of the coefficients still
  takes OBJ MOD as OBLONG YES, to be corrected by its own change),
  `rptlite_vflo!`
  (L126-127: OBJ_VFLO), `rptlite_sysinv!` (L128), `rptlite_ioset!` (L130:
  F_IOSET) and L132 (COEF_RTP cleared). None of them reads the SOW arguments
  L10 shifts away, so they are the same for a SOW-indexed report (L10 tests
  the %SOLVEDA% seen inside rptlite.rpt: rptmain.mod L17's `$SETLOCAL` is
  not seen there, G7 and G62; the callers that keep their arguments set it
  with `$SET`). L131 (solsetv.v3 under SENSIS) is not translated:
  `rptlite!` stops when the %SENSIS% seen there is YES (SENSIS YES and
  SPINES not YES, maindrv.mod L33-36; a SENSIS run has no `postsolve/`: the
  reference's `postsolve_skipped`). `rptlite!` has no guard for the callers
  that jump over L12-134 (a fourth argument NO, L11) or for rptmain.mod
  L20-26: that is change 18's wiring.
- **Not registered.** `RPTLITE_STEP` is the entry for `RPT_STEPS`; the file
  does not push it, because `rpt_state.jl` and `test/unit/test_rpt_layer4.jl`
  (which tests that `RPT_STEPS` is empty and runs it on a hand-made dump)
  are not the lane's. It goes after the step of solsetv.v3 (change 3).

Checks. Layer 4 at 1e-6 and exact, with the step registered for the run, on
156 runs with `postsolve/` and `final/`: TIMES_Demo demo12 `reduce_off` and
`as_run` of the v4.9.8 suite reference, and the 77 cases of the crafted
reference set (demo12 itself among them), both variants (a Linux workstation, 30 Dec 2026): 0
mismatches; the 7 symbols written pass on every run; RNGLIM and SYSINV leave
the work list on every run, OBJ_VFLO on demo12_bndcst and demo12_ucattr,
F_IOSET on demo12_bndcst and demo12_mrkx; no symbol joins it. Compile time
(`test/unit/test_rpt_rptlite.jl`, with `TIMESJL_LAYER4_REFERENCE`): the 97
symbols of L12-120, and RPT_OPT's declaration, compiled by TIMES.jl from the
solve run's run file have the kind, dimension, domain and records of
`postsolve/`, on six runs (demo12 both variants, demo12_bndcst, demo12_gg,
demo12_levstd, demo12_alt).
Hand-made dumps (CI): every branch of the seven statements.

L17-19 have two crafted cases of their own, made for this change
(`reference/dd/demo12_rptflots/`: RPT_FLOTS COM and two RPT_OPT entries
entered as 0 under `$ONEPS`; `reference/dd/demo12_rptopt/`:
`$SET RPT_OPT 'FLO.3 1'`), references made on a Linux workstation, 30 Dec 2026.
On both variants of each, `postsolve/` holds RPT_OPT as the data statements
leave it (ACT.9 and FLO.1 EPS; FLO.3 = 1), `rptlite_opt!` gives FLO.1 = 1
alone and FLO.1 = 1 with FLO.3 = 1, and both equal `final/` exactly: L17
and L18 (an EPS entry is removed, G12) on the first, L16 and L19 on the
second. Layer 4 on the four runs: no mismatch, RPT_OPT leaves the work list.

Not exercised by any demo12 reference, so proved by the hand-made dumps
only: L124 (OBJ_SUMS has no PASTMILE year in demo12,
so the statement assigns nothing there; U22), the removals of L126 and L130,
L132 on a COEF_RTP that is not empty, and `rpt_ctst` with a run file that
sets OBLONG (no reference run file does; G85 is from a small GAMS program).
