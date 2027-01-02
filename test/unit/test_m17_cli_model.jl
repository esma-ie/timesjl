# M1.7 change 8, part 2 (2 Jan 2027): the variables, equations and bounds of the climate extension, run option CLI YES:
# mod_vars.cli L10-26, equ_ext.cli L20-110, mod_ext.cli and uc_cli.mod L17-43, v4.9.8 (src/ext/cli/equ_ext.jl).
#
# 1. The rows, written out by hand from the GAMS statements, on demo12 (CC BY 4.0) with a small set of made-up climate
#    coefficients (round numbers, all different) in place of those of coef_ext.cli.
# 2. The crafted cases demo12_cli, demo12_clifor and demo12_cliuc from their DD files to the optimum (HiGHS).
# 3. demo12_cli with the reserves of demo12_abs: CLI YES and ABS YES in one run.
using Test
import JuMP
using TIMES: TIMES, TimesModel, UnportedError, PRESOLVE_STEPS, compile_run, write_dump, maindrv_switches, times_demo_dir, gput!,
             gput_scalar!, gvalues, gmembers, register_uel!, eq_cli!, bnd_cli!, uc_cli!, BoundTable, untranslated_families, GNum,
             generate!, run_model

crafted_dir(case) = joinpath(@__DIR__, "..", "..", "reference", "dd", case)
"The state of a crafted case at pre-solve."
function presolved(case; switches...)
    d = crafted_dir(case)
    g = compile_run(joinpath(d, "$case.run"); dirs=[times_demo_dir(), crafted_dir("demo12_cli"), d], globals=Dict("RUN_NAME" => "demo12"))
    dir = mktempdir()
    write_dump(g, dir; source=case)
    tm = TimesModel(dir; switches=merge(maindrv_switches(g), Dict(string(k) => v for (k, v) in switches)), reduce=true)
    foreach(s -> s[3](tm), PRESOLVE_STEPS)
    return tm
end
const CLI_M = presolved("demo12_cli")

"One row as (terms, sense, right-hand side), nothing when the model has no such row."
function row(tm, eq, key...)
    fam = get(tm.eqs.families, eq, nothing)
    (fam === nothing || !haskey(fam.refs, key)) && return nothing
    return func(JuMP.constraint_object(fam.refs[key]).func, fam.refs[key])
end
func(f, ref) = (Dict(JuMP.name(v) => x for (v, x) in f.terms if x != 0), JuMP.normalized_rhs(ref))
same(a, terms, rhs) = a !== nothing && keys(a[1]) == keys(terms) && all(k -> a[1][k] ≈ terms[k], keys(terms)) && isapprox(a[2], rhs; atol=1e-12)

