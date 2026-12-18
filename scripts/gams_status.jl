# GAMS's raw status codes of a solve, written next to a verdict (18 Dec 2026). A GAMS solve that ends
# with model status 1 and solve status 1 is optimal; GAMS.jl maps any other solve status to a JuMP
# termination status (GAMS.jl 0.5, src/MOI_wrapper.jl L219-271: solve status 4, "terminated by
# solver", becomes OTHER_LIMIT, whatever the model status). The raw codes say which case it was.
# They are only printed: what counts as a pass is unchanged. Plain Julia, no package: a test can
# include it. Used by scripts/m13_gate.jl.

"A status code as GAMS writes it (GAMS.jl and the manifest's solveinfo give them as numbers)."
gams_code(x) = x === nothing ? "?" : x isa Real && isinteger(x) ? string(Int(x)) : string(x)

"""
    gams_status_note(who, modelstat, solvestat) -> String

"`who`: model status m, solve status s", or "" when neither code is known.
"""
gams_status_note(who, modelstat, solvestat) =
    modelstat === nothing && solvestat === nothing ? "" :
    string(who, ": model status ", gams_code(modelstat), ", solve status ", gams_code(solvestat))

"""
    gams_status_notes(run, refinfo) -> String

The raw codes of a solve through GAMS (`run`: a NamedTuple with `modelstat`, `solvestat`, or
`nothing` for a solve not made through GAMS) and of the reference's GAMS/CPLEX solve (`refinfo`:
the manifest's `solveinfo`, with `modelstat`, `solvestat`), joined with "; ", each led by "; ".
"""
function gams_status_notes(run, refinfo)
    notes = String[]
    run === nothing || push!(notes, gams_status_note("CPLEX in GAMS", get(run, :modelstat, nothing), get(run, :solvestat, nothing)))
    push!(notes, gams_status_note("reference GAMS/CPLEX", get(refinfo, "modelstat", nothing), get(refinfo, "solvestat", nothing)))
    return join(("; " * n for n in notes if !isempty(n)))
end
