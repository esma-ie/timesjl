# M1.5 change 12 (1 Jan 2027): the run option VINTOPT 1, the weighted attributes of vintaged processes
# (src/prep/fillvint.jl). GAMS: fillvint.gms L22-35; prep_ext.vda L42-43; preppm.mod L245-251, v4.9.8.
#
# No GAMS run is behind this file yet: every expected value is worked out by hand from the GAMS statements.
# 1. PASTSUM (L25-27), each branch of its MIN and two MAXes.
# 2. `fillvint!`, statement by statement, on TIMES_Demo demo12's state (CC BY 4.0; its periods 2005, 2010,
#    2015, 2020, 2030, 2050 with LEAD 1, 5, 5, 5, 10, 20 and the past year 2004) with data made for it.
# 3. The crafted case demo12_vintopt1 from its DD files: the seven calls, PASTSUM made once, VINTOPT 1 alone.
using Test, TOML
using TIMES: TIMES, TimesModel, GNum, GEPS, InterpState, fillvint!, fillvint_weight, gput!, gvalues, gmembers, prep_ext_unported,
             preppm_shape_unported, preppm_symbols, compile_run, write_dump, maindrv_switches, times_demo_dir, PRESOLVE_STEPS

@testset "fillvint.gms L26-27: the weight PASTSUM" begin
    w(y, lead, b, d, iled, tlife) = fillvint_weight(GNum(y), GNum(lead), GNum(b), GNum(d), GNum(iled), GNum(tlife)).v
    # period 2030 of demo12: V = 2020, B = 2026, D = 15; the middle of the years after V is 2030 - 4.5 = 2025.5
    @test w(2030, 10, 2026, 15, 0, 25) ≈ 0.6            # B + MAX(0, -5) = 2026
    @test w(2030, 10, 2026, 15, 1, 30) ≈ 0.7            # the lead time: 2026 + MAX(1, -7)
    @test w(2030, 10, 2026, 15, -1, 25) ≈ 0.55          # the middle, 2025.5, against 2026 + MAX(-1, -5.5)
    @test w(2030, 10, 2026, 15, -4, 15) ≈ 0.55          # 2026 + MAX(-4, -2) = 2024
    @test w(2030, 10, 2026, 15, 0, 13) ≈ 0.7            # half of the years beyond the life: 2026 + (15 - 13)/2
    @test w(2030, 10, 2026, 15, 1, 13) ≈ 0.75           # the lead time counts in that half too: 2026 + (15 + 1 - 13)/2
    @test w(2030, 10, 2026, 15, 0, 6) == 1.0            # 2026 + 4.5 is past 2030: the MIN
    @test w(2030, 10, 2026, 15, 0, 0) == 1.0            # no NCAP_TLIFE yet: 2026 + 7.5
    @test w(2050, 20, 2041, 12, 0, 30) ≈ 0.55           # 2041 - 2030 of 20
    @test w(2005, 1, 2005, 3, 0, 30) == 1.0             # LEAD 1: always the value at T
end

const VO_FX = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(@__DIR__, "..", "fixtures", "public_fixtures.toml"))["fixture"]))
const VO_Y = ["2004", "2005", "2010", "2015", "2020", "2030", "2050"]
const VO_P, VO_S, VO_O = "ELCTNGAS01", "ELCTNCOA01", "ELCRNWIN01"     # vintaged; vintaged and simulated; not vintaged

"demo12's prep state with the option and only the processes above in PRC_VINT and RTP; `rtp` the years of RTP"
function vo_state(; vint=[VO_P, VO_S], simv=[VO_S], rtp=VO_Y, switches=Dict("VINTOPT" => "1"))
    tm = TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_prep"); switches=merge(VO_FX["switches"], switches))
    gput!(tm, "PRC_VINT", Set(("REG1", p) for p in vint))
    gput!(tm, "PRC_SIMV", Set{NTuple{2,String}}(("REG1", p) for p in simv))
    gput!(tm, "RTP", Set(("REG1", y, p) for y in rtp for p in (VO_P, VO_S, VO_O)))
    gput!(tm, "NCAP_TLIFE", Dict(("REG1", y, p) => 30.0 for y in VO_Y for p in (VO_P, VO_S, VO_O)))
    gput!(tm, "NCAP_ILED", Dict{NTuple{3,String},Float64}())
    gput!(tm, "PASTSUM", Dict{NTuple{3,String},Float64}())
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())
    return tm
