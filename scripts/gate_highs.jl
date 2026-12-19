# The HiGHS settings of the gate's own solves of a stepped run's steps (scripts/m13_gate.jl, stepped_check;
# 19 Dec 2026). When a step comes back infeasible,
# HiGHS.jl asks HiGHS for a dual ray (`Highs_getDualRay`, HiGHS.jl's `_store_solution`, only
# when `HiGHS.ComputeInfeasibilityCertificate()` is true, its default), which HiGHS builds with a fresh
# dual simplex solve. The gate needs no certificate, only the status; so it turns that off, and gives
# each step's solve a time limit. A step that ends otherwise than optimal makes `solve_stepped!` throw
# (err_stat.mod L63-69), which the gate prints as a FAIL with the status.

import HiGHS

"""
The time limit of each HiGHS solve of a stepped run's steps in the gate, in seconds:
`TIMESJL_GATE_TIME_LIMIT`, default 86400 (24 hours: James, 19 Nov 2026, #173, "allow all HiGHS runs 24 hours runtime"; as HIGHS_TIME_LIMIT in m13_gate.jl).
"""
gate_time_limit() = parse(Float64, get(ENV, "TIMESJL_GATE_TIME_LIMIT", "86400"))

"""
    stepped_highs_attributes(threads; time_limit=gate_time_limit()) -> Tuple

The attributes `solve_stepped!` sets on each step's model: HiGHS's `threads` and `time_limit`, and no
infeasibility certificate (`HiGHS.ComputeInfeasibilityCertificate() => false`).
"""
stepped_highs_attributes(threads; time_limit=gate_time_limit()) =
    ("threads" => threads, "time_limit" => Float64(time_limit), HiGHS.ComputeInfeasibilityCertificate() => false)
