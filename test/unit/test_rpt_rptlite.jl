# M1.6 change 4 (docs/m16-plan.md, "The changes", row 4): rptlite.rpt L10-134, TIMES v4.9.8
# (src/report/rptlite.jl): the declarations, and what is held for all reports.
#
# 1. A hand-made dump (Arrow format v1, as reference/python/gdx2arrow.py writes it), in a temporary
#    folder, with every branch of the statements that run:
#    - L17-19 RPT_OPT: RPT_FLOTS COM (and `com`, and unset: `$IF` compares as written), the EPS
#      entries removed, FLO.3 giving FLO.1, and an EPS FLO.3 (removed by L18) giving none;
#    - L57 RNGLIM: the projection of RNGMAP replaces what the set held;
#    - L124 SALV_INV with %CTST% empty, `**0` and `**EPS`: the entries of OBJ_SUMS at a PASTMILE year
#      of MODLYEAR (an entry at a PASTMILE year outside MODLYEAR keeps a value the statement
#      would change), the sum over the currencies with an OBJ_PASTI entry, EPS kept, the entries
#      outside the index left alone, a division by an EPS OBJ_PASTI refused;
#    - L126-127 OBJ_VFLO: the members in a currency that is not the region's removed, TAX added
#      where SUB is left;
#    - L128 SYSINV (an EPS entry of SYSONE counts, G41); L130 F_IOSET (added where RC, removed
#      where not; a row that only the R filter excludes, and one that only the T filters
#      exclude); L132 COEF_RTP cleared.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders of TIMES_Demo demo12 or of a
#    crafted case of reference/crafted.toml, `;` between them), not in CI:
#    - compile time: the run file of the run that wrote `postsolve/`, compiled by TIMES.jl
#      (`compile_run`, the report files included), declares every symbol rptlite.rpt L12-120
#      declare with the kind, dimension, domain and records GAMS's `postsolve/` has;
#    - execution: `rptlite!` on `postsolve/` against `final/` (layer 4, 1e-6): every symbol it
#      writes passes, RNGLIM and SYSINV leave the work list, nothing else joins or leaves it
#      (but a symbol it writes that was on the list).
#      On demo12 and on the two crafted cases of this change (demo12_rptflots, demo12_rptopt)
#      only L17-19 (the two crafted cases), L57 and L128 change a record. More is live on two
#      other crafted cases, checked by name when given: demo12_bndcst (L127 adds 3 TAX members
#      to OBJ_VFLO, L130 adds 6 members to F_IOSET) and demo12_mrkx (L130 adds 24). L124, the
#      removals of L126 and L130, and L132 change nothing on any reference (U22 for L124).
#    TIMES_Demo is CC BY 4.0 (redistribute = "public", reference/suite.toml, reference/crafted.toml).

