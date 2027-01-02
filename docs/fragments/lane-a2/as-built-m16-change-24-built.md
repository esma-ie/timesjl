kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 24, part 2, as built (2 Jan 2027)

The report steps give NA where GAMS 54 gives NA.

- **Where.** In the report code alone (`src/report/rpt_state.jl`, "NA"); `src/model/gams_data.jl`, which the generator
  shares, is not changed. NA is a Float64: a NaN with a mark of its own (`RPT_NA`, `rpt_isna`). `+`, `-`, `*` and
  `/` of `GNum` already keep it. Powers do not follow GAMS, which gives NA: for example `gpow(NA,2)` is a plain NaN, `gpow(NA,0)` and
  `gpower(NA,0)` are 1, `gpow(0,NA)` is 0. No report line translated so far has an NA in a power. A NaN that
  Julia makes itself has no mark: it is never written as NA, and layer 4 reports it.
- **What is read.** NA in every marginal, and in the parameters the reports make from marginals (`RPT_NA_PARAMS`, 26
  names, also with the prefix S; the next point). NA in any other parameter, in a level or in a bound is refused, as before.
- **Which parameters.** Every line of the v4.9.8 source that reads a marginal, or a parameter filled from one, was gone through.
  - In the list, and written by this branch: PAR_FLOM, PAR_IREM, PAR_XPRI, PAR_IPRIC, PRC_YMAX, REG_IREC, CST_IREC, PAR_ACTM, PAR_CAPM,
    PAR_NCAPM, PAR_COMPRDM, PAR_COMNETM, PAR_COMBALEM, PAR_PEAKM, VAL_FLO, PAR_CUMFLOM, PAR_UCMRK, PAR_UCSM, PAR_RTUS, PAR_URTS.
  - In the list ahead of their change: REG_ACOST (item 'IRE', cost_ann.rpt L195) and CST_PVP (item 'IRE', L182, made from PRC_YMAX when CST_PVP
    has a record), change 11; PAR_UCRTP (rptmisc.rpt L157-158), VDA_EMCB (L223-228, from PAR_COMBALEM), PAR_RTCS (L238, from PAR_PEAKM) and
    PAR_NCAPR (L241-265, from PAR_COMBALEM, VDA_EMCB and PAR_RTCS), change 14.
  - Left out, F_INOUTS: L139 of rptmisc.rpt puts PAR_COMBALEM times a flow in it, L140 reads it and L141 clears it, all in one
    step (`rptmisc_valflo!`). Everywhere else it holds flows, where an NA should be refused.
  - Left out, refused parts of the report: PASTSUM, BC_INVACT, BC_INVTOT (rpt_objc.rpt L103-121, BENCOST); PAR_UCFXM, PAR_UCLOM,
    PAR_UCUPM, PAR_COMBALGM (rptmain.rpt L245-267; rptmisc.rpt L65 fills PAR_COMBALGM from a level); PAR_CUMCOMM, PAR_RET and the other
    parameters of solputta.ans; the MACRO files.
  - Left out, extension reports not translated yet, to be added with the step that needs them: CM_MAXC_M (rpt_par.cli L65-66); PAR_BPTM, PAR_CONDM,
    PAR_HEATM, ELE_BPTM, ELE_CONDM (rpt_ext.ier L29-50); ECB_NCAPR, PRC_YMIN, COEF_LMS (rpt_ext.ecb L27-51, from PAR_NCAPR). L35 of rpt_ext.ecb
    raises PAR_NCAPR to a power, so its translation has to deal with an NA base.
  - Left out, not the report code: PAR_UCR and PAR_CUMFLOM of a stepped run (solve.stp L288-301), SOL_BPRICE and DAM_COEF (wrtbprice.mod
    L17-24), PAR_IPRIC in bnd_ire.vda. SOL_ACFR (wrtbprice.mod L30) reads REG_ACOST, but not its item 'IRE' (ANCAT, L12), so it gets no NA.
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
  by rules not found. TIMES.jl gives 0 at L130 and L145; at L136 it gives NA where IRE_FLO has a record (and where it has none, by the
  rule above). ppmain.mod L741 and L980-986 fill both for every trade link, so no TIMES run gets there.
- **Proof.** Layer 4 at 1e-6 on `demo12_rcapblk`, both variants: every record equal, NA equal to NA, in every symbol made from
  a marginal: 9,548 NA records in as_run and 8,804 in reduce_off, and the same numbers with HiGHS (`final_highs/`).
  The symbols that still differ are those that differ in an ordinary run: later files write or clear them.
- **Random states.** The report lines as they stand in the source, in GAMS 54.6.1, on 3,000 small random states
  without TIMES data (600 for each of: sol_flo.red with sol_ire.rpt; cost_ann.rpt L126-160; rptmisc.rpt L11-64; L135-183; par_uc.rpt),
  with the marginals all NA, mixed, or without NA, and absent and EPS factors: 2,349 equal (190,379 records,
  94,985 of them NA); in 649 both sides stop; in 2 only TIMES.jl stops, at K5, and it
  does so with plain numbers in place of the NA too.
- **Crafted case** `demo12_rptmip`, for what `demo12_rcapblk` does not reach. TIMES.jl with HiGHS
  solves it to a zero gap (57 integer columns, all eleven families of user-constraint rows). Its GAMS reference (2 Jan 2027, CPLEX
  and HiGHS, both variants, solved with OPTCR 0) agrees at layer 4, 1e-6, in every symbol made from a marginal. NA records, each equal to NA:
  11,676 in as_run with either solver; in reduce_off 10,936 with CPLEX and 10,932 with HiGHS.
