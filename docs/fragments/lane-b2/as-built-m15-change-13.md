kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 13 as built (1 Jan 2027)

The run option WAVER YES: fillwave.gms L8-21, called for PRC_RESID and COM_PROJ
(coef_ext.vda L12-17), with prep_ext.vda L63 and init_ext.vda L60 before it,
v4.9.8. `fillwave!`, `src/coef/fillwave.jl`; L63 is in `prc_resid_vda!`.

- **What it does.** Residual capacity and demand at a period are no longer the
  value of the milestone year. They become the average over the years of the
  period, on straight lines between the years of data, weighted by the discount
  factors OBJ_DISC/COEF_PVT. Where `%CTST%` is empty (OBJ STD without OBLONG)
  the weight is 1/D(T).
- **The first period is not averaged:** L11 gives its milestone year the weight
  1 and its other years none.
- **After the last value.** A demand whose last value is at the largest M(T)
  goes on with it to the end of the period (`%3` is 1). Residual capacity does
  not (`%3` is 0), and a series that ends earlier counts 0 in the years after.
- **The end of residual capacity (L63).** PRC_YMAX becomes the last year, one
  more when capacity is left then, and a run-down gets an EPS record at its end.
  fillwave.gms interpolates to that record only when the year is in DM_YEAR: in
  demo12_waver an end in 2051 is not, and the capacity stops after 2050.
- **Past investments (init_ext.vda L60).** INT_DEFAULT('PASTI') makes
  ppmain.mod L200-207 move one on a model year that is not the first year of its
  period to the year before. The three places now test the option the same way
  (`waver_yes`): until this change, `init_ext_vda!` did not see a value with a
  blank, such as `YES `, which GAMS takes as YES (G119).
- **OBJ ALT and LIN, worth knowing.** Where `%CTST%` is `**EPS` (OBJ LIN, or ALT
  without OBLONG), coef_alt.lin L47 makes COEF_PVT again from the pulse years,
  but L8 still divides the discount factors of PERIODYR by it. So the weights of
  a period do not add up to 1, and a series that is constant in the data
  changes (D80 in docs/discrepancies.md). In TIMES.jl, demo12 with OBJ ALT has weights that add up to 1.07 in
  2020 and 0.87 in 2050, and demo12 with WAVER YES is infeasible under OBJ ALT
  and LIN (under ALT the two rows in the way were traced: the existing nuclear
  capacity of 2020, 7 % larger, is above the limit of AU_NUC_MaxCAP in both
  regions). No GAMS solve of this case has been made.
- **A region without a currency in G_RCUR** keeps only its first period. With
  several currencies the last one gives the weights.
- **The order.** fillwave.gms runs at the start of coef_ext.vda, after
  coef_cpt.mod and before NCAP_PASTI and COEF_CPT are made from PRC_RESID
  (L21-27). Its set REG_PRC or REG_COM, DONE, FIL2 and MY_ARRAY are in the state
  at the coef checkpoint, so layer 1 compares them.
- **What stays until pre-solve.** eqobjinv.mod L118-119 and eqobjfix.mod L66-67
  assign FIL2 and MY_ARRAY over V (MODLYEAR) only, so the years fillwave.gms
  filled outside it are still there at the pre-solve checkpoint. `eqobjinv_prep!`
  and `eqobjfix_prep!` made both tables new; the first gate run found it, and
  they now assign over V too. The model itself was the same.

Proof: `test/unit/test_m15_waver.jl`, by hand from the statements; 56 changes of
single statements, one at a time, each make it fail. The statements of
fillwave.gms, coef_ext.vda L12-17 and prep_ext.vda L48-69, run by GAMS 54.6.1 on
400 made-up states, give the same 117,449 records at 1e-12 as TIMES.jl; that
program is not in the repository. Against the GAMS reference of the crafted case
demo12_waver (v4.9.8, made on Linux, 1 Jan 2027) layers 1 to 3 pass in both
variants, from the dump and from the DD files. It reaches the weights
OBJ_DISC/COEF_PVT only, under OBJ MOD; no GAMS reference has 1/D(T) (OBJ STD
without OBLONG) or the weights of OBJ ALT and LIN.
