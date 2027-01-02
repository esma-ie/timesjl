# M1.6 change 17 (docs/m16-plan.md, "The changes", row 17; gate criterion 2): the Veda writer,
# src/report/vdwrite.jl (`write_veda`, `TIMES2VEDA`; times2veda.vdd L1-163, TIMES v4.9.8).
#
# 1. A hand-made case, no model's data: sets, parameters and equations under the names times2veda.vdd
#    uses. `VDW_VD`, `VDW_VDE` and `VDW_VDS` are what `gdx2veda` 54.6.1 wrote from a GDX file with the
#    same symbols and records and the pinned times2veda.vdd (1 Jan 2027); every other symbol of the
#    definition is there and empty, but NRG and ELE, which are missing. Each record is there for a rule
#    (V1 to V12 at the head of src/report/vdwrite.jl).
# 2. The number format, on values around its limits, against what gdx2veda wrote for them.
# 3. The table `TIMES2VEDA`: its counts per section and per dimension and a checksum of its text, always;
#    with ENV["TIMESJL_TIMES_SOURCE"] (a clone of TIMES_model v4.9.8), against the file itself.
# 4. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders, `;` between them), not in CI: the files
#    written from GAMS's `final/` and `final_highs/` against `vd/` and `vd_highs/`: no difference at
#    1e-6, the `.vd` file byte for byte, the other two line by line in any order.

using Test
using SHA: sha256
using TIMES: TIMES, TIMES2VEDA, VddDef, VddEntry, VddText, VddSubset, ReportState, write_veda, veda_errors, veda_number,
             compare_veda, read_veda, ndiffs
using TIMES.Reference: SymbolInfo, SymbolRecords, SpecialValue, SV_NONE, SV_EPS, SV_NA, SV_UNDEF, load_dump, ispass

# (name, kind, dimension, explanatory text, records): a record is (labels, text) for a set, (labels,
# value) else; a value :EPS, :NA or :UNDEF is the special value; an equation's value is its level
const VDW_CASE = [
    ("adesc", :set, 1, "Attribute Descriptions", [(("VAR_act",), "Process Activity"), (("Cost_NoText",), ""), (("comma,name",), "a,b")]),
    ("uc_n", :set, 1, "", [(("U1",), "first"), (("U2",), ""), (("U3",), ""), (("U4",), "four")]),
    ("sysuc", :set, 1, "", [(("U1",), "second"), (("U2",), "system"), (("U4",), "")]),
    ("costagg", :set, 1, "", [(("U1",), "third")]),
    ("uc_grptype", :set, 1, "", [(("ACT",), "group"), (("C1",), "grp")]),
    ("othcom", :set, 1, "", [(("C1",), "")]),
    ("all_ts", :set, 1, "", [(("ANNUAL",), "the year"), (("S",), "")]),
    ("nonset", :set, 1, "", [(("NONE",), "")]),
    ("prc_desc", :set, 2, "", [(("R1", "P1"), "Plant one"), (("R1", "P2"), "")]),
    ("com_desc", :set, 2, "", [(("R1", "C1"), "Gas 3\" pipe, high"), (("R1", "C2"), ""), (("R2", "C1"), "Gas")]),
    ("reg_act", :set, 2, "", [(("R1", "ACT"), ""), (("IMPEXP", "ACT"), "")]),
    ("DMD", :set, 2, "", [(("R1", "P1"), ""), (("R2", "P9"), "")]),
    ("PRE", :set, 2, "the \"energy\" processes", [(("R1", "P1"), "")]),
    ("HPL", :set, 2, "text of HPL", []),
    ("RP_STG", :set, 2, "text of RP_STG", [(("R1", "P2"), "")]),
    ("NRGELC", :set, 2, "text of NRGELC", [(("R1", "C1"), ""), (("R1", "C2"), "")]),
    ("uc_r_each", :set, 2, "text of uc_r_each", [(("R1", "U1"), ""), (("R2", "U1"), "")]),
    ("uc_const", :set, 2, "text of uc_const", [(("R1", "U1"), ""), (("R1", "U2"), "")]),
    ("STG", :set, 1, "text of STG", [(("P2",), "")]),
    ("par_actl", :parameter, 5, "", [(("R1", "2010", "2010", "P1", "ANNUAL"), 564.8409), (("R1", "2010", "2020", "P1", "ANNUAL"), :EPS), (("R1", "2010", "2020", "P2", "S"), 0.0), (("R2", "2010", "2020", "P1", "ANNUAL"), -6.666666666666667e-06)]),
    ("par_ncapm", :parameter, 3, "", [(("R1", "2010", "P1"), :EPS), (("R1", "2010", "P2"), Inf), (("R1", "2020", "P1"), 0.0), (("R2", "2010", "P2"), -Inf), (("R2", "2020", "P1"), :NA), (("R2", "2020", "P2"), :UNDEF)]),
    ("par_capbd", :parameter, 4, "", [(("R1", "2010", "P1", "lo"), 1.5), (("R1", "2010", "P1", "UP"), 2.5), (("R1", "2010", "P1", "N"), 3.5), (("R1", "2020", "P1", "UP"), :EPS)]),
    ("f_out", :parameter, 6, "", [(("R1", "2010", "2010", "P1", "C1", "ANNUAL"), 1000000000000000.0)]),
    ("agg_out", :parameter, 4, "", [(("R1", "2010", "C1", "ANNUAL"), 9.999999999999999e-05)]),
    ("eqe_combal", :equation, 4, "", [(("R1", "2010", "C1", "S"), 0.0), (("R1", "2020", "C1", "S"), 12.5)]),
    ("eq_peak", :equation, 4, "", [(("R1", "2010", "C1", "S"), 0.0)]),
    ("reg_wobj", :parameter, 3, "", [(("R1", "INV", "EUR"), 0.3333333333333333)]),
]