using Test, JSON, TOML
using TIMES: ReportState, postsolve_state, postsolve_run, run_reports!, layer4, worklist, mismatches, rpt_set, rpt_param,
             rpt_records, rpt_put!, GamsSet, GamsParam, rptlite!, rptlite_opt!, rptlite_rnglim!, rptlite_salv!,
             rptlite_vflo!, rptlite_sysinv!, rptlite_ioset!, rpt_ctst, rpt_sensis, rpt_spelling, RPTLITE_STEP, compile_run,
             grecords, times_demo_dir
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module RptLiteHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
records) with records a list of labels => value (`:eps` for EPS), or (name, :alias, target).
"""
function write_dump(dir, syms)
    mkpath(dir)
    entries = Any[]
    seen = String[]
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"],
                                "description" => "", "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, domain, recs = s
        N = length(domain)
        key(r) = kind == :set ? r : r.first
        cols = Pair{Symbol,Any}[]
        for i in 1:N
            push!(cols, Symbol("d", i) => String[key(r)[i] for r in recs])
            foreach(r -> (key(r)[i] in seen || push!(seen, key(r)[i])), recs)
        end
        if kind == :set
            push!(cols, :element_text => String["" for _ in recs])
        else
            push!(cols, :value => Float64[r.second === :eps ? -0.0 : r.second for r in recs],
                  :value__sv => Int8[r.second === :eps ? Int(TIMES.Reference.SV_EPS) : 0 for r in recs])
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => "", "dimension" => N, "domain" => domain,
                            "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                            "symbols" => entries))
    end
    return dir
end
end # module RptLiteHelpers

# The state before the reports: only what rptlite.rpt L17-132 read and write.
function rptlite_dump(dir)
    RptLiteHelpers.write_dump(dir, [
        ("R", :set, ["*"], [("REG1",), ("REG2",)]),
        ("MODLYEAR", :set, ["*"], [("1990",), ("2000",), ("2010",), ("2020",)]),
        ("V", :alias, "MODLYEAR"),
        ("MILESTONYR", :set, ["*"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"),
        ("PASTMILE", :set, ["ALLYEAR"], [("1985",), ("1990",), ("2000",)]),       # 1985 is not in MODLYEAR
        ("PRC", :set, ["*"], [("P1",), ("P2",), ("PX",)]),
        ("P", :alias, "PRC"),
        ("CUR", :set, ["*"], [("EUR",), ("USD",)]),
        ("COM", :set, ["*"], [("C1",), ("C2",), ("CX",)]),
        ("C", :alias, "COM"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("S1",)]),
        ("TS", :alias, "ALL_TS"),
        ("IO", :set, ["*"], [("IN",), ("OUT",)]),
        ("IE", :set, ["*"], [("IMP",), ("EXP",)]),
        ("UC_COST", :set, ["*"], [("COST",), ("DELIV",), ("TAX",), ("SUB",), ("ANNUL",)]),
        ("J", :set, ["*"], [("1",), ("2",), ("3",), ("9",)]),
        ("SYSUC", :set, ["*"], [("COST",), ("INV",), ("INVX",), ("RNGLO",), ("RNGUP",)]),
        ("SYSONE", :parameter, ["SYSUC"], [("INV",) => 1.0]),
        ("SYSINV", :set, ["SYSUC"], [("COST",)]),                                 # kept by `$=`
        ("RNGMAP", :set, ["SYSUC", "BD"], [("RNGLO", "LO"), ("RNGUP", "UP")]),
        ("RNGLIM", :set, ["SYSUC"], [("INV",)]),                                  # replaced by the projection
        # L17-19: an EPS entry, FLO.3 (the label is spelled `Flo` here), an entry left alone
        ("RPT_OPT", :parameter, ["ITEM", "J"], [("ACT", "9") => :eps, ("Flo", "3") => 2.0, ("NCAP", "1") => 1.0]),
        ("RDCUR", :set, ["REG", "CUR"], [("REG1", "EUR"), ("REG2", "USD")]),
        ("OBJ_VFLO", :set, ["R", "P", "C", "CUR", "UC_COST"],
         [("REG1", "P1", "C1", "EUR", "COST"),      # kept
          ("REG1", "P1", "C1", "USD", "COST"),      # L126: USD is not REG1's currency
          ("REG1", "P1", "C2", "EUR", "SUB"),       # L127: gives TAX
          ("REG2", "P2", "C1", "EUR", "SUB"),       # L126 removes it, so no TAX from it
          ("REG2", "P2", "C2", "USD", "SUB"), ("REG2", "P2", "C2", "USD", "TAX")]),
        ("OBJ_SUMS", :set, ["R", "ALLYEAR", "P"],
         [("REG1", "1990", "P1"), ("REG1", "2000", "P1"), ("REG2", "2010", "P2"), ("REG2", "1990", "P2"),
          ("REG2", "2000", "P2"), ("REG1", "1985", "P1"), ("REG2", "1990", "P1")]),
        ("OBJ_ICUR", :set, ["REG", "ALLYEAR", "P", "CUR"],
         [("REG1", "1990", "P1", "EUR"), ("REG1", "2000", "P1", "EUR"), ("REG2", "1990", "P2", "USD"),
          ("REG2", "2000", "P2", "EUR"), ("REG2", "2000", "P2", "USD"), ("REG1", "1985", "P1", "EUR"),
          ("REG2", "1990", "P1", "USD"), ("REG1", "1990", "P2", "EUR")]),
        ("OBJ_PASTI", :parameter, ["REG", "ALLYEAR", "P", "CUR"],
         [("REG1", "1990", "P1", "EUR") => 4.0, ("REG2", "1990", "P2", "USD") => 5.0, ("REG2", "2000", "P2", "EUR") => 2.0,
          ("REG2", "2000", "P2", "USD") => 4.0, ("REG1", "1985", "P1", "EUR") => 1.0, ("REG2", "1990", "P1", "USD") => 3.0,
          ("REG1", "1990", "P2", "EUR") => 1.0]),
        ("NCAP_PASTI", :parameter, ["REG", "ALLYEAR", "PRC"],
         [("REG1", "1990", "P1") => 2.0, ("REG2", "1990", "P2") => 1.0, ("REG2", "2000", "P2") => 1.0,
          ("REG1", "1985", "P1") => 2.0, ("REG2", "1990", "P1") => 6.0, ("REG1", "1990", "P2") => 1.0]),
        ("SALV_INV", :parameter, ["REG", "ALLYEAR", "PRC", "ALLYEAR"],
         [("REG1", "1990", "P1", "1990") => 0.5,    # a: 0.5*(2/4)
          ("REG1", "2000", "P1", "2000") => 0.3,    # b: no OBJ_PASTI, so the sum is 0 and the entry goes
          ("REG1", "1990", "P1", "2010") => 0.7,    # c: not the entry (r,v,p,v)
          ("REG2", "2010", "P2", "2010") => 0.9,    # d: 2010 is not in PASTMILE
          ("REG1", "1990", "P2", "1990") => 0.6,    # e: not in OBJ_SUMS
          ("REG2", "1990", "P2", "1990") => :eps,   # f: EPS*(1/5) is EPS
          ("REG2", "2000", "P2", "2000") => 0.4,    # g: two currencies, 0.4*(1/2) + 0.4*(1/4)
          ("REG1", "1985", "P1", "1985") => 0.8]),  # h: 1985 is in PASTMILE but not in V (MODLYEAR): kept; 0.8*(2/1) without the filter
        ("RPC_IRE", :set, ["ALL_REG", "P", "C", "IE"],
         [("REG1", "PX", "C1", "IMP"), ("REG1", "PX", "C2", "EXP"), ("EXT", "PX", "C1", "EXP")]),
        ("RPCS_VAR", :set, ["R", "P", "C", "ALL_TS"],
         [("REG1", "PX", "C1", "ANNUAL"), ("REG1", "PX", "C2", "ANNUAL"), ("EXT", "PX", "C1", "ANNUAL")]),
        ("IRE_FLOSUM", :parameter, ["REG", "ALLYEAR", "PRC", "COM", "TS", "IE", "COM", "IO"],
         [("REG1", "2010", "PX", "C1", "ANNUAL", "IMP", "C2", "OUT") => 0.1,   # RC(REG1,C2): added for both vintages
          ("REG1", "2020", "PX", "C1", "ANNUAL", "IMP", "CX", "IN") => :eps,   # EPS counts; CX is not in RC: removed
          ("REG1", "2010", "PX", "C1", "S1", "IMP", "C2", "OUT") => 1.0,       # RPCS_VAR lacks S1
          # 1990 is not in T: nothing else excludes this row (RTP_VINTYR has (REG1,1990,1990,PX), RPCS_VAR
          # and RC have its members). `rptlite_ioset!` tests t in T twice, on IRE_FLOSUM and on
          # RTP_VINTYR; either one excludes the row, and without both the test fails
          ("REG1", "1990", "PX", "C1", "ANNUAL", "IMP", "C2", "OUT") => 1.0,
          ("REG1", "2010", "PX", "C2", "ANNUAL", "IMP", "C1", "OUT") => 1.0,   # RPC_IRE has C2 as EXP only
          # EXT is not in R: nothing else excludes this row (RPC_IRE, RPCS_VAR, RTP_VINTYR and RC have
          # its members); without the R filter on RPC_IRE the test fails
          ("EXT", "2010", "PX", "C1", "ANNUAL", "EXP", "C1", "OUT") => 1.0]),
        ("RTP_VINTYR", :set, ["R", "ALLYEAR", "T", "P"],
         [("REG1", "2000", "2010", "PX"), ("REG1", "2010", "2010", "PX"), ("REG1", "2020", "2020", "PX"),
          ("EXT", "2010", "2010", "PX"), ("REG1", "1990", "1990", "PX")]),
        ("RC", :set, ["R", "C"], [("REG1", "C1"), ("REG1", "C2"), ("EXT", "C1")]),
        ("F_IOSET", :set, ["R", "ALLYEAR", "T", "P", "C", "S", "IO"],
         [("REG1", "2020", "2020", "PX", "CX", "ANNUAL", "IN"),               # removed: RC lacks (REG1,CX)
          ("REG2", "2010", "2010", "P2", "C1", "ANNUAL", "OUT")]),            # not touched
        ("COEF_RTP", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "P1") => 3.0]),
    ])
end

rptlite_state(dir; switches=Dict{String,String}()) = ReportState(dir; labels=String[], switches)
rl_keys(st, n) = Set(rpt_records(st, n).keys)
function rl_vals(st, n)
    r = rpt_records(st, n)
    Dict(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end

@testset "rptlite.rpt L17-19: RPT_OPT" begin
    dir = rptlite_dump(mktempdir())
    st = rptlite_state(dir)
    @test rpt_spelling(st, "FLO") == "Flo" && rpt_spelling(st, "flo") == "Flo" && rpt_spelling(st, "nolabel") == "nolabel"
    rptlite_opt!(st)
    # L18 removes the EPS entry; L19: FLO.3 gives FLO.1 = 1, under the label's spelling in the state
    @test rl_vals(st, "RPT_OPT") == Dict(("Flo", "3") => 2.0, ("NCAP", "1") => 1.0, ("Flo", "1") => 1.0)
    @test "RPT_OPT" in st.written
    # without FLO.3: FLO.1 only from L17, `$IF %RPT_FLOTS%==COM` compared as written
    for (sw, on) in ((Dict("RPT_FLOTS" => "COM"), true), (Dict("RPT_FLOTS" => "com"), false),
                     (Dict("RPT_FLOTS" => "ANNUAL"), false), (Dict{String,String}(), false))
        st = rptlite_state(dir; switches=sw)
        v = Dict(("ACT", "9") => 0.0, ("NCAP", "1") => 1.0)                  # 0.0 present: EPS
        rpt_put!(st, "RPT_OPT", GamsParam{2}("RPT_OPT", collect(keys(v)), v))
        rptlite_opt!(st)
        @test rl_vals(st, "RPT_OPT") == (on ? Dict(("NCAP", "1") => 1.0, ("Flo", "1") => 1.0) : Dict(("NCAP", "1") => 1.0))
    end
    # L17 before L18: an EPS FLO.1 is first set to 1 under RPT_FLOTS COM, and squeezed out without
    st = rptlite_state(dir; switches=Dict("RPT_FLOTS" => "COM"))
    v = Dict(("Flo", "1") => 0.0)
    rpt_put!(st, "RPT_OPT", GamsParam{2}("RPT_OPT", collect(keys(v)), v))
    @test rl_vals(rptlite_opt!(st), "RPT_OPT") == Dict(("Flo", "1") => 1.0)
    st = rptlite_state(dir)
    rpt_put!(st, "RPT_OPT", GamsParam{2}("RPT_OPT", collect(keys(v)), v))
    @test isempty(rl_vals(rptlite_opt!(st), "RPT_OPT"))
    # L18 before L19: an EPS FLO.3 is squeezed out first, so L19 gives no FLO.1
    st = rptlite_state(dir)
    v = Dict(("Flo", "3") => 0.0, ("NCAP", "1") => 1.0)
    rpt_put!(st, "RPT_OPT", GamsParam{2}("RPT_OPT", collect(keys(v)), v))
    @test rl_vals(rptlite_opt!(st), "RPT_OPT") == Dict(("NCAP", "1") => 1.0)
end

@testset "rptlite.rpt L57, L128: RNGLIM, SYSINV" begin
    st = rptlite_state(rptlite_dump(mktempdir()))
    rptlite_rnglim!(st)
    @test rl_keys(st, "RNGLIM") == Set([("RNGLO",), ("RNGUP",)])             # ("INV",) is gone: the option replaces
    rptlite_sysinv!(st)
    @test rl_keys(st, "SYSINV") == Set([("COST",), ("INV",)])                # `$=` keeps COST
    # an EPS entry of SYSONE counts in `$=` (G41); a label outside SYSUC does not
    st = rptlite_state(rptlite_dump(mktempdir()))
    v = Dict(("INV",) => 1.0, ("INVX",) => 0.0, ("NOTSYS",) => 1.0)          # 0.0 present: EPS
    rpt_put!(st, "SYSONE", GamsParam{1}("SYSONE", collect(keys(v)), v))
    rptlite_sysinv!(st)
    @test rl_keys(st, "SYSINV") == Set([("COST",), ("INV",), ("INVX",)])
end

@testset "rptlite.rpt L124: SALV_INV" begin
    dir = rptlite_dump(mktempdir())
    untouched = Dict(("REG1", "1990", "P1", "2010") => 0.7, ("REG2", "2010", "P2", "2010") => 0.9,
                     ("REG1", "1990", "P2", "1990") => 0.6, ("REG1", "1985", "P1", "1985") => 0.8)
    # %CTST% empty (OBJ AUTO or STD without OBLONG): the factor is 1. Also OBJ MOD with the run
    # file's own OBLONG NO: initmty.mod L427 sets the global OBLONG, and L429 reads the run
    # file's scoped value before it (G62, G85), so the entries are rescaled and kept
    for sw in (Dict{String,String}(), Dict("OBJ" => "STD"), Dict("OBJ" => "auto", "OBLONG" => "NO"),
               Dict("OBJ" => "MOD", "OBLONG" => "NO"), Dict("OBJ" => "mod", "OBLONG" => "no"))
        st = rptlite_state(dir; switches=sw)
        @test rpt_ctst(st) == ""
        rptlite_salv!(st)
        @test rl_vals(st, "SALV_INV") == merge(untouched, Dict(("REG1", "1990", "P1", "1990") => 0.5 * (2.0 / 4.0),
                                                              ("REG2", "1990", "P2", "1990") => :eps,
                                                              ("REG2", "2000", "P2", "2000") => 0.4 * (1.0 / 2.0) + 0.4 * (1.0 / 4.0)))
    end
    # %CTST% `**0` or `**EPS`: 1-0**0 = 1-0**EPS = 0, every entry assigned is removed
    # (OBJ MOD with OBLONG unset: L429 reads the global YES of L427)
    for (sw, c) in ((Dict("OBJ" => "MOD"), "**0"), (Dict("OBJ" => "mod"), "**0"), (Dict("OBJ" => "MOD", "OBLONG" => "Yes"), "**0"),
                    (Dict("OBLONG" => "yes"), "**0"), (Dict("OBJ" => "ALT"), "**EPS"),
                    (Dict("OBJ" => "ALT", "OBLONG" => "NO"), "**EPS"),
                    (Dict("OBJ" => "LIN"), "**EPS"), (Dict("OBJ" => "ALT", "OBLONG" => "YES"), "**0"),
                    (Dict("OBJ" => "LIN", "OBLONG" => "YES"), "**EPS"))
        st = rptlite_state(dir; switches=sw)
        @test rpt_ctst(st) == c
        rptlite_salv!(st)
        @test rl_vals(st, "SALV_INV") == untouched
    end
    # an EPS OBJ_PASTI passes the `$`-condition and GAMS then divides by it: an execution error
    st = rptlite_state(dir)
    v = copy(rpt_param(st, "OBJ_PASTI").values)
    v[("REG1", "1990", "P1", "EUR")] = 0.0
    rpt_put!(st, "OBJ_PASTI", GamsParam{4}("OBJ_PASTI", collect(keys(v)), v))
    @test_throws DomainError rptlite_salv!(st)
end

@testset "rptlite.rpt L126-127: OBJ_VFLO" begin
    st = rptlite_state(rptlite_dump(mktempdir()))
    rptlite_vflo!(st)
    @test rl_keys(st, "OBJ_VFLO") == Set([("REG1", "P1", "C1", "EUR", "COST"), ("REG1", "P1", "C2", "EUR", "SUB"),
                                          ("REG1", "P1", "C2", "EUR", "TAX"), ("REG2", "P2", "C2", "USD", "SUB"),
                                          ("REG2", "P2", "C2", "USD", "TAX")])
end

@testset "rptlite.rpt L130: F_IOSET" begin
    st = rptlite_state(rptlite_dump(mktempdir()))
    rptlite_ioset!(st)
    @test rl_keys(st, "F_IOSET") == Set([("REG1", "2000", "2010", "PX", "C2", "ANNUAL", "OUT"),
                                         ("REG1", "2010", "2010", "PX", "C2", "ANNUAL", "OUT"),
                                         ("REG2", "2010", "2010", "P2", "C1", "ANNUAL", "OUT")])
end

@testset "rptlite!: the statements in GAMS's order, as a report step" begin
    dir = rptlite_dump(mktempdir())
    st = run_reports!(rptlite_state(dir; switches=Dict("OBJ" => "MOD")); steps=[RPTLITE_STEP])
    @test st.written == Set(["RPT_OPT", "RNGLIM", "SALV_INV", "OBJ_VFLO", "SYSINV", "F_IOSET", "COEF_RTP"])
    @test isempty(rpt_records(st, "COEF_RTP").keys)                          # L132
    @test length(rl_keys(st, "F_IOSET")) == 3 && length(rl_keys(st, "OBJ_VFLO")) == 5 && length(rl_vals(st, "SALV_INV")) == 4
    @test RPTLITE_STEP[3] === rptlite! && occursin("rptlite.rpt", RPTLITE_STEP[2])
    # L131: SENSIS YES includes solsetv.v3 here, which this change does not translate
    @test_throws "rptlite.rpt L131" rptlite!(rptlite_state(dir; switches=Dict("SENSIS" => "yes")))
    @test_throws "rptlite.rpt L131" rptlite!(rptlite_state(dir; switches=Dict("SENSIS" => "YES", "STAGES" => "YES")))
    # maindrv.mod L35-36: under SPINES YES, SENSIS is NO where L131 reads it
    @test rpt_sensis(rptlite_state(dir; switches=Dict("SENSIS" => "YES")))
    @test rpt_sensis(rptlite_state(dir; switches=Dict("SENSIS" => "YES", "SPINES" => "NO")))
    @test !rpt_sensis(rptlite_state(dir; switches=Dict("SENSIS" => "YES", "SPINES" => "yes")))
    @test !rpt_sensis(rptlite_state(dir; switches=Dict("SPINES" => "YES")))
    @test !rpt_sensis(rptlite_state(dir))
    @test "COEF_RTP" in rptlite!(rptlite_state(dir; switches=Dict("SENSIS" => "YES", "SPINES" => "YES"))).written
end

# What rptlite.rpt L12-120 declare (v4.9.8), with %1 and %2 empty (L10 shifts the arguments away
# unless the %SOLVEDA% seen inside rptlite.rpt is 1; rptmain.mod L17's `$SETLOCAL` is not seen
# there, G7 and G62, so for rptmain.mod L26 it is the run file's own value): L12-13 (solsysd.v3 L9), L15, L23-47, L49-56, L58-59,
# L62-94, L97-120. RPT_OPT (L16) is declared by initmty.mod L353.
const RPTLITE_DECLARED = split("""
    SYSUC SYSUCMAP WW RPT_OPT
    RTP_OBJ RTP_NPV PAR_ACTC PAR_FLOC PAR_COMC PAR_RPMX PAR_RCMX PAR_OBJCAP PAR_XPRI COEF_OBJINV COEF_OBINV COEF_OBFIX
    COEF_CRF VAR_NCAPRNG CSTVNT CSTVPJ F_VIO F_IOS F_INOUT F_INOUTS REG_OBJ BC_INVACT BC_INVTOT PAR_RTCS PAR_TOP
    NCAP_YES F_IOSET RVTPC RTTC PASTCV RPM RNGLIM SYSINV SUCMAP RNGMAP OBJVAL_1 OBJVAL_2 SYSONE SYSPLIT
    CST_PVC CST_PVP F_IN F_OUT P_OUT AGG_OUT PAR_ACTL PAR_ACTM PAR_PASTI PAR_CAPL PAR_CAPM PAR_CAPBD PAR_CUMRET
    PAR_NCAPL PAR_NCAPM PAR_NCAPR PAR_OBJSAL PAR_COMPRDL PAR_COMPRDM PAR_COMNETL PAR_COMNETM PAR_COMBALEM
    PAR_COMBALGM PAR_IPRIC PAR_PEAKM PAR_UCSL PAR_UCSM PAR_UCMRK PAR_UCMAX PAR_CUMFLOL PAR_CUMFLOM PAR_CUMCST PAR_UCRTP
    REG_WOBJ REG_IREC REG_ACOST CST_INVC CST_INVX CST_DECC CST_FIXC CST_FIXX CST_ACTC CST_FLOC CST_FLOX CST_IREC
    CST_COMC CST_COMX CST_COME CST_SALV CST_TIME CAP_NEW VAL_FLO DAM_OBJ CST_DAM PAR_EOUT""")

"The include directories of a reference run folder's model: {times_demo} the pinned download, {crafted} reference/dd."
function rptlite_case_dirs(model)
    refdir = joinpath(@__DIR__, "..", "..", "reference")
    model == "TIMES_Demo-demo12" && return [times_demo_dir(), joinpath(refdir, "gams")]
    e = only(filter(m -> m["name"] == model, TOML.parsefile(joinpath(refdir, "crafted.toml"))["model"]))
    dirs = map(e["idirs"]) do d
        startswith(d, "{times_demo}/model") ? times_demo_dir() :
        startswith(d, "{crafted}") ? normpath(joinpath(refdir, "dd", d[length("{crafted}/")+1:end])) : error("root of $d")
    end
    return [dirs; joinpath(refdir, "gams")]
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        model = basename(dirname(rstrip(ref, '/')))
        @testset "rptlite.rpt L12-120 compiled by TIMES.jl against postsolve/: $ref" begin
            run = postsolve_run(ref)
            g = compile_run(joinpath(ref, "raw", "tjl_" * run[1] * ".run"); dirs=rptlite_case_dirs(model),
                            globals=Dict("RUN_NAME" => model, "TJL_POSTSOLVE" => "1"))
            d = load_dump(joinpath(ref, "postsolve"))
            # a domain as the compiler holds it: an alias of a set resolved (an alias of the universe, ITEM,
            # kept by name), a set declared without a domain over the universe
            target(n) = (i = get(d.symbols, uppercase(n), nothing);
                         i !== nothing && i.kind == :alias && !(i.alias_with in (nothing, "*")) ? target(i.alias_with) : uppercase(n))
            bad = String[]
            for k in RPTLITE_DECLARED
                (haskey(g.syms, k) && haskey(d.symbols, k)) || (push!(bad, "$k: not declared"); continue)
                s, info = g.syms[k], d.symbols[k]
                if info.kind == :alias
                    (s.kind == :alias && uppercase(s.alias) == uppercase(something(info.alias_with, ""))) || push!(bad, "$k: alias")
                    continue
                end
                (s.kind == :scalar ? :parameter : s.kind) == info.kind || push!(bad, "$k: kind")
                dom = isempty(s.domain) ? fill("*", s.dim) : uppercase.(s.domain)
                (s.dim == info.dimension && dom == target.(info.domain)) || push!(bad, "$k: domain")
                ks, vs = grecords(g, s)
                r = read_symbol(d, k)
                # RPT_OPT: its data (L16, the DD files) is compared too, but for OBJ.2, which
                # coef_obj.mod L31 assigns before the solve (ANNCOST LEV): an executed statement
                keep = [i for i in eachindex(r.keys) if !(k == "RPT_OPT" && uppercase.(collect(r.keys[i])) == ["OBJ", "2"])]
                if ks != [collect(r.keys[i]) for i in keep]
                    push!(bad, "$k: keys")
                elseif info.kind === :set
                    vs == r.text || push!(bad, "$k: text")
                else
                    v, sp = r.values["value"][keep], r.special["value"][keep]
                    all(i -> (vs[i][2] === :eps) == (sp[i] == SV_EPS) && (vs[i][2] === :eps || vs[i][1] == v[i]), eachindex(vs)) ||
                        push!(bad, "$k: values")
                end
            end
            @test isempty(bad)
            @test length(grecords(g, g.syms["SYSUC"])[1]) == 27 && length(grecords(g, g.syms["SYSUCMAP"])[1]) == 16
        end
        @testset "rptlite! on postsolve/ against final/ (layer 4): $ref" begin
            before = Set(x.name for x in worklist(layer4(postsolve_state(ref), joinpath(ref, "final"))))
            st = run_reports!(postsolve_state(ref); steps=[RPTLITE_STEP])
            r = layer4(st, joinpath(ref, "final"))
            @test isempty(mismatches(r))
            @test Set(x.name for x in r.symbols if x.status == :pass) == st.written
            @test st.written == Set(["RPT_OPT", "RNGLIM", "SALV_INV", "OBJ_VFLO", "SYSINV", "F_IOSET", "COEF_RTP"])
            after = Set(x.name for x in worklist(r))
            @test issubset(["RNGLIM", "SYSINV"], before)
            @test after == setdiff(before, st.written)
            @test isempty(mismatches(layer4(st, joinpath(ref, "final"); rtol=0.0)))     # and exactly
            # what the statements add on the two cases where more than L17-19, L57 and L128 is live
            p0 = postsolve_state(ref)
            added(n) = setdiff(rl_keys(st, n), rl_keys(p0, n))
            removed(n) = setdiff(rl_keys(p0, n), rl_keys(st, n))
            if model == "TIMES_Demo-demo12_bndcst"
                @test length(added("OBJ_VFLO")) == 3 && all(k -> uppercase(k[5]) == "TAX", added("OBJ_VFLO"))     # L127
                @test length(added("F_IOSET")) == 6                                                    # L130
            elseif model == "TIMES_Demo-demo12_mrkx"
                @test isempty(added("OBJ_VFLO")) && length(added("F_IOSET")) == 24                     # L130
            end
            @test isempty(removed("OBJ_VFLO")) && isempty(removed("F_IOSET"))
        end
    end
end
