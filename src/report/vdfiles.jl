# The Veda files `gdx2veda` writes, parsed and compared (M1.6 change 2: docs/m16-plan.md, "The
# changes", row 2; gate criterion 2). This file translates no GAMS code: TIMES writes no Veda file
# itself; the harness runs `gdx2veda <final GDX> times2veda.vdd <run>` after GAMS (reference/README.md,
# "The solution before the reports, and the Veda files (M1.6)"), which writes three files (m16-q8: no
# `.vdt`):
#
# - `<run>.vd`, the values. Header lines first, `*` first, each `<key>- <value>`:
#
#       *       Dimensions- Attribute;Commodity;Process;Period;Region;Vintage;TimeSlice;UserConstraint;PV
#       *         ValueDim- PV
#       *   FieldSeparator- ,
#       *        TextDelim- "
#
#   then an empty line and one record per line: a label for each dimension but the value dimension,
#   in the order of `Dimensions`, each between text delimiters (`-` where the attribute has no such
#   index), then the value, a plain or exponent number:
#
#       "VAR_Act","-","AOTETOT","2005","REG1","2005","ANNUAL","-",564.8409
#
# - `<run>.vde`, the descriptions of the elements: four delimited fields a line (dimension, region
#   or `-`, element, description), no header;
# - `<run>.vds`, the set memberships: four fields (dimension, region, set, element), no header.
#
# The layout is the one `gdx2veda` 54.6.1 wrote for TIMES_Demo demo12 with times2veda.vdd of TIMES
# v4.9.8 (harness 0.3.10), the same as reference/python/vdparse.py reads. Lines end in CR LF. The
# separator and the delimiter are read from the `.vd` header, not assumed; `.vde` and `.vds`, which
# have none, are read with the `.vd` file's. A label between delimiters may hold the separator; a
# delimiter doubled inside one stands for itself (as Python's csv module reads it). Text is
# decoded as UTF-8 when it is valid UTF-8, else as Latin-1 (ISO 8859-1, one character a byte):
# demo12's `.vde` holds the byte 0xA4 (Latin-1 "¤"), which is not UTF-8.
#
# m16-q3: compared as parsed values at 1e-6, not as text. `compare_veda` compares
# - `.vd`: the header lines (but `ImportID`, which names the run) as text; the records by their
#   attribute and every index label, exactly (a record on one side only is a difference, whatever its
#   value); the values within the tolerance (|x - y| <= max(atol, rtol * max(|x|, |y|)));
# - `.vde`: each (dimension, region, element) and its description as text;
# - `.vds`: the set of (dimension, region, set, element) lines.
# Labels compare as written (case-sensitive). A record that comes twice in one file is reported.

"""
    VdFile

A parsed `.vd` file: its `header` (`key => value`, and the keys in file order in `header_keys`),
`dimensions` (from `Dimensions`), `value_dim` (`ValueDim`), `index_dims` (the dimensions but
`Attribute` and the value dimension), and one record per data line, in file order: `attrs[i]`,
`index[i]` (a label per index dimension) and `values[i]`.
"""
struct VdFile
    path::String
    header::Dict{String,String}
    header_keys::Vector{String}
    dimensions::Vector{String}
    value_dim::String
    index_dims::Vector{String}
    attrs::Vector{String}
    index::Vector{Vector{String}}
    values::Vector{Float64}
end

Base.length(v::VdFile) = length(v.values)
Base.show(io::IO, v::VdFile) =
    print(io, "VdFile(", repr(basename(v.path)), ", ", length(v), " records, index: ", join(v.index_dims, ","), ")")

struct VdError <: Exception
    msg::String
end
Base.showerror(io::IO, e::VdError) = print(io, "VdError: ", e.msg)

"The text of a Veda file: UTF-8 if it is valid UTF-8, else Latin-1 (one character a byte)."
function vd_text(bytes::Vector{UInt8})
    s = String(copy(bytes))
    return isvalid(s) ? s : String(map(Char, bytes))
end
vd_text(path::AbstractString) = vd_text(read(path))

