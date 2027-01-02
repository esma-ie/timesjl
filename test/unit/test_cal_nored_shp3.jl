# M1.3 change 88: no shape factor on an emission flow with REDUCE not YES, cal_nored.red L15-19, L27, v4.9.8 (D87).
#
# L15 makes SHP3 local and empty (`$SETLOCAL SHP3 ""`); L18 and L19 set it with `$SET`, which the local name hides
# (G62). So %SHP3% in L27 is empty in every mode of %7. cal_red.red L18-25 uses `$SET` alone and has the factor.
#
# 1. The term alone, on a state by hand. The numbers are those of a small GAMS program (54.6.1, 2 Jan 2027) that
#    includes the two files themselves with the same data: a vintaged process P1 and a process N1 that is not.
# 2. demo12 with the data of the crafted case demo12_ffcx (reference/dd/demo12_ffcx/ffcx.dd), from the input
#    fixture through TIMES.jl's own steps, with REDUCE NO and YES: the cost, the cumulative limit, the balance.
#    Parity with GAMS is the gate's, on the reference of demo12_ffcx.
using Test
import JuMP, TOML
using TIMES: TimesModel, PRESOLVE_STEPS, generate!, cal_nored!, gput!, gset, gvalues, gparam, gv, GNum

const FFCX_P, FFCX_EM, FFCX_SRC = "ELCTNGAS01", "ELCCO2", "ELCGAS"

"The coefficient of the source flow in the emission flow of process `p`, period 2020, vintage 2010 (2020 in mode T)."
function ffcx_term(reduce, mode, p; ffcs=nothing)
    m = TimesModel(joinpath(FIXTURES, "demo12_off_presolve"); reduce=reduce)
    r, t, em, src = "REG1", "2020", FFCX_EM, FFCX_SRC
    v = mode == "T" ? t : "2010"
    gput!(m, "RPC_EMIS", Set([(r, p, em)])); gput!(m, "FS_EMIT", Set([(r, p, em, em, src)]))
    gput!(m, "RPC_ACT", Set{NTuple{3,String}}()); gput!(m, "RPC_FFUNC", Set{NTuple{3,String}}())
    gput!(m, "PRC_VINT", Set([(r, "P1")]))
    gput!(m, "RTPCS_VARF", Set([(r, t, p, src, "ANNUAL")]))
    gput!(m, "RS_FR", Dict((r, "ANNUAL", "ANNUAL") => 1.0)); gput!(m, "RTCS_FR", Dict{NTuple{5,String},Float64}())
    gput!(m, "COEF_PTRAN", Dict((r, v, p, em, src, em, "ANNUAL") => 1.0))
    gput!(m, "RTP_FFCX", Dict((r, v, t, p, em, em) => 0.5))
    ffcs === nothing || gput!(m, "RTP_FFCS", Dict((r, v, p, em, em) => ffcs))
    e = JuMP.AffExpr(0.0)
    cal_nored!(e, m, GNum(1.0), r, v, t, p, em, "ANNUAL"; mode)
    return only(values(e.terms))
end

@testset "the term alone, as in GAMS: P1 is in PRC_VINT, N1 is not" begin
    for p in ("P1", "N1"), mode in ("", "V", "T")
        @test ffcx_term(false, mode, p) == 1.0                                # cal_nored.red: SHP3 is empty
        @test ffcx_term(false, mode, p; ffcs=0.25) == 1.0                     # ... with RTP_FFCS DEFINED (L18) too
    end
    @test ffcx_term(true, "", "P1") == 1.5 && ffcx_term(true, "", "N1") == 1.0   # cal_red.red L18-25: $PRC_VINT
    @test ffcx_term(true, "V", "P1") == ffcx_term(true, "V", "N1") == 1.5        # without it
    @test ffcx_term(true, "T", "P1") == ffcx_term(true, "T", "N1") == 1.0        # no RTP_FFCX
    @test ffcx_term(true, "", "P1"; ffcs=0.25) == 1.875 && ffcx_term(true, "T", "P1"; ffcs=0.25) == 1.25
end

