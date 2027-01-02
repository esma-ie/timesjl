# The Veda writer (M1.6 change 17: docs/m16-plan.md, "The changes", row 17; gate criterion 2): from
# the report parameters in memory, the three files `gdx2veda` writes for a TIMES run, `<run>.vd`,
# `<run>.vde` and `<run>.vds` (their layout: the head of src/report/vdfiles.jl).
#
# GAMS: times2veda.vdd L1-163, v4.9.8 ("TIMES GDX2VEDA Set Directives"). It is not GAMS code but the
# definition file of GAMS's tool `gdx2veda`, which the harness runs after GAMS on the run's GDX file
# (reference/python/make_reference.py, `keep_vd`; no file of TIMES calls it). `TIMES2VEDA` below is
# that file as a table, with its line numbers.
#
# What `gdx2veda` does with a definition is not in the TIMES source. Its rules, as numbered here, are
# from its help text ("doc": `gdx2veda --help`, the page "GDX2VEDA" of the GAMS documentation), from
# the references' files ("ref"), and from small GDX files of our own ("small"; GAMS 54.6.1, 1 and 2 Jan
# 2027; the table of docs/m16-plan.md, "Change 17 as built", says which shows what):
#
#  V1. One `.vd` line per record of each [DataEntries] line, the lines of the section in its order, the
#      records in the symbol's own order: every stored record, a zero too (ref, small).
#  V2. Index i of the record goes to the dimension the entry names i-th; a dimension the entry does
#      not name is `-`. `/LO/` is a literal: only the records with that label there, compared
#      without case, and the label itself is not written (doc, ref, small). When no symbol of the GDX
#      file has the label, `gdx2veda` ignores the literal and writes every record; here none is written
#      (small). No TIMES run reaches this: LO and UP are always there.
#  V3. `not-0` (L25): a record of the attributes named there is left out when its value is written as
#      0: a zero or EPS (doc, ref, small).
#  V4. EPS is 0; NA, the marginals of a mixed-integer run, is 9999999999 (ref, small); +INF is +1e30,
#      -INF is -1e30, UNDEF is 8888888888 (small).
#  V5. A number has up to 15 significant digits, no trailing zeros; plain when 0.0001 <= |x| < 1e15,
#      decided before the rounding, else with an exponent, `1.5E-5` (ref, small).
#  V6. A scalar has one line, with 0 when nothing was stored (small).
#  V7. The `.vd` header is the same for every run but the run's name in `ImportID`; it holds no date
#      (ref).
#  V8. `.vde`: one line for each (dimension, parent, element) of the sets of [DimensionTextAll] (parent
#      `-`) and [ParentDimensionTextAll], in the data or not; the text is the one of the last set that
#      has the element, and the element itself when that set gives it no text, even if an earlier
#      set does (small; ref cannot tell it from "the first text"). A parent that is itself called `-`
#      gets a line of its own from `gdx2veda`, beside that of the one-index set; here the two are one
#      (small). No TIMES run reaches this: no region is called `-`.
#  V9. `.vde`, after the elements: `<Dimension>SET` lines, one for each subset name of [ParentSubSets]
#      that is also the name of a symbol of any kind: that symbol's explanatory text, or the name as
#      the definition writes it when it has none. So `STG` has the text of STG, not of RP_STG, and
#      `ELC+` has no line (ref, small).
# V10. `.vds`: one line for each member of each subset; two symbols with one subset name (UC_Const) are
#      one set, a shared member written once. A subset whose symbol is missing has no line (small).
# V11. Labels and texts stand between `"` as they are: a `"` inside one is not doubled. Only the text of
#      a `<Dimension>SET` line that has a `"` stands between `'` (small).
# V12. A missing symbol of [DataEntries] or [DimensionTextAll], one of another dimension, or a variable or
#      equation named without a suffix is an error: return code 1, no file is written (small). For a
#      [ParentDimensionTextAll] set the return code is 1 too, but `gdx2veda` has already written the
#      `.vd` by then, not the `.vde` and `.vds` (small); here no file is written. TIMES always declares
#      these sets with two indexes, so no TIMES run reaches this.
#
# Aliases: `gdx2veda` ends with code 1 on a [DimensionTextAll] symbol that is an alias, and writes no
# members for a subset symbol that is one, with the text "Aliased with ..." (small); here the alias is
# followed to its set and the files are written. No symbol of the definition is an alias in any reference
# of the open models.
#
# Where `write_veda` refuses, with no file, and `gdx2veda` does not, or not before it has written
# something: the four shapes found (small).
#  - a [DataEntries] symbol without a suffix that is a set: return code 0, the `.vd` is written.
#    No TIMES run has one.
#  - a [ParentDimensionTextAll] set that is missing or has one index: the `.vd` is written, then return
#    code 1 (V12). No TIMES run has one.
#  - a [ParentSubSets] symbol that is a parameter of two indexes: return code 0, its members are written.
#    No TIMES run has one.
#  - a [ParentSubSets] symbol that is not of two indexes: return code 0, with cut-off `.vde` and `.vds`
#    files. No TIMES run has one.
#
# Not reproduced, and not compared (`compare_veda` goes by key): the order of the elements within a
# dimension of `.vde` and of the members within a subset of `.vds`, which is that of a hash table
# inside `gdx2veda`. Here they come in GAMS's label order.
#
# Labels are written byte for byte. A byte that is not valid UTF-8 is held in the dumps, and by the DD
# reader, as the four characters `\xNN` (docs/discrepancies.md, "Harness notes"): it is written as
# the byte again (rptlite.rpt L53's label 0xA4).