const VDW_MISSING = ("NRG", "ELE")

const VDW_VD = raw"""
"VAR_Act","-","P1","2010","R1","2010","ANNUAL","-",564.8409
"VAR_Act","-","P1","2020","R2","2010","ANNUAL","-",-6.66666666666667E-6
"VAR_NcapM","-","P1","2010","R1","-","-","-",0
"VAR_NcapM","-","P2","2010","R1","-","-","-",+1e30
"VAR_NcapM","-","P1","2020","R1","-","-","-",0
"VAR_NcapM","-","P2","2010","R2","-","-","-",-1e30
"VAR_NcapM","-","P1","2020","R2","-","-","-",9999999999
"VAR_NcapM","-","P2","2020","R2","-","-","-",8888888888
"VAR_FOut","C1","P1","2010","R1","2010","ANNUAL","-",1E15
"VAR_FOut","C1","-","2010","R1","-","ANNUAL","-",1E-4
"EQ_Combal","C1","-","2020","R1","-","S","-",12.5
"EQ_Peak","C1","-","2010","R1","-","S","-",0
"PAR_CapLO","-","P1","2010","R1","-","-","-",1.5
"PAR_CapUP","-","P1","2010","R1","-","-","-",2.5
"PAR_CapUP","-","P1","2020","R1","-","-","-",0
"ObjZ","-","-","-","-","-","-","-",0
"Reg_wobj","EUR","-","-","R1","-","-","INV",0.333333333333333
"""

