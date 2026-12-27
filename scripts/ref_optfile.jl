# The solver option file a GAMS reference solve used, for TIMES.jl's own solve of the same model with
# the same solver (scripts/m13_gate.jl --solver cplex, through scripts/gams_cplex.jl). Harness 0.3.11
# (James, 21 Dec 2026: "use reference override files in the harness"): the reference may use an
# override option file (suite `solver_opt_override_dir`) in place of the model's own
# (`solver_opt_dir`), so TIMES.jl's solve must take the file the reference took, not the model's.
#
# First choice, the reference's own record: manifest.json, `runs.solve_<solver>.solver_options` (the
# text GAMS read, recorded since the start of the public history, 30 Oct 2026; an empty record means the reference used no option
# file) and, from 0.3.11, `solver_options_source` (override or not, and where from). It is what the
# reference solve read, whatever the suite or the source folders say today, and it needs no source
# folder. Only when the manifest has no such record (an older reference, or no run with that solver)
# the suite is read, in make_reference.py's order (find_solver_opts):
# `<solver_opt_override_dir>/<variant>/<s>.opt`, `<solver_opt_override_dir>/<s>.opt`,
# `<solver_opt_dir>/<s>.opt`.
#
# Before both, a TIMES.jl-side file (ref-q1, James, 27 Dec 2026): `reference/tjl-solver-opts/<model>/
# <variant>/<s>.opt` in this repository, for a run where the reference's option file does not bring
# TIMES.jl's form of the same LP to a clean optimum (status 1/1). When one exists it is used, with its
# source `tjl_override`, its reason (the file's `* Reason:` line) and the reference's own file it
# replaces; the reference's manifest is never changed, and the GAMS reference runs never read that
# folder. Without one, everything is as before. reference/tjl-solver-opts/README.md has the rule and
# the evidence for each file.
#
# Only JSON and the standard library: tested without GAMS (test/unit/test_ref_optfile.jl).
import JSON

"""
    suite_optfile(entry, variant, solver, resolve) -> NamedTuple or nothing

The option file of suite entry `entry` (a `[[model]]` table as written, with its `{root}` placeholders)
for `solver` in `variant`, in find_solver_opts's order; `resolve` turns a placeholder path into a
folder. Returns `(file, override, path)`, `path` as written in the suite, or `nothing`.

A folder whose root `resolve` cannot resolve (it throws, e.g. scripts/m14_models.jl's `resolve_root`
on a local root it does not know) is treated as not found, and its path pushed to `unresolved`.
"""
function suite_optfile(entry, variant, solver, resolve; unresolved::Vector{String}=String[])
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
        base = try
            resolve(dir)
        catch e
            e isa ErrorException || rethrow()
            dir in unresolved || push!(unresolved, dir)
            continue
        end
        f = joinpath(base, rel)
        isfile(f) && return (file=f, override=override, path=string(rstrip(dir, '/'), "/", rel))
    end
    return nothing
end

"The TIMES.jl-side option files (ref-q1): `<model>/<variant>/<solver>.opt` below this folder."
const TJL_SOLVER_OPTS = normpath(joinpath(@__DIR__, "..", "reference", "tjl-solver-opts"))

"""
    tjl_optfile(model, variant, solver; dir=TJL_SOLVER_OPTS) -> NamedTuple or nothing

The TIMES.jl-side option file of `model`'s `variant` for `solver` (ref-q1):
`<dir>/<model>/<variant>/<solver>.opt`, the solver's name in lower case. There is no model-level
file: each is for the one run whose evidence it records. Returns `(file, path, reason)`, `path` as
in the repository (`reference/tjl-solver-opts/...`) and `reason` the text of the file's first
`* Reason:` line (a GAMS comment line); `nothing` when there is no such file (or `model` is
`nothing`). A file without a reason line is an error: the rule asks for the reason with the file.
"""
function tjl_optfile(model, variant, solver; dir=TJL_SOLVER_OPTS)
    model === nothing && return nothing
    name = lowercase(string(solver)) * ".opt"
    f = joinpath(dir, string(model), string(variant), name)
    isfile(f) || return nothing
    reason = ""
    for ln in eachline(f)
        m = match(r"^\*\s*reason:\s*(.*?)\s*$"i, ln)
        m === nothing || (reason = String(m[1]); break)
    end
    isempty(reason) && error(string(f, " has no \"* Reason: ...\" line (ref-q1; reference/tjl-solver-opts/README.md)"))
    return (file=f, path=string("reference/tjl-solver-opts/", model, "/", variant, "/", name), reason=reason)
end