"A line of [DataEntries]: `attr` from the value column `column` of `symbol`, index by index to `index`."
struct VddEntry
    line::Int
    attr::String
    symbol::String
    column::String              # "value", "level" (.l) or "marginal" (.m)
    index::Vector{String}       # short dimension names, or a literal "/LABEL/"
end

"A line of [DimensionTextAll] (`parent` empty) or [ParentDimensionTextAll]: element texts from a set."
struct VddText
    line::Int
    symbol::String
    parent::String
    dim::String
end

"A line of [ParentSubSets]: the subset `name` of `dim` has the members (`parent`, `dim`) of `symbol`."
struct VddSubset
    line::Int
    name::String
    symbol::String
    parent::String
    dim::String
end

"""
    VddDef

A Veda definition file as `gdx2veda` reads it, each item with its line: `database`, `dims` (long name
=> short name), `parents` (parent => its child dimensions), `sets_allowed`, `not0` (lower case),
`entries`, `texts`, `subsets`. The one in use is `TIMES2VEDA`.
"""
Base.@kwdef struct VddDef
    database::String
    dims::Vector{Pair{String,String}}
    parents::Vector{Pair{String,Vector{String}}}
    sets_allowed::Vector{String}
    not0::Vector{String}
    entries::Vector{VddEntry}
    texts::Vector{VddText}
    subsets::Vector{VddSubset}
end

