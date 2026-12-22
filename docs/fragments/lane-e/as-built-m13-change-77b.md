kind: as-built
target: docs/m13-plan.md
before: ## Open items
---
### Change 77b as built (22 Dec 2026)

Step 2 of change 77 was split (stp-q1, James, 22 Dec 2026): 77b, elastic
demand, here; 77c, damage costs, later.

`stp_step_bounds!` (`src/model/bnd_stp.jl`) now translates solve.stp L211,
`%VAR%_ELAST.FX(RTC(R,BACKWARD(T),C),S,J,BD%SOW%)$(COM_TS(R,C,S)$RCJ(R,C,J,BD)) = VAR_ELAST.L(RTC,S,J,BD)`,
over RTC, COM_TS and every BD of RCJ as written (a record that is no column
of the step stays in the table only), and L276,
`VAR_ELAST.FX(RTCS_VARC(R,FORWARD(T),C,S),J,BD)$RCJ(R,C,J,BD) = 0`, on the
literal VAR_ELAST. `stp_bndmain!` translates bndmain.mod L20-21, which
solve.stp L319 runs after every step (they are not under `$IF %2==0`): the
upper bound of every VAR_ELAST record goes back to INF, the lower bound
stays, then bnd_elas.mod L21-26 set the step bounds again. So a pending
period fixed at zero by L276 gets its bounds back when it becomes a period of
a step, and the level a fix of L211 set stays the lower bound until L211
fixes the record again in the next step (BACKWARD only grows), as in GAMS.
L23 of bnd_elas.mod sets the UP of RTCS_VARC x RCJ for LO and UP only; L20
alone frees the records outside that: those with BD FX in RCJ (ppmain.mod
L755-756 make them from COM_ELAST and COM_STEP 'FX'), which L211 and L276
fix, and those L211 fixes outside RTCS_VARC. Neither kind is a column (the
rows take RCJ with BDNEQ).
VAR_ELAST joins `STP_POINT_VARS` (`src/model/solve_stp.jl`), so
`stp_load_point!` loads GAMS's levels of it between the steps of the gate.

bnd_elas.mod's data statements (L13-19, L29-40) already ran again after each
step (`bnd_data!` with `cum = false` calls `bnd_elas_data!`). Without
MI_DMAS they do what the first run did: L14-19, L30 and the COM_ELAST of L38
run over MI_DMAS; L29, L31-34 and L39-40 over MI_DOPE, which L13 clears and
only L19 fills; with RD_AGG, L37-38 set FIL to every period and take the
aggregate's RCS_COMPRD out, the same in every run (RD_AGG without MI_DMAS is
not reached from data anyway: pp_micro.mod L37 makes it MI_DMAS's
projection). With MI_DMAS, L14-19 take RD_SHAR from a COM_AGG the first run
set to zero, and `eql_comces!` (`src/model/eqobjels.jl`) writes EQL_COMCES
for every period, where eqobjels.mod L49 has `RTC(%R_T%,COM)`. So
`stp_unported` refuses a stepped run with MI_DMAS not empty under %TIMESED%
YES ("solve.stp L319 (bnd_elas.mod L14-19, L30, L37-38)", the statements
that need MI_DMAS), and no longer refuses elastic demand without it. The damage refusal (L212) is unchanged: 77c.

Crafted case demo12_steped: demo12_ed.run with `$SET TIMESTEP 20` after
OBJ MOD; include folders demo12_steped and demo12_ed; work file demo12_ed's
com_bprice.gdx. Three steps: 2005-2020, 2020-2030, 2050. It compiles with
GAMS 54.6.1 and TIMES v4.9.8 (`action=c`, 22 Dec 2026).

Check: `test/unit/test_stepped.jl`, demo12_ed with TIMESTEP 20 from its ppm
dump on TIMES.jl's own state, solved step by step with HiGHS. Before each
step: the pending periods' VAR_ELAST at (0, 0), the solved periods' at their
stored levels (some nonzero); after it: every upper bound bnd_elas.mod's
again, the lower bounds of L211 kept; the columns of each step's model carry
the table's bounds; `solve_stepped!` ends three steps optimal. demo12_ed's
RCJ has LO and UP only, where L23 sets every UP again and L20 would show
nothing, so the test adds an FX record to RCJ for each LO one: L211 and L276
fix them, and after each step their UP is INF (only L20 does that); they are
no column, and each step's objective equals that of `solve_stepped!` on the
run without them. Taking out L20 alone, L20-21, L211 or L276 each makes the
test fail (the second reader found that the first version of the test did
not prove L20). demo12_edagg with TIMESTEP 20 is refused; RD_AGG alone is
accepted. The bnd_elas.mod citations of `src/model/eqobjels.jl` are
corrected to v4.9.8 (L13-19, L21-26, L29-40). The unit suite; the 67 order fingerprints identical. The GAMS
reference of demo12_steped and the per-step gate (layers 1 and 2 at 1e-9,
layer 3 at 1e-6) are the managing session's.

The gate on demo12_steped's reference found one more thing: FORWARD was not in
`STEPPED_LOOP_SYMBOLS` (`scripts/stepped_loop.jl`), the symbols that the
pre-solve checkpoint of a stepped run leaves out. Under %TIMESED% YES,
readbprice.mod L32 and pp_qack.mod L97-98 fill FORWARD before the loop, and
solve.stp L54-55 and L112 leave it empty after the last step. In the stepped
cases without elastic demand it was empty at both points. It is now on the
list; it is still compared after each step.