"""
demo12 with two gases, CO2-GTC (two boxes) and CH4-MT (one), and the forcing (two boxes); years 2060 and 2080 after the
last period. `more` replaces further symbols.
"""
function hand(more...; switches=Dict{String,String}())
    tm = deepcopy(CLI_M)
    merge!(tm.switches, switches)
    empty!(tm.cache)
    b = "1"
    data = Any[
        "CM_EMIS" => [("CO2-GTC",), ("CH4-MT",)], "CM_KIND" => [("CO2-GTC",), ("CH4-MT",), ("FORCING",)],
        "CM_TKIND" => [("CO2-GTC",), ("CH4-MT",), ("FORCING",), ("FORC-CO2",)],
        "CM_BOXMAP" => [("CO2-GTC", "CO2-ATM", "ATM"), ("CO2-GTC", "CO2-UP", "UP"), ("CH4-MT", "CH4-ATM", "ATM"),
                        ("FORCING", "DELTA-ATM", "ATM"), ("FORCING", "DELTA-LO", "LO")],
        "CM_CONC" => [("CO2-GTC", "ATM"), ("CO2-GTC", "UP"), ("CH4-MT", "ATM"), ("FORCING", "ATM"), ("FORCING", "LO")],
        "CM_ATMAP" => [("CO2-GTC", "CO2-PPM"), ("CH4-MT", "CH4-PPB"), ("FORCING", "DELTA-ATM")],
        "CM_FORCMAP" => [("FORC-CO2", "CO2-GTC"), ("FORCING", "CO2-GTC"), ("FORCING", "CH4-MT"), ("FORCING", "FORC-FGS")],
        "CM_COUPMAP" => Tuple{String,String,String}[],
        "CM_PPM" => [("CO2-GTC",) => 2, ("CH4-MT",) => 4], "CM_PHI" => [("CO2-GTC", "ATM", "CO2-GTC") => 1, ("CH4-MT", "ATM", "CH4-MT") => 1],
        "CM_GHGMAP" => [("REG1", "TOTCO2", "CO2-GTC") => 0.5, ("REG2", "TOTCO2", "CO2-GTC") => 0.25, ("REG2", "TOTCO2", "CH4-MT") => 3],
        "CM_STAT0" => [("CO2-GTC", "ATM") => 100, ("CO2-GTC", "UP") => 10, ("CH4-MT", "ATM") => 7, ("FORCING", "ATM") => 0.5],
        "CM_LED" => [("2005",) => 1, ("2010",) => 5, ("2015",) => 5, ("2020",) => 5, ("2030",) => 10, ("2050",) => 20, ("2060",) => 10, ("2080",) => 20],
        "CM_EVAR" => [[("CO2-GTC", t) => 1 for t in ("2005", "2010", "2015", "2020", "2030", "2050")]; [("CO2-GTC", "2060") => 0.6, ("CO2-GTC", "2080") => 0, ("CH4-MT", "2010") => 1]],
        "CM_BEMI" => [("CO2-GTC", "2060") => 1.5, ("CO2-GTC", "2080") => -20], "CM_EXOFORC" => [("2010",) => 0.3, ("2060",) => 0.7],
        "CM_LINFOR" => [(y, g, l) => v for y in ("2010", "2060") for (g, l, v) in (("CO2-GTC", "N", 0.02), ("CO2-GTC", "FX", -6), ("CH4-MT", "N", 0.04), ("CH4-MT", "FX", -1))],
        "CM_AA" => [(g, y, b, i, j) => v + (y == "2060") for y in ("2005", "2010", "2060") for (g, i, j, v) in
                    (("CO2-GTC", "ATM", "ATM", 0.9), ("CO2-GTC", "ATM", "UP", 0.1), ("CO2-GTC", "UP", "ATM", 0.2), ("CO2-GTC", "UP", "UP", 0.8),
                     ("CH4-MT", "ATM", "ATM", 0.6), ("FORCING", "ATM", "ATM", 0.7), ("FORCING", "ATM", "LO", 0.05), ("FORCING", "LO", "LO", 0.95))],
        "CM_BB" => [(g, y, b, i) => v for y in ("2005", "2010", "2060") for (g, i, v) in (("CO2-GTC", "ATM", 3), ("CO2-GTC", "UP", 0.3), ("CH4-MT", "ATM", 2.5), ("FORCING", "ATM", 0.4))],
        "CM_CC" => [(g, y, b, i) => v for y in ("2005", "2010", "2060") for (g, i, v) in (("CO2-GTC", "ATM", 2), ("CH4-MT", "ATM", 1.5), ("FORCING", "ATM", 0.35))],
        "CM_COUPLE" => Pair{NTuple{4,String},Float64}[], "CM_MAXC" => Pair{NTuple{2,String},Float64}[],
        "SUPERYR" => [("2005", "2005"), ("2010", "2007"), ("2010", "2010"), ("2015", "2015"), ("2050", "2045"), ("2050", "2050"), ("2050", "2060"), ("2050", "2080")],
        more...]
    for (n, recs) in data
        N = tm.data.dump.symbols[n].dimension
        foreach(x -> foreach(l -> register_uel!(tm.data, l), x isa Pair ? x[1] : x), recs)
        gput!(tm, n, tm.data.dump.symbols[n].kind == :set ? Set{NTuple{N,String}}(recs) : Dict{NTuple{N,String},Float64}(k => Float64(v) for (k, v) in recs))
    end
    eq_cli!(tm)
    return tm
end
tot(k, y) = "VAR_CLITOT($k,$y)"
box(k, b, y) = "VAR_CLIBOX($k,$b,$y)"
const C2, CA, CU = "CO2-GTC", "CO2-ATM", "CO2-UP"