"""
GAMS: times2veda.vdd L1-163, v4.9.8, as a table (the lines' own numbers in each item): the definition
of the `.vd` files of a deterministic TIMES run. `test/unit/test_rpt_vdwrite.jl` compares it with the
file itself when ENV["TIMESJL_TIMES_SOURCE"] gives the source, and with a checksum always.
"""
const TIMES2VEDA = VddDef(
        database="TIMES",                                                                    # L5-6
        dims=["Attribute" => "attr", "Commodity" => "c", "Process" => "p", "Period" => "t", "Region" => "r",
              "Vintage" => "v", "TimeSlice" => "s", "UserConstraint" => "uc_n"],             # L8-16
        parents=["Region" => ["Commodity", "Process", "UserConstraint"]],                    # L18-19
        sets_allowed=["Commodity", "Process", "UserConstraint"],                             # L22
        not0=["var_fin", "var_fout", "var_act", "var_actm", "var_cap", "var_capm", "cost_flo", "cost_act",
              "eq_cumflo", "eq_combal", "eq_combalm"],                                       # L25
        entries=[
            VddEntry(30, "VAR_Act", "par_actl", "value", ["r", "v", "t", "p", "s"]),
            VddEntry(31, "VAR_ActM", "par_actm", "value", ["r", "v", "t", "p", "s"]),
            VddEntry(32, "VAR_Cap", "par_capl", "value", ["r", "t", "p"]),
            VddEntry(33, "VAR_Cap", "par_pasti", "value", ["r", "t", "p", "v"]),
            VddEntry(34, "VAR_CapM", "par_capm", "value", ["r", "t", "p"]),
            VddEntry(35, "VAR_Ncap", "par_ncapl", "value", ["r", "t", "p"]),
            VddEntry(36, "VAR_NcapM", "par_ncapm", "value", ["r", "t", "p"]),
            VddEntry(37, "VAR_NcapR", "par_ncapr", "value", ["r", "t", "p", "uc_n"]),
            VddEntry(38, "VAR_FIn", "f_in", "value", ["r", "v", "t", "p", "c", "s"]),
            VddEntry(39, "VAR_FOut", "f_out", "value", ["r", "v", "t", "p", "c", "s"]),
            VddEntry(40, "VAR_FOut", "agg_out", "value", ["r", "t", "c", "s"]),
            VddEntry(41, "VAR_POut", "p_out", "value", ["r", "t", "p", "c", "s"]),
            VddEntry(42, "VAR_POut", "par_rtcs", "value", ["r", "t", "c", "s"]),
            VddEntry(43, "VAR_Comprd", "par_comprdl", "value", ["r", "t", "c", "s"]),
            VddEntry(44, "VAR_ComprdM", "par_comprdm", "value", ["r", "t", "c", "s"]),
            VddEntry(45, "VAR_Comnet", "par_comnetl", "value", ["r", "t", "c", "s"]),
            VddEntry(46, "VAR_ComnetM", "par_comnetm", "value", ["r", "t", "c", "s"]),
            VddEntry(47, "VAR_Eout", "par_eout", "value", ["r", "v", "t", "p", "c"]),
            VddEntry(48, "VAR_CumCst", "par_cumcst", "value", ["r", "v", "t", "uc_n", "c"]),
            VddEntry(50, "EQ_Combal", "eqg_combal", "level", ["r", "t", "c", "s"]),
            VddEntry(51, "EQ_CombalM", "par_combalem", "value", ["r", "t", "c", "s"]),
            VddEntry(52, "EQ_Combal", "eqe_combal", "level", ["r", "t", "c", "s"]),
            VddEntry(53, "EQ_CombalM", "par_combalgm", "value", ["r", "t", "c", "s"]),
            VddEntry(54, "EQ_Peak", "eq_peak", "level", ["r", "t", "c", "s"]),
            VddEntry(55, "EQ_PeakM", "par_peakm", "value", ["r", "t", "c", "s"]),
            VddEntry(56, "EQ_IreM", "par_ipric", "value", ["r", "t", "p", "c", "s", "uc_n"]),
            VddEntry(57, "EQ_Cumflo", "par_cumflol", "value", ["r", "p", "c", "v", "t"]),
            VddEntry(58, "EQ_CumfloM", "par_cumflom", "value", ["r", "p", "c", "v", "t"]),
            VddEntry(60, "PAR_Top", "par_top", "value", ["r", "t", "p", "c", "uc_n"]),
            VddEntry(61, "PAR_CapLO", "par_capbd", "value", ["r", "t", "p", "/LO/"]),
            VddEntry(62, "PAR_CapUP", "par_capbd", "value", ["r", "t", "p", "/UP/"]),
            VddEntry(63, "PAR_CapRet", "par_cumret", "value", ["r", "v", "t", "p"]),
            VddEntry(64, "Cap_New", "Cap_New", "value", ["r", "v", "p", "t", "uc_n"]),
            VddEntry(66, "Cost_Inv", "cst_invc", "value", ["r", "v", "t", "p", "uc_n"]),
            VddEntry(67, "Cost_Invx", "cst_invx", "value", ["r", "v", "t", "p", "uc_n"]),
            VddEntry(68, "Cost_Salv", "cst_salv", "value", ["r", "v", "p"]),
            VddEntry(69, "Cost_Dec", "cst_decc", "value", ["r", "v", "t", "p"]),
            VddEntry(70, "Cost_Fom", "cst_fixc", "value", ["r", "v", "t", "p"]),
            VddEntry(71, "Cost_Fixx", "cst_fixx", "value", ["r", "v", "t", "p"]),
            VddEntry(72, "Cost_Act", "cst_actc", "value", ["r", "v", "t", "p", "uc_n"]),
            VddEntry(73, "Cost_Flo", "cst_floc", "value", ["r", "v", "t", "p", "c"]),
            VddEntry(74, "Cost_Flox", "cst_flox", "value", ["r", "v", "t", "p", "c"]),
            VddEntry(75, "Cost_Com", "cst_comc", "value", ["r", "t", "c"]),
            VddEntry(76, "Cost_Comx", "cst_comx", "value", ["r", "t", "c"]),
            VddEntry(77, "Cost_Els", "cst_come", "value", ["r", "t", "c"]),
            VddEntry(78, "Cost_Dam", "cst_dam", "value", ["r", "t", "c"]),
            VddEntry(79, "Cost_ire", "cst_irec", "value", ["r", "v", "t", "p", "c"]),
            VddEntry(80, "Cost_NPV", "cst_pvp", "value", ["uc_n", "r", "p"]),
            VddEntry(81, "Cost_NPV", "cst_pvc", "value", ["uc_n", "r", "c"]),
            VddEntry(82, "Time_NPV", "cst_time", "value", ["r", "t", "s", "uc_n"]),
            VddEntry(83, "Val_Flo", "val_flo", "value", ["r", "v", "t", "p", "c"]),
            VddEntry(84, "ObjZ", "ObjZ", "level", []),
            VddEntry(85, "Reg_wobj", "reg_wobj", "value", ["r", "uc_n", "c"]),
            VddEntry(86, "Reg_obj", "reg_obj", "value", ["r"]),
            VddEntry(87, "Reg_irec", "reg_irec", "value", ["r"]),
            VddEntry(88, "Reg_ACost", "reg_acost", "value", ["r", "t", "uc_n"]),
            VddEntry(89, "User_con", "par_ucsl", "value", ["uc_n", "r", "t", "s"]),
            VddEntry(90, "User_conFXM", "par_ucsm", "value", ["uc_n", "r", "t", "s"]),
            VddEntry(91, "User_conFXM", "par_ucmrk", "value", ["r", "t", "uc_n", "c", "s"]),
            VddEntry(92, "User_DynbM", "par_ucrtp", "value", ["uc_n", "r", "t", "p", "c"]),
            VddEntry(93, "User_MaxBet", "par_ucmax", "value", ["uc_n", "r", "p", "c"]),
            VddEntry(95, "VAR_Climate", "CM_RESULT", "value", ["c", "uc_n", "t"]),
            VddEntry(96, "Dual_clic", "CM_MAXC_M", "value", ["c", "t"]),
            VddEntry(97, "VAR_Macro", "TM_RESULT", "value", ["c", "r", "t"]),
        ],
        texts=[
            VddText(101, "adesc", "", "attr"),
            VddText(102, "uc_n", "", "uc_n"),
            VddText(103, "sysuc", "", "uc_n"),
            VddText(104, "costagg", "", "uc_n"),
            VddText(105, "pluset", "", "uc_n"),
            VddText(106, "in_out", "", "uc_n"),
            VddText(107, "impexp", "", "uc_n"),
            VddText(108, "uc_grptype", "", "c"),
            VddText(109, "othcom", "", "c"),
            VddText(110, "all_ts", "", "s"),
            VddText(111, "nonset", "", "s"),
            VddText(112, "modlyear", "", "v"),
            VddText(113, "pastcv", "", "v"),
            VddText(114, "milestonyr", "", "t"),
            VddText(115, "nonset", "", "t"),
            VddText(119, "prc_desc", "r", "p"),
            VddText(120, "com_desc", "r", "c"),
            VddText(121, "reg_act", "r", "c"),
        ],
        subsets=[
            VddSubset(126, "DMD", "DMD", "r", "p"),
            VddSubset(127, "PRE", "PRE", "r", "p"),
            VddSubset(128, "PRW", "PRW", "r", "p"),
            VddSubset(129, "PRV", "PRV", "r", "p"),
            VddSubset(130, "REF", "REF", "r", "p"),
            VddSubset(131, "ELE", "ELE", "r", "p"),
            VddSubset(132, "CHP", "CHP", "r", "p"),
            VddSubset(133, "HPL", "HPL", "r", "p"),
            VddSubset(134, "STG", "RP_STG", "r", "p"),
            VddSubset(135, "STS", "RP_STS", "r", "p"),
            VddSubset(136, "NST", "RP_SGS", "r", "p"),
            VddSubset(137, "DISTR", "DISTR", "r", "p"),
            VddSubset(138, "IRE", "RP_IRE", "r", "p"),
            VddSubset(139, "IRELX", "RP_UX", "r", "p"),
            VddSubset(140, "IRENX", "IRE_DIST", "r", "p"),
            VddSubset(141, "RCAP", "PRC_RCAP", "r", "p"),
            VddSubset(142, "XTRACT", "XTRACT", "r", "p"),
            VddSubset(143, "RENEW", "RENEW", "r", "p"),
            VddSubset(145, "NRG", "NRG", "r", "c"),
            VddSubset(146, "DEM", "DEM", "r", "c"),
            VddSubset(147, "ENV", "ENV", "r", "c"),
            VddSubset(148, "MAT", "MAT", "r", "c"),
            VddSubset(149, "RES", "RES", "r", "c"),
            VddSubset(150, "COMM", "COMM", "r", "c"),
            VddSubset(151, "TRN", "TRN", "r", "c"),
            VddSubset(152, "AGR", "AGR", "r", "c"),
            VddSubset(153, "IND", "IND", "r", "c"),
            VddSubset(154, "OTH", "OTHD", "r", "c"),
            VddSubset(155, "ELC+", "NRGELC", "r", "c"),
            VddSubset(156, "HET+", "NRGHET", "r", "c"),
            VddSubset(157, "FOS+", "NRGFOS", "r", "c"),
            VddSubset(158, "REN+", "NRGREN", "r", "c"),
            VddSubset(159, "SYN+", "NRGSYN", "r", "c"),
            VddSubset(160, "UC_Const", "uc_r_each", "r", "uc_n"),
            VddSubset(161, "UC_Const", "uc_const", "r", "uc_n"),
            VddSubset(162, "UC_DynBD", "uc_dynbd", "r", "uc_n"),
            VddSubset(163, "UC_MarkS", "uc_marks", "r", "uc_n"),
        ])

