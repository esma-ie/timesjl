# Sets and parameters read from a GAMS reference dump, with GAMS semantics.
#
# M1.1 builds the model from GAMS-dumped data: the pre-solve dump (reference
# harness run with SOLVE_NOW=NO), i.e. every symbol exactly as GAMS has it
# when the SOLVE statement generates the equations, after eqmain, bndmain,
# pp_qack and pp_clean (maindrv.mod L79-113). The coef/ dump is earlier and
# misses changes pp_qack makes to sets the equations use (RTP_VNTBYR,
# RTPCS_VARF, RCS_COMBAL, PRC_CG, ...). Rule for generators: what an eq*.mod
# file computes itself (e.g. AFS in eqcapact.mod) is translated, and checked
# against this dump where it survives; everything else is read from it.
# M1.2-M1.3 later replace the dumped values with computed ones behind the
# same interface.
#
# GAMS semantics kept:
# - A set member either exists or does not; membership drives every
#   $-condition. Record order is GAMS order (ordered-set operations and the
#   order rows are generated in depend on it).
# - A parameter entry with value EPS is an explicit zero: present in
#   $-conditions, 0.0 in arithmetic. An absent entry is 0.0 in arithmetic
#   and false in $-conditions. NA/UNDEF never appear in model data; reading
#   one is an error, never a silent zero.
# - Names are case-insensitive.

"""
    GamsSet{N}

One GAMS set from a dump: members for `in` tests, `keys` in GAMS record
order for iteration.
"""
struct GamsSet{N}
    name::String
    keys::Vector{NTuple{N,String}}
    members::Set{NTuple{N,String}}
end

function GamsSet(r::Reference.SymbolRecords{N}) where {N}
    r.info.kind == :set || throw(ArgumentError("$(r.info.name) is a $(r.info.kind), not a set"))
    return GamsSet{N}(r.info.name, r.keys, Set(r.keys))
end

Base.in(k::NTuple{N,String}, s::GamsSet{N}) where {N} = k in s.members
Base.in(k::Tuple, s::GamsSet{N}) where {N} = NTuple{N,String}(String.(k)) in s.members
Base.length(s::GamsSet) = length(s.keys)
Base.iterate(s::GamsSet, state...) = iterate(s.keys, state...)
Base.eltype(::Type{GamsSet{N}}) where {N} = NTuple{N,String}
Base.isempty(s::GamsSet) = isempty(s.keys)
Base.show(io::IO, s::GamsSet{N}) where {N} =
    print(io, "GamsSet{", N, "}(", s.name, ", ", length(s), " members)")

"""
    GamsParam{N}

One GAMS parameter from a dump. `param[key]` is GAMS arithmetic: 0.0 for an
absent entry, 0.0 for EPS. `haskey` is the `\$`-condition: true for EPS,
false for absent (GAMS confirmed: `x\$p` holds for `p = EPS`). NA or UNDEF
entries are refused at load. `keys` keeps GAMS record order.

A GDX file stores no plain zero for an indexed symbol and the reader drops
the one it writes for a zero scalar, so a present entry whose value is 0.0
is always EPS (`iseps`).

Phase 2, speed change 21 (keys sorted at first read): `pending` holds `nothing` when `keys` is in
GAMS record order already (a parameter read from a dump, and every parameter built with the three
arguments `name, keys, values`), or the `DumpData` whose label ranks `keys` is still to be sorted by
(`gput!`, src/coef/state.jl). Reading `p.keys` sorts that same vector in place, once, with the same
`gams_sort!` the write would have run, and clears `pending` (`gams_settle!`). In `src/` only
`gams_settle!` reads the keys field directly (`getfield`); every other read is `p.keys`, which sorts
first. Generic functions that walk the fields (`deepcopy`, `===`) see the vector as it is. `length`,
`isempty`, `haskey` and `p[key]` read `values` only and leave `pending` as it is. A label's rank does not change between the
write and the read (`gams_rank`: the unique-element list only grows, new labels after the known
ones), so the sorted keys, ties included, are those a sort at the write gives. What moves is the
error for a label outside the unique-element list: raised at the first read of `keys` (and at every
later one, the keys left as they were), not at the write (James, 29 Dec 2026). So an unknown label
in a parameter whose keys are never read no longer raises an error: before the change the sort raised
it at the write; now the sort happens only when `keys` is read (James, 30 Dec 2026). The first read
changes the parameter, so it must not happen from two tasks at once (as `gams_sort!`).

Three things a caller can see since speed change 21 (checked 30 Dec 2026):
- `==`, `isequal` and `hash` on a parameter are Base's identity comparison (no method is defined
  here): the name by content, the keys vector, the dictionary and `pending` as objects. Two wrappers
  built separately over the same keys vector and the same dictionary are no longer equal (each has
  its own `pending` reference; before, they were). `p == p` holds. Comparing sorts nothing and
  leaves `pending` as it is. To compare content, compare `keys` and `values`.
- A parameter with a sort pending keeps its whole `DumpData` reachable until `keys` is first read.
- `deepcopy` of one parameter with a sort pending copies the `DumpData` with it, and the copy sorts
  by its own copy of the label order: a label registered in the original after the copy is unknown
  to the copy. `deepcopy` of the `DumpData` itself keeps each copied parameter pointing at the copy.
"""
struct GamsParam{N}
    name::String
    keys::Vector{NTuple{N,String}}
    values::Dict{NTuple{N,String},Float64}
    pending::Base.RefValue{Any}