# The lines of a text, without their CR LF or LF.
_vd_lines(text::AbstractString) = [chopsuffix(l, "\r") for l in split(text, '\n')]

"""
    vd_fields(line, sep, delim) -> Vector{String}

Split one line into fields: `sep` between fields; a field between `delim` characters may hold `sep`,
and a doubled `delim` inside it stands for one.
"""
function vd_fields(line::AbstractString, sep::Char, delim::Char)
    out = String[]
    buf = IOBuffer()
    inq = false
    cs = collect(line)
    i = 1
    while i <= length(cs)
        ch = cs[i]
        if inq
            if ch == delim
                if i < length(cs) && cs[i+1] == delim
                    print(buf, delim)
                    i += 1
                else
                    inq = false
                end
            else
                print(buf, ch)
            end
        elseif ch == delim
            inq = true
        elseif ch == sep
            push!(out, String(take!(buf)))
        else
            print(buf, ch)
        end
        i += 1
    end
    inq && throw(VdError("unclosed $(delim) in: $line"))
    push!(out, String(take!(buf)))
    return out
end

function _vd_char(header, key)
    v = get(header, key, "")
    length(v) == 1 || throw(VdError("header $key is $(repr(v)), not one character"))
    return only(v)
end

"""
    parse_vd(text; path="") -> VdFile

Parse the text of a `.vd` file (layout at the head of src/report/vdfiles.jl).
"""
function parse_vd(text::AbstractString; path::AbstractString="")
    lines = _vd_lines(text)
    header = Dict{String,String}()
    hkeys = String[]
    for ln in lines
        startswith(ln, "*") || continue
        k, sep, v = let p = findfirst("- ", ln)
            p === nothing ? ("", "", "") : (ln[nextind(ln, 1):prevind(ln, first(p))], "- ", ln[nextind(ln, last(p)):end])
        end
        isempty(sep) && continue
        key = strip(k)
        header[key] = strip(v)
        push!(hkeys, key)
    end
    for key in ("Dimensions", "ValueDim", "FieldSeparator", "TextDelim")
        isempty(get(header, key, "")) && throw(VdError("$(path): no $key line in the header"))
    end
    dims = String[strip(d) for d in split(header["Dimensions"], ';')]
    vdim = header["ValueDim"]
    (dims[1] == "Attribute" && dims[end] == vdim && count(==(vdim), dims) == 1) ||
        throw(VdError("$(path): Dimensions should start with Attribute and end with $vdim, not $dims"))
    sep, quo = _vd_char(header, "FieldSeparator"), _vd_char(header, "TextDelim")
    attrs, index, values = String[], Vector{String}[], Float64[]
    for (n, ln) in enumerate(lines)
        (isempty(strip(ln)) || startswith(ln, "*")) && continue
        f = vd_fields(ln, sep, quo)
        length(f) == length(dims) || throw(VdError("$(path) line $n: $(length(f)) fields, expected $(length(dims))"))
        x = tryparse(Float64, f[end])
        x === nothing && throw(VdError("$(path) line $n: value $(repr(f[end])) is not a number"))
        push!(attrs, f[1])
        push!(index, f[2:end-1])
        push!(values, x)
    end
    return VdFile(String(path), header, hkeys, dims, vdim, dims[2:end-1], attrs, index, values)
end

"Read and parse a `.vd` file."
read_vd(path::AbstractString) = parse_vd(vd_text(path); path)

"""
    read_vd_rows(path; fields=4, sep=',', delim='"') -> Vector{Vector{String}}

The lines of a `.vde` or `.vds` file, `fields` fields each (empty lines skipped).
"""
function read_vd_rows(path::AbstractString; fields::Int=4, sep::Char=',', delim::Char='"')
    out = Vector{String}[]
    for (n, ln) in enumerate(_vd_lines(vd_text(path)))
        isempty(strip(ln)) && continue
        f = vd_fields(ln, sep, delim)
        length(f) == fields || throw(VdError("$(path) line $n: $(length(f)) fields, expected $fields"))
        push!(out, f)
    end
    return out
end