# --- what the writer reads ----------------------------------------------------------------------

# A source of symbols: the state of the reports, or a dump folder as it is (the proof against GAMS's
# own `final/`). `_veda_info`: the manifest entry, `nothing` for a symbol it does not have.
_veda_info(st::ReportState, name) = rpt_has(st, name) ? _rpt_info(st, name) : nothing
_veda_records(st::ReportState, name) = rpt_records(st, name)
_veda_rank(st::ReportState) = st.rank

function _veda_info(d::Reference.ReferenceDump, name)
    info = get(d.symbols, uppercase(name), nothing)
    return info === nothing || info.kind != :alias ? info : _veda_info(d, info.alias_with)
end
_veda_records(d::Reference.ReferenceDump, name) = Reference.read_symbol(d, name)
_veda_rank(d::Reference.ReferenceDump) = Dict{String,Int}(label_key(u) => i for (i, u) in enumerate(d.uels))

"""
    veda_errors(src; vdd=TIMES2VEDA) -> Vector{String}

Why `write_veda` writes no file from these symbols: a symbol of [DataEntries] or of a text section that
is missing, a symbol of any section that has another dimension or kind than the definition needs. Empty
when the files can be written. `gdx2veda` writes no file either, but for the four shapes found, listed
at the head of src/report/vdwrite.jl (after rule V12), which no TIMES run has: for a
[ParentDimensionTextAll] set, for one, it has already written the `.vd` when it ends with code 1.
"""
function veda_errors(src; vdd::VddDef=TIMES2VEDA)
    out = String[]
    function check(line, name, n, kinds)
        info = _veda_info(src, name)
        if info === nothing
            push!(out, "L$line: no symbol $name")
        elseif info.dimension != n
            push!(out, "L$line: $name has dimension $(info.dimension), the definition $n")
        elseif !(info.kind in kinds)
            push!(out, "L$line: $name: $(info.kind), not $(join(kinds, " or "))")
        end
    end
    for e in vdd.entries
        check(e.line, e.symbol, length(e.index), e.column == "value" ? (:parameter,) : (:variable, :equation))
    end
    for t in vdd.texts
        check(t.line, t.symbol, isempty(t.parent) ? 1 : 2, (:set,))
    end
    for s in vdd.subsets            # a missing subset is no error (V10)
        _veda_info(src, s.symbol) === nothing || check(s.line, s.symbol, 2, (:set,))
    end
    return out
