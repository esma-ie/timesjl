# The state the report code starts from and writes to (M1.6 change 2: docs/m16-plan.md, "The
# changes", row 2). This file translates no GAMS code.
#
# What the reports read. GAMS's report files (rptmain.mod and the files it includes, TIMES v4.9.8)
# run after the SOLVE and read what GAMS holds then: every set and parameter, and the level,
# marginal and bounds of every variable and equation. The reference harness dumps exactly that
# state as `postsolve/` (harness 0.3.10, `reference/gams/www_out.cgi`, included at solve.mod L44:
# after the SOLVE at L37 and its status check at L41; maindrv.mod L114 is a compile-time $GOTO and
# L120 includes rptmain.mod, so no statement runs in between). A ReportState holds that state in
# memory, without loss, and the report code of changes 3 to 20 reads and writes it through the
# functions below. Layer 4 (src/report/layer4.jl) then compares it with GAMS's `final/`.
#
# Two things the reports read are not in a GDX file:
# - the model status, `%MODEL_NAME%.MODELSTAT`: rptmisc.rpt L168 (the only report statement that
#   reads a model attribute; grep of the report files of docs/m16-plan.md, "The GAMS code"). It is
#   taken from the reference manifest: `solveinfo` of the run that wrote `postsolve/`.
# - the compile-time settings (`%SYSPREFIX%`, `%VAR%`, RPT_OPT's defaults, ANNCOST, ...): the
#   `$SET` lines of that run's run file, `raw/tjl_<run>.run` (`run_switches`).
#
# The state of the world (SOW). rptmain.stc calls the same report files again with a SOW index
# (rptmain.mod L32). Nothing here assumes a SOW-free domain: every symbol keeps the dimension and
# domain of its manifest entry, so a SOW index is one more column of a key.

"""
    LabelOrder

What the records of a dump say about GAMS's label order. GAMS stores every symbol's records in
its label order, first index first; so two records in a row show that, at the first index where
they differ, the first record's label comes before the second's in GAMS's order. Those pairs, and
the pairs that follow from them (x before y before z), are known; the other pairs of labels are
not. `pos`: lower-case label => node; `succ[x]`: the nodes two records in a row put right after
`x`; `rank[x]`: the node's place in the order `gams_label_rank` derives (it agrees with every
known pair).
"""
struct LabelOrder
    pos::Dict{String,Int}
    succ::Vector{Vector{Int}}
    rank::Vector{Int}
end

"""
    ReportState

Every symbol of a GAMS dump, held without loss, for the report code to read and write (M1.6
change 2). Load one with [`ReportState`](@ref)`(dir)` or [`postsolve_state`](@ref)`(refdir)`.

- `records[NAME]`: the records of each set, parameter, variable and equation as the dump has them
  (`TIMES.Reference.SymbolRecords`: keys in GAMS order, every value column with its special-value
  code, a set's element text). Aliases have no records: they are read through their target.
- `infos[NAME]`, `order`: each symbol's manifest entry (kind, type, dimension, domain, alias), in
  the dump's order. Names are upper case; lookups are case-insensitive, as in GAMS.
- `uels`: the dump's label list (`uels.arrow`), and after it any label the reports use for the
  first time.
- `rank`: a label order (lower-case label => rank) that agrees with every symbol's records: the
  order the report code sorts the records it writes in (`rpt_sort!`). GAMS stores a symbol's
  records in its own label order, but the dump does not hold that order: its label list is not it
  (`reference/python/gdx2arrow.py` lists the labels as gams.transfer meets them, symbol by symbol)
  and the records leave many pairs of labels free. `rank` is one order the records allow
  (`gams_label_rank`, a derivation); where the records leave a pair free it may differ from
  GAMS's (G68). A label the dump does not have is placed last when the report code first uses it
  (`rpt_label!`); where GAMS has it is not known either.
- `known`: what the records do say about GAMS's label order (`LabelOrder`): a pair of labels is in
  a known order when the records of `postsolve/` link them (`label_relation`). Layer 4 fails a
  record order only where it contradicts a known pair (`layer4`, `:order`); the other order
  differences are listed apart (`:order_free`).
- `written`: the symbols the report code has written or cleared. Layer 4 tells a symbol the reports
  have not translated yet (not written, different in `final/`) from a translated one that differs.
- `modelstat`, `solvestat`: the solve's attributes, which a GDX file does not hold (NaN if unknown).
- `switches`: the run file's `\$SET` values, upper-case names.
"""
mutable struct ReportState
    source::String
    uels::Vector{String}
    rank::Dict{String,Int}
    known::LabelOrder
    infos::Dict{String,Reference.SymbolInfo}
    order::Vector{String}
    records::Dict{String,Any}
    written::Set{String}
    cache::Dict{String,Any}
    switches::Dict{String,String}
    modelstat::Float64
    solvestat::Float64
