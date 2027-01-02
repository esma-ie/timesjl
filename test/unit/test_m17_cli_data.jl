# M1.7 change 8, part 1 (2 Jan 2027): the data of the climate extension, run option CLI YES: ppm_ext.cli L12-71,
# coef_ext.cli L15-219 and init_ext.vda L129, v4.9.8 (src/ext/cli/ppm_ext.jl, coef_ext.jl), and the TABLE statement that
# initmty.cli L120-133 needs (src/dd/ddparse.jl).
#
# The states are demo12's (CC BY 4.0; reference/dd/demo12_cli compiled from its DD files) with climate data made up here.
# Every expected value is worked out by hand, and where the code follows a yearly recurrence, from another form of the
# same quantity: a geometric sum, a matrix power, the mass that is conserved, the chord of the logarithm.
using Test, LinearAlgebra
using TIMES: TIMES, TimesModel, UnportedError, PRESOLVE_STEPS, compile_run, write_dump, maindrv_switches, times_demo_dir, gput!,
             gput_scalar!, gvalues, gmembers, register_uel!, ppm_ext_cli!, coef_ext_cli!, cli_yes, cli_exact, cli_unported,
             uc_cli_attr!, parse_dd, DDSymbol

const CLI_T = ["2005", "2010", "2015", "2020", "2030", "2050"]
# demo12_cli just before ppm_ext.cli, and before coef_ext.cli with nothing of the extension in it (CLI NO until there)
const CLI_P, CLI_C = let
    crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_cli")
    g = compile_run(joinpath(crafted, "demo12_cli.run"); dirs=[times_demo_dir(), crafted], globals=Dict("RUN_NAME" => "demo12"))
    dir = mktempdir()
    write_dump(g, dir; source="demo12_cli")
    tm = TimesModel(dir; switches=maindrv_switches(g), reduce=true)
    for n in ("CM_GHGMAP" => 3, "CM_MAXC" => 2, "CM_LINFOR" => 3, "CM_HISTORY" => 2, "CM_EXOFORC" => 1, "UC_CLI" => 5)
        gput!(tm, n[1], Dict{NTuple{n[2],String},Float64}())     # the case's own data out of the way
    end
    p = nothing
    for (_, name, f) in PRESOLVE_STEPS
        if name == "ppm_ext_actef"
            p = deepcopy(tm)
            tm.switches["CLI"] = "NO"
        end
        name == "coef_ext" && break
        f(tm)
    end
    tm.switches["CLI"] = "YES"
    p, tm
end
dimof(tm, n) = tm.data.dump.symbols[n].dimension
isaset(tm, n) = tm.data.dump.symbols[n].kind == :set
"A copy of `tm` with the records `data` (name => pairs of key and value, or keys of a set) added to what is there."
function with(tm, data)
    m = deepcopy(tm)
    for (n, recs) in data
        foreach(x -> foreach(l -> register_uel!(m.data, l), isaset(m, n) ? x : x[1]), recs)
        gput!(m, n, isaset(m, n) ? union(gmembers(m, n, dimof(m, n)), recs) : merge(gvalues(m, n, dimof(m, n)), Dict(k => Float64(v) for (k, v) in recs)))
    end
    return m
end
"ppm_ext.cli on the made-up data."
ppm(data...) = ppm_ext_cli!(with(CLI_P, data))
"ppm_ext.cli, and coef_ext.cli on its result; `calib` is the control CM_CALIB, `obj` the scalar ALTOBJ, `edit` changes the state between."
function coef(data...; calib="", obj=nothing, edit=identity)
    p = ppm(data...)
    c = deepcopy(CLI_C)
    foreach(l -> register_uel!(c.data, l), p.data.dump.uels)
    for (n, s) in p.data.dump.symbols
        (s.kind in (:set, :parameter) && (startswith(n, "CM_") || n in ("UC_CLI", "E", "UNCD1", "UNCD7"))) || continue
        gput!(c, n, isaset(p, n) ? gmembers(p, n, s.dimension) : gvalues(p, n, s.dimension))
    end
    c.switches["CM_CALIB"] = calib
    obj === nothing || gput_scalar!(c, "ALTOBJ", obj)
    edit(c)
    return coef_ext_cli!(c)
end
val(tm, n, k...) = get(gvalues(tm, n, length(k)), k, nothing)     # nothing: no record (0); 0.0: EPS
mem(tm, n) = gmembers(tm, n, dimof(tm, n))
const CH4 = "CM_GHGMAP" => [("REG1", "TOTCO2", "CH4-MT") => 1]
const CO2 = "CM_GHGMAP" => [("REG1", "TOTCO2", "CO2-GTC") => 0.5]