end
GamsParam{N}(name, keys, values) where {N} = GamsParam{N}(name, keys, values, Base.RefValue{Any}(nothing))

@inline function Base.getproperty(p::GamsParam, f::Symbol)
    f === :keys && getfield(p, :pending)[] !== nothing && gams_settle!(p)
    return getfield(p, f)
end

"Sort a parameter's keys that `gput!` left for their first read (see `GamsParam`); nothing to do otherwise."
@noinline function gams_settle!(p::GamsParam)
    pend = getfield(p, :pending)
    d = pend[]
    d === nothing && return p
    gams_sort!(getfield(p, :keys), d::DumpData)      # an unknown label raises here and leaves `pending` set
    pend[] = nothing
    return p
end

function GamsParam(r::Reference.SymbolRecords{N}) where {N}
    r.info.kind == :parameter || throw(ArgumentError("$(r.info.name) is a $(r.info.kind), not a parameter"))
    vals = Dict{NTuple{N,String},Float64}()
    v = get(r.values, "value", Float64[])
    sv = get(r.special, "value", Reference.SpecialValue[])
    for (i, k) in enumerate(r.keys)
        s = sv[i]
        s in (Reference.SV_NA, Reference.SV_UNDEF) &&
            throw(ArgumentError("$(r.info.name)$(k) is $(s); NA/UNDEF cannot enter the model"))
        # A plain 0 is absent: GDX writes one only for a scalar (`Scalar a / 0 /`,
        # checked 21 Oct 2026), which must not read as EPS.
        s != Reference.SV_EPS && v[i] == 0.0 && continue
        vals[k] = s == Reference.SV_EPS ? 0.0 : v[i]
    end
    return GamsParam{N}(r.info.name, copy(r.keys), vals)
end

"True when the entry is present with value EPS (an explicit zero)."
iseps(p::GamsParam{N}, k::NTuple{N,String}) where {N} = get(p.values, k, 1.0) == 0.0

Base.getindex(p::GamsParam{N}, k::NTuple{N,String}) where {N} = get(p.values, k, 0.0)
Base.getindex(p::GamsParam{N}, k::AbstractString...) where {N} = p[NTuple{N,String}(String.(k))]
Base.haskey(p::GamsParam{N}, k::NTuple{N,String}) where {N} = haskey(p.values, k)
Base.haskey(p::GamsParam{N}, k::AbstractString...) where {N} = haskey(p.values, NTuple{N,String}(String.(k)))
Base.length(p::GamsParam) = length(p.values)
Base.isempty(p::GamsParam) = isempty(p.values)
Base.show(io::IO, p::GamsParam{N}) where {N} =
    print(io, "GamsParam{", N, "}(", p.name, ", ", length(p), " entries)")

