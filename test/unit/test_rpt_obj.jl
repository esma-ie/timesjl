# M1.6 change 6: the objective by component, investment and fixed costs, lump-sum investments
# with DISCSHIFT (src/report/rpt_obj.jl).
# GAMS: rpt_obj.rpt L1-127, v4.9.8.
#
# Hand-made states (no file, no GAMS): one small case, each statement with the entries it makes
# and the ones its condition keeps out; the expected numbers are written out from the GAMS lines.
# With TIMESJL_LAYER4_REFERENCE (reference run folders, `;` between them, as test_rpt_layer4.jl
# reads it) also against GAMS: CAP_NEW and the two OBJVAL scalars equal `final/`, and each pair of
# OBJVAL_1 and OBJVAL_2 agrees, as L78 and L115 display it.
#
# No row tells apart the J, V and CUR filters of L81 or the V filter of L87, because no input can:
# RTP_OBJ is cleared at L45 and then written only at L50, L60 and L69-70, with keys already in those
# sets, and a PASTSUM for a year outside V is never read (L118 clears it).

using Test
using TIMES
using TIMES: ReportState, postsolve_state, layer4, rpt_records, rpt_set, rpt_param, rpt_level, rpt_has, rpt_obj!, rpt_obj_tpulse

module RptObjHelpers
import TIMES
const Ref = TIMES.Reference

"""
A state in memory. `syms`: `name => (domain, records)` for a set (records: keys) or a parameter
(a Dict key => value; a value 0.0 is EPS), `name => (:var, domain, Dict(key => level))` for a
positive variable, `name => "TARGET"` for an alias. A later entry of the same name replaces an
earlier one.
"""
function state(syms)
    spec = Dict{String,Any}()
    order = String[]
    for (name, s) in syms
        haskey(spec, name) || push!(order, name)
        spec[name] = s
    end
    infos = Dict{String,Ref.SymbolInfo}()
    records = Dict{String,Any}()
    uels = String[]
    for name in order
        s = spec[name]
        if s isa String
            infos[name] = Ref.SymbolInfo(name, :alias, "", 1, ["*"], "", 0, nothing, s)
            continue
        end
        if s[1] === :var
            _, domain, recs = s
            N = length(domain)
            ks = sort!(NTuple{N,String}[NTuple{N,String}(k) for k in keys(recs)])
            n = length(ks)
            info = Ref.SymbolInfo(name, :variable, "positive", N, String.(domain), "", n, nothing, nothing)
            vals = Dict("level" => Float64[recs[k] for k in ks], "marginal" => zeros(n), "lower" => zeros(n),
                        "upper" => fill(Inf, n), "scale" => ones(n))
            svs = Dict(c => fill(Ref.SV_NONE, n) for c in keys(vals))
            records[name] = Ref.SymbolRecords{N}(info, ks, vals, svs, String[])
        else
            domain, recs = s
            N = length(domain)
            if recs isa AbstractDict
                ks = sort!(NTuple{N,String}[NTuple{N,String}(k) for k in keys(recs)])
                vals = Float64[recs[k] == 0.0 ? -0.0 : recs[k] for k in ks]
                svs = Ref.SpecialValue[recs[k] == 0.0 ? Ref.SV_EPS : Ref.SV_NONE for k in ks]
                info = Ref.SymbolInfo(name, :parameter, "", N, String.(domain), "", length(ks), nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict("value" => vals), Dict("value" => svs), String[])
            else
                ks = NTuple{N,String}[NTuple{N,String}(r) for r in recs]
                info = Ref.SymbolInfo(name, :set, "", N, String.(domain), "", length(ks), nothing, nothing)
                records[name] = Ref.SymbolRecords{N}(info, ks, Dict{String,Vector{Float64}}(),
                                                     Dict{String,Vector{Ref.SpecialValue}}(), String[])
            end
        end
        infos[name] = records[name].info
        for k in records[name].keys, l in k
            l in uels || push!(uels, l)
        end
    end
    rank, from, _ = TIMES.gams_label_rank(String[], uels, (records[k] for k in order if haskey(records, k)))
    return TIMES.ReportState("hand-made", uels, rank, length(rank) - length(from), from, "test", infos, order, records,
                             Set{String}(), Dict{String,Any}(), Dict{String,String}(), 1.0, 1.0)
end

const E = "EUR"
none(n) = Dict{NTuple{n,String},Float64}()
noset(n) = NTuple{n,String}[]

