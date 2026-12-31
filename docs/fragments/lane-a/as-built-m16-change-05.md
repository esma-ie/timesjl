kind: as-built
target: docs/m16-plan.md
before: ## Gate
---
## Change 5 as built (31 Dec 2026)

rptlite.rpt L141-144, sol_flo.red and sol_ire.rpt (`src/report/sol_flo.jl`,
`src/report/sol_ire.jl`, and `rptlite_flows!` in `src/report/rptlite.jl`).

- **The call.** `rptlite_flows!` clears PAR_FLO and PAR_FLOM (L141), runs
  `sol_flo!` for `PAR_FLO '' .L` and for `PAR_FLO M .M` (L142-143), then
  `sol_ire!` (L144). It is a step of its own, `RPTLITE_FLOWS_STEP`, to be
  listed right after the step of change 4. It is not inside `rptlite!`:
  the callers of rptlite.rpt with a fourth argument NO jump to L135 and run
  from L141 without L12-132.
- **What it writes.** PAR_FLO, PAR_FLOM, PAR_IRE, PAR_IREM, F_INOUTS, and
  the variable VAR_ACT: sol_flo.red L25-28 give the processes without an
  activity variable (NO_ACT) an activity level and marginal (G97).
- **PAR_FLOM** gets the marginals of the activity flows only (L22); no
  marginal of a flow variable (G96).
- **Divisions by PRC_ACTFLO** (sol_flo.red L22, L25, L26: `x*(1/a)`): a
  known difference from GAMS (docs/known-differences.md, K5;
  James, 31 Dec 2026, plan-q45). The step stops with a `DomainError`
  naming the line and the entry whenever PRC_ACTFLO is absent or EPS for a
  member of the statement's domain, whether or not the variable has a
  record. GAMS has an execution error there, or skips the term, by which
  members are columns of the solved model and by an EPS entry anywhere in
  PRC_ACTFLO (G113), which a report state does not hold. Two earlier forms
  (a stop everywhere without the rule being stated; a skip where the dump
  has no variable record) failed their readings and are gone.
  sol_ire.rpt L15 (`x/a`) divides for every member under RPC_AIRE, as GAMS
  does: not part of the difference. Its stop has the general message of a
  division, which names neither the line nor the entry.
- **Two symbols are not final after this change.** rptmisc.rpt L84 adds
  the storage output flows to PAR_FLO, and rptmisc.rpt L76 adds to
  F_INOUTS before L108 clears it. Until those lines are translated, layer
  4 reports PAR_FLO as a mismatch on a run with storage output (12 of the
  174 runs; with L84 applied by the proof script it equals `final/`
  exactly on all 174) and F_INOUTS on a run with auxiliary trade flows
  (demo12_mrkx, 2 runs: 4 records against none; the proof script confirms
  those records through F_IN, rptmisc.rpt L79-82, exactly).
- **Not translated.** The calls with a SOW index (rptmain.stc L117-118)
  and the factor of `$IF DEFINED RTP_FFCS` (sol_flo.red L13-14, sol_ire.rpt
  L18): a state that declares RTP_FFCS is refused inside the step. The
  other deterministic callers (rptmain.rpt, rptmain.tm, rpt_ext.mlf,
  solprep.msa) pass the same arguments but are not wired or checked.
- **Checked** on 174 runs of TIMES_Demo demo12 and its crafted cases, both
  variants, at 1e-6 and exactly: PAR_FLOM, PAR_IRE, PAR_IREM and VAR_ACT
  pass on all; nothing joins the work list. The 174 are the lane's count of
  run folders of v4.9.8 references: 2 of the suite reference (demo12), 154 of
  the Windows-made crafted set (77 cases, demo12 among them) and 18 of the
  Linux-made one (9 cases). No division stops on any of them. The second
  reader's own count: no stop on the 149 run folders that load of 180 (demo12
  and the Linux-made crafted set), nor on the 156 of demo12 and the
  Windows-made crafted set, all of which load. The lines no run exercises are
  U29. The core tier has not been run.