@testset "TABLE of a data file: two tables of one parameter, column positions" begin
    text = """
    PARAMETER P(*,*);
    TABLE P(*,*)
           AA      BBBBBB   C
    x      1       2.5      3
    y                4
    z      EPS              -1e1
    ;
    TABLE P(*,*) 'a text'
           AA   D
    y      7    8
    ;
    """
    dd = [d for d in parse_dd(text; source=true) if d isa DDSymbol]
    @test length(dd) == 3 && dd[3].text == "a text"
    recs = Dict(Tuple(x.labels) => (x.special === :eps ? 0.0 : x.value) for d in dd for x in d.records)
    @test recs == Dict(("x", "AA") => 1, ("x", "BBBBBB") => 2.5, ("x", "C") => 3, ("y", "BBBBBB") => 4, ("z", "AA") => 0.0,
                       ("z", "C") => -10, ("y", "AA") => 7, ("y", "D") => 8)
    # initmty.cli L120-133 as the run has them: %X1% is %EOTIME%; no value where the second table says nothing
    d = gvalues(CLI_P, "CM_DEFAULT", 2)
    @test length(d) == 79 && d[("2010", "CO2-LO")] == 19222 && d[("2200", "DELTA-LO")] == 0.505681 && d[("2200", "SIGMA3")] == 0.013246
    @test d[("0", "GAMMA")] == 3.81924 && !haskey(d, ("2200", "LAMBDA"))
end

@testset "the switch, and what stays refused" begin
    @test cli_yes(CLI_P) && cli_exact(CLI_P) && isempty(cli_unported(CLI_P))
    sw(d...) = (m = deepcopy(CLI_P); merge!(m.switches, Dict(d...)); m)
    # initmty.mod L466 has quotes: a blank or a tab beside YES, or quotes of its own, and the extension is not loaded (G119)
    for (v, loaded, exact) in (("YES", true, true), ("yes", true, false), ("Yes", true, false), ("YES ", false, true), (" YES", false, true),
                               ("YES\t", false, true), ("yes ", false, false), ("'YES'", false, true), ("NO", false, false))
        m = sw("CLI" => v)
        @test (cli_yes(m), cli_exact(m)) == (loaded, exact)
        @test any(contains("init_ext.vda L129"), TIMES.init_ext_vda_unported(m)) == (exact && !loaded)
    end
    for (n, v) in ("STAGES" => "YES", "SENSIS" => "yes", "SPINES" => "YES", "TIMESTEP" => "10")
        m = sw(n => v)
        @test length(cli_unported(m)) == 1 && occursin(n, only(cli_unported(m)))
        @test_throws UnportedError ppm_ext_cli!(m)
        @test isempty(cli_unported(sw(n => v, "CLI" => "NO")))
    end
    # a damage cost alone, of a commodity of the region or of a climate variable, puts nothing in RTC (eqdamage.mod L25)
    dam(c, more...) = with(CLI_P, ["DAM_COST" => [("REG1", "2010", c, "MEURO05") => 5], more...])
    stop(m) = (u = cli_unported(m); length(u) == 1 && occursin("DELTA-ATM", u[1]))
    @test isempty(cli_unported(dam("TOTCO2"))) && isempty(cli_unported(dam("DELTA-ATM")))
    # a damage quantity of a climate variable, EPS too, counts when the run has a damage cost at all, and with DAMAGE NO: L25, L75
    bq, tq = "DAM_BQTY" => [("REG1", "DELTA-ATM") => 0], "DAM_TQTY" => [("REG1", "2010", "DELTA-ATM") => 2]
    @test isempty(cli_unported(with(CLI_P, [bq, tq])))
    for q in (bq, tq), c in ("TOTCO2", "DELTA-ATM")
        @test stop(dam(c, q))
        m = dam(c, q)
        m.switches["DAMAGE"] = "NO"
        @test stop(m)
    end
    # the quantity of a commodity of the region, or of one region for another's cost
    @test isempty(cli_unported(dam("DELTA-ATM", "DAM_BQTY" => [("REG1", "TOTCO2") => 2]))) && stop(dam("DELTA-ATM", "DAM_BQTY" => [("REG2", "DELTA-ATM") => 2]))
    # a dump after eqdamage.mod, whose L38 removed an EPS quantity: RTC has the variable
    @test stop(dam("DELTA-ATM", "RTC" => [("REG1", "2010", "DELTA-ATM")]))
end

@testset "init_ext.vda L129: UC_ATTR of a user constraint with a climate term" begin
    m = with(CLI_P, ["UC_CLI" => [("AU_NUC_MaxCAP", "LHS", "REG1", "2010", "CO2-PPM") => 0.0, ("AU_NUC_MaxCAP", "RHS", "REG2", "0", "TOTCO2") => 1]])
    before = mem(m, "UC_ATTR")
    uc_cli_attr!(m)
    # EPS counts, and the side is RHS whatever that of the data; TOTCO2 is no member of CM_VAR here
    @test setdiff(mem(m, "UC_ATTR"), before) == Set([("REG1", "AU_NUC_MaxCAP", "RHS", "CLI", "YES")])
end