@testset "EQ_CLITOT (equ_ext.cli L20-30): emissions, forcing of a gas, total forcing" begin
    tm = hand()
    varc = Set(k for k in gmembers(tm, "RTCS_VARC", 4) if k[3] == "TOTCO2" && k[2] == "2010")
    @test length(varc) == 2                                     # the annual TOTCO2 of both regions
    net(r, t) = "VAR_COMNET($r,$t,TOTCO2,ANNUAL)"
    @test same(row(tm, "EQ_CLITOT", C2, "2010", "2010"), Dict(net("REG1", "2010") => 0.5, net("REG2", "2010") => 0.25, tot(C2, "2010") => -1), 0)
    @test same(row(tm, "EQ_CLITOT", "CH4-MT", "2010", "2010"), Dict(net("REG2", "2010") => 3, tot("CH4-MT", "2010") => -1), 0)
    # 2060 takes the emissions of the last period, fading, and the emissions given for later years
    @test same(row(tm, "EQ_CLITOT", C2, "2050", "2060"), Dict(net("REG1", "2050") => 0.3, net("REG2", "2050") => 0.15, tot(C2, "2060") => -1), -1.5)
    @test row(tm, "EQ_CLITOT", C2, "2010", "2007") === nothing && row(tm, "EQ_CLITOT", C2, "2050", "2045") === nothing       # no CM_LED
    # one gas's forcing: slope per mass over CM_PPM, of the box that takes the emissions alone; the constant to the right
    @test same(row(tm, "EQ_CLITOT", "FORC-CO2", "2010", "2010"), Dict(box(CA, "ATM", "2010") => 0.01, tot("FORC-CO2", "2010") => -1), 6)
    @test same(row(tm, "EQ_CLITOT", "FORCING", "2010", "2010"),
               Dict(box(CA, "ATM", "2010") => 0.01, box("CH4-ATM", "ATM", "2010") => 0.01, tot("FORCING", "2010") => -1), 6 + 1 - 0.3)
    # a gas that is its own forcing function (ppm_ext.cli L54) keeps its row of emissions: L25 is for what is no gas
    @test row(hand("CM_FORCMAP" => [("CH4-MT", "CH4-MT")]), "EQ_CLITOT", "CH4-MT", "2010", "2010") == row(tm, "EQ_CLITOT", "CH4-MT", "2010", "2010")
    # a forcing that is not modelled counts at its CM_MAXC
    tm = hand("CM_MAXC" => [("2010", "FORC-FGS") => 0.04])
    @test row(tm, "EQ_CLITOT", "FORCING", "2010", "2010")[2] ≈ 6.66 && row(tm, "EQ_CLITOT", "FORC-CO2", "2010", "2010")[2] ≈ 6
end

@testset "EQ_CLICONC and EQ_CLITEMP (L33-59)" begin
    tm = hand()
    # the first period starts from CM_STAT0: 0.9*100 + 0.1*10
    @test same(row(tm, "EQ_CLICONC", C2, "ATM", "2005"), Dict(tot(C2, "2005") => 3, box(CA, "ATM", "2005") => -1), -91)
    @test same(row(tm, "EQ_CLICONC", C2, "UP", "2005"), Dict(tot(C2, "2005") => 0.3, box(CU, "UP", "2005") => -1), -28)
    @test same(row(tm, "EQ_CLICONC", C2, "ATM", "2010"),
               Dict(box(CA, "ATM", "2005") => 0.9, box(CU, "UP", "2005") => 0.1, tot(C2, "2005") => 2, tot(C2, "2010") => 3, box(CA, "ATM", "2010") => -1), 0)
    @test row(tm, "EQ_CLICONC", "FORCING", "ATM", "2010") === nothing && row(tm, "EQ_CLITEMP", C2, "ATM", "2010") === nothing
    @test same(row(tm, "EQ_CLITEMP", "FORCING", "ATM", "2005"), Dict(tot("FORCING", "2005") => 0.4, box("DELTA-ATM", "ATM", "2005") => -1), -0.35)
    @test same(row(tm, "EQ_CLITEMP", "FORCING", "ATM", "2010"),
               Dict(box("DELTA-ATM", "ATM", "2005") => 0.7, box("DELTA-LO", "LO", "2005") => 0.05, tot("FORCING", "2005") => 0.35, tot("FORCING", "2010") => 0.4,
                    box("DELTA-ATM", "ATM", "2010") => -1), 0)
    # the decay of CH4 makes CO2: N*ATM of CM_COUPLE = 5*0.2, by the gas's own CM_BB (3) and CM_CC (2)
    tm = hand("CM_COUPMAP" => [(C2, "CH4-MT", "ATM")], "CM_COUPLE" => [("CH4-MT", t, C2, q) => v for t in ("2005", "2010") for (q, v) in (("N", 5), ("ATM", 0.2))])
    a, b = row(tm, "EQ_CLICONC", C2, "ATM", "2010"), row(hand(), "EQ_CLICONC", C2, "ATM", "2010")
    @test a[1] == merge(b[1], Dict("VAR_CLIBOX(CH4-MT,ATM,2010)" => 3.0, "VAR_CLIBOX(CH4-MT,ATM,2005)" => 2.0))
    @test same(row(tm, "EQ_CLICONC", C2, "ATM", "2005"), Dict(tot(C2, "2005") => 3, box("CH4-MT", "ATM", "2005") => 3, box(CA, "ATM", "2005") => -1), -91)
    @test row(tm, "EQ_CLICONC", C2, "UP", "2010") == row(hand(), "EQ_CLICONC", C2, "UP", "2010")            # the box of the record alone
end