"""
The symbols rpt_obj.rpt L11-127 reads and writes, with one small case, then `over` (name => spec).
Processes of R1: P1 (a new capacity of 2 in 2010, a past investment of 3 in 2000; investments of
OBJ_2A, commissioned in 2020) and P2 (a new capacity of 4 in 2010, with an investment spread over
2010 and 2011, a tax, a subsidy and a salvage share).
"""
function base(over=Pair{String,Any}[])
    b = Pair{String,Any}[
        "REG" => (["*"], [("R1",)]), "R" => "REG",
        "PRC" => (["*"], [("P1",), ("P2",)]), "P" => "PRC",
        "CUR" => (["*"], [(E,)]),
        "COM" => (["*"], [("C1",)]), "C" => "COM",
        "ALLYEAR" => (["*"], [("0",), ("2000",), ("2009",), ("2010",), ("2011",), ("2020",)]), "LL" => "ALLYEAR", "YEAR" => "ALLYEAR",
        "MILESTONYR" => (["ALLYEAR"], [("2010",), ("2020",)]), "T" => "MILESTONYR", "TT" => "MILESTONYR",
        "MODLYEAR" => (["ALLYEAR"], [("2000",), ("2010",), ("2020",)]), "V" => "MODLYEAR",
        "EACHYEAR" => (["ALLYEAR"], [("2000",), ("2009",), ("2010",), ("2011",), ("2020",)]), "K" => "EACHYEAR",
        "Y" => (["ALLYEAR"], [("2000",), ("2009",), ("2010",), ("2011",), ("2020",)]),
        "Y_EOH" => (["ALLYEAR"], [("2009",), ("2010",), ("2011",), ("2020",)]),
        "K_EOH" => (["ALLYEAR"], [("2000",), ("2009",), ("2010",), ("2011",), ("2020",)]),
        "AGE" => (["*"], [("1",), ("2",), ("3",)]), "LIFE" => "AGE", "JOT" => "AGE",
        "J" => (["*"], [("1",), ("2",), ("3",), ("4",)]), "JJ" => "J",
        "OBV" => (["*"], [("OBJINV",), ("OBJFIX",), ("OBJSAL",), ("OBJVAR",)]),
        "SYSUC" => (["*"], [("INV",), ("INVX",), ("INV+",), ("INVX+",), ("FIX",), ("FIXX",), ("INSTCAP",), ("LUMPINV",), ("LUMPIX",)]),
        "SYSUCMAP" => (["SYSUC", "*"], [("INV", "INV"), ("INVX", "INVX"), ("INV+", "INV+"), ("INVX+", "INVX+"), ("FIX", "FIX"), ("FIXX", "FIXX")]),
        "SUCMAP" => (["J", "SYSUC"], [("2", "LUMPINV"), ("2", "INV+"), ("1", "LUMPIX"), ("1", "INVX+")]),
        "SYSONE" => (["SYSUC"], Dict(("INV",) => 1.0)),
        "SYSINV" => (["SYSUC"], [("INV",)]),                       # as rptlite.rpt L128 leaves it
        "SYSPLIT" => (["SYSUC"], none(1)),
        "RPT_OPT" => (["ITEM", "J"], none(2)),
        "RTP" => (["R", "ALLYEAR", "P"], [("R1", "2000", "P1"), ("R1", "2010", "P1"), ("R1", "2020", "P1"), ("R1", "2010", "P2")]),
        "PRC_CAP" => (["REG", "PRC"], [("R1", "P1"), ("R1", "P2")]),
        "VAR_NCAP" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 4.0)),
        "NCAP_PASTI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 3.0)),
        "COEF_RPTI" => (["R", "ALLYEAR", "P"], Dict(("R1", "2000", "P1") => 1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2020", "P1") => 1.0, ("R1", "2010", "P2") => 2.0)),
        "RDCUR" => (["REG", "CUR"], [("R1", E)]),
        "OBJ_ICUR" => (["REG", "ALLYEAR", "P", "CUR"], [("R1", "2000", "P1", E), ("R1", "2010", "P1", E), ("R1", "2010", "P2", E)]),
        "OBJ_FCUR" => (["REG", "ALLYEAR", "P", "CUR"], [("R1", "2000", "P1", E), ("R1", "2010", "P1", E), ("R1", "2010", "P2", E)]),
        "OBJ_2A" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P1")]),
        "RVPT" => (["R", "ALLYEAR", "P", "T"], [("R1", "2010", "P1", "2020")]),
        "PERIODYR" => (["ALLYEAR", "ALLYEAR"], [("2010", "2009"), ("2010", "2010"), ("2010", "2011"), ("2020", "2020")]),
        # (r,v,p) => (age, k_eoh, jot)
        "OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"],
                        [("R1", "2000", "P1", "1", "2000", "1"), ("R1", "2010", "P1", "1", "2010", "1"), ("R1", "2010", "P2", "1", "2010", "2")]),
        # (k_eoh, jot) => (year, k)
        "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"],
                       [("2000", "1", "2000", "2000"), ("2010", "1", "2010", "2010"), ("2010", "2", "2010", "2010"), ("2010", "2", "2011", "2011")]),
        "OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2000") => 50.0, ("R1", "P1", E, "2010") => 100.0,
                                                        ("R1", "P2", E, "2010") => 10.0, ("R1", "P2", E, "2011") => 20.0)),
        "OB_ITAX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", E, "2010") => 3.0)),
        "OB_ISUB" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", E, "2011") => 1.0)),
        "COR_SALVI" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2000", "P1", E) => 1.0, ("R1", "2010", "P1", E) => 1.0, ("R1", "2010", "P2", E) => 1.1)),
        "OBJ_DIVI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2010", "P2") => 2.0)),
        "G_DRATE" => (["REG", "ALLYEAR", "CUR"], Dict(("R1", "2000", E) => 0.05, ("R1", "2010", E) => 0.05, ("R1", "2020", E) => 0.05)),
        "OBJ_DISC" => (["R", "ALLYEAR", "CUR"], Dict(("R1", "2000", E) => 1.5, ("R1", "2009", E) => 1.05, ("R1", "2010", E) => 1.0,
                                                    ("R1", "2011", E) => 0.9, ("R1", "2020", E) => 0.6)),
        "SALV_INV" => (["REG", "ALLYEAR", "PRC", "ALLYEAR"], Dict(("R1", "2010", "P2", "2011") => 0.25)),
        "OBJ_PASTI" => (["REG", "ALLYEAR", "P", "CUR"], Dict(("R1", "2000", "P1", E) => 3.0)),
        "NCAP_DRATE" => (["REG", "ALLYEAR", "PRC"], none(3)), "NCAP_ELIFE" => (["REG", "ALLYEAR", "PRC"], none(3)),
        "OBJ_RFR" => (["REG", "ALLYEAR", "CUR"], none(3)), "NCAP_ILED" => (["REG", "ALLYEAR", "PRC"], none(3)),
        "COEF_ILED" => (["R", "ALLYEAR", "P"], none(3)),
        "OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "YEAR", "ALLYEAR"], noset(6)),
        "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], noset(5)),
        "OBJ_DIVIII" => (["REG", "ALLYEAR", "PRC"], none(3)), "COR_SALVD" => (["REG", "ALLYEAR", "PRC", "CUR"], none(4)),
        "OB_DCC" => (["R", "P", "CUR", "ALLYEAR"], none(4)), "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], none(4)),
        "NCAP_OCOM" => (["REG", "ALLYEAR", "PRC", "COM"], none(4)), "NCAP_VALU" => (["REG", "ALLYEAR", "PRC", "COM", "CUR"], none(5)),
        "OBJ_JD" => (["REG", "CUR", "ALLYEAR", "AGE"], none(4)), "OBJ_WD" => (["REG", "CUR", "ALLYEAR", "AGE", "ALLYEAR"], none(5)),
        "SUM_OBJ" => (["ITEM", "ITEM"], Dict(("OBJINV", "OBJINV") => 1.0, ("OBJFIX", "OBJFIX") => 1.0, ("OBJSAL", "OBJSAL") => -1.0, ("OBJVAR", "OBJVAR") => 1.0)),
        "VAR_OBJ" => (:var, ["R", "OBV", "CUR"], Dict(("R1", "OBJINV", E) => 700.0, ("R1", "OBJSAL", E) => 30.0, ("R1", "OBJFIX", E) => 44.0, ("R1", "OBJVAR", E) => 9.0)),
        # fixed costs: (k_eoh, r, v, p, jot, life)
        "OBJ_SUMIV" => (["ALLYEAR", "R", "ALLYEAR", "P", "AGE", "AGE"], [("2010", "R1", "2010", "P1", "1", "2"), ("2010", "R1", "2010", "P2", "2", "3")]),
        "OBJ_LIFE" => (["ALLYEAR", "REG", "AGE", "AGE", "CUR"], Dict(("2010", "R1", "1", "2", E) => 1.8, ("2010", "R1", "2", "3", E) => 2.5, ("2011", "R1", "2", "3", E) => 2.0)),
        "OB_FOM" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2010") => 5.0, ("R1", "P2", E, "2010") => 1.0, ("R1", "P2", E, "2011") => 2.0)),
        "OB_FTX" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", E, "2010") => 0.5)),
        "OB_FSB" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", E, "2011") => 0.125)),
        "OBJ_DIVIV" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P1") => 1.0, ("R1", "2010", "P2") => 2.0)),
        "RTP_ISHPR" => (["REG", "ALLYEAR", "PRC"], noset(3)),
        "KTYAGE" => (["LL", "YEAR", "LL", "AGE"], noset(4)), "OPYEAR" => (["AGE", "LIFE"], noset(2)),
        "RTP_CPX" => (["R", "ALLYEAR", "P", "LL"], none(4)), "NCAP_CPX" => (["REG", "ALLYEAR", "PRC"], none(3)),
        "RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], noset(6)), "SHAPE" => (["J", "AGE"], none(2)), "MULTI" => (["J", "ALLYEAR"], none(2)),
        # written
        "NCAP_YES" => (["R", "ALLYEAR", "P"], [("R1", "2020", "P1")]),                    # L11 clears it
        "RTP_OBJ" => (["J", "R", "ALLYEAR", "P", "CUR"], Dict(("4", "R1", "2020", "P1", E) => 9.0)),   # L11
        "RTP_NPV" => (["J", "R", "ALLYEAR", "P", "CUR"], Dict(("4", "R1", "2020", "P1", E) => 9.0)),   # L11
        "RTP_CAPVL" => (["R", "YEAR", "P"], Dict(("R1", "2020", "P1") => 9.0)),           # L11
        "COEF_RTP" => (["R", "ALLYEAR", "P"], none(3)), "COEF_CRF" => (["R", "ALLYEAR", "P", "CUR"], none(4)),
        "PASTSUM" => (["R", "ALLYEAR", "P"], none(3)), "TRACKP" => (["R", "P"], [("R1", "P1")]),
        "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], none(4)),
        "CAP_NEW" => (["R", "ALLYEAR", "P", "T", "SYSUC"], none(5)), "REG_WOBJ" => (["REG", "ITEM", "CUR"], Dict(("R1", "VAR", E) => 7.0)),
        "CST_PVP" => (["SYSUC", "R", "P"], none(3)),
        "UNCD1" => (["*"], [("OBJVAR",)]),
        "Z" => (String[], Dict(() => 5.0)), "F" => (String[], Dict(() => 5.0)), "MY_F" => (String[], Dict(() => 5.0)),
        "ACL" => (String[], none(0)), "OBJVAL_1" => (String[], none(0)), "OBJVAL_2" => (String[], none(0)),
    ]
    return state(vcat(b, collect(Pair{String,Any}, over)))
end
end # module

const ROH = RptObjHelpers
const RO_E = ROH.E
ro_std(; kw...) = (; discshift=0.0, stages=false, etl=false, vnret=false, capjd=false, capwd=false, kw...)
ro_vals(st, name) = rpt_param(st, name).values
ro_keys(st, name) = Set(rpt_set(st, name).keys)
ro_scalar(st, name) = get(ro_vals(st, name), (), 0.0)

