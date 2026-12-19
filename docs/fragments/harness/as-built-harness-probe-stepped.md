kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## The probe on stepped runs, as built (18 Dec 2026)

`scripts/m13_probe.jl` (the nightly's layer-1 probe) compared the coef ->
presolve steps of a stepped run on every symbol at the pre-solve dump. That
dump holds the state after the loop of solve.stp (every step without a
solve), so eqobsalv_prep, eqmain_prep and pp_clean failed on the symbols the
loop assigns. The probe now leaves those out there, in stepped runs only,
as `scripts/m13_gate.jl` does: `STEPPED_LOOP_SYMBOLS` moved with its
docstring to `scripts/stepped_loop.jl`, with the filter
`stepped_presolve_names`; the probe includes it, and the gate through the
probe. The gate's own comparison is unchanged and still checks those
symbols after each step.

Check: the probe on demo12_step, demo12_step2, demo12_step3 and
demo12_steplin (v4.9.8 references, both variants): 28 FAIL lines before,
0 after (280 PASS). Unit test: `test/unit/test_stepped.jl`.
