# M1.6 change 20 (docs/m16-plan.md, "The changes", row 20): par_uc.rpt and rptlite.rpt L161-164, TIMES
# v4.9.8 (src/report/par_uc.jl, `par_uc!`, `par_uc_rptlite!`): the user-constraint marginals of a run
# with %VAR_UC% not YES.
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: two regions, the milestone years 2010
#    and 2020 (2000 is not in T), the user constraints U1 to U3. The expected values are worked out by
#    hand from the GAMS statements. Entries where two rows meet (a static and a dynamic one, two levels
#    of TSL) do not come from TIMES data (ppmain.mod L1177); GAMS's own lines treat them so.
# 2. What tells %VAR_UC%: the dimension of UC_RHSMAP, in a dump and in TIMES.jl's own model.
# 3. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders, `;` between them), not in CI: the
#    step on `postsolve/` against `final/` (layer 4, 1e-6 and exact), and on GAMS's state with the
#    other solver (`final_highs/`), where there is one.

using Test, JSON
using TIMES: TIMES, ReportState, postsolve_state, run_reports!, layer4, rpt_records, rpt_set, rpt_has, rpt_clear!, rptmisc_var_uc, par_uc!,
             par_uc_rptlite!, PAR_UC_STEP, TimesModel, gput!, gset, GamsSet, coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!,
             coef_shp!, coef_ext!, prepret_decl!, eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!
using TIMES.Reference: SV_EPS
import TOML

module ParUcHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow
const VC = TIMES.Reference.VALUE_COLUMNS

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
labels => value), (name, :equation, domain, labels => marginal) or (name, :alias, target); `:eps` is EPS.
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
            of(r, c) = c in ("value", "marginal") ? r.second : c in ("level", "scale") ? 1.0 : 0.0
            for c in VC[kind]
                push!(cols, Symbol(c) => Float64[num(of(r, c)) for r in recs], Symbol(c, "__sv") => Int8[sv(of(r, c)) for r in recs])
            end
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :equation ? "geq" : "",
                            "dimension" => length(domain), "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow", "symbols" => entries))
    end
    return dir
end
end # module ParUcHelpers

const PUC_DOMAINS = ["UC" => ["UC_N"], "UCR" => ["R", "UC_N"], "UCT" => ["UC_N", "T"], "UCRT" => ["R", "T", "UC_N"], "UCTS" => ["UC_N", "T", "S"],
                     "UCRS" => ["R", "T", "UC_N", "TSL", "S"], "UCRTS" => ["R", "T", "UC_N", "S"], "UCSU" => ["UC_N", "T"],
                     "UCSUS" => ["UC_N", "T", "S"], "UCRSUS" => ["R", "T", "UC_N", "S"], "UCRSU" => ["R", "T", "UC_N"]]

# The EQE_ marginals of the hand-made state; EQG_ and EQL_ are given by the tests. 0.0 is a row without a marginal.
const PUC_EQE = Dict(
    "UC" => [("U1",) => -3.0, ("U2",) => :eps, ("U3",) => 0.0],
    "UCT" => [("U1", "2010") => 1.5, ("U1", "2020") => 2.5, ("U2", "2010") => 3.5],
    "UCTS" => [("U1", "2010", "WD") => 4.0, ("U1", "2010", "WN") => 4.5, ("U1", "2020", "ANNUAL") => 5.0],
    "UCSU" => [("U1", "2020") => -6.0, ("U2", "2010") => 0.0, ("U3", "2020") => 7.0],
    "UCSUS" => [("U1", "2010", "WN") => :eps, ("U3", "2010", "WD") => 8.0],
    "UCR" => [("REG1", "U1") => 9.0, ("REG2", "U2") => :eps, ("REG2", "U3") => 0.0],
    "UCRT" => [("REG1", "2010", "U1") => 10.0, ("REG1", "2020", "U1") => 11.0, ("REG2", "2010", "U2") => :eps],
    "UCRSU" => [("REG1", "2020", "U1") => 12.0, ("REG2", "2020", "U3") => 3.0, ("REG1", "2010", "U1") => 0.0],
    "UCRTS" => [("REG1", "2010", "U1", "WD") => 14.0, ("REG1", "2010", "U1", "WN") => 15.0, ("REG1", "2010", "U1", "ANNUAL") => 16.0],
    "UCRSUS" => [("REG1", "2010", "U1", "WN") => 17.0, ("REG2", "2020", "U3", "WN") => 3.0, ("REG2", "2020", "U2", "WD") => 18.0],
    "UCRS" => [("REG2", "2010", "U3", "SEASON", "WD") => 19.0, ("REG2", "2010", "U3", "DAYNITE", "WD") => 20.0,
               ("REG2", "2010", "U3", "ANNUAL", "WD") => 21.0, ("REG2", "2020", "U2", "WEEKLY", "WD") => :eps])

