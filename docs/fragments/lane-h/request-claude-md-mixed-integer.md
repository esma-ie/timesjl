kind: request
target: CLAUDE.md
---
"Reference runs", mixed-integer references (plan-q38): replace "`make_reference.py` does not set or record it
yet: until it does, a mixed-integer reference is not a reference of record." with "`make_reference.py` sets it,
records the gap in force and the solver GAMS ran at each solve, and ends the reference with CHECK if either
is another than asked for or was not read (harness 0.3.12, 1 Jan 2027); a mixed-integer reference made with an earlier harness is not a reference of record."
