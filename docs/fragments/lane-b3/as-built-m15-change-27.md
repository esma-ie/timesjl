kind: as-built
target: docs/m15-plan.md
before: ## Flagged
---
## Change 27 as built (1 Jan 2027)

Four run options that act in GAMS's reports went on in TIMES.jl with no
message. They are refused now, where the run file includes maindrv.mod, so
before anything is preprocessed or solved (`reports_unported`,
`src/dd/controls.jl`; m16-q6, m16-g4; moved here from M1.6 change 18 by
audit-5).

| Option | GAMS reads it | Refused | Goes on, as in GAMS |
| --- | --- | --- | --- |
| DUMPSOL | rptmain.mod L15, `$IF %DUMPSOL%  == 'YES'` | `YES`, `"YES "` | `yes`, `NO`, not set; %STAGES% exactly YES (L14) |
| SOLANS | rptmain.mod L47, `$IFI %SOLANS% == YES` | `YES`, `yes`, `"YES "` | `NO`, not set |
| BENCOST | rpt_objc.rpt L21, L90, `$IFI '%BENCOST%'==YES` | `YES`, `yes` | `"YES "`, any other value, not set; %STAGES% exactly YES (L20 sets NO) |
| SOLVEDA YES without VDA | rptmain.mod L25, `$IFI %SOLVEDA% == 'YES'` | `YES`, `yes`, `"YES "`, when VDA is not YES (no such demo12 run that was tried gets to L25 in GAMS: below) | with VDA YES (L17 makes it 1); under SENSIS, MACRO or %STAGES% exactly YES (L18, L20, L22) |

- **The quotes of L15.** `$IF YES == 'YES'` is true: GAMS takes one pair of
  quotes off each side (G119), so DUMPSOL YES does reach dumpsol.mod. A
  compile-only program with the six lines and twelve values (GAMS 54.6.1,
  1 Jan 2027) gave the table above; the unit test holds it.
- **L14 governs L15.** `$IF NOT %STAGES%  ==  YES` has nothing after it, so it
  applies to the next line: run with STAGES YES, `Yes` and NO.
- **%STAGES%** is YES under STAGES or SPINES and `Yes` under SENSIS
  (maindrv.mod L33-35). A SENSIS run reads all three options.
- **A run whose reports GAMS skips is not refused:** INTEXT_ONLY YES
  (maindrv.mod L57), and the run's own SOLVE_NOW NO (L114) unless RPOINT is not
  NO (L105). The gate from DD files compiles the harness's copy, whose NO it
  cannot tell from the run's, and refuses.
- **SOLVEDA YES without VDA** was stopped before, by the refusal of a VDA that is
  not YES (change 8): initmty.vda L8 sets VDA YES unless the run hides or
  replaces it. The new message stands beside that one, so this row stops no run
  that went on before. As far as it was run, GAMS does not get to L25 in such a
  run either: each of 11 forms of demo12 with a VDA that is not YES stopped
  earlier, with error 140 (TIMES v4.9.8, GAMS 54.6.1, compile only).
- **Not refused:** SOLVEDA 1 set by the run file (not decided). A BENCOST that is
  not NO also makes pp_clean.mod L24-26 rename a file timesrng.inc before the
  solve; only the refused lines of rpt_objc.rpt use that file.
- `run_switches` refuses nothing, as before, so a check against a GAMS reference
  goes on.

Check: `test/unit/test_m15_report_options.jl`, which also reads every run file and
DD file of the crafted cases for a line that sets one of the options. Once, on
1 Jan 2027, the 129 run files of `reference/crafted.toml` were compiled up to
maindrv.mod, each as `run_model` and as the gate compile it: no refusal.