"demo12 from its input fixture with the data of reference/dd/demo12_ffcx/ffcx.dd, through TIMES.jl's own steps to the model."
function ffcx_model(reduce)
    pre = reduce ? "demo12_red" : "demo12_off"
    fx = only(f for f in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if f["prefix"] == pre)
    tm = TimesModel(joinpath(FIXTURES, "demo12_off_input"); reduce=reduce, switches=fx["switches"])
    put!(n, N, kv...) = (x = gvalues(tm, n, N); foreach(((k, a),) -> x[k] = a, kv); gput!(tm, n, x))
    r, p, em = "REG1", FFCX_P, FFCX_EM
    put!("FLO_EMIS", 6, (r, "2006", p, FFCX_SRC, em, "ANNUAL") => 60.0)
    put!("FLO_FUNCX", 5, (r, "0", p, em, em) => 3.0, (r, "2006", p, em, em) => 2.0)
    put!("SHAPE", 2, (("2", string(a)) => 1 + 0.02 * (a - 1) for a in 1:50)...)
    put!("ACT_BND", 6, ((r, t, p, "ANNUAL", "LO") => x for (t, x) in ("2015" => 100.0, "2020" => 200.0, "2030" => 200.0, "2050" => 200.0))...)
    put!("FLO_COST", 6, (r, "2005", p, em, "ANNUAL", "MEuro05") => 0.02)
    put!("FLO_CUM", 6, (r, p, em, "2010", "2050", "UP") => 1.0e6)
    emis = Pair{String,Bool}[]
    for (_, n, f) in PRESOLVE_STEPS
        f(tm)
        n in ("init_ext", "pp_prelv", "ppm_ext") && push!(emis, n => (r, p, em) in gset(tm, "RPC_EMIS"))
    end
    generate!(tm)
    return tm, emis
end

"Row `fam(key)` of the model: the coefficients of the variable `var` of the process in REG1, WD, by (vintage, period)."
function ffcx_row(tm, fam, key, var)
    f = JuMP.constraint_object(tm.eqs.families[fam].refs[key]).func
    out = Dict{NTuple{2,String},Float64}()
    for (x, c) in f.terms
        k = match(Regex("^$var\\(REG1,(\\d+),(\\d+),$FFCX_P,.*WD\\)\$"), JuMP.name(x))
        k === nothing || (out[(k[1], k[2])] = c)
    end
    return out
end

@testset "demo12_ffcx with REDUCE $(red ? "YES" : "NO")" for red in (false, true)
    tm, emis = ffcx_model(red)
    # where RPC_EMIS comes from, whatever REDUCE is: init_ext.vda L105 sets it, pp_prelv.vda L88 clears it, ppm_ext.vda L97 sets it
    @test emis == ["init_ext" => true, "pp_prelv" => false, "ppm_ext" => true]
    ffcx = gparam(tm, "RTP_FFCX")
    shape(v, t) = 1 + gv(ffcx, ("REG1", v, t, FFCX_P, FFCX_EM, FFCX_EM)).v
    @test shape("2015", "2030") ≈ 1.4 && shape("2020", "2030") ≈ 1.3 && shape("2030", "2030") ≈ 1.14
    var = red ? "VAR_ACT" : "VAR_FLO"                   # cal_red.red takes the activity for the source flow
    cum = ffcx_row(tm, "EQ_CUMFLO", ("REG1", FFCX_P, FFCX_EM, "2010", "2050"), var)
    obj = ffcx_row(tm, "EQ_OBJVAR", ("REG1", "MEuro05"), var)
    bal = ffcx_row(tm, "EQE_COMBAL", ("REG1", "2030", FFCX_EM, "ANNUAL"), var)
    vs = ["2015", "2020", "2030"]
    eff = red ? Dict("2015" => 0.52, "2020" => 0.55, "2030" => 0.55) : Dict(v => 1.0 for v in vs)
    # the commodity balance has the factor in both (cal_fflo.mod L16-30; cal_red.red)
    @test all(v -> bal[(v, "2030")] ≈ 60 * shape(v, "2030") / eff[v], vs)
    # the cumulative limit (eqcumflo.mod L27): 15 years in the period, over a scale of 10
    @test all(v -> cum[(v, "2030")] ≈ 90 * (red ? shape(v, "2030") : 1) / eff[v], vs)
    if red
        @test !(obj[("2015", "2030")] * eff["2015"] ≈ obj[("2020", "2030")] * eff["2020"])
    else
        # the cost (eqobjvar.mod L70): the same for every vintage
        @test length(Set(cum[(v, "2030")] for v in vs)) == 1
        @test obj[("2015", "2030")] ≈ obj[("2020", "2030")] ≈ obj[("2030", "2030")] && obj[("2030", "2030")] > 0
    end
end