@testset "rpt_obj.rpt L11-15, L27-33, L42: capacities, NCAP_YES, CAP_NEW INSTCAP, SYSPLIT" begin
    st = ROH.base()
    disp = Any[]
    @test rpt_obj!(st; ro_std()..., display=disp) === st
    # L11-12: cleared, then VAR_NCAP.L + NCAP_PASTI over RTP; a zero leaves no record
    @test ro_vals(st, "RTP_CAPVL") == Dict(("R1", "2000", "P1") => 3.0, ("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 4.0)
    # (L14's NCAP_YES is the same three; rptlite.rpt's later files change it, not this one)
    @test ro_keys(st, "NCAP_YES") == Set([("R1", "2000", "P1"), ("R1", "2010", "P1"), ("R1", "2010", "P2")])
    # L31: RVPT gives P1's capacity of 2010 to 2020; L32: P2 is not in OBJ_2A, COEF_RPTI 2 times 4
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2010", "P1", "2020", "INSTCAP")] == 2.0
    @test cap[("R1", "2010", "P2", "2010", "INSTCAP")] == 8.0
    @test !haskey(cap, ("R1", "2010", "P1", "2010", "INSTCAP"))            # L32: OBJ_2A keeps it out
    @test !any(k -> k[2] == "2000", keys(cap))                             # L29: RTP(R,T,P), milestone years only
    # L42: 1 less the number of SYSUCMAP entries: 1 for the three unmapped labels, 0 (no record) for the others
    @test ro_vals(st, "SYSPLIT") == Dict(("INSTCAP",) => 1.0, ("LUMPINV",) => 1.0, ("LUMPIX",) => 1.0)
    # L45, L118: cleared; L33 then L127: UNCD1 empty with MY_F + ACL = 0
    @test isempty(ro_vals(st, "COEF_RTP")) && isempty(ro_vals(st, "PASTSUM")) && isempty(ro_keys(st, "TRACKP"))
    @test isempty(ro_keys(st, "UNCD1"))
    # the scalars: L35 Z = %DISCSHIFT% (0: no record), L28 F, L15 MY_F
    @test isempty(ro_vals(st, "Z")) && isempty(ro_vals(st, "F")) && isempty(ro_vals(st, "MY_F"))
    # MY_F is 0: no CST_PVP, SYSINV as it was
    @test isempty(ro_vals(st, "CST_PVP")) && ro_keys(st, "SYSINV") == Set([("INV",)])
    for n in ("NCAP_YES", "RTP_CAPVL", "RTP_OBJ", "RTP_NPV", "COEF_CRF", "COEF_RTP", "CAP_NEW", "SYSPLIT", "REG_WOBJ", "CST_PVP", "SYSINV",
              "PASTSUM", "TRACKP", "UNCD1", "Z", "F", "MY_F", "OBJVAL_1", "OBJVAL_2")
        @test n in st.written
    end
    @test !("PAR_OBJCAP" in st.written) && !("RTP_ISHPR" in st.written)    # L66: only with VNRET defined

    # L13-14: Z = (NCAP.9 if CAP.9) / 8; RTP_CAPVL must be above Z, or above 0 where NCAP_PASTI has an entry
    st = ROH.base(["RPT_OPT" => (["ITEM", "J"], Dict(("NCAP", "9") => 24.0, ("CAP", "9") => 1.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_keys(st, "NCAP_YES") == Set([("R1", "2000", "P1"), ("R1", "2010", "P2")])   # Z = 3: 2 is out, 4 in, the past 3 in
    st = ROH.base(["RPT_OPT" => (["ITEM", "J"], Dict(("NCAP", "9") => 24.0))])            # no CAP.9: Z = 0
    rpt_obj!(st; ro_std()...)
    @test length(ro_keys(st, "NCAP_YES")) == 3

    # L28-30: with RPT_OPT('NCAP','7') the past investments of the period's years in Y_EOH join COEF_RTP:
    # divided by COEF_RPTI (POWER(.,-1)) unless the year is a milestone year
    st = ROH.base(["RPT_OPT" => (["ITEM", "J"], Dict(("NCAP", "7") => 1.0)),
                   "NCAP_PASTI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 3.0, ("R1", "2009", "P2") => 6.0, ("R1", "2010", "P2") => 1.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "RTP_CAPVL")[("R1", "2010", "P2")] == 5.0
    # COEF_RTP = 4 + 6/2 + 1 = 8; L32: times COEF_RPTI 2
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "INSTCAP")] == 16.0
    @test ro_scalar(st, "F") == 1.0
end

@testset "rpt_obj.rpt L21-23, L35-44: the lump sums, DISCSHIFT, the hurdle share" begin
    # P2 in 2010: the sum over OBJ_SUMII and INVSPRED (years 2010 and 2011) of the costs is 10 + 20 = 30 (the
    # second element of J), of taxes less subsidies 3 - 1 = 2 (the first); COEF_RTP 4, COR_SALVI 1.1, OBJ_DIVI 2
    lump(s, e) = s * 4.0 * 1.1 / 2.0 / 1.05^e
    st = ROH.base()
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(30.0, 0.0) rtol = 1e-14
    @test cap[("R1", "2010", "P2", "2010", "LUMPIX")] ≈ lump(2.0, 0.0) rtol = 1e-14
    @test cap[("R1", "2010", "P1", "2020", "LUMPINV")] ≈ 100.0 * 2.0 rtol = 1e-14       # at the year RVPT gives; g^0
    @test !haskey(cap, ("R1", "2010", "P1", "2020", "LUMPIX"))                            # no tax: 0, no record
    @test !any(k -> k[5] in ("INV+", "INVX+"), keys(cap))                                # SYSPLIT 0 and no hurdle share
    # L35, L41: Z = %DISCSHIFT% in the exponent
    st = ROH.base()
    rpt_obj!(st; ro_std(discshift=0.5)...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(30.0, 0.5) rtol = 1e-14
    @test ro_scalar(st, "Z") == 0.5
    # L41: with COEF_ILED the exponent is MAX(0, -LOG(OBJ_DIVI)/LOG(1+G_DRATE) - COEF_ILED), whatever Z is
    for (divi, e) in ((0.5, log(2.0) / log(1.05) - 3.0), (2.0, 0.0))
        st = ROH.base(["COEF_ILED" => (["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P2") => 3.0)),
                       "OBJ_DIVI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2010", "P2") => divi))])
        rpt_obj!(st; ro_std(discshift=0.5)...)
        @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ 30.0 * 4.0 * 1.1 / divi / 1.05^e rtol = 1e-13
        @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P1", "2020", "LUMPINV")] ≈ 200.0 / 1.05^0.5 rtol = 1e-13   # no COEF_ILED: Z
    end

    # L21-23: the hurdle share of P2 (NCAP_DRATE 0.10 above 0, OBJ_RFR 0.05, NCAP_ELIFE 20)
    crf(m) = max(0.0, 1 - ((1 - 1.10^-20) / (1 - 1.05^-20)) / (0.10 / 0.05 * (1.10 / 1.05)^m))
    hurdle = ["NCAP_DRATE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.10, ("R1", "2010", "P1") => -0.5)),
              "NCAP_ELIFE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 20.0, ("R1", "2010", "P1") => 20.0)),
              "OBJ_RFR" => (["REG", "ALLYEAR", "CUR"], Dict(("R1", "2010", RO_E) => 0.05))]
    @test 0.0 < crf(-1.0) < 1.0
    # MY_F is 0: the IF of L44 is inside the loop, so the first J (taxes and subsidies) sees COEF_CRF, the second
    # (the costs) sees it cleared
    st = ROH.base(hurdle)
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2010", "P2", "2010", "LUMPIX")] ≈ lump(2.0, 0.0) * (1 - crf(-1.0)) rtol = 1e-13   # MIN(0-1, 0)
    @test cap[("R1", "2010", "P2", "2010", "INVX+")] ≈ lump(2.0, 0.0) * crf(-1.0) rtol = 1e-13          # SYSPLIT 0
    @test cap[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(30.0, 0.0) rtol = 1e-13
    @test !haskey(cap, ("R1", "2010", "P2", "2010", "INV+"))
    @test isempty(ro_vals(st, "COEF_CRF"))                                                              # L44
    # with RPT_OPT('OBJ','1') the shares stay for both, and for L81
    st = ROH.base(vcat(hurdle, ["RPT_OPT" => (["ITEM", "J"], Dict(("OBJ", "1") => 1.4))]))
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(30.0, 0.0) * (1 - crf(-1.0)) rtol = 1e-13
    @test cap[("R1", "2010", "P2", "2010", "INV+")] ≈ lump(30.0, 0.0) * crf(-1.0) rtol = 1e-13
    @test collect(keys(ro_vals(st, "COEF_CRF"))) == [("R1", "2010", "P2", RO_E)]                         # NCAP_DRATE not above 0: none
    @test ro_vals(st, "COEF_CRF")[("R1", "2010", "P2", RO_E)] ≈ crf(-1.0) rtol = 1e-13
    @test ro_scalar(st, "MY_F") == 1.0                                                                  # ROUND(1.4)
    # MIN(%DISCSHIFT%-1, -0.5$NCAP_ILED): -0.5 with DISCSHIFT 0.5; with a lead time (also EPS) and DISCSHIFT 1, -0.5 not 0
    for (shift, iled, m) in ((0.5, nothing, -0.5), (1.0, nothing, 0.0), (1.0, 0.0, -0.5))
        o = vcat(hurdle, ["RPT_OPT" => (["ITEM", "J"], Dict(("OBJ", "1") => 1.0))])
        iled === nothing || push!(o, "NCAP_ILED" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => iled)))
        st = ROH.base(o)
        rpt_obj!(st; ro_std(discshift=shift)...)
        @test ro_vals(st, "COEF_CRF")[("R1", "2010", "P2", RO_E)] ≈ crf(m) rtol = 1e-13
    end
    # a division by zero (OBJ_RFR 0): an execution error in GAMS, which stores UNDF and goes on; TIMES.jl stops
    st = ROH.base(["NCAP_DRATE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.10))])
    @test_throws ArgumentError rpt_obj!(st; ro_std()...)
end

@testset "rpt_obj.rpt L50-64, L75-78: the investment costs by component" begin
    st = ROH.base()
    disp = Any[]
    rpt_obj!(st; ro_std()..., display=disp)
    o = ro_vals(st, "RTP_OBJ")
    # P1 2010: OBJ_DISC 1 * (1 - 0) * 100 * (VAR_NCAP.L 2 + 0) * 1 / 1
    @test o[("1", "R1", "2010", "P1", RO_E)] == 200.0
    # P1 2000, a past year: VAR_NCAP.L$T(V) is out, OBJ_PASTI 3: 1.5 * 50 * 3
    @test o[("1", "R1", "2000", "P1", RO_E)] == 225.0
    # P2 2010: (1.0*10 + 0.9*(1-0.25)*20) * 4 * 1.1 / 2
    @test o[("1", "R1", "2010", "P2", RO_E)] ≈ (10.0 + 0.9 * 0.75 * 20.0) * 4.0 * 1.1 / 2.0 rtol = 1e-14
    # taxes less subsidies: (1.0*3 - 0.9*0.75*1) * 4 * 1.1 / 2
    @test o[("2", "R1", "2010", "P2", RO_E)] ≈ (3.0 - 0.9 * 0.75) * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test length(o) == 4 && !haskey(o, ("4", "R1", "2020", "P1", RO_E))       # L11 and L45; a zero leaves no record
    # L75: REG_WOBJ INVX; other entries of REG_WOBJ stay
    w = ro_vals(st, "REG_WOBJ")
    @test w[("R1", "INVX", RO_E)] ≈ o[("2", "R1", "2010", "P2", RO_E)] rtol = 1e-14
    @test w[("R1", "VAR", RO_E)] == 7.0
    # L76-78: the display; OBJVAL_2 = OBJINV - OBJSAL = 700 - 30
    @test disp[1].line == "L78"
    @test disp[1].OBJVAL_1 ≈ sum(values(o)) rtol = 1e-14
    @test disp[1].OBJVAL_2 == 670.0

    # %CAPJD%: the OBJ_JD factor of each OBJ_SUMII member
    st = ROH.base(["OBJ_JD" => (["REG", "CUR", "ALLYEAR", "AGE"], Dict(("R1", RO_E, "2010", "1") => 0.5, ("R1", RO_E, "2010", "2") => 3.0))])
    rpt_obj!(st; ro_std(capjd=true)...)
    o2 = ro_vals(st, "RTP_OBJ")
    @test o2[("1", "R1", "2010", "P1", RO_E)] == 100.0
    @test o2[("1", "R1", "2010", "P2", RO_E)] ≈ 3.0 * o[("1", "R1", "2010", "P2", RO_E)] rtol = 1e-14
    @test !haskey(o2, ("1", "R1", "2000", "P1", RO_E))                        # no OBJ_JD entry: 0

    # L54-57: decommissioning (OBJ_SUMIII), the commodity credit only for a year after the horizon, and the
    # salvage of the surveillance costs (OBJ_SUMIVS, with RTP_CAPVL)
    st = ROH.base(["OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "YEAR", "ALLYEAR"],
                                    [("R1", "2010", "P1", "2011", "2010", "2020"), ("R1", "2010", "P1", "2011", "2011", "2000")]),
                   "OBJ_DIVIII" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P1") => 4.0)),
                   "COR_SALVD" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2010", "P1", RO_E) => 1.2)),
                   "OB_DCC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", RO_E, "2010") => 7.0, ("R1", "P1", RO_E, "2011") => 8.0)),
                   "NCAP_OCOM" => (["REG", "ALLYEAR", "PRC", "COM"], Dict(("R1", "2010", "P1", "C1") => 2.0)),
                   "NCAP_VALU" => (["REG", "ALLYEAR", "PRC", "COM", "CUR"], Dict(("R1", "2010", "P1", "C1", RO_E) => 100.0, ("R1", "2011", "P1", "C1", RO_E) => 3.0)),
                   "SALV_INV" => (["REG", "ALLYEAR", "PRC", "ALLYEAR"], Dict(("R1", "2010", "P1", "2011") => 0.5, ("R1", "2010", "P1", "2020") => 0.1)),
                   "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "2020", "2011")]),
                   "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", RO_E, "2020") => 11.0))])
    rpt_obj!(st; ro_std()...)
    # first member (ll 2011, k 2010, y 2020, in Y_EOH: no credit): 0.6*(1-0.5)*2/4*(1.2*7)
    # second (k 2011, y 2000, not in Y_EOH): 1.5*(1-0.5)*2/4*(1.2*8 - 2*3)
    # salvage of the surveillance costs: 0.9 (OBJ_DISC 2011) * 0.1 (SALV_INV at k 2020) * 11 * RTP_CAPVL 2
    @test ro_vals(st, "RTP_OBJ")[("1", "R1", "2010", "P1", RO_E)] ≈
          200.0 + 0.6 * 0.5 * 2.0 / 4.0 * (1.2 * 7.0) + 1.5 * 0.5 * 2.0 / 4.0 * (1.2 * 8.0 - 2.0 * 3.0) - 0.9 * 0.1 * 11.0 * 2.0 rtol = 1e-14