end

Base.show(io::IO, st::ReportState) =
    print(io, "ReportState(", repr(st.source), ", ", length(st.order), " symbols, ", length(st.written), " written)")

"""
    ReportState(dir; switches=Dict(), modelstat=NaN, solvestat=NaN) -> ReportState

Read every symbol of the dump folder `dir` (Arrow format v1, `reference/python/gdx2arrow.py`;
docs/arrow-v1.md) into a [`ReportState`](@ref).
"""
function ReportState(dir::AbstractString; switches::AbstractDict=Dict{String,String}(), modelstat::Real=NaN,
                     solvestat::Real=NaN)
    d = Reference.load_dump(dir)
    order = String[uppercase(string(e["name"])) for e in d.manifest["symbols"]]
    infos = Dict{String,Reference.SymbolInfo}(k => d.symbols[k] for k in order)
    records = Dict{String,Any}()
    for k in order
        infos[k].kind == :alias && continue
        records[k] = Reference.read_symbol(d, k)
    end
    uels = copy(d.uels)
    lo = label_order(uels, (records[k] for k in order if haskey(records, k)))
    ord = Dict{String,Int}(l => lo.rank[i] for (l, i) in lo.pos)
    sw = Dict{String,String}(uppercase(String(k)) => String(v) for (k, v) in switches)
    return ReportState(String(dir), uels, ord, lo, infos, order, records, Set{String}(), Dict{String,Any}(), sw,
                       Float64(modelstat), Float64(solvestat))
end

"""
    label_order(uels, records) -> LabelOrder

The known pairs of the records (see [`LabelOrder`](@ref)), each `SymbolRecords` of `records` in
the dump's order, and one order of all the labels of `uels` that agrees with them: the labels are
placed in the order of `uels`, each one just after the labels the records put before it, which are
placed first (in the order of `uels` too): a depth-first order. Throws if the records allow no
single order (they would not be in GAMS's storage order).
"""
function label_order(uels::Vector{String}, records)
    pos = Dict{String,Int}()
    for u in uels
        get!(pos, lowercase(u), length(pos) + 1)
    end
    n = length(pos)
    pred = [Int[] for _ in 1:n]
    for r in records
        ks = r.keys
        for i in 2:length(ks)
            a, b = ks[i-1], ks[i]
            for p in eachindex(a)
                x, y = pos[lowercase(a[p])], pos[lowercase(b[p])]
                x == y && continue
                push!(pred[y], x)
                break
            end
        end
    end
    foreach(v -> unique!(sort!(v)), pred)
    # depth first, without recursion: a label is ranked once every label before it is
    state = zeros(Int8, n)          # 0 not seen, 1 on the stack, 2 ranked
    rank = zeros(Int, n)
    k = 0
    stack = Tuple{Int,Int}[]        # (label, index of the next predecessor to visit)
    for root in 1:n
        state[root] == 2 && continue
        push!(stack, (root, 1))
        state[root] = 1
        while !isempty(stack)
            v, j = stack[end]
            if j <= length(pred[v])
                stack[end] = (v, j + 1)
                w = pred[v][j]
                state[w] == 1 && throw(ArgumentError("the records of the dump are in no single label order (a cycle through '$(uels[findfirst(u -> pos[lowercase(u)] == w, uels)])')"))
                state[w] == 0 && (push!(stack, (w, 1)); state[w] = 1)
            else
                pop!(stack)
                state[v] = 2
                rank[v] = (k += 1)
            end
        end
    end
    succ = [Int[] for _ in 1:n]
    for (y, ps) in enumerate(pred), x in ps
        push!(succ[x], y)
    end
    return LabelOrder(pos, succ, rank)