@testset "ppm_ext.cli L15-19: conversions and the user's own gases" begin
    m = ppm("IRE_CCVT" => [("REG1", "TOTCO2", "REG1", "CO2-GTC") => 0.3, ("REG2", "TOTCO2", "REG2", "CO2-GTC") => 0.4,
                           ("REG1", "TOTCO2", "REG2", "CH4-MT") => 9],
            "CM_GHGMAP" => [("REG2", "TOTCO2", "CO2-GTC") => 0.0, ("REG1", "INDCO2", "TRACO2") => 2, ("REG1", "INDCO2", "AGRCO2") => 2],
            "CM_PPM" => [("TRACO2",) => 1.5])
    # the user's EPS stays; a conversion to another region counts not
    @test gvalues(m, "CM_GHGMAP", 3) == Dict(("REG1", "TOTCO2", "CO2-GTC") => 0.3, ("REG2", "TOTCO2", "CO2-GTC") => 0.0,
                                             ("REG1", "INDCO2", "TRACO2") => 2, ("REG1", "INDCO2", "AGRCO2") => 2)
    # TRACO2 has a CM_PPM and becomes a gas; AGRCO2 has none
    @test mem(m, "CM_EMIS") == Set([("CO2-GTC",), ("TRACO2",)])
    @test ("TRACO2",) in mem(m, "CM_HISTS") && !(("AGRCO2",) in mem(m, "CM_HISTS"))
    @test mem(m, "CM_REBOX") == Set([("CM-ATM", "ATM"), ("CM-UP", "UP"), ("CM-LO", "LO")])
end

@testset "ppm_ext.cli L21-45: coupled gases, life times" begin
    # CH4-MT makes a gas TRACO2; the impact is 0.2 in 2010 and 0.4 in 2020
    m = ppm(CH4, "CM_COUPLE" => [("CH4-MT", "2010", "TRACO2", "N") => 0.2, ("CH4-MT", "2020", "TRACO2", "N") => 0.4,
                                 ("CH4-MT", "2015", "TRACO2", "ATM") => 99, ("CH4-MT", "2010", "AGRCO2", "FX") => 5],
            "CM_DECAY" => [("N2O-MT", "UP") => 0.02])
    c = gvalues(m, "CM_COUPLE", 4)
    @test [c[("CH4-MT", t, "TRACO2", "ATM")] for t in CLI_T] ≈ [0.2, 0.2, 0.3, 0.4, 0.4, 0.4]     # interpolated, flat outside
    @test all(k -> k[4] in ("ATM", "FX") && k[3] == "TRACO2", keys(c))             # 'N' is gone, and the pair without 'ATM'
    @test all(t -> c[("CH4-MT", t, "TRACO2", "FX")] == 1, CLI_T)                     # the new gas: reference life term 1
    @test val(m, "CM_PPM", "TRACO2") == 1 && val(m, "CM_STAT0", "TRACO2", "LIFE") == 1 && val(m, "CM_DECAY", "TRACO2", "ATM") == 1
    @test ("TRACO2",) in mem(m, "CM_EMIS") && ("CH4-MT", "TRACO2", "ATM") in mem(m, "CM_COUPMAP")
    @test val(m, "CM_STAT0", "N2O-MT", "LIFE") ≈ 50 && val(m, "CM_STAT0", "CH4-MT", "LIFE") == 7.2
    # a commodity as the agent: its impact goes to the gases of its CM_GHGMAP, with the other qualifiers
    m = ppm(CH4, "CM_COUPLE" => [("TOTCO2", "2010", "N2O-MT", "N") => 0.7, ("TOTCO2", "2010", "N2O-MT", "FX") => 3],
            "CM_DECAY" => [("N2O-MT", "ATM") => 0.01])
    @test val(m, "CM_COUPLE", "CH4-MT", "2010", "N2O-MT", "ATM") == 0.7 && val(m, "CM_COUPLE", "CH4-MT", "2010", "N2O-MT", "FX") == 3
    @test val(m, "CM_COUPLE", "TOTCO2", "2010", "N2O-MT", "FX") === nothing
    # N2O-MT had no conversion: without a decay of the user it is a new agent, with decay 1 and the reference life term 1
    m = ppm(CH4, "CM_COUPLE" => [("TOTCO2", "2010", "N2O-MT", "N") => 0.7, ("TOTCO2", "2010", "N2O-MT", "FX") => 3])
    @test val(m, "CM_DECAY", "N2O-MT", "ATM") == 1 && val(m, "CM_COUPLE", "CH4-MT", "2010", "N2O-MT", "FX") == 1
    # the statistics: N is ATM; the temperature's are those of FORCING
    m = ppm("CM_STATS" => [("CO2-GTC", "2000", "N") => 7, ("DELTA", "2000", "LO") => 0.1, ("DELTA", "2000", "LIFE") => 4])
    @test val(m, "CM_STATS", "CO2-GTC", "2000", "ATM") == 7 && val(m, "CM_STATS", "FORCING", "2000", "LO") == 0.1
    @test val(m, "CM_STATS", "FORCING", "2000", "LIFE") === nothing
end