"""
    GNum <: Number

A coefficient value with GAMS extended-range semantics for EPS. GAMS creates
a matrix entry (and its column) when a coefficient evaluates to a nonzero
value or EPS, and none for an exact zero (docs/discrepancies.md G5), so
generators compute coefficients as `GNum` and emit a term unless it is an
exact zero (`iszero`). EPS is carried as value 0.0 with `eps = true`.

Arithmetic, as confirmed on GAMS 54.6.0 (docs/discrepancies.md G6):
`EPS+0 = EPS`, `EPS-EPS = EPS`, `-EPS = EPS`, `EPS*2 = EPS/2 = EPS*EPS =
EPS`, `EPS+3 = 3`, while `EPS*0 = 0`, `1+EPS-1 = 0` and `2-2 = 0` are exact
zeros. Division by zero or EPS is an error, as in GAMS. Plain numbers
promote to non-EPS `GNum`s.
"""
struct GNum <: Number
    v::Float64
    eps::Bool
    GNum(v::Real, eps::Bool) = new(Float64(v), eps && v == 0)
end

GNum(x::Real) = GNum(x, false)
GNum(x::GNum) = x
const GZERO = GNum(0.0, false)
const GEPS = GNum(0.0, true)

Base.convert(::Type{GNum}, x::Real) = GNum(x)
Base.promote_rule(::Type{GNum}, ::Type{<:Real}) = GNum
Base.iszero(a::GNum) = a.v == 0 && !a.eps
Base.Float64(a::GNum) = a.v
Base.zero(::Type{GNum}) = GZERO
Base.one(::Type{GNum}) = GNum(1.0)
Base.:(==)(a::GNum, b::GNum) = a.v == b.v && a.eps == b.eps
Base.isapprox(a::GNum, b::GNum; kw...) = a.eps == b.eps && isapprox(a.v, b.v; kw...)
Base.show(io::IO, a::GNum) = a.eps ? print(io, "EPS") : print(io, a.v)

function Base.:+(a::GNum, b::GNum)
    s = a.v + b.v
    s != 0 && return GNum(s)
    # A zero sum is EPS only when both operands are zero-valued and one is EPS.
    return GNum(0.0, a.v == 0 && b.v == 0 && (a.eps || b.eps))
end
Base.:-(a::GNum) = GNum(-a.v, a.eps)
Base.:-(a::GNum, b::GNum) = a + (-b)
function Base.:*(a::GNum, b::GNum)
    (iszero(a) || iszero(b)) && return GZERO
    p = a.v * b.v
    return p == 0 ? GEPS : GNum(p)
end
function Base.:/(a::GNum, b::GNum)
    b.v == 0 && throw(DomainError(b, "division by $(b) (GAMS: division by zero)"))
    iszero(a) && return GZERO
    # A finite value (or EPS) divided by +-INF is an exact zero (no matrix
    # entry), as confirmed on GAMS 54.6.0 (docs/discrepancies.md G17). A
    # quotient that underflows below the double range is kept as EPS here;
    # GAMS gives UNDF for it (G17), which TIMES data never reaches.
    isinf(b.v) && isfinite(a.v) && return GZERO
    q = a.v / b.v
    return q == 0 ? GEPS : GNum(q)
end
"GAMS `EXP(x)`; never zero, so EPS only maps to exp(0) = 1."
gexp(a::GNum) = GNum(exp(a.v))
"""
    gpower(x, n) -> GNum

GAMS `POWER(x,n)`: `power(0,0) = power(EPS,0) = 1` (docs/discrepancies.md
G4), `power(EPS,2) = EPS`, a negative base is allowed. A zero or EPS base
with `n < 0` is an execution error (FUNC SINGULAR), and so is a non-integer
`n` (FUNC DOMAIN), as confirmed on GAMS 54.6.0 (G16).

The value is the one GAMS computes, to the last bit (G61): the product by
repeated squaring ([`gams_intpower`](@ref)), not the correctly rounded
power.
"""
function gpower(a::GNum, n::Integer)
    n == 0 && return GNum(1.0)
    n < 0 && a.v == 0 && throw(DomainError(a, "POWER(x,$n) with x = $(a) (GAMS: FUNC SINGULAR)"))
    iszero(a) && return GZERO
    p = gams_intpower(a.v, Int(n))
    return p == 0 ? GEPS : GNum(p)
end

"""
    gams_intpower(x, n) -> Float64

`POWER(x,n)` as GAMS rounds it (docs/discrepancies.md G61; GAMS 54.6.1,
15 Nov 2026: 4,322 values with n from -100 to 100 and bases of both signs,
all identical): the binary method from the lowest bit of |n| (the result
times the base where the bit is set, the base squared after each bit), the
reciprocal of that product for n < 0, and `1/x/x` for n = -2.
"""
function gams_intpower(x::Float64, n::Int)
    n == -2 && return 1 / x / x
    m, r, b = abs(n), 1.0, x
    while m > 0
        isodd(m) && (r *= b)
        b *= b
        m >>= 1
    end
    return n < 0 ? 1 / r : r
