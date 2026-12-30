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
# - the manifest entry: the same kind, type and dimension;
# - the value columns: every column of the symbol's kind (`TIMES.Reference.VALUE_COLUMNS`) and any
#   other column either side has, on each side that has records (`:column_missing_left`,
#   `:column_missing_right`, or `:column_missing` when both sides lack it; for a parameter
#   TIMES.Reference's `compare_symbol` checks it, for a variable or equation `_l4_columns!` does
#   the same);
# - the order of the records (m16-q13 (b), James, 26 Dec 2026; docs/m16-plan.md, gate criterion 1):
#   the records both sides have come in the same order. Every pair of records next to each other
#   in `final/` that the state has the other way round is a difference, `:order`, with the pair as
#   its example; and when the records are not in `final/`'s order, a symbol the report code wrote
#   whose records are not in the state's label order (`st.rank`, which `rpt_sort!` sorts by) has
#   one more. (Records in `final/`'s order but not in the label order are caught by the label
#   order check below, since `final/` is then against it.) There is no exception: a symbol
#   whose records come in another order fails (`:mismatch`) or is on the work list
#   (`:not_translated`).
#
# The label order itself is checked too, apart from the symbols: GAMS stores every symbol's
# records in its label order, so each pair of records next to each other in `final/` must be in
# increasing order of `st.rank` (GAMS's label table, then the labels it lacks, G71). A pair the
# other way round (`rank_against`) means `st.rank` is not GAMS's order and `rpt_sort!` would write
# some records in the wrong order: the report does not pass. Nor does it when a record of `final/`
# has a label the label order as built lacks (m16-q13 (b): no order is kept apart). "As built" is
# the order `postsolve_state` made, before the report code ran: GAMS's table, the labels ranked
# from the records and the harness's, the first `st.table + length(st.from_records)` ranks
# (`_ranked`). A label of the dump's label list (`uels.arrow`) that is in none of these
# (`gams_label_rank` step 4) and a label the report code adds (`rpt_label!`) both rank after them:
# neither is GAMS's order, so each counts as lacking too. The pairs of records with such a label are counted (`rank_unranked`) and the labels
# listed (`new_labels`: the labels of the records of `final/`, but `TJL_SOLVEINFO`'s, that the
# order as built lacks). GAMS's place for such a label is not known from the reference, so a run
# with one fails, even when its record is at its defaults and the symbol compares equal.

import Tables

"""
    Layer4Symbol

The result for one symbol: `status` (see `layer4`), the number of records in `postsolve/`
(`n_post`), in the state after the reports (`n_state`) and in `final/` (`n_final`), the number of
differences by kind (`counts`, named as TIMES.Reference names them, left being the state and right
`final/`: `:missing_left` a record only `final/` has, `:missing_right` a record only the state has;
`:value`, `:special`, `:text`, `:info`, `:alias`; `:column_missing_left`, `:column_missing_right`,
`:column_missing`: a value column one side, or both, lacks; `:order`: records in another order)
and a few examples.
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
end

"""
    Layer4Report

