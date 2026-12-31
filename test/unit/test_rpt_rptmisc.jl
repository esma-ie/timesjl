# M1.6 change 12, part 1 (docs/m16-plan.md, "The changes", row 12): rptmisc.rpt L11-108, TIMES
# v4.9.8 (src/report/rptmisc.jl).
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: one region, the processes P1
#    (ordinary), P2 (early retirement, PRC_RCAP), PS (a storage process of RP_STL) and PX (in
#    RTP with no capacity), the commodities C1, C2 and CAGG (an aggregate of C1 and C2). The
#    values the tests expect are written as the GAMS expression, in its order. The symbols that
#    rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt write before rptmisc.rpt (RTP_CAPVL, NCAP_YES,
#    COEF_OBJINV) are part of the dump.
#    Not in the dump: a state where VNRET is defined and PRC_RCAP is empty; an EPS COEF_OBJINV
#    (L44's division error). A timeslice with no member of RS_BELOW (L18, G121) is tested by its
#    values: +INF where NCAP_YES holds, nothing elsewhere.
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders of TIMES_Demo demo12 or of a
#    crafted case, `;` between them), not in CI: `rptlite!`, `rptlite_flows!` and
#    `rptmisc_part1!` on `postsolve/` against `final/` (layer 4, 1e-6 and exact), with the
#    symbols of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt supplied first (RTP_CAPVL by
#    rpt_obj.rpt L12; NCAP_YES, COEF_OBJINV, VAR_NCAP.M and VAR_SCAP.L from `final/`): those
#    files are M1.6 changes 6 to 11. Every symbol the part writes passes but those part 2
#    finishes: PAR_COMNETL, on a run with a timeslice option F_IN and F_OUT, and with COMPRD.1 above
#    0 PAR_COMPRDL. PAR_FLO and
#    F_INOUTS pass on every run.
#    TIMES_Demo is CC BY 4.0 (redistribute = "public", reference/suite.toml, reference/crafted.toml).

using Test, JSON
using TIMES: ReportState, postsolve_state, run_reports!, layer4, mismatches, rpt_set, rpt_param, rpt_records, rpt_level,
             rpt_put!, rpt_put_attr!, GamsParam, GamsSet, gv, rptmisc_part1!, rptmisc_rdf!, rptmisc_act!, RPTMISC_STEP_1,
             RPTLITE_STEP, RPTLITE_FLOWS_STEP
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module RptMiscHelpers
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
end # module RptMiscHelpers

const RM_RET = "RET"      # stands for the second label of PASTCV (one byte, A4 hex, in the GAMS source)