end
function gpower(a::GNum, y::GNum)
    isinteger(y.v) || throw(DomainError(y, "POWER(x,y) with y not an integer (GAMS: FUNC DOMAIN)"))
    return gpower(a, Int(y.v))
end
"GAMS `ABS(x)`; `ABS(EPS) = EPS` (docs/discrepancies.md G16)."
Base.abs(a::GNum) = GNum(abs(a.v), a.eps)

"""
    gpow(x, y) -> GNum

GAMS `x**y` (real power, `rPower`), as confirmed on GAMS 54.6.0
(docs/discrepancies.md G13): an exact-zero or EPS exponent gives 1 for any
base (`0**EPS = EPS**EPS = 0**0 = 2**EPS = 1`); for `y > 0`, `0**y = 0` and
`EPS**y = EPS`; `0**y` with `y < 0` and any negative base are execution
errors. Unlike `POWER(x,n)` ([`gpower`](@ref)) a negative base is never
allowed. Note `\$` binds tighter than `**`: `EPS**1\$c` is `EPS**(1\$c)`.

GAMS computes `x**y` as `exp(y*log(x))`, and so does this function
(docs/discrepancies.md G61; GAMS 54.6.1, 15 Nov 2026): of 6,000 values that
form gives GAMS's bits in 5,935 and is within 20 units of the last place in
the others (GAMS's own exp and log), where the correctly rounded power
gives them in 2,624. The difference only shows where two powers nearly
cancel (RTP_CAPVL of a stepped run under OBJ LIN, coef_alt.lin L144-145).
"""
function gpow(a::GNum, b::GNum)
    b.v == 0 && return GNum(1.0)
    a.v < 0 && throw(DomainError(a, "x**y with x < 0 (GAMS: rPower FUNC DOMAIN)"))
    if a.v == 0
        b.v < 0 && throw(DomainError(a, "x**y with x = 0, y < 0 (GAMS: rPower FUNC DOMAIN)"))
        return a                               # 0**y = 0, EPS**y = EPS
    end
    p = exp(b.v * log(a.v))
    return p == 0 ? GEPS : GNum(p)
end

"""
    gmax(a, b) -> GNum

GAMS `MAX(a,b)`: the larger value; EPS counts as 0 and is returned when it
ties with 0 or is the larger (`MAX(0,EPS) = MAX(EPS,0) = MAX(EPS,-1) = EPS`;
docs/discrepancies.md G14).
"""
function gmax(a::GNum, b::GNum)
    a.v > b.v && return a
    b.v > a.v && return b
    return GNum(a.v, a.eps || b.eps)
end

"""
    gmin(a, b) -> GNum

GAMS `MIN(a,b)`: the smaller value; EPS counts as 0 and is returned when it
ties with 0 or is the smaller (`MIN(0,EPS) = MIN(EPS,0) = MIN(EPS,1) = EPS`,
`MIN(EPS,-1) = -1`; docs/discrepancies.md G21).
"""
function gmin(a::GNum, b::GNum)
    a.v < b.v && return a
    b.v < a.v && return b
    return GNum(a.v, a.eps || b.eps)
end

"GAMS `x\$cond`: `x` when `cond` holds, an exact zero otherwise."
gif(a, cond::Bool) = cond ? GNum(a) : GZERO

"""
    gv(param, key) -> GNum

A parameter entry as a GAMS value: exact zero when absent, EPS when present
with value 0 (a GDX file stores no plain zeros), the value otherwise.
"""
function gv(p::GamsParam{N}, k::NTuple{N,String}) where {N}
    v = get(p.values, k, nothing)
    v === nothing && return GZERO
    return v == 0.0 ? GEPS : GNum(v)
end

"""
    nonzero(param, key) -> Float64

The value of an entry a GAMS expression divides by or requires nonzero:
throws if the entry is absent or an explicit zero, where GAMS would raise an
execution error, instead of silently producing 0.
"""
function nonzero(p::GamsParam{N}, k::NTuple{N,String}) where {N}
    v = get(p.values, k) do
        throw(ArgumentError("$(p.name)$(k) is absent; GAMS would raise a division/execution error here"))
    end
    v == 0.0 && throw(ArgumentError("$(p.name)$(k) is zero; GAMS would raise a division error here"))
    return v
