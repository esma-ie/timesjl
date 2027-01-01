kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 13 as built (31 Dec 2026)

rptmisc.rpt L164-192 (`src/report/rptmisc_uc.jl`, `rptmisc_uc!`, step
`RPTMISC_UC_STEP`, not yet in `RPT_STEPS`; it runs right after
`RPTMISC_STEP_2`).

- **One function per block**: `rptmisc_ucsl!` (L168-174), `rptmisc_ucsm!`
  (L176-183), `rptmisc_ucmax!` (L187-190), `rptmisc_ucfilter!` (L192).
- **%VAR_UC% (L166)** is read from the state, not from the run file:
  UC_RHSMAP has five indices under YES and six otherwise (eqmain.mod
  L206-208, the same test after the last line that sets %VAR_UC%). The
  run file alone does not tell: a stepped run, a demo licence (K3) and
  data in UC_TIME or UC_UCN also set it, unless the run file's own `$SET`
  hides that global value (G7, G62). When it is not YES only the
  filter of L192 is run, on an empty PAR_UCSL; the marginals then come from
  par_uc.rpt (row 20). TIMES.jl's own UC_RHSMAP always has five indices,
  so a state from a TIMES.jl solve (row 18) must carry the switch (U49).
- **EQG_UCMAX (L186)** is DEFINED when it was in the solved model (G131),
  which is when ucbet.vda was included: the state then has UC_GMAX.
- **The model status (L168)** becomes the level of VAR_UC('SOLVE_STATUS')
  and an entry of PAR_UCSL. It is `st.modelstat`, from the reference's
  manifest. A state without it (NaN) stops with an `ArgumentError`: the
  change that makes a state from a TIMES.jl solve (row 18) must give
  GAMS's number.
- **The order of the marginals.** L176, L177 and L183 write the same
  entries of PAR_UCSM; the last line with a value or EPS stays. The
  constraints summed over regions are reported twice: undiscounted under
  each region of the sum, and as they are under 'NONE'.
- **The filter (L192)** reads the entries of a region and a period only,
  and removes EPS records. L90 has already removed an option above 0.1.
- **The arguments.** `prefix` and `index2` are `%1` and `%2`: neither, or
  S and '1' (a run file with SOLVEDA 1). The form of rptmain.stc L95 (a
  SOW index) is refused, as in change 12.
- **Final after this change**: VAR_UC, PAR_UCSL, PAR_UCSM, PAR_UCMAX.
  Nothing on the path of a deterministic run writes them later when
  %VAR_UC% is YES, with one exception: the ECB extension with market
  sharing data (RTC_MS defined). Its rpt_ext.ecb clears PAR_UCSL, PAR_UCSM
  and PAR_UCMAX (L59), solves again (L67) and includes rptlite.rpt a second
  time (L69), and with it these lines. That is not part of this change.
- **Proof.** Layer 4 at 1e-6 and exact: VAR_UC, PAR_UCSL, PAR_UCSM and
  PAR_UCMAX on the 303 loadable runs of demo12 and its crafted cases,
  after the translated steps before it, and on the 8 runs of OTCGEN,
  OTNYC, OTUS9r and TIMES-NZ (REDUCE off and as run). For these 8 only
  what the step reads of the earlier reports was made first: R_DF (L11)
  and the option test of L90. GAMS's own lines L163-192 on 240 random small states: equal exactly. The hand-made
  dump has a row for each statement.
- **The references made after the change** (31 Dec 2026 and 1 Jan 2027, REDUCE off
  and as run). `demo12_rptuc` passes, and proves L192: without the filter,
  or without its ABS, PAR_UCSL no longer matches. `demo12_ucnot`,
  `demo12_ucnoslk` and `demo12_ucyes` (crafted cases of M1.5 change 25, which merges after this change) have %VAR_UC% not
  YES: the jump of L166 is taken, and VAR_UC, PAR_UCSL and PAR_UCMAX stay as
  they were, as in GAMS; PAR_UCSM there is par_uc.rpt's (row 20).
- **What no reference proves**: L190. `demo12_rptuc` reaches it, but there
  VAR_UC and VAR_UCR of BET_REG have the same level, so L188 has already
  written what L190 writes, and PAR_UCMAX matches without L190 too. L190
  rests on the hand-made dump and the random GAMS states; U49.
