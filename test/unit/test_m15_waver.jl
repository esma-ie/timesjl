# M1.5 change 13 (1 Jan 2027): the run option WAVER YES, the averages of PRC_RESID and COM_PROJ over the years of
# each period (src/coef/fillwave.jl; prep_ext.vda L63 in src/ext/vda/prep_ext.jl). GAMS: fillwave.gms L8-21;
# coef_ext.vda L12-17; prep_ext.vda L63; init_ext.vda L60, v4.9.8.
#
# Every expected value is worked out by hand from the GAMS statements.
# 1. `fillwave!` on TIMES_Demo demo12's state (CC BY 4.0) with years, weights and data made for it.
# 2. prep_ext.vda L63 in `prc_resid_vda!`, the same way.
# 3. What the pre-solve step keeps of FIL2 and MY_ARRAY (src/model/eqobjinv_prep.jl, eqobjfix_prep.jl).
# 4. The switch, and the crafted case demo12_waver from its DD files.
using Test, TOML
using TIMES: TIMES, TimesModel, InterpState, fillwave!, waver_yes, prc_resid_vda!, gput!, gset, gvalues, gmembers, coef_ext_unported,
             prep_ext_unported, init_ext_vda!, compile_run, write_dump, maindrv_switches, times_demo_dir, PRESOLVE_STEPS,
             prepret_decl!, eqobjinv_prep!, eqobjfix_prep!

const WV_FX = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(@__DIR__, "..", "fixtures", "public_fixtures.toml"))["fixture"]))
const WV_P = "ELCTNGAS01"
# the periods: first and last year, and the number of years
const WV_PER = ["2005" => (2005, 2007), "2010" => (2008, 2012), "2015" => (2013, 2017), "2020" => (2018, 2025),
                "2030" => (2026, 2040), "2050" => (2041, 2052)]
const WV_N = Dict("2005" => 3, "2010" => 5, "2015" => 5, "2020" => 8, "2030" => 15, "2050" => 12)
wv_scalar(x) = Dict{Tuple{},Float64}(() => Float64(x))
wv_sc(tm, n) = get(gvalues(tm, n, 0), (), nothing)          # nothing: a plain 0; 0.0: EPS

"""
demo12's ppm state with the periods above; PERIODYR runs on to 2055 for the last one (ppmain.mod L266), Y_EOH ends at 2052.
OBJ_DISC is 1 in every year and COEF_PVT the number of years, so that an average is the plain one; D is twice
that number, to tell it from COEF_PVT. REG1 and REG2 have the currency MEURO05.
"""
function wv_state(; switches=Dict("WAVER" => "YES"), dm=[2004, 2005, 2010, 2012, 2015, 2020, 2030, 2050])
    tm = TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_ppm"); switches=merge(WV_FX["switches"], switches))
    TIMES.register_uel!(tm.data, "MEURO10")
    T = first.(WV_PER)
    gput!(tm, "MILESTONYR", Set((t,) for t in T))
    gput!(tm, "MIYR_1", Set([("2005",)]))
    gput!(tm, "PERIODYR", Set((t, string(y)) for (t, (a, b)) in WV_PER for y in a:(t == "2050" ? 2055 : b)))
    gput!(tm, "Y_EOH", Set((string(y),) for y in 2004:2052))
    gput!(tm, "DM_YEAR", Set((string(y),) for y in dm))
    gput!(tm, "M", Dict((t,) => parse(Float64, t) for t in T))
    gput!(tm, "D", Dict((t,) => 2.0 * WV_N[t] for t in T))
    gput!(tm, "G_RCUR", Set([("REG1", "MEURO05"), ("REG2", "MEURO05")]))
    gput!(tm, "OBJ_DISC", Dict((r, string(y), c) => 1.0 for r in ("REG1", "REG2") for y in 2000:2060 for c in ("MEURO05", "MEURO10")))
    gput!(tm, "COEF_PVT", Dict((r, t) => Float64(WV_N[t]) for r in ("REG1", "REG2") for t in T))
    for n in ("PRC_RESID", "COM_PROJ")
        gput!(tm, n, Dict{NTuple{3,String},Float64}())
    end
    for n in ("MY_ARRAY", "FIL2")
        gput!(tm, n, Dict{Tuple{String},Float64}())
    end
    for n in ("CNT", "LAST_VAL", "F", "Z", "MY_F", "DONE")
        gput!(tm, n, wv_scalar(77))                         # what is left on entry must not count
    end
    return tm
