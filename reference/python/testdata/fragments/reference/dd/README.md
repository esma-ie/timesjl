# Crafted cases: added data files

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

Each folder holds the files a crafted case in [`../crafted.toml`](../crafted.toml)
adds to an open suite model, to reach TIMES code paths no suite model's data
reaches. A crafted case inherits the licence of the model it extends; the files
here are TIMES.jl's own (GPL-3.0-or-later, like the repository) and contain no
data from any other model.

| Folder | Extends | What it adds | Made for |
| --- | --- | --- | --- |
| `demo12_lev/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_lev.run`: `demo12.run` with `$SET ANNCOST LEV` after `$SET OBJ MOD`. No DD file of its own | M1.3 change 29, 14 Nov 2026: coef_obj.mod L31-32 with %CTST% '**0' (MINYR stays MIYR_V1; ACL; RPT_OPT('OBJ','2')). Fixture `demo12_lev` |
| `demo12_levstd/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_levstd.run`: `demo12.run` with `$SET OBJ AUTO` in place of `$SET OBJ MOD`, and `$SET ANNCOST LEV`. No DD file of its own | M1.3 change 29, 14 Nov 2026: coef_obj.mod L31-32 with %CTST% empty (L32 restores MINYR). Fixture `demo12_levstd` |
| `demo12_sensis/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) and `demo12_stc/` | `demo12_sensis.run`: `demo12.run` with `$SET SENSIS YES` and the include of `stc.dd`: three deterministic solves, one per SOW. No DD file of its own | M1.3 change 70, 20 Nov 2026: the stochastic extension (docs/m13-plan.md, changes 70-76); GAMS 54.6.1 with CPLEX and HiGHS, both variants, objectives 24,713,780.44, 24,285,031.35 and 23,493,640.00. Fixtures `demo12_sensis_run`, `demo12_sensis_input` (layer 1 at the input dump) |
| `demo12_tradeoff/` | TIMES_Demo demo12 (`etsap-TIMES/TIMES_Demo` @ `962db86`, CC BY 4.0) | `demo12_tradeoff.run`: `demo12.run` with `$SET STAGES YES` and the include of `tradeoff.dd`. `tradeoff.dd`: UCEXT, REG1's transport CO2 over all periods (UC_COMNET); three tradeoff points (SW_SUBS 1.1 3), each with a phase-1 objective of the system cost plus 0.05, 0.2 or 1.0 times UCEXT (S_UCOBJ) and a phase 2 that keeps it (UC_RHS OBJ1 N EPS); Example 1c of the TIMES stochastics user note | M1.3 change 70, 20 Nov 2026: the stochastic extension (docs/m13-plan.md, changes 70-76); GAMS 54.6.1 with CPLEX and HiGHS, both variants, six solves: phase 1 24,883,487.36, 25,301,789.97, 26,927,934.45; phase 2 24,488,299.34, 24,793,662.61, 25,502,298.87. Fixtures `demo12_tradeoff_run`, `demo12_tradeoff_input` (layer 1 at the input dump) |

Make a crafted reference with the harness's `--suite` option, for example:

```
python reference/python/make_reference.py --suite reference/crafted.toml --out ../timesjl-reference --solvers CPLEX,HIGHS --root times_source=../TIMES_model --root times_demo=../TIMES_Demo --model TIMES_Demo-demo12_red17b
```

then the fixtures with `scripts/make_m11_fixture.jl`.