end

# --- numbers and labels -------------------------------------------------------------------------

"""
    veda_number(x) -> String

A number as `gdx2veda` writes it (rule V5): up to 15 significant digits without trailing zeros, plain
when 0.0001 <= |x| < 1e15 (`x` itself, before the rounding), else with an exponent: `564.8409`,
`1E15`, `4.19918093197414E-14`. An infinity is `+1e30` or `-1e30` (V4).
"""
function veda_number(x::Float64)
    x == 0.0 && return "0"
    isinf(x) && return x > 0 ? "+1e30" : "-1e30"
    a = abs(x)
    s = Base.Ryu.writeexp(a, 14)                # d.dddddddddddddde+XX
    p = findfirst('e', s)
    digits = String(rstrip(s[1] * s[3:p-1], '0'))
    e = parse(Int, s[p+1:end])
    n = length(digits)
    t = if 1e-4 <= a < 1e15
        e < 0 ? "0." * "0"^(-e - 1) * digits :
        n <= e + 1 ? digits * "0"^(e + 1 - n) : digits[1:e+1] * "." * digits[e+2:end]
    else
        (n == 1 ? digits : digits[1:1] * "." * digits[2:end]) * "E" * string(e)
    end
    return x < 0 ? "-" * t : t
end

"A stored value as `gdx2veda` writes it: `veda_number`, and the special values of rule V4."
function veda_number(x::Float64, sv::Reference.SpecialValue)
    sv == Reference.SV_EPS && return "0"
    sv == Reference.SV_NA && return "9999999999"
    sv == Reference.SV_UNDEF && return "8888888888"
    return veda_number(x)