end
wv_rec(vals, p=WV_P, r="REG1") = Dict((r, string(y), p) => Float64(x) for (y, x) in vals)
wv_get(d, t, p=WV_P, r="REG1") = get(d, (r, string(t), p), nothing)
function wv_run!(tm, d; name="PRC_RESID", ctl="PRC", extrap=0, vda=Dict{NTuple{2,String},Float64}())
    gput!(tm, name, d)
    fillwave!(tm, name, ctl, extrap, vda)
    return gvalues(tm, name, 3)
end

@testset "fillwave.gms: the straight line and the averages" begin
    # 2005 to 2012 rises by 2 a year, 2012 to 2020 falls by 1; nothing after 2020
    tm = wv_state()
    vda = Dict{NTuple{2,String},Float64}()
    x = wv_run!(tm, wv_rec([0 => 7, 2005 => 10, 2012 => 24, 2020 => 16]); vda)
    @test wv_get(x, 2005) ≈ 10                              # the first period: its milestone year alone, not (10+12+14)/3
    @test wv_get(x, 2010) ≈ 20                              # (16+18+20+22+24)/5
    @test wv_get(x, 2015) ≈ 21                              # (23+22+21+20+19)/5
    @test wv_get(x, 2020) ≈ 51 / 8                          # 18+17+16 of 8 years
    @test wv_get(x, 2030) === nothing && wv_get(x, 2050) === nothing
    @test wv_get(x, 0) == 7 && wv_get(x, 2012) == 24         # no periods: as they were
    # L11: VDA_DISC: 1 in the first milestone year, 1/5 and so on in the years of the others, to the end of Y_EOH
    @test vda[("REG1", "2005")] == 1 && !haskey(vda, ("REG1", "2006")) && vda[("REG2", "2008")] ≈ 0.2
    @test vda[("REG1", "2052")] ≈ 1 / 12 && !haskey(vda, ("REG1", "2053")) && length(vda) == 2 * (1 + 45)
    # L12-19: what the pass leaves; FOR ends one step past its end, at CNT 0
    @test wv_sc(tm, "F") == 2012 && wv_sc(tm, "Z") == 2020 && wv_sc(tm, "LAST_VAL") == 24 && wv_sc(tm, "MY_F") == 16
    @test wv_sc(tm, "CNT") === nothing && wv_sc(tm, "DONE") == 2050
    f = gvalues(tm, "FIL2", 1)
    @test Set(keys(f)) == Set((string(y),) for y in vcat(2006:2011, 2013:2019)) && f[("2006",)] ≈ 12 && f[("2019",)] ≈ 17
    @test gvalues(tm, "MY_ARRAY", 1) == Dict(("2005",) => 10.0, ("2012",) => 24.0, ("2020",) => 16.0)
    @test gmembers(tm, "REG_PRC", 2) == Set([("REG1", WV_P)])

    # one value: its own year alone; negative values are averaged too
    x = wv_run!(wv_state(), merge(wv_rec([2010 => 10]), wv_rec([2010 => -4, 2012 => 2], "ELCTNCOA01")))
    @test wv_get(x, 2010) ≈ 2 && wv_get(x, 2005) === nothing
    @test wv_get(x, 2010, "ELCTNCOA01") ≈ (-4 - 1 + 2) / 5
    # L12: REG_%2 holds a process whose only record is at '0' or outside the years of data; L13: FIL2 is cleared for each
    tm = wv_state()
    x = wv_run!(tm, merge(wv_rec([2005 => 10, 2020 => 10], "ELCRNWIN01"), wv_rec([0 => 5]), wv_rec([2009 => 3], "CAPEELC", "REG2")))
    @test gmembers(tm, "REG_PRC", 2) == Set([("REG1", "ELCRNWIN01"), ("REG1", WV_P), ("REG2", "CAPEELC")])
    @test wv_get(x, 2010, "CAPEELC", "REG2") === nothing && wv_get(x, 2009, "CAPEELC", "REG2") == 3
    @test isempty(gvalues(tm, "FIL2", 1)) && isempty(gvalues(tm, "MY_ARRAY", 1))
    @test wv_sc(tm, "Z") === nothing && wv_sc(tm, "MY_F") === nothing && wv_sc(tm, "F") == 2005   # L14 resets Z and MY_F, not F