@testset "ppm_ext.cli L48-71: forcing functions, calibration values, constants" begin
    own = ["CM_GHGMAP" => [("REG1", "TOTCO2", "TRACO2") => 1, ("REG1", "TOTCO2", "CH4-MT") => 1], "CM_PPM" => [("TRACO2",) => 1]]
    lin = "CM_LINFOR" => [("2010", "TRACO2", "N") => 0.1, ("2010", "CH4-MT", "N") => 0.1, ("2010", "CO2-GTC", "N") => 0.1]
    m = ppm(own..., lin)
    # CH4-MT has its FORC-CH4 (initmty.cli L74), CO2-GTC is no gas of this run
    @test ("TRACO2", "TRACO2") in mem(m, "CM_FORCMAP") && !(("CH4-MT", "CH4-MT") in mem(m, "CM_FORCMAP"))
    @test mem(m, "CM_OFOR") == Set([("FORC-CH4",), ("FORC-N2O",), ("FORC-FGS",), ("TRACO2",)])
    @test mem(ppm(own...), "CM_OFOR") == Set([("FORC-CH4",), ("FORC-N2O",), ("FORC-FGS",)])
    # CO2-GTC with a slope has its FORC-CO2 (initmty.cli L74; L53 says the same once more)
    m = ppm("CM_GHGMAP" => [("REG1", "TOTCO2", "CO2-GTC") => 1, ("REG1", "TOTCO2", "TRACO2") => 1], "CM_PPM" => [("TRACO2",) => 1], lin)
    @test ("TRACO2",) in mem(m, "CM_OFOR") && !(("CO2-GTC",) in mem(m, "CM_OFOR")) && !(("CO2-GTC", "CO2-GTC") in mem(m, "CM_FORCMAP"))
    k(m, n) = val(m, "CM_CONST", n)
    m = ppm()
    @test k(m, "GAMMA") == 3.81924 && k(m, "CS") == 3 && k(m, "LAMBDA") ≈ 1.27308     # GAMMA/CS, not the table's 1.2731
    @test k(m, "EXT-EOH") == -1 && k(m, "BEOHMOD") == 20
    @test val(m, "CM_HISTORY", "2005", "CO2-UP") == 793 && val(m, "CM_HISTORY", "2024", "DELTA-ATM") == 1.34
    @test val(m, "CM_HISTORY", "2200", "CO2-UP") === nothing                          # YEAR-2: not the values at %EOTIME%
    # CALIBSET 1: the other set, at the first milestone year alone
    m = ppm("CM_CONST" => [("CALIBSET",) => 1])
    @test k(m, "GAMMA") == 3.70426 && k(m, "LAMBDA") ≈ 3.70426 / 3 && val(m, "CM_HISTORY", "2005", "CO2-UP") == 1600
    @test val(m, "CM_HISTORY", "2010", "CO2-UP") === nothing
    # the user's history of CO2-ATM takes the default's place, in all years; the user's constants stay
    m = ppm("CM_HISTORY" => [("2000", "CO2-ATM") => 700], "CM_CONST" => [("SIGMA1",) => 0.05, ("LAMBDA",) => 2, ("EXT-EOH",) => 0])
    @test val(m, "CM_HISTORY", "2005", "CO2-ATM") === nothing && val(m, "CM_HISTORY", "2005", "CO2-LO") == 19217
    @test k(m, "SIGMA1") == 0.05 && k(m, "CO2-ATM") === 0.0
    @test k(m, "LAMBDA") ≈ 1.27308                                                   # CS has its default: the user's LAMBDA gives way
    @test k(m, "EXT-EOH") == maximum(v for ((y,), v) in gvalues(CLI_P, "E", 1) if y != "0")
    # an EPS is a 0 that no default replaces
    m = ppm("CM_CONST" => [("CS",) => 0, ("LAMBDA",) => 2, ("GAMMA",) => 0])
    @test k(m, "GAMMA") ≈ 5.5 * log(2) && k(m, "CS") ≈ 5.5 * log(2) / 2 && k(m, "LAMBDA") ≈ 2
end

@testset "coef_ext.cli L15-51: the calibration year and the start values" begin
    hist = "CM_HISTORY" => [("2000", "CO2-ATM") => 700, ("2010", "CO2-ATM") => 800]
    m = coef(CO2, CH4, hist)
    @test val(m, "CM_CALIB") == 1
    @test val(m, "CM_STAT0", "CO2-GTC", "ATM") ≈ 740 && val(m, "CM_STAT0", "CO2-GTC", "UP") == 793      # 2004
    @test val(m, "CM_STAT0", "CH4-MT", "ATM") ≈ 3051 && val(m, "CM_STAT0", "FORCING", "LO") == 0.13
    # CM_STATS is a concentration for the gases but CO2-GTC, and goes before CM_HISTORY
    m = coef(CO2, CH4, hist, "CM_STATS" => [("CH4-MT", "2000", "ATM") => 1000, ("CO2-GTC", "2000", "ATM") => 650])
    @test val(m, "CM_STAT0", "CH4-MT", "ATM") ≈ 2840 && val(m, "CM_STAT0", "CO2-GTC", "ATM") ≈ 650
    # a statistic given as N is the atmosphere's; N is no box of its own in CM_STAT0 (L32)
    m = coef(CO2, "CM_STATS" => [("CO2-GTC", "2000", "N") => 650])
    @test val(m, "CM_STAT0", "CO2-GTC", "ATM") ≈ 650 && val(m, "CM_STAT0", "CO2-GTC", "N") === nothing
    # CM_CALIB B: from the start of the first period; with B 2002 and M 2005 four years, to 2001. M: EPS, 2005 itself
    early(c) = gput!(c, "B", merge(gvalues(c, "B", 1), Dict(("2005",) => 2002.0)))
    m = coef(CO2, hist; calib="b", edit=early)
    @test val(m, "CM_CALIB") == 4 && val(m, "CM_STAT0", "CO2-GTC", "ATM") ≈ 710 && val(m, "CM_LED", "2005") == 4
    m = coef(CO2, hist; calib="M")
    @test val(m, "CM_CALIB") === 0.0 && val(m, "CM_STAT0", "CO2-GTC", "ATM") ≈ 750
    # a gas without CM_PHI of its own: one box with the decay; its reservoir is that of its CM_ATMAP
    m = coef("CM_GHGMAP" => [("REG1", "TOTCO2", "TRACO2") => 1], "CM_PPM" => [("TRACO2",) => 2], "CM_DECAY" => [("TRACO2", "N") => 0.25])
    @test val(m, "CM_PHI", "TRACO2", "ATM", "ATM") == 0.75 && ("TRACO2", "TRACO2", "ATM") in mem(m, "CM_BOXMAP")
    @test val(m, "CM_PHI", "TRACO2", "UP", "UP") === nothing                              # a box the gas has not (L137)
    # L43-50: coupling to N2O-MT. N is (reference + upper box / life) * decay / ppm of the agent
    m = coef(CH4, "CM_GHGMAP" => [("REG1", "TOTCO2", "N2O-MT") => 1], "CM_COUPLE" => [("CH4-MT", "2010", "N2O-MT", "N") => 0.5])
    @test val(m, "CM_COUPLE", "CH4-MT", "2030", "N2O-MT", "FX") ≈ 382 * 0.0087          # start mass times decay
    @test val(m, "CM_COUPLE", "CH4-MT", "2030", "N2O-MT", "N") ≈ (382 * 0.0087 + 2109 / 121) * 0.0087 / 2.84
    @test ("N2O-MT", "N2O-MT", "N") in mem(m, "CM_BOXMAP") && val(m, "CM_DECAY", "N2O-MT", "N") == 0.0087
    # OPTION CM_COUPMAP < CM_COUPLE: the rightmost index of each name: the gas first, then the agent
    @test ("N2O-MT", "CH4-MT", "ATM") in mem(m, "CM_COUPMAP") && !(("CH4-MT", "N2O-MT", "ATM") in mem(m, "CM_COUPMAP"))