end
vo_eff(vals, p=VO_P) = Dict(("REG1", y, p, "ACT", "ANNUAL") => Float64(x) for (y, x) in vals)
function vo_run!(tm, vals...)
    gput!(tm, "ACT_EFF", merge(vals...))
    fillvint!(InterpState(tm), "ACT_EFF", "R", "P,CG,TS")
    return gvalues(tm, "ACT_EFF", 5)
end
vo_get(e, y, p=VO_P) = get(e, ("REG1", y, p, "ACT", "ANNUAL"), nothing)

@testset "fillvint.gms L24-34 on demo12's periods" begin
    vals = ["0" => 3, "2004" => 1, "2005" => 2, "2010" => 4, "2015" => 8, "2020" => 16, "2030" => 32, "2050" => 64]
    tm = vo_state()
    e = vo_run!(tm, vo_eff(vals), vo_eff(vals, VO_S), vo_eff(vals, VO_O))
    # L25: PASTSUM on RTP(R,T,P) of PRC_VINT, the simulated process too; the past year is no T
    ps = gvalues(tm, "PASTSUM", 3)
    @test Set(keys(ps)) == Set(("REG1", y, p) for y in VO_Y[2:end] for p in (VO_P, VO_S))
    @test all(ps[("REG1", y, VO_P)] ≈ x for (y, x) in ("2005" => 1, "2010" => 0.6, "2015" => 0.6, "2020" => 0.6, "2030" => 0.6, "2050" => 0.55))
    # L31-33: T and the model year before it, both as they were before the call
    @test vo_get(e, "2005") == 2.0                          # weight 1
    @test vo_get(e, "2010") ≈ 4 * 0.6 + 2 * 0.4
    @test vo_get(e, "2015") ≈ 8 * 0.6 + 4 * 0.4             # 6.4; with the new value of 2010 it would be 6.08
    @test vo_get(e, "2020") ≈ 16 * 0.6 + 8 * 0.4
    @test vo_get(e, "2030") ≈ 32 * 0.6 + 16 * 0.4
    @test vo_get(e, "2050") ≈ 64 * 0.55 + 32 * 0.45
    @test vo_get(e, "2004") == 1.0 && vo_get(e, "0") == 3.0       # no T
    # L28-29: a process of PRC_SIMV and one outside PRC_VINT keep their values; L34: TRACKP cleared
    @test all(vo_get(e, y, p) == x for (y, x) in vals for p in (VO_S, VO_O))
    @test isempty(gmembers(tm, "TRACKP", 2))

    # L24: a PASTSUM with a record is used as it is
    tm = vo_state()
    gput!(tm, "PASTSUM", Dict(("REG1", "2010", VO_P) => 0.25))
    e = vo_run!(tm, vo_eff(vals))
    @test vo_get(e, "2010") ≈ 4 * 0.25 + 2 * 0.75 && vo_get(e, "2015") == 4.0     # 2015 has no record: 0, so the value of 2010
    @test length(gvalues(tm, "PASTSUM", 3)) == 1

    # L28: TRACKP is added to, not set: a process already in it is averaged, with PASTSUM 0 outside PRC_VINT
    tm = vo_state()
    gput!(tm, "TRACKP", Set([("REG1", VO_O)]))
    @test vo_get(vo_run!(tm, vo_eff(vals, VO_O)), "2015", VO_O) == 4.0

    # L25, L32: T outside RTP has PASTSUM 0: the value of V; L33: nothing where V has none either
    tm = vo_state(rtp=["2015", "2020", "2030", "2050"])
    e = vo_run!(tm, vo_eff(["2005" => 2, "2010" => 4, "2015" => 8]))
    @test vo_get(e, "2010") == 2.0 && vo_get(e, "2005") == 2.0 && vo_get(e, "2015") ≈ 8 * 0.6 + 4 * 0.4

    # L33: an EPS average replaces a value: 4*0 + EPS*1 for 2010
    @test vo_get(vo_run!(vo_state(rtp=["2015"]), vo_eff(["2005" => 0.0, "2010" => 4])), "2010") === 0.0

    # L32: only where T has a value; a V without one counts as 0; EPS is a value (L32 `$`, L33 `$=`)
    e = vo_run!(vo_state(), vo_eff(["2005" => 2, "2015" => 5, "2020" => 0.0, "2050" => 0.0]))
    @test vo_get(e, "2010") === nothing && vo_get(e, "2030") === nothing
    @test vo_get(e, "2015") ≈ 5 * 0.6
    @test vo_get(e, "2020") ≈ 5 * 0.4                        # EPS*0.6 + 5*0.4
    @test vo_get(e, "2050") === 0.0                          # EPS*0.55 + 0*0.45 = EPS, stored as 0.0

    # L31: a T whose LEAD(T)-th year before is no model year keeps its value
    tm = vo_state()
    lead = gvalues(tm, "LEAD", 1)
    lead[("2015",)] = 3.0                                    # 2012: an ALLYEAR, not in MODLYEAR
    gput!(tm, "LEAD", lead)
    e = vo_run!(tm, vo_eff(vals))
    @test vo_get(e, "2015") == 8.0 && vo_get(e, "2020") ≈ 16 * 0.6 + 8 * 0.4

    # the control sets of the call: NCAP_CHPR's 'P,BD' leaves out the 'N' records (NCAP_CHPR is over LIM)
    tm = vo_state()
    gput!(tm, "NCAP_CHPR", Dict(("REG1", y, VO_P, l) => x for (y, x) in ("2005" => 2.0, "2010" => 4.0) for l in ("UP", "N")))
    fillvint!(InterpState(tm), "NCAP_CHPR", "R", "P,BD")
    c = gvalues(tm, "NCAP_CHPR", 4)
    @test c[("REG1", "2010", VO_P, "UP")] ≈ 3.2 && c[("REG1", "2010", VO_P, "N")] == 4.0
