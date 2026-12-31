kind: unconfirmed
---
+ | U30 | Reports: EPS in a scalar that an IF and a set assignment read (M1.6 change 6) | Closed on 31 Dec 2026, the day it was written: confirmed by a GAMS run, see G117. rpt_obj.rpt L18 (%STAGES% YES) sets `MY_F=EPS$MY_F`; `IF(MY_F` holds for EPS, `IF(NOT MY_F` and `IF(MY_F>0` do not, a set assigned `MY_F+ACL` with ACL 0 gets the member, and ROUND rounds a tie away from zero. `rpt_obj!` (`src/report/rpt_obj.jl`) does the same. | Done (G117). |
