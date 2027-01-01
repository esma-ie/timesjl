kind: as-built
target: docs/m13-plan.md
before: ### Left open by changes 74a and 74b (1 Jan 2027)
---
### Change 74c as built (1 Jan 2027)

The objective of a stochastic model, v4.9.8, in `src/ext/stc/eq_obj.jl`.

- `obj_sic_stc!` is eqobjinv.mod L296-299: OBJ_SIC, the cost multiplier less
  1, on the column of the node SOW. Unlike the deterministic term it takes
  OBJ_ICOST alone, without `$OBJ_ICUR`, and carries the factor
  (1-SALV_INV(R,T,P,Y)).
- `com_tax_stc!` is eqobjvar.mod L48: the tax S_COM_TAX of stage '1', by the
  year Y, weighted with OBJ_LINT whatever %TPULSE% is.
- `eq_obj_stc!` is eqobj.mod L76-98 and L103-125: ES_ROBJ, EQ_EXPOBJ,
  EQ_UPDEV, ES_SOBJ and EQ_OBJ, with the branches of SW_PHASE and SW_LAMBDA.
- `eq_obj!` keeps its refusals and then calls `objective_rows!`, which the
  tests call directly. No refusal is new, gone or reworded.
- The other tags of eqobj*.mod, eqobsalv.mod and cal_caps.mod are read since
  change 73. This is their first check against GAMS.
- Not translated: these lines in a SENSIS run (`$IFI` under the deterministic
  tags: change 76), the Q_ and Z_ macros of SPINES (change 75), the
  uncertain damage cost S_DAM_COST (eqdamage.mod L29, L95, L107, L118, L132),
  which reaches the objective through OBJDAM (change 74e), and the SOW index
  of the shape factor in eqobjvar.mod L83 (change 74e). There
  `eq_objvar!` reads RTP_FFCS with five indexes, so a trade process with
  IRE_FLOSUM and an uncertain S_FLO_FUNC stops with a MethodError.

Check (v4.9.8 references made under Windows): the family test of 74a and
74b, now with the objective. On demo12_stc, stc3, stclam and stcext, both
variants, the rows, right-hand sides, coefficients and column names are all
GAMS's, both ways, at 1e-9 (25 to 37 row families, 6,485 to 20,194 rows). The
objective rows of demo12_tradeoff match too, with SOW set to the one SOW of
GAMS's exported solve: phase 2, so EQ_EXPOBJ's branch for SW_PHASE above 0
and EQ_OBJ's for 2. Not compared: bounds (74d), and the order of rows and
columns.

Reached by no case, so checked only by unit tests against the text as read
(`test/unit/test_stc_eq_obj.jl`): SW_LAMBDA below zero; SW_PHASE 1 and below
zero; S_COM_TAX on PRD, in a currency other than MEuro05, at a timeslice
other than ANNUAL or in the first stage; S_NCAP_COST in the first stage or on
a process with an investment tax or subsidy. The references hold one tax
record (REG1, TRACO2, NET) and two processes with an uncertain cost, all from
the one `stc.dd`; demo12_stc3 has neither (U53).
