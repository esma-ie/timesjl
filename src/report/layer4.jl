# Layer 4 (M1.6 change 2: docs/m16-plan.md, "The changes", row 2, and gate criterion 1): TIMES.jl's
# report code run on GAMS's own solution, compared with GAMS's end-of-run dump. This file
# translates no GAMS code.
#
#   st = postsolve_state(refdir)      # <model>/<variant> of a reference: postsolve/ (rpt_state.jl)
#   run_reports!(st)                  # the translated report code (RPT_STEPS)
#   r = layer4(st, joinpath(refdir, "final"))
#   worklist(r)                       # what GAMS's reports change that TIMES.jl does not yet
#
# Every symbol of `final/` is compared with the state, and sorted by what the report code did:
#
# | status            | the report code      | the state and `final/` |
# | ----------------- | -------------------- | ---------------------- |
# | `:unchanged`      | did not write it     | equal                  |
# | `:not_translated` | did not write it     | differ: the work list  |
# | `:pass`           | wrote or cleared it  | equal                  |
# | `:mismatch`       | wrote or cleared it  | differ: a failure      |
# | `:harness`        | (not TIMES's)        | not compared           |
#
# `:harness` is a symbol the reference harness adds to the run file after maindrv.mod
# (`TJL_SOLVEINFO`, reference/python/runfile.py SOLVEINFO_BLOCK): it is set after the reports, so
# GAMS's reports do not make it. A symbol on one side only is `:not_translated` (only in `final/`) or
# `:mismatch` (only in the state). Gate criterion 1 holds when the work list is empty and nothing is
# `:mismatch`.
#
# Equal means, symbol by symbol (rtol, atol: |x - y| <= max(atol, rtol * max(|x|, |y|)), the rule
# of TIMES.Reference's layer 1 and of the gate scripts' `rel(...) <= 1e-6`; default rtol 1e-6,
# atol 0), records matched by their keys:
# - a set: the same members; the same element text;
# - a parameter: the same entries, an absent entry equal to 0 and not to EPS; values within the
#   tolerance;
# - a variable or equation: the same records, a missing record equal to one at GAMS's defaults for
#   the symbol's type (`rpt_default`; for a type without confirmed defaults a missing record is a
#   difference); level, marginal, lower, upper and scale within the tolerance;
# - special values (EPS, NA, UNDEF) equal exactly, and so do infinities;
# - an alias: the same set aliased;
# - the manifest entry: the same kind, type and dimension.
# The order of the records (every symbol of one index or more): GAMS stores a symbol's records in
# its own label order, which the dump does not hold (G68; `gams_label_rank`, `LabelOrder`). The
# report code sorts what it writes in the state's derived order (`rpt_sort!`), which is GAMS's
# wherever the records of `postsolve/` link two labels and may not be elsewhere. So:
# - `:order`, a failure, is counted only where the order can be trusted: a symbol the report code
#   wrote whose records are not in the state's own label order (`st.rank`; it was not sorted) and
#   not in `final/`'s order either, and
#   two records next to each other in `final/` that the state has the other way round where the
#   records of `postsolve/` fix the order of their labels (`label_relation` `:before` or `:after`:
#   the state, or `final/` against `postsolve/`, is out of GAMS's order);
# - every other pair of records next to each other in `final/` that the state has the other way
#   round is counted apart, as `order_free` (not a failure, not a difference): the records of
#   `postsolve/` do not fix the order of their labels, or a label is one the dump does not have.
# A symbol whose records are in the same order on both sides has no order difference of either
# kind. Labels: the labels of `final/` that the state does not have are listed (`new_labels`); no
# order is assumed for them.

import Tables

"""
    Layer4Symbol

The result for one symbol: `status` (see `layer4`), the number of records in `postsolve/`
(`n_post`), in the state after the reports (`n_state`) and in `final/` (`n_final`), the number of
differences by kind (`counts`, named as TIMES.Reference names them, left being the state and right
`final/`: `:missing_left` a record only `final/` has, `:missing_right` a record only the state has;
`:value`, `:special`, `:order`, `:text`, `:info`, `:alias`, `:columns`: a value column one
side lacks) and a few examples; apart from them, `order_free`: the pairs of records next to each
other in `final/` that the state has the other way round where the records of `postsolve/` do not
fix their order (not a difference; see `layer4`), with a few examples (`order_examples`).
"""
struct Layer4Symbol
    name::String
    kind::Symbol
    status::Symbol
    n_post::Int
    n_state::Int
    n_final::Int
    counts::Dict{Symbol,Int}
    examples::Vector{String}
    order_free::Int
    order_examples::Vector{String}
