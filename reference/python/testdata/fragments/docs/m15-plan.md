# M1.5 run options: plan, part 1: the stepped (myopic) solve (14 Nov 2026)

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

## The changes

| # | Change | GAMS | Parity check |
| --- | --- | --- | --- |
| 1 | The per-step reference: harness 0.3.4 | none (the hooks at maindrv.mod L50 and solve.mod L44) | sizes of each step in the CONVERT run equal the solve run's; HiGHS on each step's MPS file; a reference that is not stepped unchanged |
| 6 | Done, 15 Nov 2026 ("Change 6 as built", below). A stepped run with OBJ ALT or LIN: the divisors of coef_alt.lin STP (`coef_alt_stp!`), with the crafted cases demo12_steplin, demo12_steplino, demo12_stepalt1, demo12_lin and demo12_alt. GAMS's rounding of `**` and POWER in `gpow` and `gpower` (G61). The DD reader sets ALTOBJ. OBJ ALT with several steps fails in GAMS itself (D42) | solve.stp L104-107, L124; coef_alt.lin L137-157; initmty.mod L421-423, L432 | layers 1 to 3 per step, both variants, from GAMS's input dump and from the DD files: all pass; CI: test_solve_stplin.jl on the fixtures of demo12_steplin |
| 7 | Done, 15 Nov 2026 ("Change 7 as built", below). The third crafted case, demo12_step3 (TIMESTEP 20; dispatching and unit commitment, blending, an inter-period store, load shifting, retirement and refits, costs on the storage flows). No change to the translation. GAMS itself keeps blending fixed at zero from the second step on (D43; that part of U7 is settled) | solve.stp L128, L203-207, L220, L232-233, L281 | layers 1 to 3 per step, both variants, from GAMS's input dump and from the DD files: all pass; CI: test_solve_stp3.jl on the fixtures of the case |

In change 3 a fixed variable stays a column: GAMS's matrix has the BACKWARD
and FORWARD variables as columns with equal lower and upper bounds, and the
layer 2 check compares them so. The JuMP model is built anew for each step.

Change 2 and change 3 are checked on GAMS's levels, not TIMES.jl's own, so a
difference in one step cannot hide in the next. Change 4 then runs the chain
on TIMES.jl's own levels. An LP can have more than one optimum; if a later
step's model differs from GAMS's only because an earlier step chose another
optimum with the same objective, the step's objective is still compared at
1e-6, and each side's optimum is cross-evaluated in the other's model, as
layer 3 does for every run.

## Change 7 as built (15 Nov 2026)

The third crafted stepped case, **demo12_step3** (`reference/dd/`,
`reference/crafted.toml`): demo12 with TIMESTEP 20 and the default overlap
(three steps: 2005-2020; 2020 and 2030; 2050), the DD files of five other
crafted cases and one of its own. It brings the variables that demo12_step
and demo12_step2 do not have:

## What demo12_step reaches, and what it does not

Reached (records in the dump of step 2): user constraints by region and
period (UC_R_EACH, UC_T_EACH, UC_RHSRT 8, UC_RHSRTS 6) with UC_RN 3, R_UC 2
and UC_BND 14; cumulative flow bounds (FLO_CUM 18, VAR_CUMFLO 18) through
bnd_cum.mod in each step; VAR_CAP with RTP_VARP 18 and NO_RVP 4; RTC_NET 84
and RTC_PRD 12; trade between the two regions; the salvage preparation

## Gate

**Criteria agreed by James on 2 Dec 2026 ("m15-g1 to g5 and m16-g1 to g5
yes, as recommended"); not passed.** A milestone gate is a rule-level
