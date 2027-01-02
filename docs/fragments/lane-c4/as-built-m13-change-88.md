kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 88 as built (2 Jan 2027)

With REDUCE not YES an emission flow has no factor 1+RTP_FFCX in the rows that
take it through `%cal_red%` (cal_nored.red L15-19 and L27, v4.9.8; D87). Change
74e had taken out the other factor, 1+RTP_FFCS.

**Shown in GAMS.** A small program (GAMS 54.6.1, no TIMES data) includes
cal_nored.red and cal_red.red themselves, with a vintaged and a non-vintaged
process and RTP_FFCX 0.5:

| `%7` | cal_nored.red, vintaged / not | cal_red.red, vintaged / not |
| --- | --- | --- |
| empty | 1 / 1 | 1.5 / 1 |
| V | 1 / 1 | 1.5 / 1.5 |
| T | 1 / 1 | 1 / 1 |

**The balance keeps the factor.** cal_fflo.mod L16-18 sets its own SHP1 with
`$SET` alone, so with REDUCE off the commodity balance has 1+RTP_FFCX and the
cost of the same emission has not.

**Where RPC_EMIS comes from.** The header of `src/model/cal_red.jl` said it
stays empty with REDUCE NO. It does not. init_ext.vda L105 fills it from
FLO_EMIS, pp_prelv.vda L88 clears it, and ppm_ext.vda L97 fills it again
whatever REDUCE is.

**The same pattern elsewhere.** A search of every file of v4.9.8 for a
`$SETLOCAL` followed by a `$SET` of the same name finds two: this one, and
eqcumflo.mod L15-16 (SW1 and SW2), which `eqcumflo.jl` already follows.

**demo12_ffcx, TIMES.jl with HiGHS.** Coefficients are those of the gas flow of
vintage 2015 in 2030 (RTP_FFCX 0.4):

| | Old, REDUCE off | New, REDUCE off | REDUCE YES |
| --- | --- | --- | --- |
| EQ_CUMFLO | 126 | 90 | 126, as 242.3 on the activity |
| EQ_OBJVAR | 6.572 | 4.694 | on the activity |
| EQE_COMBAL of ELCCO2 | 84 | 84 | 84, as 161.5 on the activity |
| Cumulative emission (limit 100,000) | 100,000 | 79,349 | 100,000 |
| Objective | 23,969,562.5 | 23,968,513.5 | 23,969,562.5 |