end

@testset "coef_ext.cli L54-78: what is modelled" begin
    kinds(data...) = (m = coef(data...); (mem(m, "CM_KIND"), mem(m, "CM_TKIND")))
    co2, forc = ("CO2-GTC",), ("FORCING",)
    @test kinds(CO2) == (Set([co2]), Set([co2]))                                        # one gas, no limit: no forcing
    @test kinds(CO2, CH4)[1] == Set([co2, ("CH4-MT",), forc])                            # two gases
    @test kinds(CO2, "CM_MAXC" => [("2050", "DELTA-ATM") => 2])[1] == Set([co2, forc])   # a temperature limit
    @test kinds(CO2, "UC_CLI" => [("AU_NUC_MaxCAP", "RHS", "REG1", "2010", "CO2-PPM") => 1])[1] == Set([co2, forc])
    @test kinds(CO2, "CM_MAXC" => [("2050", "FORC-CH4") => 2]) == (Set([co2]), Set([co2, ("FORC-CH4",)]))
    # L78: a damage quantity of the forcing, in a run with a damage cost; without one the line is not compiled. FORCING is
    # a commodity of the region here: if not, eqdamage.mod L25 is reached, which is refused
    bqty, cost = "DAM_BQTY" => [("REG1", "FORCING") => 2], "DAM_COST" => [("REG1", "2010", "TOTCO2", "MEURO05") => 5]
    function with_dam(x...; rc=[("REG1", "FORCING")])
        edit(c) = for (n, r) in ("RC" => rc, x...)
            foreach(k -> foreach(l -> register_uel!(c.data, l), k isa Pair ? k[1] : k), r)
            gput!(c, n, isaset(c, n) ? union(gmembers(c, n, dimof(c, n)), r) : Dict(k => Float64(v) for (k, v) in r))
        end
        mem(coef(CO2; edit), "CM_KIND")
    end
    @test with_dam(bqty, cost) == Set([co2, forc]) && with_dam(bqty) == with_dam(cost) == Set([co2])
    @test with_dam(bqty, "OBV" => [("OBJDAM",)]) == Set([co2, forc])      # DEFINED by an empty data statement (eqdamage.mod L72)
    @test_throws UnportedError with_dam(bqty, cost; rc=NTuple{2,String}[])
    m = coef(CO2, CH4)
    # the Kyoto basket and the total take every gas of a CM_PPM; a forcing function of a gas that is not modelled stays as data
    f = mem(m, "CM_FORCMAP")
    @test all(k -> k in f, [("FORC-KYO", "CO2-GTC"), ("FORC-KYO", "CH4-MT"), ("FORCING", "N2O-MT"), ("FORCING", "FORC-FGS")])
    @test !(("FORCING", "FORC-CO2") in f)
    # with the F-gases modelled FORC-FGS is the forcing of a gas: no longer a part of the totals beside the gas itself (L76)
    f = mem(coef(CO2, "CM_GHGMAP" => [("REG1", "TOTCO2", "FGS-MT") => 1], "CM_PPM" => [("FGS-MT",) => 1], "CM_DECAY" => [("FGS-MT", "N") => 0.1]), "CM_FORCMAP")
    @test ("FORC-FGS", "FGS-MT") in f && ("FORCING", "FGS-MT") in f && !any(k -> k[2] == "FORC-FGS", f)
end