The result of [`layer4`](@ref): one `Layer4Symbol` per symbol of the state or of `final/`, in the
state's order (then the symbols of `final/` only); the labels of `final/` the state's label order
lacks (`new_labels`); the check of the state's label order against `final/` (`rank_pairs` pairs of
records next to each other, `rank_against` of them against `st.rank`, `rank_unranked` with a label
the order as built lacks, a few examples); where the label table came from (`label_source`), how many labels
it ranked (`table`, the harness's 11 included: when the table ends with them they rank after
`from_records`, last in the order as built, `gams_label_rank` step 3) and the labels ranked from
the records (`from_records`). A label of `postsolve/`'s `uels.arrow` that no record uses
(`gams_label_rank` step 4) is in neither count: it ranks after the order as built.
"""
struct Layer4Report
    state::String
    final::String
    rtol::Float64
    atol::Float64
    symbols::Vector{Layer4Symbol}
    new_labels::Vector{String}
    label_source::String
    table::Int
    from_records::Vector{String}
    rank_pairs::Int
    rank_against::Int
    rank_unranked::Int
    rank_examples::Vector{String}
end

"The symbols GAMS's reports change and TIMES.jl's report code does not write yet."
worklist(r::Layer4Report) = [s for s in r.symbols if s.status == :not_translated]
"The symbols the report code wrote and that differ from `final/`."
mismatches(r::Layer4Report) = [s for s in r.symbols if s.status == :mismatch]
"The symbols whose records come in another order than `final/`'s (`:order`; on the work list or mismatches)."
order_failures(r::Layer4Report) = [s for s in r.symbols if get(s.counts, :order, 0) > 0]
"""
Whether the records of `final/` are all in the state's label order and use no label it lacks
(`rank_against`, `rank_unranked`, `new_labels`; the head of src/report/layer4.jl).
"""
label_order_ok(r::Layer4Report) = r.rank_against == 0 && r.rank_unranked == 0 && isempty(r.new_labels)
"Gate criterion 1 on one run: nothing on the work list, no mismatch, and `label_order_ok`."
Reference.ispass(r::Layer4Report) = isempty(worklist(r)) && isempty(mismatches(r)) && label_order_ok(r)

function Base.show(io::IO, r::Layer4Report)
    n(s) = count(x -> x.status == s, r.symbols)
    print(io, "Layer4Report(", length(r.symbols), " symbols: ", n(:unchanged), " unchanged, ", n(:not_translated),
          " not yet translated, ", n(:pass), " pass, ", n(:mismatch), " mismatch, ", n(:harness), " harness; ",
          length(order_failures(r)), " with records in another order; label order: ", r.rank_against, " of ",
          r.rank_pairs, " pairs of final/ against it)")
end

"""
The symbols the reference harness adds after maindrv.mod, which GAMS's reports do not make
(reference/python/runfile.py, SOLVEINFO_BLOCK): only `TJL_SOLVEINFO`. Every other symbol, `TJL_`
or not, is compared.
"""
const HARNESS_SYMBOLS = ("TJL_SOLVEINFO",)

mutable struct _L4
    counts::Dict{Symbol,Int}
    examples::Vector{String}
    max::Int
end

function _l4add!(c::_L4, kind::Symbol, what)
    c.counts[kind] = get(c.counts, kind, 0) + 1
    length(c.examples) < c.max && push!(c.examples, string(what))
    return nothing
end

_l4key(k::Tuple) = isempty(k) ? "" : "(" * join(k, ",") * ")"
_l4val(v, s) = s == Reference.SV_NONE ? repr(v) : string(s)[4:end]

function _l4_merge!(c::_L4, sc)
    for (k, n) in sc.counts
        c.counts[k] = get(c.counts, k, 0) + n
    end
    for m in sc.examples
        length(c.examples) < c.max && push!(c.examples, string(m))
    end
    return nothing
end

function _l4_sets!(c::_L4, name, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}) where {N}
    _l4_merge!(c, Reference.compare_symbol(a, b; check_order=false, max_examples=c.max))
    ta = Dict(zip(a.keys, isempty(a.text) ? fill("", length(a.keys)) : a.text))
    tb = Dict(zip(b.keys, isempty(b.text) ? fill("", length(b.keys)) : b.text))
    for (k, t) in ta
        u = get(tb, k, nothing)
        (u === nothing || u == t) || _l4add!(c, :text, "$name$(_l4key(k)) text: $(repr(t)) vs $(repr(u))")
    end
    return nothing
end

# The value columns of a variable or equation, by the rule of TIMES.Reference's parameters
# (src/reference/compare.jl `_compare_columns!`): every column of the kind and any other either
# side has; a side with records that lacks one is a difference, `:column_missing_left` (the state)
# or `:column_missing_right` (`final/`), or `:column_missing` when both lack it. Returns the
# columns that can be compared.
function _l4_columns!(c::_L4, name, kind, a::Reference.SymbolRecords, b::Reference.SymbolRecords)
    cols = String[]
    for col in sort!(unique!(vcat(Reference.VALUE_COLUMNS[kind], collect(keys(a.values)), collect(keys(b.values)))))
        ha, hb = haskey(a.values, col), haskey(b.values, col)
        ea, eb = isempty(a.keys), isempty(b.keys)
        if (ha || ea) && (hb || eb)
            push!(cols, col)
        elseif !ha && !hb
            _l4add!(c, :column_missing, "$name [$col]: in neither")
        else
            _l4add!(c, ha ? :column_missing_right : :column_missing_left,
                    "$name [$col]: " * (ha ? "only in the state" : "only in final"))
        end
    end
    return cols
end

_l4_params!(c::_L4, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}, rtol, atol) where {N} =
    _l4_merge!(c, Reference.compare_symbol(a, b; rtol, atol, max_examples=c.max))

function _l4_attrs!(c::_L4, name, info, a::Reference.SymbolRecords{N}, b::Reference.SymbolRecords{N}, rtol,
                    atol) where {N}
    cols = _l4_columns!(c, name, info.kind, a, b)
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
            # a column that cannot be compared is counted once by _l4_columns!; a record a side
            # lacks is at the defaults and needs no column
            col in cols || continue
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

_l4_rank(st::ReportState, k::Tuple) = map(l -> get(st.rank, label_key(l), 0), k)

# A label's rank in the state's label order as built by `postsolve_state` (GAMS's table, then the
# labels ranked from the records, then the harness's: the first `st.table + length(st.from_records)`
# ranks), or 0 when that order lacks it: a label in none of them, including one of `uels.arrow`
# that no record uses (`gams_label_rank` step 4) and one the report code added (`rpt_label!`).
function _ranked(st::ReportState, x::AbstractString)
    r = get(st.rank, x, 0)
    return r <= st.table + length(st.from_records) ? r : 0
end

# The order of the records, as the head of this file describes. `a` the state, `b` final/.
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
            _l4add!(c, :order, "$name: final/ has $(_l4key(prev)) before $(_l4key(q)); the state has them the other way round")
        end
        prev = q
    end
    return nothing
end

# The state's label order against the records of one symbol of final/ (see the head of this file).
mutable struct _RankCheck
    pairs::Int
    against::Int
    unranked::Int
    examples::Vector{String}
    max::Int
end

function _rank_check!(rc::_RankCheck, st::ReportState, name, keys)
    for i in 2:length(keys)
        p, q = keys[i-1], keys[i]
        j = findfirst(t -> p[t] != q[t], 1:length(p))
        j === nothing && continue
        x, y = label_key(p[j]), label_key(q[j])
        x == y && continue
        rc.pairs += 1
        rx, ry = _ranked(st, x), _ranked(st, y)
        if rx == 0 || ry == 0
            rc.unranked += 1
        elseif rx > ry
            rc.against += 1
            length(rc.examples) < rc.max &&
                push!(rc.examples, "$name: final/ has $(_l4key(p)) before $(_l4key(q)); the state's label order has '$(q[j])' before '$(p[j])'")
        end
    end
    return nothing
end

"""
    layer4(st, finaldir; rtol=1e-6, atol=0.0, max_examples=5) -> Layer4Report