end

@testset "rpt_obj.rpt L87-118: the fixed costs by component" begin
    st = ROH.base()
    disp = Any[]
    rpt_obj!(st; ro_std()..., display=disp)
    n = ro_vals(st, "RTP_NPV")
    # P1: PASTSUM = RTP_CAPVL 2 / OBJ_DIVIV 1; OBJ_LIFE 1.8 * OBJ_FOM 5
    @test n[("1", "R1", "2010", "P1", RO_E)] ≈ 1.8 * 5.0 * 2.0 rtol = 1e-14
    # P2: PASTSUM = 4 / 2; INVSPRED of (2010, jot 2): (ll 2010, k 2010) and (ll 2011, k 2011)
    @test n[("1", "R1", "2010", "P2", RO_E)] ≈ (2.5 * 1.0 + 2.0 * 2.0) * 2.0 rtol = 1e-14
    @test n[("2", "R1", "2010", "P2", RO_E)] ≈ (2.5 * 0.5 - 2.0 * 0.125) * 2.0 rtol = 1e-14
    @test length(n) == 3                                   # the past P1 has no OBJ_DIVIV: PASTSUM 0 (L87)
    @test ro_vals(st, "REG_WOBJ")[("R1", "FIXX", RO_E)] ≈ n[("2", "R1", "2010", "P2", RO_E)] rtol = 1e-14   # L112
    # L113-115: the state keeps these (the investment pair of L76-77 is overwritten)
    @test disp[2].line == "L115"
    @test disp[2].OBJVAL_1 ≈ sum(values(n)) rtol = 1e-14
    @test ro_scalar(st, "OBJVAL_1") == disp[2].OBJVAL_1 && ro_scalar(st, "OBJVAL_2") == 44.0

    # %CAPWD%, and the surveillance costs of L97
    st = ROH.base(["OBJ_WD" => (["REG", "CUR", "ALLYEAR", "AGE", "ALLYEAR"], Dict(("R1", RO_E, "2010", "2", "2010") => 2.0, ("R1", RO_E, "2010", "2", "2011") => 0.5)),
                   "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P2", "2020", "2011")]),
                   "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P2", RO_E, "2020") => 11.0))])
    rpt_obj!(st; ro_std(capwd=true)...)
    n = ro_vals(st, "RTP_NPV")
    @test n[("1", "R1", "2010", "P2", RO_E)] ≈ (2.5 * 2.0 * 1.0 + 2.0 * 0.5 * 2.0) * 2.0 + 0.9 * 11.0 * 2.0 rtol = 1e-14
    @test !haskey(n, ("1", "R1", "2010", "P1", RO_E))      # no OBJ_WD entry: 0

    # the shaped branch for RTP_ISHPR (L93-96, L104-110): P2, life 3; the years of KTYAGE for ll 2010 and 2011
    shp = ["RTP_ISHPR" => (["REG", "ALLYEAR", "PRC"], [("R1", "2010", "P2")]),
           # (ll, y, y_eoh, age); the member with y_eoh 2000 is not in Y_EOH
           "KTYAGE" => (["LL", "YEAR", "LL", "AGE"], [("2010", "2010", "2010", "1"), ("2010", "2010", "2011", "2"), ("2010", "2010", "2000", "1"),
                                                      ("2011", "2020", "2020", "1"), ("2011", "2020", "2009", "3")]),
           "OPYEAR" => (["AGE", "LIFE"], [("3", "1"), ("3", "2")]),          # OPYEAR(LIFE,AGE): life 3 with ages 1 and 2
           "NCAP_CPX" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 1.0)),
           "RTP_CPX" => (["R", "ALLYEAR", "P", "LL"], Dict(("R1", "2010", "P2", "2020") => 0.5)),
           "RTP_SHAPE" => (["R", "ALLYEAR", "P", "J", "J", "J"], [("R1", "2010", "P2", "1", "2", "3"), ("R1", "2010", "P2", "3", "2", "3")]),
           "SHAPE" => (["J", "AGE"], Dict(("2", "1") => 1.5, ("2", "2") => 2.0)),
           "MULTI" => (["J", "ALLYEAR"], Dict(("3", "2010") => 1.0, ("3", "2011") => 2.0, ("3", "2020") => 4.0))]
    st = ROH.base(shp)
    rpt_obj!(st; ro_std()...)
    n = ro_vals(st, "RTP_NPV")
    # k 2010 (ll 2010): ages 1 (y_eoh 2010) and 2 (y_eoh 2011); k 2011 (ll 2011): age 1 (y_eoh 2020), with RTP_CPX 0.5
    # FOM shape class '1': 1 + (SHAPE(2,age)*MULTI(3,y_eoh) - 1)
    fom = 1.0 * (1.0 * (1.5 * 1.0) + 0.9 * (2.0 * 2.0)) + 2.0 * (0.6 * 1.5 * (1.5 * 4.0))
    @test n[("1", "R1", "2010", "P2", RO_E)] ≈ 2.0 * fom rtol = 1e-14
    # taxes (class '2', no shape: factor 1) less subsidies (class '3', shaped)
    tx = 0.5 * (1.0 + 0.9) - 0.125 * (0.6 * 1.5 * (1.5 * 4.0))
    @test n[("2", "R1", "2010", "P2", RO_E)] ≈ 2.0 * tx rtol = 1e-14
    @test n[("1", "R1", "2010", "P1", RO_E)] ≈ 18.0 rtol = 1e-14            # P1 is not in RTP_ISHPR
end

