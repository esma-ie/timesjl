kind: request
target: docs/m15-plan.md
---
M1.5 change 22 b as built, for the OBJANN section ("Refused with a
message" and the checks): eqobjcst.tm L57-61 is translated in
`src/model/eqobjann.jl` (`annvar_dmas!`, called by `eq_objann!` for each
EQ_ANNVAR row): under TIMESED YES, minus the sum over MI_DMAS(R,COM,C)
and BDNEQ with MI_ESUB(R,T,COM), of BDSIG times, over RTCS_VARC(R,T,C,S)
with COM_STEP(R,C,BD), COEF_PVT * COM_BPRICE times the sum over RCJ of
VAR_ELAST * MI_AGC, on the side of VAR_ANNCST (after the `=E=` of
eqobjvar.mod L109). `objann_unported` now refuses, of this combination,
only a run where an aggregate COM of MI_DMAS has no MI_ESUB(R,T,COM)
record in any period (pp_micro.mod L39; an EPS record is a record, as in
GAMS, where `$MI_ESUB` holds for EPS and the term is generated). By the
source GAMS generates such a run with an empty term (bnd_elas.mod L19
and L30 assign nothing without MI_ESUB): the refusal is a choice for
want of a GAMS reference, not something the source asks for. MI_AGC is
bnd_elas.mod L30-34. The refusal with DAM_COST data, in a
stepped run and with SENSIS stay. Checks: `test/unit/test_m15_objann.jl`
on demo12_edagg's pre-solve fixture with OBJANN YES (60 coefficients of
VAR_ELAST in EQ_ANNVAR, none in the first period, equal to the term
computed from MI_AGC's records); the reference of demo12_objannagg and
layers 1 to 3, both variants, are owed. D73 (candidate): the same cost is
also in EQ_OBJELS.
