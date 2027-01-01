kind: request
target: docs/discrepancies.md
---
A number is needed for a new row of "Unconfirmed behaviour" (the lane invents none). Its text:

Damage costs in a currency the region does not discount in: which rows enter RXX (M1.6 change 16; the same statement in M1.3 change 56). rpt_dam.mod L16 and eqdamage.mod L30 are
`LOOP(RDCUR(R,CUR), RXX(RTC)$DAM_COST(RTC,CUR) = YES)`, with RTC bare. Read, not run: the loop's R does not restrict RTC, so a row whose DAM_COST is in a currency that only ANOTHER region discounts in enters RXX. `rpt_dam!` follows that reading; there only the members of RXX show it. `dam_prep!` (src/model/eqdamage.jl) has the other reading: it tests the row's own region, so DAM_TQTY, DAM_SIZE, DAM_ELAST, DAM_STEP, RHS_COMBAL and RCS_COMBAL of such a row could differ from GAMS's at layer 1. No suite model or crafted case has such data.

What settles it: a small GAMS program (in the lane's handoff note), then one of the two functions is corrected.