@testset "rpt_obj.rpt L15, L80-81, L117, L127: RPT_OPT('OBJ','1') and the costs by process" begin
    hurdle = ["NCAP_DRATE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.10)),
              "NCAP_ELIFE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 20.0)),
              "OBJ_RFR" => (["REG", "ALLYEAR", "CUR"], Dict(("R1", "2010", RO_E) => 0.05)),
              "RPT_OPT" => (["ITEM", "J"], Dict(("OBJ", "1") => 1.0))]
    crf = max(0.0, 1 - ((1 - 1.10^-20) / (1 - 1.05^-20)) / (0.10 / 0.05 * (1.10 / 1.05)^-1.0))
    st = ROH.base(hurdle)
    rpt_obj!(st; ro_std()...)
    o, n, c = ro_vals(st, "RTP_OBJ"), ro_vals(st, "RTP_NPV"), ro_vals(st, "CST_PVP")
    @test ro_keys(st, "SYSINV") == Set([("INV",), ("INV+",)])                                  # L80
    p2 = o[("1", "R1", "2010", "P2", RO_E)] + o[("2", "R1", "2010", "P2", RO_E)]
    @test c[("INV", "R1", "P2")] ≈ p2 * (1 - crf) rtol = 1e-13                                # ABS(SYSONE 1 - COEF_CRF)
    @test c[("INV+", "R1", "P2")] ≈ p2 * crf rtol = 1e-13                                     # SYSONE 0
    @test c[("INV", "R1", "P1")] ≈ 200.0 + 225.0 rtol = 1e-14                                 # both vintages; no share
    @test !haskey(c, ("INV+", "R1", "P1"))
    @test c[("FIX", "R1", "P2")] ≈ n[("1", "R1", "2010", "P2", RO_E)] + n[("2", "R1", "2010", "P2", RO_E)] rtol = 1e-14   # L117
    @test c[("FIX", "R1", "P1")] ≈ 18.0 rtol = 1e-14
    @test ro_keys(st, "UNCD1") == Set([("1",)])                                                # L127: MY_F + ACL
    @test isempty(ro_keys(st, "TRACKP"))                                                       # L118
    # L127 with ACL alone
    st = ROH.base(["ACL" => (String[], Dict(() => 2005.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_keys(st, "UNCD1") == Set([("1",)]) && isempty(ro_vals(st, "CST_PVP"))
    # labels in another case, and %SYSPREFIX% (L27, %4 of L80 and L117)
    st = ROH.base(vcat(hurdle, ["RPT_OPT" => (["ITEM", "J"], Dict(("obj", "1") => 1.0)),
                                "SYSUC" => (["*"], [("XInv",), ("XINV+",), ("XINVX+",), ("XFIX",), ("XInstCap",), ("XLUMPINV",), ("XLUMPIX",)]),
                                "SYSUCMAP" => (["SYSUC", "*"], [("XInv", "INV"), ("XINV+", "INV+"), ("XINVX+", "INVX+"), ("XFIX", "FIX")]),
                                "SUCMAP" => (["J", "SYSUC"], [("2", "XLUMPINV"), ("2", "XINV+"), ("1", "XLUMPIX"), ("1", "XINVX+")]),
                                "SYSONE" => (["SYSUC"], Dict(("XInv",) => 1.0)), "SYSINV" => (["SYSUC"], [("XInv",)])]))
    rpt_obj!(st; ro_std(sysprefix="X")...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "XInstCap")] == 8.0
    @test ro_keys(st, "SYSINV") == Set([("XInv",), ("XINV+",)])
    @test haskey(ro_vals(st, "CST_PVP"), ("XFIX", "R1", "P2")) && haskey(ro_vals(st, "CST_PVP"), ("XINV+", "R1", "P2"))
end

@testset "rpt_obj.rpt L66-72: early retirements (VNRET defined)" begin
    ret = ["RVPRL" => (["R", "YEAR", "P"], Dict(("R1", "0", "P2") => 5.0, ("R1", "2010", "P2") => 10.0)),
           "NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.1, ("R1", "2010", "P1") => 0.1)),
           "VAR_SCAP" => (:var, ["R", "ALLYEAR", "LL", "P"], Dict(("R1", "2010", "2020", "P2") => 1.0)),
           "OBJSCC" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2010", "P2", RO_E) => 6.0)),
           "OBJ_DCEOH" => (["REG", "CUR"], Dict(("R1", RO_E) => 0.5)),
           "OBJ_SUMS" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P2")]),
           "PRC_RCAP" => (["REG", "PRC"], [("R1", "P2")]),
           "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2010", "P1", RO_E) => 10.0)),   # an entry from before
           "RP_RTF" => (["R", "P"], ROH.none(2))]
    st0 = ROH.base()
    rpt_obj!(st0; ro_std()...)
    o0 = ro_vals(st0, "RTP_OBJ")
    a1, a2 = o0[("1", "R1", "2010", "P2", RO_E)], o0[("2", "R1", "2010", "P2", RO_E)]
    st = ROH.base(ret)
    rpt_obj!(st; ro_std(vnret=true)...)
    # L67: P2 has NCAP_FDR and both RVPRL entries: VAR_SCAP.L(R1,2010,'0',P2) = RTP_CAPVL 4; P1 has no RVPRL
    l = rpt_level(st, "VAR_SCAP").values
    @test l[("R1", "2010", "0", "P2")] == 4.0 && l[("R1", "2010", "2020", "P2")] == 1.0 && length(l) == 2
    # L68: OBJSCC 6 * OBJ_DCEOH 0.5 * (RTP_CAPVL 4 - VAR_SCAP.L 4) = 0: no record; P1's old entry stays
    @test ro_vals(st, "PAR_OBJCAP") == Dict(("R1", "2010", "P1", RO_E) => 10.0)
    # L69 runs for every entry of PAR_OBJCAP: P1 has no RTP_OBJ('2'), so RTP_OBJ('1') gains all 10; L70 needs '2' above 0
    o = ro_vals(st, "RTP_OBJ")
    @test o[("1", "R1", "2010", "P1", RO_E)] == 210.0 && !haskey(o, ("2", "R1", "2010", "P1", RO_E))
    @test o[("1", "R1", "2010", "P2", RO_E)] == a1
    # L71: RTP_ISHPR gains the RTP of PRC_RCAP
    @test ro_keys(st, "RTP_ISHPR") == Set([("R1", "2010", "P2")])
    # without NCAP_FDR nothing is retired at L67: PAR_OBJCAP = 6 * 0.5 * 4 = 12, shared by L69 and L70
    st = ROH.base(vcat(ret, ["NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], ROH.none(3)), "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], ROH.none(4))]))
    rpt_obj!(st; ro_std(vnret=true)...)
    o = ro_vals(st, "RTP_OBJ")
    @test ro_vals(st, "PAR_OBJCAP") == Dict(("R1", "2010", "P2", RO_E) => 12.0)
    b1 = a1 + 12.0 * (1 - 1 / (1 + a1 / a2))                                      # L69
    @test o[("1", "R1", "2010", "P2", RO_E)] ≈ b1 rtol = 1e-14
    @test o[("2", "R1", "2010", "P2", RO_E)] ≈ a2 + 12.0 / (1 + b1 / a2) rtol = 1e-14   # L70 reads the new '1'
    @test !("VAR_SCAP" in st.written)
    # L72: the factor of the shaped fixed costs, 1 - VAR_SCAP.L(r,v,y,p)/PASTSUM/OBJ_DIVIV for PRC_RCAP
    shp = ["KTYAGE" => (["LL", "YEAR", "LL", "AGE"], [("2010", "2010", "2010", "1"), ("2011", "2020", "2020", "1")]),
           "OPYEAR" => (["AGE", "LIFE"], [("3", "1")]),
           "NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], ROH.none(3))]
    st = ROH.base(vcat(ret, shp))
    rpt_obj!(st; ro_std(vnret=true)...)
    # PASTSUM 2, OBJ_DIVIV 2; y 2010: no retirement; y 2020: 1 - 1/2/2
    @test ro_vals(st, "RTP_NPV")[("1", "R1", "2010", "P2", RO_E)] ≈ 2.0 * (1.0 * 1.0 * 1.0 + 2.0 * 0.6 * 0.75) rtol = 1e-14
end

@testset "rpt_obj.rpt L17-18, L37 and the include's arguments: STAGES, ETL, the SOW index" begin
    stc = ["SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], [("1", "2010", "1"), ("2", "2010", "2")]),
           "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", "2010", "P2", "1") => 0.5, ("R1", "2010", "P2", "2") => 9.0)),
           "RPT_OPT" => (["ITEM", "J"], Dict(("OBJ", "1") => 1.0)),
           "SCAP_NEW" => (["ALLSOW", "R", "ALLYEAR", "P", "T", "SYSUC"], ROH.none(6)),
           "SREG_WOBJ" => (["ALLSOW", "REG", "ITEM", "CUR"], ROH.none(4)), "SCST_PVP" => (["ALLSOW", "SYSUC", "R", "P"], ROH.none(4)),
           "VAS_OBJ" => (:var, ["R", "OBV", "CUR", "ALLSOW"], Dict(("R1", "OBJINV", RO_E, "1") => 70.0, ("R1", "OBJSAL", RO_E, "1") => 3.0,
                                                                 ("R1", "OBJFIX", RO_E, "1") => 4.0, ("R1", "OBJINV", RO_E, "2") => 1000.0))]
    st = ROH.base(stc)
    disp = Any[]
    rpt_obj!(st; ro_std(stages=true)..., prefix="S", index2="1", index3="1", sow=["1"], var="VAS", display=disp)   # rptmain.stc L85: S SOW, ,SOW
    # %SIC%: the cost of P2 times 1 + PASTSUM, PASTSUM = OBJ_SIC of the SW_TSW entries of the loop's SOW (0.5); the taxes not
    cap = ro_vals(st, "SCAP_NEW")
    @test cap[("1", "R1", "2010", "P2", "2010", "INSTCAP")] == 8.0
    @test cap[("1", "R1", "2010", "P2", "2010", "LUMPINV")] ≈ 30.0 * 1.5 * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test cap[("1", "R1", "2010", "P2", "2010", "LUMPIX")] ≈ 2.0 * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test isempty(ro_vals(st, "CAP_NEW"))
    o = ro_vals(st, "RTP_OBJ")
    @test o[("1", "R1", "2010", "P2", RO_E)] ≈ (10.0 + 0.9 * 0.75 * 20.0) * 4.0 * 1.5 * 1.1 / 2.0 rtol = 1e-14
    @test o[("2", "R1", "2010", "P2", RO_E)] ≈ (3.0 - 0.9 * 0.75) * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test o[("1", "R1", "2010", "P1", RO_E)] == 200.0                                       # no OBJ_SIC: factor 1
    @test haskey(ro_vals(st, "SREG_WOBJ"), ("1", "R1", "INVX", RO_E)) && !haskey(ro_vals(st, "REG_WOBJ"), ("R1", "INVX", RO_E))
    # MY_F = EPS$MY_F (G117): true at L80, not above 0 at L81 and L117, a member at L127
    r = rpt_records(st, "MY_F")
    @test length(r.keys) == 1 && r.special["value"][1] == TIMES.Reference.SV_EPS
    @test ro_keys(st, "SYSINV") == Set([("INV",), ("INV+",)])
    @test isempty(ro_vals(st, "SCST_PVP")) && ro_keys(st, "UNCD1") == Set([("1",)])
    # %VAR%_OBJ.L(R,OBV,CUR,SOW) at L114; %1 is S: no display
    @test ro_scalar(st, "OBJVAL_2") == 4.0 && isempty(disp)

    # %ETL%: VAR_IC.L * COR_SALVI for a process of SEG joins both lump sums (L37)
    etl = ["VAR_IC" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P2") => 100.0, ("R1", "2010", "P1") => 100.0)),
           "SEG" => (["REG", "PRC"], [("R1", "P2")])]
    st = ROH.base(etl)
    rpt_obj!(st; ro_std(etl=true)...)
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ 100.0 * 1.1 + 30.0 * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test cap[("R1", "2010", "P2", "2010", "LUMPIX")] ≈ 100.0 * 1.1 + 2.0 * 4.0 * 1.1 / 2.0 rtol = 1e-14
    @test cap[("R1", "2010", "P1", "2020", "LUMPINV")] == 200.0                              # not in SEG
end

