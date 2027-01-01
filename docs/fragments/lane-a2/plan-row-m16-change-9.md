kind: plan-row
target: docs/m16-plan.md
---
- | 9 | Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L15-123 | layer 4; demo12_lev and demo12_levstd for ANNCOST LEV |
+ | 9 | Translated, 31 Dec 2026, not yet a step of the reports ("Change 9 as built", below). Annual costs: investment, taxes and subsidies, decommissioning, fixed costs. The ETL lines (L65-73) refused | cost_ann.rpt L15-123 | layer 4: CST_INVC, CST_INVX, CST_DECC, CST_FIXC, CST_FIXX and NCAP_YES against `final/`; demo12_lev and demo12_levstd for ANNCOST LEV. RPT_OPT('OBJ','2') without ANNCOST LEV and NCAP_DLAGC: the crafted cases demo12_anncnt and demo12_anncst (both variants, equal to `final/`); STAGES: hand-made states only |
