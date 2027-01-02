kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 88 as built (2 Jan 2027)

With REDUCE not YES an emission flow (any auxiliary flow in RPC_EMIS) has no factor 1+RTP_FFCX in the rows that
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

**The balance and the peak keep the factor.** cal_fflo.mod L16-18 sets its own
SHP1 with `$SET` alone. So with REDUCE off the rows that take the flow from it,
the commodity balance (eqcombal.mod L27, L72) and the peak equation
(eqpeak.mod L44, L65), have 1+RTP_FFCX, and the cost of the same emission has
not.

**Where RPC_EMIS comes from.** The header of `src/model/cal_red.jl` said it
stays empty with REDUCE NO. It does not. init_ext.vda L105 fills it from
FLO_EMIS, pp_prelv.vda L88 clears it, and ppm_ext.vda L97 fills it again
whatever REDUCE is. None of the three asks for an emission commodity (ENV):
L24-31 and L97 take any auxiliary flow given as a factor on a source flow, by
FLO_EMIS, FLO_EFF (init_ext.vda L96 adds it to FLO_EMIS), VDA_EMCB (emissions
only, init_ext.vda L100) or FLO_SUM with the commodity as its own group. With
REDUCE unset, pp_reduce.red L48-56 adds the emissions given by FLO_SUM on input
flows.

**The same pattern elsewhere.** A search of every file of v4.9.8 for a
`$SETLOCAL` followed by a `$SET` of the same name finds two: this one, and
eqcumflo.mod L15-16 (SW1 and SW2), which `eqcumflo.jl` already follows.

**demo12_ffcx against GAMS.** From the DD files and from GAMS's input dump,
every step, the matrix (8,700 rows with REDUCE off, 3,238 with REDUCE YES) and
the objective pass in both variants. GAMS/HiGHS gives 23,968,513.4585 with
REDUCE off and 23,969,562.5056 with REDUCE YES.

**demo12_ffcx, TIMES.jl with HiGHS, before and after.** Coefficients are those
of the gas flow of vintage 2015 in 2030 (RTP_FFCX 0.4). The rows of EQ_CUMFLO
and VAR_CUMFLO are in scaled units: the emission divided by 10 (`%CUFSCAL%`,
eqmain.mod L16; eqcumflo.mod L39). The limit of 1,000,000 in `ffcx.dd` is so an
upper bound of 100,000 on VAR_CUMFLO (bnd_cum.mod L24).

| | Old, REDUCE off | New, REDUCE off | REDUCE YES |
| --- | --- | --- | --- |
| EQ_CUMFLO (scaled) | 126 | 90 | 126, as 242.3 on the activity |
| EQ_OBJVAR | 6.572 | 4.694 | on the activity |
| EQE_COMBAL of ELCCO2 | 84 | 84 | 84, as 161.5 on the activity |
| VAR_CUMFLO, the cumulative emission (scaled; limit 100,000) | 100,000 | 79,349 | 100,000 |
| Objective | 23,969,562.5 | 23,968,513.5 | 23,969,562.5 |
