kind: as-built
target: docs/m13-plan.md
before: ## Plan: the stochastic extension (approved by James, 20 Nov 2026)
---
## Change 69b as built (18 Dec 2026)

Damage costs as elastic supply curves carried from a base run (DAM_ELAST
'N'; James, 22 Nov 2026, #192 d1), translated from TIMES v4.9.8. Until now
both ends were refused (`UnportedError` in `write_bprice` and `readbprice!`).

- The base run, wrtbprice.mod L21-25 (`bprice_dam_records`,
  `src/prep/elastic.jl`): the commodities of RC with a DAM_ELAST 'N' record
  and neither DAM_BQTY nor a DAM_COST record in a milestone year get
  DAM_COEF(R,T,C,S) over RTCS_VARC, the marginal of EQE_COMPRD divided by
  COEF_PVT plus EPS (ppmain.mod L1039 gives these commodities EQE_COMPRD
  rows), and DAM_TVOC(R,T,C,'N') over RTC, the sum of DAM_COEF times the
  level of VAR_COMPRD. EPS arithmetic as GAMS's (G6). `write_bprice` writes
  them as `DAM_COEF.arrow` and `DAM_TVOC.arrow` in the base-price folder,
  beside `SOL_BPRICE.arrow`; without DAM_ELAST 'N' data the folder is the
  one change 69 wrote (same files, same labels). `write_bprice_after_solve`
  gives it JuMP's duals and levels (`column_ref`, new).
- The compile step already loads both from the folder (readbprice.mod
  L24-25, `gload_bprice!`, change 69).
- The next run, readbprice.mod L37-45 (`readbprice_dam!`, called by
  `readbprice!` at maindrv.mod L29): TRACKC from DAM_TVOC 'N' in the
  milestone years, less DAM_BQTY, less no DAM_ELAST 'N', less DAM_COST in a
  milestone year; DAM_COST(R,T,C,CUR) = 1 where the base value is positive,
  else EPS, for every milestone year and every member of CUR; DAM_TQTY $=
  the base value; DAM_TVOC and TRACKC cleared. It no longer sits behind the
  test for loaded base prices (L29-35): with no file DAM_TVOC is empty and
  it does nothing. L37 (`$IF NOT DEFINED DAM_ELAST`) is not tested on the
  data: the compile step loads DAM_TVOC only under the same test (L25,
  after the `$KILL` of L11), so a DAM_ELAST with no record still has its
  loaded DAM_TVOC cleared (L45).
- eqdamage.mod is unchanged: L64 keeps the base run's DAM_COEF, and
  EQ_DAMAGE sums DAM_COEF times VAR_COMPRD for a DAM_ELAST 'N' commodity
  (`dam_prep!`, `eq_damage!`, change 56). `$IF DEFINED DAM_COST` is read
  as DAM_COST having records (G35), which holds once L43 has assigned
  some; the case where L43 assigns none is U9.
- TRACKC holds nothing when wrtbprice.mod L21 runs: eqdamage.mod L160 and
  rptmisc.rpt L266 and L279 clear it, and nothing between them and
  wrtbprice.mod sets it (read in the source).

Crafted cases (`reference/dd/README.md`): `demo12_dambase` (demo12 with
`dam.dd` and DAM_ELAST 'N' on REG1's COA and GAS and REG2's ELC,
%TIMESED% NO) and `demo12_damed` (demo12 with DAM_ELAST 'N', LO and UP,
DAM_STEP and DAM_VOC on COA and ELC, %TIMESED% YES, reading the base run's
`com_bprice`).

Checks (`test/unit/test_elastic_dam.jl`, CI): the written records on a
state set by hand (the three tests of TRACKC, EPS, the sum); the base
folder round-trips, and is unchanged without DAM_ELAST 'N' data; the read
on a state set by hand (L39-45, EPS, years outside the milestones); the
chain from the DD files with TIMES.jl alone: demo12_dambase solved (HiGHS,
objective 24,391,292.52) writes DAM_COEF (36 records) and DAM_TVOC (18) for
COA, GAS and ELC and none for TOTCO2; demo12_damed reads them, makes COA
and ELC damage costs (12 EQ_DAMAGE rows, 2 EQ_OBJDAM rows, EQ_DAMAGE's
VAR_COMPRD coefficient the base run's DAM_COEF) and solves (objective
30,528,681.88). With `TIMESJL_BPRICE_REFERENCE` the same file feeds GAMS's
own marginals and levels through `bprice_records` and
`bprice_dam_records` and compares with GAMS's `com_bprice` records in its
final dump: demo12_edbase, both variants, SOL_BPRICE 120 of 120.

Still to do, on the GAMS references of both cases (made on w1 by the
managing session): demo12_dambase with `TIMESJL_BPRICE_REFERENCE` (DAM_COEF
and DAM_TVOC from GAMS/CPLEX's marginals against GAMS's); its
`com_bprice.gdx` copied to `reference/dd/demo12_damed/` with its Arrow form;
then demo12_damed, layers 1 to 3 from the DD files (`scripts/m13_gate.jl
--from-dd`), both variants.