end

Layer4Symbol(name, kind, status, n_post, n_state, n_final, counts, examples) =
    Layer4Symbol(name, kind, status, n_post, n_state, n_final, counts, examples, 0, String[])

"""
    Layer4Report

The result of [`layer4`](@ref): one `Layer4Symbol` per symbol of the state or of `final/`, in the
state's order (then the symbols of `final/` only); the labels of `final/` the state lacks.
"""
struct Layer4Report
    state::String
    final::String
    rtol::Float64
    atol::Float64
    symbols::Vector{Layer4Symbol}
    new_labels::Vector{String}
end

"The symbols GAMS's reports change and TIMES.jl's report code does not write yet."
worklist(r::Layer4Report) = [s for s in r.symbols if s.status == :not_translated]
"The symbols the report code wrote and that differ from `final/`."
mismatches(r::Layer4Report) = [s for s in r.symbols if s.status == :mismatch]
"The symbols whose record order differs from `final/` only where `postsolve/` does not fix it (not a failure)."
order_free(r::Layer4Report) = [s for s in r.symbols if s.order_free > 0]
"Gate criterion 1 on one run: nothing on the work list and no mismatch."
Reference.ispass(r::Layer4Report) = isempty(worklist(r)) && isempty(mismatches(r))

function Base.show(io::IO, r::Layer4Report)
    n(s) = count(x -> x.status == s, r.symbols)
    print(io, "Layer4Report(", length(r.symbols), " symbols: ", n(:unchanged), " unchanged, ", n(:not_translated),
          " not yet translated, ", n(:pass), " pass, ", n(:mismatch), " mismatch, ", n(:harness), " harness; ",
          length(order_free(r)), " with an order postsolve/ does not fix)")
end

const HARNESS_PREFIX = "TJL_"

mutable struct _L4
    counts::Dict{Symbol,Int}
    examples::Vector{String}
    max::Int
    free::Int
    free_examples::Vector{String}
end
_L4(counts, examples, max) = _L4(counts, examples, max, 0, String[])

function _l4add!(c::_L4, kind::Symbol, what)
    c.counts[kind] = get(c.counts, kind, 0) + 1
    length(c.examples) < c.max && push!(c.examples, string(what))
    return nothing
end

_l4key(k::Tuple) = isempty(k) ? "" : "(" * join(k, ",") * ")"
_l4val(v, s) = s == Reference.SV_NONE ? repr(v) : string(s)[4:end]

function _l4_sets!(c::_L4, name, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}) where {N}
    sc = Reference.compare_symbol(a, b; check_order=false, max_examples=c.max)
    for (k, n) in sc.counts
        c.counts[k] = get(c.counts, k, 0) + n
    end
    for m in sc.examples
        length(c.examples) < c.max && push!(c.examples, string(m))
    end
    ta = Dict(zip(a.keys, isempty(a.text) ? fill("", length(a.keys)) : a.text))
    tb = Dict(zip(b.keys, isempty(b.text) ? fill("", length(b.keys)) : b.text))
    for (k, t) in ta
        u = get(tb, k, nothing)
        (u === nothing || u == t) || _l4add!(c, :text, "$name$(_l4key(k)) text: $(repr(t)) vs $(repr(u))")
    end
    return nothing
end

# A value column one side has and the other lacks is a difference (`:columns`), never skipped:
# TIMES.Reference compares only the columns both sides have (src/reference/compare.jl
# `_compare_numeric!`, `intersect`), so without this a missing `value` or `level` column would pass.
# The other columns are then compared as usual.
function _l4_columns!(c::_L4, name, kind, a::Reference.SymbolRecords, b::Reference.SymbolRecords)
    for col in Reference.VALUE_COLUMNS[kind]
        ha, hb = haskey(a.values, col), haskey(b.values, col)
        ha == hb || _l4add!(c, :columns, "$name [$col]: " * (ha ? "only in the state" : "only in final"))
    end
    return nothing
end

function _l4_params!(c::_L4, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}, rtol, atol) where {N}
    _l4_columns!(c, a.info.name, :parameter, a, b)
    sc = Reference.compare_symbol(a, b; rtol, atol, max_examples=c.max)
    for (k, n) in sc.counts
        c.counts[k] = get(c.counts, k, 0) + n
    end
    for m in sc.examples
        length(c.examples) < c.max && push!(c.examples, string(m))
    end
    return nothing
