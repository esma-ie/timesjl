kind: status
---
- M1.5 change 13 (1 Jan 2027, lane B2): the run option WAVER YES, refused
  before. PRC_RESID and COM_PROJ become averages over the years of each period,
  weighted by the discount factors (fillwave.gms, called at coef_ext.vda
  L15-16: `fillwave!`, `src/coef/fillwave.jl`), after prep_ext.vda L63 has
  ended the residual capacities. Both refusals are gone. Checked by unit tests
  worked out by hand, by running the GAMS statements themselves on 400 made-up
  states, and by layers 1 to 3 against GAMS on the crafted case demo12_waver, in
  both variants.