end

"""
    gams_label_rank(uels, records) -> Dict{String,Int}

The order [`label_order`](@ref) derives, as lower-case label => rank: one order of the labels in
which the records of every symbol in `records` come in increasing order, first index first, which
is how GAMS stores records. It is a derivation, not GAMS's rule: GAMS's own order is the label
table of the GDX file the dump was made from, which the dump does not hold (G68). Where the records
link two labels, the derived order is GAMS's; where they leave a pair free, it may not be.

What the references show (G68): on the TIMES_Demo demo12 runs (one label universe, both variants
and the crafted cases: 156 runs on 26 Dec 2026) this order gave every symbol of `final/` in GAMS's
order, and taking the free label first in `uels` at each step (Kahn's algorithm) did not (the
report set OTHCOM). On OTCGEN gc_ref and OTNYC s1_nyc_ref (v4.9.8, both variants) it does not:
OTHCOM in `final/` starts with CUR, a label `postsolve/` already has, which no chain of records
of `postsolve/` puts before or after CELC (OTCGEN) or ELC (OTNYC), and this order puts it after
them. GAMS's own order, read from the label table of the GDX file `postsolve/` was dumped from, has
CUR before them, and every record of `postsolve/` and `final/` of the three models in its order.
Layer 4 therefore fails a record order only where the records of `postsolve/`
fix it (`label_relation`) and lists the other order differences apart.
"""
gams_label_rank(uels::Vector{String}, records) =
    (lo = label_order(uels, records); Dict{String,Int}(l => lo.rank[i] for (l, i) in lo.pos))

"""
    label_relation(st, x, y) -> Symbol

What the records of the dump `st` was loaded from say about labels `x` and `y` in GAMS's order:
`:before` (x comes before y), `:after`, `:same` (one label; case is ignored, as in GAMS) or
`:undetermined` (no chain of records links them, or a label is not in the dump).
"""
function label_relation(st::ReportState, x::AbstractString, y::AbstractString)
    lx, ly = lowercase(x), lowercase(y)
    lx == ly && return :same
    o = st.known
    (haskey(o.pos, lx) && haskey(o.pos, ly)) || return :undetermined
    a, b = o.pos[lx], o.pos[ly]
    _reaches(o, a, b) && return :before
    _reaches(o, b, a) && return :after
    return :undetermined
end

# a path from node s to node t; the derived rank agrees with every edge, so the path's nodes rank
# between s and t
function _reaches(o::LabelOrder, s::Int, t::Int)
    rt = o.rank[t]
    o.rank[s] < rt || return false
    seen = Set{Int}(s)
    todo = [s]
    while !isempty(todo)
        v = pop!(todo)
        for w in o.succ[v]
            w == t && return true
            if o.rank[w] < rt && !(w in seen)
                push!(seen, w)
                push!(todo, w)
            end
        end
    end
    return false
end

"""
    postsolve_run(refdir) -> (name, run) or nothing

The run of a reference folder (`<model>/<variant>`, reference/python/make_reference.py) that wrote
`postsolve/`: the run of the manifest whose command has `--TJL_POSTSOLVE=1` (harness 0.3.10;
reference/README.md, "The solution before the reports").
"""
function postsolve_run(refdir::AbstractString)
    man = JSON.parsefile(joinpath(refdir, "manifest.json"); dicttype=Dict{String,Any})
    hits = [(n, r) for (n, r) in get(man, "runs", Dict{String,Any}())
            if any(==("--TJL_POSTSOLVE=1"), string.(get(r, "command", Any[])))]
    length(hits) > 1 && throw(ArgumentError("$refdir: more than one run wrote postsolve/: $(first.(hits))"))
    return isempty(hits) ? nothing : only(hits)