@testset "rpt_obj.rpt: %2 and %3 are separate arguments (the callers of rptlite.rpt and rpt_obj.rpt)" begin
    hurdle = ["NCAP_DRATE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.10)),
              "NCAP_ELIFE" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 20.0)),
              "OBJ_RFR" => (["REG", "ALLYEAR", "CUR"], Dict(("R1", "2010", RO_E) => 0.05)),
              "RPT_OPT" => (["ITEM", "J"], Dict(("OBJ", "1") => 1.0))]
    sdecl = ["SCAP_NEW" => (["ALLSOW", "R", "ALLYEAR", "P", "T", "SYSUC"], ROH.none(6)),
             "SREG_WOBJ" => (["ALLSOW", "REG", "ITEM", "CUR"], ROH.none(4)), "SCST_PVP" => (["ALLSOW", "SYSUC", "R", "P"], ROH.none(4))]
    # a standard run whose run file has `$SET SOLVEDA 1`: rptlite.rpt L10 does not shift, rpt_obj.rpt gets
    # %1 = S, %2 = '1', and an empty %3 (%SOW%): the S parameters with '1' first, VAR_OBJ.L(R,OBV,CUR), no display
    st0 = ROH.base(hurdle)
    d0 = Any[]
    rpt_obj!(st0; ro_std()..., display=d0)
    st = ROH.base(vcat(hurdle, sdecl))
    disp = Any[]
    rpt_obj!(st; ro_std()..., prefix="S", index2="1", display=disp)
    @test ro_vals(st, "SCAP_NEW") == Dict(("1", k...) => v for (k, v) in ro_vals(st0, "CAP_NEW"))
    @test ro_vals(st, "SCST_PVP") == Dict(("1", k...) => v for (k, v) in ro_vals(st0, "CST_PVP"))
    @test !isempty(ro_vals(st, "SCST_PVP")) && isempty(ro_vals(st, "CAP_NEW")) && isempty(ro_vals(st, "CST_PVP"))
    w0 = ro_vals(st0, "REG_WOBJ")
    @test ro_vals(st, "SREG_WOBJ") == Dict(("1", "R1", u, RO_E) => w0[("R1", u, RO_E)] for u in ("INVX", "FIXX"))
    @test ro_vals(st, "REG_WOBJ") == Dict(("R1", "VAR", RO_E) => 7.0)
    @test isempty(disp) && length(d0) == 2                               # L78, L115: `$IF NOT %1==S`
    @test ro_scalar(st, "OBJVAL_2") == 44.0 == d0[2].OBJVAL_2            # L114 reads VAR_OBJ.L(R,OBV,CUR): no SOW index
    @test ro_scalar(st, "OBJVAL_1") == d0[2].OBJVAL_1
    # with %3 given and a variable that has no SOW index nothing is found: the two are not one argument
    st = ROH.base(vcat(hurdle, sdecl))
    rpt_obj!(st; ro_std()..., prefix="S", index2="1", index3="1")
    @test ro_scalar(st, "OBJVAL_2") == 0.0 && isempty(ro_vals(st, "OBJVAL_2"))

    # L43: `%1CAP_NEW(%2R,T,P,TT,%P1%)` is read under %2 only: an INSTCAP record another SOW left (here at another
    # commissioning year) gives no record under '1', and stays as it was
    other = ("9", "R1", "2010", "P2", "2020", "INSTCAP")
    st = ROH.base(vcat(hurdle, ["SCAP_NEW" => (["ALLSOW", "R", "ALLYEAR", "P", "T", "SYSUC"], Dict(other => 5.0))], sdecl[2:3]))
    rpt_obj!(st; ro_std()..., prefix="S", index2="1")
    cap = ro_vals(st, "SCAP_NEW")
    @test Dict(k => v for (k, v) in cap if k[1] == "1") == Dict(("1", k...) => v for (k, v) in ro_vals(st0, "CAP_NEW"))
    @test Dict(k => v for (k, v) in cap if k[1] != "1") == Dict(other => 5.0)

    # %4 apart from %SYSPREFIX% (rptmain.tm L38 passes '' as %4): L27 reads %SYSPREFIX%, L80 and L117 read %4
    st = ROH.base(vcat(hurdle, ["SYSUC" => (["*"], [("INV",), ("INV+",), ("FIX",), ("XINSTCAP",), ("XLUMPINV",), ("XLUMPIX",)]),
                                "SYSUCMAP" => (["SYSUC", "*"], [("INV", "INV"), ("INV+", "INV+"), ("FIX", "FIX")]),
                                "SUCMAP" => (["J", "SYSUC"], [("2", "XLUMPINV"), ("1", "XLUMPIX")])]))
    rpt_obj!(st; ro_std(sysprefix="X", label_prefix="")...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "XINSTCAP")] == 8.0
    @test ro_keys(st, "SYSINV") == Set([("INV",), ("INV+",)])
    @test haskey(ro_vals(st, "CST_PVP"), ("FIX", "R1", "P2"))
end

@testset "rpt_obj.rpt L18: the members of the set SOW, by caller" begin
    # PASTSUM(NCAP_YES(R,T,P)) = SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW)). The expected PASTSUM values (`past`) are
    # GAMS-run: a GAMS 54.6.1 program with this statement, the data below and the callers' assignments to SOW. The
    # lump sum of P2, 30 * (1 + PASTSUM) * 4 * 1.1 / 2 (L36-41), shows the factor; PASTSUM itself is cleared (L118).
    sdecl = ["SCAP_NEW" => (["ALLSOW", "R", "ALLYEAR", "P", "T", "SYSUC"], ROH.none(6)),
             "SREG_WOBJ" => (["ALLSOW", "REG", "ITEM", "CUR"], ROH.none(4)), "SCST_PVP" => (["ALLSOW", "SYSUC", "R", "P"], ROH.none(4))]
    tsw(k) = "SW_TSW" => (["ALLSOW", "ALLYEAR", "ALLSOW"], k)
    osic(d) = "OBJ_SIC" => (["R", "ALLYEAR", "P", "ALLSOW"], Dict(("R1", t, "P2", w) => x for ((t, w), x) in d))
    function lumpinv(data, sow; index2="1")
        st = ROH.base(vcat(data, sdecl))
        rpt_obj!(st; ro_std(stages=true)..., prefix="S", index2, sow)
        @test ro_scalar(st, "OBJVAL_2") == 44.0                            # %3 empty: VAR_OBJ.L(R,OBV,CUR)
        return ro_vals(st, "SCAP_NEW")[(index2, "R1", "2010", "P2", "2010", "LUMPINV")]
    end
    lump(past) = 30.0 * (1.0 + past) * 4.0 * 1.1 / 2.0
    # two SOWs, each its own unique SOW in 2010
    two = [tsw([("1", "2010", "1"), ("2", "2010", "2")]), osic([("2010", "1") => 0.5, ("2010", "2") => 9.0])]
    # three SOWs; SOWs 1 and 2 share the unique SOW 1 in 2010, each is its own in 2020: the 2020 entries of SW_TSW
    # and OBJ_SIC stay out of the sum for 2010
    three = [tsw([("1", "2010", "1"), ("2", "2010", "1"), ("3", "2010", "3"), ("1", "2020", "1"), ("2", "2020", "2"), ("3", "2020", "3")]),
             osic([("2010", "1") => 0.5, ("2010", "3") => 0.25, ("2020", "1") => 1.0, ("2020", "2") => 9.0, ("2020", "3") => 0.125])]
    for (what, data, index2, sow, past) in (
            ("rptmain.stc L123: L122 SOW(W)=AUXSOW(W), AUXSOW /1/, SOW 1 and 2 before", two, "1", ["1"], 0.5),
            ("a loop over SOW (rptmain.stc L33) at 1", two, "1", ["1"], 0.5),
            ("a loop over SOW (rptmain.stc L33) at 2", two, "2", ["2"], 9.0),
            ("no loop, SOW holds both", two, "1", ["1", "2"], 9.5),
            ("no loop, SOW is empty", two, "1", String[], 0.0),
            ("rptmain.stc L123: AUXSOW 1 and 3, SOW 1 to 3 before", three, "1", ["1", "3"], 0.75),
            ("rptmain.stc L123: AUXSOW 1, SOW 1 to 3 before", three, "1", ["1"], 0.5),
            ("no loop, SOW holds all three", three, "1", ["1", "2", "3"], 1.25),
            ("solve.stc L49 and L82, ALLSOW 1: SW_TSW(WW,2010,'1') holds 1 and 2", three, "1", ["1", "2"], 1.0),   # 0.5 twice
            ("solve.stc L49 and L82, ALLSOW 3", three, "3", ["3"], 0.25),
            ("solve.stc L125: L117 SOW is ALLSOW alone, 2", three, "2", ["2"], 0.5))
        @testset "$what" begin
            @test lumpinv(data, sow; index2) ≈ lump(past) rtol = 1e-14
            @test lumpinv(data, Set(sow); index2) ≈ lump(past) rtol = 1e-14
        end
    end
    # `nothing`: no stages, L17-18 are not compiled (`$IFI`): factor 1, and `sow` is not read
    for sow in (nothing, ["1", "3"])
        st = ROH.base(three)
        rpt_obj!(st; ro_std()..., sow)
        @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(0.0) rtol = 1e-14
    end
    # with stages the members are needed, and one label is given as a collection too
    @test_throws TypeError lumpinv(three, nothing)
    @test_throws TypeError lumpinv(three, "1")
end