# The state before rptmisc.rpt L11. `opt`: the records of RPT_OPT; `grp`: the members of UC_GRPTYPE;
# `below`: the members of RS_BELOW; `extra`: more symbols; `scap`: the level of VAR_SCAP(REG1,2010,2020,P2); `pasti`: NCAP_PASTI(REG1,1990,P2);
# `ncap_yes`: the members of NCAP_YES; `pvt2010`: COEF_PVT(REG1,2010), `:eps` or `nothing` for no record; `actm0`: more records of PAR_ACTM.
function rptmisc_dump(dir; opt=[], grp=["COMNET", "COMPRD", "ACT", "FLO", "IRE", "CAP", "NCAP", "COMCON", "UCN"],
                      below=[("REG1", "ANNUAL", "S1"), ("REG1", "ANNUAL", "S2")], scap=0.4, pasti=4.0, extra=[],
                      ncap_yes=[("REG1", "2010", "PS")], pvt2010=2.0, actm0=[])
    y = ("REG1", "2010", "2010")
    RptMiscHelpers.write_dump(dir, [
        ("ALL_REG", :set, ["*"], [("REG1",)]), ("REG", :set, ["ALL_REG"], [("REG1",)]), ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("1980",), ("1990",), ("2000",), ("2005",), ("2010",), ("2020",), ("0",)]), ("LL", :alias, "ALLYEAR"),
        ("MODLYEAR", :set, ["ALLYEAR"], [("1980",), ("1990",), ("2000",), ("2010",), ("2020",)]), ("V", :alias, "MODLYEAR"),
        ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]), ("T", :alias, "MILESTONYR"), ("TT", :alias, "MILESTONYR"),
        ("PASTYEAR", :set, ["ALLYEAR"], [("1980",), ("1990",)]), ("PYR", :alias, "PASTYEAR"),
        ("PYR_S", :set, ["ALLYEAR"], [("1990",)]),                       # 1980 is a past year outside PYR_S: its RTFORC is not taken off (L34)
        ("PRC", :set, ["*"], [("P1",), ("P2",), ("PS",), ("PX",)]), ("P", :alias, "PRC"),
        ("COM_GRP", :set, ["*"], [("C1",), ("C2",), ("CAGG",), ("NRG",), ("DEM",), ("ELC",), ("PK",)]), ("CG", :alias, "COM_GRP"),
        ("COM", :set, ["COM_GRP"], [("C1",), ("C2",), ("CAGG",)]), ("C", :alias, "COM"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("S1",), ("S2",)]), ("S", :alias, "ALL_TS"), ("TS", :alias, "ALL_TS"),
        ("ANNUAL", :set, ["ALL_TS"], [("ANNUAL",)]),
        ("IN_OUT", :set, ["*"], [("IN",), ("OUT",)]), ("IO", :alias, "IN_OUT"),
        ("PASTCV", :set, ["*"], [("0",), (RM_RET,)]),
        ("UC_GRPTYPE", :set, ["*"], [(g,) for g in grp]),
        ("COM_TYPE", :set, ["COM_GRP"], [("DEM",), ("NRG",)]), ("NRG_TYPE", :set, ["*"], [("ELC",)]),
        ("RPT_OPT", :parameter, ["*", "*"], opt),
        # L11
        ("COEF_PVT", :parameter, ["R", "ALLYEAR"],
         vcat(pvt2010 === nothing ? [] : [("REG1", "2010") => pvt2010], [("REG1", "2020") => -0.5, ("REG1", "2000") => 4.0])),
        ("R_DF", :parameter, ["R", "ALLYEAR"], [("REG1", "2000") => 0.9, ("REG1", "2020") => 7.0]),
        # L13-24
        ("RTP_VINTYR", :set, ["R", "ALLYEAR", "ALLYEAR", "P"], [(y..., "P1"), ("REG1", "2000", "2010", "P1"), (y..., "PS"), ("REG1", "2000", "2010", "PS")]),
        ("PRC_TS", :set, ["ALL_REG", "PRC", "ALL_TS"],
         [("REG1", "P1", "S1"), ("REG1", "P1", "S2"), ("REG1", "PS", "S1"), ("REG1", "PS", "S2"), ("REG1", "PS", "ANNUAL")]),
        ("VAR_ACT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S"],
         [(y..., "PS", "S1") => (10.0, 0.3), (y..., "PS", "S2") => (20.0, 0.0), (y..., "PS", "ANNUAL") => (1.0, 0.0),
          ("REG1", "2000", "2010", "PS", "S1") => (5.0, 0.0), ("REG1", "2000", "2010", "PS", "S2") => (15.0, 0.0),   # (2000,PS) is not in NCAP_YES: no shift (L18)
          (y..., "P1", "S1") => (4.0, 0.123456789), (y..., "P1", "S2") => (:eps, -0.2),
          (y..., "P1", "ANNUAL") => (8.0, 4e-8),                         # ANNUAL is not in PRC_TS of P1; the marginal rounds to 0
          ("REG1", "2000", "2010", "P1", "S1") => (-3.0, 0.5),            # a negative level: below any threshold of L91
          ("REG1", "2000", "2010", "P1", "S2") => (0.0, 5e-7),           # times R_DF: 2.5e-7, a half at the seventh decimal
          ("REG1", "2020", "2020", "P1", "S1") => (3.0, 0.25),           # not in RTP_VINTYR: a marginal (L21), no level (L15)
          ("REG1", "2005", "2010", "P1", "S1") => (9.0, 0.9)]),          # 2005 is not in V: neither
        ("RP_STL", :set, ["R", "P", "*", "*"], [("REG1", "PS", "ANNUAL", "N")]),
        ("RLUP", :set, ["R", "*", "*"], [("REG1", "DAYNITE", "ANNUAL")]),
        ("TS_GROUP", :set, ["ALL_REG", "*", "ALL_TS"], [("REG1", "ANNUAL", "ANNUAL")]),
        ("G_YRFR", :parameter, ["ALL_REG", "ALL_TS"], [("REG1", "ANNUAL") => 1.0]),
        ("TS_CYCLE", :parameter, ["R", "ALL_TS"], [("REG1", "ANNUAL") => 73.0]),
        ("RS_BELOW", :set, ["ALL_REG", "ALL_TS", "ALL_TS"], below),
        ("TS_MAP", :set, ["ALL_REG", "ALL_TS", "ALL_TS"], [("REG1", "ANNUAL", "ANNUAL"), ("REG1", "ANNUAL", "S1"), ("REG1", "ANNUAL", "S2")]),
        ("VNT", :set, ["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2000", "2010"), ("2020", "2020")]),
        ("NCAP_YES", :set, ["R", "ALLYEAR", "P"], ncap_yes),
        ("YKVAL", :parameter, ["ALLYEAR", "ALLYEAR"], [("2020", "2020") => 7.0]),
        ("PAR_ACTL", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "S"], []),
        ("PAR_ACTM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "S"], vcat([(y..., "PS", "S1") => 99.0], actm0)),
        ("EQL_ACTBND", :equation, ["R", "ALLYEAR", "P", "S"], [("REG1", "2010", "P1", "S1") => (0.0, -0.4), ("REG1", "2010", "P1", "S2") => (0.0, 1.0)]),
        ("EQG_ACTBND", :equation, ["R", "ALLYEAR", "P", "S"], [("REG1", "2010", "P1", "S1") => (0.0, 0.6)]),
        ("EQE_ACTBND", :equation, ["R", "ALLYEAR", "P", "S"], [("REG1", "2020", "P1", "S2") => (0.0, :eps)]),
        # L26-44
        ("RTP", :set, ["R", "ALLYEAR", "P"],
         [("REG1", "1990", "P1"), ("REG1", "2000", "P1"), ("REG1", "2010", "P1"), ("REG1", "2020", "P1"),
          ("REG1", "1990", "P2"), ("REG1", "2010", "P2"), ("REG1", "2020", "P2"), ("REG1", "2010", "PX"),
          ("REG1", "2005", "P2")]),                                      # 2005 is not in V
        ("RTP_CPTYR", :set, ["R", "ALLYEAR", "ALLYEAR", "P"],
         [("REG1", "1990", "2010", "P1"), ("REG1", "2010", "2010", "P1"), ("REG1", "2010", "2020", "P1"), ("REG1", "2020", "2020", "P1"),
          ("REG1", "1990", "2010", "P2"), ("REG1", "2010", "2010", "P2"), ("REG1", "2010", "2020", "P2")]),
        ("RTP_CAPYR", :set, ["R", "ALLYEAR", "ALLYEAR", "P"], [("REG1", "1990", "2010", "P1")]),          # cleared by L29
        ("COEF_CAP", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P"], [("REG1", "2010", "2010", "P1") => 0.3]),   # cleared by L29
        ("COEF_CPT", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P"],
         [("REG1", "1990", "2010", "P1") => 0.8, ("REG1", "2010", "2010", "P1") => 1.0, ("REG1", "2010", "2020", "P1") => 0.5,
          ("REG1", "2020", "2020", "P1") => 1.0, ("REG1", "1990", "2010", "P2") => 1.0, ("REG1", "2010", "2010", "P2") => 1.0,
          ("REG1", "2010", "2020", "P2") => 1.0, ("REG1", "1980", "2020", "P1") => 0.5]),
        ("VAR_NCAP", :variable, ["R", "ALLYEAR", "P"],
         [("REG1", "2010", "P1") => (3.0, 0.6), ("REG1", "2020", "P1") => (:eps, 0.0), ("REG1", "2010", "P2") => (2.0, -0.9),
          ("REG1", "1990", "P1") => (5.0, 0.1),
          ("REG1", "2020", "P2") => (-0.7, 0.0),                         # a negative level: below any threshold of L95
          ("REG1", "2005", "P2") => (1.0, 0.0),                          # in RTP, 2005 not in V: no PAR_NCAPL (L43)
          ("REG1", "2005", "P1") => (0.0, 0.4)]),                        # not in RTP: no PAR_NCAPM (L44)
        ("VAR_CAP", :variable, ["R", "ALLYEAR", "P"],
         [("REG1", "2010", "P1") => (3.0, 0.7), ("REG1", "2020", "P1") => (1.5, 0.0), ("REG1", "2010", "P2") => (2.0, :eps)]),
        ("EQE_CPT", :equation, ["R", "ALLYEAR", "P"],
         [("REG1", "2010", "P1") => (0.0, 9.0), ("REG1", "2020", "P1") => (0.0, -0.3), ("REG1", "2010", "P2") => (0.0, 5.0),
          ("REG1", "2020", "P2") => (0.0, 0.8)]),
        ("NCAP_PASTI", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "1990", "P1") => 10.0, ("REG1", "1990", "P2") => pasti, ("REG1", "1980", "P1") => 2.0]),
        ("RTFORC", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P"], [("REG1", "1990", "2010", "P2") => 0.5,
          ("REG1", "2000", "2010", "P1") => 0.2,                         # P1 is not in PRC_RCAP: no retirement record (L36)
          ("REG1", "1980", "2020", "P1") => 0.3]),                       # 1980 is not in PYR_S
        ("PRC_RCAP", :set, ["R", "P"], [("REG1", "P2")]),
        ("VAR_SCAP", :variable, ["R", "ALLYEAR", "ALLYEAR", "P"], [("REG1", "2010", "2020", "P2") => (scap, 0.0), ("REG1", "1990", "2010", "P2") => (1.5, 0.0)]),
        ("VAR_RCAP", :variable, ["R", "ALLYEAR", "ALLYEAR", "P"],
         [("REG1", "2010", "2020", "P2") => (0.1, 0.0), ("REG1", "2010", "2010", "P2") => (0.3, 0.0), ("REG1", "2010", "2020", "P1") => (0.2, 0.0)]),
        ("VNTRT", :set, ["ALLYEAR", "ALLYEAR"], [("1990", "2010"), ("1990", "2020"), ("2000", "2010"), ("2000", "2020"), ("2010", "2020")]),
        ("PAR_CAPL", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "PX") => 9.0]),                 # in RTP, the sum is 0: removed
        ("PAR_PASTI", :parameter, ["R", "ALLYEAR", "P", "*"], []),
        ("PAR_CUMRET", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P"], []),
        ("PAR_CAPM", :parameter, ["R", "ALLYEAR", "P"], []),
        ("PAR_CAPBD", :parameter, ["R", "ALLYEAR", "P", "*"], []),
        ("CAP_BND", :parameter, ["R", "ALLYEAR", "P", "*"],
         [("REG1", "2010", "P1", "LO") => 1.0, ("REG1", "2010", "P1", "UP") => 6.0, ("REG1", "2020", "P1", "UP") => Inf,
          ("REG1", "2005", "P1", "LO") => 2.0]),                         # (REG1,2005,P1) is not in RTP
        ("RCAP_BND", :parameter, ["R", "ALLYEAR", "P", "*"], [("REG1", "2020", "P2", "N") => 1.0, ("REG1", "2010", "P2", "N") => 1.0]),
        ("PRC_RESID", :parameter, ["R", "ALLYEAR", "P"],
         [("REG1", "2020", "P2") => 0.7, ("REG1", "2010", "P2") => 0.6,             # (2010,P2) is not in RTP_OFF
          ("REG1", "2020", "P1") => 0.9]),                                           # (2020,P1) has no RCAP_BND 'N'
        ("RTP_OFF", :set, ["R", "ALLYEAR", "P"], [("REG1", "2020", "P2"), ("REG1", "2020", "P1")]),
        ("PAR_NCAPL", :parameter, ["R", "ALLYEAR", "P"], []),
        ("PAR_NCAPM", :parameter, ["R", "ALLYEAR", "P"], []),
        ("COEF_OBJINV", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "P1") => 2.0, ("REG1", "2010", "P2") => 3.0, ("REG1", "2005", "P1") => 2.0]),
        # L46-65
        ("VAR_COMPRD", :variable, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C1", "S1") => (5.0, 0.2), ("REG1", "2010", "C1", "S2") => (7.0, 0.0),
          ("REG1", "2010", "C2", "ANNUAL") => (6.0, 0.0)]),              # C2 is LO in RC_AGP: its production is not aggregated
        ("VAR_COMNET", :variable, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C2", "ANNUAL") => (4.0, -0.6), ("REG1", "2005", "C2", "ANNUAL") => (1.0, 1.0),       # 2005 is not in T
          ("REG1", "2010", "C1", "S1") => (1.0, 0.0)]),                  # C1 is FX in RC_AGP: its net is not aggregated
        ("PAR_COMPRDL", :parameter, ["R", "ALLYEAR", "C", "S"], []), ("PAR_COMPRDM", :parameter, ["R", "ALLYEAR", "C", "S"], []),
        ("PAR_COMNETL", :parameter, ["R", "ALLYEAR", "C", "S"], []), ("PAR_COMNETM", :parameter, ["R", "ALLYEAR", "C", "S"], []),
        ("COM_AGG", :parameter, ["REG", "ALLYEAR", "COM", "COM"], [("REG1", "2010", "C1", "CAGG") => 2.0, ("REG1", "2010", "C2", "CAGG") => 0.5]),
        ("AGR", :set, ["REG", "COM"], []),
        ("RTC", :set, ["R", "ALLYEAR", "C"], [("REG1", "2010", "C1"), ("REG1", "2010", "C2"), ("REG1", "2010", "CAGG")]),
        ("RTCS_VARC", :set, ["R", "ALLYEAR", "C", "ALL_TS"],
         [("REG1", "2010", "C1", "S1"), ("REG1", "2010", "C1", "S2"), ("REG1", "2010", "C2", "ANNUAL"),
          ("REG1", "2010", "CAGG", "ANNUAL"), ("REG1", "2010", "CAGG", "S1"),
          ("REG1", "2010", "C1", "ANNUAL")]),                            # C1 is not in AGR: no AGG_OUT
        ("RC_AGP", :set, ["REG", "COM", "*"], [("REG1", "C1", "FX"), ("REG1", "C2", "LO")]),
        ("RS_FR", :parameter, ["R", "ALL_TS", "ALL_TS"],
         [("REG1", "ANNUAL", "ANNUAL") => 1.0, ("REG1", "ANNUAL", "S1") => 1.0, ("REG1", "ANNUAL", "S2") => 1.0,
          ("REG1", "S1", "S1") => 1.0, ("REG1", "S1", "ANNUAL") => 0.25]),
        ("RTCS_FR", :parameter, ["R", "ALLYEAR", "C", "ALL_TS", "ALL_TS"], [("REG1", "2010", "C1", "ANNUAL", "S1") => 0.1]),
        ("AGG_OUT", :parameter, ["R", "ALLYEAR", "C", "ALL_TS"], [("REG1", "2010", "C1", "ANNUAL") => 77.0]),   # C1 is not in AGR: not assigned
        ("PAR_COMBALEM", :parameter, ["R", "ALLYEAR", "C", "ALL_TS"], []), ("PAR_PEAKM", :parameter, ["R", "ALLYEAR", "COM_GRP", "ALL_TS"], []),
        ("EQG_COMBAL", :equation, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C1", "S1") => (2.0, 3.0), ("REG1", "2010", "C2", "ANNUAL") => (0.0, 2.0)]),
        ("EQE_COMBAL", :equation, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C1", "S1") => (0.0, -1.0)]),
        ("EQ_PEAK", :equation, ["R", "ALLYEAR", "COM_GRP", "S"], [("REG1", "2010", "PK", "S1") => (0.0, 4.0)]),
        ("PAR_COMBALGM", :parameter, ["R", "ALLYEAR", "C", "S"], []),
        # L67-87
        ("UNCD1", :set, ["*"], [("X",)]),                                # cleared by L70
        ("RTP_CAPVL", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "P1") => 3.0, ("REG1", "2010", "P2") => 2.0]),
        ("COEF_ICOM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C"], [(y..., "P1", "C1") => 0.5]),
        ("COEF_OCOM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C"],
         [("REG1", "2010", "2020", "P2", "C2") => 2.0, ("REG1", "2010", "2020", "P1", "C2") => 1.0,
          ("REG1", "2010", "2010", "P2", "C2") => 1.0]),                 # VN2T(2010,2010) is absent: the lead is 0, (2010,2010) is not in VNTRT
        ("COEF_RCOM", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C"],
         [("REG1", "2010", "2020", "P2", "C2") => 3.0, ("REG1", "2010", "2010", "P2", "C2") => 1.0,
          ("REG1", "2010", "2020", "P1", "C2") => 1.0]),                 # (2010,P1,C2) is not in RCAP_OCAP: no term of L73
        ("RCAP_OCAP", :parameter, ["R", "ALLYEAR", "P", "C"], [("REG1", "2010", "P2", "C2") => 1.0]),
        ("VN2T", :parameter, ["ALLYEAR", "ALLYEAR"], [("2010", "2020") => 1.0]),
        ("RVPRL", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "P2") => 1.0, ("REG1", "2010", "P1") => 1.0]),
        ("NCAP_COM", :parameter, ["R", "ALLYEAR", "P", "C", "IO"], [("REG1", "2010", "P2", "C1", "IN") => 0.2]),
        ("COEF_CIO", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "IO"], [("REG1", "2010", "2020", "P2", "C1", "IN") => 0.5]),
        ("F_INOUT", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "IO"], [(y..., "PX", "C1", "IN") => 44.0]),    # cleared by L70
        ("F_INOUTS", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IO"],
         [(y..., "P1", "C1", "ANNUAL", "IN") => 0.5, (y..., "P1", "C2", "S1", "OUT") => 0.25]),          # as sol_ire.rpt L19 left it
        ("TOP", :set, ["R", "P", "C", "IO"], [("REG1", "P1", "C1", "IN"), ("REG1", "P1", "C2", "OUT"), ("REG1", "PS", "C1", "OUT")]),
        ("RPCS_VAR", :set, ["R", "P", "C", "S"], [("REG1", "PS", "C1", "S1")]),
        ("PAR_FLO", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"],
         [(y..., "P1", "C1", "S1") => 6.0, (y..., "P1", "C2", "S1") => 9.0, (y..., "P1", "CAGG", "S1") => 1.0,      # CAGG: not in TOP
          (y..., "P1", "C1", "S2") => 0.05]),
        ("PAR_IRE", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "*"],
         [(y..., "P1", "C2", "S2", "EXP") => 2.0, (y..., "P1", "C1", "S2", "IMP") => 3.0]),
        ("VAR_SIN", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"],
         [(y..., "PS", "C1", "S1") => (1.2, 0.0), (y..., "PS", "C1", "S2") => (5.0, 0.0)]),                 # S2: not in RPCS_VAR
        ("VAR_SOUT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"],
         [(y..., "PS", "C1", "S1") => (2.0, 0.0), (y..., "PS", "C1", "S2") => (5.0, 0.0)]),
        ("STG_EFF", :parameter, ["R", "ALLYEAR", "P"], [("REG1", "2010", "PS") => 0.9]),
        ("F_IN", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], []), ("F_OUT", :parameter, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], []),
        # L101-108
        ("MY_TS", :set, ["ALL_TS"], [("ANNUAL",), ("S1",)]),
        ("RVTPC", :set, ["R", "ALLYEAR", "ALLYEAR", "P", "C"], [(y..., "P1", "C1")]),
        ("RCS", :set, ["R", "C", "ALL_TS"], [("REG1", "C1", "S1")]),
        extra...,
    ])
