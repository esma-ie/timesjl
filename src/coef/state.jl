# M1.2 infrastructure: GAMS sets and parameters computed by TIMES.jl.
#
# The coefficient stage (maindrv.mod L62-73, v4.9.7: coefmain.mod and the
# extensions' coef_ext) starts from the GAMS state that the ppm dump holds
# (maindrv.mod L56-58) and assigns sets and parameters the way GAMS
# statements do. A computed symbol replaces the dump's record of it in the
# TimesModel's data (`gput!`), so every later `gset`/`gparam` reads the new
# value, as later GAMS statements read the assigned one.

"""
    gassign!(vals, key, x::GNum) -> vals

One GAMS parameter assignment `P(key) = x`: an exact zero removes the entry
(GAMS stores no zero), EPS is stored as an EPS entry (0.0, see
[`GamsParam`](@ref)), any other value as itself.
"""
function gassign!(vals::Dict{NTuple{N,String},Float64}, k::NTuple{N,String}, x::GNum) where {N}
    iszero(x) ? delete!(vals, k) : (vals[k] = x.eps ? 0.0 : x.v)
    return vals
end
gassign!(vals::Dict{NTuple{N,String},Float64}, k::NTuple{N,String}, x::Real) where {N} =
    gassign!(vals, k, GNum(x))

"""
    gv(vals::Dict, key) -> GNum

`gv` on a values dictionary being assigned (from `gvalues`): absent is 0,
0.0 is EPS.
"""
function gv(d::Dict{NTuple{N,String},Float64}, k::NTuple{N,String}) where {N}
    v = get(d, k, nothing)
    return v === nothing ? GZERO : v == 0.0 ? GEPS : GNum(v)
end

"""
    gvalues(tm, name, N) -> Dict

A mutable copy of parameter `name`'s entries (EPS as 0.0), empty when the
dump does not declare it: the starting point of an assignment statement.
"""
gvalues(tm, name::AbstractString, N::Int) = copy(gparam_opt(tm.data, name, N).values)

"""
    gmembers(tm, name, N) -> Set

A mutable copy of set `name`'s members, empty when the dump does not declare it.
"""
gmembers(tm, name::AbstractString, N::Int) = copy(gset_opt(tm.data, name, N).members)

"""
    gput!(tm, name, vals::Dict{NTuple{N,String},Float64}) -> GamsParam
    gput!(tm, name, members::AbstractSet{NTuple{N,String}}) -> GamsSet

Store a computed parameter or set as the current value of `name`, records in
GAMS order (`gams_sort!`), replacing what the dump held.

Phase 2, speed change 21: a parameter's keys are collected here, from the dictionary as it is at the
write, and sorted when `.keys` is first read, not here (`GamsParam`, `gams_settle!`,
src/model/gams_data.jl): most parameters are written again, or only looked up by key, before anyone
reads their records in order. The dictionary is stored as given, as before. The sort at the first
read is the one this function ran (the same vector, the same stable `gams_sort!`, the same ranks:
a label's rank does not change once it has one), so `.keys` reads as before. A label outside the
unique-element list raises at that first read, not here (James, 29 Dec 2026). So an unknown label
in a parameter whose keys are never read no longer raises an error: before the change the sort raised
it at the write; now the sort happens only when `.keys` is read (James, 30 Dec 2026). A vector of 0 or 1
keys needs no sort, as in `gams_sort!`. A set is sorted here as before: its `members` are built from
the sorted keys.
"""
function gput!(tm, name::AbstractString, vals::Dict{NTuple{N,String},Float64}) where {N}
    keys = collect(Base.keys(vals))
    p = length(keys) <= 1 ? GamsParam{N}(uppercase(name), keys, vals) :
        GamsParam{N}(uppercase(name), keys, vals, Base.RefValue{Any}(tm.data))
    tm.data.params[uppercase(name)] = p
    return p
end
function gput!(tm, name::AbstractString, members::AbstractSet{NTuple{N,String}}) where {N}
    keys = collect(members)
    gams_sort!(keys, tm.data)
    s = GamsSet{N}(uppercase(name), keys, Set(keys))
    tm.data.sets[uppercase(name)] = s
    return s
end