end

@testset "fillwave.gms L19: after the last value" begin
    # 32 in 2030 down to 12 in 2050: 1 a year
    d = wv_rec([2030 => 32, 2050 => 12], "ELC")
    a = wv_run!(wv_state(), d; name="COM_PROJ", ctl="COM", extrap=0)
    b = wv_run!(wv_state(), d; name="COM_PROJ", ctl="COM", extrap=1)
    @test wv_get(a, 2030, "ELC") ≈ 297 / 15 && wv_get(b, 2030, "ELC") ≈ 297 / 15       # 32 to 22 in 2030-2040, of 15 years
    @test wv_get(a, 2050, "ELC") ≈ 165 / 12                 # 21 to 12 in 2041-2050
    @test wv_get(b, 2050, "ELC") ≈ 189 / 12                 # and 12 in 2051 and 2052
    # one value, at the last M(T): the years after it, not those before
    @test wv_get(wv_run!(wv_state(), wv_rec([2050 => 12], "ELC"); name="COM_PROJ", ctl="COM", extrap=1), 2050, "ELC") ≈ 3
    # a last value before the last M(T), or after it, is not extrapolated
    @test wv_get(wv_run!(wv_state(), wv_rec([2030 => 32], "ELC"); name="COM_PROJ", ctl="COM", extrap=1), 2050, "ELC") === nothing
    tm = wv_state(dm=[2005, 2050, 2051])
    @test wv_get(wv_run!(tm, wv_rec([2050 => 12, 2051 => 24], "ELC"); name="COM_PROJ", ctl="COM", extrap=1), 2050, "ELC") ≈ 3
    # DONE is the largest M(T), not the last model year: with M 2047 the value of 2047 goes on to 2052, that of 2050 does not
    M(tm) = (m = gvalues(tm, "M", 1); m[("2050",)] = 2047.0; gput!(tm, "M", m); tm)
    tm = M(wv_state(dm=[2005, 2047, 2050]))
    x = wv_run!(tm, merge(wv_rec([2047 => 12], "ELC"), wv_rec([2050 => 12], "COA")); name="COM_PROJ", ctl="COM", extrap=1)
    @test wv_get(x, 2050, "ELC") ≈ 72 / 12 && wv_get(x, 2050, "COA") ≈ 1 && wv_sc(tm, "DONE") == 2047
    @test gmembers(tm, "REG_COM", 2) == Set([("REG1", "ELC"), ("REG1", "COA")])
end

@testset "fillwave.gms: EPS, MY_ARRAY on entry, the years of data" begin
    # EPS is a value: 10 in 2005 to EPS in 2010 falls by 2 a year, and EPS to 5 in 2015 rises by 1
    x = wv_run!(wv_state(), wv_rec([2005 => 10, 2010 => 0.0, 2015 => 5]))
    @test wv_get(x, 2010) ≈ (4 + 2 + 0 + 1 + 2) / 5 && wv_get(x, 2015) ≈ (3 + 4 + 5) / 5
    # an average of EPS alone is an EPS record; between two EPS the line is EPS
    x = wv_run!(wv_state(), wv_rec([2010 => 0.0, 2020 => 0.0]))
    @test wv_get(x, 2010) === 0.0 && wv_get(x, 2015) === 0.0 && wv_get(x, 2020) === 0.0 && wv_get(x, 2030) === nothing
    # L14: a value at a year outside DM_YEAR is not read; what MY_ARRAY holds there counts in L21, and no line goes to it
    tm = wv_state()
    gput!(tm, "MY_ARRAY", Dict(("2009",) => 5.0, ("2010",) => 90.0))
    x = wv_run!(tm, wv_rec([2010 => 10, 2011 => 100]))
    @test wv_get(x, 2010) ≈ (5 + 10) / 5 && gvalues(tm, "MY_ARRAY", 1) == Dict(("2009",) => 5.0, ("2010",) => 10.0)
