kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 74b as built (31 Dec 2026)

The uncertain demand in the commodity balance and the peak equation:
eqcombal.mod L109-110 and eqpeak.mod L81-82 of v4.9.8.

- Both files set, before the demand term,
  `$IFI %STAGES% == YES $SETLOCAL SWS 'PROD(SW_MAP(T,SOW,J,WW)$S_COM_PROJ(R,T,C,J,WW),S_COM_PROJ(R,T,C,J,WW))*'`
  and write `(%SWS% COM_PROJ(R,T,C)$(NOT RD_NLP(R,C)) + ...) * COM_FR%MX%(R,T,C,S)`.
  So only COM_PROJ is multiplied, by the product of the multipliers
  S_COM_PROJ over the stages J and SOWs WW that SW_MAP(T,SOW,J,WW)
  (stages.stc L171) gives the row's SOW in period T. A product over nothing
  is 1; a record with EPS makes it EPS.
- `com_proj_stc(tm)` (`src/ext/stc/eq_data.jl`, a new file for the
  uncertain data the equation files read) gives that factor for a model
  with the stochastic SOW tags, and `nothing` otherwise. `eq_combal!`
  (`src/model/eqcombal.jl`) and `eq_peak!` (`src/model/eqpeak.jl`) multiply
  COM_PROJ by it. A model without the stochastic tags is untouched: the 67
  order fingerprints are the same.
- Not translated: the same line in a SENSIS run. The test is `$IFI`, so
  GAMS has the factor there too, under the deterministic tags, where the
  row has no SOW and the PROD controls SOW itself. What SOW holds then is
  set by solve.stc before each solve (L49, L82, L99: change 76). A trial
  reading, the product over every member of SOW in GAMS's pre-solve dump,
  was wrong against GAMS's matrix of demo12_sensis: 6 EQG_COMBAL
  right-hand sides differ with it, 3 with no factor (U34 has the others
  tried). A SENSIS run is refused, by `init_ext!` (`init_ext_vda_unported`)
  and by `generate!` (`untranslated_families`); only the two builders called
  one by one give the deterministic term there, as before this change.

Check (v4.9.8 references made under Windows): the check of
74a, by family at 1e-9, now with no exception. The 9 ESG_COMBAL right-hand
sides (14 on demo12_stc3) match GAMS's matrix on demo12_stc, stc3, stclam
and stcext, both variants.

In CI (`test/unit/test_stc_eq_data.jl`): the factor itself, and its use in
both builders. The test builds the ES_COMBAL and ES_PEAK rows of DTCAR in
REG1 on demo12_stc, for every period and SOW, and checks each right-hand
side against COM_PROJ times the multiplier of `stc.dd`, and that the
RD_SHAR term beside COM_PROJ is not multiplied. DTCAR is made a peak
commodity by hand there. With the factor dropped in `eq_combal!` the 6
ES_COMBAL right-hand sides with a multiplier other than 1 fail, and with it
dropped in `eq_peak!` the 6 of ES_PEAK. The factor of eqpeak.mod L81 has not
been compared with GAMS: no case has an uncertain demand on a peak
commodity, and their ES_PEAK right-hand sides matched already without it
(U34).