const PUC_PVT = [("REG1", "2010") => 4.0, ("REG1", "2020") => 0.5, ("REG2", "2010") => 2.0, ("REG2", "2020") => 10.0]

function puc_state(; var_uc=false, rhsmap=true, eqg=Dict(), eql=Dict(), eqe=PUC_EQE, pvt=PUC_PVT, old=[], rtus=[], urts=[], annual=[("ANNUAL",)])
    eqs = [(e * "_" * f, :equation, d, get(m, f, [])) for (e, m) in (("EQE", eqe), ("EQG", eqg), ("EQL", eql)) for (f, d) in PUC_DOMAINS]
    uc = ["UC_N", "*", "*", "*"]
    dir = ParUcHelpers.write_dump(mktempdir(), vcat([
        ("ALL_REG", :set, ["*"], [("IMPEXP",), ("REG1",), ("REG2",)]), ("REG", :set, ["ALL_REG"], [("REG1",), ("REG2",)]), ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("0",), ("2000",), ("2010",), ("2020",)]), ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"), ("ALL_TS", :set, ["*"], [("ANNUAL",), ("WD",), ("WN",)]), ("S", :alias, "ALL_TS"),
        ("ANNUAL", :set, ["ALL_TS"], annual), ("TSLVL", :set, ["*"], [("ANNUAL",), ("SEASON",), ("WEEKLY",), ("DAYNITE",)]),
        ("TSL", :alias, "TSLVL"), ("UC_N", :set, ["*"], [("U1",), ("U2",), ("U3",)]),
        ("COEF_PVT", :parameter, ["R", "T"], pvt), ("PAR_RTUS", :parameter, ["R", "YEAR", "UC_N", "S"], rtus),
        ("PAR_URTS", :parameter, ["UC_N", "R", "YEAR", "S"], urts),
        ("PAR_UCSM", :parameter, uc, old), ("SPAR_UCSM", :parameter, vcat("ALLSOW", uc), [("1", k...) => x for (k, x) in old]),
        ("PAR_UCFXM", :parameter, uc, [])],
        rhsmap ? [("UC_RHSMAP", :set, vcat(["REG", "T", "UC_N", "*", "S"], var_uc ? String[] : ["BD"]), [])] : [], eqs))
    return ReportState(dir; labels=String[])