end

@testset "fillwave.gms L8-11: the weights" begin
    flat = wv_rec([2005 => 6, 2050 => 6])
    both = merge(flat, wv_rec([2005 => 6, 2050 => 6], WV_P, "REG2"))
    # %CTST% not empty (OBJ MOD): OBJ_DISC/COEF_PVT, year by year
    tm = wv_state()
    disc = gvalues(tm, "OBJ_DISC", 3)
    disc[("REG1", "2008", "MEURO05")] = 3.0
    gput!(tm, "OBJ_DISC", disc)
    x = wv_run!(tm, wv_rec([2005 => 10, 2012 => 24]))
    @test wv_get(x, 2010) ≈ (3 * 16 + 18 + 20 + 22 + 24) / 5
    # the last currency of G_RCUR, where it has a value, gives the weight; a region with none keeps the first period alone
    for y in 2008:2012
        disc[("REG1", string(y), "MEURO10")] = 2.0
    end
    delete!(disc, ("REG1", "2013", "MEURO10"))               # an assignment of 0: no weight in 2013
    tm = wv_state()
    gput!(tm, "OBJ_DISC", disc)
    gput!(tm, "G_RCUR", Set([("REG1", "MEURO05"), ("REG1", "MEURO10")]))
    vda = Dict{NTuple{2,String},Float64}()
    x = wv_run!(tm, both; vda)
    @test wv_get(x, 2010) ≈ 12 && wv_get(x, 2015) ≈ 6 * 4 / 5 && !haskey(vda, ("REG1", "2013"))
    @test wv_get(x, 2005, WV_P, "REG2") ≈ 6 && all(wv_get(x, t, WV_P, "REG2") === nothing for t in (2010, 2015, 2020, 2030, 2050))
    # %CTST% empty (OBJ STD without OBLONG): 1/D(T), D being twice the years here; OBJ_DISC is not read
    tm = wv_state(switches=Dict("WAVER" => "YES", "OBJ" => "STD"))
    gput!(tm, "OBJ_DISC", disc)
    @test wv_get(wv_run!(tm, flat), 2010) ≈ 3
    # OBJ ALT, and OBLONG YES under another objective: not empty
    for s in (Dict("OBJ" => "ALT"), Dict("OBJ" => "STD", "OBLONG" => "YES"))
        @test wv_get(wv_run!(wv_state(switches=merge(Dict("WAVER" => "YES"), s)), flat), 2010) ≈ 6
    end
    # L11: the second call uses the weights of the first
    tm = wv_state()
    vda = Dict(("REG1", "2009") => 0.5)
    @test wv_get(wv_run!(tm, flat; vda), 2010) ≈ 3 && length(vda) == 1
end

