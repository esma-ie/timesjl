kind: status
---
- 31 Dec 2026: M1.6 change 12, part 1: rptmisc.rpt L11-108
  (`src/report/rptmisc.jl`): R_DF, activity and capacity levels and
  marginals, commodity levels and marginals, the process flows (PAR_FLO
  finished at L84, F_IN, F_OUT, F_INOUTS cleared at L108), the filter of
  small values. Layer 4 at 1e-6 and exact on 174 runs of demo12 and the
  crafted cases, both variants, with the symbols of rpt_obj.rpt,
  rpt_objc.rpt and cost_ann.rpt supplied (changes 6 to 11 are not built):
  every symbol passes but those part 2 (L109-163) finishes, PAR_COMNETL
  on 170 runs and F_IN and F_OUT on the 4 runs with a timeslice option.
  PAR_FLO and F_INOUTS pass on all 174. The step is not yet in
  `RPT_STEPS`. Four crafted cases written, references to make:
  `demo12_rptmisc`, `demo12_rptret`, `demo12_rptannual`, `demo12_rptmrk`.
  U40 lists the lines no run exercises.
