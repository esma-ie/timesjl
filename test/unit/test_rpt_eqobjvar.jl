# M1.6 change 7 (docs/m16-plan.md, "The changes", row 7): eqobjvar.rpt L13-107 as rpt_obj.rpt
# L128 includes it, and rpt_obj.rpt L128-147, TIMES v4.9.8 (src/report/eqobjvar_rpt.jl,
# src/report/rpt_obj_var.jl).
#
# 1. A hand-made dump (Arrow format v1), in a temporary folder: the state after rpt_obj.rpt L127,
#    with PAR_FLO, PAR_IRE and F_INOUTS as rptlite.rpt L141-144 leave them and MY_F, UNCD1, CST_PVP
#    and REG_WOBJ's INVX and FIXX as rpt_obj.rpt L11-127 leave them. Two regions (REG2 has a
#    currency and nothing else), currency CUR1 (CUR2 is not REG1's), the period 2010 with the
#    years 2010 and 2011 of Y_EOH (discount factors 1 and 0.5; 2009 is in PERIODYR but not in
#    Y_EOH) and the period 2020 (factor 0.25). The processes:
#    PA  activity cost, flow cost and delivery cost, flow tax
#    PB  an activity cost in 2011 only: no entry (L22 tests the milestone year)
#    PS  a storage process: RS_STGAV in L24; L56-58 replace what L52-54 gave its flow
#    PU  start-up, shut-down and ramping costs (L25-28)
#    PI  a trade process: import price (L45-46), L52-54 replace it, L60-67 add; L84-90 replace L80-82
#    PC  flows tied to capacity (cal_caps.mod), not in RTP_VINTYR
#    and the commodities C1, C2 (commodity costs and taxes), BL (blending) and ACT (%PGPRIM%).
#    The values the tests expect are written as the GAMS expression, in its order.
#    A second state (`ev_filter_rows`) adds rows that only one condition of one statement keeps
#    out, or that only a plain `=` removes: each row turns a test red when that condition is
#    dropped or that `=` is read as `$=` (second reading, 31 Dec 2026). Four of its rows are
#    states GAMS cannot reach (said at each).
# 2. With ENV["TIMESJL_LAYER4_REFERENCE"] (reference run folders of TIMES_Demo demo12 or of a
#    crafted case, `;` between them), not in CI: REG_WOBJ of `final/`, item by item, once the
#    state of rpt_obj.rpt L11-127 (M1.6 change 6: MY_F, UNCD1, the items INVX and FIXX) is put in
#    place by the test. TIMES_Demo is CC BY 4.0 (redistribute = "public", reference/suite.toml,
#    reference/crafted.toml).

using Test, JSON
using TIMES: ReportState, postsolve_state, run_reports!, rpt_set, rpt_param, rpt_records, rpt_put!, GamsParam, GamsSet,
             rpt_spelling, eqobjvar_rpt!, eqobjvar_tpulse, rpt_obj_var!, rpt_timesed, rpt_stages, RPT_OBJ_VAR_STEP, RPT_STEPS,
             RPTLITE_STEP, RPTLITE_FLOWS_STEP
using TIMES.Reference: SV_EPS, read_symbol, load_dump

module EqObjVarHelpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow

"""
Write a dump folder: `syms` is a list of (name, :set, domain, members), (name, :parameter, domain,
records) with records a list of labels => value (`:eps` for EPS), (name, :variable, domain,
records) with records a list of labels => level (a positive variable), or (name, :alias, target).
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
            push!(cols, :level => Float64[num(r.second) for r in recs], :level__sv => Int8[sv(r.second) for r in recs],
                  :marginal => zeros(n), :marginal__sv => zeros(Int8, n),
                  :lower => zeros(n), :lower__sv => zeros(Int8, n), :upper => fill(Inf, n), :upper__sv => zeros(Int8, n),
                  :scale => ones(n), :scale__sv => zeros(Int8, n))
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => kind == :variable ? "positive" : "",
                            "dimension" => N, "domain" => domain, "description" => "", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=seen,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                            "symbols" => entries))
    end
    return dir
end
end # module EqObjVarHelpers

const EV_Y = ("REG1", "2010", "2010")      # region, vintage, period of most records

# The state before rpt_obj.rpt L128. `uncd1`: the members of UNCD1; `my_f`: the scalar MY_F;
# `extra`: more symbols; `add`: more records for the symbols below, by name.
function eqobjvar_dump(dir; uncd1=[("1",)], my_f=1.0, extra=[], add=Dict{String,Vector}())
    y = EV_Y
    more(s) = (s[2] != :alias && haskey(add, s[1])) ? (s[1], s[2], s[3], vcat(s[4], add[s[1]])) : s
    EqObjVarHelpers.write_dump(dir, vcat(map(more, Any[
        ("REG", :set, ["*"], [("REG1",), ("REG2",)]),
        ("R", :alias, "REG"),
        ("ALLYEAR", :set, ["*"], [("1990",), ("2000",), ("2009",), ("2010",), ("2011",), ("2012",), ("2020",)]),
        ("MODLYEAR", :set, ["ALLYEAR"], [("2000",), ("2010",), ("2020",)]),
        ("V", :alias, "MODLYEAR"),
        ("MILESTONYR", :set, ["ALLYEAR"], [("2010",), ("2020",)]),
        ("T", :alias, "MILESTONYR"),
        ("Y_EOH", :set, ["ALLYEAR"], [("2010",), ("2011",), ("2020",)]),
        ("PERIODYR", :set, ["ALLYEAR", "ALLYEAR"], [("2010", "2009"), ("2010", "2010"), ("2010", "2011"), ("2020", "2020")]),
        ("TPULSEYR", :set, ["T", "ALLYEAR"], [("2010", "2010"), ("2010", "2011"), ("2010", "2012"), ("2020", "2020")]),
        ("TPULSE", :parameter, ["ALLYEAR", "ALLYEAR"], [("2010", "2010") => 0.5, ("2010", "2011") => 0.25, ("2010", "2012") => 9.0]),
        ("OBJ_DISC", :parameter, ["R", "ALLYEAR", "CUR"],
         [("REG1", "2009", "CUR1") => 9.0, ("REG1", "2010", "CUR1") => 1.0, ("REG1", "2011", "CUR1") => 0.5,
          ("REG1", "2020", "CUR1") => 0.25, ("REG1", "2010", "CUR2") => 1.0]),
        ("OBJ_ALTV", :parameter, ["R", "T"], [("REG1", "2010") => 2.0]),
        ("OBJ_LINT", :parameter, ["R", "T", "ALLYEAR", "CUR"],
         [("REG1", "2010", "2010", "CUR1") => 3.0, ("REG1", "2010", "2011", "CUR1") => 1.0, ("REG1", "2010", "2012", "CUR1") => 9.0]),
        ("PRC", :set, ["*"], [("PA",), ("PB",), ("PS",), ("PU",), ("PI",), ("PC",)]),
        ("P", :alias, "PRC"),
        ("COM_GRP", :set, ["*"], [("ACT",), ("C1",), ("C2",), ("BL",), ("OP",), ("CGX",)]),
        ("COM", :set, ["COM_GRP"], [("ACT",), ("C1",), ("C2",), ("BL",), ("OP",)]),
        ("C", :alias, "COM"),
        ("ALL_TS", :set, ["*"], [("ANNUAL",), ("S1",), ("S2",)]),
        ("S", :alias, "ALL_TS"),
        ("TS", :alias, "ALL_TS"),
        ("ANNUAL", :set, ["ALL_TS"], [("ANNUAL",)]),
        ("TSLVL", :set, ["*"], [("ANNUAL",), ("SEASON",), ("DAYNITE",)]),
        ("TSL", :alias, "TSLVL"),
        ("CUR", :set, ["*"], [("CUR1",), ("CUR2",)]),
        ("J", :set, ["*"], [("1",), ("2",), ("3",)]),
        ("UNCD1", :set, ["*"], uncd1),
        ("IMPEXP", :set, ["*"], [("IMP",), ("EXP",)]),
        ("IE", :alias, "IMPEXP"),
        ("IN_OUT", :set, ["*"], [("IN",), ("OUT",)]),
        ("IO", :alias, "IN_OUT"),
        ("L", :set, ["*"], [("LO",), ("UP",), ("FX",), ("N",)]),
        ("BD", :set, ["L"], [("LO",), ("UP",), ("FX",)]),
        ("BDNEQ", :set, ["BD"], [("LO",), ("UP",)]),
        ("LNX", :set, ["L"], [("FX",), ("N",)]),
        ("UPT", :set, ["*"], [("HOT",), ("WARM",), ("COLD",)]),
        ("UC_COST", :set, ["*"], [("COST",), ("TAX",), ("SUB",)]),
        ("RDCUR", :set, ["REG", "CUR"], [("REG1", "CUR1"), ("REG2", "CUR1")]),
        ("RP", :set, ["R", "P"], [("REG1", "PA"), ("REG1", "PB"), ("REG1", "PU"), ("REG1", "PI"), ("REG1", "PC")]),   # not PS
        ("RC", :set, ["R", "C"], [("REG1", "C1"), ("REG1", "C2")]),                                                  # not BL
        ("RPC", :set, ["R", "P", "C"], [("REG1", "PI", "C1"), ("REG1", "PI", "C2"), ("REG1", "PA", "C1")]),
        ("RTP_VINTYR", :set, ["REG", "ALLYEAR", "ALLYEAR", "PRC"],
         vcat([(y..., p) for p in ("PA", "PB", "PS", "PU", "PI")],
              [("REG1", "2000", "2010", "PA"), ("REG1", "2020", "2020", "PA"), ("REG1", "2010", "2020", "PA"),
               ("REG1", "1990", "2010", "PA")])),                                  # 1990 is not in V
        ("PRC_TS", :set, ["ALL_REG", "PRC", "ALL_TS"],
         [("REG1", "PA", "S1"), ("REG1", "PA", "S2"), ("REG1", "PB", "S1"), ("REG1", "PS", "S1"), ("REG1", "PU", "S1")]),
        ("TS_ANN", :set, ["S", "S"], [("ANNUAL", "ANNUAL"), ("S1", "ANNUAL"), ("S1", "S1"), ("S2", "S2"), ("S2", "ANNUAL")]),
        ("TS_GROUP", :set, ["ALL_REG", "TSLVL", "TS"], [("REG1", "ANNUAL", "ANNUAL"), ("REG1", "DAYNITE", "S1"), ("REG1", "DAYNITE", "S2")]),
        ("RS_STGAV", :parameter, ["R", "ALL_TS"], [("REG1", "S1") => 3.0, ("REG1", "S2") => 7.0]),
        ("RS_STGPRD", :parameter, ["R", "ALL_TS"], [("REG1", "ANNUAL") => 1.0, ("REG1", "S1") => 2.0, ("REG1", "S2") => 3.0]),
        ("RP_STG", :set, ["R", "P"], [("REG1", "PS")]),
        ("RP_IRE", :set, ["ALL_REG", "P"], [("REG1", "PI")]),
        # --- L22-24
        ("OB_ACT", :parameter, ["R", "P", "CUR", "ALLYEAR"],
         [("REG1", "PA", "CUR1", "2010") => 2.0, ("REG1", "PA", "CUR1", "2011") => 4.0, ("REG1", "PA", "CUR1", "2020") => 8.0,
          ("REG1", "PA", "CUR1", "2009") => 99.0, ("REG1", "PA", "CUR2", "2010") => 100.0,
          ("REG1", "PB", "CUR1", "2011") => 5.0, ("REG1", "PS", "CUR1", "2010") => 1.0]),
        ("VAR_ACT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S"],
         [(y..., "PA", "S1") => 10.0, (y..., "PA", "S2") => 5.0, (y..., "PA", "ANNUAL") => 1000.0,   # ANNUAL is not in PRC_TS of PA
          ("REG1", "2000", "2010", "PA", "S1") => 1.0, ("REG1", "2020", "2020", "PA", "S1") => 3.0,
          ("REG1", "1990", "2010", "PA", "S1") => 50.0,
          (y..., "PB", "S1") => 6.0, (y..., "PS", "S1") => 2.0]),
        # --- L25-28
        ("RPC_CUR", :set, ["REG", "PRC", "COM", "CUR"], [("REG1", "PU", "ACT", "CUR1"), ("REG1", "PU", "C1", "CUR1")]),
        ("RP_UPS", :set, ["R", "P", "TSLVL", "L"], [("REG1", "PU", "DAYNITE", "UP"), ("REG1", "PU", "ANNUAL", "FX")]),
        ("RP_UPT", :set, ["R", "P", "UPT", "BD"], [("REG1", "PU", "HOT", "UP"), ("REG1", "PU", "COLD", "LO")]),
        ("RP_UPR", :set, ["R", "P", "L"], [("REG1", "PU", "LO"), ("REG1", "PU", "N")]),
        ("RP_DPL", :set, ["R", "P", "TSLVL"], [("REG1", "PU", "DAYNITE")]),
        ("ACT_CSTUP", :parameter, ["R", "ALLYEAR", "P", "TSLVL", "CUR"],
         [("REG1", "2010", "PU", "DAYNITE", "CUR1") => 10.0, ("REG1", "2010", "PU", "ANNUAL", "CUR1") => 1000.0]),
        ("ACT_CSTSD", :parameter, ["R", "ALLYEAR", "P", "UPT", "BD", "CUR"],
         [("REG1", "2010", "PU", "HOT", "FX", "CUR1") => 4.0, ("REG1", "2010", "PU", "COLD", "FX", "CUR1") => 1000.0]),
        ("ACT_CSTRMP", :parameter, ["R", "ALLYEAR", "P", "L", "CUR"],
         [("REG1", "2010", "PU", "LO", "CUR1") => 2.0, ("REG1", "2010", "PU", "N", "CUR1") => 1000.0]),
        ("VAR_UPS", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S", "L"],
         [(y..., "PU", "S1", "UP") => 1.0, (y..., "PU", "S2", "UP") => 2.0, (y..., "PU", "ANNUAL", "FX") => 1.0]),
        ("VAR_UPT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S", "UPT"],
         [(y..., "PU", "S1", "HOT") => 0.5, (y..., "PU", "ANNUAL", "HOT") => 100.0, (y..., "PU", "S1", "COLD") => 1.0]),
        ("VAR_UDP", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "S", "L"],
         [(y..., "PU", "S1", "LO") => 5.0, (y..., "PU", "S1", "N") => 1.0]),
        # --- L33-38, L103-104
        ("RHS_COMBAL", :set, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C2", "S1"), ("REG1", "2010", "C1", "S1"), ("REG1", "2010", "BL", "S1")]),
        ("RHS_COMPRD", :set, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C2", "S1")]),
        ("VAR_COMNET", :variable, ["R", "ALLYEAR", "C", "S"],
         [("REG1", "2010", "C2", "S1") => 10.0, ("REG1", "2010", "C1", "S1") => 3.0, ("REG1", "2010", "BL", "S1") => 1.0,
          ("REG1", "2010", "C2", "S2") => 500.0]),                                 # S2 is not in RHS_COMBAL
        ("VAR_COMPRD", :variable, ["R", "ALLYEAR", "C", "S"], [("REG1", "2010", "C2", "S1") => 4.0]),
        ("OBJ_COMNT", :parameter, ["R", "ALLYEAR", "C", "S", "COSTYPE", "CUR"],
         [("REG1", "2010", "C2", "S1", "COST", "CUR1") => 1.0, ("REG1", "2011", "C2", "S1", "COST", "CUR1") => 2.0,
          ("REG1", "2010", "C2", "S1", "TAX", "CUR1") => 0.5, ("REG1", "2010", "C2", "S1", "SUB", "CUR1") => -0.25,
          ("REG1", "2010", "C2", "S1", "COST", "CUR2") => 100.0, ("REG1", "2010", "C2", "S2", "COST", "CUR1") => 100.0,
          ("REG1", "2010", "BL", "S1", "COST", "CUR1") => 1.0]),
        ("OBJ_COMPD", :parameter, ["R", "ALLYEAR", "C", "S", "COSTYPE", "CUR"], [("REG1", "2010", "C2", "S1", "COST", "CUR1") => 3.0]),
        ("BLE", :set, ["COM"], [("BL",)]),
        ("OPR", :set, ["COM"], [("OP",)]),
        ("BLE_OPR", :set, ["R", "COM", "COM"], [("REG1", "BL", "OP")]),
        ("OBJ_BLNDV", :parameter, ["R", "YEAR", "C", "C", "CUR"], [("REG1", "2010", "BL", "OP", "CUR1") => 2.0]),
        ("VAR_BLND", :variable, ["R", "ALLYEAR", "COM", "COM"], [("REG1", "2010", "BL", "OP") => 3.0]),
        # --- L45-46 and the flows
        ("RPC_IREIO", :set, ["R", "P", "C", "IE", "IO"],
         [("REG1", "PI", "C1", "IMP", "OUT"), ("REG1", "PI", "C1", "EXP", "IN"), ("REG1", "PI", "C2", "IMP", "OUT")]),
        ("RPC_IRE", :set, ["ALL_REG", "P", "C", "IE"], [("REG1", "PI", "C1", "IMP"), ("REG1", "PI", "C1", "EXP"), ("REG1", "PI", "C2", "IMP")]),
        ("RTPCS_VARF", :set, ["R", "ALLYEAR", "P", "C", "ALL_TS"],
         [("REG1", "2010", "PI", "C1", "S1"), ("REG1", "2010", "PI", "C2", "S1"), ("REG1", "2010", "PA", "C1", "S1"),
          ("REG1", "2010", "PA", "C1", "S2"), ("REG1", "2010", "PS", "C1", "S1")]),
        ("RPCS_VAR", :set, ["R", "P", "C", "ALL_TS"], [("REG1", "PS", "C1", "S1"), ("REG1", "PC", "C1", "ANNUAL")]),
        ("OBJ_IPRIC", :parameter, ["R", "ALLYEAR", "P", "C", "S", "IE", "CUR"],
         [("REG1", "2010", "PI", "C1", "S1", "IMP", "CUR1") => 3.0, ("REG1", "2011", "PI", "C1", "S1", "IMP", "CUR1") => 1.0,
          ("REG1", "2010", "PI", "C1", "S1", "EXP", "CUR1") => 50.0, ("REG1", "2010", "PI", "C2", "S1", "IMP", "CUR1") => 2.0]),
        ("PAR_IRE", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S", "IE"],
         [(y..., "PI", "C1", "S1", "IMP") => 4.0, (y..., "PI", "C1", "S1", "EXP") => 6.0, (y..., "PI", "C2", "S1", "IMP") => 5.0]),
        ("F_INOUTS", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S", "IO"], [(y..., "PI", "C1", "S1", "IN") => 2.0]),
        ("PAR_FLO", :parameter, ["R", "ALLYEAR", "T", "P", "C", "S"],
         [(y..., "PA", "C1", "S1") => 10.0, (y..., "PA", "C1", "S2") => 20.0, (y..., "PA", "C1", "ANNUAL") => 1000.0,   # ANNUAL is not in RTPCS_VARF
          (y..., "PI", "C1", "S1") => 100.0, (y..., "PS", "C1", "S1") => 50.0]),
        ("OBJ_VFLO", :set, ["R", "P", "C", "CUR", "UC_COST"],
         [("REG1", "PA", "C1", "CUR1", "COST"), ("REG1", "PA", "C1", "CUR1", "TAX"), ("REG1", "PA", "C2", "CUR1", "TAX"),
          ("REG1", "PI", "C1", "CUR1", "COST"), ("REG1", "PI", "C1", "CUR1", "TAX"), ("REG1", "PS", "C1", "CUR1", "COST"),
          ("REG1", "PC", "C1", "CUR1", "COST"), ("REG1", "PC", "C1", "CUR1", "TAX")]),
        ("OB_FCOS", :parameter, ["R", "P", "C", "S", "CUR", "ALLYEAR"],
         [("REG1", "PA", "C1", "S1", "CUR1", "2010") => 1.0, ("REG1", "PA", "C1", "S1", "CUR1", "2011") => 2.0,
          ("REG1", "PI", "C1", "ANNUAL", "CUR1", "2010") => 1.0, ("REG1", "PS", "C1", "S1", "CUR1", "2010") => 1.0,
          ("REG1", "PC", "C1", "ANNUAL", "CUR1", "2010") => 2.0]),
        ("OB_FDEL", :parameter, ["R", "P", "C", "S", "CUR", "ALLYEAR"],
         [("REG1", "PA", "C1", "ANNUAL", "CUR1", "2010") => 0.5, ("REG1", "PI", "C1", "S1", "CUR1", "2010") => 0.5,
          ("REG1", "PS", "C1", "S1", "CUR1", "2010") => 2.0]),
        ("OB_FTAX", :parameter, ["R", "P", "C", "S", "CUR", "ALLYEAR"],
         [("REG1", "PA", "C1", "S1", "CUR1", "2010") => 0.125, ("REG1", "PA", "C2", "S1", "CUR1", "2010") => 100.0,
          ("REG1", "PI", "C1", "ANNUAL", "CUR1", "2010") => 0.25, ("REG1", "PC", "C1", "ANNUAL", "CUR1", "2010") => 1.0]),
        ("RPC_STG", :set, ["R", "P", "C"], [("REG1", "PS", "C1")]),
        ("VAR_SIN", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], [(y..., "PS", "C1", "S1") => 4.0]),
        ("VAR_SOUT", :variable, ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S"], [(y..., "PS", "C1", "S1") => 3.0]),
        ("STG_EFF", :parameter, ["REG", "ALLYEAR", "PRC"], [("REG1", "2010", "PS") => 0.5]),
        # --- cal_caps.mod
        ("VNT", :set, ["ALLYEAR", "ALLYEAR"], [("2010", "2010"), ("2010", "2020"), ("2000", "2010"), ("2020", "2020")]),
        ("RPC_CAPFLO", :set, ["R", "ALLYEAR", "P", "C"], [("REG1", "2010", "PC", "C1")]),
        ("COEF_ICOM", :parameter, ["R", "ALLYEAR", "T", "PRC", "C"], [(y..., "PC", "C1") => 0.5]),
        ("COEF_OCOM", :parameter, ["R", "ALLYEAR", "T", "PRC", "C"], Pair[]),
        ("COEF_CPT", :parameter, ["R", "ALLYEAR", "T", "PRC"], [(y..., "PC") => 1.0]),
        ("COEF_CIO", :parameter, ["R", "ALLYEAR", "T", "P", "C", "IO"], [(y..., "PC", "C1", "OUT") => 0.5]),
        ("NCAP_COM", :parameter, ["REG", "ALLYEAR", "PRC", "COM", "IO"], [("REG1", "2010", "PC", "C1", "OUT") => 0.25]),
        ("NCAP_PASTI", :parameter, ["REG", "ALLYEAR", "PRC"], Pair[]),
        ("G_YRFR", :parameter, ["ALL_REG", "TS"], [("REG1", "ANNUAL") => 1.0, ("REG1", "S1") => 0.5, ("REG1", "S2") => 0.5]),
        ("RS_FR", :parameter, ["R", "S", "S"], [("REG1", "ANNUAL", "ANNUAL") => 1.0]),
        ("RTP_CPTYR", :set, ["R", "ALLYEAR", "ALLYEAR", "P"], [(y..., "PC")]),
        ("VNTRT", :set, ["YEAR", "YEAR"], [("2010", "2010")]),
        ("PRC_RCAP", :set, ["REG", "PRC"], [("REG1", "PC")]),
        ("VAR_NCAP", :variable, ["R", "ALLYEAR", "P"], [("REG1", "2010", "PC") => 3.0]),
        ("VAR_SCAP", :variable, ["R", "ALLYEAR", "LL", "P"], [(y..., "PC") => 1.0]),
        # --- what the statements write
        ("TRACKPC", :set, ["R", "P", "C"], [("REG1", "PA", "C2")]),
        ("PAR_ACTC", :parameter, ["J", "R", "LL", "T", "P", "C", "CUR"], [("3", y..., "PA", "C1", "CUR1") => 1.0]),   # L17 clears
        ("PAR_FLOC", :parameter, ["J", "R", "LL", "T", "P", "C", "CUR"], [("3", y..., "PA", "C1", "CUR1") => 1.0]),
        ("PAR_COMC", :parameter, ["J", "R", "T", "C", "CUR"], [("3", "REG1", "2010", "C1", "CUR1") => 1.0]),
        ("PAR_RPMX", :parameter, ["R", "P", "J", "LL", "T", "C", "CUR"], Pair[]),
        ("PAR_RCMX", :parameter, ["R", "C", "J", "T", "CUR"], Pair[]),
        # --- rpt_obj.rpt L129-147
        ("MY_F", :parameter, String[], my_f == 0 ? Pair[] : [() => my_f]),
        ("SYSUC", :set, ["*"], [("INV",), ("VARX",), ("INVX",), ("FIXX",), ("FIX",), ("VAR",), ("ELS",), ("FLO",), ("COM",)]),
        ("CST_PVP", :parameter, ["SYSUC", "R", "P"], [("INV", "REG1", "PA") => 9.0, ("FLO", "REG1", "PB") => 8.0]),
        ("CST_PVC", :parameter, ["SYSUC", "R", "C"], Pair[]),
        ("REG_WOBJ", :parameter, ["REG", "ITEM", "CUR"],
         Pair[("REG1", "INVX", "CUR1") => 5.0, ("REG1", "FIXX", "CUR1") => 2.0, ("REG1", "VARX", "CUR2") => 77.0, ("REG1", "DAM", "CUR1") => 1.0]),
        ("OBV", :set, ["*"], [("OBJINV",), ("OBJFIX",), ("OBJVAR",), ("OBJSAL",)]),
        ("SUM_OBJ", :parameter, ["ITEM", "ITEM"],
         [("OBJINV", "OBJINV") => 1.0, ("OBJFIX", "OBJFIX") => 1.0, ("OBJVAR", "OBJVAR") => 1.0, ("OBJSAL", "OBJSAL") => -1.0]),
        ("VAR_OBJ", :variable, ["R", "OBV", "CUR"],
         [("REG1", "OBJINV", "CUR1") => 100.0, ("REG1", "OBJSAL", "CUR1") => 10.0, ("REG1", "OBJFIX", "CUR1") => 50.0,
          ("REG1", "OBJVAR", "CUR1") => 30.0]),
        ("VAR_OBJELS", :variable, ["R", "BD", "CUR"], [("REG1", "LO", "CUR1") => 7.0, ("REG1", "UP", "CUR1") => 2.0, ("REG1", "FX", "CUR1") => 1.0]),
        ("BDSIG", :parameter, ["LIM"], [("LO",) => 1.0, ("UP",) => -1.0]),
    ]), extra))
    return dir
end

# Rows for the conditions and the plain `=` of single statements (the file header). The processes:
#    PJ  trade: L45-46 give C1 an entry; L52-54 sum to an exact zero (a flow, no cost) and remove
#        it; L60-67 add nothing. L80-82 give the '2' entry; L84-90 sum to zero and remove it
#    PK  trade, no PAR_FLO record (not in TRACKPC): L52-54 leave the entry of L45-46, L60-67 add
#        the IMP flow only (its EXP flow is not in RPC_IRE); C2 has a price but is not in RPC
#    PN  not a trade process, with the records of one: no entry at L45-46
#    PT  storage: L52-54 give the flow an entry, L56-58 sum to zero (no VAR_SIN, VAR_SOUT) and remove it
#    PV  storage with no PAR_FLO record (not in TRACKPC) and a tax; PS gets a tax with no rate.
#        Seen only in the state with '2' in UNCD1 (below): L80-82 leave PV's entry and remove PS's
#    PL  a flow cost and tax (L52-54, L80-82) and the same flow tied to capacity: L70-74 and L93-97 add
#    PD  vintage 2020 with a COEF_ICOM in 2010: (2020,2010) is not in VNT
#    PE  vintage 2000, a model year that is not a milestone year: VAR_NCAP.L is left out twice
#        (`$MILESTONYR(V)`, `$T(V)`); retirement only for PRC_RCAP
#    PF  NCAP_COM without RTP_CPTYR: nothing
#    PG  period 2020 of vintage 2010: (2010,2020) is not in VNTRT, no retirement
#    PH  period 2012, a milestone year put outside MODLYEAR: `VNTRT(V,MODLYEAR(T))` leaves out the
#        retirement. GAMS cannot reach this state (every milestone year is a model year).
#    PA  gets an auxiliary flow (F_INOUTS): L60-67 and L84-90 are for trade processes only. GAMS
#        cannot reach this state either (sol_ire.rpt L19-20 write F_INOUTS for trade processes).
#    PU  a start-up at ANNUAL (not a timeslice of DAYNITE in TS_GROUP, L26) and a ramp at S2
#        (not in PRC_TS, L28)
#    and RDCUR members outside REG and CUR (the loop of rpt_obj.rpt L140): not reachable in GAMS
#    (RDCUR's domain is checked).
function ev_filter_rows()
    y = EV_Y
    cap = ("PD", "PE", "PF", "PG", "PH", "PL")
    return Dict{String,Vector}(
        "PRC" => [(p,) for p in ("PJ", "PK", "PN", "PT", "PV", cap...)],
        "MILESTONYR" => [("2012",)], "Y_EOH" => [("2012",)], "PERIODYR" => [("2012", "2012")],
        "OBJ_DISC" => [("REG1", "2012", "CUR1") => 1.0],
        "RDCUR" => [("REGX", "CUR1"), ("REG1", "CURX")],
        "RP_IRE" => [("REG1", "PJ"), ("REG1", "PK")],
        "RTP_VINTYR" => [(y..., p) for p in ("PJ", "PK", "PN", "PT", "PV", "PL")],
        "RPC" => [("REG1", "PJ", "C1"), ("REG1", "PK", "C1"), ("REG1", "PN", "C2")],
        "RPC_IREIO" => [("REG1", "PJ", "C1", "IMP", "OUT"), ("REG1", "PK", "C1", "IMP", "OUT"), ("REG1", "PK", "C2", "IMP", "OUT"),
                        ("REG1", "PN", "C2", "IMP", "OUT")],
        "RPC_IRE" => [("REG1", "PK", "C1", "IMP")],
        "RTPCS_VARF" => [("REG1", "2010", "PJ", "C1", "S1"), ("REG1", "2010", "PK", "C1", "S1"), ("REG1", "2010", "PK", "C2", "S1"),
                         ("REG1", "2010", "PN", "C2", "S1"), ("REG1", "2010", "PT", "C1", "S1"), ("REG1", "2010", "PL", "C1", "S1")],
        "OBJ_IPRIC" => [("REG1", "2010", "PJ", "C1", "S1", "IMP", "CUR1") => 3.0, ("REG1", "2010", "PK", "C1", "S1", "IMP", "CUR1") => 3.0,
                        ("REG1", "2010", "PK", "C2", "S1", "IMP", "CUR1") => 3.0, ("REG1", "2010", "PN", "C2", "S1", "IMP", "CUR1") => 3.0],
        "PAR_IRE" => [(y..., "PJ", "C1", "S1", "IMP") => 4.0, (y..., "PK", "C1", "S1", "IMP") => 4.0, (y..., "PK", "C1", "S1", "EXP") => 6.0,
                      (y..., "PK", "C2", "S1", "IMP") => 4.0, (y..., "PN", "C2", "S1", "IMP") => 4.0],
        "F_INOUTS" => [(y..., "PA", "C1", "S1", "IN") => 2.0],
        "PAR_FLO" => [(y..., "PJ", "C1", "S1") => 7.0, (y..., "PT", "C1", "S1") => 5.0, (y..., "PL", "C1", "S1") => 10.0],
        "OBJ_VFLO" => vcat([("REG1", p, "C1", "CUR1", "COST") for p in ("PJ", "PK", "PT", "PV", cap...)],
                           [("REG1", p, "C1", "CUR1", "TAX") for p in ("PJ", "PD", "PL", "PV", "PS")]),
        "VAR_SIN" => [(y..., "PV", "C1", "S1") => 4.0],
        "OB_FCOS" => [("REG1", "PV", "C1", "S1", "CUR1", "2010") => 1.0, ("REG1", "PK", "C1", "S1", "CUR1", "2010") => 1.0, ("REG1", "PT", "C1", "S1", "CUR1", "2010") => 1.0,
                      ("REG1", "PD", "C1", "ANNUAL", "CUR1", "2010") => 2.0, ("REG1", "PE", "C1", "ANNUAL", "CUR1", "2010") => 2.0,
                      ("REG1", "PF", "C1", "ANNUAL", "CUR1", "2010") => 2.0, ("REG1", "PG", "C1", "ANNUAL", "CUR1", "2020") => 2.0,
                      ("REG1", "PH", "C1", "ANNUAL", "CUR1", "2012") => 2.0, ("REG1", "PL", "C1", "S1", "CUR1", "2010") => 1.0,
                      ("REG1", "PL", "C1", "ANNUAL", "CUR1", "2010") => 2.0],
        "OB_FTAX" => [("REG1", "PJ", "C1", "S1", "CUR1", "2010") => 2.0, ("REG1", "PD", "C1", "ANNUAL", "CUR1", "2010") => 1.0,
                      ("REG1", "PL", "C1", "S1", "CUR1", "2010") => 0.5, ("REG1", "PL", "C1", "ANNUAL", "CUR1", "2010") => 1.0],
        "RPC_STG" => [("REG1", "PT", "C1"), ("REG1", "PV", "C1")],
        "RPCS_VAR" => vcat([("REG1", "PT", "C1", "S1"), ("REG1", "PV", "C1", "S1")], [("REG1", p, "C1", "ANNUAL") for p in cap]),
        "VNT" => [("2010", "2012")],
        "RPC_CAPFLO" => [("REG1", "2020", "PD", "C1"), ("REG1", "2000", "PE", "C1"), ("REG1", "2010", "PF", "C1"), ("REG1", "2010", "PG", "C1"),
                         ("REG1", "2010", "PH", "C1"), ("REG1", "2010", "PL", "C1")],
        "COEF_ICOM" => [("REG1", "2020", "2010", "PD", "C1") => 0.5, ("REG1", "2000", "2010", "PE", "C1") => 0.5, (y..., "PL", "C1") => 0.5],
        "COEF_CPT" => [("REG1", "2000", "2010", "PE") => 1.0, (y..., "PF") => 1.0, ("REG1", "2010", "2020", "PG") => 1.0,
                       ("REG1", "2010", "2012", "PH") => 1.0],
        "NCAP_COM" => [("REG1", "2000", "PE", "C1", "OUT") => 0.25, ("REG1", "2010", "PF", "C1", "OUT") => 0.25,
                       ("REG1", "2010", "PG", "C1", "OUT") => 0.25, ("REG1", "2010", "PH", "C1", "OUT") => 0.25],
        "NCAP_PASTI" => [("REG1", "2000", "PE") => 4.0],
        "RTP_CPTYR" => [("REG1", "2000", "2010", "PE"), ("REG1", "2010", "2020", "PG"), ("REG1", "2010", "2012", "PH")],
        "VNTRT" => [("2000", "2010"), ("2010", "2012")],
        "PRC_RCAP" => [("REG1", "PG"), ("REG1", "PH")],
        "VAR_NCAP" => [("REG1", "2020", "PD") => 3.0, ("REG1", "2000", "PE") => 3.0, ("REG1", "2010", "PF") => 3.0, ("REG1", "2010", "PG") => 3.0,
                       ("REG1", "2010", "PH") => 3.0, ("REG1", "2010", "PL") => 3.0],
        "VAR_SCAP" => [("REG1", "2000", "2010", "PE") => 1.0, ("REG1", "2010", "2020", "PG") => 1.0, ("REG1", "2010", "2012", "PH") => 1.0],
        "VAR_UPS" => [(y..., "PU", "ANNUAL", "UP") => 4.0],
        "VAR_UDP" => [(y..., "PU", "S2", "LO") => 3.0])
end

ev_state(dir; kw...) = ReportState(dir; labels=String[], kw...)

@testset "the control variables from the run file's switches" begin
    mktempdir() do tmp
        dir = eqobjvar_dump(joinpath(tmp, "d"))
        tp(sw) = eqobjvar_tpulse(ev_state(dir; switches=sw))
        @test tp(Dict("OBJ" => "MOD")) == :periodyr                              # rpt_obj.rpt L121
        @test tp(Dict{String,String}()) == :periodyr
        @test tp(Dict("OBJ" => "AUTO")) == :periodyr
        @test tp(Dict("OBJ" => "alt")) == :alt                                   # L123, $IFI
        @test tp(Dict("OBJ" => "LIN")) == :lin                                   # L124
        @test tp(Dict("OBJ" => "ALT", "OBLONG" => "YES")) == :varcost_lin        # initmty.mod L431, then L125
        @test tp(Dict("OBJ" => "MOD", "OBLONG" => "YES")) == :periodyr           # YESMOD is not YESALT
        @test tp(Dict("OBJ" => "LIN", "VARCOST" => "lin")) == :varcost_lin       # L125 after L124
        @test tp(Dict("OBJ" => "ALT", "OBLONG" => "YES", "VARCOST" => "NO")) == :alt   # the run file's own VARCOST is read first
        ed(sw) = rpt_timesed(ev_state(dir; switches=sw))
        @test ed(Dict("TIMESED" => "YES"))
        @test !ed(Dict("TIMESED" => "yes"))                                      # rpt_obj.rpt L146 is a $IF: as written; no SOL_BPRICE here
        @test !ed(Dict("TIMESED" => "NO"))
        @test !ed(Dict{String,String}())                                         # setglobs.gms L339: 0
        @test ed(Dict("MICRO" => "yes"))                                         # maindrv.mod L25
        @test !ed(Dict("MICRO" => "YES", "TIMESED" => "NO"))
        @test !ed(Dict("TIMESED" => "YES", "MACRO" => "Yes"))                    # L26
        @test !ed(Dict("TIMESED" => "base"))                                     # a name, no prices loaded
        loaded = eqobjvar_dump(joinpath(tmp, "l"); extra=[("SOL_BPRICE", :parameter, ["R", "YEAR", "C", "TS", "CUR"],
                                                           [("REG1", "2010", "C1", "S1", "CUR1") => 1.0])])
        @test rpt_timesed(ev_state(loaded; switches=Dict("TIMESED" => "base")))  # readbprice.mod L23, maindrv.mod L30
        @test !rpt_timesed(ev_state(loaded; switches=Dict("TIMESED" => "no")))
        @test !rpt_stages(ev_state(dir))
        @test all(k -> rpt_stages(ev_state(dir; switches=Dict(k => "Yes"))), ("STAGES", "SENSIS", "SPINES"))
        @test !rpt_stages(ev_state(dir; switches=Dict("STAGES" => "NO")))
        @test rpt_stages(ev_state(dir; switches=Dict("STAGES" => "YES ")))       # `$IFI` drops the blank (G119)
    end
end

@testset "eqobjvar.rpt L13-107 as rpt_obj.rpt L128 includes it (hand-made dump)" begin
    mktempdir() do tmp
        y = EV_Y
        st = ev_state(eqobjvar_dump(joinpath(tmp, "d")))
        @test eqobjvar_rpt!(st, :uncd1, :periodyr) === st
        actc, comc, floc = rpt_param(st, "PAR_ACTC").values, rpt_param(st, "PAR_COMC").values, rpt_param(st, "PAR_FLOC").values
        A(j, v, t, p) = get(actc, (j, "REG1", v, t, p, "ACT", "CUR1"), nothing)
        F(j, p, c) = get(floc, (j, y..., p, c, "CUR1"), nothing)
        K(j, c) = get(comc, (j, "REG1", "2010", c, "CUR1"), nothing)

        # L17: what the parameters held is gone
        @test !any(k -> k[1] == "3", keys(actc)) && !any(k -> k[1] == "3", keys(floc)) && !any(k -> k[1] == "3", keys(comc))
        # L98: TRACKPC is empty
        @test isempty(rpt_set(st, "TRACKPC").keys)

        # L22-24. Σy over 2010 and 2011 (2009 is not in Y_EOH); PRC_TS gives S1 and S2
        @test A("1", "2010", "2010", "PA") == (1.0 * 2.0 + 0.5 * 4.0) * (10.0 + 5.0)
        @test A("1", "2000", "2010", "PA") == (1.0 * 2.0 + 0.5 * 4.0) * 1.0
        @test A("1", "2020", "2020", "PA") == (0.25 * 8.0) * 3.0
        @test A("1", "2010", "2020", "PA") === nothing                 # no activity: an exact zero, no record
        @test A("1", "1990", "2010", "PA") === nothing                 # the vintage is not in V
        @test A("1", "2010", "2010", "PB") === nothing                 # no cost in the milestone year (the `$` of L22)
        @test A("1", "2010", "2010", "PS") == (1.0 * 1.0) * (2.0 * 3.0)   # POWER(RS_STGAV,1) for a storage process
        @test !any(k -> k[7] == "CUR2", keys(actc))                    # RDCUR
        # L25-28: start-ups (S1, S2 of DAYNITE), shut-downs (RP_DPL keeps DAYNITE), ramping (BDNEQ keeps LO)
        ups = (1.0 * 10.0 + 0.5 * 10.0) * (2.0 * 1.0 + 3.0 * 2.0)
        sd = 1.0 * (4.0 * (2.0 * 0.5)) + 0.5 * (4.0 * (2.0 * 0.5))
        rmp = (1.0 * 2.0 + 0.5 * 2.0) * (2.0 * 5.0)
        @test A("2", "2010", "2010", "PU") == ups + sd + rmp
        @test !haskey(actc, ("2", y..., "PU", "C1", "CUR1"))           # C('ACT') only
        @test count(k -> k[1] == "2", keys(actc)) == 1
        @test length(actc) == 5

        # L33-35 and L103-104 ('1'), L36-38 ('2')
        @test K("1", "C2") == 10.0 * (1.0 * 1.0 + 0.5 * 2.0) + 4.0 * (1.0 * 3.0)
        @test K("2", "C2") == 10.0 * (1.0 * (0.5 + -0.25))
        @test K("1", "C1") === nothing && K("2", "C1") === nothing     # `$=`: no cost, no record
        @test K("1", "BL") == 1.0 * (1.0 * 1.0) + (1.0 * 2.0) * 3.0    # L103-104 add the blending cost to L33's entry
        @test length(comc) == 3

        # L45-46, replaced by L52-54 where PAR_FLO has the flow, then L60-67 add
        ann_pi = 1.0 * (1.0 + 0.0) + 1.0 * (0.0 + 0.5)                 # TS_ANN(S1,·): ANNUAL, then S1
        trade = (4.0 + 6.0) + 2.0                                      # PAR_IRE of IMP and EXP, F_INOUTS of IN
        @test F("1", "PI", "C1") == ann_pi * 100.0 + ann_pi * trade    # not (1.0*3.0+0.5*1.0)*4.0 + ...: L52 is a plain `=`
        @test F("1", "PI", "C2") == (1.0 * 2.0) * 5.0                  # L45-46 alone
        # L52-54
        @test F("1", "PA", "C1") == (1.0 * (0.0 + 0.5) + (1.0 * (1.0 + 0.0) + 0.5 * (2.0 + 0.0))) * 10.0 + (0.0 + 1.0 * (0.0 + 0.5)) * 20.0
        @test !haskey(floc, ("1", "REG1", "2000", "2010", "PA", "C1", "CUR1"))   # an exact zero removes
        # L56-58 replace L52-54 for the storage flow
        @test F("1", "PS", "C1") == 1.0 * (4.0 * 1.0 + 3.0 * 0.5 * 2.0)
        # L70-74, cal_caps.mod: PC is not in RTP_VINTYR
        w = 1.0 * (1.0 * (2.0 + 0.0))
        @test F("1", "PC", "C1") == 0.5 * 1.0 * (3.0 + 0.0) * w + 1.0 * 0.25 * 1.0 * (3.0 + 0.0 - 1.0) * w * (1.0 + 0.5)
        @test !haskey(floc, ("1", "REG1", "2010", "2020", "PC", "C1", "CUR1"))
        # L80-82; L84-90 replace them for a trade process; L93-97
        @test F("2", "PA", "C1") == (0.0 + 1.0 * 0.125) * 10.0
        @test F("2", "PA", "C2") === nothing                           # not in TRACKPC
        @test F("2", "PI", "C1") == (1.0 * 0.25) * trade               # not 0.25*100: L84 is a plain `=`
        @test F("2", "PC", "C1") == 0.5 * 1.0 * (3.0 + 0.0) * 1.0 + 1.0 * 0.25 * 1.0 * (3.0 + 0.0 - 1.0) * 1.0 * (1.0 + 0.5)
        @test length(floc) == 8
    end
end

@testset "one row per condition, and the plain `=` that removes (hand-made dump)" begin
    mktempdir() do tmp
        y = EV_Y
        st = ev_state(eqobjvar_dump(joinpath(tmp, "f"); add=ev_filter_rows()))
        eqobjvar_rpt!(st, :uncd1, :periodyr)
        actc, floc = rpt_param(st, "PAR_ACTC").values, rpt_param(st, "PAR_FLOC").values
        F(j, p, c) = get(floc, (j, y..., p, c, "CUR1"), nothing)
        G(j, v, t, p) = get(floc, (j, "REG1", v, t, p, "C1", "CUR1"), nothing)
        # L52-54 is a plain `=`: the exact zero removes the 12 of L45-46 (TRACKPC has PJ.C1), and L60-67 add nothing
        @test F("1", "PJ", "C1") === nothing
        # L84-90 is a plain `=`: the exact zero removes the (0.0 + 1.0 * 2.0) * 7.0 of L80-82
        @test F("2", "PJ", "C1") === nothing
        # L52: `$TRACKPC(R,P,C)` keeps PK.C1 out, so the entry of L45-46 stays; L65: `RPC_IRE(R,P,C,IE)` leaves out the EXP flow
        @test F("1", "PK", "C1") == (1.0 * 3.0) * 4.0 + (0.0 + 1.0 * (1.0 + 0.0)) * 4.0
        # L45: `$RPC(R,P,C)` (PK.C2 is not in RPC) and `$RP_IRE(R,P)` (PN is not a trade process)
        @test F("1", "PK", "C2") === nothing
        @test F("1", "PN", "C2") === nothing
        # L56-58 is a plain `=`: the exact zero removes the (0.0 + 1.0 * (1.0 + 0.0)) * 5.0 of L52-54
        @test F("1", "PT", "C1") === nothing
        # L60 and L84: `$RP_IRE(R,P)`: the auxiliary flow of PA is not added, and its tax entry is not replaced
        @test F("1", "PA", "C1") == (1.0 * (0.0 + 0.5) + (1.0 * (1.0 + 0.0) + 0.5 * (2.0 + 0.0))) * 10.0 + (0.0 + 1.0 * (0.0 + 0.5)) * 20.0
        @test F("2", "PA", "C1") == (0.0 + 1.0 * 0.125) * 10.0
        # L70-74 and L93-97 add to the entry of L52-54 and of L80-82
        @test F("1", "PL", "C1") == (1.0 * (2.0 + 0.0) + 1.0 * (1.0 + 0.0)) * 10.0 + 0.5 * 1.0 * (3.0 + 0.0) * (1.0 * (1.0 * (2.0 + 0.0)))
        @test F("2", "PL", "C1") == (1.0 * 1.0 + 1.0 * 0.5) * 10.0 + 0.5 * 1.0 * (3.0 + 0.0) * (1.0 * (1.0 * 1.0))
        # L70 and L93: `$VNT(V,T)`
        @test G("1", "2020", "2010", "PD") === nothing && G("2", "2020", "2010", "PD") === nothing
        @test !any(k -> k[5] == "PD", keys(floc))
        # cal_caps.mod L21 `$MILESTONYR(V)` and L26 `$T(V)`: 4.0 is NCAP_PASTI, VAR_NCAP.L (3.0) is left out;
        # L26 `$PRC_RCAP(R,P)`: the retirement (1.0) is not taken off
        @test G("1", "2000", "2010", "PE") == 0.5 * 1.0 * (0.0 + 4.0) * 2.0 + 1.0 * 0.25 * 1.0 * (0.0 + 4.0 - 0.0) * 2.0 * (1.0 + 0.0)
        # cal_caps.mod L24: RTP_CPTYR
        @test !any(k -> k[5] == "PF", keys(floc))
        # L26: VNTRT(V,T) (period 2020: Σy is 0.25 * 2.0)
        @test G("1", "2010", "2020", "PG") == 1.0 * 0.25 * 1.0 * (3.0 + 0.0 - 0.0) * (1.0 * (0.25 * 2.0)) * (1.0 + 0.0)
        # L26: MODLYEAR(T) (a state GAMS cannot reach: the header of `ev_filter_rows`)
        @test G("1", "2010", "2012", "PH") == 1.0 * 0.25 * 1.0 * (3.0 + 0.0 - 0.0) * (1.0 * (1.0 * 2.0)) * (1.0 + 0.0)
        # L26: TS_GROUP(R,TSL,S) with the TSL of RP_UPS; L28: PRC_TS(R,P,S). The value of the first state
        @test actc[("2", y..., "PU", "ACT", "CUR1")] ==
              (1.0 * 10.0 + 0.5 * 10.0) * (2.0 * 1.0 + 3.0 * 2.0) + (1.0 * (4.0 * (2.0 * 0.5)) + 0.5 * (4.0 * (2.0 * 0.5))) + (1.0 * 2.0 + 0.5 * 2.0) * (2.0 * 5.0)

        # L80-82: `$TRACKPC(R,P,C)` and the plain `=`. Before L80 no '2' entry of PAR_FLOC exists unless
        # UNCD1 holds '2', which rpt_obj.rpt L127 never gives it: in a state GAMS can reach, neither
        # can be seen. With '2' in UNCD1 (not reachable) the cost statements write '2' entries first:
        # PV's (L56-58) stays, since PV.C1 is not in TRACKPC; PS's (L56-58) is removed by the exact zero.
        @test F("1", "PV", "C1") == 1.0 * (4.0 * 1.0 + 0.0 * 0.0 * 0.0) && F("1", "PS", "C1") == 1.0 * (4.0 * 1.0 + 3.0 * 0.5 * 2.0)
        s2 = ev_state(eqobjvar_dump(joinpath(tmp, "u2"); uncd1=[("2",)], add=ev_filter_rows()))
        eqobjvar_rpt!(s2, :uncd1, :periodyr)
        f2 = rpt_param(s2, "PAR_FLOC").values
        @test f2[("2", y..., "PV", "C1", "CUR1")] == 1.0 * (4.0 * 1.0 + 0.0 * 0.0 * 0.0)
        @test !haskey(f2, ("2", y..., "PS", "C1", "CUR1"))

        # rpt_obj.rpt L140: the loop runs over RDCUR(R,CUR), R and CUR being REG and CUR
        s = ev_state(eqobjvar_dump(joinpath(tmp, "g"); add=ev_filter_rows()))
        rpt_obj_var!(s)
        w = rpt_param(s, "REG_WOBJ").values
        @test !any(k -> k[1] == "REGX" || k[3] == "CURX", keys(w))
        @test haskey(w, ("REG1", "INV", "CUR1")) && haskey(w, ("REG2", "ELS", "CUR1"))
    end
end

@testset "%2 and %TPULSE%: UNCD1 empty or wider, J('1'), and each text of %TPULSE%" begin
    mktempdir() do tmp
        y = EV_Y
        # UNCD1 empty (MY_F + ACL is 0): the cost statements assign nothing
        st = ev_state(eqobjvar_dump(joinpath(tmp, "e"); uncd1=Tuple{String}[]))
        eqobjvar_rpt!(st, :uncd1, :periodyr)
        @test all(k -> k[1] == "2", keys(rpt_param(st, "PAR_ACTC").values)) && length(rpt_param(st, "PAR_ACTC").values) == 1
        @test all(k -> k[1] == "2", keys(rpt_param(st, "PAR_FLOC").values)) && length(rpt_param(st, "PAR_FLOC").values) == 3
        @test collect(keys(rpt_param(st, "PAR_COMC").values)) == [("2", "REG1", "2010", "C2", "CUR1")]
        # J(UNCD1): a member of UNCD1 that is not in J gives nothing; one that is, its own entries
        st = ev_state(eqobjvar_dump(joinpath(tmp, "w"); uncd1=[("3",), ("X",)]))
        eqobjvar_rpt!(st, :uncd1, :periodyr)
        a = rpt_param(st, "PAR_ACTC").values
        @test a[("3", y..., "PA", "ACT", "CUR1")] == (1.0 * 2.0 + 0.5 * 4.0) * (10.0 + 5.0)
        @test sort(unique(k[1] for k in keys(a))) == ["2", "3"]
        # J('1'), whatever UNCD1 holds; no %5: the cost of the milestone year, undiscounted
        st = ev_state(eqobjvar_dump(joinpath(tmp, "n"); uncd1=Tuple{String}[]))
        eqobjvar_rpt!(st, :one, :none)
        a, f = rpt_param(st, "PAR_ACTC").values, rpt_param(st, "PAR_FLOC").values
        @test a[("1", y..., "PA", "ACT", "CUR1")] == 2.0 * (10.0 + 5.0)
        @test a[("1", "REG1", "2020", "2020", "PA", "ACT", "CUR1")] == 8.0 * 3.0
        @test a[("2", y..., "PU", "ACT", "CUR1")] == 10.0 * (2.0 * 1.0 + 3.0 * 2.0) + 4.0 * (2.0 * 0.5) + 2.0 * (2.0 * 5.0)
        @test f[("1", y..., "PA", "C1", "CUR1")] == ((0.0 + 0.5) + (1.0 + 0.0)) * 10.0 + (0.0 + (0.0 + 0.5)) * 20.0
        @test f[("1", y..., "PS", "C1", "CUR1")] == 4.0 * 1.0 + 3.0 * 0.5 * 2.0
        # each text of %TPULSE%, on the activity cost of PA
        act(tp) = (s = ev_state(eqobjvar_dump(joinpath(tmp, string(tp)))); eqobjvar_rpt!(s, :uncd1, tp);
                   rpt_param(s, "PAR_ACTC").values[("1", y..., "PA", "ACT", "CUR1")])
        @test act(:alt) == (1.0 * 2.0 * 2.0 + 0.5 * 2.0 * 4.0) * 15.0          # OBJ_DISC*OBJ_ALTV*cost over PERIODYR
        @test act(:lin) == (0.5 * 1.0 * 2.0 + 0.25 * 0.5 * 4.0) * 15.0         # TPULSE*OBJ_DISC*cost over TPULSEYR; 2012 is not in Y_EOH
        @test act(:varcost_lin) == (3.0 * 2.0 + 1.0 * 4.0) * 15.0              # OBJ_LINT*cost over the years of Y_EOH with an OBJ_LINT
        # arguments and the stop
        st = ev_state(eqobjvar_dump(joinpath(tmp, "x")))
        @test_throws ArgumentError eqobjvar_rpt!(st, :two, :periodyr)
        @test_throws ArgumentError eqobjvar_rpt!(st, :uncd1, :pulse)
        for k in ("STAGES", "SENSIS", "SPINES")
            s = ev_state(eqobjvar_dump(joinpath(tmp, "x")); switches=Dict(k => "YES"))
            @test_throws ArgumentError eqobjvar_rpt!(s, :uncd1, :periodyr)
            @test_throws ArgumentError rpt_obj_var!(s)
        end
        # %PGPRIM% not a member of C: L25-28 assign nothing (the index C('ACT')). The entry of L22-24
        # at a label outside COM is this function's answer only: PAR_ACTC's sixth domain is C, so
        # GAMS would probably refuse such a run at compile time (a domain violation; not run on
        # GAMS). The state is not reachable in GAMS.
        st = ev_state(eqobjvar_dump(joinpath(tmp, "p")); switches=Dict("PGPRIM" => "'CGX'"))
        eqobjvar_rpt!(st, :uncd1, :periodyr)
        a = rpt_param(st, "PAR_ACTC").values
        @test !any(k -> k[1] == "2", keys(a)) && a[("1", y..., "PA", "CGX", "CUR1")] == 4.0 * 15.0
    end
end

@testset "rpt_obj.rpt L128-147 (hand-made dump)" begin
    mktempdir() do tmp
        y = EV_Y
        st = ev_state(eqobjvar_dump(joinpath(tmp, "d")); switches=Dict("OBJ" => "MOD", "TIMESED" => "YES"))
        @test rpt_obj_var!(st) === st
        floc, comc = rpt_param(st, "PAR_FLOC").values, rpt_param(st, "PAR_COMC").values
        pvp, pvc, w = rpt_param(st, "CST_PVP").values, rpt_param(st, "CST_PVC").values, rpt_param(st, "REG_WOBJ").values
        # L130-133: by process, both J; PS is not in RP; the other entries of CST_PVP stay
        @test pvp[("ACT", "REG1", "PA")] == 60.0 + 4.0 + 6.0
        @test pvp[("ACT", "REG1", "PU")] == 156.0
        @test !haskey(pvp, ("ACT", "REG1", "PS")) && !haskey(pvp, ("FLO", "REG1", "PS"))
        @test pvp[("FLO", "REG1", "PA")] == floc[("1", y..., "PA", "C1", "CUR1")] + floc[("2", y..., "PA", "C1", "CUR1")]
        @test pvp[("FLO", "REG1", "PI")] == floc[("1", y..., "PI", "C1", "CUR1")] + floc[("1", y..., "PI", "C2", "CUR1")] + floc[("2", y..., "PI", "C1", "CUR1")] == 168.0 + 10.0 + 3.0
        @test pvp[("FLO", "REG1", "PC")] == floc[("1", y..., "PC", "C1", "CUR1")] + floc[("2", y..., "PC", "C1", "CUR1")]
        @test pvp[("INV", "REG1", "PA")] == 9.0 && pvp[("FLO", "REG1", "PB")] == 8.0      # `$=`: kept
        @test length(pvp) == 7
        # L132: PAR_RPMX is PAR_FLOC with the indices moved; L134: PAR_RCMX is PAR_COMC
        rpmx, rcmx = rpt_param(st, "PAR_RPMX").values, rpt_param(st, "PAR_RCMX").values
        @test rpmx == Dict((k[2], k[5], k[1], k[3], k[4], k[6], k[7]) => x for (k, x) in floc)
        @test rcmx == Dict((k[2], k[4], k[1], k[3], k[5]) => x for (k, x) in comc)
        # L135: BL is not in RC
        @test pvc == Dict(("COM", "REG1", "C2") => comc[("1", "REG1", "2010", "C2", "CUR1")] + comc[("2", "REG1", "2010", "C2", "CUR1")])
        # L137-138: the '2' entries of PAR_FLOC and PAR_COMC; the entry of CUR2 is removed
        varx = floc[("2", y..., "PA", "C1", "CUR1")] + floc[("2", y..., "PI", "C1", "CUR1")] + floc[("2", y..., "PC", "C1", "CUR1")] +
               comc[("2", "REG1", "2010", "C2", "CUR1")]
        @test w[("REG1", "VARX", "CUR1")] == varx == 1.25 + 3.0 + 2.25 + 2.5
        @test !haskey(w, ("REG1", "VARX", "CUR2"))
        # L141-147
        @test w[("REG1", "INV", "CUR1")] == 100.0 - 10.0 - 5.0
        @test w[("REG1", "FIX", "CUR1")] == 50.0 - 2.0
        @test w[("REG1", "VAR", "CUR1")] == 30.0 - w[("REG1", "VARX", "CUR1")]
        @test w[("REG1", "ELS", "CUR1")] == 7.0 * 1.0 + 2.0 * -1.0 + 1.0 * (0.0 - 1.0)   # FX is in LNX
        @test all(it -> w[("REG2", it, "CUR1")] == 0.0, ("INV", "FIX", "VAR", "ELS"))     # `+EPS`: an EPS record
        @test !haskey(w, ("REG2", "VARX", "CUR1")) && !haskey(w, ("REG1", "INV", "CUR2")) # RDCUR
        @test w[("REG1", "INVX", "CUR1")] == 5.0 && w[("REG1", "FIXX", "CUR1")] == 2.0 && w[("REG1", "DAM", "CUR1")] == 1.0
        @test length(w) == 12
        r = rpt_records(st, "REG_WOBJ")
        i = findfirst(==(("REG2", "ELS", "CUR1")), r.keys)
        @test r.special["value"][i] == SV_EPS
        for n in ("PAR_ACTC", "PAR_COMC", "PAR_FLOC", "TRACKPC", "PAR_RPMX", "PAR_RCMX", "CST_PVP", "CST_PVC", "REG_WOBJ")
            @test n in st.written
        end
        @test !("MY_F" in st.written) && !("UNCD1" in st.written)

        # MY_F 0 (or EPS): L130-135 are skipped; without %TIMESED% YES 'ELS' is EPS
        for my_f in (0.0, :eps)
            s = ev_state(eqobjvar_dump(joinpath(tmp, "z$(my_f)"); my_f=my_f, uncd1=Tuple{String}[]))
            rpt_obj_var!(s)
            @test rpt_param(s, "CST_PVP").values == Dict(("INV", "REG1", "PA") => 9.0, ("FLO", "REG1", "PB") => 8.0)
            @test isempty(rpt_param(s, "CST_PVC").values) && isempty(rpt_param(s, "PAR_RPMX").values)
            ws = rpt_param(s, "REG_WOBJ").values
            @test ws[("REG1", "ELS", "CUR1")] == 0.0 && ws[("REG1", "VARX", "CUR1")] == varx
        end
        # the arguments given by the caller; %SYSPREFIX%
        s = ev_state(eqobjvar_dump(joinpath(tmp, "k")))
        rpt_obj_var!(s; tpulse=:alt, timesed=true, sysprefix="X_")
        @test rpt_param(s, "CST_PVP").values[("X_ACT", "REG1", "PA")] ==
              (1.0 * 2.0 * 2.0 + 0.5 * 2.0 * 4.0) * 15.0 + (1.0 * 2.0 * 2.0 + 0.5 * 2.0 * 4.0) * 1.0   # no OBJ_ALTV for 2020: no entry
        @test rpt_param(s, "REG_WOBJ").values[("REG1", "ELS", "CUR1")] == 4.0
        @test_throws ArgumentError rpt_obj_var!(ev_state(eqobjvar_dump(joinpath(tmp, "k"))); tpulse=:none)
        # the step is defined and not registered here
        @test RPT_OBJ_VAR_STEP[1] == "rpt_obj_var" && RPT_OBJ_VAR_STEP[3] isa Function
        @test !(RPT_OBJ_VAR_STEP in RPT_STEPS)
        s = ev_state(eqobjvar_dump(joinpath(tmp, "s")); switches=Dict("TIMESED" => "YES"))
        RPT_OBJ_VAR_STEP[3](s)
        @test rpt_param(s, "REG_WOBJ").values == w
    end
end

# --- the reference runs (not in CI) --------------------------------------------------------------
let refs = filter(!isempty, split(get(ENV, "TIMESJL_LAYER4_REFERENCE", ""), ';'))
    @testset "rpt_obj.rpt L128-147 against final/: $(basename(dirname(ref)))/$(basename(ref))" for ref in refs
        st = postsolve_state(String(ref))
        run_reports!(st; steps=[RPTLITE_STEP, RPTLITE_FLOWS_STEP])
        fin = read_symbol(load_dump(joinpath(ref, "final")), "REG_WOBJ")
        final = Dict(k => (fin.special["value"][i] == SV_EPS ? 0.0 : fin.values["value"][i]) for (i, k) in enumerate(fin.keys))
        lab(s) = rpt_spelling(st, s)
        # the state M1.6 change 6 leaves: rpt_obj.rpt L15 (MY_F), L127 (UNCD1), L75 and L112 (INVX, FIXX: from final/)
        my_f = round(get(rpt_param(st, "RPT_OPT").values, (lab("OBJ"), lab("1")), 0.0), RoundNearestTiesAway)
        d = Dict{Tuple{},Float64}()
        my_f != 0 && (d[()] = my_f)
        rpt_put!(st, "MY_F", GamsParam{0}("MY_F", collect(keys(d)), d))
        u = Set{Tuple{String}}()
        my_f + get(rpt_param(st, "ACL").values, (), 0.0) != 0 && push!(u, (lab("1"),))
        rpt_put!(st, "UNCD1", GamsSet{1}("UNCD1", collect(u), u))
        seed = Dict(k => x for (k, x) in final if k[2] in (lab("INVX"), lab("FIXX")))
        rpt_put!(st, "REG_WOBJ", GamsParam{3}("REG_WOBJ", collect(keys(seed)), seed))
        rpt_obj_var!(st)
        mine = rpt_param(st, "REG_WOBJ").values
        for it in ("INV", "FIX", "VAR", "VARX", "ELS")
            a = Dict(k => x for (k, x) in mine if k[2] == lab(it))
            b = Dict(k => x for (k, x) in final if k[2] == lab(it))
            @test keys(a) == keys(b)
            @test all(k -> (a[k] == 0.0) == (b[k] == 0.0) && isapprox(a[k], b[k]; rtol=1e-6), collect(keys(b)))
        end
    end
end
