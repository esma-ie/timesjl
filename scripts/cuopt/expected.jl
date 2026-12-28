# The list of known cuOpt failures (scripts/cuopt/expected_failures.toml) that
# do not gate the nightly. Kept apart from cuopt_layer3.jl so that it loads,
# and can be tested, without cuOpt.

import TOML

const EXPECTED_FILE = joinpath(@__DIR__, "expected_failures.toml")

"""
    read_expected(path) -> Dict{Tuple{String,String},String}

(run, method) => reason, for every entry of an expected-failures file. `"none"`
gives an empty list. An entry without `run`, `method` or `reason`, or a method
that is not one of `methods`, is an error, so a typo cannot hide a failure.
"""
function read_expected(path::AbstractString; methods=("barrier", "pdlp", "dual_simplex"))
    out = Dict{Tuple{String,String},String}()
    path == "none" && return out
    for (i, e) in enumerate(get(TOML.parsefile(path), "expected", Any[]))
        for k in ("run", "method", "reason")
            haskey(e, k) && !isempty(strip(string(e[k]))) || error("$path: entry $i has no $k")
        end
        e["method"] in methods || error("$path: entry $i: unknown method $(e["method"])")
        key = (String(e["run"]), String(e["method"]))
        haskey(out, key) && error("$path: $(key[1]) $(key[2]) is listed twice")
        out[key] = String(e["reason"])
    end
    return out
end

"""
    apply_expected!(checks, expected) -> Vector{Tuple{String,String}}

Marks each failed check of a listed (run, method) as `"expected" => true` and
takes it out of the gate. Returns the listed pairs that ran and passed in
every check, which should come off the list.
"""
function apply_expected!(checks, expected)
    seen = Dict{Tuple{String,String},Bool}()   # pair => all its checks passed
    for c in checks
        haskey(c, "method") || continue
        key = (c["run"], c["method"])
        haskey(expected, key) || continue
        seen[key] = get(seen, key, true) && c["status"] == "pass"
        if c["status"] == "fail"
            c["expected"] = true
            c["gate"] = false
            push!(c["detail"], "expected failure: " * expected[key])
        end
    end
    return sort!([k for (k, ok) in seen if ok])
end