@testset "EQ_CLIBEOH (L62-77): years after the last period" begin
    tm = hand()
    @test same(row(tm, "EQ_CLIBEOH", C2, "ATM", "2050", "2060"),
               Dict(box(CA, "ATM", "2050") => 1.9, box(CU, "UP", "2050") => 1.1, tot(C2, "2050") => 2, tot(C2, "2060") => 3, box(CA, "ATM", "2060") => -1), 0)
    @test same(row(tm, "EQ_CLIBEOH", "FORCING", "LO", "2050", "2060"), Dict(box("DELTA-LO", "LO", "2050") => 1.95, box("DELTA-LO", "LO", "2060") => -1), 0)
    @test row(tm, "EQ_CLIBEOH", C2, "ATM", "2050", "2050") === nothing && row(tm, "EQ_CLIBEOH", C2, "ATM", "2050", "2045") === nothing
    # CM_LED(2060) = 10 is the way back to 2050, and 2080 goes back to 2060
    tm = hand("CM_AA" => [(C2, "2080", "1", "ATM", "ATM") => 0.5])
    @test same(row(tm, "EQ_CLIBEOH", C2, "ATM", "2050", "2080"), Dict(box(CA, "ATM", "2060") => 0.5, box(CA, "ATM", "2080") => -1), 0)
end

@testset "EQ_CLIMAX (L81-110): limits" begin
    lim(y, c, v; kw...) = row(hand("CM_MAXC" => [(y, c) => v]; kw...), "EQ_CLIMAX", y, c)
    # a concentration, in ppm: the mass over CM_PPM; only the box that takes the emissions
    @test same(lim("2015", "CO2-PPM", 450), Dict(box(CA, "ATM", "2015") => 0.5), 450)
    # between 2010 and 2015, on the line: 2012 is 2/5 of the way; SUPERYR has to hold the year for 2015
    sup(y, t) = "SUPERYR" => [("2005", "2005"), ("2010", "2010"), ("2015", "2015"), (t, y)]
    between = row(hand(sup("2012", "2015"), "CM_MAXC" => [("2012", "CO2-PPM") => 450]), "EQ_CLIMAX", "2012", "CO2-PPM")
    @test same(between, Dict(box(CA, "ATM", "2010") => 0.3, box(CA, "ATM", "2015") => 0.2), 450)
    # after the last period: the year itself
    @test same(lim("2060", "CO2-PPM", 450), Dict(box(CA, "ATM", "2060") => 0.5), 450)
    @test same(lim("2015", "DELTA-ATM", 2), Dict(box("DELTA-ATM", "ATM", "2015") => 1), 2)
    @test same(lim("2015", "FORC-CO2", 3), Dict(tot("FORC-CO2", "2015") => 1), 3)
    @test same(lim("2080", "FORCING", 3), Dict(tot("FORCING", "2080") => 1), 3)
    # the first period has none before it (PRET): no term, no row
    @test lim("2005", "CO2-PPM", 450) === nothing
    # an emission limit of any year of a period, and with OBJ LIN the weights TPULSE (one of 2012's two periods may be missing)
    @test gmembers(CLI_M, "PERIODYR", 2) ⊇ Set([("2010", "2012"), ("2010", "2008")])
    @test same(lim("2012", C2, 8), Dict(tot(C2, "2010") => 1), 8)
    pulse = ("TPULSEYR" => [("2010", "2012"), ("2015", "2012")], "TPULSE" => [("2010", "2012") => 0.6, ("2015", "2012") => 0.4])
    lin = row(hand("CM_MAXC" => [("2012", C2) => 8], pulse...; switches=Dict("OBJ" => "LIN")), "EQ_CLIMAX", "2012", C2)
    @test same(lin, Dict(tot(C2, "2010") => 0.6, tot(C2, "2015") => 0.4), 8)
    # a gas that is its own forcing function has the emission term alone, not that of L94-96 too
    own = hand("CM_FORCMAP" => [("CH4-MT", "CH4-MT")], "CM_MAXC" => [("2015", "CH4-MT") => 9])
    @test same(row(own, "EQ_CLIMAX", "2015", "CH4-MT"), Dict(tot("CH4-MT", "2015") => 1), 9)
    # the concentration of a gas outside CM_KIND: the right-hand side is 0 (L110)
    out = hand("CM_KIND" => [("CO2-GTC",), ("FORCING",)], "CM_MAXC" => [("2015", "CH4-PPB") => 5])
    @test same(row(out, "EQ_CLIMAX", "2015", "CH4-PPB"), Dict(box("CH4-ATM", "ATM", "2015") => 0.25), 0)
    # an EPS limit is a limit of 0
    @test same(lim("2015", "CO2-PPM", 0), Dict(box(CA, "ATM", "2015") => 0.5), 0)
end

@testset "mod_vars.cli L10-26: bounds" begin
    bt = bnd_cli!(BoundTable(), hand())
    b = bt.recs["VAR_CLITOT"]
    @test b[(C2, "2010")] == (-15, Inf) && b[(C2, "2080")] == (-20, Inf) && b[("FORCING", "2060")] == (-2, Inf) && b[("FORC-CO2", "2010")][1] == -15
    @test !haskey(b, (C2, "2045")) && !haskey(bt.recs, "VAR_CLIBOX")
