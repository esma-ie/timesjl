kind: request
target: docs/discrepancies.md
---
"GAMS semantics confirmed": a number for each of these (GAMS 54.6.1, 2 Jan 2027, small programs):

- NA in arithmetic, MAX, MIN, comparisons and `$`: table (b) of "Change 24, part 1" (docs/m16-plan.md).
- NA times an absent factor: NA for two parameters; 0 for a marginal and a parameter; 0 in a longer product, but NA
  when a factor after the absent one has an EPS or infinite entry anywhere (G136's rule).

"Unconfirmed behaviour": a number for cost_ann.rpt L130, L136, L145 with IRE_CCVT or RS_FR absent and an NA marginal. GAMS
gives 0 or NA; not reachable, since ppmain.mod L741 and L980-986 fill both.