end

function _l4_attrs!(c::_L4, name, info, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}, rtol,
                    atol) where {N}
    _l4_columns!(c, name, info.kind, a, b)
    dflt = rpt_default(info)
    ia = Dict{NTuple{N,String},Int}(k => i for (i, k) in enumerate(a.keys))
    ib = Dict{NTuple{N,String},Int}(k => i for (i, k) in enumerate(b.keys))
    allkeys = vcat(a.keys, [k for k in b.keys if !haskey(ia, k)])
    getv(r, i, col, j) = i == 0 ? (dflt[j], Reference.SV_NONE) : (r.values[col][i], r.special[col][i])
    for k in allkeys
        i, j0 = get(ia, k, 0), get(ib, k, 0)
        if (i == 0 || j0 == 0) && dflt === nothing
            _l4add!(c, i == 0 ? :missing_left : :missing_right, "$name$(_l4key(k)) " *
                    (i == 0 ? "only in final" : "only in the state"))
            continue
        end
        for (j, col) in enumerate(RPT_ATTRS)
            # a column one side lacks is counted once by _l4_columns!; a record the side lacks is
            # at the defaults and needs no column
            ((i == 0 || haskey(a.values, col)) && (j0 == 0 || haskey(b.values, col))) || continue
            va, sa = getv(a, i, col, j)
            vb, sb = getv(b, j0, col, j)
            if sa != sb
                _l4add!(c, :special, "$name$(_l4key(k)) [$col]: $(_l4val(va, sa)) vs $(_l4val(vb, sb))")
            elseif sa == Reference.SV_NONE && !Reference._numeq(va, vb, rtol, atol)
                _l4add!(c, :value, "$name$(_l4key(k)) [$col]: $(repr(va)) vs $(repr(vb))")
            end
        end
    end
    return nothing
end

_l4_rank(st::ReportState, k::Tuple) = map(l -> get(st.rank, lowercase(l), 0), k)

# The order of the records, as the head of this file describes: `:order` where it can be trusted,
# `order_free` elsewhere. `a` the state, `b` final/.
function _l4_order!(c::_L4, st::ReportState, name, written::Bool, a::Reference.SymbolRecords{N},
                    b::Reference.SymbolRecords{N}) where {N}
    N == 0 && return nothing
    a.keys == b.keys && return nothing
    if written
        prev = nothing
        for k in a.keys
            rk = _l4_rank(st, k)
            if any(==(0), rk) || (prev !== nothing && !(prev < rk))
                _l4add!(c, :order, "$name$(_l4key(k)): the state's records are not in its label order")
                break
            end
            prev = rk
        end
    end
    ia = Dict{NTuple{N,String},Int}(k => i for (i, k) in enumerate(a.keys))
    prev = nothing
    for q in b.keys
        haskey(ia, q) || continue
        if prev !== nothing && ia[prev] > ia[q]
            j = findfirst(i -> lowercase(prev[i]) != lowercase(q[i]), 1:N)
            rel = label_relation(st, prev[j], q[j])
            if rel == :before
                _l4add!(c, :order, "$name: final/ has $(_l4key(prev)) before $(_l4key(q)), as the records of " *
                        "postsolve/ fix it ('$(prev[j])' before '$(q[j])'); the state has them the other way round")
            elseif rel == :after
                _l4add!(c, :order, "$name: final/ has $(_l4key(prev)) before $(_l4key(q)), but the records of " *
                        "postsolve/ put '$(q[j])' before '$(prev[j])'")
            else
                c.free += 1
                length(c.free_examples) < c.max && push!(c.free_examples,
                    "$name: final/ has $(_l4key(prev)) before $(_l4key(q)); postsolve/ does not fix " *
                    "'$(prev[j])' against '$(q[j])'")
            end
        end
        prev = q
    end
    return nothing
end