end

@testset "uc_cli.mod: the climate term of a user constraint" begin
    uc(v, attr...; side="RHS", value=3, more=()) = begin
        u = "AU_NUC_MaxCAP"
        tm = hand("UC_CLI" => [(u, side, "REG1", "2010", v) => value], "UC_ATTR" => [("REG1", u, side, "CLI", a) for a in attr], more...)
        e = uc_cli!(JuMP.AffExpr(0.0), tm, u, "REG1", "2015"; side, k0=GNum(1), lagt=GNum(-5), tc="2010")
        Dict(JuMP.name(k) => x for (k, x) in e.terms if x != 0)
    end
    @test uc(C2) == Dict(tot(C2, "2015") => 3)                       # emissions, TT of the variables, LL of the data
    @test uc("DELTA-ATM") == Dict(box("DELTA-ATM", "ATM", "2015") => 3)
    # a concentration: the column of the concentration's own name (uc_cli.mod L27-28 as written), over CM_PPM
    @test uc("CO2-PPM") == Dict(box("CO2-PPM", "ATM", "2015") => 1.5)
    @test uc(CA) == Dict(box(CA, "ATM", "2015") => 3) && uc("FORC-CO2") == Dict{String,Float64}()
    # a gas whose reservoir has its own name: its emissions alone, not its mass
    self = ("CM_BOXMAP" => [("CH4-MT", "CH4-MT", "ATM")], "CM_ATMAP" => [("CH4-MT", "CH4-MT")])
    @test uc("CH4-MT"; more=self) == Dict(tot("CH4-MT", "2015") => 3)
    # PERIOD: times FPD(TT), 5 years; GROWTH: times |3|^(-5*UC_SIGN-1)
    @test uc(C2, "PERIOD") == Dict(tot(C2, "2015") => 3 * gvalues(CLI_M, "FPD", 1)[("2015",)])
    @test uc(C2, "GROWTH")[tot(C2, "2015")] ≈ 3.0 * 3.0^(-5 * gvalues(CLI_M, "UC_SIGN", 1)[("RHS",)] - 1)
end

"Solve a crafted case from its DD files; `dd` are replacements in the DD file."
function solved(case, dd...)
    src, dir = crafted_dir(case), mktempdir()
    foreach(f -> cp(joinpath(times_demo_dir(), f), joinpath(dir, f)), readdir(times_demo_dir()))
    for f in readdir(src)
        text = read(joinpath(src, f), String)
        endswith(f, ".dd") && foreach(p -> (@test occursin(p[1], text); text = replace(text, p)), dd)
        write(joinpath(dir, f), text)
    end
    r = run_model(joinpath(dir, "$case.run"); out=mktempdir(), verbose=false)
    @test r.ok && r.status == :solved
    return r
end
level(r, v, k...) = (f = r.model.vars.families[v]; haskey(f.refs, k) ? JuMP.value(f.refs[k]) : 0.0)
lim(r, y, c) = (ref = r.model.eqs.families["EQ_CLIMAX"].refs[(y, c)]; (JuMP.value(ref), JuMP.normalized_rhs(ref)))
atlimit(r, y, c) = (x = lim(r, y, c); isapprox(x[1], x[2]; rtol=1e-6))
const DEMO12 = 23960685.737                            # demo12's GAMS optimum (test_run_model.jl)
const CLI_BM = [2005 2005; 2008 2010; 2013 2015; 2018 2020; 2026 2030; 2041 2050]     # the first year and the milestone year

