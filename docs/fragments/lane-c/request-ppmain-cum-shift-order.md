kind: request
target: docs/m13-plan.md
---
A follow-up change, outside lane C's paths (found by the second reader of
M1.3 change 72; the managing session numbers it).

`shift!` in `src/prep/ppmain_cum.jl` (L57-66) translates
`X(..,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),..) $= X(..,BOHYEAR,EOHYEAR,..)`
for ppmain.mod L1007, L1014 and L1018 (v4.9.8). It collects the moved
records while it walks a Dict and writes them in that order. When two
records land on one target (a limit at BOH and one at the first year; a
limit at EOH and one at the last year), which of them stays depends on the
hash order. GAMS takes the right-side records by the position of the start
in BOHYEAR, then of the end in EOHYEAR, and the last one gives the value
(G92: a year record beats a BOH record, an EOH record beats a year record).

The fix is the one `cumflo_stc!` has since change 72 (src/ext/stc/stages.jl,
stages.stc L181): keep each record's two positions (`bax.pos`, `eax.pos`)
with it and sort before writing. Where `to` maps several sources to one
target (L1014, ACT_CUM into FLO_CUM at %PGPRIM%) the order within one
statement is the same rule. Check: a unit test with the three collisions of
G92 on FLO_CUM, UC_CUMFLO or COM_CUMNET; layer 1 at the ppm checkpoint is
unchanged on every fixture (no reference has such a pair, or the result
would have differed from run to run).
