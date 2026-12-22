# The symbols the loop of solve.stp assigns in a stepped (myopic) run, which a stepped run's pre-solve
# dump holds as they stand after the last step. Shared by scripts/m13_gate.jl (through
# scripts/m13_probe.jl, which it includes) and scripts/m13_probe.jl, and tested in
# test/unit/test_stepped.jl. Plain Julia, no package: a test can include it.

"""
The sets and parameters the loop of solve.stp (v4.9.7) assigns and does not restore, in a stepped
run's pre-solve dump (the state after the last step, each step without a solve):
- L43-57, L111-114, L303-308, the partition into steps: YR_V1, YR_VL, MY_FYEAR, G_OVERLAP, F, Z, SUBT,
  BACKWARD, RT_PP, NO_RT, and RTC_NET, RTC_PRD (L53);
- L54-55, L112: FORWARD (empty after the last step; before the loop readbprice.mod L32 and pp_qack.mod L97-98
  fill it under %TIMESED% YES, found by demo12_steped, M1.3 change 77b);
- clearsol.stp L9 (L60): RVT;
- L78-94, UC_RN and R_UC; L97, RTP_CAPYR; L101-103, STP_UCT; L132-134, UNCD1; L155-161, UC_BND; L217, NO_RVP;
  L225, FIL; L295, PRESOL;
- L124, coef_alt.lin STP: L160 clears YK1 (eqflomrk.mod left it set);
- L127, eqobsalv.mod STP EXIT (L26-82 for the last step): OBJ_SUMS, SALV_INV, OBJSCC, OBJ_DCEOH;
- reached by demo12_step2: L69 and L190-191, CAP_BND; L70-75 and L176-181, UC_RHS, UC_RHSR, UC_RHST,
  UC_RHSTS, UC_RHSRT, UC_RHSRTS; L76 and L183-185, PRC_DYNUC; L96, RTP_VARP; L132-136, RXX and
  UC_T_SUM; L140-151, UC_T, UC_T_EACH, UC_T_SUCC; L195, UC_RTSUC; L196, REG_CUMCST; L186-189 and
  L227 (bnd_cum.mod in every step), COM_CUM, FLO_CUM, RC_CUMCOM.
Every one of them is compared after each step instead (`stepped_check`, steps/<k>/final).
"""
const STEPPED_LOOP_SYMBOLS = ("YR_V1", "YR_VL", "MY_FYEAR", "G_OVERLAP", "F", "Z", "SUBT", "BACKWARD", "FORWARD", "RT_PP",
                              "NO_RT",
                              "RTC_NET", "RTC_PRD", "RVT", "UC_RN", "R_UC", "RTP_CAPYR", "STP_UCT", "UNCD1", "UC_BND",
                              "NO_RVP", "FIL", "PRESOL", "YK1", "OBJ_SUMS", "SALV_INV", "OBJSCC", "OBJ_DCEOH",
                              "CAP_BND", "UC_RHS", "UC_RHSR", "UC_RHST", "UC_RHSTS", "UC_RHSRT", "UC_RHSRTS", "PRC_DYNUC",
                              "RTP_VARP", "RXX", "UC_T_SUM", "UC_T", "UC_T_EACH", "UC_T_SUCC", "UC_RTSUC", "REG_CUMCST",
                              "COM_CUM", "FLO_CUM", "RC_CUMCOM",
                              # under LINFLO (coef_alt.lin L137-157) and with decommissioning costs (the objective's
                              # preparation runs in every step)
                              "RTP_CAPVL", "STP_DIV", "OBJ_DIVI", "OBJ_DIVIV", "OBJ_DIVIII", "FIL2", "MY_F",
                              "COR_SALVD", "OBJ_CRFD", "OBJ_SUMS3", "SALV_DEC")

"""
    stepped_presolve_names(names, stepped, b) -> Vector{String}

The symbols `names` to compare at checkpoint `b`: at `presolve` in a stepped run (`stepped`), less
`STEPPED_LOOP_SYMBOLS` (the pre-solve dump is the state after the loop of solve.stp; scripts/m13_gate.jl
compares them after each step instead); otherwise `names` as given. Names are matched upper case.
"""
stepped_presolve_names(names, stepped::Bool, b) =
    stepped && b == "presolve" ? [n for n in names if !(uppercase(n) in STEPPED_LOOP_SYMBOLS)] : collect(names)
