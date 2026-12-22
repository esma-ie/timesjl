# GAMS's raw status codes next to the gate's solve verdict (scripts/gams_status.jl, 18 Dec 2026): GAMS.jl
# maps solve status 4 to OTHER_LIMIT, so scripts/m13_gate.jl prints the codes GAMS gave, of the solve
# through GAMS.jl and of the reference's GAMS/CPLEX solve. Printed only: no verdict depends on them.

include(joinpath(@__DIR__, "..", "..", "scripts", "gams_status.jl"))

@test gams_code(1.0) == "1" && gams_code(4) == "4" && gams_code(nothing) == "?"
@test gams_status_note("x", nothing, nothing) == ""
@test gams_status_note("CPLEX in GAMS", 1.0, 4.0) == "CPLEX in GAMS: model status 1, solve status 4"
# the solve through GAMS.jl (solve_cplex_in_gams!'s NamedTuple) and the manifest's solveinfo
r = (status=:OTHER_LIMIT, modelstat=1.0, solvestat=4.0)
si = Dict{String,Any}("modelstat" => 1, "solvestat" => 1, "objval" => 2.5)
@test gams_status_notes(r, si) == "; CPLEX in GAMS: model status 1, solve status 4; reference GAMS/CPLEX: model status 1, solve status 1"
@test gams_status_notes(nothing, si) == "; reference GAMS/CPLEX: model status 1, solve status 1"   # a HiGHS solve
@test gams_status_notes(nothing, Dict{String,Any}()) == ""                                         # no reference codes
@test gams_status_notes((status=:OPTIMAL, modelstat=nothing, solvestat=nothing), Dict{String,Any}()) == ""

# a reference step that GAMS/CPLEX did not solve to optimality (stepped_check, 19 Dec 2026)
gsteps = [Dict{String,Any}("step" => 1, "solver_status" => 1, "model_status" => 1, "objective" => 1.0),
          Dict{String,Any}("step" => 2, "solver_status" => 4, "model_status" => 7, "objective" => 2.0),
          Dict{String,Any}("step" => 3, "rows" => 10)]                       # a step the listing gave no codes for
@test reference_step_fault(gsteps, 1) === nothing
@test reference_step_fault(gsteps, 2) == (7, 4)
@test reference_step_fault(gsteps, 3) === nothing && reference_step_fault(gsteps, 4) === nothing
@test reference_step_fault([Dict{String,Any}("solver_status" => 1, "model_status" => 2)], 1) == (2, 1)
@test reference_step_note(2, (7, 4)) == "CHECK (reference step 2 ended model status 7, solve status 4: the steps after it " *
                                        "are not compared (a reference fault, not a mismatch))"
