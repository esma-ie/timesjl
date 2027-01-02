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
    ReportState

Every symbol of a GAMS dump, held without loss, for the report code to read and write (M1.6
change 2). Load one with [`postsolve_state`](@ref)`(refdir)`, or [`ReportState`](@ref)`(dir;
labels)` with a label table of your own.

- `records[NAME]`: the records of each set, parameter, variable and equation as the dump has them
  (`TIMES.Reference.SymbolRecords`: keys in GAMS order, every value column with its special-value
  code, a set's element text). Aliases have no records: they are read through their target.
- `infos[NAME]`, `order`: each symbol's manifest entry (kind, type, dimension, domain, alias), in
  the dump's order. Names are upper case; lookups are case-insensitive, as in GAMS.
- `uels`: the dump's label list (`uels.arrow`), and after it any label the reports use for the
  first time.
- `rank`: GAMS's label order (`label_key` => rank; m16-q13 (b), G71): the order of the label table
  `labels` (a reference's pre-solve GDX file, `postsolve_state`), then the labels the table lacks
  in the order the records first use them, then the harness's labels (`gams_label_rank`): the
  order as built. After it come the labels of `uels` in none of these (`gams_label_rank` step 4),
  then any label the report code uses that `rank` lacks (`rpt_label!`); layer 4 counts neither as
  GAMS's order. The report code sorts the records it writes in this order (`rpt_sort!`), and
  layer 4 fails a symbol whose records come in another order than `final/`'s (`:order`).
- `table`: the number of labels ranked from the label table (the harness's included); `from_records`:
  the labels ranked from the records, not in the table (on the ten core runs of 26 Dec 2026, the
  84 labels of the report files, G71). The first `table + length(from_records)` ranks are the
  order as built, GAMS's (layer 4's `_ranked`); a label of the dump's label list in neither
  (`gams_label_rank` step 4) and a label the report code adds rank after it. `label_source`: where
  the table came from (a GDX file's path, or a note).
- `written`: the symbols the report code has written or cleared. Layer 4 tells a symbol the reports
  have not translated yet (not written, different in `final/`) from a translated one that differs.
- `modelstat`, `solvestat`: the solve's attributes, which a GDX file does not hold (NaN if unknown).
- `switches`: the run file's `\$SET` values, upper-case names.
"""
mutable struct ReportState
    source::String
    uels::Vector{String}
    rank::Dict{String,Int}
    table::Int
    from_records::Vector{String}
    label_source::String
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
    ReportState(dir; labels, label_source="", switches=Dict(), modelstat=NaN, solvestat=NaN) -> ReportState

Read every symbol of the dump folder `dir` (Arrow format v1, `reference/python/gdx2arrow.py`;
docs/arrow-v1.md) into a [`ReportState`](@ref). `labels` is GAMS's label table for the run
(`gdx_label_table` of its pre-solve GDX file; `postsolve_state` reads it), which the dump does not
hold: the state's label order starts with it (`gams_label_rank`). It has no default: a state
without GAMS's table orders every label by its first use in the records, which is GAMS's order only
where the records happen to agree with it, so `labels=String[]` must be asked for (synthetic dumps,
tests).
"""
function ReportState(dir::AbstractString; labels::AbstractVector{<:AbstractString}, label_source::AbstractString="",
                     switches::AbstractDict=Dict{String,String}(), modelstat::Real=NaN, solvestat::Real=NaN)
    d = Reference.load_dump(dir)
    order = String[uppercase(string(e["name"])) for e in d.manifest["symbols"]]
    infos = Dict{String,Reference.SymbolInfo}(k => d.symbols[k] for k in order)
    records = Dict{String,Any}()
    for k in order
        infos[k].kind == :alias && continue
        records[k] = Reference.read_symbol(d, k)
    end
    uels = copy(d.uels)
    rank, from, unused = gams_label_rank(labels, uels, (records[k] for k in order if haskey(records, k)))
    sw = Dict{String,String}(uppercase(String(k)) => String(v) for (k, v) in switches)
    # `table`: the labels ranked from the table and the harness's (steps 1 and 3); with `from` they
    # are the order as built (layer 4's `_ranked`); `unused` (step 4) ranks after it
    return ReportState(String(dir), uels, rank, length(rank) - length(from) - length(unused), from, String(label_source), infos,
                       order, records, Set{String}(), Dict{String,Any}(), sw, Float64(modelstat), Float64(solvestat))
end

"""
    label_key(label) -> String

A label as the state's label order (`ReportState.rank`) keys it: lower case, since GAMS ignores
case in labels; a label that is not valid UTF-8 (rptlite.rpt L53 compiles the byte 0xA4 into the
label `'¤'`) is kept as it is.
"""
label_key(l::AbstractString) = isvalid(l) ? lowercase(l) : String(l)

"""
The labels of the reference harness's block after maindrv.mod (`TJL_SOLVEINFO`'s,
reference/python/runfile.py L59-69, SOLVEINFO_BLOCK), in the order it compiles them.
"""
const HARNESS_LABELS = ("modelstat", "solvestat", "objval", "numequ", "numvar", "numnz", "resgen", "resusd",
                        "etsolve", "etsolver", "iterusd")

"""
    gams_label_rank(table, uels, records) -> (rank, from_records, unused)

GAMS's label order (m16-q13 (b), James, 26 Dec 2026; G71), as label => rank (`label_key`):

1. the labels of `table`, the label table of the reference's pre-solve GDX file
   (`raw/tjl_presolve.gdx`, read with `gdx_label_table`), in its order, but for the harness's
   labels (`HARNESS_LABELS`) when they end the table;
2. then every other label of the records, in the order the records first use them: each
   `SymbolRecords` of `records` in the dump's order, its records in order, each key's labels first
   index first; these labels are returned, in that order, as `from_records`;
3. then the harness's labels set aside in 1, in their order: the last labels of the order as built
   (steps 1 to 3), which is GAMS's order as m16-q13 (b) states it;
4. then any label of `uels` (the dump's label list) not yet ranked, in its order, returned as
   `unused`, NOT in `from_records`. Such a label is in neither GAMS's table nor any record of
   `postsolve/`, and the list's order is gams.transfer's, not GAMS's (G55), so GAMS's place for it
   is not known: it ranks after the order as built, like a label the report code adds
   (`rpt_label!`), and a record of `final/` that carries it fails layer 4 (`_ranked`; B1 of
   the fifth second reading, 27 Dec 2026). It is ranked at all only so that `rpt_sort!` (through
   `rpt_label!`) finds it and `st.uels` gets no second copy of it. On the ten core runs there is
   none (26 Dec 2026: the labels after the table were exactly the 84 the records use).

Why (G71; the ten core runs, 26 Dec 2026). The pre-solve run is the solve run's run file with
`\$SET SOLVE_NOW NO`: both compile the same files through solve.mod (maindrv.mod L113), where L114
`\$IF %SOLVE_NOW% == NO \$GOTO SKIPTOEND` skips the reports (L119-130) at compile time. So the
pre-solve table has the solve run's labels in the solve run's order: no two records in a row of
`postsolve/` or `final/` put two of them the other way round. The solve run then compiles the
report files (rptmain.mod, maindrv.mod L120), which add 84 labels (`var_act`, ..., `none`, `+`, `-`, the
byte 0xA4), and after them the harness's block after maindrv.mod, whose 11 labels the pre-solve
run, which compiles no report file, enters right after the model's. So GAMS's order has the 84
labels after every label of the table but the harness's, and the harness's last. Among the 84, the
order of first use in `postsolve/`'s records is the same on every core run and is GAMS's on the
runs where the solve run's own table was seen (G71). A label of none of these (one the report code
makes) is placed last when the report code first uses it (`rpt_label!`).
"""
function gams_label_rank(table, uels, records)
    keys_t = [label_key(u) for u in table]
    nh = length(HARNESS_LABELS)
    tail = length(keys_t) >= nh && Tuple(keys_t[end-nh+1:end]) == HARNESS_LABELS
    rank = Dict{String,Int}()
    for x in (tail ? keys_t[1:end-nh] : keys_t)
        get!(rank, x, length(rank) + 1)
    end
    from = String[]
    seen = Dict{String,Bool}()      # the labels' own spelling, to skip `label_key` on a repeat
    harness = tail ? Set(HARNESS_LABELS) : Set{String}()
    for r in records, k in r.keys, l in k
        get!(seen, l) do
            x = label_key(l)
            (haskey(rank, x) || x in harness) || (rank[x] = length(rank) + 1; push!(from, String(l)))
            true
        end
    end
    tail && foreach(x -> get!(rank, x, length(rank) + 1), HARNESS_LABELS)
    unused = String[]               # step 4: past the order as built, never in `from`
    for u in uels
        x = label_key(u)
        haskey(rank, x) || (rank[x] = length(rank) + 1; push!(unused, String(u)))
    end
    return rank, from, unused
end

"""
    postsolve_run(refdir) -> (name, run) or nothing

The run of a reference folder (`<model>/<variant>`, reference/python/make_reference.py) that wrote
`postsolve/`: the run of the manifest whose command has `--TJL_POSTSOLVE=1` (harness 0.3.10;
reference/README.md, "The solution before the reports, and the Veda files (M1.6)").
"""
function postsolve_run(refdir::AbstractString)
    man = JSON.parsefile(joinpath(refdir, "manifest.json"); dicttype=Dict{String,Any})
    hits = [(n, r) for (n, r) in get(man, "runs", Dict{String,Any}())
            if any(==("--TJL_POSTSOLVE=1"), string.(get(r, "command", Any[])))]
    length(hits) > 1 && throw(ArgumentError("$refdir: more than one run wrote postsolve/: $(first.(hits))"))
    return isempty(hits) ? nothing : only(hits)
end

"""
    postsolve_state(refdir; labels=nothing) -> ReportState

The state the reports start from in a GAMS reference run: `<refdir>/postsolve/`, with the model
status and solve status of the run that wrote it (its `solveinfo` in the manifest), the `\$SET`
values of that run's run file (`raw/tjl_<run>.run`, when the reference kept it), and GAMS's label
order: the label table of `raw/tjl_presolve.gdx` (`gdx_label_table`, which needs GAMS's GDX
library; m16-q13 (b), G71), unless `labels` gives a table. A reference without that GDX file, or a
machine without GAMS, is refused: the record order could not be checked. A reference with no
`postsolve/` (a stepped, staged, MACRO or BENCOST run; the manifest's `postsolve_skipped`) is
refused with the reason.
"""
function postsolve_state(refdir::AbstractString; labels=nothing)
    dir = joinpath(refdir, "postsolve")
    if !isdir(dir)
        man = isfile(joinpath(refdir, "manifest.json")) ? JSON.parsefile(joinpath(refdir, "manifest.json")) : Dict()
        why = get(man, "postsolve_skipped", nothing)
        throw(ArgumentError("$refdir has no postsolve/" * (why === nothing ? "" : " (postsolve_skipped: $why)")))
    end
    src = "labels given"
    if labels === nothing
        gdx = joinpath(refdir, "raw", "tjl_presolve.gdx")
        isfile(gdx) || throw(ArgumentError("$refdir has no raw/tjl_presolve.gdx: GAMS's label order (its label " *
                                           "table) is not known, so layer 4 cannot check the record order"))
        labels = gdx_label_table(gdx)
        src = gdx
    end
    run = postsolve_run(refdir)
    info = run === nothing ? Dict{String,Any}() : get(run[2], "solveinfo", Dict{String,Any}())
    runfile = run === nothing ? "" : joinpath(refdir, "raw", "tjl_" * run[1] * ".run")
    sw = isfile(runfile) ? run_switches(runfile) : Dict{String,String}()
    return ReportState(dir; labels, label_source=src, switches=sw, modelstat=Float64(get(info, "modelstat", NaN)),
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

# --- NA, the marginals of a mixed-integer run (M1.6 change 24) ---
#
# GAMS 54 sets every marginal of a MIP to NA, and a report made from a marginal is NA with it
# (docs/m16-plan.md, "Change 24, part 1"). The report code carries NA as a Float64: a NaN with a mark of
# its own in the low bits. The arithmetic of `GNum` and of Float64 keeps it: NA plus, minus, times or
# over a value or EPS is NA, and an exact zero (an absent factor) times NA is an exact zero, as GAMS has
# it for a marginal times an absent parameter. Nothing in src/model/gams_data.jl is changed for it.
#
# What the arithmetic does not give, and the report code writes out where it is needed:
# - the maximum and the minimum: `rpt_gmax`, `rpt_gmin` (`gmax` and `gmin` ignore a NaN);
# - NA times an absent factor where GAMS has NA: two parameters (cost_ann.rpt L148, L160), and a product
#   in which a factor after the absent one has a special entry anywhere (G136; cost_ann.rpt L136);
# - `$(NOT x)`, which holds for NA (rptmisc.rpt L31).
# A `$x` needs nothing: NA has an entry, and `iszero` is false for it. Powers (`gpow`, `gpower`) do not follow
# GAMS for NA: a base or an exponent that is NA can give a plain NaN, a number or a stop. No report line translated
# so far has an NA in a power.
#
# A NaN that Julia makes itself (INF-INF, 0*INF) has no such mark and is never written as NA: it stays a NaN
# without a code, which layer 4 reports as a difference.

const RPT_NA = reinterpret(Float64, 0x7ff80000000007a2)

"Whether a value of the report code is GAMS's NA (`RPT_NA`, also after arithmetic), not another NaN."
rpt_isna(x::Float64) = isnan(x) && (reinterpret(UInt64, x) & 0xffffffff) == 0x7a2
rpt_isna(x::GNum) = rpt_isna(x.v)

"GAMS's `MAX` (and `SMAX`, term by term) where an argument can be NA: NA if one is, else `gmax`."
rpt_gmax(a::GNum, b::GNum) = rpt_isna(a) ? a : rpt_isna(b) ? b : gmax(a, b)
"GAMS's `MIN` (and `SMIN`) where an argument can be NA, as `rpt_gmax`. For rptmisc.rpt L194-279 (M1.6 change 14)."
rpt_gmin(a::GNum, b::GNum) = rpt_isna(a) ? a : rpt_isna(b) ? b : gmin(a, b)

"""
    RPT_NA_PARAMS

The parameters the reports make from marginals: these may hold NA, and `rpt_param` reads it (also under the
prefix S). In every other parameter, and in a level or a bound, an NA is refused, as UNDEF is everywhere.
The list holds the names that the files of the standard report (rptlite.rpt and what it includes) fill from a
marginal, directly or through another name of the list, and keep for a later statement. Ahead of their change:
- change 11: REG_ACOST for its item 'IRE' (cost_ann.rpt L195), CST_PVP for its item 'IRE' (L182);
- change 14: PAR_UCRTP (rptmisc.rpt L157-158), VDA_EMCB (L223), PAR_RTCS (L238), PAR_NCAPR (L241-265).
F_INOUTS is not here: it holds flows, and an NA only between L139 and L141 of rptmisc.rpt, inside `rptmisc_valflo!`.
The other names left out: docs/m16-plan.md, "Change 24, part 2".
"""
const RPT_NA_PARAMS = Set(["PAR_FLOM", "PAR_IREM", "PAR_IPRIC", "PAR_XPRI", "PRC_YMAX", "REG_IREC", "CST_IREC", "REG_ACOST",
                           "PAR_ACTM", "PAR_CAPM", "PAR_NCAPM", "PAR_COMPRDM", "PAR_COMNETM", "PAR_COMBALEM", "PAR_PEAKM",
                           "VAL_FLO", "PAR_CUMFLOM", "PAR_UCRTP", "PAR_UCMRK", "PAR_UCSM", "PAR_RTUS", "PAR_URTS",
                           "CST_PVP", "VDA_EMCB", "PAR_RTCS", "PAR_NCAPR"])

_na_read(name::AbstractString, col::AbstractString) =
    col == "marginal" || (col == "value" && (n = uppercase(name); n in RPT_NA_PARAMS || (startswith(n, 'S') && chop(n; head=1, tail=0) in RPT_NA_PARAMS)))

# A GamsParam from one value column, with GamsParam's semantics: EPS present as 0.0, a plain 0
# absent; NA as RPT_NA in a marginal and in RPT_NA_PARAMS, refused elsewhere; UNDEF refused.
function _column_param(name::String, r::Reference.SymbolRecords{N}, col::String) where {N}
    v = r.values[col]
    sv = r.special[col]
    vals = Dict{NTuple{N,String},Float64}()
    na = _na_read(name, col)
    for (i, k) in enumerate(r.keys)
        s = sv[i]
        if s == Reference.SV_UNDEF || (s == Reference.SV_NA && !na)
            throw(ArgumentError("$name$(k) is $(s); a report cannot read " *
                                (na ? "UNDEF" : "NA or UNDEF") * " as a number"))
        end
        s != Reference.SV_EPS && v[i] == 0.0 && s != Reference.SV_NA && continue
        vals[k] = s == Reference.SV_EPS ? 0.0 : s == Reference.SV_NA ? RPT_NA : v[i]
    end
    return GamsParam{N}(name, copy(r.keys), vals)
end

"""
    rpt_param(st, name) -> GamsParam{N}

A parameter of the state with GAMS semantics (`p[k]` is 0.0 when absent; `haskey` is the
`\$`-condition, true for EPS); see `GamsParam`. NA reads as `RPT_NA` in the parameters the reports make
from marginals (`RPT_NA_PARAMS`) and is refused in any other; UNDEF is refused.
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
record is not filled in here. An NA marginal reads as `RPT_NA`; NA in another attribute, and UNDEF, are refused.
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

The rank of a label in the state's label order (`st.rank`); a label the state does not have (one
the report code makes, in neither the label table nor `postsolve/`) is added at the end, in the
order the report code first uses it. On the ten core runs (26 Dec 2026) `final/` has no such
label; where GAMS would put one is not known from the reference (G71).
"""
function rpt_label!(st::ReportState, label::AbstractString)
    return get!(st.rank, label_key(label)) do
        push!(st.uels, String(label))
        length(st.rank) + 1
    end
end

"""
    rpt_sort!(st, keys) -> keys

Sort keys by each label's rank in the state's label order (`st.rank`: GAMS's, m16-q13 (b)), first
index first: GAMS's storage order. New labels are added (`rpt_label!`).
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

# A value with GAMS semantics as a dump column: EPS (present 0.0) is -0.0 with code EPS, NA (`RPT_NA`) a
# plain NaN with code NA.
_sv_of(x::Float64) = x == 0.0 ? (-0.0, Reference.SV_EPS) : rpt_isna(x) ? (NaN, Reference.SV_NA) : (x, Reference.SV_NONE)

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
storage order: an entry of 0.0 is EPS (present), `RPT_NA` is NA, an absent entry is no record.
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
