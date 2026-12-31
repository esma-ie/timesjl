# M1.6 change 12, part 2 (docs/m16-plan.md, "The changes", row 12): rptmisc.rpt L109-153 and
# L159-162, TIMES v4.9.8 (src/report/rptmisc.jl, `rptmisc_part2!`).
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: the state as rptmisc.rpt L108
#    leaves it. One region; the processes P1 and P2; the commodities C1 (with a production
#    variable and a balance), C2 (a balance only), CX and CY (neither), CZ (a production variable,
#    no balance) and CE (electricity). The values the tests expect are written as the GAMS
#    expression, in its order.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders of TIMES_Demo demo12 or of a
#    crafted case, `;` between them), not in CI: `rptlite!`, `rptlite_flows!`, `rptmisc_part1!`
#    and `rptmisc_part2!` on `postsolve/` against `final/` (layer 4, 1e-6 and exact), with the
#    symbols of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt supplied first, as in
#    test_rpt_rptmisc.jl. Every symbol passes but RTTC, which solsetv.v3 L203 clears after the
#    reports (rptmain.mod L48; M1.6 change 15), and RXX on a run with damage costs, where
#    rpt_dam.mod L16 writes it again (rptmain.mod L38). PAR_UCRTP and EQN_UCRTP (L155-158) are
#    not translated.
#    TIMES_Demo is CC BY 4.0 (redistribute = "public", reference/suite.toml, reference/crafted.toml).