Compare the report state `st` (after `run_reports!`) with GAMS's end-of-run dump `finaldir`
(a reference's `final/`), symbol by symbol, and check the state's label order against the records
of `final/`, as the head of src/report/layer4.jl describes.
"""
function layer4(st::ReportState, finaldir::AbstractString; rtol::Real=1e-6, atol::Real=0.0, max_examples::Int=5)
    f = Reference.load_dump(finaldir)
    fnames = String[uppercase(string(e["name"])) for e in f.manifest["symbols"]]
    names = vcat(st.order, [n for n in fnames if !haskey(st.infos, n)])
    out = Layer4Symbol[]
    rc = _RankCheck(0, 0, 0, String[], max_examples)
    newused, seen = Dict{String,Int}(), Dict{String,Bool}()
    for u in names
        inS, inF = haskey(st.infos, u), haskey(f.symbols, u)
        info = inS ? st.infos[u] : f.symbols[u]
        written = u in st.written
        npost = inS ? info.records : 0
        if u in HARNESS_SYMBOLS
            nf = inF ? f.symbols[u].records : 0
            push!(out, Layer4Symbol(info.name, info.kind, :harness, npost, npost, nf, Dict{Symbol,Int}(), String[]))
            continue
        end
        c = _L4(Dict{Symbol,Int}(), String[], max_examples)
        nstate = inS && info.kind != :alias ? length(st.records[u]) : 0
        nfinal = inF ? f.symbols[u].records : 0
        b = inF && f.symbols[u].kind != :alias ? Reference.read_symbol(f, u) : nothing
        b === nothing || (_rank_check!(rc, st, info.name, b.keys); _scan_new!(newused, seen, st, b.keys))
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
        push!(out, Layer4Symbol(info.name, info.kind, status, npost, nstate, nfinal, c.counts, c.examples))
    end
    newl = _new_list(newused)
    return Layer4Report(st.source, String(finaldir), Float64(rtol), Float64(atol), out, newl, st.label_source,
                        st.table, copy(st.from_records), rc.pairs, rc.against, rc.unranked, rc.examples)
end

# The labels of records (`keys`) that the state's label order as built lacks (`_ranked`), added
# to `used` (label as written => the order it was first met). `seen` caches each spelling already
# looked at.
function _scan_new!(used::Dict{String,Int}, seen::Dict{String,Bool}, st::ReportState, keys)
    for k in keys, l in k
        get!(seen, l) do
            _ranked(st, label_key(l)) > 0 || get!(used, String(l), length(used) + 1)
            true
        end
    end
    return used
end

_new_list(used) = first.(sort!(collect(used); by=last))

"""
    order_proof(st, finaldir; max_examples=5) -> NamedTuple

The state's label order (`st.rank`: GAMS's label table, then the labels it lacks in the order of
their first use in `postsolve/`, then the harness's 11 when the table ends with them: the order as
built, G71; after it the labels of `uels.arrow` that no record uses, `gams_label_rank` step 4, and
any label the report code added) against the records of `finaldir` (a reference's `final/`),
which it is not taken from. `pairs`: the pairs of records next to each other in a symbol of one
index or more (but `TJL_SOLVEINFO`, `HARNESS_SYMBOLS`), at the first index where their labels differ; `against`: those `st.rank` has the
other way round; `unranked`: those with a label the order as built lacks (`_ranked`: GAMS's
table, the labels ranked from `postsolve/`'s records and the harness's; not a label of
`uels.arrow` that no record uses, nor one the report code added). `sorted`: the symbols whose
records `rpt_sort!` (the sort the report code writes with) leaves in `final/`'s order, of
`symbols`; `unsorted` names the others. `late_pairs`: the pairs with a label ranked from the
records, not the table (`st.from_records`), of which `late_against` are against `st.rank` (a
pair with a label the order lacks is counted in `unranked`, not here).
`new_labels`: the labels of the records of `finaldir` (but `TJL_SOLVEINFO`'s) that the order as
built lacks.
The label order holds on `finaldir` when `against` and `unranked` are 0 and `new_labels` is empty.
Read only: the state is not changed (`rpt_sort!` runs on a copy of its order).
"""
function order_proof(st::ReportState, finaldir::AbstractString; max_examples::Int=5)
    f = Reference.load_dump(finaldir)
    rc = _RankCheck(0, 0, 0, String[], max_examples)
    late = Set(label_key.(st.from_records))
    newused, seen = Dict{String,Int}(), Dict{String,Bool}()
    nlate = nlate_against = nsym = nsorted = 0
    unsorted = String[]
    probe = ReportState(st.source, copy(st.uels), copy(st.rank), st.table, st.from_records, st.label_source, st.infos,
                        st.order, st.records, Set{String}(), Dict{String,Any}(), st.switches, st.modelstat,
                        st.solvestat)
    for e in f.manifest["symbols"]
        u = uppercase(string(e["name"]))
        info = f.symbols[u]
        (info.kind == :alias || info.records == 0 || u in HARNESS_SYMBOLS) && continue
        ks = Reference.read_symbol(f, u).keys
        _scan_new!(newused, seen, st, ks)
        (info.dimension == 0 || info.records < 2) && continue
        nsym += 1
        _rank_check!(rc, st, info.name, ks)
        for i in 2:length(ks)
            p, q = ks[i-1], ks[i]
            j = findfirst(t -> p[t] != q[t], 1:length(p))
            j === nothing && continue
            x, y = label_key(p[j]), label_key(q[j])
            (x in late || y in late) || continue
            nlate += 1
            rx, ry = _ranked(st, x), _ranked(st, y)
            (rx > 0 && ry > 0 && rx > ry) && (nlate_against += 1)
        end
        rpt_sort!(probe, copy(ks)) == ks ? (nsorted += 1) : push!(unsorted, info.name)
    end
    return (symbols=nsym, sorted=nsorted, unsorted=unsorted, pairs=rc.pairs, against=rc.against,
            unranked=rc.unranked, late_pairs=nlate, late_against=nlate_against, table=st.table,
            from_records=length(st.from_records), new_labels=_new_list(newused), examples=rc.examples)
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
    println(io, "label order: ", r.rank_against, " of ", r.rank_pairs, " pairs of records of final/ against it, ",
            r.rank_unranked, " with a label it lacks (", r.table, " labels from the table ", repr(r.label_source),
            " (the harness's labels among them rank last when it ends with them), ", length(r.from_records),
            " from the records)")
    foreach(e -> println(io, "      ", e), r.rank_examples)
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
    cp = ReportState(st.source, copy(st.uels), copy(st.rank), st.table, st.from_records, st.label_source, st.infos,
                     st.order, copy(st.records), Set{String}(), Dict{String,Any}(), st.switches, st.modelstat,
                     st.solvestat)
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