end
function puc_vals(st, n)
    r = rpt_records(st, n)
    return Dict{Any,Any}(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end

const PUC_N = "NONE"
# The state above with EQE_ rows alone, worked out by hand
const PUC_E = Dict{Any,Any}(
    ("U1", PUC_N, PUC_N, PUC_N) => -3.0, ("U2", PUC_N, PUC_N, PUC_N) => :eps,                       # L12 (U3: no marginal)
    ("U1", PUC_N, "2010", PUC_N) => 1.5, ("U2", PUC_N, "2010", PUC_N) => 3.5,                       # L13 (L15 has no marginal for U2)
    ("U1", PUC_N, "2010", "WD") => 4.0, ("U1", PUC_N, "2020", "ANNUAL") => 5.0,                     # L14
    ("U1", PUC_N, "2020", PUC_N) => -6.0, ("U3", PUC_N, "2020", PUC_N) => 7.0,                      # L15, U1 over 2.5 of L13
    ("U1", PUC_N, "2010", "WN") => :eps, ("U3", PUC_N, "2010", "WD") => 8.0,                        # L16, U1 over 4.5 of L14
    ("U1", "REG1", PUC_N, PUC_N) => 9.0, ("U2", "REG2", PUC_N, PUC_N) => :eps,                      # L18, L22: not undiscounted
    ("U1", "REG1", "2010", PUC_N) => 2.5, ("U2", "REG2", "2010", PUC_N) => :eps,                    # L19, L23: 10/4, EPS/2
    ("U1", "REG1", "2020", PUC_N) => 24.0, ("U3", "REG2", "2020", PUC_N) => 3.0 * (1 / 10.0),       # L20, L23: 12/0.5 (over 11)
    ("U1", "REG1", "2010", "WD") => 3.5, ("U1", "REG1", "2010", "ANNUAL") => 4.0,                   # L24, L28: 14/4, 16/4
    ("U1", "REG1", "2010", "WN") => 4.25, ("U3", "REG2", "2020", "WN") => 3.0 * (1 / 10.0),         # L25: 17/4 (over 15); 3/10
    ("U3", "REG2", "2010", "WD") => 10.0,                                                           # L26: DAYNITE's 20/2, the last level
    ("U2", "REG2", "2020", "WD") => :eps)                                                           # L26: EPS over 18 of L25

@testset "par_uc.rpt L10-29 on a hand-made dump, one include" begin
    st = par_uc!(puc_state(), "SM", "EQE")
    @test puc_vals(st, "PAR_UCSM") == PUC_E
    @test isempty(puc_vals(st, "PAR_RTUS")) && isempty(puc_vals(st, "PAR_URTS"))                    # L27, L29
    # L23, L28: x*(1/a), not x/a
    @test 3.0 * (1 / 10.0) != 3.0 / 10.0
    # the suffix is the include's; the others stay as they are
    st = par_uc!(puc_state(), "FXM", "EQE")
    @test puc_vals(st, "PAR_UCFXM") == PUC_E && isempty(puc_vals(st, "PAR_UCSM"))
    # an entry no row has a marginal for stays
    old = [("U3", PUC_N, PUC_N, PUC_N) => 99.0, ("U3", "REG1", "2000", "WD") => 98.0, ("U1", PUC_N, PUC_N, PUC_N) => 97.0]
    @test puc_vals(par_uc!(puc_state(; old), "SM", "EQE"), "PAR_UCSM") == merge(Dict{Any,Any}(old), PUC_E)
    # what PAR_RTUS holds before the include is read at L21 and gone at L27; what PAR_URTS holds is replaced (L21)
    rtus = [("REG2", "0", "U1", "ANNUAL") => 5.0, ("REG2", "2010", "U1", "ANNUAL") => 6.0, ("REG2", "2010", "U1", "WD") => 7.0, ("REG2", "2000", "U1", "ANNUAL") => 8.0]
    st = par_uc!(puc_state(; rtus, urts=[("U2", "REG1", "0", "ANNUAL") => 1.0, ("U2", "REG1", "2010", "WD") => 1.0]), "SM", "EQE")
    @test puc_vals(st, "PAR_UCSM") == merge(PUC_E, Dict(("U1", "REG2", PUC_N, PUC_N) => 5.0, ("U1", "REG2", "2010", PUC_N) => 3.0))
    @test isempty(puc_vals(st, "PAR_RTUS")) && isempty(puc_vals(st, "PAR_URTS"))
    # the members of the set ANNUAL (L18-20), of which L22-23 read the label ANNUAL
    regional = filter(p -> p.first[2] != PUC_N && p.first[4] == PUC_N, PUC_E)
    st = par_uc!(puc_state(annual=[("WD",)]), "SM", "EQE")
    @test puc_vals(st, "PAR_UCSM") == filter(p -> !haskey(regional, p.first), PUC_E)
end

@testset "rptlite.rpt L161-164: EQE, EQG, EQL, and the jump" begin
    # LO over FX, UP over LO; an EPS replaces, a row without a marginal does not
    eqg = Dict("UC" => [("U1",) => 30.0, ("U2",) => 31.0, ("U3",) => 32.0], "UCRT" => [("REG1", "2010", "U1") => 40.0, ("REG2", "2010", "U3") => 42.0],
               "UCRTS" => [("REG1", "2010", "U1", "WD") => 44.0])
    eql = Dict("UC" => [("U1",) => 0.0, ("U2",) => :eps, ("U3",) => -33.0], "UCRT" => [("REG1", "2010", "U1") => :eps, ("REG2", "2010", "U3") => 0.0],
               "UCRTS" => [("REG1", "2010", "U1", "WD") => -48.0])
    expected = merge(PUC_E, Dict(
        ("U1", PUC_N, PUC_N, PUC_N) => 30.0, ("U2", PUC_N, PUC_N, PUC_N) => :eps, ("U3", PUC_N, PUC_N, PUC_N) => -33.0,
        ("U1", "REG1", "2010", PUC_N) => :eps, ("U3", "REG2", "2010", PUC_N) => 21.0, ("U1", "REG1", "2010", "WD") => -12.0))
    st = run_reports!(puc_state(; eqg, eql); steps=[PAR_UC_STEP])
    @test puc_vals(st, "PAR_UCSM") == expected
    @test isempty(puc_vals(st, "SPAR_UCSM"))
    # a run file with SOLVEDA 1: SPAR_UCSM('1',...)
    st = par_uc_rptlite!(puc_state(; eqg, eql); prefix="S", index2="1")
    @test puc_vals(st, "SPAR_UCSM") == Dict{Any,Any}(("1", k...) => x for (k, x) in expected) && isempty(puc_vals(st, "PAR_UCSM"))
    @test_throws "both last arguments" par_uc_rptlite!(puc_state(); prefix="S")
    @test_throws "both last arguments" par_uc_rptlite!(puc_state(); index2="1")
    # %VAR_UC% YES: nothing is read or written
    st = run_reports!(puc_state(var_uc=true, eqg=eqg, pvt=[]); steps=[PAR_UC_STEP])
    @test isempty(st.written)
    # a state without UC_RHSMAP cannot tell
    @test_throws KeyError par_uc_rptlite!(puc_state(rhsmap=false))
    @test PAR_UC_STEP[2] == "rptlite.rpt L161-164; par_uc.rpt"
end

@testset "1/COEF_PVT: GAMS's division by zero" begin
    one_row(k) = Dict("UCRTS" => [k => 1.0])
    # absent: an error where there is an entry (L23; L28; an EPS entry too), none elsewhere
    pvt = PUC_PVT[1:3]
    @test_throws "COEF_PVT(REG2,2020), which is absent" par_uc!(puc_state(; pvt), "SM", "EQE")
    @test_throws "absent" par_uc!(puc_state(; pvt, eqe=one_row(("REG2", "2020", "U1", "WD"))), "SM", "EQE")
    @test_throws "absent" par_uc!(puc_state(; pvt, eqe=Dict("UCRT" => [("REG2", "2020", "U1") => :eps])), "SM", "EQE")
    @test puc_vals(par_uc!(puc_state(; pvt, eqe=one_row(("REG1", "2020", "U1", "WD"))), "SM", "EQE"), "PAR_UCSM") == Dict(("U1", "REG1", "2020", "WD") => 2.0)
    # EPS: an error also where there is no entry
    pvt = [PUC_PVT[1:3]; ("REG2", "2020") => :eps]
    @test_throws "which is EPS" par_uc!(puc_state(; pvt), "SM", "EQE")
    @test_throws "which is EPS" par_uc!(puc_state(; pvt, eqe=Dict()), "SM", "EQE")
end

# rptlite.rpt L161 in TIMES.jl's own model: eqmain.mod L206-208 as `uc_setup` translates them, also without a
# constraint by region and period
@testset "UC_RHSMAP of TIMES.jl's own model tells %VAR_UC%, here $var" for (var, n) in (("YES", 5), (nothing, 6), ("yes", 6), ("NO", 6))
    f = only(f for f in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if f["prefix"] == "demo12_uc")
    sw = filter(p -> p.first != "VAR_UC", f["switches"])
    var === nothing || (sw["VAR_UC"] = var)
    for data in (true, false)
        tm = TimesModel(joinpath(FIXTURES, "demo12_uc_ppm"); reduce=f["reduce"], switches=sw)
        foreach(g -> g(tm), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                             eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!))
        data || (gput!(tm, "UC_RHSRT", Dict{NTuple{4,String},Float64}()); gput!(tm, "UC_RHSRTS", Dict{NTuple{5,String},Float64}()))
        eqmain_prep!(tm)
        @test gset(tm, "UC_RHSMAP") isa GamsSet{n} && isempty(gset(tm, "UC_RHSMAP")) != data
    end
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    # the fields the step reads and those it writes
    reads = vcat([e * f for e in ("EQE_", "EQG_", "EQL_") for (f, _) in PUC_DOMAINS], ["COEF_PVT", "UC_RHSMAP"])
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "par_uc_rptlite! on postsolve/ against final/ (layer 4): $ref" begin
            fin = joinpath(ref, "final")
            st = postsolve_state(ref)
            typed = !rptmisc_var_uc(st)
            # the rows are declared as the jump says (eqdeclr.mod L155)
            @test rpt_has(st, "EQG_UC") == typed && rpt_has(st, "EQL_UCRSUS") == typed
            run_reports!(st; steps=[PAR_UC_STEP])
            for rtol in (1e-6, 0.0)
                stat = Dict(x.name => x.status for x in layer4(st, fin; rtol).symbols)
                if typed
                    @test all(n -> stat[n] == :pass, ["PAR_UCSM", "PAR_RTUS", "PAR_URTS"])
                    @test all(n -> stat[n] == :unchanged, reads)
                else
                    @test isempty(st.written)
                end
            end
            # GAMS with HiGHS: there is no postsolve/ of that solve. The reports leave what the step reads as the solve
            # left it (:unchanged, above), so its end state without PAR_UCSM is the state to start from
            fh = joinpath(ref, "final_highs")
            if typed && isdir(fh)
                sh = ReportState(fh; labels=TIMES.gdx_label_table(joinpath(ref, "raw", "tjl_presolve.gdx")))
                rpt_clear!(sh, "PAR_UCSM")
                run_reports!(sh; steps=[PAR_UC_STEP])
                for rtol in (1e-6, 0.0)
                    stat = Dict(x.name => x.status for x in layer4(sh, fh; rtol).symbols)
                    @test all(n -> stat[n] == :pass, ["PAR_UCSM", "PAR_RTUS", "PAR_URTS"])
                end
            end
        end
    end
end