"""
    layer4(st, finaldir; rtol=1e-6, atol=0.0, max_examples=5) -> Layer4Report

Compare the report state `st` (after `run_reports!`) with GAMS's end-of-run dump `finaldir`
(a reference's `final/`), symbol by symbol, as the head of src/report/layer4.jl describes.
"""
function layer4(st::ReportState, finaldir::AbstractString; rtol::Real=1e-6, atol::Real=0.0, max_examples::Int=5)
    f = Reference.load_dump(finaldir)
    fnames = String[uppercase(string(e["name"])) for e in f.manifest["symbols"]]
    names = vcat(st.order, [n for n in fnames if !haskey(st.infos, n)])
    out = Layer4Symbol[]
    for u in names
        inS, inF = haskey(st.infos, u), haskey(f.symbols, u)
        info = inS ? st.infos[u] : f.symbols[u]
        written = u in st.written
        npost = inS ? info.records : 0
        if startswith(u, HARNESS_PREFIX)
            nf = inF ? f.symbols[u].records : 0
            push!(out, Layer4Symbol(info.name, info.kind, :harness, npost, npost, nf, Dict{Symbol,Int}(), String[]))
            continue
        end
        c = _L4(Dict{Symbol,Int}(), String[], max_examples)
        nstate = inS && info.kind != :alias ? length(st.records[u]) : 0
        nfinal = inF ? f.symbols[u].records : 0
        if !inF
            _l4add!(c, :missing_right, "$(info.name): not in final/")
            push!(out, Layer4Symbol(info.name, info.kind, :mismatch, npost, nstate, 0, c.counts, c.examples))
            continue
        elseif !inS
            _l4add!(c, :missing_left, "$(info.name): only in final/")
            push!(out, Layer4Symbol(info.name, info.kind, :not_translated, 0, 0, nfinal, c.counts, c.examples))
            continue
        end
        fi = f.symbols[u]
        if (info.kind, info.type, info.dimension) != (fi.kind, fi.type, fi.dimension)
            _l4add!(c, :info, "$(info.name): $((info.kind, info.type, info.dimension)) vs $((fi.kind, fi.type, fi.dimension))")
        elseif info.kind == :alias
            uppercase(something(info.alias_with, "")) == uppercase(something(fi.alias_with, "")) ||
                _l4add!(c, :alias, "$(info.name): alias of $(info.alias_with) vs $(fi.alias_with)")
        else
            a = st.records[u]
            b = Reference.read_symbol(f, u)
            if info.kind == :set
                _l4_sets!(c, info.name, a, b)
            elseif info.kind == :parameter
                _l4_params!(c, a, b, Float64(rtol), Float64(atol))
            else
                _l4_attrs!(c, info.name, info, a, b, Float64(rtol), Float64(atol))
            end
            _l4_order!(c, st, info.name, written, a, b)
        end
        same = isempty(c.counts)
        status = written ? (same ? :pass : :mismatch) : (same ? :unchanged : :not_translated)
        push!(out, Layer4Symbol(info.name, info.kind, status, npost, nstate, nfinal, c.counts, c.examples, c.free,
                                c.free_examples))
    end
    have = Set(lowercase.(st.uels))
    newl = [l for l in f.uels if !(lowercase(l) in have)]
    return Layer4Report(st.source, String(finaldir), Float64(rtol), Float64(atol), out, newl)
end

"""
    order_proof(st, finaldir; max_examples=5) -> NamedTuple

How far the state's label order (`st.rank`, derived from `postsolve/`) gives GAMS's record order
of `final/`, which it is not derived from: for each symbol of `final/` with one index or more,
each pair of records next to each other (GAMS's order), at the first index where their labels
differ. A pair is `agree` when `st.rank` has its labels in `final/`'s order (the report code, which
sorts by `st.rank`, would write the pair as GAMS does) and `free` when it has them the other way
round although `postsolve/` does not fix them (layer 4 would list it as `order_free`);
`contradicted` when the records of `postsolve/` put them the other way round (a pair `final/`
shows GAMS's order to be the opposite of a known pair: that would make the known pairs wrong, and
layer 4's `:order` untrustworthy); `new_label` when a label is one `postsolve/` does not have.
`symbols_free` names the symbols with a `free` pair, with their count. Read only.
"""
function order_proof(st::ReportState, finaldir::AbstractString; max_examples::Int=5)
    f = Reference.load_dump(finaldir)
    npairs = nagree = nfree = ncontra = nnew = nsym = 0
    free_by = Dict{String,Int}()
    examples = String[]
    cache = Dict{Tuple{String,String},Symbol}()
    for e in f.manifest["symbols"]
        u = uppercase(string(e["name"]))
        info = f.symbols[u]
        (info.kind == :alias || info.dimension == 0 || info.records < 2) && continue
        nsym += 1
        ks = Reference.read_symbol(f, u).keys
        for i in 2:length(ks)
            p, q = ks[i-1], ks[i]
            j = findfirst(t -> lowercase(p[t]) != lowercase(q[t]), 1:length(p))
            j === nothing && continue
            npairs += 1
            x, y = lowercase(p[j]), lowercase(q[j])
            rx, ry = get(st.rank, x, 0), get(st.rank, y, 0)
            if rx == 0 || ry == 0 || !haskey(st.known.pos, x) || !haskey(st.known.pos, y)
                nnew += 1
            elseif rx < ry
                nagree += 1
            else
                rel = get!(() -> label_relation(st, x, y), cache, (x, y))
                rel == :before && error("the derived label order disagrees with a pair postsolve/ fixes: '$x', '$y'")
                if rel == :after
                    ncontra += 1
                    length(examples) < max_examples &&
                        push!(examples, "$(info.name): final/ has '$(p[j])' before '$(q[j])'; postsolve/'s records the other way round")
                else
                    nfree += 1
                    free_by[info.name] = get(free_by, info.name, 0) + 1
                end
            end
        end
    end
    return (symbols=nsym, pairs=npairs, agree=nagree, free=nfree, contradicted=ncontra, new_label=nnew,
            symbols_free=sort!(collect(free_by)), examples=examples)
