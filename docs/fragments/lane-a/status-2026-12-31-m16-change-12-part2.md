kind: status
---
- 31 Dec 2026: M1.6 change 12, part 2: rptmisc.rpt L109-153 and L159-162
  (`src/report/rptmisc.jl`, `rptmisc_part2!`): the unused commodity
  variables, the flows at the requested timeslices, P_OUT, VAL_FLO,
  PAR_COMPRDL and PAR_COMNETL finished, VAR_COMNET, the cumulative flows
  and costs, PAR_UCMRK. L155-158 (PAR_UCRTP, the marginal of EQN_UCRTP)
  are not translated: they wait for plan-q45. Layer 4 at 1e-6 and exact
  on 174 runs of demo12 and the crafted cases, both variants, after part
  1 and with the symbols of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt
  supplied: every symbol passes but RTTC on 164 runs (solsetv.v3 L203
  clears it after the reports: change 15), RXX on the 8 runs with damage
  costs (rpt_dam.mod L16 writes it again) and the two untranslated
  symbols on the 2 runs of `demo12_ucrt`. The step is not yet in
  `RPT_STEPS`. No run exercises L114, L130-132 or L159-162: the
  references of `demo12_rptmisc`, `demo12_rptannual` and `demo12_rptmrk`
  are to make.