@testset "prep_ext.vda L63" begin
    function prep(vals, life; switches=Dict("WAVER" => "YES"), cnt=77)
        tm = TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_prep"); switches=merge(WV_FX["switches"], switches))
        gput!(tm, "PRC_RESID", wv_rec(vals))
        gput!(tm, "NCAP_TLIFE", Dict(("REG1", "2004", WV_P) => Float64(life)))
        gput!(tm, "RTP_CPTYR", Set{NTuple{4,String}}())
        gput!(tm, "TRACKP", Set{NTuple{2,String}}())
        gput!(tm, "CNT", wv_scalar(cnt))
        st = InterpState(tm)
        T = first.(WV_PER)
        prc_resid_vda!(st, Set(["REG1", "REG2"]), T, t -> parse(Float64, t), t -> Float64(Dict(WV_PER)[t][1]))
        return gvalues(tm, "PRC_RESID", 3), get(gvalues(tm, "PRC_YMAX", 2), ("REG1", WV_P), nothing),
               Set(k[3] for k in gmembers(tm, "RTP_CPTYR", 4))
    end
    off = Dict("WAVER" => "NO")
    # one value, a life of 12.5 years: 5 in 2005 falls to 0 at 2017.5, which is PRC_YMAX; the EPS goes to 2018 (G29)
    x, y, c = prep([0 => 0.0, 2005 => 5], 12.5)
    @test wv_get(x, 2010) ≈ 3 && wv_get(x, 2015) ≈ 1 && wv_get(x, 2018) === 0.0 && wv_get(x, 2017) === nothing && y == 2017.5
    @test c == Set(["2005", "2010", "2015"])
    x, y, c = prep([0 => 0.0, 2005 => 5], 12.5; switches=off)
    @test wv_get(x, 2018) === nothing && y === nothing && c == Set(["2005", "2010", "2015"])
    # the EPS on a model year, and B(T) before PRC_YMAX: the life ends in 2020, whose period starts in 2018
    x, y, c = prep([0 => 0.0, 2005 => 5], 15)
    @test wv_get(x, 2020) === 0.0 && y == 2020 && c == Set(["2005", "2010", "2015", "2020"])
    @test prep([0 => 0.0, 2005 => 5], 15; switches=off)[3] == Set(["2005", "2010", "2015"])
    # a positive last value: the year after it, and no EPS record
    x, y, _ = prep([0 => 0.0, 2005 => 4, 2024 => 3], 30)
    @test y == 2025 && !any(==(0.0), values(x))
    # an EPS last value: its own year, and EPS there
    x, y, c = prep([0 => 0.0, 2005 => 6, 2030 => 0.0], 30)
    @test y == 2030 && wv_get(x, 2030) === 0.0 && wv_get(x, 2015) ≈ 3.6 && "2030" in c && !("2050" in c)
    # a second EPS after it: the year of the last value above 0 or next to one (CNT, L58), 2020
    x, y, _ = prep([0 => 0.0, 2005 => 6, 2020 => 0.0, 2050 => 0.0], 30)
    @test y == 2020 && wv_get(x, 2020) === 0.0
    # EPS alone: no pass of L58 sets CNT, so the year is the one CNT had before, and it gets the EPS record
    x, y, _ = prep([0 => 0.0, 2005 => 0.0, 2030 => 0.0], 30; cnt=2011)
    @test y == 2011 && wv_get(x, 2011) === 0.0
    # the option 15: the life counts from the last value, 2018
    x, y, _ = prep([0 => 15, 2005 => 5, 2018 => 4], 12)
    @test y == 2030 && wv_get(x, 2030) === 0.0
    # a life that ends after the last year of ALLYEAR: PRC_YMAX alone
    x, y, _ = prep([0 => 0.0, 2005 => 5], 1000)
    @test y == 3005 && !any(==(0.0), values(x))
end