end

"""
    worklist_table(r; examples=false) -> String

The work list of a layer 4 report as text: one line per symbol not yet translated (name, kind,
records in `postsolve/` and in `final/`, the differences by kind), then the mismatches.
"""
function worklist_table(r::Layer4Report; examples::Bool=false)
    io = IOBuffer()
    line(s) = println(io, rpad(s.name, 18), " ", rpad(string(s.kind), 10), " ", lpad(s.n_post, 6), " -> ",
                      lpad(s.n_final, 6), "  ", join(("$k=$v" for (k, v) in sort!(collect(s.counts))), " "))
    wl = worklist(r)
    println(io, "not yet translated: ", length(wl), " symbols (name, kind, records in postsolve/ -> final/, differences)")
    for s in wl
        line(s)
        examples && foreach(e -> println(io, "      ", e), s.examples)
    end
    mm = mismatches(r)
    println(io, "mismatch: ", length(mm), " symbols")
    for s in mm
        line(s)
        foreach(e -> println(io, "      ", e), s.examples)
    end
    of = order_free(r)
    println(io, "record order not fixed by postsolve/ (not a failure): ", length(of), " symbols")
    for s in of
        println(io, rpad(s.name, 18), " ", rpad(string(s.kind), 10), " ", s.order_free, " pairs of records next to each other in final/")
        foreach(e -> println(io, "      ", e), s.order_examples)
    end
    return String(take!(io))
end

# --- the state read back against its dump --------------------------------------------------------

"""
    state_roundtrip(st, dir) -> Vector{String}

Check that the state `st`, loaded from the dump folder `dir` and not written since, holds that dump
without loss: a list of what differs (empty when nothing does). Two checks, both exact (values
compared bit for bit, `-0.0` included):

1. Against the dump's files read directly (Arrow.jl, not TIMES.Reference): every symbol of the
   manifest, with its kind, type, dimension, domain, description, alias and number of records; for
   each record its labels in the file's order, every value column and its special-value code, a
   set's element text; and the label list.
2. Through the functions the report code uses: every set read with `rpt_set` and `rpt_text`, every
   parameter with `rpt_param`, every attribute of every variable and equation with `rpt_attr`, and
   written back with `rpt_put!` and `rpt_put_attr!` (in a copy of the state), gives the same
   records in the same order. One difference is GAMS's own and is not reported: a scalar parameter
   whose value is a plain 0 (a GDX file writes it; `rpt_param` reads it as absent, which is the
   same value) is written back as no record; their names are returned in the second value of
   `state_roundtrip_detail`.
"""
state_roundtrip(st::ReportState, dir::AbstractString) = first(state_roundtrip_detail(st, dir))