@testset "demo12_cli: both limits bind, and the climate is that of a year-by-year simulation" begin
    r = solved("demo12_cli")
    @test r.objective > 1.001 * DEMO12
    # mod_vars.cli L25-26 in the model itself
    lower(v, k...) = JuMP.lower_bound(r.model.vars.families[v].refs[k])
    @test lower("VAR_CLITOT", "CO2-GTC", "2030") == -15 && lower("VAR_CLITOT", "FORCING", "2030") == -2 && lower("VAR_CLIBOX", "CO2-ATM", "ATM", "2030") == 0
    @test atlimit(r, "2025", "CO2-PPM") && atlimit(r, "2050", "DELTA-ATM") && !atlimit(r, "2030", "CO2-PPM")
    # without the limits the climate only follows: demo12's own optimum
    free = solved("demo12_cli", "2025.CO2-PPM 491\n" => "", "2030.CO2-PPM 520\n" => "", "2050.DELTA-ATM 3.1\n" => "")
    @test isapprox(free.objective, DEMO12; rtol=1e-6) && !haskey(free.model.eqs.families, "EQ_CLIMAX")
    for m in (r, free)
        co2, ch4, n2o, temp = [807.27, 793.0, 19217.0], 3051.0, 382.0, [0.884, 0.13]      # the history of 2005, taken for 2004
        phi = [1-0.0578 0.0529 0; 0.0578 1-0.0529-0.0102 0.00037; 0 0.0102 1-0.00037]
        s1, s2, s3, l = 0.0843, 0.9621, 0.006, 3.81924 / 3
        sig = [1-s1*(l+s2) s1*s2; s3 1-s3]
        flow(g, t) = level(m, "VAR_CLITOT", g, string(t))
        y0, t0 = 2004, 2005
        for (b, t) in eachrow(CLI_BM)
            for y in y0+1:t                                         # the emissions of a period from its first year on
                e(g) = flow(g, y >= b ? t : t0)
                co2 = phi * co2 + [e("CO2-GTC"), 0, 0]
                ch4 = (1 - 0.0925) * ch4 + e("CH4-MT")
                n2o = (1 - 0.0087) * n2o + e("N2O-MT")
                f = flow("FORCING", t0) + (flow("FORCING", t) - flow("FORCING", t0)) * (y - y0) / (t - y0)        # on a line
                temp = sig * temp + [s1 * f, 0]
            end
            lv(v, b) = level(m, "VAR_CLIBOX", v, b, string(t))
            @test [lv("CO2-ATM", "ATM"), lv("CO2-UP", "UP"), lv("CO2-LO", "LO")] ≈ co2 rtol = 1e-7
            @test [lv("CH4-ATM", "ATM"), lv("N2O-ATM", "ATM")] ≈ [ch4, n2o] rtol = 1e-7
            @test [lv("DELTA-ATM", "ATM"), lv("DELTA-LO", "LO")] ≈ temp rtol = 1e-7
            # the forcing of CO2 is the line halfway between the chord and the curve: within 0.1 W/m2 of GAMMA*log2(x/x0) up to 2030
            # (CH4 and N2O count with what was in the air before industry, their upper box: 1988 and 2109 Mt)
            f = 3.81924 * log2(co2[1] / 591.7) + 0.0004 * (ch4 + 1988) / 2.84 - 0.19 + 0.0034 * (n2o + 2109) / 7.81 - 0.9
            exo = min(1.15, -0.1965 + 0.013465 * (t - 1995))
            @test abs(flow("FORCING", t) - f - exo) < (t == 2050 ? 0.3 : 0.1)
            y0, t0 = t, t
        end
    end
end

@testset "demo12_cli with a damage cost of the temperature and no damage quantity (eqdamage.mod L25, L30, L79, L94)" begin
    # GAMS puts no climate variable in RTC without a quantity, so the cost has no row and no term: EQ_OBJDAM has VAR_OBJ alone
    r = solved("demo12_cli", "PARAMETER CM_MAXC /" => "PARAMETER DAM_COST /\nREG1.2010.DELTA-ATM.MEuro05 5\n/\n;\nPARAMETER CM_MAXC /")
    plain = solved("demo12_cli")
    @test isapprox(r.objective, plain.objective; rtol=1e-9)
    costs = gvalues(r.model, "DAM_COST", 4)
    @test all(t -> haskey(costs, ("REG1", t, "DELTA-ATM", "MEuro05")), ("2005", "2010", "2050"))
    @test !any(k -> k[3] == "DELTA-ATM", gmembers(r.model, "RTC", 3)) && isempty(gmembers(r.model, "RTDAM", 4))
    refs(n) = (f = get(r.model.eqs.families, n, nothing); f === nothing ? Dict() : f.refs)
    @test isempty(refs("EQ_DAMAGE")) && !any(v -> startswith(JuMP.name(v), "VAR_DAM("), JuMP.all_variables(r.model.model))
    f, rhs = row(r.model, "EQ_OBJDAM", "REG1", "MEuro05")
    @test collect(keys(f)) == ["VAR_OBJ(REG1,OBJDAM,MEuro05)"] && rhs == 0
end

