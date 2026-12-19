# M1.3 change 69b (18 Dec 2026): damage costs as elastic supply curves from a base run (DAM_ELAST 'N').
# The base run writes DAM_COEF and DAM_TVOC beside the base prices (wrtbprice.mod L21-25,
# `bprice_dam_records`, `write_bprice`); the next run loads them (readbprice.mod L24-25, the compile step)
# and makes damage costs of them (L37-45, `readbprice_dam!`). GAMS: v4.9.8.
#
# 1. The written records on a state set by hand (TRACKC's three tests, EPS, the sum of L25).
# 2. The base folder round-trips: what `write_bprice` writes reads back as written; without DAM_ELAST
#    'N' data the folder is the one change 69 wrote (the same files).
# 3. The read on a state set by hand (L39-45: TRACKC, DAM_COST, DAM_TQTY, the clears).
# 4. The chain from the DD files, TIMES.jl alone: demo12_dambase solved and its folder written, then
#    demo12_damed compiled with that folder (the compile's \$LOAD, readbprice.mod L24-25), its damage
#    costs made and its model solved. The check against GAMS is 5 and the layers 1 to 3 of
#    demo12_damed (scripts/m13_gate.jl), once the GAMS references exist.
# 5. With ENV["TIMESJL_BPRICE_REFERENCE"] a GAMS reference folder of an elastic demand base run
#    (<model>/<variant>, e.g. TIMES_Demo-demo12_dambase/reduce_off): GAMS's own marginals and levels
#    (final/) through `bprice_records` and `bprice_dam_records` give GAMS's SOL_BPRICE, DAM_COEF and
#    DAM_TVOC (final/, as wrtbprice.mod left them) at 1e-9.
using Test
import JuMP
using TIMES: TimesModel, Reference, GNum, GEPS, GZERO, gput!, gparam, gset, gv, bprice_records, bprice_dam_records,
             write_bprice, readbprice!, readbprice_dam!, damage_on, run_model, times_demo_dir

const DAM_FIX = joinpath(@__DIR__, "..", "fixtures", "demo12_dam_presolve")
const CRAFTED = joinpath(@__DIR__, "..", "..", "reference", "dd")

# demo12_dam's pre-solve state (fixture) with the symbols of these tests set by hand
function dam_state(; switches=Dict{String,String}())
    tm = TimesModel(DAM_FIX; switches=switches)
    gput!(tm, "RC", Set([("REG1", "COA"), ("REG1", "GAS"), ("REG1", "OIL"), ("REG2", "ELC"), ("REG2", "TOTCO2")]))
    gput!(tm, "DAM_ELAST", Dict(("REG1", "COA", "N") => 1.0, ("REG1", "GAS", "N") => 1.0, ("REG1", "OIL", "N") => 2.0,
                                ("REG2", "ELC", "N") => 0.0 #= EPS =#, ("REG2", "TOTCO2", "N") => 1.0, ("REG1", "BIO", "N") => 1.0,
                                ("REG1", "COA", "LO") => 1.0))
    gput!(tm, "DAM_BQTY", Dict(("REG2", "TOTCO2") => 40000.0))
    # GAS has a damage cost in a milestone year (L22: not written); OIL only in 2006, not a milestone year
    gput!(tm, "DAM_COST", Dict(("REG1", "2020", "GAS", "MEuro05") => 0.5, ("REG1", "2006", "OIL", "MEuro05") => 0.5))
    gput!(tm, "RTCS_VARC", Set([("REG1", "2010", "COA", "ANNUAL"), ("REG1", "2020", "COA", "ANNUAL"),
                                ("REG1", "2010", "GAS", "ANNUAL"), ("REG1", "2010", "OIL", "ANNUAL"),
                                ("REG2", "2010", "ELC", "SD"), ("REG2", "2010", "ELC", "SN"), ("REG2", "2020", "ELC", "SD"),
                                ("REG2", "2010", "TOTCO2", "ANNUAL")]))
    gput!(tm, "RTC", Set([("REG1", "2010", "COA"), ("REG1", "2020", "COA"), ("REG1", "2030", "COA"), ("REG1", "2010", "GAS"),
                          ("REG1", "2010", "OIL"), ("REG2", "2010", "ELC"), ("REG2", "2020", "ELC"), ("REG2", "2010", "TOTCO2")]))
    return tm