@testset "rpt_obj.rpt: single conditions, one row each" begin
    E = RO_E
    opt(d) = "RPT_OPT" => (["ITEM", "J"], d)
    lump(s) = s * 4.0 * 1.1 / 2.0
    # L15: ROUND, not a truncation; a tie goes away from zero (G117)
    for (x, m) in ((0.6, 1.0), (0.5, 1.0), (2.5, 3.0), (1.5, 2.0))
        st = ROH.base([opt(Dict(("OBJ", "1") => x))])
        rpt_obj!(st; ro_std()...)
        @test ro_scalar(st, "MY_F") == m
    end
    st = ROH.base([opt(Dict(("OBJ", "1") => 0.4))])
    rpt_obj!(st; ro_std()...)
    @test isempty(ro_vals(st, "MY_F"))
    # L14: above Z, not equal to it. Z = 16/8 = 2: P1's 2 is out
    st = ROH.base([opt(Dict(("NCAP", "9") => 16.0, ("CAP", "9") => 1.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_keys(st, "NCAP_YES") == Set([("R1", "2000", "P1"), ("R1", "2010", "P2")])
    # L29: `$PRC_CAP(R,P)`: P1 is not a capacity process, no COEF_RTP and no INSTCAP for it
    st = ROH.base(["PRC_CAP" => (["REG", "PRC"], [("R1", "P2")])])
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    @test !haskey(cap, ("R1", "2010", "P1", "2020", "INSTCAP")) && cap[("R1", "2010", "P2", "2010", "INSTCAP")] == 8.0
    # L30: `$F`: without RPT_OPT('NCAP','7') a past investment of a period year does not join
    pasti = "NCAP_PASTI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 3.0, ("R1", "2009", "P2") => 6.0))
    st = ROH.base([pasti])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "INSTCAP")] == 8.0
    # L30: PERIODYR(T,Y_EOH): a year of the period that is not in Y_EOH (2000) does not join either
    st = ROH.base([opt(Dict(("NCAP", "7") => 1.0)),
                   "NCAP_PASTI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 3.0, ("R1", "2000", "P2") => 6.0)),
                   "PERIODYR" => (["ALLYEAR", "ALLYEAR"], [("2010", "2009"), ("2010", "2010"), ("2010", "2011"), ("2020", "2020"), ("2010", "2000")])])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "INSTCAP")] == 8.0
    # L31 is `$=`: with no COEF_RTP (P1 has no new capacity) an INSTCAP record from before stays
    st = ROH.base(["VAR_NCAP" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P2") => 4.0)),
                   "CAP_NEW" => (["R", "ALLYEAR", "P", "T", "SYSUC"], Dict(("R1", "2010", "P1", "2020", "INSTCAP") => 77.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P1", "2020", "INSTCAP")] == 77.0
    # L32 is `=`: a product of 0 (no COEF_RPTI) removes the record from before
    st = ROH.base(["COEF_RPTI" => (["R", "ALLYEAR", "P"], Dict(("R1", "2000", "P1") => 1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2020", "P1") => 1.0)),
                   "CAP_NEW" => (["R", "ALLYEAR", "P", "T", "SYSUC"], Dict(("R1", "2010", "P2", "2010", "INSTCAP") => 77.0))])
    rpt_obj!(st; ro_std()...)
    @test !haskey(ro_vals(st, "CAP_NEW"), ("R1", "2010", "P2", "2010", "INSTCAP"))
    # L36, `NCAP_YES(R,T(V),P)`, the T side: the lump sum is not computed for the past vintage 2000. With COEF_ILED
    # and an OBJ_DIVI below 0 there, L41's LOG would stop; it is not reached
    st = ROH.base(["COEF_ILED" => (["R", "ALLYEAR", "P"], Dict(("R1", "2000", "P1") => 1.0)),
                   "OBJ_DIVI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => -1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2010", "P2") => 2.0))])
    @test rpt_obj!(st; ro_std()...) === st
    # L36, the V side: a milestone year that is not a vintage year (2020 out of MODLYEAR) gets INSTCAP (L29, L32
    # are over RTP(R,T,P)) and no lump sum
    st = ROH.base(["MODLYEAR" => (["ALLYEAR"], [("2000",), ("2010",)]),
                   "VAR_NCAP" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 4.0, ("R1", "2020", "P1") => 1.0)),
                   "OBJ_ICUR" => (["REG", "ALLYEAR", "P", "CUR"], [("R1", "2000", "P1", E), ("R1", "2010", "P1", E), ("R1", "2010", "P2", E), ("R1", "2020", "P1", E)]),
                   "OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"],
                                   [("R1", "2000", "P1", "1", "2000", "1"), ("R1", "2010", "P1", "1", "2010", "1"), ("R1", "2010", "P2", "1", "2010", "2"),
                                    ("R1", "2020", "P1", "1", "2020", "1")]),
                   "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"],
                                  [("2000", "1", "2000", "2000"), ("2010", "1", "2010", "2010"), ("2010", "2", "2010", "2010"), ("2010", "2", "2011", "2011"),
                                   ("2020", "1", "2020", "2020")]),
                   "OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2000") => 50.0, ("R1", "P1", E, "2010") => 100.0, ("R1", "P1", E, "2020") => 10.0,
                                                                 ("R1", "P2", E, "2010") => 10.0, ("R1", "P2", E, "2011") => 20.0)),
                   "COR_SALVI" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2000", "P1", E) => 1.0, ("R1", "2010", "P1", E) => 1.0, ("R1", "2020", "P1", E) => 1.0, ("R1", "2010", "P2", E) => 1.1)),
                   "OBJ_DIVI" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2000", "P1") => 1.0, ("R1", "2010", "P1") => 1.0, ("R1", "2020", "P1") => 1.0, ("R1", "2010", "P2") => 2.0))])
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    @test cap[("R1", "2020", "P1", "2020", "INSTCAP")] == 1.0 && !haskey(cap, ("R1", "2020", "P1", "2020", "LUMPINV"))
    @test !haskey(ro_vals(st, "RTP_OBJ"), ("1", "R1", "2020", "P1", E))                    # L50: NCAP_YES(R,V,P)
    # L53: `VAR_NCAP.L(R,V,P)$T(V)`: a level at the past vintage 2000 does not count, OBJ_PASTI does
    st = ROH.base(["VAR_NCAP" => (:var, ["R", "ALLYEAR", "P"], Dict(("R1", "2000", "P1") => 5.0, ("R1", "2010", "P1") => 2.0, ("R1", "2010", "P2") => 4.0))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "RTP_OBJ")[("1", "R1", "2000", "P1", E)] == 225.0
    # L38: INVSPRED(K_EOH,JOT,Y,K): a member whose year is not in Y ("0") is out of the lump sum, and one whose
    # last year is not in K ("0", with a cost of 1000) is out everywhere. L52's INVSPRED(K_EOH,JOT,YEAR,K) takes
    # the first: 0.9 * (1 - 0) * 20 more
    st0 = ROH.base()
    rpt_obj!(st0; ro_std()...)
    st = ROH.base(["INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"],
                                  [("2000", "1", "2000", "2000"), ("2010", "1", "2010", "2010"), ("2010", "2", "2010", "2010"), ("2010", "2", "2011", "2011"),
                                   ("2010", "2", "0", "2011"), ("2010", "2", "2011", "0")]),
                   "OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2000") => 50.0, ("R1", "P1", E, "2010") => 100.0,
                                                                 ("R1", "P2", E, "2010") => 10.0, ("R1", "P2", E, "2011") => 20.0, ("R1", "P2", E, "0") => 1000.0)),
                   "OBJ_DISC" => (["R", "ALLYEAR", "CUR"], Dict(("R1", "0", E) => 1.0, ("R1", "2000", E) => 1.5, ("R1", "2009", E) => 1.05, ("R1", "2010", E) => 1.0,
                                                               ("R1", "2011", E) => 0.9, ("R1", "2020", E) => 0.6))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P2", "2010", "LUMPINV")] ≈ lump(30.0) rtol = 1e-14
    @test ro_vals(st, "RTP_OBJ")[("1", "R1", "2010", "P2", E)] ≈ ro_vals(st0, "RTP_OBJ")[("1", "R1", "2010", "P2", E)] + 0.9 * 20.0 * 4.0 * 1.1 / 2.0 rtol = 1e-14
    # OBJ_SUMII's K_EOH, OBJ_SUMIII's K and Y, OBJ_SUMIVS's K and Y: a member with "0" there is out
    st = ROH.base(["OBJ_SUMII" => (["R", "ALLYEAR", "P", "AGE", "ALLYEAR", "AGE"],
                                   [("R1", "2000", "P1", "1", "2000", "1"), ("R1", "2010", "P1", "1", "2010", "1"), ("R1", "2010", "P2", "1", "2010", "2"),
                                    ("R1", "2010", "P1", "1", "0", "1")]),
                   "INVSPRED" => (["ALLYEAR", "AGE", "ALLYEAR", "ALLYEAR"],
                                  [("2000", "1", "2000", "2000"), ("2010", "1", "2010", "2010"), ("2010", "2", "2010", "2010"), ("2010", "2", "2011", "2011"),
                                   ("0", "1", "2010", "2010")]),
                   "OBJ_SUMIII" => (["R", "ALLYEAR", "P", "ALLYEAR", "YEAR", "ALLYEAR"],
                                    [("R1", "2010", "P1", "2011", "0", "2020"), ("R1", "2010", "P1", "2011", "2010", "0")]),
                   "OBJ_DIVIII" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P1") => 4.0)),
                   "COR_SALVD" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2010", "P1", E) => 1.2)),
                   "OB_DCC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "0") => 7.0, ("R1", "P1", E, "2010") => 7.0)),
                   "OBJ_SUMIVS" => (["R", "ALLYEAR", "P", "ALLYEAR", "ALLYEAR"], [("R1", "2010", "P1", "0", "2011"), ("R1", "2010", "P1", "2020", "0")]),
                   "OB_DLC" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "0") => 11.0, ("R1", "P1", E, "2020") => 11.0)),
                   "SALV_INV" => (["REG", "ALLYEAR", "PRC", "ALLYEAR"], Dict(("R1", "2010", "P2", "2011") => 0.25, ("R1", "2010", "P1", "0") => 0.1, ("R1", "2010", "P1", "2020") => 0.1)),
                   "OBJ_DISC" => (["R", "ALLYEAR", "CUR"], Dict(("R1", "0", E) => 1.0, ("R1", "2000", E) => 1.5, ("R1", "2009", E) => 1.05, ("R1", "2010", E) => 1.0,
                                                               ("R1", "2011", E) => 0.9, ("R1", "2020", E) => 0.6))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "RTP_OBJ")[("1", "R1", "2010", "P1", E)] == 200.0
    @test ro_vals(st, "CAP_NEW")[("R1", "2010", "P1", "2020", "LUMPINV")] ≈ 200.0 rtol = 1e-14
    @test ro_vals(st, "RTP_NPV")[("1", "R1", "2010", "P1", E)] ≈ 18.0 rtol = 1e-14
    # L75 and L112 are `=` over every R and CUR: an INVX or FIXX record of a region with no cost goes
    st = ROH.base(["REG" => (["*"], [("R1",), ("R2",)]),
                   "REG_WOBJ" => (["REG", "ITEM", "CUR"], Dict(("R1", "VAR", E) => 7.0, ("R2", "INVX", E) => 5.0, ("R2", "FIXX", E) => 5.0, ("R2", "VAR", E) => 5.0))])
    rpt_obj!(st; ro_std()...)
    w = ro_vals(st, "REG_WOBJ")
    @test !haskey(w, ("R2", "INVX", E)) && !haskey(w, ("R2", "FIXX", E)) && w[("R2", "VAR", E)] == 5.0

    # early retirements
    ret = ["RVPRL" => (["R", "YEAR", "P"], Dict(("R1", "0", "P2") => 5.0, ("R1", "2010", "P2") => 10.0)),
           "NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], Dict(("R1", "2010", "P2") => 0.1)),
           "VAR_SCAP" => (:var, ["R", "ALLYEAR", "LL", "P"], Dict(("R1", "2010", "2020", "P2") => 1.0)),
           "OBJSCC" => (["REG", "ALLYEAR", "PRC", "CUR"], Dict(("R1", "2010", "P2", E) => 6.0)),
           "OBJ_DCEOH" => (["REG", "CUR"], Dict(("R1", E) => 0.5)),
           "OBJ_SUMS" => (["R", "ALLYEAR", "P"], [("R1", "2010", "P2")]),
           "PRC_RCAP" => (["REG", "PRC"], [("R1", "P2")])]
    # L67 needs both RVPRL(R,'0',P) and RVPRL(R,T,P)
    for rv in (Dict(("R1", "0", "P2") => 5.0), Dict(("R1", "2010", "P2") => 10.0))
        st = ROH.base(vcat(ret, ["RVPRL" => (["R", "YEAR", "P"], rv)]))
        rpt_obj!(st; ro_std(vnret=true)...)
        @test rpt_level(st, "VAR_SCAP").values == Dict(("R1", "2010", "2020", "P2") => 1.0)
    end
    # L68: `$OBJ_SUMS(R,V,P)`: without it the right-hand side is 0 and the `=` removes the entry from before
    st = ROH.base(vcat(ret, ["NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], ROH.none(3)), "OBJ_SUMS" => (["R", "ALLYEAR", "P"], ROH.noset(3)),
                             "PAR_OBJCAP" => (["R", "ALLYEAR", "P", "CUR"], Dict(("R1", "2010", "P2", E) => 10.0))]))
    rpt_obj!(st; ro_std(vnret=true)...)
    @test isempty(ro_vals(st, "PAR_OBJCAP"))
    # L72: the factor only for a process of PRC_RCAP: P2 shaped (RTP_ISHPR from before), not in PRC_RCAP: factor 1
    shp = ["KTYAGE" => (["LL", "YEAR", "LL", "AGE"], [("2010", "2010", "2010", "1"), ("2011", "2020", "2020", "1")]),
           "OPYEAR" => (["AGE", "LIFE"], [("3", "1")]),
           "NCAP_FDR" => (["REG", "ALLYEAR", "PRC"], ROH.none(3)),
           "RTP_ISHPR" => (["REG", "ALLYEAR", "PRC"], [("R1", "2010", "P2")]), "PRC_RCAP" => (["REG", "PRC"], ROH.noset(2))]
    st = ROH.base(vcat(ret, shp))
    rpt_obj!(st; ro_std(vnret=true)...)
    @test ro_vals(st, "RTP_NPV")[("1", "R1", "2010", "P2", E)] ≈ 2.0 * (1.0 * 1.0 * 1.0 + 2.0 * 0.6 * 1.0) rtol = 1e-14
    # L95: `RTP_CPX(R,V,P,Y)$NCAP_CPX(R,V,P)`: without NCAP_CPX the factor is 1
    st = ROH.base(["RTP_ISHPR" => (["REG", "ALLYEAR", "PRC"], [("R1", "2010", "P2")]),
                   "KTYAGE" => (["LL", "YEAR", "LL", "AGE"], [("2010", "2010", "2010", "1"), ("2011", "2020", "2020", "1")]),
                   "OPYEAR" => (["AGE", "LIFE"], [("3", "1")]),
                   "RTP_CPX" => (["R", "ALLYEAR", "P", "LL"], Dict(("R1", "2010", "P2", "2020") => 0.5))])
    rpt_obj!(st; ro_std()...)
    @test ro_vals(st, "RTP_NPV")[("1", "R1", "2010", "P2", E)] ≈ 2.0 * (1.0 * 1.0 + 2.0 * 0.6) rtol = 1e-14
