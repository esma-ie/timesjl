kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 12, part 1, as built (31 Dec 2026)

rptmisc.rpt L11-108 (`src/report/rptmisc.jl`, `rptmisc_part1!`, step
`RPTMISC_STEP_1`, not yet in `RPT_STEPS`).

- **The split.** Row 12 is built in two parts, split at L108, the last
  line before the unused commodity variables (L109-111) and the flows at
  the requested timeslices (L113-127). Part 1 is L11-108; part 2 is
  L109-153 and L159-162 (L155-158 are not translated). L11 (R_DF) is above the row's first line and belongs to no
  other row: part 1 translates it, since L21 to L64 read it.
- **The arguments.** rptlite.rpt L156 includes rptmisc.rpt with `'%1'
  "%3"`. For the call of rptmain.mod L26 (a deterministic run with VDA
  YES) rptlite.rpt's own arguments are shifted away (the header of
  `src/report/rptlite.jl`), so the prefix `%1`, the SOW index `%2` and
  `%3` are empty. The form of rptmain.stc L95 (prefix S, a SOW index) is
  not translated. L65 (`$IF %1==S`) is not run (G114).
- **Where the step stands.** After the steps of rpt_obj.rpt, rpt_objc.rpt
  and cost_ann.rpt (rptlite.rpt L148-153; changes 6 to 11). Part 1 reads
  what they leave: RTP_CAPVL (L71-75), NCAP_YES (L18), COEF_OBJINV and
  VAR_NCAP.M (L44). (rpt_obj.rpt L67 also writes VAR_SCAP.L(R,T,'0',P);
  L36 and L73 do not read that record.) Without
  them PAR_NCAPM is wrong on every run and F_INOUT, F_IN and F_OUT on the
  runs with capacity-related flows (8 of 174).
- **What it writes.** R_DF, PAR_ACTL, PAR_ACTM, YKVAL, VAR_CAP (its
  marginal, L31), PAR_CAPL, PAR_PASTI, COEF_CAP, PAR_CUMRET, PAR_CAPM,
  PAR_CAPBD, PAR_NCAPL, PAR_NCAPM, PAR_COMPRDL, PAR_COMPRDM, PAR_COMNETL,
  PAR_COMNETM, AGG_OUT, PAR_COMBALEM, PAR_PEAKM, F_INOUT, F_INOUTS, F_IN,
  F_OUT, PAR_FLO, RPT_OPT, UNCD1, MY_TS; it clears RTP_CAPYR, AGR,
  RTP_CAPVL, RVTPC, F_INOUTS and RCS.
- **PAR_FLO and F_INOUTS are final after this part**: L84 adds the
  storage output flows to PAR_FLO, and L108 clears F_INOUTS.
- **Not final after this part** (part 2 finishes them): PAR_COMNETL
  (L145-146), PAR_COMPRDL (L128, L133, L144, L147), VAR_COMNET (L148),
  and F_IN and F_OUT where a timeslice option is set (L118-127).
- **The retirement lines** (L36): `$IF DEFINED VNRET` guards both
  statements of its line. They are run when VAR_SCAP has a level or
  PRC_RCAP a member (U40).
- **L18 with no timeslice below** (round 2, after the first reading): as
  GAMS does it (G121). `SMIN` over no member of RS_BELOW is +INF where
  NCAP_YES holds, and L19 then writes +INF to PAR_ACTL; where NCAP_YES
  does not hold nothing is assigned. No stop.
- **An EPS COEF_PVT** (round 2): R_DF is an EPS record (G122), and the
  marginals times R_DF are stored as EPS (L22-24, L38, L51, L53, L62-64);
  L21 stores none.
- **One stop.** The state of a run with %STAGES% YES (SW_UNPB declared,
  rptmain.stc L16) is refused: there rptmain.stc L95 includes rptmisc.rpt
  with the prefix S and a SOW index, and L123 reaches rptlite.rpt L156
  with the prefix S. The other calls of rptlite.rpt with the prefix S
  (rptmain.stc L24, L115; solve.stc L14) leave it at L134 and need no
  step. A run file that sets SOLVEDA to 1 itself is left to the wiring
  (change 18).
- **Divisions.** L17, L18 and L44 are evaluated in GAMS exactly where the
  code divides (G123). Where the divisor is zero, absent or EPS there,
  GAMS records an execution error, stores UNDF and goes on; the code
  stops with a `DomainError`. No run has such a divisor. The result is the
  quotient in GAMS too: L17 and L44 divide by parameters, L18 by a scalar
  assigned in its own loop (G123).
- **An infinite COEF_PVT** is not handled as GAMS does (no R_DF record in
  GAMS, an EPS one here). No translated form gives one; the docstring of
  `rptmisc_rdf!` has the reason.
- **Lines no reference exercises**: U40.