end

# A label or text, byte for byte; the four characters `\xNN` of a byte from 0x80 as that byte.
function _veda_text(io::IO, s::AbstractString)
    occursin("\\x", s) || return (write(io, s); nothing)
    b = codeunits(s)
    i = 1
    while i <= length(b)
        x = i + 3 <= length(b) && b[i] == UInt8('\\') && b[i+1] == UInt8('x') ?
            tryparse(UInt8, String(b[i+2:i+3]); base=16) : nothing
        if x !== nothing && x >= 0x80
            write(io, x)
            i += 4
        else
            write(io, b[i])
            i += 1
        end
    end
    return nothing
end

function _veda_quoted(io::IO, s::AbstractString, q::Char='"')
    write(io, q)
    _veda_text(io, s)
    write(io, q)
    return nothing
end

# --- the three files ----------------------------------------------------------------------------

"""
    write_vd(io, src, run; vdd=TIMES2VEDA) -> Dict{String,Int}

The `.vd` file of the symbols of `src` (a `ReportState` or a `TIMES.Reference.ReferenceDump`): the
header, an empty line and the records (rules V1 to V7, V11). Returns the number of records written for
each attribute of the definition.
"""
function write_vd(io::IO, src, run::AbstractString; vdd::VddDef=TIMES2VEDA)
    _vd_header(io, run, vdd)
    shorts = last.(vdd.dims)[2:end]                                          # the attribute is written by itself
    written = Dict{String,Int}(e.attr => 0 for e in vdd.entries)
    for e in vdd.entries
        pos = Int[something(findfirst(==(s), e.index), 0) for s in shorts]
        literals = Tuple{Int,String}[(i, lowercase(x[2:end-1])) for (i, x) in enumerate(e.index) if startswith(x, "/")]
        written[e.attr] += _vd_records(io, _veda_records(src, e.symbol), e.attr, e.column, pos, literals,
                                       lowercase(e.attr) in vdd.not0)
    end
    return written