end

@testset "VINTOPT 1 on the crafted case demo12_vintopt1" begin
    crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_vintopt1")
    run = read(joinpath(crafted, "demo12_vintopt1.run"), String)
    line = "\$   SET VINTOPT               1\n"
    @test count(line, run) == 1
    # the run file is demo12.run with that line and the include of vintopt1.dd, under a three-line header
    demo = replace(read(joinpath(times_demo_dir(), "demo12.run"), String), "\r" => "")
    @test replace(join(split(run, '\n')[4:end], '\n'), line => "", "\$BATINCLUDE vintopt1.dd\n" => "") == demo
    g = compile_run(joinpath(crafted, "demo12_vintopt1.run"); dirs=[times_demo_dir(), crafted], globals=Dict("RUN_NAME" => "demo12"))
    sw = maindrv_switches(g)
    @test strip(sw["VINTOPT"]) == "1"
    dir = mktempdir()
    write_dump(g, dir; source="demo12_vintopt1")
    attrs = ("VDA_FLOP" => 5, "ACT_EFF" => 5, "FLO_FUNC" => 6, "FLO_SUM" => 7, "NCAP_CDME" => 3, "NCAP_CHPR" => 4, "FLO_SHAR" => 7)
    function state(v)
        s = copy(sw)
        v === nothing ? delete!(s, "VINTOPT") : (s["VINTOPT"] = v)
        m = TimesModel(dir; switches=s, reduce=true)
        seen = Dict{String,Any}()
        for (_, name, f) in PRESOLVE_STEPS
            f(m)
            name == "prep_ext" && (seen["PASTSUM"] = gvalues(m, "PASTSUM", 3); seen["NCAP_ILED"] = gvalues(m, "NCAP_ILED", 3))
            name == "preppm_shape" && break
        end
        foreach(((n, N),) -> (seen[n] = gvalues(m, n, N)), attrs)
        return m, seen
    end
    tm, a = state("1")
    _, o = state(nothing)
    @test isempty(prep_ext_unported(tm)) && isempty(preppm_shape_unported(tm))
    ps = a["PASTSUM"]
    pw(p, r="REG1") = [round(get(ps, (r, y, p), 0.0); digits=12) for y in VO_Y[2:end]]
    # every branch of L26-27: B(T); B(T)+NCAP_ILED; B(T)+half of the years beyond the life, and the MIN (2030); the middle (2030, 2050)
    @test pw("ELCTNGAS01") == [0.0, 0.6, 0.6, 0.6, 0.6, 0.55]
    @test pw("ELCTNACT1") == [0.0, 0.8, 0.8, 0.8, 0.7, 0.6]
    @test pw("ELCTNDUO1") == [0.0, 0.6, 0.6, 0.8, 1.0, 0.7]
    @test pw("CHPVIN1") == [0.0, 0.6, 0.6, 0.6, 0.55, 0.525]
    # the process of PRC_SIMV has a PASTSUM and no average (L29)
    @test pw("ELCTNGAS01", "REG2") == [1.0, 0.6, 0.6, 0.6, 0.6, 0.55]
    @test all(a["ACT_EFF"][k] == x for (k, x) in o["ACT_EFF"] if k[1] == "REG2")
    # each of the seven calls changes its attribute, for the vintaged process it is given for and no other
    for (n, p) in ("VDA_FLOP" => "ELCTNACT1", "ACT_EFF" => "ELCTNGAS01", "FLO_FUNC" => "ELCTNDUO1", "FLO_SUM" => "ELCTNDUO1",
                   "NCAP_CDME" => "CHPVIN1", "NCAP_CHPR" => "CHPVIN1", "FLO_SHAR" => "ELCTNDUO1")
        @test keys(a[n]) == keys(o[n])
        @test Set((k[1], k[3]) for (k, x) in a[n] if x != o[n][k]) == Set([("REG1", p)])
        for (k, x) in a[n]
            (k[1], k[3]) == ("REG1", p) || continue
            i = findfirst(==(k[2]), VO_Y)
            i === nothing && (@test x == o[n][k]; continue)
            i == 1 && continue
            w = get(ps, ("REG1", k[2], p), 0.0)
            y = o[n][k] * w + get(o[n], Base.setindex(k, VO_Y[i-1], 2), 0.0) * (1 - w)
            @test x ≈ (y == 0 ? o[n][k] : y)
        end
    end
    # two of them written out. ACT_EFF of ELCTNGAS01 is 0.5 in 2006, 0.51 in 2010, 0.52 in 2015
    @test a["ACT_EFF"][("REG1", "2015", "ELCTNGAS01", "ACT", "ANNUAL")] ≈ 0.52 * 0.6 + 0.51 * 0.4
    # FLO_SHAR has no value in 2015 (no default interpolation): 2020 is 0.3*0.8 + 0*0.2
    @test a["FLO_SHAR"][("REG1", "2020", "ELCTNDUO1", "ELCCOA", "DUOFUEL", "ANNUAL", "UP")] ≈ 0.24
    # L24: PASTSUM is made once, before prep_ext.vda L82 sets NCAP_ILED to 2 for ELCTNDUO1 in 2020; made again
    # from that it would be 1, and FLO_FUNC its value of 2020, 0.48 + 0.08/3
    @test a["NCAP_ILED"][("REG1", "2020", "ELCTNDUO1")] == 2.0
    @test a["FLO_FUNC"][("REG1", "2020", "ELCTNDUO1", "DUOFUEL", "ELC", "ANNUAL")] ≈ (0.48 + 0.08 / 3) * 0.8 + 0.48 * 0.2
    # preppm.mod L251, and the layer-1 list of `preppm!`, whose checkpoint follows prep_ext.vda L42
    @test isempty(gvalues(tm, "PASTSUM", 3)) && !("PASTSUM" in preppm_symbols(tm))
    # VINTOPT 2, and no VINTOPT: no PASTSUM, no average
    tm2, b = state("2")
    @test isempty(b["PASTSUM"]) && isempty(o["PASTSUM"]) && all(b[n] == o[n] for (n, _) in attrs) && "PASTSUM" in preppm_symbols(tm2)
end
