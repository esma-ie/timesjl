kind: request
target: docs/discrepancies.md
---
A new row for "GAMS semantics confirmed". Its G number is for the managing
session to give; G123 and G113 are its neighbours.

Behaviour: where GAMS evaluates the other factor of a product whose first
factor is absent, in an indexed assignment `x(i) = a(i)*f(i)`. Run with
rpt_dam.mod L25-39 itself (DAM_OBJ = DAM_COST * the cost curve), GAMS 54.6.1,
1 Jan 2027, `f` being an execution error (a negative base of `**`) where it is
evaluated. `f(i)` is evaluated where `a(i)` has a record, EPS too; where the
target `x(i)` has an old record; and for every member of the domain when a
parameter inside `f` has a special entry (EPS, INF, -INF, NA) anywhere, also
at labels the statement never reads. Otherwise it is not evaluated, no error
is recorded and the result is 0. A special entry in `a` at another label has
no effect, nor has an EPS that was assigned and then removed or overwritten.
G113 and K5 describe the same pattern for sol_flo.red: an EPS anywhere in the
divisor, and a variable record in memory. Compared with `rpt_dam!` on random
states: 2,700 states, both stop in the same 1,107 and finish in the other 1,593.
Not run: other shapes of `f`, and a product inside a SUM.

Where it matters: rpt_dam.mod L25-39 (`rpt_dam_cost!`,
`_dam_curve_everywhere`, src/report/rpt_dam.jl; M1.6 change 16).
