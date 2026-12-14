# Known differences from GAMS

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

Justified, reviewed differences between TIMES.jl output and the GAMS
reference. Anything not listed here is a parity failure.

| # | Component | Test model(s) | Difference | Justification | Approved by |
| --- | --- | --- | --- | --- | --- |
| K2 | The input dump TIMES.jl writes from DD files (`write_dump`, `src/dd/writedump.jl`, M1.4 change 5) | every open suite model | Variables and equations are written without their GAMS type (`positive`, `=E=`, ...) and a scalar one without its record. GAMS's input dump has both. | GAMS takes them from statements that run after the input checkpoint (variable subtypes, equation definitions), which TIMES.jl translates itself (M1.1). Nothing in TIMES.jl reads them from the input dump. The symbols written are the same as GAMS's (G57), and every set, parameter and label is identical. | James Glynn, 11 Nov 2026 (explicit yes, #96; first taken from the merge of #91, 10 Nov 2026) |
| K3 | The GAMS licence level (`%SYSTEM.LICENSELEVEL%`) in the compile from DD files (`compile_run(...; licencelevel)`, `src/dd/compile.jl`, M1.4 change 6) | every model whose run file does not set VAR_UC | GAMS reads the licence of the machine it runs on: level 2 (demo or community licence) sets `VAR_UC YES` (initmty.mod L448), so the user constraints take the slack form; a full licence leaves VAR_UC unset. TIMES.jl has no GAMS licence: `licencelevel` is a run option, 0 by default, which behaves as the full licence of the reference workstation (`scripts/run_dd.jl --licence-level 2` gives the demo licence's model). | The reference runs of record are made with a full licence (CLAUDE.md), and every open suite model compiles to their input dumps with the default. initsys.mod L18 is the only other test of the level (`$SET TMP Runtime`, no effect on the model). docs/discrepancies.md (VAR_UC under the demo licence). | James Glynn, 9 Nov 2026 (#84, decision 1: a run option, default as on his workstation) |