const VDW_VDE = raw"""
"Attribute","-","VAR_act","Process Activity"
"Attribute","-","Cost_NoText","Cost_NoText"
"Attribute","-","comma,name","a,b"
"Commodity","-","ACT","group"
"Commodity","IMPEXP","ACT","ACT"
"Commodity","R1","ACT","ACT"
"Commodity","-","C1","C1"
"Commodity","R2","C1","Gas"
"Commodity","R1","C1","Gas 3" pipe, high"
"Commodity","R1","C2","C2"
"Process","R1","P1","Plant one"
"Process","R1","P2","P2"
"Period","-","NONE","NONE"
"TimeSlice","-","ANNUAL","the year"
"TimeSlice","-","S","S"
"TimeSlice","-","NONE","NONE"
"UserConstraint","-","U1","third"
"UserConstraint","-","U2","system"
"UserConstraint","-","U3","U3"
"UserConstraint","-","U4","U4"
"CommoditySET","-","IND","text of IND"
"CommoditySET","-","AGR","text of AGR"
"CommoditySET","-","TRN","text of TRN"
"CommoditySET","-","COMM","text of COMM"
"CommoditySET","-","RES","text of RES"
"CommoditySET","-","MAT","text of MAT"
"CommoditySET","-","ENV","text of ENV"
"CommoditySET","-","DEM","text of DEM"
"ProcessSET","-","RENEW","text of RENEW"
"ProcessSET","-","XTRACT","text of XTRACT"
"ProcessSET","-","DISTR","text of DISTR"
"ProcessSET","-","STG","text of STG"
"ProcessSET","-","HPL","text of HPL"
"ProcessSET","-","CHP","text of CHP"
"ProcessSET","-","REF","text of REF"
"ProcessSET","-","PRV","text of PRV"
"ProcessSET","-","PRW","text of PRW"
"ProcessSET","-","PRE",'the "energy" processes'
"ProcessSET","-","DMD","DMD"
"UserConstraintSET","-","UC_MarkS","text of uc_marks"
"UserConstraintSET","-","UC_DynBD","text of uc_dynbd"
"UserConstraintSET","-","UC_Const","text of uc_const"
"""

const VDW_VDS = raw"""
"Commodity","R1","ELC+","C1"
"Commodity","R1","ELC+","C2"
"Process","R1","STG","P2"
"Process","R1","PRE","P1"
"Process","R1","DMD","P1"
"Process","R2","DMD","P9"
"UserConstraint","R1","UC_Const","U1"
"UserConstraint","R2","UC_Const","U1"
"UserConstraint","R1","UC_Const","U2"
"""

vdw_sv(x) = x isa Symbol ? (0.0, x == :EPS ? SV_EPS : x == :NA ? SV_NA : SV_UNDEF) : (Float64(x), SV_NONE)

function vdw_symbol(name, kind, n, text, recs)
    info = SymbolInfo(name, kind, kind == :equation ? "eq" : "", n, fill("*", n), text, length(recs), nothing, nothing)
    keys = NTuple{n,String}[r[1] for r in recs]
    kind == :set && return info, SymbolRecords{n}(info, keys, Dict{String,Vector{Float64}}(),
                                                  Dict{String,Vector{SpecialValue}}(), String[r[2] for r in recs])
    cols = TIMES.Reference.VALUE_COLUMNS[kind]
    # an equation's other columns hold 99, so that a wrong column shows
    vals = Dict(c => Float64[c in ("value", "level") ? vdw_sv(r[2])[1] : 99.0 for r in recs] for c in cols)
    svs = Dict(c => SpecialValue[c in ("value", "level") ? vdw_sv(r[2])[2] : SV_NONE for r in recs] for c in cols)
    return info, SymbolRecords{n}(info, keys, vals, svs, String[])
end