@testset "the switch WAVER" begin
    on(v) = waver_yes(TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_init"); switches=Dict("WAVER" => v)))
    @test on("YES") && on("yes") && on("YES ") && on("YES\t") && on("\tYES") && !on("NO") && !on("1") && !on("")
    @test !waver_yes(TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_init"); switches=Dict{String,String}()))
end

@testset "what fillwave.gms leaves in FIL2 and MY_ARRAY, up to the pre-solve state" begin
    # eqobjinv.mod L118-119 and eqobjfix.mod L66-67 assign both over V (MODLYEAR): FIL2(V) = (IPD(V)-1)$T(V) and
    # MY_ARRAY(V) = B(V)-YEARVAL(V)+(M(V)-B(V)-FIL2(V))$T(V). Each is run on tables that hold 5 and 7 at a year that is
    # no V, at a period and at a past year, where both expressions are 0
    tm = TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_coef"); switches=WV_FX["switches"])
    prepret_decl!(tm)
    V, T = gmembers(tm, "MODLYEAR", 1), gmembers(tm, "MILESTONYR", 1)
    B, M, ipd = gvalues(tm, "B", 1), gvalues(tm, "M", 1), gvalues(tm, "IPD", 1)
    @test ("2010",) in T && ("2051",) in gmembers(tm, "ALLYEAR", 1) && !(("2051",) in V)
    past = first(v for v in V if !(v in T) && B[v] == parse(Float64, v[1]))
    for prep! in (eqobjinv_prep!, eqobjfix_prep!)
        for (n, x) in (("FIL2", 5.0), ("MY_ARRAY", 7.0))
            gput!(tm, n, Dict(("2051",) => x, ("2010",) => x, past => x))
        end
        prep!(tm)
        ipd = gvalues(tm, "IPD", 1)
        fil2, arr = gvalues(tm, "FIL2", 1), gvalues(tm, "MY_ARRAY", 1)
        @test get(fil2, ("2051",), 0.0) == 5 && get(arr, ("2051",), 0.0) == 7      # no V: kept
        @test !haskey(fil2, past) && !haskey(arr, past)                         # a V of value 0: the record goes
        x = ipd[("2010",)] - 1
        @test get(fil2, ("2010",), 0.0) == x && get(arr, ("2010",), 0.0) == M[("2010",)] - 2010 - x
        @test all(k -> k in V || k == ("2051",), union(keys(fil2), keys(arr)))
    end
end

@testset "WAVER YES on the crafted case demo12_waver" begin
    crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_waver")
    run = read(joinpath(crafted, "demo12_waver.run"), String)
    line = "\$   SET WAVER                 YES\n"
    @test count(line, run) == 1
    # the run file is demo12.run with that line and the include of waver.dd, under a three-line header
    demo = replace(read(joinpath(times_demo_dir(), "demo12.run"), String), "\r" => "")
    @test replace(join(split(run, '\n')[4:end], '\n'), line => "", "\$BATINCLUDE waver.dd\n" => "") == demo
    g = compile_run(joinpath(crafted, "demo12_waver.run"); dirs=[times_demo_dir(), crafted], globals=Dict("RUN_NAME" => "demo12"))
    sw = maindrv_switches(g)
    dir = mktempdir()
    write_dump(g, dir; source="demo12_waver")
    function state(v, extra...)
        s = merge(sw, Dict(extra...))
        v === nothing ? delete!(s, "WAVER") : (s["WAVER"] = v)
        m = TimesModel(dir; switches=s, reduce=true)
        seen = Dict{String,Any}()
        for (a, name, f) in PRESOLVE_STEPS
            a == "coef" && break
            f(m)
            name == "prep_ext" && (seen["PRC_RESID"] = gvalues(m, "PRC_RESID", 3); seen["PRC_YMAX"] = gvalues(m, "PRC_YMAX", 2))
            name == "coef_shp" && (seen["COM_PROJ"] = gvalues(m, "COM_PROJ", 3))
        end
        return m, seen
    end
    tm, a = state("YES")
    no, o = state(nothing)
    @test isempty(prep_ext_unported(tm)) && isempty(coef_ext_unported(tm))
    resid, proj = gvalues(tm, "PRC_RESID", 3), gvalues(tm, "COM_PROJ", 3)
    resid0, proj0 = gvalues(no, "PRC_RESID", 3), gvalues(no, "COM_PROJ", 3)
    # the average of `v(y)` over the period's years, demo12's discount rate being 5 %
    avg(t, v) = (ys = range(Dict(WV_PER)[t]...); sum(v(y) * 1.05^-(y - 2000) for y in ys) / sum(1.05^-(y - 2000) for y in ys))
    seg(y, (y1, v1), (y2, v2)) = v1 + (v2 - v1) * (y - y1) / (y2 - y1)
    # WAVONE1: 5 falls to 0 over 12.5 years, 1 in 2015; then to the EPS at 2018
    @test a["PRC_YMAX"][("REG1", "WAVONE1")] == 2017.5 && a["PRC_RESID"][("REG1", "2018", "WAVONE1")] === 0.0
    @test wv_get(resid, 2005, "WAVONE1") == 5
    @test wv_get(resid, 2015, "WAVONE1") ≈ avg("2015", y -> y <= 2015 ? seg(y, (2010, 3), (2015, 1)) : seg(y, (2015, 1), (2018, 0)))
    @test wv_get(resid, 2020, "WAVONE1") === 0.0 && wv_get(resid0, 2020, "WAVONE1") === nothing
    # WAVOUT1: the EPS at 2051 is not in DM_YEAR: nothing after 2050 (4*(1-45/46) there)
    @test ("2051",) in gmembers(tm, "Y_EOH", 1) && !(("2051",) in gmembers(tm, "DM_YEAR", 1)) && wv_get(resid, 2051, "WAVOUT1") === 0.0
    @test wv_get(resid, 2050, "WAVOUT1") ≈ avg("2050", y -> y <= 2050 ? seg(y, (2030, 4 * 21 / 46), (2050, 4 / 46)) : 0)
    # WAVSEV1: 3 in 2024, the last; 2020 holds 4 (6 in 2012 falls by 1/4 a year)
    @test a["PRC_YMAX"][("REG1", "WAVSEV1")] == 2025
    @test wv_get(resid, 2020, "WAVSEV1") ≈ avg("2020", y -> y <= 2024 ? 6 - (y - 2012) / 4 : 0)
    @test wv_get(resid, 2010, "WAVSEV1") ≈ avg("2010", y -> seg(y, (2005, 4), (2012, 6)))
    # WAVOPT1, the option 15: 4 in 2018, 4*(1-2/12) in 2020, then to the EPS at 2030
    @test a["PRC_YMAX"][("REG1", "WAVOPT1")] == 2030 && wv_get(resid, 2030, "WAVOPT1") ≈ avg("2030", y -> y < 2030 ? seg(y, (2020, 10 / 3), (2030, 0)) : 0)
    # WAVEND1: 2 in 2050, the last model year: no value in 2051 and 2052 (%3 = 0)
    @test wv_get(resid, 2050, "WAVEND1") ≈ avg("2050", y -> y <= 2050 ? seg(y, (2005, 3), (2050, 2)) : 0)
    # the demands. DWAV1 ends in 2035 at 9 (option 1); DWAV2 is 30 from 2033 on, in 2051 and 2052 too (%3 = 1)
    @test wv_get(proj, 2030, "DWAV1") ≈ avg("2030", y -> y <= 2035 ? seg(y, (2024, 11), (2035, 9)) : 0)
    @test wv_get(proj, 2050, "DWAV1") === nothing && wv_get(proj, 2050, "DWAV2") ≈ 30 && wv_get(proj, 2005, "DWAV2") == 20
    # without the option each period has the value of its milestone year, as both have it before coef_ext.vda
    @test a["COM_PROJ"] == o["COM_PROJ"] == proj0 && wv_get(proj0, 2030, "DWAV1") ≈ 9 + 5 * 2 / 11
    # coef_ext.vda L24 and L27 take the averages: COEF_CPT of the past year is PRC_RESID over NCAP_PASTI
    cpt, pasti = gvalues(tm, "COEF_CPT", 4), gvalues(tm, "NCAP_PASTI", 3)
    @test cpt[("REG1", "2004", "2015", "WAVONE1")] ≈ wv_get(resid, 2015, "WAVONE1") / pasti[("REG1", "2004", "WAVONE1")]
    # L17, L82: VDA_DISC is cleared, and then COEF_PVT
    @test gvalues(tm, "VDA_DISC", 2) == gvalues(tm, "COEF_PVT", 2)
    # init_ext.vda L60: ppmain.mod L200-207 move the past investment of 2010 to 2009
    @test ("PASTI",) in gmembers(tm, "INT_DEFAULT", 1) && !(("PASTI",) in gmembers(no, "INT_DEFAULT", 1))
    @test pasti[("REG1", "2009", "WAVPAS1")] == 3 && !haskey(pasti, ("REG1", "2010", "WAVPAS1"))
    @test gvalues(no, "NCAP_PASTI", 3)[("REG1", "2010", "WAVPAS1")] == 2
    # with VINTOPT 1 too: the same averages (fillvint.gms does not touch PRC_RESID and COM_PROJ)
    # written `yes ` here: every one of the three places takes it as YES, init_ext.vda L60 too (G119)
    both, _ = state("yes ", "VINTOPT" => "1")
    @test ("PASTI",) in gmembers(both, "INT_DEFAULT", 1) && gvalues(both, "NCAP_PASTI", 3) == pasti
    @test gvalues(both, "PRC_RESID", 3) == resid && gvalues(both, "COM_PROJ", 3) == proj
end
