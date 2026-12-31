kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 80 as built (31 Dec 2026)

prep_ext.stc L26-27 (v4.9.8): S_COM_CUM gets the records of S_COM_CUMNET
and S_COM_CUMPRD, moved from the BOH and EOH labels to the first and last
years.

- The source's domain is (R,BOHYEAR,EOHYEAR,C,BD,J,ALLSOW) (initmty.stc
  L44-45). The target keeps R, C, BD, J and WW and takes the start as
  ALLYEAR(BOHYEAR+BEOH(BOHYEAR)) and the end as LL(EOHYEAR+BEOH(EOHYEAR)).
  The lines have no other condition.
- Several source records can land on one target: BOH and the first year as
  a start; EOH and the last year as an end; and BOH and the first year as
  an end, since EOHYEAR holds BOH (initsys.mod L44). They share R, C, BD, J
  and WW, so GAMS's order between them is the start's place in BOHYEAR,
  then the end's place in EOHYEAR, and the last one gives the value, over
  a record already in S_COM_CUM too. This is the rule of G118; it is now
  run on GAMS for these two lines as well.
- `cum_stc!` (`src/ext/stc/prep_ext.jl`) wrote the moved records in the
  order of a Dict, so which record stayed was chance. It now sorts them by
  those two positions before writing. The fix is local to that loop.
- No reference changes. Of the eight stochastic crafted cases only
  demo12_stc3 has a record in these symbols (one S_COM_CUMNET record, given
  at two years), and none has a record at a label.

Check (Linux): `test/unit/test_m13_prep_ext_cum_order.jl`. Its first
testset puts two collisions on 16 commodities, 64 targets, with the value
the rule gives: with the old code 36 of 64 were wrong. Its second testset
holds the cases run on GAMS 54.6.1 for this change (L26-27 verbatim on a
small state, years 1960 to 2200, no solve): BOH.EOH with first.last; a
start at BOH against an end at EOH; four records on one target; an end at
BOH; EPS as the later record, at EOH and at a year; a target that already
holds a record, overwritten by a value and by EPS; the same years under
another SOW and another stage (no shared target); the pair under LO and
under FX. GAMS's 26 records are the expected values, and `cum_stc!` gives
exactly those.