"A ReportState of `case`, with every other symbol of the definition empty, but those in `missing`."
function vdw_state(case=VDW_CASE; missing=VDW_MISSING, labels=String[])
    syms = Any[c for c in case if !(c[1] in missing)]
    add(name, kind, n) = any(c -> lowercase(c[1]) == lowercase(name), syms) || name in missing ||
                         push!(syms, (name, kind, n, "text of " * name, []))
    for t in TIMES2VEDA.texts
        add(t.symbol, :set, isempty(t.parent) ? 1 : 2)
    end
    foreach(s -> add(s.symbol, :set, 2), TIMES2VEDA.subsets)
    for e in TIMES2VEDA.entries
        add(e.symbol, e.column == "value" ? :parameter : isempty(e.index) ? :variable : :equation, length(e.index))
    end
    infos, records, order, rank = Dict{String,SymbolInfo}(), Dict{String,Any}(), String[], Dict{String,Int}()
    for s in syms
        u = uppercase(s[1])
        infos[u], records[u] = vdw_symbol(s...)
        push!(order, u)
        foreach(l -> get!(rank, lowercase(l), length(rank) + 1), Iterators.flatten(records[u].keys))
    end
    return ReportState("hand-made", labels, rank, length(rank), String[], "", infos, order, records, Set{String}(),
                       Dict{String,Any}(), Dict{String,String}(), 1.0, 1.0)
end

vdw_read(dir, ext; run="sample") = read(joinpath(dir, run * ext), String)
vdw_sorted(text) = sort!(split(text, '\n'))

@testset "the three files as gdx2veda wrote them" begin
    dir = mktempdir()
    w = write_veda(vdw_state(), dir, "sample")
    @test isempty(w.errors) && sort(readdir(dir)) == ["sample.vd", "sample.vde", "sample.vds"]
    head, body = split(vdw_read(dir, ".vd"), "\n\n"; limit=2)
    @test body == VDW_VD                                                 # V1 to V6, V11: byte for byte
    @test vdw_sorted(vdw_read(dir, ".vde")) == vdw_sorted(VDW_VDE)       # V8, V9, V11
    @test vdw_sorted(vdw_read(dir, ".vds")) == vdw_sorted(VDW_VDS)       # V10
    # the <Dimension>SET lines and the blocks come in gdx2veda's order
    setlines(t) = [l for l in split(t, '\n') if occursin(r"^\"[A-Za-z]+SET\"", l)]
    @test setlines(vdw_read(dir, ".vde")) == setlines(VDW_VDE)
    blocks(t) = unique(split(l, ',')[1] for l in split(chomp(t), '\n'))
    @test blocks(vdw_read(dir, ".vde")) == blocks(VDW_VDE)
    block(l) = split(l, ',')[[1, 3]]
    @test unique(block.(split(chomp(vdw_read(dir, ".vds")), '\n'))) == unique(block.(split(chomp(VDW_VDS), '\n')))
    # V7: the header of every reference's .vd
    @test split(head, '\n') == [
        "*  GDX2VEDAversion- 2005-10-07",
        "*         ImportID- Scenario:sample",
        "*       VEDAFlavor- TIMES",
        "*       Dimensions- Attribute;Commodity;Process;Period;Region;Vintage;TimeSlice;UserConstraint;PV",
        "* ParentDimensions- Commodity: Region; Process: Region; UserConstraint: Region",
        "*      SetsAllowed- Commodity;Process;UserConstraint",
        "*        FieldSize- Attribute:63;Commodity:63;Process:63;Period:63;Region:63;Vintage:63;TimeSlice:63;UserConstraint:63;PV:20",
        "*       NotIndexed- PV",
        "*         ValueDim- PV",
        "*  DefaultValueDim- PV",
        "*   FieldSeparator- ,",
        "*        TextDelim- \""]
    # the counts returned
    n(t) = count(==('\n'), t)
    @test w.lines == Dict(:vd => n(VDW_VD), :vde => n(VDW_VDE), :vds => n(VDW_VDS))
    @test w.attrs["VAR_Act"] == 2 && w.attrs["VAR_FOut"] == 2 && w.attrs["PAR_CapUP"] == 2 && w.attrs["Cost_Act"] == 0
    @test sum(values(w.attrs)) == w.lines[:vd]
end

