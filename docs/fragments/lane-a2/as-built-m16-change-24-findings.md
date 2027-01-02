kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 24, part 1: the reports of a mixed-integer run, findings (2 Jan 2027)

Written before the code; the rows on a product with an absent factor were completed with part 2. GAMS 54.6.1;
small programs without TIMES data, and the reference of `demo12_rcapblk` (as_run and reduce_off, CPLEX and HiGHS).

### (a) Why the marginals are NA

- **It is GAMS 54's default, not a setting of TIMES.** GAMS 54 added the model attribute and option
  `requestMarginals`, default -1: marginals are returned only where they cost little, and the solve of the LP with
  the discrete variables fixed, which gave them before, is no longer made for a MIP. CPLEX's option `solvefinal`
  now has the default 0 (release notes of GAMS 54). Where a solver returns no dual solution, GAMS
  sets the marginals of all variables and equations to NA (GAMS user's guide, the chapter on the solve statement).
- **TIMES asks for nothing.** solve.mod L14-18 sets OPTFILE, PRIOROPT, MODELSTAT and TOLPROJ, L24-33 choose the method,
  L37 solves. No file of TIMES v4.9.8 names `requestMarginals` or `solvefinal`, nor does an option file in the
  sources of the open suite models.
- **CPLEX and HiGHS differ only when asked.** `reference/README.md`, "Probes of GAMS and its solvers": with
  `requestMarginals=1`, or `solvefinal 1` in `cplex.opt`, CPLEX returns the marginals of the fixed LP; HiGHS returns NA all
  the same.
- **What a user's run gives.** With GAMS 54 and CPLEX or HiGHS: NA in every marginal and in every report made from one. With
  an earlier GAMS and CPLEX's old default: numbers, those of the LP with the investments fixed.
- **Recommendation; the harness is not changed.** Keep the references as they are: NA is what a user
  of GAMS 54 gets, and both solvers agree on it. If numbers are wanted, make one extra CPLEX reference
  with `requestMarginals=1`, and not in place of this one: the marginals of a fixed LP are often not unique, so a
  comparison at 1e-6 would need the cross-evaluation layer 3 uses.

### (b) GAMS's arithmetic with NA

| Expression | Result |
| --- | --- |
| NA with `+`, `-`, `*`, `/`, `**`; a number, EPS, zero or INF on the other side | NA (0*NA, EPS*NA and NA**0 too, both operands scalars), but for the next row and NA/0, NA/EPS below |
| a negative base (also -INF) `**` NA | execution error, UNDF |
| NA with UNDF | UNDF |
| NA/0, NA/EPS | execution error, UNDF |
| -NA; ABS, ROUND, SIGN, SQR, EXP, LOG, FLOOR, POWER of NA | NA |
| MAX, MIN, SMAX with an NA among the arguments | NA |
| `NA = NA`; `NA = x`; `NA <> x` | 1; 0; 1 |
| `<`, `<=`, `>`, `>=`, `and`, `or`, `not` with NA | NA, which a `$` takes as true |
| `$NA` | true; so are `$(NOT NA)`, `$(NA>0)`, `$(ABS(NA)<z)` |
| `x $= NA`, `x = NA` | a record NA, also where there was none |
| in a GDX, in `gdx2veda` | the special value NA; 9999999999 (rule V4 of the Veda writer) |

In an indexed statement GAMS skips records, so the form decides what an absent factor does:

| Form | Where the first is NA and the other has no record |
| --- | --- |
| `p(i)*q(i)`, two parameters, either order, `=` or `$=`, in a SUM too | NA (the effect of G136) |
| `v.M(i)*q(i)`, a marginal and a parameter, either order | 0, no record; with q EPS: NA |
| `v.M(i)*q(i)*f(i)*...`, q absent | 0; but NA when a factor after q has an EPS or infinite entry anywhere, also at labels the statement never reads (G136's rule; found with the random states of part 2) |
| `SUM(j$q(j), q(j)*v.M(j))` | 0 |
| `ROUND(v.M(i)*q(i),7)$Z` | NA: ROUND is evaluated for the record of the `$` on its left; 0 when Z is 0 |
| `x(i)$(v.M(i)*q(i)) = v.M(i)/q(i)` | nothing is assigned; with q EPS the condition holds: division by zero, UNDF |
| `v.M(i)*(1/q(i))`, `v.M(i)/q(i)` | division by zero, UNDF; also with q EPS |
| `w.M(i)$(NOT w.M(i)) $= e.M(i)`, w.M NA | w.M takes e.M, where that is a value, EPS or NA; else it stays NA |

Beside the question: with plain numbers INF-INF is 0 in GAMS, INF/INF is 1, and 0*INF is an execution error.

### (c) The report steps

On this branch. "Reached": by `demo12_rcapblk`. Without this change every step that reads a marginal stops in
one place, `_column_param` (src/report/rpt_state.jl), at the first NA of the column it reads.

| Step | Reads | Today | In GAMS | Reached |
| --- | --- | --- | --- | --- |
| rptlite.rpt L15-139 | no marginal | goes on | | |
| sol_flo.red L22, L27-28 (PAR_FLOM, VAR_ACT.M) | VAR_ACT.M, VAR_FLO.M, VAR_IRE.M | stops | NA | yes; PAR_FLOM in as_run only |
| sol_ire.rpt L15 (PAR_IREM) | VAR_IRE.M, VAR_ACT.M | stops | NA | yes |
| rpt_obj.rpt, eqobjvar.rpt, cost_ann.rpt L13-121 | no marginal | goes on | | |
| rpt_objc.rpt L9 | VAR_NCAP.M: removes those of RTP_OFF | stops | the others stay NA | read, but there is none to remove |
| cost_ann.rpt L127-146 (PAR_IPRIC, PAR_XPRI) | EQ_IRE.M | stops | NA; L136, an absent IRE_FLO: the third row of the table above; L139: the maximum is NA if one price is | yes, not L143 |
| cost_ann.rpt L148, L159 (PRC_YMAX, CST_IREC) | PAR_IPRIC | stops | parameter times parameter: NA also where PAR_IRE has no record | yes |
| cost_ann.rpt L150-152 | PRC_YMAX, PAR_IPRIC | stops | NA | yes, not L152 |
| rptmisc.rpt L21 (PAR_ACTM) | VAR_ACT.M | stops | NA, also where R_DF is absent; nothing with RPT_OPT(ACT,2) < 0 | yes, not the second |
| rptmisc.rpt L22-24 | EQ*_ACTBND.M | stops | NA; 0 where R_DF is absent | yes |
| rptmisc.rpt L31 | VAR_CAP.M, EQE_CPT.M | stops | `NOT NA` holds: EQE_CPT.M replaces an NA | yes, but both are NA |
| rptmisc.rpt L38, L44 | VAR_CAP.M, VAR_NCAP.M | stops | NA; L44 nothing where COEF_OBJINV is absent | yes |
| rptmisc.rpt L51, L53, L62-64 | VAR_COMPRD.M, VAR_COMNET.M, EQ*_COMBAL.M, EQ_PEAK.M | stops | NA | yes |
| rptmisc.rpt L138-140 (VAL_FLO) | PAR_COMBALEM | stops | NA | no: RPT_OPT(FLO,3) is not set |
| rptmisc.rpt L152 (PAR_CUMFLOM) | VAR_CUMFLO.M | stops | NA | yes |
| rptmisc.rpt L155-158 | EQE_UCRTP.M | not on this branch (change 14) | NA | |
| rptmisc.rpt L159-162 (PAR_UCMRK) | EQ*_FLOMRK.M | stops | NA; nothing for a row of RX_MARK | no |
| rptmisc.rpt L176-183 (PAR_UCSM) | VAR_UC*.M | stops | NA | yes |
| par_uc.rpt | EQ*_UC*.M | stops | NA | no: VAR_UC is YES |
| rpt_dam.mod L13, L45 | VAR_OBJ.M; REG_ACOST | stops | L13 removes the marginal; L45 copies an NA | no |
| times2veda.vdd | every report parameter | goes on | 9999999999 | yes |

UNDF stops in the same place, for every column; GAMS has it only after an execution error. An infinite
marginal or price is read, and stops only where GAMS divides by zero or multiplies it by zero.

**The branches not merged yet**

- Change 14 (`rptmisc_lev.jl`, and L155-158 in `rptmisc.jl`): reads PAR_COMBALEM and PAR_PEAKM inside
  `MIN(0,...)` and compares results with zero. The minimum must give NA where an argument is NA, and the condition on
  it is then true. It also reads EQN_UCRTP.M and writes PAR_UCRTP.
- Change 15 (`rpt_finish.jl`): reads REG_ACOST and AGG_OUT; only REG_ACOST can hold NA (its 'IRE' item, change 11).
- Change 22 (`bnd_ire.jl`): already takes NA in an earlier run's PAR_IPRIC and puts it into the model's data, outside the
  report code. Its refusal to write a base run without duals is about TIMES.jl's own solve and is not
  touched by this change.
