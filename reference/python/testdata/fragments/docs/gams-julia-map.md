# GAMS-to-Julia map

<!-- A small copy of the real document, cut down for reference/python/test_fragments.py. Not kept current. -->

One row per GAMS file (TIMES v4.9.7, `d9a6a25`). Updated in every translation
PR. "Parity" names the reference run and layer each row was checked on.

Every row names its evidence on openly licensed models: the demo12 fixtures
in CI and the reference runs of the public suite models. Before 27 Oct 2026
rows were also checked on models without an open licence; that evidence is
not published (`docs/test-models.md`). "No open-model check yet" marks a
translated path whose evidence is still to be earned on an open model.

| GAMS file | Lines | Julia file | Milestone | Status | Parity checked on |
| --- | --- | --- | --- | --- | --- |
| `maindrv.mod` | L23, L30, L39 (macro context only) | — | M1.1 | used for macro expansion | — |
| `coefmain.mod` | L11 | `src/coef/coef_cpt.jl` (`coef_cpt!`) | M1.2 | done (STAGES refused) | SOW, SW_T on every reference run |
| `mod_vars.mod` | L12-87 | `src/model/mod_vars.jl` | M1.1 | done (L93-96 extension hooks out of scope) | variable metadata: no open-model check yet (`test/unit/test_mod_vars.jl`) |
| `rptmain.mod` | — | — | M1.6 | not started | — |

Rows for the remaining files are added as each is translated.

## Untranslated paths that stop generation

Data that would send generation down one of these paths raises
`UnportedError` naming the GAMS lines, rather than producing rows GAMS would
not. Each is translated when a test model first needs it.

| Path | Trigger in the data | Needed for |
| --- | --- | --- |
| `eqpeak.mod` L49, `%PEAKCHP%` (IER extraction-condensing CHP, `eqpk_ect.ier`) | switch PEAKCHP set (`prep_ext.ier` L21) | IER extension |
| `eqcombal.mod` L110, `VAR_DEM` | `RD_NLP` non-empty | — (non-linear) |
| `eqstgtss.mod` L56-73, L88-93, storage flexibility (EQ_STSLEV, VAR_UDP/VAR_STS terms) | an `RP_STL` entry other than 'N' (`%STSFLX%` = YES, `coef_ext.vda` L32) | — |
