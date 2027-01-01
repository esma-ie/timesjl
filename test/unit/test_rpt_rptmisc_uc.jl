# M1.6 change 13 (docs/m16-plan.md, "The changes", row 13): rptmisc.rpt L163-192, TIMES v4.9.8
# (src/report/rptmisc_uc.jl, `rptmisc_uc!`): user-constraint levels and marginals, UCMAX.
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: two regions (and IMPEXP, a member
#    of ALL_R that is not in R), the milestone years 2010 and 2020 (2000 is not in T), the user
#    constraints U1 to U3. The expected values are worked out by hand from the GAMS statements.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders, `;` between them), not in CI:
#    the report steps up to `RPTMISC_UC_STEP` on `postsolve/` against `final/` (layer 4, 1e-6 and
#    exact), with the symbols of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt supplied first, as in
#    test_rpt_rptmisc2.jl.

using Test, JSON
using TIMES: TIMES, ReportState, postsolve_state, run_reports!, layer4, rpt_records, rpt_level, rpt_marginal, rpt_set, rpt_param,
             rpt_put!, rpt_put_attr!, GamsParam, GamsSet, gv, rptmisc_uc!, rptmisc_var_uc, RPTMISC_UC_STEP, RPTMISC_STEP_1,
             RPTMISC_STEP_2, RPTLITE_STEP, RPTLITE_FLOWS_STEP
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module RptUcHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow
const VC = TIMES.Reference.VALUE_COLUMNS

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
labels => value), (name, :variable or :equation, domain, labels => (level, marginal)) (a free
variable, a `=G=` equation) or (name, :alias, target); `:eps` is EPS.
"""
function write_dump(dir, syms)
    entries, seen = Any[], String[]
    num(x) = x === :eps ? -0.0 : Float64(x)
    sv(x) = Int8(x === :eps ? Int(TIMES.Reference.SV_EPS) : 0)
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"],
                                "description" => "", "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, domain, recs = s
        ks = [kind == :set ? r : r.first for r in recs]
        foreach(l -> l in seen || push!(seen, l), Iterators.flatten(ks))
        cols = Pair{Symbol,Any}[Symbol("d", i) => String[k[i] for k in ks] for i in 1:length(domain)]
        if kind == :set
            push!(cols, :element_text => String["" for _ in recs])
        else
            free = kind == :variable
            of(r, c) = kind == :parameter ? r.second : c == "level" ? r.second[1] : c == "marginal" ? r.second[2] :
                       c == "lower" ? (free ? -Inf : 0.0) : c == "upper" ? Inf : 1.0
            for c in VC[kind]
                push!(cols, Symbol(c) => Float64[num(of(r, c)) for r in recs], Symbol(c, "__sv") => Int8[sv(of(r, c)) for r in recs])
            end
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "free" : kind == :equation ? "geq" : "",
                            "dimension" => length(domain), "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow", "symbols" => entries))
    end
    return dir
end
end # module RptUcHelpers

# The state before rptmisc.rpt L164. `var_uc`: whether UC_RHSMAP has the 5 indices of VAR_UC YES;
# `ucmax`: whether ucbet.vda was included (UC_GMAX is declared); `opt`: the records of RPT_OPT;
# `ucsl`: what PAR_UCSL holds already; `s`: the parameters of the form with `%1` = S; `old`: a level
# VAR_UC('SOLVE_STATUS') holds already.
function ruc_state(; var_uc=true, ucmax=true, opt=[], ucsl=[], s=false, old=nothing, modelstat=1.0, extra=[])
    pre, w = s ? ("S", ["ALLSOW"]) : ("", String[])
    dir = RptUcHelpers.write_dump(mktempdir(), vcat([
        ("ALL_REG", :set, ["*"], [("IMPEXP",), ("REG1",), ("REG2",)]), ("ALL_R", :alias, "ALL_REG"),
        ("REG", :set, ["ALL_REG"], [("REG1",), ("REG2",)]), ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("2000",), ("2010",), ("2020",)]), ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("WD",)]), ("S", :alias, "ALL_TS"), ("ANNUAL", :set, ["ALL_TS"], [("ANNUAL",)]),
        ("PRC", :set, ["*"], [("P1",), ("P2",)]), ("P", :alias, "PRC"), ("COM", :set, ["*"], [("C1",), ("C2",), ("ACT",)]), ("C", :alias, "COM"),
        ("UC_N", :set, ["*"], [("SOLVE_STATUS",), ("U1",), ("U2",), ("U3",)]),
        ("UC_RHSMAP", :set, vcat(["REG", "T", "UC_N", "*", "S"], var_uc ? String[] : ["LIM"]), []),
        ("RPT_OPT", :parameter, ["*", "*"], opt),
        ("R_DF", :parameter, ["R", "ALLYEAR"], [("REG1", "2010") => 2.0, ("REG1", "2020") => :eps, ("REG2", "2010") => 0.5]),   # none for REG2, 2020
        ("UC_R_SUM", :set, ["ALL_R", "UC_N"], [("IMPEXP", "U1"), ("REG1", "U1"), ("REG2", "U1"), ("REG1", "U2"), ("REG2", "U2"), ("REG2", "U3")]),
        ("UC_R_EACH", :set, ["ALL_R", "UC_N"], [("REG1", "U1"), ("REG1", "U3"), ("REG2", "U2"), ("IMPEXP", "U1"), ("IMPEXP", "U2")]),
        ("UC_TS_EACH", :set, ["ALL_R", "UC_N", "ALL_TS"],
         [("REG1", "U1", "ANNUAL"), ("REG2", "U1", "WD"), ("IMPEXP", "U1", "WD"), ("REG2", "U3", "ANNUAL")]),
        ("VAR_UC", :variable, ["UC_N"], vcat(old === nothing ? [] : [("SOLVE_STATUS",) => (old, 0.0)],
                                             [("U1",) => (5.0, -3.0), ("U2",) => (:eps, :eps), ("U3",) => (0.0, 4.0)])),
        ("VAR_UCR", :variable, ["UC_N", "R"], [("U1", "REG1") => (7.0, 0.25), ("U2", "REG2") => (0.0, -1.0)]),
        ("VAR_UCT", :variable, ["UC_N", "T"], [("U1", "2010") => (1.5, 3.0), ("U2", "2020") => (-2.0, 8.0), ("U3", "2010") => (0.0, :eps)]),
        ("VAR_UCRT", :variable, ["UC_N", "R", "T"],
         [("U1", "REG1", "2010") => (0.05, 10.0), ("U1", "REG1", "2020") => (:eps, 2.0), ("U1", "REG2", "2020") => (-0.05, 1.0),
          ("U2", "REG1", "2010") => (0.1, 0.0)]),
        ("VAR_UCTS", :variable, ["UC_N", "T", "S"],
         [("U1", "2010", "ANNUAL") => (0.0, 5.0), ("U1", "2010", "WD") => (0.01, 6.0), ("U2", "2010", "WD") => (9.0, 0.0),
          ("U3", "2010", "ANNUAL") => (0.0, -4.0), ("U3", "2010", "WD") => (0.0, -1.0)]),
        ("VAR_UCRTS", :variable, ["UC_N", "R", "T", "S"],
         [("U1", "REG1", "2010", "ANNUAL") => (3.0, :eps), ("U1", "REG2", "2010", "WD") => (-0.02, 4.0), ("U2", "REG1", "2010", "WD") => (-7.0, 0.0),
          ("U3", "REG1", "2010", "WD") => (0.0, 1.5)]),
        (pre * "PAR_UCSL", :parameter, vcat(w, ["UC_N", "*", "*", "*"]), ucsl),
        (pre * "PAR_UCSM", :parameter, vcat(w, ["UC_N", "*", "*", "*"]), []),
        (pre * "PAR_UCMAX", :parameter, vcat(w, ["UC_N", "ALL_R", "*", "C"]), []),
        ("EQG_UCMAX", :equation, ["UC_N", "ALL_R", "*", "C", "*"], !ucmax ? [] :
         [("U1", "REG1", "N", "C1", "N") => (2.0, 0.0), ("U1", "REG2", "N", "C1", "N") => (1.0, 0.0), ("U1", "IMPEXP", "N", "C2", "N") => (5.0, 0.0),
          ("U1", "REG1", "P1", "ACT", "EACH") => (3.0, 0.0), ("U1", "REG2", "P1", "ACT", "EACH") => (0.5, 0.0),
          ("U3", "REG1", "P2", "ACT", "EACH") => (-2.5, 0.0), ("U2", "IMPEXP", "N", "C1", "N") => (4.0, 0.0)])],
        ucmax ? [("UC_GMAX", :set, ["UC_N", "ALL_R", "*", "C", "*"],
         [("U1", "REG1", "N", "C1", "N"), ("U1", "REG2", "N", "C1", "N"), ("U1", "IMPEXP", "N", "C2", "N"),
          ("U1", "REG1", "P1", "ACT", "EACH"), ("U1", "REG2", "P1", "ACT", "EACH"), ("U3", "REG1", "P2", "ACT", "EACH"),
          ("U2", "REG2", "P1", "ACT", "EACH"), ("U2", "REG1", "N", "C1", "N"), ("U2", "IMPEXP", "N", "C1", "N"),
          # in no statement: a process under N, 'N' under EACH, a label that is no process under EACH
          ("U1", "REG1", "P1", "C1", "N"), ("U1", "REG1", "N", "C2", "EACH"), ("U1", "REG1", "WD", "C1", "EACH")])] : [], extra))
    return ReportState(dir; labels=String[], modelstat)
end
function ruc_vals(st, n)
    r = rpt_records(st, n)
    return Dict{Any,Any}(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end

const RUC_NONE = "NONE"
# L168-174, worked out by hand: every level of the state above that is a value or EPS
const RUC_SL = Dict{Any,Any}(
    ("SOLVE_STATUS", RUC_NONE, RUC_NONE, RUC_NONE) => 1.0,                                    # L168-169
    ("U1", RUC_NONE, RUC_NONE, RUC_NONE) => 5.0, ("U2", RUC_NONE, RUC_NONE, RUC_NONE) => :eps,    # L169 (U3 has level 0)
    ("U1", "REG1", RUC_NONE, RUC_NONE) => 7.0,                                                # L170
    ("U1", RUC_NONE, "2010", RUC_NONE) => 1.5, ("U2", RUC_NONE, "2020", RUC_NONE) => -2.0,       # L171
    ("U1", "REG1", "2010", RUC_NONE) => 0.05, ("U1", "REG1", "2020", RUC_NONE) => :eps,          # L172
    ("U1", "REG2", "2020", RUC_NONE) => -0.05, ("U2", "REG1", "2010", RUC_NONE) => 0.1,
    ("U1", RUC_NONE, "2010", "WD") => 0.01, ("U2", RUC_NONE, "2010", "WD") => 9.0,               # L173
    ("U1", "REG1", "2010", "ANNUAL") => 3.0, ("U1", "REG2", "2010", "WD") => -0.02, ("U2", "REG1", "2010", "WD") => -7.0)   # L174
# L176-183
const RUC_SM = Dict{Any,Any}(
    ("U1", "REG2", "2010", "ANNUAL") => 1.5,          # L176: 3*0.5 (REG1's 3*2 is replaced by L177, then by L183)
    ("U2", "REG1", "2020", "ANNUAL") => :eps,         # L176: 8*EPS; REG2 has no R_DF in 2020: 8*0, no record
    ("U3", "REG2", "2010", "ANNUAL") => -2.0,         # L176 EPS*0.5 = EPS, then L177 -4*0.5; no UCRTS
    ("U3", RUC_NONE, "2010", "ANNUAL") => -4.0,       # L182
    ("U1", "REG1", "2010", "ANNUAL") => :eps,         # L176 6, L177 5*2 = 10, L183 EPS*2 = EPS, the last one
    ("U1", "REG2", "2010", "WD") => 2.0,              # L177 6*0.5 = 3, then L183 4*0.5
    ("U1", RUC_NONE, RUC_NONE, RUC_NONE) => -3.0, ("U2", RUC_NONE, RUC_NONE, RUC_NONE) => :eps, ("U3", RUC_NONE, RUC_NONE, RUC_NONE) => 4.0,  # L178
    ("U1", "REG1", RUC_NONE, RUC_NONE) => 0.25, ("U2", "REG2", RUC_NONE, RUC_NONE) => -1.0,       # L179
    ("U1", RUC_NONE, "2010", RUC_NONE) => 3.0, ("U2", RUC_NONE, "2020", RUC_NONE) => 8.0, ("U3", RUC_NONE, "2010", RUC_NONE) => :eps,   # L180
    ("U1", "REG1", "2010", RUC_NONE) => 20.0, ("U1", "REG1", "2020", RUC_NONE) => :eps,          # L181: 10*2, 2*EPS; REG2, 2020: 1*0
    ("U1", RUC_NONE, "2010", "ANNUAL") => 5.0, ("U1", RUC_NONE, "2010", "WD") => 6.0, ("U3", RUC_NONE, "2010", "WD") => -1.0,          # L182
    ("U3", "REG1", "2010", "WD") => 3.0)              # L183: 1.5*2
# L187-190
const RUC_MX = Dict{Any,Any}(
    ("U1", "REG2", "-", "C1") => 4.0,                 # L187: 5-1 (IMPEXP, C2: 5-5 = 0, no record)
    ("U2", "REG1", "-", "C1") => :eps, ("U2", "IMPEXP", "-", "C1") => -4.0,   # L187: EPS-0, EPS-4 (UC_R_EACH has IMPEXP, which is not in R: no L189)
    ("U1", "REG2", "P1", "ACT") => 4.5,               # L188: 5-0.5
    ("U1", "REG1", "-", "C1") => 5.0,                 # L187 5-2 = 3, then L189 7-2
    ("U1", "REG1", "P1", "ACT") => 4.0,               # L188 5-3 = 2, then L190 7-3
    ("U3", "REG1", "P2", "ACT") => 2.5)               # L190: 0-(-2.5); (U2,REG2,P1,ACT): L188 EPS-0 = EPS, then L190 0-0 removes it

@testset "rptmisc.rpt L168-190 on a hand-made dump, VAR_UC YES" begin
    st = rptmisc_uc!(ruc_state())
    @test rptmisc_var_uc(st)
    @test ruc_vals(st, "PAR_UCSL") == RUC_SL
    @test ruc_vals(st, "PAR_UCSM") == RUC_SM
    @test ruc_vals(st, "PAR_UCMAX") == RUC_MX
    # L168: the variable itself; the new record has a free variable's bounds, the others keep theirs
    @test rpt_level(st, "VAR_UC").values == Dict(("SOLVE_STATUS",) => 1.0, ("U1",) => 5.0, ("U2",) => 0.0)
    r = rpt_records(st, "VAR_UC")
    i = findfirst(==(("SOLVE_STATUS",)), r.keys)
    @test (r.values["marginal"][i], r.values["lower"][i], r.values["upper"][i]) == (0.0, -Inf, Inf)
    @test rpt_marginal(st, "VAR_UC").values == Dict(("U1",) => -3.0, ("U2",) => 0.0, ("U3",) => 4.0)
    # another status; an old level is replaced; a status of 0 assigns nothing (`$=`)
    status(; kw...) = get(ruc_vals(rptmisc_uc!(ruc_state(; kw...)), "PAR_UCSL"), ("SOLVE_STATUS", "NONE", "NONE", "NONE"), nothing)
    @test status(modelstat=8.0) == 8.0
    @test status(modelstat=2.0, old=9.0) == 2.0
    @test status(modelstat=0.0) === nothing
    @test status(modelstat=0.0, old=9.0) == 9.0
    @test_throws "modelstat" rptmisc_uc!(ruc_state(modelstat=NaN))
    # %SYSPREFIX%
    @test rpt_level(rptmisc_uc!(ruc_state(); sysprefix="X"), "VAR_UC").values[("XSOLVE_STATUS",)] == 1.0
end

@testset "rptmisc.rpt L166 and L186, the compile-time jumps" begin
    # VAR_UC not YES: L168-190 are not compiled (the model status is not read), L192 is
    pre = [("U1", "REG1", "2010", "WD") => 0.03, ("U1", "REG1", "2010", "NONE") => 0.5]
    st = rptmisc_uc!(ruc_state(var_uc=false, modelstat=NaN, ucsl=pre, opt=[("UCN", "9") => 0.1]))
    @test !rptmisc_var_uc(st)
    @test ruc_vals(st, "PAR_UCSL") == Dict(("U1", "REG1", "2010", "NONE") => 0.5)
    @test isempty(ruc_vals(st, "PAR_UCSM")) && isempty(ruc_vals(st, "PAR_UCMAX"))
    @test !haskey(rpt_level(st, "VAR_UC").values, ("SOLVE_STATUS",))
    # EQG_UCMAX declared only (no UC_GMAX): no PAR_UCMAX, the rest as before
    st = rptmisc_uc!(ruc_state(ucmax=false))
    @test isempty(ruc_vals(st, "PAR_UCMAX")) && ruc_vals(st, "PAR_UCSL") == RUC_SL && ruc_vals(st, "PAR_UCSM") == RUC_SM
end

@testset "rptmisc.rpt L192, the filter of small levels" begin
    sl(z; kw...) = ruc_vals(rptmisc_uc!(ruc_state(; opt=[("UCN", "9") => z], kw...)), "PAR_UCSL")
    small = [("U1", "REG1", "2010", "NONE"), ("U1", "REG1", "2020", "NONE"), ("U1", "REG2", "2020", "NONE"), ("U1", "REG2", "2010", "WD")]
    # 0.05, EPS, -0.05 and -0.02 go; the small levels without a region or a year (EPS of U2, 0.01) stay
    @test sl(0.06) == filter(p -> !(p.first in small), RUC_SL)
    # strictly below: -0.05, 0.05 stay at 0.05, and 0.1 at 0.1
    @test sl(0.05) == filter(p -> !(p.first in small[[2, 4]]), RUC_SL)
    @test sl(0.1) == sl(0.06)
    # an option that is not above 0: EPS, a negative number
    @test sl(:eps) == RUC_SL && sl(-1.0) == RUC_SL
    # another option's 9 is not read
    @test ruc_vals(rptmisc_uc!(ruc_state(opt=[("ACT", "9") => 0.06])), "PAR_UCSL") == RUC_SL
    # an entry of a year outside T, or of a region outside R, stays
    out = [("U1", "REG1", "2000", "WD") => 0.01, ("U1", "IMPEXP", "2010", "WD") => 0.01]
    @test sl(0.06; ucsl=out) == merge(filter(p -> !(p.first in small), RUC_SL), Dict(out))
    # the parameters without a small level are not touched by the filter
    @test ruc_vals(rptmisc_uc!(ruc_state(opt=[("UCN", "9") => 0.1])), "PAR_UCSM") == RUC_SM
end

@testset "rptmisc.rpt L166-192 with %1 = S and %2 = '1', and what is refused" begin
    one_(d) = Dict{Any,Any}(("1", k...) => x for (k, x) in d)
    st = rptmisc_uc!(ruc_state(s=true); prefix="S", index2="1")
    @test ruc_vals(st, "SPAR_UCSL") == one_(RUC_SL) && ruc_vals(st, "SPAR_UCSM") == one_(RUC_SM) && ruc_vals(st, "SPAR_UCMAX") == one_(RUC_MX)
    # L192 filters the entries of the first index '1' only
    other = [("2", "U1", "REG1", "2010", "WD") => 0.01]
    st = rptmisc_uc!(ruc_state(s=true, ucsl=other, opt=[("UCN", "9") => 0.06]); prefix="S", index2="1")
    @test ruc_vals(st, "SPAR_UCSL")[("2", "U1", "REG1", "2010", "WD")] == 0.01
    @test !haskey(ruc_vals(st, "SPAR_UCSL"), ("1", "U1", "REG1", "2010", "NONE"))
    @test_throws "both arguments" rptmisc_uc!(ruc_state(); prefix="S")
    @test_throws "both arguments" rptmisc_uc!(ruc_state(); index2="1")
    @test_throws "rptmain.stc" rptmisc_uc!(ruc_state(extra=[("SW_UNPB", :parameter, ["*", "*"], [])]))
    @test RPTMISC_UC_STEP[2] == "rptmisc.rpt L163-192"
    @test ruc_vals(run_reports!(ruc_state(); steps=[RPTMISC_UC_STEP]), "PAR_UCSM") == RUC_SM
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rptmisc_uc! on postsolve/ against final/ (layer 4): $ref" begin
            fin = joinpath(ref, "final")
            f = load_dump(fin)
            st = run_reports!(postsolve_state(ref); steps=[RPTLITE_STEP, RPTLITE_FLOWS_STEP])
            # what rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt leave (as in test_rpt_rptmisc2.jl)
            l, pa = rpt_level(st, "VAR_NCAP"), rpt_param(st, "NCAP_PASTI")
            d = Dict{NTuple{3,String},Float64}()
            for k in rpt_set(st, "RTP").keys                 # rpt_obj.rpt L12
                x = gv(l, k) + gv(pa, k)
                iszero(x) || (d[k] = x.v)
            end
            rpt_put!(st, "RTP_CAPVL", GamsParam{3}("RTP_CAPVL", collect(keys(d)), d))
            rpt_put!(st, "NCAP_YES", GamsSet(read_symbol(f, "NCAP_YES")))
            rpt_put!(st, "COEF_OBJINV", GamsParam(read_symbol(f, "COEF_OBJINV")))
            rpt_put_attr!(st, "VAR_NCAP", "marginal", TIMES._column_param("VAR_NCAP", read_symbol(f, "VAR_NCAP"), "marginal"))
            rpt_put_attr!(st, "VAR_SCAP", "level", TIMES._column_param("VAR_SCAP", read_symbol(f, "VAR_SCAP"), "level"))
            run_reports!(st; steps=[RPTMISC_STEP_1, RPTMISC_STEP_2, RPTMISC_UC_STEP])
            for rtol in (1e-6, 0.0)
                stat = Dict(x.name => x.status for x in layer4(st, fin; rtol).symbols)
                @test all(n -> stat[n] in (:pass, :unchanged), ["VAR_UC", "PAR_UCSL", "PAR_UCSM", "PAR_UCMAX"])
            end
        end
    end
end