"""
    reference_own_optfile(refdir, entry, variant, solver; resolve=nothing) -> NamedTuple or nothing

The option file the GAMS reference in `refdir` (one model/variant folder) used for `solver`: from its
manifest's record when there is one (written to a temporary file, since GAMS.jl reads a file), else
from the suite (`suite_optfile`, which needs `resolve`; without it, `nothing`). Returns
`(file, override, path, from, note, reason, replaces)`, `from` being `"manifest"` or `"suite"`,
`reason` `""` and `replaces` `nothing`; `nothing` when the reference used no option file (or nothing
is known). When the suite lookup could not resolve a folder's root, `note` says which; if no file was
found then, the tuple has `file = nothing`, so the caller can say why it solves without one.
"""
function reference_own_optfile(refdir, entry, variant, solver; resolve=nothing)
    name = lowercase(string(solver)) * ".opt"
    mf = joinpath(refdir, "manifest.json")
    run = isfile(mf) ? get(get(JSON.parsefile(mf), "runs", Dict()), "solve_" * lowercase(string(solver)), nothing) : nothing
    if run !== nothing && haskey(run, "solver_options")
        text = get(run["solver_options"], name, nothing)
        text === nothing && return nothing                    # the reference solve read no option file
        src = get(get(run, "solver_options_source", Dict()), name, Dict())
        f = joinpath(mktempdir(), name)
        write(f, text)
        return (file=f, override=get(src, "override", false), path=get(src, "path", name), from="manifest", note="",
                reason="", replaces=nothing)
    end
    resolve === nothing && return nothing
    unresolved = String[]
    s = suite_optfile(entry, variant, solver, resolve; unresolved)
    note = isempty(unresolved) ? "" : string("root not known here, not looked in: ", join(unresolved, ", "))
    s === nothing && return isempty(note) ? nothing :
        (file=nothing, override=false, path="", from="suite", note=note, reason="", replaces=nothing)
    return (; s..., from="suite", note=note, reason="", replaces=nothing)
end

"""
    reference_optfile(refdir, entry, variant, solver; resolve=nothing, tjl_dir=TJL_SOLVER_OPTS) -> NamedTuple or nothing

The option file TIMES.jl's own solve of the run in `refdir` (one model/variant folder of a reference)
reads for `solver`. First the TIMES.jl-side file of the model (`entry["name"]`), variant and solver
(`tjl_optfile`, ref-q1): when there is one, it is returned as
`(file, override=false, path, from="tjl_override", note="", reason, replaces)`, `replaces` being the
reference's own file (`reference_own_optfile`, possibly `nothing`). Else the reference's own file,
exactly as `reference_own_optfile` gives it.
"""
function reference_optfile(refdir, entry, variant, solver; resolve=nothing, tjl_dir=TJL_SOLVER_OPTS)
    own = reference_own_optfile(refdir, entry, variant, solver; resolve)
    t = tjl_optfile(get(entry, "name", nothing), variant, solver; dir=tjl_dir)
    t === nothing && return own
    return (file=t.file, override=false, path=t.path, from="tjl_override", note="", reason=t.reason, replaces=own)
end

"""
    optfile_changes(old, new; skip=("threads",)) -> Vector{String}

The options that differ between two option files read as `name => value` pairs (`TIMES.read_optfile`;
the last line of a name counts, as for the solver): `"name old -> new"`, in the order of `new`, then
the options of `old` that `new` drops (`"name old -> (none)"`); a new option is `"name (none) -> new"`.
The names in `skip` are left out: the gate sets `threads` to the run limit in either case.
"""
function optfile_changes(old, new; skip=("threads",))
    o, n = Dict(old), Dict(new)
    out = String[]
    for k in unique(first.(new))
        k in skip && continue
        get(o, k, nothing) == n[k] && continue
        push!(out, string(k, " ", haskey(o, k) ? (isempty(o[k]) ? "(empty)" : o[k]) : "(none)", " -> ", isempty(n[k]) ? "(empty)" : n[k]))
    end
    for k in unique(first.(old))
        (k in skip || haskey(n, k)) && continue
        push!(out, string(k, " ", isempty(o[k]) ? "(empty)" : o[k], " -> (none)"))
    end
    return out
end

"""
    optfile_text(opt, options; name="cplex.opt", read=nothing) -> String

The words of the gate's CPLEX line on the option file (scripts/m13_gate.jl `model_check`): `opt` is
`reference_optfile`'s answer, `options` the `name => value` pairs given to the solver. For the
reference's own file the text is the gate's as before ref-q1. For a TIMES.jl-side file it names the
file, its reason, the reference's file it replaces, and (with `read`, a function that reads an option
file into pairs, such as `TIMES.read_optfile`) the options that differ from that file.
"""
function optfile_text(opt, options; name="cplex.opt", read=nothing)
    given = join(("$k $v" for (k, v) in options), ", ")
    if opt === nothing || opt.file === nothing
        return string("no ", name, ", CPLEX's defaults", opt === nothing || isempty(opt.note) ? "" : string(" (", opt.note, ")"))
    end
    if opt.from != "tjl_override"
        return string(name, " (", opt.path, opt.override ? ", the reference override" : "", ", from the ", opt.from, ") ", given,
                      isempty(opt.note) ? "" : string(" (", opt.note, ")"))
    end
    r = opt.replaces
    was = r === nothing ? "none (the reference solve read no option file)" :
          r.file === nothing ? string("none found (", r.note, ")") :
          string(r.path, r.override ? ", the reference override" : "", ", from the ", r.from,
                 isempty(r.note) ? "" : string("; ", r.note))
    changed = ""
    if read !== nothing
        c = optfile_changes(r === nothing || r.file === nothing ? Pair{String,String}[] : read(r.file), read(opt.file))
        changed = string("; changed: ", isempty(c) ? "nothing" : join(c, ", "))
    end
    return string(name, " (", opt.path, ", TIMES.jl's own option file (ref-q1), in place of the reference's: ", was,
                  changed, "; why: ", opt.reason, ") ", given)
end