end

rm_state(dir) = ReportState(dir; labels=String[], switches=Dict{String,String}())
function rm_vals(st, n)
    r = rpt_records(st, n)
    Dict(k => (r.special["value"][i] == SV_EPS ? :eps : r.values["value"][i]) for (i, k) in enumerate(r.keys))
end
function rm_attr(st, n, col)
    r = rpt_records(st, n)
    Dict(k => (r.special[col][i] == SV_EPS ? :eps : r.values[col][i]) for (i, k) in enumerate(r.keys))
end
rm_set(st, n) = Set(rpt_set(st, n).keys)

@testset "rptmisc.rpt L11-108 on a hand-made dump, no report option" begin
    y = ("REG1", "2010", "2010")
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir())))
    # L11: 1/COEF_PVT for the milestone years; the entry of 2000 is left alone
    @test rm_vals(st, "R_DF") == Dict(("REG1", "2000") => 0.9, ("REG1", "2010") => 1 / 2.0, ("REG1", "2020") => -1 / 0.5)
    # L15, then L17-19 for PS (Z = 1*365/73 = 5; YKVAL = min(10/5, 20/5) = 2): S1 becomes 10+2*(1-(1+5)) = 0
    # and leaves no record, S2 20+2*(1-6), ANNUAL 1+2*(1-0)
    @test rm_vals(st, "YKVAL") == Dict(("2010", "2010") => 2.0)
    @test rm_vals(st, "PAR_ACTL") == Dict((y..., "PS", "S2") => 20.0 + 2.0 * (1 - (1 + 5.0)), (y..., "PS", "ANNUAL") => 1.0 + 2.0 * 1,
                                          (y..., "P1", "S1") => 4.0, (y..., "P1", "S2") => :eps, ("REG1", "2000", "2010", "P1", "S1") => -3.0,
                                          ("REG1", "2000", "2010", "PS", "S1") => 5.0, ("REG1", "2000", "2010", "PS", "S2") => 15.0)
    # L21: rounded to 7 decimals; a marginal that rounds to 0 leaves no record; the old record of PS
    # is replaced. L22-24 under '0': EQG over EQL at S1, an EPS marginal stays
    @test rm_vals(st, "PAR_ACTM") == Dict(
        (y..., "PS", "S1") => 0.15, (y..., "P1", "S1") => 0.0617284, (y..., "P1", "S2") => -0.1,
        ("REG1", "2000", "2010", "P1", "S1") => 0.25, ("REG1", "2020", "2020", "P1", "S1") => -0.5,
        ("REG1", "2000", "2010", "P1", "S2") => 3.0e-7,                               # the half goes away from zero
        ("REG1", "0", "2010", "P1", "S1") => 0.6 * 0.5, ("REG1", "0", "2010", "P1", "S2") => 1.0 * 0.5,
        ("REG1", "0", "2020", "P1", "S2") => :eps)
    # L29-30 are cleared again by L70
    @test isempty(rm_set(st, "RTP_CAPYR"))
    # L31: VAR_CAP.M from EQE_CPT.M where it has none (an EPS marginal counts as one); a new record for (2020,P2)
    @test rm_attr(st, "VAR_CAP", "marginal") == Dict(("REG1", "2010", "P1") => 0.7, ("REG1", "2020", "P1") => -0.3,
                                                     ("REG1", "2010", "P2") => :eps, ("REG1", "2020", "P2") => 0.8)
    @test rm_attr(st, "VAR_CAP", "upper")[("REG1", "2020", "P2")] == Inf && rm_attr(st, "VAR_CAP", "level")[("REG1", "2010", "P1")] == 3.0
    # L33: an EPS level is in RTP_CAPYR and adds nothing; PX (no capacity) loses its record
    @test rm_vals(st, "PAR_CAPL") == Dict(("REG1", "2010", "P1") => 1.0 * 3.0, ("REG1", "2020", "P1") => 0.5 * 3.0,
                                          ("REG1", "2010", "P2") => 2.0, ("REG1", "2020", "P2") => 2.0)
    # L34 under '0' (RTFORC is taken off for a year of PYR_S); L36 under the second label of PASTCV
    @test rm_vals(st, "PAR_PASTI") == Dict(("REG1", "2010", "P1", "0") => 0.8 * 10.0, ("REG1", "2010", "P2", "0") => 1.0 * 4.0 - 0.5,
                                           ("REG1", "2020", "P1", "0") => 0.5 * 2.0,       # 1980: RTFORC (0.3) stays in
                                           ("REG1", "2010", "P2", RM_RET) => -(1.5 * 1.0 - 0.5), ("REG1", "2020", "P2", RM_RET) => -(0.4 * 1.0))
    @test rm_vals(st, "COEF_CAP") == Dict(("REG1", "2010", "2020", "P2") => 0.4, ("REG1", "1990", "2010", "P2") => 1.5)
    @test isempty(rm_vals(st, "PAR_CUMRET"))                                      # L37: CAP.5 is not set
    @test rm_vals(st, "PAR_CAPM") == Dict(("REG1", "2010", "P1") => 0.7 * 0.5, ("REG1", "2020", "P1") => -0.3 * -2.0,
                                          ("REG1", "2010", "P2") => :eps, ("REG1", "2020", "P2") => 0.8 * -2.0)
    # L39-41: an upper bound of INF is not reported; L40 needs RTP_OFF and RCAP_BND 'N'
    @test rm_vals(st, "PAR_CAPBD") == Dict(("REG1", "2010", "P1", "LO") => 1.0, ("REG1", "2010", "P1", "UP") => 6.0, ("REG1", "2020", "P2", "UP") => 0.7)
    @test rm_vals(st, "PAR_NCAPL") == Dict(("REG1", "2010", "P1") => 3.0, ("REG1", "2020", "P1") => :eps, ("REG1", "2010", "P2") => 2.0,
                                           ("REG1", "1990", "P1") => 5.0, ("REG1", "2020", "P2") => -0.7)
    @test rm_vals(st, "PAR_NCAPM") == Dict(("REG1", "2010", "P1") => 0.6 / 2.0, ("REG1", "2010", "P2") => -0.9 / 3.0)   # none without COEF_OBJINV
    # L50-53
    @test rm_vals(st, "PAR_COMPRDL") == Dict(("REG1", "2010", "C1", "S1") => 5.0, ("REG1", "2010", "C1", "S2") => 7.0,
                                             ("REG1", "2010", "C2", "ANNUAL") => 6.0)
    @test rm_vals(st, "PAR_COMPRDM") == Dict(("REG1", "2010", "C1", "S1") => 0.2 * 0.5)
    @test rm_vals(st, "PAR_COMNETL") == Dict(("REG1", "2010", "C2", "ANNUAL") => 4.0, ("REG1", "2010", "C1", "S1") => 1.0)
    @test rm_vals(st, "PAR_COMNETM") == Dict(("REG1", "2010", "C2", "ANNUAL") => -0.6 * 0.5)
    # L54-59: CAGG from C1 (its production, RC_AGP FX) and C2 (its net, RC_AGP LO); AGR is cleared
    @test rm_vals(st, "AGG_OUT") == Dict(
        ("REG1", "2010", "CAGG", "ANNUAL") => 2.0 * (1.0 * (1 + 0.1) * 5.0 + 1.0 * (1 + 0.0) * 7.0) + 0.5 * (1.0 * 1 * 4.0),
        ("REG1", "2010", "CAGG", "S1") => 2.0 * (1.0 * 1 * 5.0) + 0.5 * (0.25 * 1 * 4.0),
        ("REG1", "2010", "C1", "ANNUAL") => 77.0)
    @test isempty(rm_set(st, "AGR"))
    # L62-64: EQE over EQG; L65 is not run
    @test rm_vals(st, "PAR_COMBALEM") == Dict(("REG1", "2010", "C1", "S1") => -1.0 * 0.5, ("REG1", "2010", "C2", "ANNUAL") => 2.0 * 0.5)
    @test rm_vals(st, "PAR_PEAKM") == Dict(("REG1", "2010", "PK", "S1") => 4.0 * 0.5)
    @test isempty(rm_vals(st, "PAR_COMBALGM"))
    # L70-75: the old record gone; L73's term for P2 (the year 1 place after 2010 is 2020, in VNTRT)
    @test rm_vals(st, "F_INOUT") == Dict(
        (y..., "P1", "C1", "IN") => 0.5 * 3.0,
        ("REG1", "2010", "2020", "P2", "C2", "OUT") => 2.0 * 2.0 + (-2.0 * 0.4 + 3.0 * 0.1),
        ("REG1", "2010", "2020", "P1", "C2", "OUT") => 1.0 * 3.0,
        (y..., "P2", "C2", "OUT") => 1.0 * 2.0,
        (y..., "P2", "C1", "IN") => (2.0 - 0.0) * 1.0 * 0.2 * (1 + 0.0),
        ("REG1", "2010", "2020", "P2", "C1", "IN") => (2.0 - 0.4) * 1.0 * 0.2 * (1 + 0.5))
    # L79-82: TOP IN, exports, storage input under RPCS_VAR, then F_INOUTS (0.5 + 1.5 at ANNUAL)
    @test rm_vals(st, "F_IN") == Dict(
        (y..., "P1", "C1", "S1") => 6.0, (y..., "P1", "C1", "S2") => 0.05, (y..., "P1", "C2", "S2") => 2.0, (y..., "PS", "C1", "S1") => 1.2,
        (y..., "P1", "C1", "ANNUAL") => 0.5 + 0.5 * 3.0, (y..., "P2", "C1", "ANNUAL") => 0.4,
        ("REG1", "2010", "2020", "P2", "C1", "ANNUAL") => (2.0 - 0.4) * 1.0 * 0.2 * (1 + 0.5))
    # L84: the storage output joins PAR_FLO
    @test rm_vals(st, "PAR_FLO") == Dict((y..., "P1", "C1", "S1") => 6.0, (y..., "P1", "C2", "S1") => 9.0, (y..., "P1", "CAGG", "S1") => 1.0,
                                         (y..., "P1", "C1", "S2") => 0.05, (y..., "PS", "C1", "S1") => 2.0 * 0.9)
    # L85-87
    @test rm_vals(st, "F_OUT") == Dict(
        (y..., "P1", "C2", "S1") => 9.0 + 0.25, (y..., "PS", "C1", "S1") => 2.0 * 0.9, (y..., "P1", "C1", "S2") => 3.0,
        ("REG1", "2010", "2020", "P2", "C2", "ANNUAL") => 2.0 * 2.0 + (-2.0 * 0.4 + 3.0 * 0.1), ("REG1", "2010", "2020", "P1", "C2", "ANNUAL") => 3.0,
        (y..., "P2", "C2", "ANNUAL") => 2.0)
    # L103-108: no option, so UNCD1 stays empty (L70 cleared it) and RPT_OPT has no FLO.1; MY_TS is the last timeslice
    @test isempty(rm_set(st, "UNCD1")) && isempty(rm_vals(st, "RPT_OPT"))
    @test rm_set(st, "MY_TS") == Set([("S2",)])
    @test isempty(rm_vals(st, "F_INOUTS")) && isempty(rm_vals(st, "RTP_CAPVL")) && isempty(rm_set(st, "RVTPC")) && isempty(rm_set(st, "RCS"))
    @test RPTMISC_STEP_1[3] === rptmisc_part1! && occursin("rptmisc.rpt L11-108", RPTMISC_STEP_1[2])
    @test issubset(["PAR_ACTL", "PAR_ACTM", "PAR_CAPL", "PAR_FLO", "F_IN", "F_OUT", "F_INOUTS", "VAR_CAP"], st.written)
    # L18 with no member of RS_BELOW (G121): SMIN over no member is +INF where NCAP_YES holds, so YKVAL(2010,2010) is +INF
    # and L19 gives +INF for every timeslice of TS_MAP (the factor is 1); the old YKVAL(2020,2020) goes; vintage 2000 is
    # not in NCAP_YES and keeps the levels of L15. No stop
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); below=[])))
    @test rm_vals(st, "YKVAL") == Dict(("2010", "2010") => Inf)
    @test rm_vals(st, "PAR_ACTL") == Dict((y..., "PS", "S1") => Inf, (y..., "PS", "S2") => Inf, (y..., "PS", "ANNUAL") => Inf,
                                          (y..., "P1", "S1") => 4.0, (y..., "P1", "S2") => :eps, ("REG1", "2000", "2010", "P1", "S1") => -3.0,
                                          ("REG1", "2000", "2010", "PS", "S1") => 5.0, ("REG1", "2000", "2010", "PS", "S2") => 15.0)
    # the same without NCAP_YES: under a false `$` SMIN gives 0, YKVAL has no entry and PAR_ACTL is as L15 left it
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); below=[], ncap_yes=[])))
    @test isempty(rm_vals(st, "YKVAL"))
    @test rm_vals(st, "PAR_ACTL") == Dict((y..., "PS", "S1") => 10.0, (y..., "PS", "S2") => 20.0, (y..., "PS", "ANNUAL") => 1.0,
                                          (y..., "P1", "S1") => 4.0, (y..., "P1", "S2") => :eps, ("REG1", "2000", "2010", "P1", "S1") => -3.0,
                                          ("REG1", "2000", "2010", "PS", "S1") => 5.0, ("REG1", "2000", "2010", "PS", "S2") => 15.0)
    # L11 with an EPS COEF_PVT (G122): R_DF is an EPS record, every `$=` of a marginal times R_DF stores EPS (L22-24, L38,
    # L51, L53, L62-64) and L21 stores none (ROUND of EPS is 0): the marginals of 2010 go, the old record of PS too
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); pvt2010=:eps)))
    @test rm_vals(st, "R_DF") == Dict(("REG1", "2000") => 0.9, ("REG1", "2010") => :eps, ("REG1", "2020") => -1 / 0.5)
    @test rm_vals(st, "PAR_ACTM") == Dict(("REG1", "2020", "2020", "P1", "S1") => -0.5, ("REG1", "0", "2010", "P1", "S1") => :eps,
                                          ("REG1", "0", "2010", "P1", "S2") => :eps, ("REG1", "0", "2020", "P1", "S2") => :eps)
    @test rm_vals(st, "PAR_CAPM")[("REG1", "2010", "P1")] === :eps && rm_vals(st, "PAR_COMPRDM") == Dict(("REG1", "2010", "C1", "S1") => :eps)
    @test rm_vals(st, "PAR_COMNETM") == Dict(("REG1", "2010", "C2", "ANNUAL") => :eps) && rm_vals(st, "PAR_PEAKM") == Dict(("REG1", "2010", "PK", "S1") => :eps)
    @test rm_vals(st, "PAR_COMBALEM") == Dict(("REG1", "2010", "C1", "S1") => :eps, ("REG1", "2010", "C2", "ANNUAL") => :eps)
    # the same over a '0' record that is there: `$=` stores the EPS product over it (the 55 goes)
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); pvt2010=:eps, actm0=[("REG1", "0", "2010", "P1", "S1") => 55.0])))
    @test rm_vals(st, "PAR_ACTM")[("REG1", "0", "2010", "P1", "S1")] === :eps
    # L11 with no COEF_PVT: no R_DF record; L22-24 are `$=`: a product of zero leaves the record that is there
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); pvt2010=nothing, actm0=[("REG1", "0", "2010", "P1", "S1") => 55.0])))
    @test rm_vals(st, "R_DF") == Dict(("REG1", "2000") => 0.9, ("REG1", "2020") => -1 / 0.5)
    @test rm_vals(st, "PAR_ACTM") == Dict(("REG1", "2020", "2020", "P1", "S1") => -0.5, ("REG1", "0", "2010", "P1", "S1") => 55.0,
                                          ("REG1", "0", "2020", "P1", "S2") => :eps)
    # the state of a run with %STAGES% YES (SW_UNPB is declared, rptmain.stc L16) is refused
    @test_throws "rptmain.stc" rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); extra=[("SW_UNPB", :parameter, ["LL", "*"], [])])))