end

"""
    indexby(set, dims) -> Dict

Precomputed incidence map of a set over the index positions `dims`: the
members that share those labels, in GAMS record order. This is how
`\$`-controlled sums are written as explicit sparse lookups instead of
filters inside constraint bodies.

Phase 2, speed change 31 (one shared lookup map): the map of a keys vector over `dims` is built once
and returned to every later call with the same vector and the same `dims`, where each call built its
own before (the generators ask for the same maps again and again: RTPCS_VARF by (r,t,p,c) five
times in one generation). The map a call gets is the object `indexby_build` returns, built by the
loop this function had, so its contents, its layout and the order of every list are those of a map
built at the call. What makes that hold:

- The maps are **read only**: no caller adds to one, deletes from one or changes one of its lists
  (checked at every call site, 30 Dec 2026). A caller that needs a map of its own to change must
  `copy` it, lists included.
- A map belongs to the **keys vector** (the object, not the set's name: `eq_capact!` builds several
  sets named AFS). A set or parameter written again has a new vector (`gput!`, `gput_filter!`,
  src/coef/state.jl: `collect`), and so has a copy (`deepcopy`), so each gets a map of its own. A
  parameter whose sort is pending (speed change 21) is sorted by the read of `s.keys` below, before
  its vector is looked up or walked; no map can exist for it sooner, since every call comes through
  that read.
- A keys vector is **not changed in place** once a set or parameter holds it (no code in `src/` does:
  the vectors are built, sorted, then wrapped). As a backstop only, a vector whose length, first or
  last key differs from what it had when its maps were built gets new maps; a change that keeps all
  three would not be seen.
- An empty vector is not remembered (`gset_opt` makes a new one at each call; its map costs nothing).

The table holds the vector weakly (`WeakRef`), under its `objectid`, and the vector's finalizer
takes the entry out, so the maps go when the set or parameter does (one collection finds the vector
dead and runs the finalizer, the next frees the maps). An entry is used only if its weak reference
is that very vector, so an address used again by another vector never finds old maps. Calls are
serialised by a lock; the finalizer never waits for it (it puts itself back if the lock is taken,
as Julia's manual does for finalizers that need a lock).

`ENV["TIMESJL_INDEXBY"]`, read at the first call: `off` builds a map per call, as before the change;
`check` builds a second map at every call that finds one and stops if the two differ in content or
order (the proof run of the change; slow); anything else shares. `indexby_mode!` sets it in a session.
"""
function indexby(s::Union{GamsSet{N},GamsParam{N}}, dims::NTuple{M,Int}) where {N,M}
    ks = s.keys                                   # a parameter's pending sort happens here (speed change 21)
    mode = INDEXBY_MODE[]
    mode < 0 && (mode = indexby_mode_env!())
    (mode == 0 || isempty(ks)) && return indexby_build(ks, dims)
    lock(INDEXBY_LOCK)
    try
        maps = indexby_entry!(ks).maps
        for i in 1:2:length(maps)
            if maps[i] === dims
                m = maps[i+1]::Dict{NTuple{M,String},Vector{NTuple{N,String}}}
                mode == 2 && indexby_check(m, ks, dims, s.name)
                return m
            end
        end
        m = indexby_build(ks, dims)
        push!(maps, dims, m)
        return m
    finally
        unlock(INDEXBY_LOCK)
    end
end

"The incidence map of the keys `ks` over the positions `dims`, built new (`indexby`)."
function indexby_build(ks::Vector{NTuple{N,String}}, dims::NTuple{M,Int}) where {N,M}
    out = Dict{NTuple{M,String},Vector{NTuple{N,String}}}()
    for k in ks
        push!(get!(() -> NTuple{N,String}[], out, ntuple(i -> k[dims[i]], Val(M))), k)
    end
    return out
end

"The maps built from one keys vector (`indexby`): the vector held weakly, its length and ends when they were built, then `dims, map` pairs."
struct IndexbyEntry
    keys::WeakRef
    n::Int
    first::Any
    last::Any
    maps::Vector{Any}
end