@testset "a symbol that is missing or of another shape: no file, the reasons" begin
    dir = mktempdir()
    w = write_veda(vdw_state(; missing=("par_actm", "adesc", "NRG")), joinpath(dir, "a"), "x")
    @test w.errors == ["L31: no symbol par_actm", "L101: no symbol adesc"] && !ispath(joinpath(dir, "a"))
    case = [VDW_CASE; [("cst_salv", :parameter, 4, "", []), ("par_actm", :equation, 5, "", []), ("RENEW", :set, 1, "", [])]]
    @test veda_errors(vdw_state(case)) == ["L31: par_actm: equation, not parameter",
                                           "L68: cst_salv has dimension 4, the definition 3",
                                           "L143: RENEW has dimension 1, the definition 2"]
    @test isempty(veda_errors(vdw_state()))
end

@testset "numbers as gdx2veda writes them" begin
    # value => what gdx2veda 54.6.1 wrote for it (1 Jan 2027)
    for (x, s) in (0.0 => "0", -0.0 => "0", 1.0 => "1", 10.0 => "10", 1e5 => "100000", 1e14 => "100000000000000",
                   1e15 => "1E15", 1.5e15 => "1.5E15", 123456789012345678.0 => "1.23456789012346E17", 1e100 => "1E100",
                   0.0001 => "0.0001", 0.00012345 => "0.00012345", 1.5e-10 => "1.5E-10", 2/3e5 => "6.66666666666667E-6",
                   1e5/3 => "33333.3333333333", 1e15/3 => "333333333333333", 1e14/3 => "33333333333333.3",
                   0.1 + 0.2 => "0.3", -1e-5 => "-1E-5", -0.0001 => "-0.0001", 9.999999999999999e-5 => "1E-4",
                   9.99999999999994e-5 => "9.99999999999994E-5", 999999999999999.5 => "1000000000000000",
                   999999999999999.4 => "999999999999999", -999999999999999.9 => "-1000000000000000",
                   850000000000000.5 => "850000000000000", 0.1234567890123455 => "0.123456789012345",
                   123456789.123456789 => "123456789.123457", 5e-324 => "4.94065645841247E-324", 1.7e299 => "1.7E299",
                   Inf => "+1e30", -Inf => "-1e30")
        @test veda_number(x) == s
    end
    @test veda_number.((0.0, 0.0, 0.0, 2.5), (SV_EPS, SV_NA, SV_UNDEF, SV_NONE)) == ("0", "9999999999", "8888888888", "2.5")
end

@testset "a byte that is not UTF-8" begin
    # rptlite.rpt L53's label 0xA4: four characters in the dumps, one byte in gdx2veda's files
    t(s) = (io = IOBuffer(); TIMES._veda_text(io, s); take!(io))
    @test t("\\xa4") == UInt8[0xa4] && t("a\\xa4b") == UInt8[0x61, 0xa4, 0x62] && t("\xa4") == UInt8[0xa4]
    @test t("¤") == UInt8[0xc2, 0xa4] && t("\\x41") == codeunits("\\x41") && t("\\xa") == codeunits("\\xa")
    st = vdw_state([("pastcv", :set, 1, "", [(("\\xa4",), "")]),
                    ("par_pasti", :parameter, 4, "", [(("R1", "2010", "P1", "\\xa4"), 2.0)])]; missing=())
    dir = mktempdir()
    write_veda(st, dir, "x")
    v = read_veda(dir)
    @test v.vd.index[1] == ["-", "P1", "2010", "R1", "¤", "-", "-"] && v.vde[1] == ["Vintage", "-", "¤", "¤"]
    @test UInt8[0x22, 0xa4, 0x22] in [collect(codeunits(f)) for f in split(vdw_read(dir, ".vde"; run="x"), ',')]
    @test ispass(compare_veda(v, v))
end

