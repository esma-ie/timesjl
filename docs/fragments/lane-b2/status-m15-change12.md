kind: status
---
- M1.5 change 12 (1 Jan 2027, lane B2): the run option VINTOPT 1, refused
  before. The seven calls of fillvint.gms with arguments (prep_ext.vda L42-43,
  preppm.mod L245-251) are `fillvint!` (`src/prep/fillvint.jl`): each attribute
  of a vintaged process becomes the average of its values at the period and at
  the model year LEAD(T) before it. Both refusals are gone. Checked by unit
  tests worked out by hand, and by layers 1 to 3 against GAMS on the crafted
  case demo12_vintopt1, in both variants.