end

"""
    postsolve_state(refdir) -> ReportState

The state the reports start from in a GAMS reference run: `<refdir>/postsolve/`, with the model
status and solve status of the run that wrote it (its `solveinfo` in the manifest) and the `\$SET`
values of that run's run file (`raw/tjl_<run>.run`, when the reference kept it). A reference with no
`postsolve/` (a stepped, staged, MACRO or BENCOST run; the manifest's `postsolve_skipped`) is
refused with the reason.
"""
function postsolve_state(refdir::AbstractString)
    dir = joinpath(refdir, "postsolve")
    if !isdir(dir)
        man = isfile(joinpath(refdir, "manifest.json")) ? JSON.parsefile(joinpath(refdir, "manifest.json")) : Dict()
        why = get(man, "postsolve_skipped", nothing)
        throw(ArgumentError("$refdir has no postsolve/" * (why === nothing ? "" : " (postsolve_skipped: $why)")))
    end
    run = postsolve_run(refdir)
    info = run === nothing ? Dict{String,Any}() : get(run[2], "solveinfo", Dict{String,Any}())
    runfile = run === nothing ? "" : joinpath(refdir, "raw", "tjl_" * run[1] * ".run")
    sw = isfile(runfile) ? run_switches(runfile) : Dict{String,String}()
    return ReportState(dir; switches=sw, modelstat=Float64(get(info, "modelstat", NaN)),
                       solvestat=Float64(get(info, "solvestat", NaN)))
end

# --- reading -----------------------------------------------------------------------------------

function _rpt_info(st::ReportState, name::AbstractString)
    info = get(st.infos, uppercase(name), nothing)
    info === nothing && throw(KeyError(name))
    if info.kind == :alias
        t = info.alias_with
        (t === nothing || t == "*") && throw(ArgumentError("$(info.name) aliases the universe; read st.uels"))
        return _rpt_info(st, t)
    end
    return info
end

"Whether the state declares the symbol (case-insensitive)."
rpt_has(st::ReportState, name::AbstractString) = haskey(st.infos, uppercase(name))

"""
    rpt_records(st, name) -> SymbolRecords

The records of a symbol as the state holds them now (an alias: its target's). Not to be changed in
place: write with the `rpt_put!` functions, which keep the record order and mark the symbol written.
"""
rpt_records(st::ReportState, name::AbstractString) = st.records[uppercase(_rpt_info(st, name).name)]

_cached(f, st::ReportState, key::String) = get!(f, st.cache, key)

"""
    rpt_set(st, name) -> GamsSet{N}

A set of the state with GAMS semantics (`in`, iteration in GAMS order); see `GamsSet`.
"""
function rpt_set(st::ReportState, name::AbstractString)
    info = _rpt_info(st, name)
    info.kind == :set || throw(ArgumentError("$(info.name) is a $(info.kind), not a set"))
    return _cached(st, "set:" * uppercase(info.name)) do
        GamsSet(rpt_records(st, info.name))
    end
end

"""
    rpt_text(st, name) -> Dict{key, String}

The element text of each member of a set (empty strings where GAMS has none).
"""
function rpt_text(st::ReportState, name::AbstractString)
    r = rpt_records(st, name)
    r.info.kind == :set || throw(ArgumentError("$(r.info.name) is a $(r.info.kind), not a set"))
    return Dict(zip(r.keys, isempty(r.text) ? fill("", length(r.keys)) : r.text))
end

const RPT_ATTRS = ("level", "marginal", "lower", "upper", "scale")