@testset "coef_ext.cli L82-109, L169-174: years beyond the horizon" begin
    no = coef(CO2)
    @test gvalues(no, "CM_LED", 1) == Dict(("2005",) => 1, ("2010",) => 5, ("2015",) => 5, ("2020",) => 5, ("2030",) => 10, ("2050",) => 20)
    @test all(t -> val(no, "CM_EVAR", "CO2-GTC", t) == 1, CLI_T)                          # L109
    @test mem(no, "PRET") == Set(zip(CLI_T[2:end], CLI_T[1:end-1]))
    # EXT-EOH 2100 and steps of 25 years; a CO2 emission limit of 6 in 2120 is an emission given after the horizon, one
    # before EXT-EOH (2080) adds no year (L90)
    m = coef(CO2, "CM_CONST" => [("EXT-EOH",) => 2100, ("BEOHMOD",) => 25], "CM_MAXC" => [("2080", "CO2-GTC") => 7, ("2120", "CO2-GTC") => 6, ("2030", "CO2-GTC") => 9])
    led = gvalues(m, "CM_LED", 1)
    @test Dict(k[1] => v for (k, v) in led if !(k[1] in CLI_T)) == Dict("2075" => 25, "2100" => 25, "2120" => 20)
    @test val(m, "CM_BEMI", "CO2-GTC", "2120") == 6 && val(m, "CM_BEMI", "CO2-GTC", "2100") === 0.0
    @test val(m, "CM_EVAR", "CO2-GTC", "2075") == 1 && val(m, "CM_EVAR", "CO2-GTC", "2120") === 0.0
    @test val(m, "CM_MAXC", "2120", "CO2-GTC") === nothing && val(m, "CM_MAXC", "2030", "CO2-GTC") == 9
    # SUPERYR(T,LL): the years a period's row stands for, up to its milestone year, and the last one for all years after
    s = mem(m, "SUPERYR")
    @test ("2010", "2006") in s && ("2010", "2010") in s && ("2015", "2011") in s && !(("2010", "2011") in s)
    @test ("2050", "2031") in s && ("2050", "2120") in s && ("2050", "2200") in s && !(("2030", "2031") in s)
    # a yearly emission of CO2: the three-box matrix between 2050 and 2075, by matrix power
    phi = [1-0.0578 0.0529 0; 0.0578 1-0.0529-0.0102 0.00037; 0 0.0102 1-0.00037]
    aa(m, k, y, b) = [something(val(m, "CM_AA", k, y, "1", i, j), 0.0) for i in b, j in b]
    vec_(m, n, k, y, b) = [something(val(m, n, k, y, "1", i), 0.0) for i in b]
    box = ("ATM", "UP", "LO")
    A = aa(m, "CO2-GTC", "2075", box)
    @test sum(A; dims=1) ≈ ones(1, 3) && (A ≈ phi^25 || A ≈ permutedims(phi)^25)          # mass is conserved
    bb, cc = vec_(m, "CM_BB", "CO2-GTC", "2075", box), vec_(m, "CM_CC", "CO2-GTC", "2075", box)
    @test sum(bb) + sum(cc) ≈ 25 && sum(cc) ≈ 12                                          # weights i/25, i = 0:24
end

@testset "coef_ext.cli L111-161: the transport matrices" begin
    d = 0.0925                                                                           # PHI-CH4
    geo(a, b) = ((1 - d)^a - (1 - d)^b) / d                                                 # the sum of (1-d)^i, i = a:b-1
    m = coef(CO2, CH4)
    g(n, y, b...) = val(m, n, "CH4-MT", y, "1", b...)
    # 2010: 5 years, of which the emissions of 2010 hold from B = 2008 on (3) and those of 2005 before (2);
    # 2050: 20 years, B 2041: 10 and 10; 2005: one year of its own emissions
    @test gvalues(m, "B", 1)[("2010",)] == 2008 && gvalues(m, "B", 1)[("2050",)] == 2041
    @test g("CM_AA", "2010", "ATM", "ATM") ≈ (1 - d)^5 && g("CM_BB", "2010", "ATM") ≈ geo(0, 3) && g("CM_CC", "2010", "ATM") ≈ geo(3, 5)
    @test g("CM_AA", "2050", "ATM", "ATM") ≈ (1 - d)^20 && g("CM_BB", "2050", "ATM") ≈ geo(0, 10) && g("CM_CC", "2050", "ATM") ≈ geo(10, 20)
    @test g("CM_AA", "2005", "ATM", "ATM") ≈ 1 - d && g("CM_BB", "2005", "ATM") == 1 && g("CM_CC", "2005", "ATM") === nothing
    # CO2: what a year's emission puts in the air goes on into the ocean; nothing is lost
    for (y, z, n) in (("2010", 5, 3), ("2050", 20, 10))
        tot(s) = sum(something(val(m, s, "CO2-GTC", y, "1", b), 0.0) for b in ("ATM", "UP", "LO"))
        @test tot("CM_BB") ≈ n && tot("CM_CC") ≈ z - n
        for j in ("ATM", "UP", "LO")
            @test sum(something(val(m, "CM_AA", "CO2-GTC", y, "1", i, j), 0.0) for i in ("ATM", "UP", "LO")) ≈ 1
        end
    end
    @test val(m, "CM_AA", "CO2-GTC", "2005", "1", "UP", "ATM") == 0.0578 && val(m, "CM_AA", "CO2-GTC", "2005", "1", "ATM", "UP") == 0.0529
    # the temperature: two boxes, the forcing on a line between the milestone years
    s1, s2, s3, l = 0.0843, 0.9621, 0.006, 3.81924 / 3
    S = [1-s1*(l+s2) s1*s2; s3 1-s3]
    A = [val(m, "CM_AA", "FORCING", "2030", "1", i, j) for i in ("ATM", "LO"), j in ("ATM", "LO")]
    @test A ≈ S^10
    # the sums by the inverse: of S^i over 0:9 it is (I-S^10)/(I-S)
    allsum = s1 * ((I - S^10) / (I - S))[:, 1]
    bb, cc = ([val(m, n, "FORCING", "2030", "1", i) for i in ("ATM", "LO")] for n in ("CM_BB", "CM_CC"))
    @test bb + cc ≈ allsum && cc ≈ s1 * sum(i / 10 * S^i for i in 0:9)[:, 1]
    # OBJ LIN (ALTOBJ 3): the emissions are on a line too; the first period has its own alone
    m = coef(CO2, CH4; obj=3)
    @test g("CM_AA", "2010", "ATM", "ATM") ≈ (1 - d)^5
    @test g("CM_BB", "2010", "ATM") + g("CM_CC", "2010", "ATM") ≈ geo(0, 5)
    @test g("CM_CC", "2010", "ATM") ≈ ((1 - d) + 2 * (1 - d)^2 + 3 * (1 - d)^3 + 4 * (1 - d)^4) / 5
    @test g("CM_BB", "2005", "ATM") == 1
