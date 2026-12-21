kind: request
target: README.md
---
In "Phases", the milestone table: the header cell "Status (1 Dec 2026)" becomes
"Status (1 Jan 2027, release 27.0.0)", and the rows M1.3, M1.5, M1.6 and M1.7 become
the rows below (M1.0, M1.1, M1.2 and M1.4 are unchanged). Taken from
docs/translation-guide.md ("Status": 25 Nov and 14 Dec 2026), docs/m15-plan.md and
docs/m16-plan.md ("Gate"), and CLAUDE.md's Phase 1 scope of 15 Dec 2026. What
landed on `main` between 1 Dec and 21 Dec 2026 besides tooling: the M1.5 inventory
(second pass and fix round), and the holdfixed! fix (#221 d4, `0374ae9`: the rows
holdfixed! deletes leave the equation store too; the LP is unchanged). Bring the rows
up to date again if a daily PR merges before the tag.

| M1.3 | Preprocessing (`ppmain.mod`, `pp_*.mod`, VDA prep, REDUCE) | gate passed 25 Nov; the move to v4.9.8 translated 28 Nov (the larger open models still to be checked against their v4.9.8 references, in the release pass). Open before Phase 1 closes: the stochastic model (the DD reader and the scenario tags of every equation are in) and damage costs from a base run |
| M1.5 | Run options (OBJ variants, MID_YEAR, DSCAUTO, VAR_UC, FIXBOH, ...) | under way: stepped (myopic) runs, the OBJ variants, ANNCOST LEV and the solver option file are translated. The inventory of TIMES's 235 control variables classes every one (second pass, 14 Dec); its open items and the gate criteria (agreed 2 Dec) are in [docs/m15-plan.md](docs/m15-plan.md), "Gate" |
| M1.6 | Reporting and Veda `.vd` output | under way: the solution of every solve as Arrow files, and the reference harness for the reports (GAMS's solution before its report, and its `.vd` files). No report code yet; the 22 changes and the gate criteria are in [docs/m16-plan.md](docs/m16-plan.md) |
| M1.7 | Phase 1 release and baseline benchmarks | not started: waits for the M1.5 and M1.6 gates and for the items M1.3 left for before Phase 1 closes. A preview, 27.0.0, was released on 1 Jan 2027 ([release notes](docs/release-notes.md)) |