const INDEXBY_CACHE = Dict{UInt,IndexbyEntry}()
const INDEXBY_LOCK = ReentrantLock()
const INDEXBY_MODE = Ref(-1)                      # -1 not read yet, 0 off, 1 shared, 2 shared and checked

"Read `ENV[\"TIMESJL_INDEXBY\"]` (see `indexby`); at the first call, not when the package is compiled."
function indexby_mode_env!()
    v = lowercase(strip(get(ENV, "TIMESJL_INDEXBY", "")))
    return INDEXBY_MODE[] = v == "off" ? 0 : v == "check" ? 2 : 1
end

"How `indexby` works now: `:off`, `:shared` or `:check` (`indexby_mode!`; the environment is read if no call has yet)."
function indexby_mode()
    m = INDEXBY_MODE[]
    m < 0 && (m = indexby_mode_env!())
    return m == 0 ? :off : m == 2 ? :check : :shared
end

"""
    indexby_mode!(mode) -> mode

How `indexby` works from now on in this session: `:off` (a map per call), `:shared` (the default) or
`:check` (shared, and every map found is compared with one built new). The maps held are forgotten.
"""
function indexby_mode!(mode::Symbol)
    mode in (:off, :shared, :check) || throw(ArgumentError("indexby_mode!: :off, :shared or :check, not :$mode"))
    @lock INDEXBY_LOCK begin
        empty!(INDEXBY_CACHE)
        INDEXBY_MODE[] = mode === :off ? 0 : mode === :check ? 2 : 1
    end
    return mode
end

"The entry of the keys vector `ks`, new if it has none or if the one found is not its own or is out of date. Called with the lock held."
function indexby_entry!(ks::Vector)
    id = objectid(ks)
    e = get(INDEXBY_CACHE, id, nothing)
    n = length(ks)
    mine = e !== nothing && e.keys.value === ks
    mine && e.n == n && e.first === @inbounds(ks[1]) && e.last === @inbounds(ks[n]) && return e
    e = IndexbyEntry(WeakRef(ks), n, ks[1], ks[n], Any[])
    INDEXBY_CACHE[id] = e
    mine || finalizer(indexby_forget, ks)         # once per vector: an entry of its own already has one
    return e
end

"Finalizer of a keys vector that has maps: its entry goes. Never waits for the lock (it runs again later instead)."
function indexby_forget(ks)
    if islocked(INDEXBY_LOCK) || !trylock(INDEXBY_LOCK)
        finalizer(indexby_forget, ks)
        return nothing
    end
    try
        id = objectid(ks)
        e = get(INDEXBY_CACHE, id, nothing)
        if e !== nothing
            v = e.keys.value
            (v === ks || v === nothing) && delete!(INDEXBY_CACHE, id)
        end
    finally
        unlock(INDEXBY_LOCK)
    end
    return nothing
end

"`check` mode: the map found must be the map a new build gives, pair by pair in iteration order, list by list."
function indexby_check(m::Dict, ks::Vector, dims, name)
    f = indexby_build(ks, dims)
    same = length(f) == length(m)
    if same
        for (a, b) in zip(f, m)
            (a.first == b.first && a.second == b.second) || (same = false; break)
        end
    end
    same || error("indexby: the shared map of $name over $dims is not the map its keys give now: " *
                  "a caller changed the map, or the keys were changed in place after it was built")
    return nothing
end

const NO_MEMBERS = Tuple{}[]

# Shared empty lists: the default of `get(index, key, default)` where a row or term loop asks an
# incidence map (`indexby`) for the members under a key. A literal `NTuple{N,String}[]` there makes a
# new empty vector on every call, whether the key is found or not (Phase 2, change 5). They are only
# iterated, never changed.
const NO1 = NTuple{1,String}[]
const NO2 = NTuple{2,String}[]
const NO3 = NTuple{3,String}[]
const NO4 = NTuple{4,String}[]
const NO5 = NTuple{5,String}[]
const NO6 = NTuple{6,String}[]
const NO7 = NTuple{7,String}[]
const NO8 = NTuple{8,String}[]
const NO_LABELS = String[]

"""
    DumpData

A reference dump with cached typed sets and parameters: `gset(data, name)`
and `gparam(data, name)`, case-insensitive like GAMS.
"""
struct DumpData
    dump::Reference.ReferenceDump
    sets::Dict{String,Any}
    params::Dict{String,Any}
    uelorder::Dict{String,Int}
    # Phase 2, lever 3: the rank `gams_sort!` gives each label, keyed by the label as written (so no
    # lower case is built for a label seen before), filled as labels are ranked; valid while
    # `uelorder` has `ranklen[]` entries (see `gams_rank`).
    rank::Dict{String,Int}
    ranklen::Base.RefValue{Int}