end

@testset "coef_ext.cli L164-167: the balances of the emissions" begin
    m = coef("CM_CO2GTC" => [("REG2", "TOTCO2") => 0.2])
    @test val(m, "CM_GHGMAP", "REG2", "TOTCO2", "CO2-GTC") == 0.2
    new = setdiff(mem(m, "RHS_COMBAL"), mem(CLI_C, "RHS_COMBAL"))
    @test new == setdiff(Set(k for k in mem(CLI_C, "RTCS_VARC") if k[1] == "REG2" && k[3] == "TOTCO2"), mem(CLI_C, "RHS_COMBAL"))
    @test all(k -> ((k..., "FX") in mem(m, "RCS_COMBAL")), [k for k in mem(CLI_C, "RTCS_VARC") if k[1] == "REG2" && k[3] == "TOTCO2"])
    # a gas with a conversion but no model of its own changes nothing
    @test mem(coef("CM_GHGMAP" => [("REG1", "TOTCO2", "N2O-PPB") => 1]), "RHS_COMBAL") == mem(CLI_C, "RHS_COMBAL")
end

@testset "coef_ext.cli L179-219: limits and forcing functions" begin
    x0, g = 591.7, 3.81924                                                               # CO2-PREIND, GAMMA
    maxc(y, data...) = val(coef(CO2, data...), "CM_MAXC", y, "CO2-PPM")
    @test maxc("2030", "CM_MAXCO2C" => [("2030",) => 1065]) ≈ 500                          # a mass, GtC
    @test maxc("2020", "CM_MAXCO2C" => [("2030",) => 1065]) === nothing                    # no interpolation by default (-1)
    @test maxc("2030", "CM_MAXC" => [("2030", "CO2-ATM") => 2]) ≈ 2x0 / 2.13               # relative to CO2-PREIND
    @test maxc("2030", "CM_MAXC" => [("2030", "CO2-ATM") => 2, ("2030", "CO2-PPM") => 480]) == 480        # the lower one
    # a forcing limit where the forcing is not modelled: GAMMA W/m2 above the exogenous 0.4 is a doubling
    exo = "CM_EXOFORC" => [("2010",) => 0.4]
    @test maxc("2030", exo, "CM_MAXC" => [("2030", "FORCING") => g + 0.4]) ≈ 2x0 / 2.13
    @test maxc("2030", CH4, exo, "CM_MAXC" => [("2030", "FORCING") => g + 0.4]) === nothing               # modelled: EQ_CLIMAX
    @test val(coef(CO2, "CM_MAXC" => [("2004", "CO2-PPM") => 400]), "CM_MAXC", "2004", "CO2-PPM") === nothing   # before the first period
    # CO2's forcing GAMMA*log2(x/x0) between LO and UP, given for CO2-PPM in ppm
    m = coef(CO2, CH4, "CM_LINFOR" => [("2010", "CO2-PPM", "LO") => 380, ("2010", "CO2-PPM", "UP") => 560, ("2010", "CO2-PPM", "N") => 9])
    p0 = x0 / 2.13
    f(x) = g * log2(x / p0)
    n, c = val(m, "CM_LINFOR", "2030", "CO2-GTC", "N"), val(m, "CM_LINFOR", "2030", "CO2-GTC", "FX")
    @test n ≈ (f(560) - f(380)) / (560 - 380)                                            # the slope of the chord
    t = g / log(2) / n                                                                   # the point where the curve has that slope
    @test n * t + c - f(t) ≈ -(n * 380 + c - f(380)) && f(t) > n * t + c                  # the line halfway: the same error at both
    # relative to the pre-industrial mass, under CO2-ATM: the same line
    m2 = coef(CO2, CH4, "CM_LINFOR" => [("2010", "CO2-ATM", "LO") => 380 / p0, ("2010", "CO2-ATM", "UP") => 560 / p0])
    @test val(m2, "CM_LINFOR", "2030", "CO2-GTC", "N") ≈ n && val(m2, "CM_LINFOR", "2030", "CO2-GTC", "FX") ≈ c
    # the exogenous forcing: the user's, else a line from 1995 up to 1.15
    @test val(coef(CO2, exo), "CM_EXOFORC", "2050") == 0.4
    m = coef(CO2, CH4)
    @test val(m, "CM_EXOFORC", "2010") ≈ 0.005475 && val(m, "CM_EXOFORC", "2040") ≈ 0.409425 && val(coef(CO2), "CM_EXOFORC", "2100") == 1.15