end

const MARG = Dict(("REG1", "2010", "COA", "ANNUAL") => 8.0, ("REG1", "2020", "COA", "ANNUAL") => 0.0,
                  ("REG1", "2010", "OIL", "ANNUAL") => -2.0, ("REG2", "2010", "ELC", "SD") => 20.0,
                  ("REG2", "2010", "TOTCO2", "ANNUAL") => 3.0)
const LEVL = Dict(("REG1", "2010", "COA", "ANNUAL") => 100.0, ("REG1", "2020", "COA", "ANNUAL") => 50.0,
                  ("REG1", "2010", "OIL", "ANNUAL") => 10.0, ("REG2", "2010", "ELC", "SD") => 4.0, ("REG2", "2010", "ELC", "SN") => 0.0,
                  ("REG2", "2010", "TOTCO2", "ANNUAL") => 7.0)
marg(n, k) = (@assert n == "EQE_COMPRD"; get(MARG, k, nothing))
levl(n, k) = (@assert n == "VAR_COMPRD"; get(LEVL, k, nothing))
gvalue(d, k) = (x = gv(d, k); x.eps ? "EPS" : iszero(x) ? 0.0 : x.v)

@testset "wrtbprice.mod L21-25: DAM_COEF and DAM_TVOC (bprice_dam_records)" begin
    tm = dam_state()
    pvt(r, t) = gv(gparam(tm, "COEF_PVT"), (r, t)).v
    coef, tvoc = bprice_dam_records(tm, marg, levl)
    # TRACKC (L21-22): COA; OIL (its DAM_COST is outside the milestone years); ELC (an EPS DAM_ELAST 'N' is
    # a record, G3). Not GAS (DAM_COST in 2020, L22), TOTCO2 (DAM_BQTY, L21), BIO (not in RC)
    @test Set((k[1], k[3]) for k in keys(coef)) == Set([("REG1", "COA"), ("REG1", "OIL"), ("REG2", "ELC")])
    # L24 over RTCS_VARC: the marginal in its period's money, EPS for a zero marginal or no row
    @test coef[("REG1", "2010", "COA", "ANNUAL")] ≈ 8.0 / pvt("REG1", "2010") rtol = 1e-15
    @test gvalue(coef, ("REG1", "2020", "COA", "ANNUAL")) == "EPS"
    @test coef[("REG1", "2010", "OIL", "ANNUAL")] ≈ -2.0 / pvt("REG1", "2010") rtol = 1e-15
    @test coef[("REG2", "2010", "ELC", "SD")] ≈ 20.0 / pvt("REG2", "2010") rtol = 1e-15
    @test gvalue(coef, ("REG2", "2010", "ELC", "SN")) == "EPS" && gvalue(coef, ("REG2", "2020", "ELC", "SD")) == "EPS"
    @test length(coef) == 6
    # L25 over RTC: the sum of DAM_COEF times the level. EPS times a nonzero level is EPS (COA 2020),
    # EPS times 0 or no level is 0 (ELC 2010 SN adds nothing; ELC 2020 gets no record); an RTC without
    # RTCS_VARC (COA 2030) gets none
    @test tvoc[("REG1", "2010", "COA", "N")] ≈ 8.0 / pvt("REG1", "2010") * 100.0 rtol = 1e-15
    @test gvalue(tvoc, ("REG1", "2020", "COA", "N")) == "EPS"
    @test !haskey(tvoc, ("REG1", "2030", "COA", "N"))
    @test tvoc[("REG1", "2010", "OIL", "N")] ≈ -20.0 / pvt("REG1", "2010") rtol = 1e-15
    @test tvoc[("REG2", "2010", "ELC", "N")] ≈ 20.0 / pvt("REG2", "2010") * 4.0 rtol = 1e-15
    @test !haskey(tvoc, ("REG2", "2020", "ELC", "N"))
    @test length(tvoc) == 4
    # EPS times EPS is EPS (G6): an EPS level from the callback
    coef, tvoc = bprice_dam_records(tm, marg, (n, k) -> k == ("REG2", "2020", "ELC", "SD") ? GEPS : levl(n, k))
    @test gvalue(tvoc, ("REG2", "2020", "ELC", "N")) == "EPS"
    # without DAM_ELAST data (L21 not compiled): nothing
    gput!(tm, "DAM_ELAST", Dict{NTuple{3,String},Float64}())
    @test bprice_dam_records(tm, marg, levl) == (Dict{NTuple{4,String},Float64}(), Dict{NTuple{4,String},Float64}())