"""
    VedaFiles

The three Veda files of one run, parsed: `vd` (a `VdFile`), `vde` and `vds` (their lines, four
fields each, read with the `.vd` file's separator and delimiter).
"""
struct VedaFiles
    dir::String
    vd::VdFile
    vde::Vector{Vector{String}}
    vds::Vector{Vector{String}}
end

Base.show(io::IO, v::VedaFiles) = print(io, "VedaFiles(", repr(v.dir), ": ", length(v.vd), " values, ", length(v.vde),
                                        " descriptions, ", length(v.vds), " set memberships)")

function _one_file(dir, ext)
    fs = [f for f in readdir(dir) if endswith(lowercase(f), ext)]
    length(fs) == 1 || throw(VdError("$(dir): expected one *$ext file, found $(length(fs))"))
    return joinpath(dir, only(fs))
end

"""
    read_veda(dir) -> VedaFiles

The `.vd`, `.vde` and `.vds` files of a folder (a reference's `vd/`: exactly one of each).
"""
function read_veda(dir::AbstractString)
    vd = read_vd(_one_file(dir, ".vd"))
    sep, quo = _vd_char(vd.header, "FieldSeparator"), _vd_char(vd.header, "TextDelim")
    vde = read_vd_rows(_one_file(dir, ".vde"); sep, delim=quo)
    vds = read_vd_rows(_one_file(dir, ".vds"); sep, delim=quo)
    return VedaFiles(String(dir), vd, vde, vds)
end

"""
    VedaComparison

The result of [`compare_veda`](@ref): for each file (`:vd`, `:vde`, `:vds`), the number of
differences by kind (the kinds are listed under `compare_veda`), a few examples, and the number of
records compared (the records of both sides, each counted once).
"""
struct VedaComparison
    left::String
    right::String
    rtol::Float64
    atol::Float64
    counts::Dict{Symbol,Dict{Symbol,Int}}
    examples::Dict{Symbol,Vector{String}}
    compared::Dict{Symbol,Int}
end

"Whether two runs' Veda files are the same at the tolerance."
Reference.ispass(c::VedaComparison) = all(isempty, values(c.counts))
"The number of differences in one file (`:vd`, `:vde` or `:vds`), or in all three."
ndiffs(c::VedaComparison, file::Symbol) = sum(values(c.counts[file]); init=0)
ndiffs(c::VedaComparison) = sum(ndiffs(c, f) for f in (:vd, :vde, :vds))

function Base.show(io::IO, c::VedaComparison)
    print(io, "VedaComparison(", Reference.ispass(c) ? "same" : "DIFFERENT", ": ")
    print(io, join(("$f $(c.compared[f]) compared, $(ndiffs(c, f)) differences" for f in (:vd, :vde, :vds)), "; "), ")")
end

function _vadd!(c::VedaComparison, file::Symbol, kind::Symbol, what, max)
    d = c.counts[file]
    d[kind] = get(d, kind, 0) + 1
    length(c.examples[file]) < max && push!(c.examples[file], string(what))
    return nothing
end

"""
    compare_veda(left, right; rtol=1e-6, atol=0.0, max_examples=10) -> VedaComparison

Compare two runs' Veda files (each a `VedaFiles` or a folder for `read_veda`), as the head of
src/report/vdfiles.jl describes. Kinds of difference: `:header` (a header line other than
`ImportID`), `:dimensions` (the `.vd` files have other dimensions: their records are not compared),
`:missing_right` (a record or line of `left` that `right` lacks), `:missing_left` (the reverse),
`:value` (a `.vd` value beyond the tolerance), `:text` (a `.vde` description), `:duplicate` (a
record or line that comes twice in one file).
"""
compare_veda(left::AbstractString, right::AbstractString; kw...) = compare_veda(read_veda(left), read_veda(right); kw...)