end

@testset "rptmisc.rpt: the report options of L20-21, L37, L90-100, L103-106" begin
    y = ("REG1", "2010", "2010")
    # ACT.2 below 0: no marginal of an activity variable, the old record of PS goes too; CAP.5: PAR_CUMRET
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); opt=[("ACT", "2") => -1.0, ("CAP", "5") => 1.0])))
    @test rm_vals(st, "PAR_ACTM") == Dict(("REG1", "0", "2010", "P1", "S1") => 0.3, ("REG1", "0", "2010", "P1", "S2") => 0.5,
                                          ("REG1", "0", "2020", "P1", "S2") => :eps)
    @test rm_vals(st, "PAR_CUMRET") == Dict(("REG1", "2010", "2020", "P2") => 0.4, ("REG1", "1990", "2010", "P2") => 1.5)
    # option 9: ACT (an EPS level and a negative level are below 0.1: L91 and L95 compare the signed value), CAP above 0.1 (removed from RPT_OPT, no filter), NCAP,
    # FLO (absolute values), COMPRD
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); opt=[("ACT", "9") => 0.1, ("CAP", "9") => 2.5, ("NCAP", "9") => 0.1,
                                                                ("FLO", "9") => 0.1, ("COMPRD", "9") => 0.1, ("COMNET", "9") => 5.0])))
    @test rm_vals(st, "RPT_OPT") == Dict(("ACT", "9") => 0.1, ("NCAP", "9") => 0.1, ("FLO", "9") => 0.1, ("COMPRD", "9") => 0.1)
    @test !haskey(rm_vals(st, "PAR_ACTL"), (y..., "P1", "S2")) && !haskey(rm_vals(st, "PAR_ACTL"), ("REG1", "2000", "2010", "P1", "S1")) &&
          length(rm_vals(st, "PAR_ACTL")) == 5
    @test length(rm_vals(st, "PAR_CAPL")) == 4 && length(rm_vals(st, "PAR_PASTI")) == 5
    @test !haskey(rm_vals(st, "PAR_NCAPL"), ("REG1", "2020", "P1")) && !haskey(rm_vals(st, "PAR_NCAPL"), ("REG1", "2020", "P2")) &&
          length(rm_vals(st, "PAR_NCAPL")) == 3
    @test !haskey(rm_vals(st, "F_IN"), (y..., "P1", "C1", "S2")) && length(rm_vals(st, "F_IN")) == 6 && length(rm_vals(st, "F_OUT")) == 6
    @test length(rm_vals(st, "PAR_COMPRDL")) == 3 && length(rm_vals(st, "PAR_COMNETL")) == 2
    # CAP.9 at 0.1 (L93-94): PAR_PASTI is compared by its absolute value, and only under the second
    # label of PASTCV: a retirement of -0.4 stays, one of -0.05 goes, a past investment of 0.05 ('0') stays
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); opt=[("CAP", "9") => 0.1])))
    @test length(rm_vals(st, "PAR_CAPL")) == 4 && length(rm_vals(st, "PAR_PASTI")) == 5
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); opt=[("CAP", "9") => 0.1], scap=0.05, pasti=0.55)))
    @test rm_vals(st, "PAR_PASTI") == Dict(("REG1", "2010", "P1", "0") => 0.8 * 10.0, ("REG1", "2010", "P2", "0") => 1.0 * 0.55 - 0.5,
                                           ("REG1", "2020", "P1", "0") => 0.5 * 2.0,
                                           ("REG1", "2010", "P2", RM_RET) => -(1.5 * 1.0 - 0.5))
    # L99-100 stand outside the IF of L90: with no option 9 on any member of UC_GRPTYPE (the IF is false) they still run
    # (a hand-made UC_GRPTYPE without COMPRD and COMNET; in TIMES both are members)
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); grp=["ACT", "FLO", "CAP", "NCAP"],
                                              opt=[("COMPRD", "9") => 6.0, ("COMNET", "9") => 4.5])))
    @test rm_vals(st, "PAR_COMPRDL") == Dict(("REG1", "2010", "C1", "S2") => 7.0, ("REG1", "2010", "C2", "ANNUAL") => 6.0) &&
          isempty(rm_vals(st, "PAR_COMNETL"))
    @test rm_vals(st, "RPT_OPT") == Dict(("COMPRD", "9") => 6.0, ("COMNET", "9") => 4.5)      # L90 did not run: nothing removed
    # L103-106: a commodity type with an option 3, an energy type with an option 1: UNCD1, and FLO.1 = 1
    st = rptmisc_part1!(rm_state(rptmisc_dump(mktempdir(); opt=[("NRG", "3") => -1.0, ("ELC", "1") => 2.0, ("DEM", "1") => 1.0])))
    @test rm_set(st, "UNCD1") == Set([("NRG",), ("ELC",)])
    @test rm_vals(st, "RPT_OPT")[("FLO", "1")] == 1.0
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rptmisc_part1! on postsolve/ against final/ (layer 4): $ref" begin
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
            run_reports!(st; steps=[RPTMISC_STEP_1])
            # F_IN and F_OUT are final after part 1 unless RCS gets members at L113-115: FLO.1 of 1 or more, or RPT_FLOTS ANNUAL
            tsopt = gv(rpt_param(st, "RPT_OPT"), ("FLO", "1")).v >= 1 || uppercase(get(st.switches, "RPT_FLOTS", "")) == "ANNUAL"
            # with COMPRD.1 above 0, L112 keeps in RTTC the commodities with a balance, and L128 or L133 write their PAR_COMPRDL
            comprd1 = gv(rpt_param(st, "RPT_OPT"), ("COMPRD", "1")).v > 0
            for rtol in (1e-6, 0.0)
                r = layer4(st, fin; rtol)
                stat = Dict(x.name => x.status for x in r.symbols)
                @test stat["PAR_FLO"] == :pass && stat["F_INOUTS"] in (:pass, :unchanged)
                allowed = vcat(["PAR_COMNETL"], tsopt ? ["F_IN", "F_OUT"] : String[], comprd1 ? ["PAR_COMPRDL"] : String[])
                @test issubset([x.name for x in mismatches(r)], allowed)
            end
        end
    end
end