end

@testset "write_bprice: the base folder round-trips" begin
    tm = dam_state()
    bmarg(n, k) = n == "EQE_COMPRD" ? marg(n, k) : (k[3] == "DTCAR" && k[2] == "2010" ? 2.5 : nothing)
    recs = bprice_records(tm, bmarg)
    coef, tvoc = bprice_dam_records(tm, marg, levl)
    @test !isempty(recs)
    dir = mktempdir()
    write_bprice(tm, [joinpath(dir, "a"), joinpath(dir, "b")]; marginal=bmarg, level=levl)
    for sub in ("a", "b")
        d = Reference.load_dump(joinpath(dir, sub))
        for (name, want) in (("SOL_BPRICE", recs), ("DAM_COEF", coef), ("DAM_TVOC", tvoc))
            s = Reference.read_symbol(d, name)
            got = Dict(Tuple(k) => (s.special["value"][i] == Reference.SV_EPS ? 0.0 : s.values["value"][i]) for (i, k) in enumerate(s.keys))
            @test got == want
            # EPS records carry the special-value code, the others none
            @test all(i -> (s.special["value"][i] == Reference.SV_EPS) == (want[Tuple(s.keys[i])] == 0.0), eachindex(s.keys))
        end
        @test Reference.has_symbol(d, "SOL_ACFR") && isempty(Reference.read_symbol(d, "SOL_ACFR").keys)
    end
    # without DAM_ELAST 'N' data: the folder change 69 wrote (DAM_COEF and DAM_TVOC declared, no records, no files)
    gput!(tm, "DAM_ELAST", Dict{NTuple{3,String},Float64}())
    write_bprice(tm, [joinpath(dir, "c")]; marginal=bmarg, level=(n, k) -> error("no level is read"))
    @test sort(readdir(joinpath(dir, "c"))) == ["SOL_BPRICE.arrow", "manifest.json", "uels.arrow"]
    d = Reference.load_dump(joinpath(dir, "c"))
    @test [s.name for s in sort(collect(values(d.symbols)); by=s -> s.name)] == ["DAM_COEF", "DAM_TVOC", "SOL_ACFR", "SOL_BPRICE"]
    @test isempty(Reference.read_symbol(d, "DAM_COEF").keys) && isempty(Reference.read_symbol(d, "DAM_TVOC").keys)
    @test sort(d.uels) == sort(unique(vcat(collect.(keys(recs))...)))
end

