kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 78 as built (31 Dec 2026)

ppmain.mod's six statements of the form
`X(..,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),..) $= Y(..,BOHYEAR,EOHYEAR,..)`:
v4.9.8 L1009 (UC_CUMFLO), L1011 (UC_CUMACT into UC_CUMFLO), L1014
(FLO_CUM), L1016 (ACT_CUM into FLO_CUM), L1020 (UC_CUMCOM), L1024-1025
(COM_CUMNET and COM_CUMPRD into COM_CUM). The text is that of v4.9.7
L1007-1023, two lines lower; the request for this change named the v4.9.7
numbers.

- Several records of the right side can land on one target: a limit given
  at BOH and one given at the first year; a limit given at EOH and one
  given at the last year; and, since EOHYEAR also holds BOH (initsys.mod
  L44), an end given at BOH and one given at the first year. Up to four
  records meet. GAMS takes the records by the position of the start in
  BOHYEAR, then of the end in EOHYEAR, and the last one gives the value
  (G92 for L1009, L1014 and L1020; G118 for L1011, L1016 and L1024-1025).
- `shift!` in `src/prep/ppmain_cum.jl` wrote the moved records in the order
  of a Dict, so which record stayed was chance. It now keeps the two
  positions with each record and sorts before writing, as `cumflo_stc!`
  does since change 72.
- No reference changes. In the v4.9.8 references of the five open suite
  models only ACT_CUM has records at a label (demo12, OTNYC, OTUS9r), and
  no two records share a target.

Check (host w1, Ubuntu): `test/unit/test_m13_ppmain_cum_order.jl`, 252
colliding targets on the demo12 prelv checkpoint (the three collisions of
G92, through each of the six statements, on 12 processes or commodities).
All 252 have the value G92's rule gives; with the old code 117 did not.
A second testset holds the cases the second reader ran on GAMS 54.6
(ppmain.mod L1009-1027 of v4.9.8 verbatim): four records on one target, an
end at BOH, EPS as the later and as the earlier record, and a target that
already holds a record. Its expected values are GAMS's results (G118; U41
is settled by it). The crafted states that GAMS ran before
(`test/unit/test_m13_ppmain_cum.jl`) pass as before.
