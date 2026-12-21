# The solver option file a GAMS reference solve used, for TIMES.jl's own solve of the same model with
# the same solver (scripts/m13_gate.jl --solver cplex, through scripts/gams_cplex.jl). Harness 0.3.11
# (James, 21 Dec 2026: "use reference override files in the harness"): the reference may use an
# override option file (suite `solver_opt_override_dir`) in place of the model's own
# (`solver_opt_dir`), so TIMES.jl's solve must take the file the reference took, not the model's.
#
# First choice, the reference's own record: manifest.json, `runs.solve_<solver>.solver_options` (the
# text GAMS read, recorded since harness 0.2.4; an empty record means the reference used no option
# file) and, from 0.3.11, `solver_options_source` (override or not, and where from). It is what the
# reference solve read, whatever the suite or the source folders say today, and it needs no source
# folder. Only when the manifest has no such record (an older reference, or no run with that solver)
# the suite is read, in make_reference.py's order (find_solver_opts):
# `<solver_opt_override_dir>/<variant>/<s>.opt`, `<solver_opt_override_dir>/<s>.opt`,
# `<solver_opt_dir>/<s>.opt`.
#
# Only JSON and the standard library: tested without GAMS (test/unit/test_ref_optfile.jl).
import JSON

"""
    suite_optfile(entry, variant, solver, resolve) -> NamedTuple or nothing

The option file of suite entry `entry` (a `[[model]]` table as written, with its `{root}` placeholders)
for `solver` in `variant`, in find_solver_opts's order; `resolve` turns a placeholder path into a
folder. Returns `(file, override, path)`, `path` as written in the suite, or `nothing`.
"""
function suite_optfile(entry, variant, solver, resolve)
    name = lowercase(string(solver)) * ".opt"
    places = Tuple{String,String,Bool}[]
    o = get(entry, "solver_opt_override_dir", nothing)
    if o !== nothing
        push!(places, (o, string(variant, "/", name), true))
        push!(places, (o, name, true))
    end
    d = get(entry, "solver_opt_dir", nothing)
    d === nothing || push!(places, (d, name, false))
    for (dir, rel, override) in places
        f = joinpath(resolve(dir), rel)
        isfile(f) && return (file=f, override=override, path=string(rstrip(dir, '/'), "/", rel))
    end
    return nothing
end

"""
    reference_optfile(refdir, entry, variant, solver; resolve=nothing) -> NamedTuple or nothing

The option file the GAMS reference in `refdir` (one model/variant folder) used for `solver`: from its
manifest's record when there is one (written to a temporary file, since GAMS.jl reads a file), else
from the suite (`suite_optfile`, which needs `resolve`; without it, `nothing`). Returns
`(file, override, path, from)`, `from` being `"manifest"` or `"suite"`; `nothing` when the reference
used no option file (or nothing is known).
"""
function reference_optfile(refdir, entry, variant, solver; resolve=nothing)
    name = lowercase(string(solver)) * ".opt"
    mf = joinpath(refdir, "manifest.json")
    run = isfile(mf) ? get(get(JSON.parsefile(mf), "runs", Dict()), "solve_" * lowercase(string(solver)), nothing) : nothing
    if run !== nothing && haskey(run, "solver_options")
        text = get(run["solver_options"], name, nothing)
        text === nothing && return nothing                    # the reference solve read no option file
        src = get(get(run, "solver_options_source", Dict()), name, Dict())
        f = joinpath(mktempdir(), name)
        write(f, text)
        return (file=f, override=get(src, "override", false), path=get(src, "path", name), from="manifest")
    end
    resolve === nothing && return nothing
    s = suite_optfile(entry, variant, solver, resolve)
    return s === nothing ? nothing : (; s..., from="suite")
end