using Test, JSON
using TIMES: ReportState, postsolve_state, run_reports!, layer4, mismatches, rpt_set, rpt_param, rpt_records, rpt_level,
             rpt_put!, rpt_put_attr!, GamsParam, GamsSet, gv, rptmisc_part2!, rptmisc_unused!, rptmisc_tsflows!, rptmisc_pout!,
             rptmisc_valflo!, rptmisc_comfin!, rptmisc_cum!, rptmisc_ucmrk!, RPTMISC_STEP_1, RPTMISC_STEP_2, RPTLITE_STEP,
             RPTLITE_FLOWS_STEP
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module RptMisc2Helpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
records) with records a list of labels => value (`:eps` for EPS), (name, :variable or :equation,
domain, records) with records a list of labels => (level, marginal) (a positive variable, an `=E=`
equation; `:eps` for EPS), or (name, :alias, target).
"""
function write_dump(dir, syms)
    mkpath(dir)
    entries = Any[]
    seen = String[]
    num(x) = x === :eps ? -0.0 : Float64(x)
    sv(x) = Int8(x === :eps ? Int(TIMES.Reference.SV_EPS) : 0)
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
        elseif kind == :parameter
            push!(cols, :value => Float64[num(r.second) for r in recs], :value__sv => Int8[sv(r.second) for r in recs])
        else
            n = length(recs)
            push!(cols, :level => Float64[num(r.second[1]) for r in recs], :level__sv => Int8[sv(r.second[1]) for r in recs],
                  :marginal => Float64[num(r.second[2]) for r in recs], :marginal__sv => Int8[sv(r.second[2]) for r in recs],
                  :lower => zeros(n), :lower__sv => zeros(Int8, n), :upper => fill(kind == :variable ? Inf : 0.0, n),
                  :upper__sv => zeros(Int8, n), :scale => ones(n), :scale__sv => zeros(Int8, n))
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "positive" : kind == :equation ? "eq" : "",
                            "dimension" => N, "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                            "symbols" => entries))
    end
    return dir
end
end # module RptMisc2Helpers

# The state before rptmisc.rpt L109. `opt`: the records of RPT_OPT; `yrfr_s2`: whether G_YRFR has
# its S2 entry; `pvt`: whether COEF_PVT has its 2010 entry; `fios`: records F_IOS holds before L118; `extra`: more symbols;
# `gas`: a second energy type, GAS, with C1 in it; `off`: the year 2005, outside MODLYEAR, with (2005,2010) in VNT and an output
# flow; `marked`: the only market-share marginal is the one with an RX_MARK member (IT3, C2).
function rptmisc2_dump(dir; opt=[], yrfr_s2=true, pvt=true, fios=[], extra=[], gas=false, off=false, marked=false)
    y = ("REG1", "2010", "2010")
    RptMisc2Helpers.write_dump(dir, [
        ("ALL_REG", :set, ["*"], [("REG1",)]), ("REG", :set, ["ALL_REG"], [("REG1",)]), ("R", :alias, "REG"), ("ALL_R", :alias, "ALL_REG"),
        ("ALLYEAR", :set, ["*"], vcat([("2000",), ("2010",), ("2020",)], off ? [("2005",)] : [])), ("LL", :alias, "ALLYEAR"), ("YEAR", :alias, "ALLYEAR"),
        ("MODLYEAR", :set, ["ALLYEAR"], [("2000",), ("2010",), ("2020",)]), ("V", :alias, "MODLYEAR"),
        ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]), ("T", :alias, "MILESTONYR"),
        ("PRC", :set, ["*"], [("P1",), ("P2",)]), ("P", :alias, "PRC"),
        ("COM_GRP", :set, ["*"], [("C1",), ("C2",), ("CX",), ("CY",), ("CZ",), ("CE",), ("NRG",), ("ELC",)]),
        ("COM", :set, ["COM_GRP"], [("C1",), ("C2",), ("CX",), ("CY",), ("CZ",), ("CE",)]), ("C", :alias, "COM"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("S1",), ("S2",)]), ("S", :alias, "ALL_TS"), ("TS", :alias, "ALL_TS"),
        ("ANNUAL", :set, ["ALL_TS"], [("ANNUAL",)]),
        ("IN_OUT", :set, ["*"], [("IN",), ("OUT",)]), ("IO", :alias, "IN_OUT"),
        ("LIM", :set, ["*"], [("LO",), ("UP",), ("FX",), ("N",)]), ("BND_TYPE", :set, ["LIM"], [("LO",), ("UP",), ("FX",)]), ("BD", :alias, "BND_TYPE"),
        ("NRG_TYPE", :set, ["*"], vcat([("ELC",)], gas ? [("GAS",)] : [])),
        ("COSTAGG", :set, ["*"], [("INV",)]), ("CUR", :set, ["*"], [("EUR",)]),
        ("RPT_OPT", :parameter, ["*", "*"], opt),
        # L110-112
        ("RTC", :set, ["R", "ALLYEAR", "C"],
         [("REG1", "2010", "C1"), ("REG1", "2010", "C2"), ("REG1", "2010", "CX"), ("REG1", "2010", "CY"), ("REG1", "2010", "CZ"), ("REG1", "2020", "CX"),
          ("REG1", "2010", "CE")]),                                      # CE: no production variable, no balance, at S1 and S2
        ("RHS_COMPRD", :set, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C1", "S1"), ("REG1", "2010", "CZ", "ANNUAL")]),
        ("RCS_COMBAL", :set, ["R", "ALLYEAR", "C", "S", "LIM"],
         [("REG1", "2010", "C1", "S1", "FX"), ("REG1", "2010", "C2", "ANNUAL", "LO"), ("REG1", "2010", "CY", "ANNUAL", "N")]),   # N is not in BD
        ("RTTC", :set, ["R", "ALLYEAR", "C"], [("REG1", "2000", "C1")]),                 # not in RTC: stays
        ("RXX", :set, ["ALL_R", "*", "*"], [("REG1", "2010", "C1")]),                    # cleared by L111
        # L113-134
        ("RC", :set, ["R", "C"], [("REG1", "C1"), ("REG1", "C2"), ("REG1", "CX"), ("REG1", "CY"), ("REG1", "CZ"), ("REG1", "CE")]),
        ("COM_TS", :set, ["REG", "COM", "ALL_TS"],
         [("REG1", "C1", "S1"), ("REG1", "C1", "S2"), ("REG1", "C2", "ANNUAL"), ("REG1", "CX", "ANNUAL"), ("REG1", "CY", "ANNUAL"),
          ("REG1", "CZ", "ANNUAL"), ("REG1", "CE", "S1"), ("REG1", "CE", "S2")]),
        ("RCS", :set, ["REG", "COM", "TS"], []), ("RVTPC", :set, ["R", "ALLYEAR", "T", "P", "C"], []),
        ("F_IOS", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S"], fios),
        ("RS_TREE", :set, ["ALL_REG", "TS", "TS"],
         [("REG1", "ANNUAL", "ANNUAL"), ("REG1", "ANNUAL", "S1"), ("REG1", "ANNUAL", "S2"), ("REG1", "S1", "ANNUAL"), ("REG1", "S1", "S1"),
          ("REG1", "S2", "ANNUAL"), ("REG1", "S2", "S2")]),
        ("RS_FR", :parameter, ["R", "S", "S"],
         [("REG1", "ANNUAL", "ANNUAL") => 1.0, ("REG1", "ANNUAL", "S1") => 1.0, ("REG1", "ANNUAL", "S2") => 1.0, ("REG1", "S1", "ANNUAL") => 0.25,
          ("REG1", "S1", "S1") => 1.0, ("REG1", "S2", "ANNUAL") => 0.75, ("REG1", "S2", "S2") => 1.0]),
        ("RTCS_FR", :parameter, ["R", "T", "C", "S", "S"],
         [("REG1", "2010", "C2", "ANNUAL", "S1") => 0.1, ("REG1", "2010", "C1", "ANNUAL", "S1") => 0.2,
          ("REG1", "2010", "CE", "S1", "S1") => 0.5]),                                  # CE at S1 is in RCS: its flow is not moved, this is not read
        ("VNT", :set, ["ALLYEAR", "ALLYEAR"], vcat([("2000", "2010"), ("2010", "2010"), ("2010", "2020"), ("2020", "2020")], off ? [("2005", "2010")] : [])),
        ("F_IN", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S"],
         [(y..., "P1", "C2", "S1") => 1.0, (y..., "P1", "C2", "S2") => 2.0, (y..., "P2", "CE", "S1") => 0.5, (y..., "P2", "C2", "S1") => 1.0]),
        ("F_OUT", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S"],
         vcat(off ? [("REG1", "2005", "2010", "P1", "CX", "ANNUAL") => 30.0] : [],
         [(y..., "P1", "CX", "S1") => 4.0, (y..., "P1", "CX", "S2") => 6.0, ("REG1", "2000", "2010", "P2", "CX", "ANNUAL") => 1.5,
          (y..., "P1", "C1", "S1") => 2.0, (y..., "P2", "CE", "S1") => 3.0, (y..., "P2", "CE", "S2") => 5.0,
          (y..., "P2", "C1", "ANNUAL") => 8.0, (y..., "P2", "C1", "S1") => 1.0, (y..., "P2", "C2", "S1") => 1.0,
          ("REG1", "2020", "2010", "P1", "CX", "ANNUAL") => 50.0,                        # (2020,2010) is not in VNT: in no sum over VNT
          ("REG1", "2020", "2010", "P2", "CE", "S1") => 9.0])),                          # the same
        ("RTCS_VARC", :set, ["R", "ALLYEAR", "C", "ALL_TS"],
         [("REG1", "2010", "C1", "S1"), ("REG1", "2010", "CX", "ANNUAL"), ("REG1", "2010", "CX", "S1"), ("REG1", "2010", "CY", "ANNUAL"),
          ("REG1", "2010", "CZ", "ANNUAL"), ("REG1", "2010", "CE", "S1"),
          ("REG1", "2010", "C2", "ANNUAL")]),                            # C2 is not in RXX: L146 leaves its PAR_COMNETL
        ("PAR_COMPRDL", :parameter, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C1", "S1") => 5.0, ("REG1", "2010", "CY", "ANNUAL") => 9.0, ("REG1", "2010", "CZ", "ANNUAL") => 3.0,
          ("REG1", "2010", "CZ", "S1") => 1.25]),
        # L130-132
        ("RTPC", :set, ["R", "ALLYEAR", "P", "C"],
         [("REG1", "2010", "P2", "CE"), ("REG1", "2010", "P1", "CE"), ("REG1", "2000", "P2", "CE"), ("REG1", "2010", "P1", "C1")]),
        ("NRG_TMAP", :set, ["REG", "NRG_TYPE", "COM"], vcat([("REG1", "ELC", "CE")], gas ? [("REG1", "GAS", "C1")] : [])),
        ("G_YRFR", :parameter, ["ALL_REG", "TS"], vcat([("REG1", "ANNUAL") => 1.0, ("REG1", "S1") => 0.25], yrfr_s2 ? [("REG1", "S2") => 0.75] : [])),
        ("P_OUT", :parameter, ["R", "T", "P", "C", "S"], []),
        # L135-142
        ("PAR_COMBALEM", :parameter, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C2", "S1") => 2.0, ("REG1", "2010", "C2", "S2") => :eps, ("REG1", "2010", "CX", "S1") => 0.5,
          ("REG1", "2010", "C1", "S1") => 1.5, ("REG1", "2000", "CX", "ANNUAL") => 3.0]),         # read by milestone year, not by vintage
        ("VAL_FLO", :parameter, ["R", "ALLYEAR", "LL", "PRC", "C"], []),
        ("F_INOUTS", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S", "IO"], []),
        # L144-148
        ("AGG_OUT", :parameter, ["R", "T", "C", "TS"], [("REG1", "2010", "CX", "ANNUAL") => 0.5, ("REG1", "2010", "C1", "S1") => 7.0]),
        ("PAR_COMNETL", :parameter, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C2", "ANNUAL") => 4.5, ("REG1", "2010", "CY", "ANNUAL") => 2.0]),   # C2 is not in RXX: L148 leaves its level
        ("COM_IE", :parameter, ["REG", "ALLYEAR", "COM", "TS"], [("REG1", "2010", "CX", "ANNUAL") => 0.9, ("REG1", "2010", "CZ", "ANNUAL") => 0.5]),
        ("RPC_CAPFLO", :set, ["R", "ALLYEAR", "P", "C"], [("REG1", "2010", "P1", "CX"), ("REG1", "2020", "P1", "CX")]),
        ("F_INOUT", :parameter, ["R", "ALLYEAR", "T", "P", "C", "IO"],
         [(y..., "P1", "CX", "IN") => 0.3, ("REG1", "2020", "2010", "P1", "CX", "IN") => 40.0,     # (2020,2010) is not in VNT
          (y..., "P1", "CX", "OUT") => 20.0]),
        ("VAR_COMNET", :variable, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C2", "ANNUAL") => (4.0, -0.6)]),
        # L151-153
        ("VAR_CUMFLO", :variable, ["R", "P", "C", "ALLYEAR", "ALLYEAR"],
         [("REG1", "P1", "C1", "2010", "2020") => (2.5, 0.4), ("REG1", "P2", "C1", "2010", "2020") => (:eps, 0.0)]),
        ("VAR_CUMCST", :variable, ["R", "ALLYEAR", "ALLYEAR", "COSTAGG", "CUR"], [("REG1", "2010", "2020", "INV", "EUR") => (7.0, 0.3)]),
        ("PAR_CUMFLOL", :parameter, ["R", "P", "C", "LL", "LL"], []), ("PAR_CUMFLOM", :parameter, ["R", "P", "C", "LL", "LL"], []),
        ("PAR_CUMCST", :parameter, ["R", "LL", "LL", "COSTAGG", "CUR"], []),
        # L159-162
        ("EQL_FLOMRK", :equation, ["R", "ALLYEAR", "*", "C", "S"],
         vcat([("REG1", "2010", "IT3", "C2", "ANNUAL") => (0.0, 0.9)],
              marked ? [] : [("REG1", "2010", "P1", "C1", "S1") => (0.0, 0.6),
                             ("REG1", "2000", "P1", "C1", "S1") => (0.0, 0.7)])),        # 2000 is not in T
        ("EQG_FLOMRK", :equation, ["R", "ALLYEAR", "*", "C", "S"], marked ? [] : [("REG1", "2010", "P1", "C1", "S1") => (0.0, -0.8)]),
        ("EQE_FLOMRK", :equation, ["R", "ALLYEAR", "*", "C", "S"], marked ? [] : [("REG1", "2010", "P2", "C1", "S1") => (0.0, 0.5)]),
        ("RX_MARK", :set, ["R", "ALLYEAR", "*", "C", "LIM"], [("REG1", "2020", "IT3", "C2", "UP"), ("REG1", "2010", "P2", "C1", "N")]),   # N is not in BD
        ("COEF_PVT", :parameter, ["R", "ALLYEAR"], vcat([("REG1", "2020") => 4.0], pvt ? [("REG1", "2010") => 2.0] : [])),
        ("PAR_UCMRK", :parameter, ["R", "ALLYEAR", "*", "C", "S"], []),
        extra...,
    ])
end

rm2_state(dir; switches=Dict{String,String}()) = ReportState(dir; labels=String[], switches=switches)
function rm2_vals(st, n)
    r = rpt_records(st, n)
    Dict(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end
rm2_set(st, n) = Set(rpt_set(st, n).keys)
rm2_run(; switches=Dict{String,String}(), kw...) = rptmisc_part2!(rm2_state(rptmisc2_dump(mktempdir(); kw...); switches))

@testset "rptmisc.rpt L109-153 and L159-162 on a hand-made dump, no report option" begin
    y = ("REG1", "2010", "2010")
    st = rm2_run()
    # L110-112: C2 has a balance and leaves RTTC; CY's only balance record is under N, which is not in BD
    @test rm2_set(st, "RTTC") == Set([("REG1", "2000", "C1"), ("REG1", "2010", "CX"), ("REG1", "2010", "CY"), ("REG1", "2020", "CX"),
                                    ("REG1", "2010", "CE")])
    @test rm2_set(st, "RXX") == Set([("REG1", "2010", "CX"), ("REG1", "2010", "CY"), ("REG1", "2010", "CZ"), ("REG1", "2020", "CX"),
                                   ("REG1", "2010", "CE")])
    # L113-116: no FLO.1 and no RPT_FLOTS ANNUAL: RCS stays empty, the flows are left as they are
    @test rm2_vals(st, "F_IN") == Dict((y..., "P1", "C2", "S1") => 1.0, (y..., "P1", "C2", "S2") => 2.0, (y..., "P2", "CE", "S1") => 0.5,
                                       (y..., "P2", "C2", "S1") => 1.0)
    @test length(rm2_vals(st, "F_OUT")) == 11 && isempty(rm2_vals(st, "P_OUT")) && isempty(rm2_vals(st, "VAL_FLO"))
    # L133 (CX at ANNUAL: vintage 2000 first, then 2010 at S1 and S2: 1.5+4+6), L144 (+0.5), L147 (CX is in RXX and RTTC:
    # removed); CY's old record is removed by L133 (a sum of 0); CZ (not in RTTC) and C1 keep theirs
    @test rm2_vals(st, "PAR_COMPRDL") == Dict(("REG1", "2010", "C1", "S1") => 5.0, ("REG1", "2010", "CZ", "ANNUAL") => 3.0,
                                              ("REG1", "2010", "CZ", "S1") => 1.25)
    # L145-146: CX: (1.5+4+6+0.5)*COM_IE - F_INOUT; CZ: its production, PROD over no member is 1; CY: 0, removed;
    # CE: L133 gives it 3+5 at ANNUAL (the flow of vintage 2020 is not under VNT), L145 copies it, L147 removes the production
    @test rm2_vals(st, "PAR_COMNETL") == Dict(("REG1", "2010", "C2", "ANNUAL") => 4.5,
                                              ("REG1", "2010", "CX", "ANNUAL") => (1.5 + 4.0 + 6.0 + 0.5) * 0.9 - 0.3,
                                              ("REG1", "2010", "CZ", "ANNUAL") => 3.0 * 1 - 0, ("REG1", "2010", "CZ", "S1") => 1.25,
                                              ("REG1", "2010", "CE", "ANNUAL") => 3.0 + 5.0)
    # L148
    lev = rpt_level(st, "VAR_COMNET")
    @test lev.values == Dict(("REG1", "2010", "C2", "ANNUAL") => 4.0, ("REG1", "2010", "CX", "ANNUAL") => (1.5 + 4.0 + 6.0 + 0.5) * 0.9 - 0.3,
                             ("REG1", "2010", "CZ", "ANNUAL") => 3.0, ("REG1", "2010", "CZ", "S1") => 1.25, ("REG1", "2010", "CE", "ANNUAL") => 8.0)
    # L151-153: %CUFSCAL% is 10
    @test rm2_vals(st, "PAR_CUMFLOL") == Dict(("REG1", "P1", "C1", "2010", "2020") => 2.5 * 10, ("REG1", "P2", "C1", "2010", "2020") => :eps)
    @test rm2_vals(st, "PAR_CUMFLOM") == Dict(("REG1", "P1", "C1", "2010", "2020") => 0.4 * (1 / 10))
    @test rm2_vals(st, "PAR_CUMCST") == Dict(("REG1", "2010", "2020", "INV", "EUR") => 7.0)
    @test isempty(rm2_vals(st, "PAR_UCMRK"))                                       # L159: no COMPRD.4
    @test isempty(rm2_set(st, "RCS")) && isempty(rm2_set(st, "RVTPC")) && isempty(rm2_vals(st, "F_IOS")) && isempty(rm2_vals(st, "F_INOUTS"))
    @test RPTMISC_STEP_2[3] === rptmisc_part2! && occursin("L155-158", RPTMISC_STEP_2[2]) && occursin("not translated", RPTMISC_STEP_2[2])
    # %CUFSCAL% set by the run file
    st = rm2_run(switches=Dict("CUFSCAL" => "4"))
    @test rm2_vals(st, "PAR_CUMFLOL")[("REG1", "P1", "C1", "2010", "2020")] == 2.5 * 4
    @test rm2_vals(st, "PAR_CUMFLOM")[("REG1", "P1", "C1", "2010", "2020")] == 0.4 * (1 / 4)
    # L112: with COMPRD.1 above 0, RTTC keeps the commodities with a balance (C2): L133 then gives C2 a PAR_COMPRDL
    # (its only output flow, 1.0 at S1), and CX keeps its own
    st = rm2_run(opt=[("COMPRD", "1") => 1.0])
    @test ("REG1", "2010", "C2") in rm2_set(st, "RTTC")
    @test rm2_vals(st, "PAR_COMPRDL")[("REG1", "2010", "C2", "ANNUAL")] == 1.0
    # an EPS or a negative COMPRD.1 is not above 0 (`LE 0` is true): RTTC as with no option
    for x in (:eps, -1.0)
        @test rm2_set(rm2_run(opt=[("COMPRD", "1") => x]), "RTTC") == rm2_set(rm2_run(), "RTTC")
    end
    # the state of a run with %STAGES% YES is refused
    @test_throws "rptmain.stc" rm2_run(extra=[("SW_UNPB", :parameter, ["LL", "*"], [])])
end

@testset "rptmisc.rpt L113-132: the flows at the requested timeslices, the power levels" begin
    y = ("REG1", "2010", "2010")
    # FLO.1 = 1: RCS is COM_TS. C2 and CX are ANNUAL commodities: their S1 and S2 flows go up (RS_FR 1, and 1+RTCS_FR);
    # C1 is at S1 and S2: its ANNUAL flow goes down by RS_FR (0.25, 0.75), on top of what is there
    st = rm2_run(opt=[("FLO", "1") => 1.0])
    @test rm2_vals(st, "F_IN") == Dict((y..., "P1", "C2", "ANNUAL") => 1.0 * (1 + 0.1) * 1.0 + 1.0 * (1 + 0) * 2.0, (y..., "P2", "CE", "S1") => 0.5,
                                       (y..., "P2", "C2", "ANNUAL") => 1.0 * (1 + 0.1) * 1.0)
    @test rm2_vals(st, "F_OUT") == Dict(
        (y..., "P1", "CX", "ANNUAL") => 1.0 * 1 * 4.0 + 1.0 * 1 * 6.0, ("REG1", "2000", "2010", "P2", "CX", "ANNUAL") => 1.5,
        (y..., "P1", "C1", "S1") => 2.0, (y..., "P2", "CE", "S1") => 3.0, (y..., "P2", "CE", "S2") => 5.0,
        (y..., "P2", "C1", "S1") => 1.0 + 0.25 * 1 * 8.0, (y..., "P2", "C1", "S2") => 0.75 * 1 * 8.0,
        (y..., "P2", "C2", "ANNUAL") => 1.0 * (1 + 0.1) * 1.0, ("REG1", "2020", "2010", "P1", "CX", "ANNUAL") => 50.0,
        ("REG1", "2020", "2010", "P2", "CE", "S1") => 9.0)
    @test isempty(rm2_set(st, "RCS")) && isempty(rm2_set(st, "RVTPC")) && isempty(rm2_vals(st, "F_IOS"))
    # L128 gives the same PAR_COMPRDL for CX as L133 (1.5+10), so the commodity results are those of the first test
    @test rm2_vals(st, "PAR_COMNETL")[("REG1", "2010", "CX", "ANNUAL")] == (1.5 + 10.0 + 0.5) * 0.9 - 0.3
    # L128 is over RTTC only: C1 (S1), C2 and CZ (ANNUAL) are in RTCS_VARC and not in RTTC, and keep what they have
    @test rm2_vals(st, "PAR_COMPRDL") == Dict(("REG1", "2010", "C1", "S1") => 5.0, ("REG1", "2010", "CZ", "ANNUAL") => 3.0,
                                              ("REG1", "2010", "CZ", "S1") => 1.25)
    # L128 is by the timeslices of RTCS_VARC: CE gets its S1 flow (3; the flow of vintage 2020 is not under VNT), where
    # L133 gave it 3+5 at ANNUAL
    @test rm2_vals(st, "PAR_COMNETL")[("REG1", "2010", "CE", "S1")] == 3.0 && !haskey(rm2_vals(st, "PAR_COMNETL"), ("REG1", "2010", "CE", "ANNUAL"))
    @test isempty(rm2_vals(st, "P_OUT"))                                           # no energy type has an option 1
    # L130-132: ELC.1 = 2: flow / G_YRFR / 2, for the processes of RTPC with a milestone year
    st = rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0])
    @test rm2_vals(st, "P_OUT") == Dict(("REG1", "2010", "P2", "CE", "S1") => 3.0 / 0.25 / 2.0, ("REG1", "2010", "P2", "CE", "S2") => 5.0 / 0.75 / 2.0)
    # ELC.3 rounds to 2: net of the input
    st = rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0, ("ELC", "3") => 1.6])
    @test rm2_vals(st, "P_OUT") == Dict(("REG1", "2010", "P2", "CE", "S1") => 3.0 / 0.25 / 2.0 - 0.5 / 0.25 / 2.0,
                                        ("REG1", "2010", "P2", "CE", "S2") => 5.0 / 0.75 / 2.0)
    st = rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0, ("ELC", "3") => 1.0])
    @test rm2_vals(st, "P_OUT")[("REG1", "2010", "P2", "CE", "S1")] == 3.0 / 0.25 / 2.0
    # ROUND(2.5) is 3 (halves go away from zero): not net
    st = rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0, ("ELC", "3") => 2.5])
    @test rm2_vals(st, "P_OUT")[("REG1", "2010", "P2", "CE", "S1")] == 3.0 / 0.25 / 2.0
    # two energy types: NRG_TMAP is read for the loop's member, so each commodity gets its own type's option (CE: ELC, C1: GAS);
    # a type without an option 1 writes nothing
    ce = Dict(("REG1", "2010", "P2", "CE", "S1") => 3.0 / 0.25 / 2.0, ("REG1", "2010", "P2", "CE", "S2") => 5.0 / 0.75 / 2.0)
    c1 = Dict(("REG1", "2010", "P1", "C1", "S1") => 2.0 / 0.25 / 4.0)
    @test rm2_vals(rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0, ("GAS", "1") => 4.0], gas=true), "P_OUT") == merge(ce, c1)
    @test rm2_vals(rm2_run(opt=[("FLO", "1") => 1.0, ("GAS", "1") => 4.0], gas=true), "P_OUT") == c1
    # an EPS option 1 is true in the loop's condition: the division by EPS is reached
    @test_throws DomainError rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => :eps])
    # without FLO.1 the power levels are not written (L130 is inside the IF of L116)
    @test isempty(rm2_vals(rm2_run(opt=[("ELC", "1") => 2.0]), "P_OUT"))
    # an absent G_YRFR under a flow: a division by zero
    @test_throws DomainError rm2_run(opt=[("FLO", "1") => 1.0, ("ELC", "1") => 2.0], yrfr_s2=false)
    # L114: RPT_FLOTS ANNUAL (any case) without FLO.1: every flow at ANNUAL
    st = rm2_run(switches=Dict("RPT_FLOTS" => "annual"))
    fo = rm2_vals(st, "F_OUT")
    @test all(k -> k[6] == "ANNUAL", keys(fo)) && all(k -> k[6] == "ANNUAL", keys(rm2_vals(st, "F_IN")))
    @test fo[(y..., "P1", "C1", "ANNUAL")] == 1.0 * (1 + 0.2) * 2.0 && fo[(y..., "P2", "C1", "ANNUAL")] == 8.0 + 1.0 * (1 + 0.2) * 1.0
    @test fo[(y..., "P2", "CE", "ANNUAL")] == 1.0 * 1 * 3.0 + 1.0 * 1 * 5.0
    @test rm2_vals(st, "F_IN")[(y..., "P1", "C2", "ANNUAL")] == 1.0 * (1 + 0.1) * 1.0 + 1.0 * 1 * 2.0
    # a record F_IOS holds before L118 is moved with the input flows (L118 is a `$=` into F_IOS as it stands); L122 clears
    # F_IOS, so the output flows do not see it
    st = rm2_run(opt=[("FLO", "1") => 1.0], fios=[(y..., "P2", "CX", "S2") => 100.0])
    @test rm2_vals(st, "F_IN")[(y..., "P2", "CX", "ANNUAL")] == 1.0 * 1 * 100.0 && !haskey(rm2_vals(st, "F_OUT"), (y..., "P2", "CX", "ANNUAL"))
    # FLO.1 between 0 and 1 is below 1: the flows are left as they are
    @test rm2_vals(rm2_run(opt=[("FLO", "1") => 0.5]), "F_OUT") == rm2_vals(rm2_run(), "F_OUT")
    # L128: a flow of a vintage outside MODLYEAR is in no sum over VNT(V,T), also where VNT has the pair
    st = rm2_run(opt=[("FLO", "1") => 1.0], off=true)
    @test rm2_vals(st, "PAR_COMNETL")[("REG1", "2010", "CX", "ANNUAL")] == (1.5 + 10.0 + 0.5) * 0.9 - 0.3
    # RPT_FLOTS with another value: nothing
    @test length(rm2_vals(rm2_run(switches=Dict("RPT_FLOTS" => "COM")), "F_OUT")) == 11
end

@testset "rptmisc.rpt L135-142 (FLO.3) and L159-162 (COMPRD.4)" begin
    y = ("REG1", "2010", "2010")
    # VAL_FLO: inputs at the commodity marginal less outputs; an EPS marginal adds nothing; P2 on C2 has equal
    # values in and out: the difference of zero removes the record (L140)
    st = rm2_run(opt=[("FLO", "3") => 1.0])
    @test rm2_vals(st, "VAL_FLO") == Dict((y..., "P1", "C2") => 1.0 * 2.0, (y..., "P1", "CX") => 0 - 4.0 * 0.5, (y..., "P1", "C1") => 0 - 2.0 * 1.5,
                                          (y..., "P2", "C1") => 0 - 1.0 * 1.5)
    @test isempty(rm2_vals(st, "F_INOUTS"))
    @test rm2_vals(rm2_run(opt=[("FLO", "3") => :eps]), "VAL_FLO") == rm2_vals(st, "VAL_FLO")         # IF(EPS) is true
    # COMPRD.4: EQG over EQL, EQE; undiscounted by COEF_PVT; removed where RX_MARK has a member (a bound type of BD)
    st = rm2_run(opt=[("COMPRD", "4") => 1.0])
    @test rm2_vals(st, "PAR_UCMRK") == Dict(("REG1", "2010", "P1", "C1", "S1") => -0.8 / 2.0, ("REG1", "2010", "P2", "C1", "S1") => 0.5 / 2.0)
    @test rm2_vals(rm2_run(opt=[("COMPRD", "4") => :eps]), "PAR_UCMRK") == rm2_vals(st, "PAR_UCMRK")  # IF(EPS) is true
    # an absent COEF_PVT under a record: a division by zero
    @test_throws DomainError rm2_run(opt=[("COMPRD", "4") => 1.0], pvt=false)
    # the same where the only record has an RX_MARK member: the division is not evaluated, the record becomes 0 and goes
    @test isempty(rm2_vals(rm2_run(opt=[("COMPRD", "4") => 1.0], pvt=false, marked=true), "PAR_UCMRK"))
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rptmisc_part1! and rptmisc_part2! on postsolve/ against final/ (layer 4): $ref" begin
            fin = joinpath(ref, "final")
            f = load_dump(fin)
            st = run_reports!(postsolve_state(ref); steps=[RPTLITE_STEP, RPTLITE_FLOWS_STEP])
            # what rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt leave (M1.6 changes 6 to 11, not translated yet)
            l, pa = rpt_level(st, "VAR_NCAP"), rpt_param(st, "NCAP_PASTI")
            d = Dict{NTuple{3,String},Float64}()
            for k in rpt_set(st, "RTP").keys                 # rpt_obj.rpt L12: RTP_CAPVL(RTP)=VAR_NCAP.L(RTP)+NCAP_PASTI(RTP);
                x = gv(l, k) + gv(pa, k)
                iszero(x) || (d[k] = x.v)
            end
            rpt_put!(st, "RTP_CAPVL", GamsParam{3}("RTP_CAPVL", collect(keys(d)), d))
            rpt_put!(st, "NCAP_YES", GamsSet(read_symbol(f, "NCAP_YES")))
            rpt_put!(st, "COEF_OBJINV", GamsParam(read_symbol(f, "COEF_OBJINV")))
            rpt_put_attr!(st, "VAR_NCAP", "marginal", TIMES._column_param("VAR_NCAP", read_symbol(f, "VAR_NCAP"), "marginal"))
            rpt_put_attr!(st, "VAR_SCAP", "level", TIMES._column_param("VAR_SCAP", read_symbol(f, "VAR_SCAP"), "level"))
            run_reports!(st; steps=[RPTMISC_STEP_1, RPTMISC_STEP_2])
            for rtol in (1e-6, 0.0)
                r = layer4(st, fin; rtol)
                stat = Dict(x.name => x.status for x in r.symbols)
                # rpt_dam.mod L16 (rptmain.mod L38, under `$IF DEFINED DAM_COST`) writes RXX again after the reports of rptlite.rpt
                dam = TIMES.rpt_has(st, "DAM_COST") && !isempty(rpt_param(st, "DAM_COST").values)
                @test all(n -> stat[n] in (:pass, :unchanged), vcat(["PAR_FLO", "F_IN", "F_OUT", "PAR_COMPRDL", "PAR_COMNETL", "VAR_COMNET", "VAL_FLO",
                                                                     "PAR_CUMFLOL", "PAR_CUMFLOM", "PAR_CUMCST", "P_OUT", "PAR_UCMRK"], dam ? String[] : ["RXX"]))
                @test issubset([x.name for x in mismatches(r)], dam ? ["RTTC", "RXX"] : ["RTTC"])
            end
        end
    end
end