# A GamsParam from one value column, with GamsParam's semantics: EPS present as 0.0, a plain 0
# absent, NA and UNDEF refused.
function _column_param(name::String, r::Reference.SymbolRecords{N}, col::String) where {N}
    v = r.values[col]
    sv = r.special[col]
    vals = Dict{NTuple{N,String},Float64}()
    for (i, k) in enumerate(r.keys)
        s = sv[i]
        s in (Reference.SV_NA, Reference.SV_UNDEF) &&
            throw(ArgumentError("$name$(k) is $(s); a report cannot read NA or UNDEF as a number"))
        s != Reference.SV_EPS && v[i] == 0.0 && continue
        vals[k] = s == Reference.SV_EPS ? 0.0 : v[i]
    end
    return GamsParam{N}(name, copy(r.keys), vals)
end

"""
    rpt_param(st, name) -> GamsParam{N}

A parameter of the state with GAMS semantics (`p[k]` is 0.0 when absent; `haskey` is the
`\$`-condition, true for EPS); see `GamsParam`.
"""
function rpt_param(st::ReportState, name::AbstractString)
    info = _rpt_info(st, name)
    info.kind == :parameter || throw(ArgumentError("$(info.name) is a $(info.kind), not a parameter"))
    return _cached(st, "param:" * uppercase(info.name)) do
        _column_param(info.name, rpt_records(st, info.name), "value")
    end
end

"""
    rpt_attr(st, name, attr) -> GamsParam{N}

One attribute of a variable or equation as a parameter with GAMS semantics: `"level"` (`.L`),
`"marginal"` (`.M`), `"lower"` (`.LO`), `"upper"` (`.UP`), `"scale"` (`.SCALE`). A record the
symbol does not have reads 0.0, as `p[k]` of an absent entry; GAMS's default bound of a missing
record is not filled in here.
"""
function rpt_attr(st::ReportState, name::AbstractString, attr::AbstractString)
    info = _rpt_info(st, name)
    info.kind in (:variable, :equation) || throw(ArgumentError("$(info.name) is a $(info.kind), not a variable or equation"))
    a = String(attr)
    a in RPT_ATTRS || throw(ArgumentError("attribute $attr: one of $(RPT_ATTRS)"))
    return _cached(st, a * ":" * uppercase(info.name)) do
        _column_param(info.name, rpt_records(st, info.name), a)
    end
end

"`.L` of a variable or equation: `rpt_attr(st, name, \"level\")`."
rpt_level(st::ReportState, name::AbstractString) = rpt_attr(st, name, "level")
"`.M` of a variable or equation: `rpt_attr(st, name, \"marginal\")`."
rpt_marginal(st::ReportState, name::AbstractString) = rpt_attr(st, name, "marginal")

# --- writing -----------------------------------------------------------------------------------

"""
    rpt_label!(st, label) -> Int

The rank of a label in the state's label order (`st.rank`); a label the dump does not have is
added at the end. GAMS's own place for it is not known from the dump (on demo12, OTCGEN and OTNYC
the label table of the GDX file `postsolve/` was made from already holds every label of `final/`),
so layer 4 counts no order difference that involves such a label as a failure.
"""
function rpt_label!(st::ReportState, label::AbstractString)
    return get!(st.rank, lowercase(label)) do
        push!(st.uels, String(label))
        length(st.rank) + 1
    end
end

"""
    rpt_sort!(st, keys) -> keys

Sort keys by each label's rank in the state's label order (`st.rank`), first index first: GAMS's
storage order wherever the records of the dump fix it (`label_relation`). New labels are added
(`rpt_label!`).
"""
function rpt_sort!(st::ReportState, keys::Vector{NTuple{N,String}}) where {N}
    rk = [ntuple(i -> rpt_label!(st, k[i]), Val(N)) for k in keys]
    return length(keys) <= 1 ? keys : permute!(keys, sortperm(rk))
end

function _rpt_target(st::ReportState, name::AbstractString, kinds, N::Int)
    info = _rpt_info(st, name)
    info.kind in kinds || throw(ArgumentError("$(info.name) is a $(info.kind), not a $(join(kinds, " or "))"))
    info.dimension == N || throw(ArgumentError("$(info.name) has dimension $(info.dimension), not $N"))
    return info
