# The gate's HiGHS settings for the steps of a stepped run (scripts/gate_highs.jl, 19 Dec 2026): a time
# limit from TIMESJL_GATE_TIME_LIMIT, and no infeasibility certificate, so that an infeasible step ends
# with its status at once instead of a second, unlimited solve for the dual ray.

import HiGHS, JuMP
include(joinpath(@__DIR__, "..", "..", "scripts", "gate_highs.jl"))

withenv("TIMESJL_GATE_TIME_LIMIT" => nothing) do
    @test gate_time_limit() == 14400.0
end
withenv("TIMESJL_GATE_TIME_LIMIT" => "60") do
    @test gate_time_limit() == 60.0
    a = stepped_highs_attributes(6)
    @test a[1] == ("threads" => 6) && a[2] == ("time_limit" => 60.0)
    @test a[3] == (HiGHS.ComputeInfeasibilityCertificate() => false)
end

# set as solve_stepped! sets them (src/model/solve_stp.jl: JuMP.set_attribute for each pair)
function solved(build; time_limit=60.0)
    m = JuMP.Model(HiGHS.Optimizer)
    JuMP.set_silent(m)
    foreach(((a, v),) -> JuMP.set_attribute(m, a, v), stepped_highs_attributes(1; time_limit))
    build(m)
    JuMP.optimize!(m)
    return m
end
# an infeasible LP: its status, and no dual ray asked for
m = solved(function (m)
    JuMP.@variable(m, 0 <= x <= 1)
    JuMP.@constraint(m, x >= 2)
end)
@test JuMP.termination_status(m) == JuMP.INFEASIBLE
@test !JuMP.get_attribute(m, HiGHS.ComputeInfeasibilityCertificate())
@test JuMP.dual_status(m) == JuMP.NO_SOLUTION                 # no certificate computed
@test JuMP.get_attribute(m, "time_limit") == 60.0
# a time limit HiGHS cannot meet: the solve stops with TIME_LIMIT
m = solved(function (m)
    n = 300
    JuMP.@variable(m, x[1:n] >= 0)
    JuMP.@constraint(m, [i in 1:n], sum(((i * j) % 7 + 1) * x[j] for j in 1:n) >= i)
    JuMP.@objective(m, Min, sum(x))
end; time_limit=0.0)
@test JuMP.termination_status(m) == JuMP.TIME_LIMIT