@testset "demo12_clifor: the other forcings, limits and years" begin
    r = solved("demo12_clifor")
    @test atlimit(r, "2012", "CO2-GTC") && atlimit(r, "2015", "CO2-PPM") && atlimit(r, "2050", "FORCING")
    @test lim(r, "2015", "CO2-PPM")[2] ≈ 929 / 2.13                       # CM_MAXCO2C, a mass
    f(g, y) = level(r, "VAR_CLITOT", g, y)
    b(v, y) = level(r, "VAR_CLIBOX", v, "ATM", y)
    # the emissions given for 2110 fade in from 2085 on; the years before keep those of 2050
    @test f("CO2-GTC", "2085") ≈ f("CO2-GTC", "2050") && f("CO2-GTC", "2110") ≈ 6
    @test f("CO2-GTC", "2100") ≈ f("CO2-GTC", "2050") * 0.4 + 6 * 0.6
    # CM_CALIB M: the state of the first milestone year is the history, whatever its emissions
    @test b("CO2-ATM", "2005") ≈ 807.27 && b("DELTA-ATM", "2005") ≈ 0.875 && b("AGRCO2", "2005") ≈ 1.5 * 20
    # the decay of the user's gas turns into CO2: an extra inflow next to the emissions and the exchange with the ocean
    agr = [b("AGRCO2", "2005")]
    for y in 2006:2010
        push!(agr, 0.98 * agr[end] + f("AGRCO2", y >= 2008 ? "2010" : "2005"))
    end
    @test agr[end] ≈ b("AGRCO2", "2010") rtol = 1e-7
    # the forcing not modelled: interpolated, held after 2050, and part of the total
    @test f("FORC-FGS", "2030") ≈ 0.02 + 0.04 * 25 / 45 && f("FORC-FGS", "2110") ≈ 0.06
    exo(y) = y <= 2050 ? 0.05 + 0.2 * (y - 2005) / 45 : 0.25 - 0.15 * (y - 2050) / 60
    for y in ("2015", "2070")
        @test f("FORCING", y) - f("FORC-KYO", y) ≈ exo(parse(Int, y)) + 0.01 * b("AGRCO2", y) / 20 + 0.001 atol = 1e-6
    end
end

@testset "demo12_cliuc: user constraints with climate terms, OBJ LIN" begin
    r = solved("demo12_cliuc")
    f(t) = level(r, "VAR_CLITOT", "CO2-GTC", t)
    # the emission limit of 2025 is halfway between 2020 and 2030
    @test atlimit(r, "2025", "CO2-GTC") && (f("2020") + f("2030")) / 2 ≈ 23.5
    fpd = gvalues(r.model, "FPD", 1)
    term(eq, k...) = row(r.model, eq, k...)
    @test same(term("EQE_UCRSU", "REG1", "2015", "UC_CLIGR"),
               Dict(tot("CO2-GTC", "2015") => 1, tot("CO2-GTC", "2010") => -0.2 * fpd[("2010",)], "VAR_UCRT(UC_CLIGR,REG1,2015)" => -1), 0)
    @test same(term("EQE_UCRSU", "REG2", "2030", "UC_CLIDT"),
               Dict(box("DELTA-ATM", "ATM", "2030") => 1, box("DELTA-ATM", "ATM", "2020") => -1.03^10, "VAR_UCRT(UC_CLIDT,REG2,2030)" => -1), 0)
    # the concentration names a column of its own, which nothing else holds; the reservoir of its mass counts as it is
    @test same(term("EQE_UCSU", "UC_CLIPP", "2030"),
               Dict("VAR_CLIBOX(CO2-PPM,ATM,2030)" => 0.5 / 2.13, box("CO2-ATM", "ATM", "2030") => 0.25, "VAR_UCT(UC_CLIPP,2030)" => -1), 0)
end

"demo12_cli with the data of demo12_abs, from run files; `edit` changes the state before ppm_ext.cli; generated when `gen`."
function cli_abs(; cli=true, abs=true, edit=identity, gen=true)
    t = read(joinpath(crafted_dir("demo12_cli"), "demo12_cli.run"), String)
    put(t, p) = (@test count(p[1], t) == 1; replace(t, p))
    abs && (t = put(put(t, "\$BATINCLUDE cli.dd\n" => "\$BATINCLUDE cli.dd\n\$BATINCLUDE abs.dd\n"), "\$SET CLI YES\n" => "\$SET CLI YES\n\$SET ABS YES\n"))
    cli || (t = put(put(t, "\$BATINCLUDE cli.dd\n" => ""), "\$SET CLI YES\n" => ""))
    dir = mktempdir()
    write(joinpath(dir, "both.run"), t)
    g = compile_run(joinpath(dir, "both.run"); dirs=[times_demo_dir(), crafted_dir("demo12_cli"), crafted_dir("demo12_abs")],
                    globals=Dict("RUN_NAME" => "demo12"))
    tm = TimesModel(write_dump(g, mktempdir(); source="both"); switches=maindrv_switches(g), reduce=true)
    for (_, name, f) in PRESOLVE_STEPS
        name == "ppm_ext_actef" && edit(tm)
        f(tm)
    end
    gen && generate!(tm)
    return tm
end