"A definition file as the table `VddDef`: its sections, with the line of each item."
function vdw_parse(path)
    sec, items = "", Dict{String,Vector{Tuple{Int,Vector{String}}}}()
    for (n, l) in enumerate(eachline(path))
        s = strip(l)
        (isempty(s) || startswith(s, "*")) && continue
        startswith(s, "[") ? (sec = String(s)) : push!(get!(Vector{Tuple{Int,Vector{String}}}, items, sec), (n, String.(split(s))))
    end
    suffix = Dict("" => "value", "l" => "level", "m" => "marginal")
    opt(name) = only(t[2:end] for (_, t) in items["[Options]"] if lowercase(t[1]) == name)
    @test sort!(collect(keys(items))) == ["[DataBaseName]", "[DataEntries]", "[DimensionTextAll]", "[Dimensions]", "[Options]",
                                          "[ParentDimensionTextAll]", "[ParentDimension]", "[ParentSubSets]"]
    @test length(items["[Options]"]) == 2
    return VddDef(database=only(items["[DataBaseName]"])[2][1],
                  dims=[t[1] => only(t[2:end]) for (_, t) in items["[Dimensions]"]],
                  parents=[t[1] => t[2:end] for (_, t) in items["[ParentDimension]"]],
                  sets_allowed=opt("setsallowed"), not0=lowercase.(opt("not-0")),
                  entries=[(p = split(t[2], '.'); VddEntry(n, t[1], p[1], suffix[length(p) == 2 ? p[2] : ""], t[3:end]))
                           for (n, t) in items["[DataEntries]"]],
                  texts=[[VddText(n, t[1], "", t[2]) for (n, t) in items["[DimensionTextAll]"]];
                         [VddText(n, t...) for (n, t) in items["[ParentDimensionTextAll]"]]],
                  subsets=[VddSubset(n, t...) for (n, t) in items["[ParentSubSets]"]])
end

# The table as text, for the checksum: a line per item, its section, line number and fields with a tab
# between them. Only strings and integers, joined by hand: no `repr`, `show` or `hash`, whose result may
# differ between Julia versions.
function vdw_text(d::VddDef)
    rows = [["database", d.database]]
    append!(rows, [["dim", l, s] for (l, s) in d.dims])
    append!(rows, [["parent"; p; cs] for (p, cs) in d.parents])
    push!(rows, ["sets_allowed"; d.sets_allowed], ["not0"; d.not0])
    append!(rows, [["entry"; string(e.line); e.attr; e.symbol; e.column; e.index] for e in d.entries])
    append!(rows, [["text", string(t.line), t.symbol, t.parent, t.dim] for t in d.texts])
    append!(rows, [["subset", string(s.line), s.name, s.symbol, s.parent, s.dim] for s in d.subsets])
    return join((join(r, '\t') * "\n" for r in rows))
end

# How many entries, text sets and subsets name each dimension
vdw_counts(d::VddDef) = Dict(s => (count(e -> s in e.index, d.entries), count(t -> t.dim == s, d.texts),
                                   count(x -> x.dim == s, d.subsets)) for s in last.(d.dims))

# SHA-256 of `vdw_text(TIMES2VEDA)`, taken when the table was equal to times2veda.vdd of v4.9.8 (the
# comparison below, 2 Jan 2027). After a change of the table: first that comparison, then this line.
const VDW_SHA256 = "34f2c7657e2214feaf9e0bec90ccbdd8cd0c72d4365873964e2ab37783999938"

vdw_held(d::VddDef) = bytes2hex(sha256(vdw_text(d))) == VDW_SHA256