"""
    state_roundtrip_detail(st, dir) -> (diffs, plain_zero_scalars, counts)

`state_roundtrip` with the names of the plain-zero scalars it set aside and the counts of what it
checked (`symbols`, `records`, `values`).
"""
function state_roundtrip_detail(st::ReportState, dir::AbstractString)
    bad = String[]
    chk(ok, what) = (ok || push!(bad, what); ok)
    same(x::Vector{Float64}, y::Vector{Float64}) = length(x) == length(y) && all(i -> x[i] === y[i], eachindex(x))
    man = JSON.parsefile(joinpath(dir, "manifest.json"); dicttype=Dict{String,Any})
    nsym = nrec = nval = 0
    # 1. the files themselves
    ut = Arrow.Table(joinpath(dir, man["uels"]))
    chk(st.uels == String[string(x) for x in Tables.getcolumn(ut, :uel)], "uels")
    chk(st.order == String[uppercase(string(e["name"])) for e in man["symbols"]], "symbol order")
    for e in man["symbols"]
        u = uppercase(string(e["name"]))
        info = st.infos[u]
        nsym += 1
        dom = String[string(x) for x in get(e, "domain", Any[])]
        aw = get(e, "alias_with", nothing)
        chk(info.name == string(e["name"]) && string(info.kind) == string(e["kind"]) &&
            info.type == (get(e, "type", nothing) === nothing ? "" : string(e["type"])) &&
            info.dimension == Int(get(e, "dimension", 0)) && info.domain == dom &&
            info.description == (get(e, "description", nothing) === nothing ? "" : string(e["description"])) &&
            info.records == Int(get(e, "records", 0)) &&
            info.alias_with == (aw === nothing ? nothing : string(aw)), "$u: manifest entry")
        info.kind == :alias && (chk(!haskey(st.records, u), "$u: an alias with records"); continue)
        r = st.records[u]
        N = info.dimension
        file = get(e, "file", nothing)
        if file === nothing
            chk(isempty(r.keys) && Int(get(e, "records", 0)) == 0, "$u: records without a file")
            continue
        end
        t = Arrow.Table(joinpath(dir, string(file)))
        cn = Tables.columnnames(t)
        n = length(Tables.getcolumn(t, cn[1]))
        chk(length(r.keys) == n == info.records, "$u: number of records")
        nrec += n
        for i in 1:N
            col = Tables.getcolumn(t, Symbol("d", i))
            chk(all(j -> r.keys[j][i] == string(col[j]), 1:min(n, length(r.keys))), "$u: labels of index $i")
        end
        vcols = Reference.VALUE_COLUMNS[info.kind]
        chk(Set(keys(r.values)) == Set(c for c in vcols if Symbol(c) in cn), "$u: value columns")
        for c in vcols
            Symbol(c) in cn || continue
            v = Float64[Float64(x) for x in Tables.getcolumn(t, Symbol(c))]
            chk(same(r.values[c], v), "$u: $c")
            nval += n
            svc = Symbol(c, "__sv")
            sv = svc in cn ? Int8[Int8(x) for x in Tables.getcolumn(t, svc)] : zeros(Int8, n)
            chk(Int8.(r.special[c]) == sv, "$u: $c special values")
        end
        if info.kind == :set && :element_text in cn
            chk(r.text == String[string(x) for x in Tables.getcolumn(t, :element_text)], "$u: element text")
        end
    end
    # 2. through the report code's functions, written back into a copy
    cp = ReportState(st.source, copy(st.uels), copy(st.rank), st.known, st.infos, st.order, copy(st.records), Set{String}(),
                     Dict{String,Any}(), st.switches, st.modelstat, st.solvestat)
    zeros0 = String[]
    for u in st.order
        info = st.infos[u]
        info.kind == :alias && continue
        r0 = st.records[u]
        if info.kind == :set
            rpt_put!(cp, u, rpt_set(cp, u); text=isempty(r0.text) ? nothing : rpt_text(cp, u))
        elseif info.kind == :parameter
            rpt_put!(cp, u, rpt_param(cp, u))
        else
            for a in RPT_ATTRS
                haskey(r0.values, a) && rpt_put_attr!(cp, u, a, rpt_attr(cp, u, a))
            end
        end
        r1 = cp.records[u]
        if info.kind == :parameter && info.dimension == 0 && length(r0.keys) == 1 && isempty(r1.keys) &&
           r0.values["value"][1] === 0.0 && r0.special["value"][1] == Reference.SV_NONE
            push!(zeros0, info.name)
            continue
        end
        chk(r1.keys == r0.keys, "$u: keys or their order through the report functions")
        r1.keys == r0.keys || continue
        for (c, v) in r0.values
            chk(haskey(r1.values, c) && same(r1.values[c], v) && r1.special[c] == r0.special[c],
                "$u: $c through the report functions")
        end
        info.kind == :set && chk((isempty(r0.text) ? fill("", length(r0.keys)) : r0.text) ==
                                 (isempty(r1.text) ? fill("", length(r1.keys)) : r1.text), "$u: element text through rpt_text")
    end
    chk(cp.uels == st.uels, "labels added by the round trip")
    return bad, zeros0, (symbols=nsym, records=nrec, values=nval)
end