end

@testset "a condition on a sum reads its value, not whether a record exists (coef_ext.cli L54, L63, L78, L219)" begin
    line(y) = -0.1965 + 0.013465 * (y - 1995)                                            # L219, below its cap of 1.15
    exo(d...) = coef(CO2, "CM_EXOFORC" => [(y,) => v for (y, v) in d])
    opt = "0" => 1                                                                       # interpolation only: no value outside the data
    default(m) = all(y -> val(m, "CM_EXOFORC", y) ≈ line(parse(Int, y)), ("2005", "2007", "2010", "2040", "2050"))
    # L219: the user's values at the milestone years cancel: the default line, in every year
    @test default(exo(opt, "2005" => 0.5, "2010" => -0.5))
    # 2015 is interpolated, 1.5: -4.5 + 1 + 1.5 + 2 = 0
    @test default(exo(opt, "2005" => -4.5, "2010" => 1, "2020" => 2))
    # the same without the cancelling value: the user's
    m = exo(opt, "2005" => -4, "2010" => 1, "2020" => 2)
    @test val(m, "CM_EXOFORC", "2015") == 1.5 && val(m, "CM_EXOFORC", "2005") == -4 && val(m, "CM_EXOFORC", "2030") === nothing
    # a value between the milestone years is not in the sum: no value at one, so the default
    @test default(exo(opt, "2007" => 0.5))
    # EPS alone is a sum of EPS, which is true: the user's zero stays (GAMS 54.6.1, as for G6)
    m = exo("2010" => 0)
    @test all(t -> val(m, "CM_EXOFORC", t) === 0.0, CLI_T)
    # EPS after two values that cancel leaves EPS, before them it is lost in the sum
    m = exo(opt, "2005" => 0.5, "2010" => -0.5, "2015" => 0)
    @test val(m, "CM_EXOFORC", "2005") == 0.5 && val(m, "CM_EXOFORC", "2015") === 0.0
    @test default(exo(opt, "2005" => 0, "2010" => 0.5, "2015" => -0.5))
    # L54: a CM_PHI of CO2 that cancels gets the four defaults, one that does not gets none
    phi(x) = coef(CO2, "CM_PHI" => [("CO2-GTC", "ATM", "UP") => 0.25, ("CO2-GTC", "UP", "ATM") => x])
    @test val(phi(-0.25), "CM_PHI", "CO2-GTC", "ATM", "UP") == 0.0529 && val(phi(-0.25), "CM_PHI", "CO2-GTC", "LO", "UP") == 0.0102
    @test val(phi(-0.5), "CM_PHI", "CO2-GTC", "ATM", "UP") == 0.25 && val(phi(-0.5), "CM_PHI", "CO2-GTC", "LO", "UP") === nothing
    # L63: the same for a gas with a decay
    gas(x) = coef("CM_GHGMAP" => [("REG1", "TOTCO2", "TRACO2") => 1], "CM_PPM" => [("TRACO2",) => 2], "CM_DECAY" => [("TRACO2", "N") => 0.25],
                  "CM_PHI" => [("TRACO2", "ATM", "ATM") => 0.5, ("TRACO2", "ATM", "UP") => x])
    @test val(gas(-0.5), "CM_PHI", "TRACO2", "ATM", "ATM") == 0.75 && val(gas(-0.25), "CM_PHI", "TRACO2", "ATM", "ATM") == 0.5
    # L78: the damage quantities of the forcing and the temperature are added before the test
    function forced(f, t)
        q = Dict(k => Float64(v) for (k, v) in (("REG1", "FORCING") => f, ("REG1", "DELTA-ATM") => t) if v !== nothing)
        edit(c) = (gput!(c, "RC", union(gmembers(c, "RC", 2), keys(q))); gput!(c, "DAM_BQTY", q);
                   gput!(c, "DAM_COST", Dict(("REG1", "2010", "TOTCO2", "MEURO05") => 5.0)))
        ("FORCING",) in mem(coef(CO2; edit), "CM_KIND")
    end
    @test !forced(2, -2) && forced(2, -1) && forced(0, nothing) && forced(0, -2)
end

@testset "a run without CLI" begin
    m = deepcopy(CLI_P)
    m.switches["CLI"] = "NO"
    before = Dict(n => gvalues(m, n, dimof(m, n)) for n in ("CM_CONST", "CM_HISTORY", "CM_STAT0"))
    TIMES.ppm_ext_actef!(m)
    @test all(n -> gvalues(m, n, dimof(m, n)) == before[n], keys(before))
end