@testset "the table TIMES2VEDA" begin
    same(a, b) = all(f -> repr(getfield(a, f)) == repr(getfield(b, f)), fieldnames(VddDef))
    @test length(TIMES2VEDA.entries) == 64 && length(TIMES2VEDA.texts) == 18 && length(TIMES2VEDA.subsets) == 37
    shorts = last.(TIMES2VEDA.dims)
    @test all(e -> all(x -> x in shorts || startswith(x, "/"), e.index), TIMES2VEDA.entries)
    @test issubset(TIMES2VEDA.not0, lowercase.(e.attr for e in TIMES2VEDA.entries))
    # without the source: the number of entries, text sets and subsets of each dimension, and the checksum
    @test length(TIMES2VEDA.dims) == 8 && length(TIMES2VEDA.not0) == 11
    @test vdw_counts(TIMES2VEDA) == Dict("attr" => (0, 1, 0), "c" => (37, 4, 15), "p" => (34, 1, 18), "t" => (56, 2, 0),
                                           "r" => (61, 0, 0), "v" => (22, 2, 0), "s" => (22, 2, 0), "uc_n" => (19, 6, 4))
    @test vdw_held(TIMES2VEDA)
    src = get(ENV, "TIMESJL_TIMES_SOURCE", "")
    if isempty(src)
        @info "TIMESJL_TIMES_SOURCE is not set: TIMES2VEDA is not compared with times2veda.vdd"
    else
        @test same(vdw_parse(joinpath(src, "times2veda.vdd")), TIMES2VEDA)
    end
end

@testset "a changed table does not pass the checksum" begin
    with(; kw...) = VddDef(; (f => get(kw, f, getfield(TIMES2VEDA, f)) for f in fieldnames(VddDef))...)
    put(v, i, x) = (w = copy(v); w[i] = x; w)
    (; entries, texts, subsets, not0) = TIMES2VEDA
    @test vdw_held(with())
    # every two neighbouring indexes of every entry swapped; every symbol and attribute renamed
    swap(x, i) = put(put(x, i, x[i+1]), i + 1, x[i])
    swapped = [with(entries=put(entries, n, VddEntry(e.line, e.attr, e.symbol, e.column, swap(e.index, i))))
               for (n, e) in enumerate(entries) for i in 1:length(e.index)-1]
    @test length(swapped) == sum(e -> max(length(e.index) - 1, 0), entries) && !any(vdw_held, swapped)
    @test !any(vdw_held(with(entries=put(entries, n, VddEntry(e.line, e.attr, e.symbol * "x", e.column, e.index))))
               for (n, e) in enumerate(entries))
    @test !any(vdw_held(with(entries=put(entries, n, VddEntry(e.line, e.attr * "x", e.symbol, e.column, e.index))))
               for (n, e) in enumerate(entries))
    @test !any(vdw_held(with(texts=put(texts, n, VddText(t.line, t.symbol * "x", t.parent, t.dim))))
               for (n, t) in enumerate(texts))
    @test !any(vdw_held(with(subsets=put(subsets, n, VddSubset(s.line, s.name, s.symbol * "x", s.parent, s.dim))))
               for (n, s) in enumerate(subsets))
    # a not-0 name dropped: the first, the last, any other
    @test !any(vdw_held(with(not0=deleteat!(copy(not0), i))) for i in eachindex(not0))
end

@testset "GAMS's own report parameters: gdx2veda's files" begin
    refs = filter(!isempty, split(get(ENV, "TIMESJL_LAYER4_REFERENCE", ""), ';'))
    isempty(refs) && @info "TIMESJL_LAYER4_REFERENCE is not set: no reference run compared"
    for ref in refs, (fin, vd) in (("final", "vd"), ("final_highs", "vd_highs"))
        g = joinpath(ref, vd)
        isdir(g) || continue
        run = only(f for f in readdir(g) if endswith(f, ".vd"))[1:end-3]
        mktempdir() do dir
            w = write_veda(load_dump(joinpath(ref, fin)), dir, run)
            @test isempty(w.errors)
            c = compare_veda(dir, g)
            @test ispass(c) && ndiffs(c) == 0
            @test read(joinpath(dir, run * ".vd")) == read(joinpath(g, run * ".vd"))
            for x in (".vde", ".vds")
                @test vdw_sorted(vdw_read(dir, x; run)) == vdw_sorted(vdw_read(g, x; run))
            end
            @info "$ref $vd" c
        end
    end
end
