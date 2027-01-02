kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 24, part 2, as built (2 Jan 2027)

The report steps give NA where GAMS 54 gives NA.

- **Where.** In the report code alone (`src/report/rpt_state.jl`, "NA"); `src/model/gams_data.jl`, which the generator
  shares, is not changed. NA is a Float64: a NaN with a mark of its own (`RPT_NA`, `rpt_isna`). The arithmetic of
  `GNum` already keeps it. A NaN that Julia makes itself has no mark: it is never written as NA, and layer 4 reports it.
- **What is read.** NA in every marginal, and in the parameters the reports make from marginals (`RPT_NA_PARAMS`, 22
  names, also with the prefix S). NA in any other parameter, in a level or in a bound is refused, as before.
- **Four places needed a line of their own.** cost_ann.rpt L139 (the maximum is NA if one price is), L148 and L160 (an
  NA price times a flow PAR_IRE does not have is NA) and L136 (an absent IRE_FLO times an NA marginal is 0, but NA when
  IRE_CCVT, RS_FR or IRE_TSCVT has an EPS or infinite entry anywhere), and rptmisc.rpt L31 (an NA in VAR_CAP.M gives way to
  EQE_CPT.M). `rpt_gmin` is there for change 14.
- **Stops lifted**: NA alone. **Stops kept**, each where GAMS has an execution error or the value UNDF:
  - UNDF in any value a report reads (`_column_param`);
  - a division by zero or EPS: PRC_ACTFLO (sol_flo.red L22, where GAMS may skip the term instead: K5; sol_ire.rpt L15),
    IRE_FLO and COEF_PVT (cost_ann.rpt L145, L151), COEF_OBJINV of EPS (rptmisc.rpt L44), COEF_PVT (rptmisc.rpt L162,
    par_uc.rpt L23, L28), and the divisions of the steps that read no marginal;
  - an infinite price times a flow that is absent or EPS (cost_ann.rpt L148, L160).
- **Not pinned down**: L130, L136 and L145 with IRE_CCVT or RS_FR absent and an NA marginal. GAMS then gives 0 or NA
  by rules not found; TIMES.jl gives 0. ppmain.mod L741 and L980-986 fill both for every trade link, so no TIMES run gets there.
- **Proof.** Layer 4 at 1e-6 on `demo12_rcapblk`, both variants: every record equal, NA equal to NA, in every symbol made from
  a marginal: 9,548 NA records in as_run and 8,804 in reduce_off, and the same numbers with HiGHS (`final_highs/`).
  The symbols that still differ are those that differ in an ordinary run: later files write or clear them.
- **Random states.** The report lines as they stand in the source, in GAMS 54.6.1, on 3,000 small random states
  without TIMES data (600 for each of: sol_flo.red with sol_ire.rpt; cost_ann.rpt L126-160; rptmisc.rpt L11-64; L135-183; par_uc.rpt),
  with the marginals all NA, mixed, or without NA, and absent and EPS factors: 2,349 equal (190,379 records,
  94,985 of them NA); in 649 both sides stop; in 2 only TIMES.jl stops, at K5, and it
  does so with plain numbers in place of the NA too.
- **Crafted case** `demo12_rptmip`, for what `demo12_rcapblk` does not reach. TIMES.jl with HiGHS
  solves it to a zero gap (57 integer columns, all eleven families of user-constraint rows). Its GAMS reference is
  still to be made.