end

function _rpt_store!(st::ReportState, info::Reference.SymbolInfo, r)
    u = uppercase(info.name)
    st.records[u] = r
    push!(st.written, u)
    for p in ("set:", "param:", (a * ":" for a in RPT_ATTRS)...)
        delete!(st.cache, p * u)
    end
    return st
end

# A value with GAMS semantics as a dump column: EPS (present 0.0) is -0.0 with code EPS.
_sv_of(x::Float64) = x == 0.0 ? (-0.0, Reference.SV_EPS) : (x, Reference.SV_NONE)

"""
    rpt_put!(st, name, s::GamsSet{N}; text=nothing) -> st

Give the set `name` the members of `s` (a GAMS assignment of the whole set), in GAMS's storage
order; `text` (a Dict from member to element text) keeps element text, otherwise members have none.
"""
function rpt_put!(st::ReportState, name::AbstractString, s::GamsSet{N}; text=nothing) where {N}
    info = _rpt_target(st, name, (:set,), N)
    keys = rpt_sort!(st, collect(s.members))
    txt = text === nothing ? String[] : String[get(text, k, "") for k in keys]
    r = Reference.SymbolRecords{N}(info, keys, Dict{String,Vector{Float64}}(),
                                   Dict{String,Vector{Reference.SpecialValue}}(), txt)
    return _rpt_store!(st, info, r)
end

"""
    rpt_put!(st, name, p::GamsParam{N}) -> st

Give the parameter `name` the entries of `p` (a GAMS assignment of the whole parameter), in GAMS's
storage order: an entry of 0.0 is EPS (present), an absent entry is no record.
"""
function rpt_put!(st::ReportState, name::AbstractString, p::GamsParam{N}) where {N}
    info = _rpt_target(st, name, (:parameter,), N)
    keys = rpt_sort!(st, collect(Base.keys(p.values)))
    vs = Vector{Float64}(undef, length(keys))
    svs = Vector{Reference.SpecialValue}(undef, length(keys))
    for (i, k) in enumerate(keys)
        vs[i], svs[i] = _sv_of(p.values[k])
    end
    r = Reference.SymbolRecords{N}(info, keys, Dict("value" => vs), Dict("value" => svs), String[])
    return _rpt_store!(st, info, r)
end

# GAMS's default attributes of a variable record that has none set (level, marginal, lower, upper,
# scale), by variable type; `nothing` for the types whose defaults are not confirmed here.
function _var_default(type::AbstractString)
    t = lowercase(type)
    t == "positive" && return (0.0, 0.0, 0.0, Inf, 1.0)
    t == "free" && return (0.0, 0.0, -Inf, Inf, 1.0)
    t == "negative" && return (0.0, 0.0, -Inf, 0.0, 1.0)
    t == "binary" && return (0.0, 0.0, 0.0, 1.0, 1.0)
    return nothing
end

# The same for an equation record with a right-hand side of 0, by equation type.
function _equ_default(type::AbstractString)
    t = lowercase(type)
    t == "eq" && return (0.0, 0.0, 0.0, 0.0, 1.0)
    t == "geq" && return (0.0, 0.0, 0.0, Inf, 1.0)
    t == "leq" && return (0.0, 0.0, -Inf, 0.0, 1.0)
    t == "nonbinding" && return (0.0, 0.0, -Inf, Inf, 1.0)
    return nothing
end

"""
    rpt_default(info) -> NTuple{5,Float64} or nothing

The attributes (level, marginal, lower, upper, scale) a record of a variable or equation has when
nothing set it: GAMS's defaults for the symbol's type (an equation's with a right-hand side of 0).
`nothing` for a type whose defaults are not confirmed here (integer, sos1, sos2, semicont,
semiint, and the special equation types).
"""
rpt_default(info::Reference.SymbolInfo) =
    info.kind == :variable ? _var_default(info.type) : info.kind == :equation ? _equ_default(info.type) : nothing