@testset "readbprice.mod L37-45: damage costs from the base run (readbprice_dam!)" begin
    tm = dam_state(switches=Dict("TIMESED" => "YES"))
    gput!(tm, "DAM_ELAST", Dict(("REG1", "COA", "N") => 1.0, ("REG1", "GAS", "N") => 1.0, ("REG1", "OIL", "N") => 1.0,
                                ("REG2", "TOTCO2", "N") => 1.0, ("REG1", "COA", "LO") => 1.0))
    gput!(tm, "DAM_BQTY", Dict(("REG2", "TOTCO2") => 40000.0))
    gput!(tm, "DAM_COST", Dict(("REG1", "2020", "GAS", "MEuro05") => 0.5, ("REG1", "2006", "OIL", "MEuro05") => 0.5))
    gput!(tm, "DAM_TQTY", Dict(("REG2", "2010", "TOTCO2") => 5.0))
    gput!(tm, "DAM_TVOC", Dict(("REG1", "2010", "COA", "N") => 30.0, ("REG1", "2020", "COA", "N") => 0.0,    # 0.0: EPS
                               ("REG1", "2030", "COA", "N") => -4.0, ("REG1", "2006", "COA", "N") => 9.0,   # 2006: no milestone
                               ("REG1", "2010", "GAS", "N") => 3.0,                                          # L42: DAM_COST
                               ("REG1", "2006", "OIL", "N") => 3.0, ("REG1", "2010", "OIL", "LO") => 3.0,   # no 'N' in T
                               ("REG2", "2010", "ELC", "N") => 6.0,                                          # L41: no DAM_ELAST 'N'
                               ("REG2", "2010", "TOTCO2", "N") => 6.0))                                      # L40: DAM_BQTY
    gput!(tm, "SOL_BPRICE", Dict{NTuple{5,String},Float64}())         # no base prices: L29-35 not run
    readbprice!(tm)
    tl = [k[1] for k in gset(tm, "MILESTONYR").keys]
    cost, tqty = gparam(tm, "DAM_COST"), gparam(tm, "DAM_TQTY")
    # L43: COA only, every milestone year and currency: 1 where its base value is positive, else EPS
    want = vcat([("REG1", "2020", "GAS", "MEuro05"), ("REG1", "2006", "OIL", "MEuro05")], [("REG1", t, "COA", "MEuro05") for t in tl])
    @test sort(collect(keys(cost.values))) == sort(want)
    @test [gvalue(cost.values, ("REG1", t, "COA", "MEuro05")) for t in ("2010", "2020", "2030")] == [1.0, "EPS", "EPS"]
    @test all(t -> gvalue(cost.values, ("REG1", t, "COA", "MEuro05")) == "EPS", setdiff(tl, ["2010"]))
    @test gvalue(cost.values, ("REG1", "2020", "GAS", "MEuro05")) == 0.5                 # left as it was
    # L44: $= in the milestone years (EPS too); other DAM_TQTY left as they were
    @test tqty.values == Dict(("REG2", "2010", "TOTCO2") => 5.0, ("REG1", "2010", "COA") => 30.0,
                              ("REG1", "2020", "COA") => 0.0, ("REG1", "2030", "COA") => -4.0)
    # L45: DAM_TVOC and TRACKC cleared
    @test isempty(gparam(tm, "DAM_TVOC").keys) && isempty(gset(tm, "TRACKC").keys)
    # L37/L41: a DAM_ELAST with no record (DEFINED by a data statement) tracks nothing, and L45 still
    # clears the loaded DAM_TVOC
    tm = dam_state(switches=Dict("TIMESED" => "YES"))
    gput!(tm, "DAM_ELAST", Dict{NTuple{3,String},Float64}())
    gput!(tm, "DAM_TVOC", Dict(("REG1", "2010", "COA", "N") => 30.0))
    c0, q0 = copy(gparam(tm, "DAM_COST").values), copy(gparam(tm, "DAM_TQTY").values)
    readbprice_dam!(tm)
    @test gparam(tm, "DAM_COST").values == c0 && gparam(tm, "DAM_TQTY").values == q0
    @test isempty(gparam(tm, "DAM_TVOC").keys) && isempty(gset(tm, "TRACKC").keys)
    # without a DAM_TVOC record (no base file, or DAM_ELAST not DEFINED) nothing changes
    tm = dam_state(switches=Dict("TIMESED" => "YES"))
    c0 = copy(gparam(tm, "DAM_COST").values)
    readbprice_dam!(tm)
    @test gparam(tm, "DAM_COST").values == c0
end