end

@testset "rpt_obj.rpt L121-125: %TPULSE% for eqobjvar.rpt" begin
    @test rpt_obj_tpulse(obj="MOD", varcost="") == :periodyr
    @test rpt_obj_tpulse(obj="alt", varcost="") == :alt
    @test rpt_obj_tpulse(obj="LIN", varcost="") == :lin
    @test rpt_obj_tpulse(obj="ALT", varcost="lin") == :varcost_lin        # L125 comes last
    @test rpt_obj_tpulse(obj="AUTO", varcost="LIN") == :varcost_lin
end

@testset "rpt_obj.rpt: an EPS cost gives EPS records (GAMS arithmetic, G6)" begin
    # P2's investment cost given as EPS in both years of its spread (a 0.0 entry of the helper is EPS)
    E = RO_E
    st = ROH.base(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2000") => 50.0, ("R1", "P1", E, "2010") => 100.0,
                                                                  ("R1", "P2", E, "2010") => 0.0, ("R1", "P2", E, "2011") => 0.0))])
    rpt_obj!(st; ro_std()...)
    cap = ro_vals(st, "CAP_NEW")
    # L36-44: EPS times the capacity, the salvage correction and the discount factor is EPS; the record stays
    @test haskey(cap, ("R1", "2010", "P2", "2010", "LUMPINV")) && cap[("R1", "2010", "P2", "2010", "LUMPINV")] == 0.0
    recs = rpt_records(st, "CAP_NEW")
    i = findfirst(==(("R1", "2010", "P2", "2010", "LUMPINV")), recs.keys)
    @test recs.special["value"][i] == TIMES.Reference.SV_EPS
    # the taxes and subsidies of P2 are numbers as before
    @test cap[("R1", "2010", "P2", "2010", "LUMPIX")] != 0.0
    # L50-57: RTP_OBJ('1') of P2 is EPS too, and OBJVAL_1 is the sum of the others
    @test get(ro_vals(st, "RTP_OBJ"), ("1", "R1", "2010", "P2", E), nothing) == 0.0
    # an absent cost (no record) leaves no LUMPINV record
    st = ROH.base(["OB_ICOST" => (["R", "P", "CUR", "ALLYEAR"], Dict(("R1", "P1", E, "2000") => 50.0, ("R1", "P1", E, "2010") => 100.0))])
    rpt_obj!(st; ro_std()...)
    @test !haskey(ro_vals(st, "CAP_NEW"), ("R1", "2010", "P2", "2010", "LUMPINV"))
    @test haskey(ro_vals(st, "CAP_NEW"), ("R1", "2010", "P2", "2010", "LUMPIX"))
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    # the compile-time facts of a reference run with plain `$SET` lines (the tests' own reading, for these runs)
    function ro_facts(st)
        val(k) = uppercase(strip(get(st.switches, k, ""), ['\'', '"', ' ']))
        ctst = val("OBJ") in ("ALT", "LIN", "MOD") || val("OBLONG") == "YES"            # initmty.mod L426-430
        # maindrv.mod L71 is a `$SET`: MID_YEAR YES gives 0.5 whatever DISCSHIFT the run file set
        disc = val("MID_YEAR") == "YES" ? 0.5 : haskey(st.switches, "DISCSHIFT") ? parse(Float64, st.switches["DISCSHIFT"]) : 0.0
        # rpt_obj.rpt L37 is `$IF '%ETL%'==YES`, not `$IFI`: exactly YES
        etl = strip(get(st.switches, "ETL", ""), ['\'', '"', ' ']) == "YES"
        return (; discshift=disc, stages=val("STAGES") == "YES", etl, vnret=rpt_has(st, "RP_RTF"), capjd=ctst, capwd=ctst)
    end
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "rpt_obj.rpt on a GAMS reference: $ref" begin
            st = postsolve_state(ref)
            fdir = joinpath(ref, "final")
            disp = Any[]
            rpt_obj!(st; ro_facts(st)..., display=disp)
            # written here and not changed by a later report file: CAP_NEW (L31-44), exact; OBJVAL_1 and OBJVAL_2
            # (L113-114), sums of many terms, at 1e-6
            s = Dict(x.name => x.status for x in layer4(st, fdir; rtol=1e-6).symbols)
            @test s["CAP_NEW"] == :pass
            @test s["OBJVAL_1"] in (:pass, :unchanged)
            @test s["OBJVAL_2"] in (:pass, :unchanged)
            @test Dict(x.name => x.status for x in layer4(st, fdir; rtol=0.0).symbols)["CAP_NEW"] == :pass
            # the two displays (L78 the investments, L115 the fixed costs). The pair of L78 agrees. The pair of L115
            # need not: on a run with early retirements GAMS itself displays two different values.
            @test length(disp) == 2 && disp[1].line == "L78" && disp[2].line == "L115"
            @test isapprox(disp[1].OBJVAL_1, disp[1].OBJVAL_2; rtol=1e-6)
        end
    end
end