"""
    rpt_put_attr!(st, name, attr, p::GamsParam{N}) -> st

Set one attribute (`"level"`, `"marginal"`, `"lower"`, `"upper"` or `"scale"`) of every record of a
variable or equation to `p` (a GAMS assignment `VAR.L(...) = ...` over the whole domain): a record
`p` has no entry for gets 0.0. A key with no record yet gets one, its other attributes at GAMS's
defaults for the symbol's type (`rpt_default`; refused for a type without confirmed defaults).
The records stay in GAMS's storage order.
"""
function rpt_put_attr!(st::ReportState, name::AbstractString, attr::AbstractString, p::GamsParam{N}) where {N}
    info = _rpt_target(st, name, (:variable, :equation), N)
    a = String(attr)
    a in RPT_ATTRS || throw(ArgumentError("attribute $attr: one of $(RPT_ATTRS)"))
    old = rpt_records(st, info.name)
    idx = Dict{NTuple{N,String},Int}(k => i for (i, k) in enumerate(old.keys))
    newkeys = [k for k in Base.keys(p.values) if !haskey(idx, k)]
    dflt = rpt_default(info)
    !isempty(newkeys) && dflt === nothing &&
        throw(ArgumentError("$(info.name) ($(info.type)): no confirmed default attributes for a new record"))
    keys = rpt_sort!(st, vcat(old.keys, newkeys))
    vals = Dict{String,Vector{Float64}}()
    svs = Dict{String,Vector{Reference.SpecialValue}}()
    for (j, c) in enumerate(RPT_ATTRS)
        vals[c] = Vector{Float64}(undef, length(keys))
        svs[c] = Vector{Reference.SpecialValue}(undef, length(keys))
        for (i, k) in enumerate(keys)
            if c == a
                x = get(p.values, k, nothing)
                vals[c][i], svs[c][i] = x === nothing ? (0.0, Reference.SV_NONE) : _sv_of(x)
            else
                o = get(idx, k, 0)
                vals[c][i], svs[c][i] = o == 0 ? (dflt[j], Reference.SV_NONE) : (old.values[c][o], old.special[c][o])
            end
        end
    end
    r = Reference.SymbolRecords{N}(info, keys, vals, svs, String[])
    return _rpt_store!(st, info, r)
end

"""
    rpt_clear!(st, name) -> st

`OPTION CLEAR=name`: the symbol keeps no record (a variable or equation: every attribute back to
its default, which a GDX file holds as no record).
"""
function rpt_clear!(st::ReportState, name::AbstractString)
    info = _rpt_info(st, name)
    info.kind == :alias && throw(ArgumentError("$(info.name) is an alias"))
    cols = Reference.VALUE_COLUMNS[info.kind]
    N = info.dimension
    r = Reference.SymbolRecords{N}(info, NTuple{N,String}[], Dict{String,Vector{Float64}}(c => Float64[] for c in cols),
                                   Dict{String,Vector{Reference.SpecialValue}}(c => Reference.SpecialValue[] for c in cols),
                                   String[])
    return _rpt_store!(st, info, r)
end

# --- the reports -------------------------------------------------------------------------------

"""
    RPT_STEPS

The translated report code, in the order GAMS runs it (rptmain.mod, then rptlite.rpt top to bottom;
docs/m16-plan.md, "The changes"): `(name, GAMS lines, function of a ReportState)`. Empty until
change 3: no report file is translated yet. Each change adds its line here.
"""
const RPT_STEPS = Tuple{String,String,Function}[]

"""
    run_reports!(st; steps=RPT_STEPS) -> st

Run the translated report code on the state `st`, step by step, in GAMS's order. With no step
translated yet (change 2) it changes nothing: layer 4 then lists every symbol GAMS's reports
change as not yet translated.
"""
function run_reports!(st::ReportState; steps=RPT_STEPS)
    for (_, _, f) in steps
        f(st)
    end
    return st
end