@testset "CLI YES with ABS YES: the rows of both, each as in its own run" begin
    both, cli, abs = cli_abs(), cli_abs(abs=false), cli_abs(cli=false)
    rows(tm) = Dict((u, k) => (func(JuMP.constraint_object(r).func, r), typeof(JuMP.constraint_object(r).set))
                    for (u, f) in tm.eqs.families for (k, r) in f.refs)
    b, c, a = rows(both), rows(cli), rows(abs)
    climate, reserve = filter(x -> startswith(x[1], "EQ_CLI"), keys(c)), filter(x -> startswith(x[1], "EQ_BS"), keys(a))
    @test length(climate) > 50 && length(reserve) > 1000
    @test !any(x -> startswith(x[1], "EQ_BS"), keys(c)) && !any(x -> startswith(x[1], "EQ_CLI"), keys(a))
    # every row of demo12_abs is there, unchanged; what comes with CLI is the climate, and the balance of TOTCO2 as an
    # equation with VAR_COMNET (coef_ext.cli L166-167); each such row is that of demo12_cli
    @test all(k -> haskey(b, k) && b[k] == a[k], keys(a))
    new = setdiff(keys(b), keys(a))
    @test climate ⊆ new && all(k -> b[k] == c[k], new)
    balance = setdiff(new, climate)
    @test !isempty(balance) && all(k -> k[1] == "EQE_COMBAL" && k[2][3] == "TOTCO2", balance)
    # the order of %EXTEND% (initmty.mod L466-469: CLI, DSC, VDA, ABS): mod_vars.cli before mod_vars.abs, equ_ext.cli
    # before equ_ext.vda and equ_ext.abs
    at(v, n) = something(findfirst(==(n), v))
    @test at(both.vars.order, "VAR_CLITOT") + 1 == at(both.vars.order, "VAR_CLIBOX") < at(both.vars.order, "VAR_COMLV") < at(both.vars.order, "VAR_BSPRS")
    e = both.eqs.order
    @test at(e, "EQE_COMBAL") < at(e, "EQ_CLITOT") < at(e, "EQ_CLIMAX") < at(e, "EQE_ACTEFF") < at(e, "EQ_BS00")
    # bounds of both
    low(v, k...) = JuMP.lower_bound(both.vars.families[v].refs[k])
    @test low("VAR_CLITOT", "CO2-GTC", "2030") == -15
    @test all(k -> JuMP.has_lower_bound(both.vars.families["VAR_BSPRS"].refs[k]) == JuMP.has_lower_bound(abs.vars.families["VAR_BSPRS"].refs[k]),
              abs.vars.families["VAR_BSPRS"].keys)
end

@testset "a reserve converted to a climate gas: coef_ext.abs L87-88 come after coef_ext.cli L164-167" begin
    # prep_ext.abs L10 puts the reserve in RC, which ppm_ext.cli L16 reads
    ghg(tm) = (g = gvalues(tm, "CM_GHGMAP", 3); g[("REG1", "FCRP", "CO2-GTC")] = 2.0; g[("REG1", "FCRP", "OWNGAS")] = 1.0;
               p = gvalues(tm, "CM_PPM", 1); p[("OWNGAS",)] = 1.0;
               register_uel!(tm.data, "OWNGAS"); gput!(tm, "CM_GHGMAP", g); gput!(tm, "CM_PPM", p))
    m, plain = cli_abs(edit=ghg), cli_abs(cli=false, gen=false)
    of(tm, n, N) = Set(k for k in gmembers(tm, n, N) if k[1] == "REG1" && k[3] == "FCRP")
    @test ("REG1", "FCRP") in gmembers(m, "RC", 2) && ("OWNGAS",) in gmembers(m, "CM_HISTS", 1)
    # coef_ext.cli L166 gives FCRP a balance at every timeslice of RTCS_VARC; L87 leaves those of BS_COMTS alone
    @test !isempty(of(plain, "RHS_COMBAL", 4)) && of(m, "RHS_COMBAL", 4) == of(plain, "RHS_COMBAL", 4)
    # coef_ext.vda L46-47, between the two, takes every record of RCS_COMBAL from a commodity without RHS_COMBAL: with the
    # balance of L166 FCRP keeps its 'N' (COM_LIM N), which makes no row
    fx(tm) = filter(k -> k[5] == "FX", of(tm, "RCS_COMBAL", 5))
    @test fx(m) == fx(plain) == of(plain, "RCS_COMBAL", 5)
    @test Set((k[1:4]..., "N") for k in fx(m)) == setdiff(of(m, "RCS_COMBAL", 5), fx(m))
    terms = row(m, "EQ_CLITOT", "CO2-GTC", "2010", "2010")[1]
    fcrp = [k[4] for k in of(m, "RTCS_VARC", 4) if k[2] == "2010"]
    @test !isempty(fcrp) && all(s -> terms["VAR_COMNET(REG1,2010,FCRP,$s)"] == 2.0, fcrp)
end

@testset "what generate! refuses" begin
    @test isempty(untranslated_families(CLI_M))
    m = deepcopy(CLI_M)
    m.switches["CLI"] = "NO"                               # declared, but not switched on in the table: not dropped without a word
    @test only(untranslated_families(m)).family == "(extension CLI)"
    m = deepcopy(CLI_M)
    m.switches["STAGES"] = "YES"
    @test any(u -> u.family == "(variant CLI)", untranslated_families(m))
end