"""
    gput_filter!(tm, name, src::AbstractSet{NTuple{N,String}}, pred) -> GamsSet

`gput!(tm, name, filter(pred, src))` without the filtered set (Phase 2, lever 3): the members of
`src` that pass `pred`, in `src`'s order, are sorted into GAMS order (`gams_sort!`) and stored as
`gput!` stores them. `gput!` sorts the filtered set's members, so the result is the same whatever
order they come in, except for members of equal rank (labels that differ only in case), whose order
the stable sort keeps from its input: if two neighbours after the sort have equal ranks, the filtered
set is built and `gput!` takes it, exactly as before. `filter(pred, copy(src))` and
`filter(pred, src)` visit the members in the same order (a `Set`'s copy keeps its layout), so a
caller may pass the set itself in place of `gmembers`' copy. That a copy keeps the layout is how
`copy(::Set)` works on Julia 1.13.2 (it copies the hash table's arrays as they are); Julia does not
document it, so a new Julia version must be checked for it before the tie fallback is trusted.

`pred` must be pure (no side effects, the same answer for the same member): the tie fallback
evaluates it a second time on every member. The ranks compared here are taken right after
`gams_sort!`, which runs `gams_rank_check!` on the same data, so they are current (see `gams_rank`).
"""
function gput_filter!(tm, name::AbstractString, src::AbstractSet{NTuple{N,String}}, pred) where {N}
    keys = NTuple{N,String}[k for k in src if pred(k)]
    gams_sort!(keys, tm.data)
    d = tm.data
    for j in 2:length(keys)
        a, b = keys[j-1], keys[j]
        all(i -> gams_rank(d, a[i]) == gams_rank(d, b[i]), 1:N) && return gput!(tm, name, filter(pred, src))
    end
    s = GamsSet{N}(uppercase(name), keys, Set(keys))
    tm.data.sets[uppercase(name)] = s
    return s
end

"""
    Layer1Diff

Result of [`layer1`](@ref) for one symbol: counts on each side, entries only
on one side, values that differ beyond the tolerance (EPS differs from any
nonzero value), and a few examples.
"""
struct Layer1Diff
    name::String
    kind::Symbol
    n_mine::Int
    n_ref::Int
    only_mine::Int
    only_ref::Int
    values::Int
    examples::Vector{String}
end

Reference.ispass(d::Layer1Diff) = d.only_mine == 0 && d.only_ref == 0 && d.values == 0
Base.show(io::IO, d::Layer1Diff) =
    print(io, d.name, ": ", Reference.ispass(d) ? "PASS" : "FAIL", " (", d.n_mine, " vs ", d.n_ref,
          d.only_mine > 0 ? ", only TIMES.jl $(d.only_mine)" : "", d.only_ref > 0 ? ", only GAMS $(d.only_ref)" : "",
          d.values > 0 ? ", values $(d.values)" : "", ")")

"""
    layer1(tm, ref::DumpData, names; rtol=1e-9, max_examples=5) -> Vector{Layer1Diff}

Layer 1 of the translation guide for the symbols `names`: the current value
of each in `tm` (computed, or the dump's if not computed) against the GAMS
dump `ref` (e.g. the harness's `coef/` dump). Labels compare case-
insensitively, as in GAMS; values with relative tolerance `rtol`.
`exclude[name]`, a predicate on a record's key, leaves records out on both
sides (records a later GAMS statement overwrites).
"""
function layer1(tm, ref::DumpData, names; rtol::Real=1e-9, max_examples::Int=5,
                exclude::AbstractDict=Dict{String,Function}())
    out = Layer1Diff[]
    for name in names
        skip = get(exclude, uppercase(name), k -> false)
        info = get(ref.dump.symbols, uppercase(name), nothing)
        info === nothing && throw(ArgumentError("$name is not in the reference dump"))
        N = info.dimension
        lc(k) = map(lowercase, k)
        ex = String[]
        note(s) = length(ex) < max_examples && push!(ex, s)
        if info.kind == :set
            a = Set(lc(k) for k in gset_opt(tm.data, name, N).keys if !skip(k))
            b = Set(lc(k) for k in gset(ref, name).keys if !skip(k))
            oa, ob = setdiff(a, b), setdiff(b, a)
            foreach(k -> note("only TIMES.jl $(k)"), oa); foreach(k -> note("only GAMS $(k)"), ob)
            push!(out, Layer1Diff(uppercase(name), :set, length(a), length(b), length(oa), length(ob), 0, ex))
        else
            a = Dict(lc(k) => v for (k, v) in gparam_opt(tm.data, name, N).values if !skip(k))
            b = Dict(lc(k) => v for (k, v) in gparam(ref, name).values if !skip(k))
            oa = [k for k in keys(a) if !haskey(b, k)]
            ob = [k for k in keys(b) if !haskey(a, k)]
            foreach(k -> note("only TIMES.jl $(k) = $(a[k] == 0 ? "EPS" : a[k])"), oa)
            foreach(k -> note("only GAMS $(k) = $(b[k] == 0 ? "EPS" : b[k])"), ob)
            nv = 0
            for (k, x) in a
                y = get(b, k, nothing)
                y === nothing && continue
                same = (x == 0) == (y == 0) && isapprox(x, y; rtol=rtol)
                same || (nv += 1; note("$(k): $(x == 0 ? "EPS" : x) vs $(y == 0 ? "EPS" : y)"))
            end
            push!(out, Layer1Diff(uppercase(name), :parameter, length(a), length(b), length(oa), length(ob), nv, ex))
        end
    end
    return out
end