end

function _vd_header(io::IO, run, vdd::VddDef)
    longs = first.(vdd.dims)
    parents = ["$c: $p" for (p, cs) in vdd.parents for c in cs]
    for (k, v) in ("GDX2VEDAversion" => "2005-10-07", "ImportID" => "Scenario:" * run, "VEDAFlavor" => vdd.database,
                   "Dimensions" => join([longs; "PV"], ";"), "ParentDimensions" => join(parents, "; "),
                   "SetsAllowed" => join(vdd.sets_allowed, ";"),
                   "FieldSize" => join(longs .* ":63", ";") * ";PV:20", "NotIndexed" => "PV", "ValueDim" => "PV",
                   "DefaultValueDim" => "PV", "FieldSeparator" => ",", "TextDelim" => "\"")
        print(io, "*", lpad(k, 17), "- ", v, "\n")
    end
    print(io, "\n")
    return nothing
end

function _vd_records(io::IO, r::Reference.SymbolRecords{N}, attr::String, column::String, pos::Vector{Int},
                     literals::Vector{Tuple{Int,String}}, not0::Bool) where {N}
    if N == 0 && isempty(r.keys)                                             # V6
        not0 || print(io, "\"", attr, "\"", ",\"-\""^length(pos), ",0\n")
        return not0 ? 0 : 1
    end
    vals, svs = r.values[column], r.special[column]
    n = 0
    for (i, k) in enumerate(r.keys)
        all(l -> lowercase(k[l[1]]) == l[2], literals) || continue
        x = veda_number(vals[i], svs[i])
        not0 && x == "0" && continue
        _veda_quoted(io, attr)
        for p in pos
            write(io, ',')
            _veda_quoted(io, p == 0 ? "-" : k[p])
        end
        write(io, ',', x, '\n')
        n += 1
    end
    return n
end

# The dimensions the text and subset sections name, in the order of [Dimensions]: short => long.
_veda_dims(vdd::VddDef, items) = [s => l for (l, s) in vdd.dims if any(x -> x.dim == s, items)]

# The members of a set as (parent, element, text); the parent is "-" for a set of one index.
function _veda_members(src, name)
    r = _veda_records(src, name)
    return [(length(k) == 1 ? "-" : k[1], k[end], isempty(r.text) ? "" : r.text[i]) for (i, k) in enumerate(r.keys)]
end

"""
    write_vde(io, src; vdd=TIMES2VEDA) -> Int

The `.vde` file: the texts of the elements, then those of the subsets (rules V8, V9, V11). Returns the
number of lines.
"""
function write_vde(io::IO, src; vdd::VddDef=TIMES2VEDA)
    rank = _veda_rank(src)
    rk(x) = x == "-" ? 0 : get(rank, label_key(x), typemax(Int))
    n = 0
    for (short, long) in _veda_dims(vdd, vdd.texts)
        last_text = Dict{Tuple{String,String},NTuple{3,String}}()
        for t in vdd.texts
            t.dim == short || continue
            for (p, e, x) in _veda_members(src, t.symbol)
                last_text[(label_key(p), label_key(e))] = (p, e, isempty(x) ? e : x)           # V8: the last one
            end
        end
        for (p, e, x) in sort!(collect(values(last_text)); by=v -> (rk(v[2]), rk(v[1]), v[2], v[1]))
            _veda_line(io, long, p, e, x)
            n += 1
        end
    end
    for (short, long) in _veda_dims(vdd, vdd.subsets)
        for name in unique(s.name for s in Iterators.reverse(vdd.subsets) if s.dim == short)
            info = _veda_info(src, name)
            info === nothing && continue
            x = isempty(info.description) ? name : info.description
            _veda_line(io, long * "SET", "-", name, x, occursin('"', x) ? '\'' : '"')
            n += 1
        end
    end
    return n