@testset "demo12_dambase -> demo12_damed from the DD files, TIMES.jl alone" begin
    demo = times_demo_dir()
    base = mktempdir()
    r = run_model(joinpath(CRAFTED, "demo12_dambase", "demo12_dambase.run");
                  dd=[demo, joinpath(CRAFTED, "demo12_dambase"), joinpath(CRAFTED, "demo12_dam")], out=base, verbose=false)
    @test r.ok && r.status == :solved
    d = Reference.load_dump(joinpath(base, "com_bprice"))
    coef, tvoc = Reference.read_symbol(d, "DAM_COEF"), Reference.read_symbol(d, "DAM_TVOC")
    # written for REG1's COA and GAS and REG2's ELC; not for REG2's TOTCO2 (DAM_BQTY and DAM_COST)
    @test Set((k[1], k[3]) for k in coef.keys) == Set([("REG1", "COA"), ("REG1", "GAS"), ("REG2", "ELC")])
    @test Set(k[4] for k in coef.keys if k[3] == "ELC") == Set(["SD", "SN", "WD", "WN"])
    @test all(k -> k[4] == "N", tvoc.keys) && any(i -> tvoc.values["value"][i] > 0, eachindex(tvoc.keys))
    @test isfile(joinpath(base, "demo12_DP", "manifest.json"))
    # the variant run reads the folder (from a copy of the case's files, so that the folder is found on
    # the include path even where reference/dd/demo12_damed holds GAMS's) and prices COA and ELC (GAS: no
    # DAM_ELAST 'N' there)
    case = mktempdir()
    foreach(f -> cp(joinpath(CRAFTED, "demo12_damed", f), joinpath(case, f)), ("demo12_damed.run", "damed.dd"))
    ed = run_model(joinpath(case, "demo12_damed.run"); dd=[demo, case, base], out=mktempdir(), verbose=false)
    @test ed.ok && ed.status == :solved
    tm = ed.model
    @test damage_on(tm)
    @test Set((k[1], k[3]) for k in gparam(tm, "DAM_COST").keys) == Set([("REG1", "COA"), ("REG2", "ELC")])
    rows = tm.eqs.families["EQ_DAMAGE"].refs
    @test Set((k[1], k[3]) for k in keys(rows)) == Set([("REG1", "COA"), ("REG2", "ELC")])
    # EQ_DAMAGE prices VAR_COMPRD with the base run's DAM_COEF (eqdamage.mod L64 keeps it): the row is
    # SUM(VAR_DAM) - DAM_COEF*VAR_COMPRD = 0
    want = Dict(Tuple(c) => coef.values["value"][i] for (i, c) in enumerate(coef.keys))
    @test want[("REG1", "2010", "COA", "ANNUAL")] > 0
    x = tm.vars.families["VAR_COMPRD"].refs[("REG1", "2010", "COA", "ANNUAL")]
    @test JuMP.normalized_coefficient(rows[("REG1", "2010", "COA")], x) ≈ -want[("REG1", "2010", "COA", "ANNUAL")] rtol = 1e-12
end

if haskey(ENV, "TIMESJL_BPRICE_REFERENCE")
    @testset "the base prices and damage coefficients from GAMS's marginals = GAMS's (live reference)" begin
        dir = joinpath(ENV["TIMESJL_BPRICE_REFERENCE"], "final")
        tm = TimesModel(dir)
        d = tm.data.dump
        # a GAMS column of an equation or variable symbol, EPS as EPS, as a callback
        function column(name, col)
            Reference.has_symbol(d, name) || return Dict{NTuple{4,String},GNum}()
            s = Reference.read_symbol(d, name)
            Dict(Tuple(k) => (s.special[col][i] == Reference.SV_EPS ? GEPS : GNum(s.values[col][i])) for (i, k) in enumerate(s.keys))
        end
        m = Dict(n => column(n, "marginal") for n in ("EQG_COMBAL", "EQE_COMBAL", "EQE_COMPRD"))
        l = column("VAR_COMPRD", "level")
        mf(n, k) = get(m[n], k, nothing)
        lf(n, k) = get(l, k, nothing)
        sb = bprice_records(tm, mf)
        coef, tvoc = bprice_dam_records(tm, mf, lf)
        for (name, mine) in (("SOL_BPRICE", sb), ("DAM_COEF", coef), ("DAM_TVOC", tvoc))
            s = Reference.read_symbol(d, name)
            ref = Dict(Tuple(k) => (s.special["value"][i] == Reference.SV_EPS ? 0.0 : s.values["value"][i]) for (i, k) in enumerate(s.keys))
            @test Set(keys(mine)) == Set(keys(ref))
            @test all(k -> haskey(ref, k) && (mine[k] == ref[k] || isapprox(mine[k], ref[k]; rtol=1e-9)), keys(mine))
            println("    ", name, ": ", length(mine), " records (TIMES.jl from GAMS's marginals), ", length(ref), " in GAMS's final dump")
        end
    end
end