end
DumpData(dump, sets, params, uelorder) = DumpData(dump, sets, params, uelorder, Dict{String,Int}(), Ref(length(uelorder)))

function DumpData(dir::AbstractString)
    dump = Reference.load_dump(dir)
    ord = Dict{String,Int}(lowercase(u) => i for (i, u) in enumerate(dump.uels))
    return DumpData(dump, Dict{String,Any}(), Dict{String,Any}(), ord)
end

"""
The set `name` from the dump (cached). An alias (`ALIAS(PASTYEAR,PYR)`) is its target as it is now:
the set TIMES.jl holds for the target once it has computed it, not the target's records in the dump,
and it is never cached under its own name, so that it follows the target as GAMS's alias does.

The cache is keyed by upper-case names only (`gput!` and this function write no other), so a hit
under the name as given is the same entry as under its upper case: it is tried first, which saves
building the upper case for the names the generators pass, already upper-case, on paths that run
once per row or per term (Phase 2, change 4). `gparam`, `gset_opt` and `gparam_opt` do the same.
"""
function gset(d::DumpData, name::AbstractString)::GamsSet
    s = get(d.sets, name, nothing)
    s === nothing || return s
    s = get(d.sets, uppercase(name), nothing)
    s === nothing || return s
    info = get(d.dump.symbols, uppercase(name), nothing)
    if info !== nothing && info.kind === :alias && info.alias_with !== nothing && info.alias_with != "*"
        return gset(d, info.alias_with)
    end
    return get!(() -> GamsSet(Reference.read_symbol(d.dump, name)), d.sets, uppercase(name))
end

"The parameter `name` from the dump (cached; looked up under the name as given first, see `gset`)."
function gparam(d::DumpData, name::AbstractString)::GamsParam
    p = get(d.params, name, nothing)
    p === nothing || return p
    return get!(() -> GamsParam(Reference.read_symbol(d.dump, name)), d.params, uppercase(name))
end

"""
    gset_opt(data, name, N) -> GamsSet{N}

A set that only exists when an extension is loaded (e.g. VDA's
`RPS_CAFLAC`, declared in init_ext.vda L23): the dumped set if the run
declared it, otherwise an empty set. GAMS code that refers to such a set is
only compiled with the extension, so an undeclared set has no effect, which
an empty set reproduces. A set TIMES.jl has computed (`gput!`) is returned
even when the dump does not declare it (curex.gms declares CURMAP only when
it is included; a crafted state can switch it on).
"""
function gset_opt(d::DumpData, name::AbstractString, N::Int)
    s = get(d.sets, name, nothing)                         # held under the name as given (see `gset`)
    s === nothing || return s::GamsSet
    (haskey(d.sets, uppercase(name)) || Reference.has_symbol(d.dump, name)) && return gset(d, name)
    return GamsSet{N}(uppercase(name), NTuple{N,String}[], Set{NTuple{N,String}}())
end

"""
    gparam_opt(data, name, N) -> GamsParam{N}

A parameter that only exists when an extension or option declares it (e.g.
`RTP_FFCS`, tested with `\$IF DEFINED`): the dumped parameter if the run
declared it, otherwise an empty one, which reads as zero everywhere. A
parameter TIMES.jl has computed (`gput!`) is returned as for `gset_opt`.
"""
function gparam_opt(d::DumpData, name::AbstractString, N::Int)
    p = get(d.params, name, nothing)                       # held under the name as given (see `gset`)
    p === nothing || return p::GamsParam
    (haskey(d.params, uppercase(name)) || Reference.has_symbol(d.dump, name)) && return gparam(d, name)
    return GamsParam{N}(uppercase(name), NTuple{N,String}[], Dict{NTuple{N,String},Float64}())
end

