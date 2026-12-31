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
  uncertain data the equation files read) gives that factor, or `nothing`
  when %STAGES% is not YES in any case. `eq_combal!`
  (`src/model/eqcombal.jl`) and `eq_peak!` (`src/model/eqpeak.jl`) multiply
  COM_PROJ by it, and are untouched without it: the 67 order fingerprints
  are the same.
- The test is `$IFI`, so it holds in a SENSIS run too, where the tags are
  the deterministic ones and the row has no SOW. The PROD then controls SOW
  itself and runs over the members of the set SOW. That reading is from the
  text only (U34).
- `stages_stc(tm)` (`src/ext/stc/recurrin.jl`) now calls `stages_switch`
  (`src/model/sow_tags.jl`): one copy of maindrv.mod L33-35.

Check (host w1, Ubuntu; v4.9.8 references made under Windows): the check of
74a, by family at 1e-9, now with no exception. The 9 ESG_COMBAL right-hand
sides (14 on demo12_stc3) match GAMS's matrix on demo12_stc, stc3, stclam
and stcext, both variants. The factor of eqpeak.mod L81 is in the code and in a unit test.
The cases do not test it against GAMS: their ES_PEAK right-hand sides
matched already without it (U34).