function compare_veda(a::VedaFiles, b::VedaFiles; rtol::Real=1e-6, atol::Real=0.0, max_examples::Int=10)
    c = VedaComparison(a.dir, b.dir, Float64(rtol), Float64(atol), Dict(f => Dict{Symbol,Int}() for f in (:vd, :vde, :vds)),
                       Dict(f => String[] for f in (:vd, :vde, :vds)), Dict(f => 0 for f in (:vd, :vde, :vds)))
    add!(f, k, w) = _vadd!(c, f, k, w, max_examples)
    # .vd: the header
    for k in union(a.vd.header_keys, b.vd.header_keys)
        k == "ImportID" && continue
        x, y = get(a.vd.header, k, nothing), get(b.vd.header, k, nothing)
        x == y || add!(:vd, :header, "header $k: $(repr(x)) vs $(repr(y))")
    end
    # .vd: the records
    if a.vd.dimensions != b.vd.dimensions
        add!(:vd, :dimensions, "Dimensions $(a.vd.dimensions) vs $(b.vd.dimensions)")
    else
        da, db = _vd_dict(c, a.vd, add!), _vd_dict(c, b.vd, add!)
        for (k, x) in da
            y = get(db, k, nothing)
            if y === nothing
                add!(:vd, :missing_right, "$(join(k, ",")) = $x only left")
            elseif !Reference._numeq(x, y, Float64(rtol), Float64(atol))
                add!(:vd, :value, "$(join(k, ",")): $(repr(x)) vs $(repr(y))")
            end
        end
        for (k, y) in db
            haskey(da, k) || add!(:vd, :missing_left, "$(join(k, ",")) = $y only right")
        end
        c.compared[:vd] = length(union(keys(da), keys(db)))
    end
    # .vde: (dimension, region, element) => description
    ea, eb = _vde_dict(a.vde, add!), _vde_dict(b.vde, add!)
    for (k, t) in ea
        u = get(eb, k, nothing)
        u === nothing ? add!(:vde, :missing_right, "$(join(k, ",")) only left") :
        u == t || add!(:vde, :text, "$(join(k, ",")): $(repr(t)) vs $(repr(u))")
    end
    for k in keys(eb)
        haskey(ea, k) || add!(:vde, :missing_left, "$(join(k, ",")) only right")
    end
    c.compared[:vde] = length(union(keys(ea), keys(eb)))
    # .vds: the set of lines
    sa, sb = _vds_set(a.vds, add!), _vds_set(b.vds, add!)
    foreach(k -> add!(:vds, :missing_right, "$(join(k, ",")) only left"), sort!(collect(setdiff(sa, sb))))
    foreach(k -> add!(:vds, :missing_left, "$(join(k, ",")) only right"), sort!(collect(setdiff(sb, sa))))
    c.compared[:vds] = length(union(sa, sb))
    return c
end

function _vd_dict(c, v::VdFile, add!)
    d = Dict{Vector{String},Float64}()
    for i in eachindex(v.values)
        k = vcat(v.attrs[i], v.index[i])
        haskey(d, k) ? add!(:vd, :duplicate, "$(join(k, ",")) twice in $(basename(v.path))") : (d[k] = v.values[i])
    end
    return d
end

function _vde_dict(rows, add!)
    d = Dict{Vector{String},String}()
    for r in rows
        k = r[1:3]
        haskey(d, k) ? add!(:vde, :duplicate, "$(join(k, ",")) twice") : (d[k] = r[4])
    end
    return d
end

function _vds_set(rows, add!)
    s = Set{Vector{String}}()
    for r in rows
        r in s ? add!(:vds, :duplicate, "$(join(r, ",")) twice") : push!(s, r)
    end
    return s
end

"""
    veda_table(c::VedaComparison) -> String

The comparison as text: per file, the records compared and the differences by kind, with examples.
"""
function veda_table(c::VedaComparison)
    io = IOBuffer()
    println(io, "rtol=", c.rtol, " atol=", c.atol, "  ", Reference.ispass(c) ? "SAME" : "DIFFERENT")
    for f in (:vd, :vde, :vds)
        kinds = join(("$k=$v" for (k, v) in sort!(collect(c.counts[f]))), " ")
        println(io, "  .", f, ": ", c.compared[f], " compared, ", isempty(kinds) ? "no difference" : kinds)
        foreach(e -> println(io, "      ", e), c.examples[f])
    end
    return String(take!(io))
end
