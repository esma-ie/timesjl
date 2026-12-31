kind: as-built
target: docs/m13-plan.md
before: ### Time
---
### Change 74a as built (31 Dec 2026)

Change 74 is built in parts, by GAMS file or equation family. 74a is the
variables: mod_vars.mod L15-87 of v4.9.8 as maindrv.mod L77 includes it in
a stochastic run, after L66 (`$IF %STAGES%==YES $%SW_TAGS%`).

- SW_TAGS (stages.stc L12) has `SET VAR 'VAS'` and `SET SWD ',WW'`; WW is
  the alias of ALLSOW (initmty.stc L22). So every `%VAR%_X(... %SWD%)` line
  (L19-23, L28-31, L36-38, L43-44, L49-56, L65-66, L82-87) declares
  VAS_X(..., WW), the SOW last, and no VAR_X. `VAS_UPDEV(ALLSOW)` (L67),
  `OBJz` (L76) and `VAS_EXPOBJ` (L77) carry no tag.
- `mod_vars_stc()` (`src/ext/stc/mod_vars.jl`) is that list, built from
  `MOD_VARS`. `mod_vars_stc!(tm)` puts each VAS_ family in the place of its
  VAR_ family in the model's variable store, when the SOW tags are the
  stochastic ones (`tm.tags.stochastic`). A literal VAR_X of these
  families is then not declared, as in GAMS while the model is generated
  and solved: a builder that names one stops with a KeyError. (In GAMS's
  report the VAR_ families are declared again: rptmain.stc L13, clearsol.stc
  L9-12. The reports of a stochastic run are not translated.)
- Round 2 (31 Dec 2026, after the second reading): the tags follow %STAGES%
  as maindrv.mod L33-35 leave it, not as the run file wrote it
  (`stages_switch` in `src/model/sow_tags.jl`, the lines of `stages_stc`).
  L33 writes YES for STAGES YES in any case, L34 `Yes` for SENSIS YES, L35
  YES for SPINES YES, in that order, and L66 is case-exact. So `$SET STAGES
  yes` and SPINES YES with no STAGES line give the stochastic tags and the
  VAS_ families, and SENSIS YES gives the deterministic ones, also beside
  STAGES YES. Before, the three cases were read the other way. No run that
  is accepted today changes: all of these are still refused.
- The call is one line in the `TimesModel` constructor
  (`src/model/equations.jl`; claim granted by the managing session,
  31 Dec 2026), right after the tags are made. A run without the
  stochastic tags is not touched: the unit suite and the 67 order
  fingerprints are the same with the line.
- Not in 74a: the variables the extensions declare with the same tags
  (prepret.dsc L46 `%VAR%_DRCAP(R,ALLYEAR,LL,P%SWD%,J)` and mod_vars.dsc
  L14-15 `%VAR%_DNCAP(R,ALLYEAR,P%SWD%,UNIT)`, where the SOW is not the
  last index; `%VAR%_SNCAP`; powerflo.vda L209-211).

Check (host w1, Ubuntu; v4.9.8 references made under Windows). The model
is generated from GAMS's pre-solve dump by every builder of `generate!` but
the objective and the bounds, and compared with GAMS's matrix family by
family at 1e-9, by name: the same rows, right-hand sides and coefficients,
and the same column names. demo12_stc, stc3 and stclam: 17 to 19 families
(ES_ACTFLO, ESL_ACTBND, ESL_CAPACT, ESE_CPT, ES_CUMFLO, ES_CUMNET,
ESE/ESG_COMBAL, ESE_COMPRD, ESE/ESG_INSHR, ESE/ESG_OUTSHR, ES_IRE, ES_PEAK,
ES_PTRANS, ESE_UCRT, ESE_UCRTS, ESE_ACTEFF). demo12_stcext adds the storage,
dispatching and unit commitment families (ES_STGTSS, ESG_STGOUT,
EQL_STGCCL, ESE/ESL_ACTUPS, ESL_ACTUPC, ES_ACTPL, ES_ACTRAMP, ES_ACTRMPC,
ES_CAPLOAD, ESE_UCRS): 28 or 29. One exception, kept in the test as a known
gap: the right-hand side of 9 ESG_COMBAL rows (14 on stc3), where the
uncertain demand S_COM_PROJ enters (eqcombal.mod L109). Not compared: the
objective families, the bounds of the columns, and the order of rows and
columns. The other four cases wait for other parts: demo12_stcmx (the MX
macros), demo12_spines (change 75; since round 2 the builders make ES_ rows
and VAS_ columns there as GAMS does: 17 or 18 row families, all with GAMS's
names. A scratch comparison shows what still differs: 20 more ESE_CPT rows
than GAMS, VAS_CAP 38 columns against 18 and VAS_NCAP about twice GAMS's
number, coefficients in ESL_CAPACT, ES_PEAK, ESE_CPT and ESE_UCRT, and 9
ESG_COMBAL right-hand sides. The cause was not looked into), demo12_tradeoff and demo12_sensis
(change 76: solve.stc L35-52 solves in a loop there, and GAMS's matrix of
demo12_tradeoff has the rows of one SOW, 8,700 in reduce_off; which solve
of the loop the export holds was not looked into).