end

"""
    write_vds(io, src; vdd=TIMES2VEDA) -> Int

The `.vds` file: the members of the subsets, the subsets of a dimension from the last of the
definition to the first (rules V10, V11). Returns the number of lines.
"""
function write_vds(io::IO, src; vdd::VddDef=TIMES2VEDA)
    rank = _veda_rank(src)
    rk(x) = get(rank, label_key(x), typemax(Int))
    n = 0
    for (short, long) in _veda_dims(vdd, vdd.subsets)
        subs = [s for s in vdd.subsets if s.dim == short]
        for name in unique(s.name for s in Iterators.reverse(subs))
            members = Dict{Tuple{String,String},Tuple{String,String}}()
            for s in subs
                (s.name == name && _veda_info(src, s.symbol) !== nothing) || continue
                for (p, e, _) in _veda_members(src, s.symbol)
                    get!(members, (label_key(p), label_key(e)), (p, e))
                end
            end
            for (p, e) in sort!(collect(values(members)); by=v -> (rk(v[2]), rk(v[1]), v[2], v[1]))
                _veda_line(io, long, p, name, e)
                n += 1
            end
        end
    end
    return n
end

function _veda_line(io::IO, a, b, c, d, q::Char='"')
    for x in (a, b, c)
        _veda_quoted(io, x)
        write(io, ',')
    end
    _veda_quoted(io, d, q)
    write(io, '\n')
    return nothing
end

"""
    VedaWritten

What [`write_veda`](@ref) did: the folder, the run's name, the records per attribute (`attrs`, in
`.vd`), the lines of each file (`lines`), and `errors` ([`veda_errors`](@ref)): when there is one, no
file was written. `gdx2veda` writes none either, but for the shapes `veda_errors` names: it has already
written the `.vd` when a [ParentDimensionTextAll] set is the error.
"""
struct VedaWritten
    dir::String
    run::String
    attrs::Dict{String,Int}
    lines::Dict{Symbol,Int}
    errors::Vector{String}
end

"""
    write_veda(src, dir, run; vdd=TIMES2VEDA) -> VedaWritten

Write `<run>.vd`, `<run>.vde` and `<run>.vds` in the folder `dir` from the report parameters and sets of
`src`, a [`ReportState`](@ref) after the reports (or a `TIMES.Reference.ReferenceDump`, GAMS's own
`final/`), as `gdx2veda` writes them from the run's GDX file with times2veda.vdd (GAMS:
times2veda.vdd L1-163, v4.9.8; the rules are at the head of src/report/vdwrite.jl). Compare them with
a reference's `vd/` with [`compare_veda`](@ref). Not called by `run_model` yet (M1.6 change 18).
"""
function write_veda(src, dir::AbstractString, run::AbstractString; vdd::VddDef=TIMES2VEDA)
    errs = veda_errors(src; vdd)
    isempty(errs) || return VedaWritten(String(dir), String(run), Dict{String,Int}(), Dict{Symbol,Int}(), errs)
    mkpath(dir)
    file(f, ext) = open(f, joinpath(dir, run * ext), "w")
    attrs = file(io -> write_vd(io, src, run; vdd), ".vd")
    lines = Dict(:vd => sum(values(attrs); init=0), :vde => file(io -> write_vde(io, src; vdd), ".vde"),
                 :vds => file(io -> write_vds(io, src; vdd), ".vds"))
    return VedaWritten(String(dir), String(run), attrs, lines, errs)
end