"""
    gams_sort!(keys, data) -> keys

Sort index tuples into GAMS order: lexicographic by each label's position in
the GAMS unique-element list (the order sets and parameters are stored and
iterated in, which is entry order, not alphabetical). Used for sets that
TIMES.jl computes itself, so that rows are generated in GAMS order.
"""
function gams_sort!(keys::Vector{NTuple{N,String}}, d::DumpData) where {N}
    # Each key is ranked once before sorting (ranking inside `by` would redo it at every comparison),
    # each label through `gams_rank`. As before, a vector of 0 or 1 keys is left as it is, unranked
    # (sort! never compared, so a label outside the list passed).
    length(keys) <= 1 && return keys
    gams_rank_check!(d)
    # Phase 2, lever 3: when every rank fits in `b` bits and the key's N ranks in 64 (or 128) bits,
    # each key is ranked as one integer, its ranks side by side (the first in the highest bits):
    # integers compare as the rank tuples compare, so the order and the ties are the same, and
    # sortperm is stable either way (equal keys keep their order). A rank too large for `b` bits (a
    # label given a position past the dump's) falls back to the tuples.
    b = gams_rank_bits(d)
    if N * b <= 128
        rk = N * b <= 64 ? gams_rank_codes(UInt64, keys, d, b) : gams_rank_codes(UInt128, keys, d, b)
        rk === nothing || return permute!(keys, sortperm(rk))
    end
    rt = [ntuple(i -> gams_rank(d, k[i]), Val(N)) for k in keys]
    return permute!(keys, sortperm(rt))
end

"Each key's ranks side by side in one integer of type `T`, `b` bits each (`gams_sort!`); `nothing` if a rank needs more."
function gams_rank_codes(::Type{T}, keys::Vector{NTuple{N,String}}, d::DumpData, b::Int) where {T<:Unsigned,N}
    rk = Vector{T}(undef, length(keys))
    lim = T(1) << b
    @inbounds for j in eachindex(keys)
        k = keys[j]
        x = zero(T)
        for i in 1:N
            r = T(gams_rank(d, k[i]))
            r < lim || return nothing
            x = (x << b) | r
        end
        rk[j] = x
    end
    return rk
end

"The bits that hold the rank of every label read with the dump (`gams_sort!`; a larger rank is checked for)."
gams_rank_bits(d::DumpData) = max(1, 64 - leading_zeros(UInt64(max(length(d.uelorder), length(d.dump.uels)))))

"""
    gams_rank(data, label) -> Int

A label's position in the GAMS unique-element list (`uelorder`, case-insensitive), an error for a
label outside it. Phase 2, lever 3: remembered in `data.rank` under the label as written, so a label
ranked before costs one lookup and no lower case. The rank is `uelorder`'s, so the order and the ties
are those of the lookup it replaces. `uelorder` only grows (`register_uel!`, and tests and crafted
cases that add a label it does not have; no code changes a label's position), and a label's rank is
remembered only once found; still, `gams_rank_check!` forgets every rank whenever `uelorder`'s size
has changed since the ranks were taken. The cache assumes that `uelorder` only grows: a label whose
position were rewritten in place, with no change of size, would keep its old rank here. No code or
test does that today; one that does must empty `data.rank` itself.

A caller runs `gams_rank_check!(data)` before it ranks: `gams_sort!` does, and `gput_filter!`
(src/coef/state.jl) ranks only right after its own `gams_sort!` on the same data, with no label
added in between.
"""
function gams_rank(d::DumpData, l::String)
    r = get(d.rank, l, 0)
    r == 0 || return r
    r = get(d.uelorder, lowercase(l)) do
        throw(ArgumentError("label '$l' is not in the dump's unique-element list"))
    end
    d.rank[l] = r
    return r
end

"Forget the remembered ranks when `uelorder` has changed size since they were taken (see `gams_rank`)."
function gams_rank_check!(d::DumpData)
    n = length(d.uelorder)
    n == d.ranklen[] && return d
    empty!(d.rank)
    d.ranklen[] = n
    return d
end

"""
    register_uel!(data, label) -> data

Add a label that the TIMES source names itself (e.g. the empty label `''`
of init_ext.vda L78-87) to the unique-element order when no record of the
dump uses it: a GDX file holds only the labels some record uses
(docs/discrepancies.md G36), so such a label is missing from the dump it
starts from. It is placed after every known label; its position in the GAMS
order cannot be read from the dump, which only matters for the iteration
order of sets that hold it.
"""
function register_uel!(d::DumpData, label::AbstractString)
    haskey(d.uelorder, lowercase(label)) || (d.uelorder[lowercase(label)] = length(d.uelorder) + 1)
    return d
end
