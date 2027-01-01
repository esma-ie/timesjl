# M1.3 change 83 (1 Jan 2027): eqdamage.mod L30 (TIMES v4.9.8)
#
#     LOOP(RDCUR(R,CUR), RXX(RTC)$DAM_COST(RTC,CUR) = YES);
#
# The tuple RTC is named as a whole, so it is not held to the loop's R (G135): a DAM_COST record of an RTC
# enters RXX when any region discounts in its currency, its own region or not. What the record then does is
# in the data (L31-69, L140, L161) and in the balance of its commodity (L34-35); it has no damage row, as
# EQ_DAMAGE (L79) and EQ_OBJDAM (L93-94) bind R and ask for the region's own RDCUR.
#
# 1. On demo12_dam's pre-solve state (public fixture) with the currencies set by hand.
# 2. On the crafted case demo12_damcur from its DD files, TIMES.jl alone. Parity with GAMS is the gate's.
using Test
import JuMP, TOML
using TIMES: TimesModel, generate!, gparam, gset, gput!, gmembers, gvalues, dam_prep!, run_model, times_demo_dir

const DCUR_FIXTURES = joinpath(@__DIR__, "..", "fixtures")
const DCUR_CRAFTED = joinpath(@__DIR__, "..", "..", "reference", "dd")
const DCUR_FX = only(v for v in TOML.parsefile(joinpath(DCUR_FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_dam")
const DCUR_OUTSIDE = ("REG1", "2012", "TOTCO2", "MEuro05")

"demo12_dam's pre-solve state before eqdamage.mod (what `dam_prep!` writes is emptied), with the RDCUR given."
function dcur_state(rdcur)
    tm = TimesModel(joinpath(DCUR_FIXTURES, "demo12_dam_presolve"); reduce=DCUR_FX["reduce"], switches=DCUR_FX["switches"])
    gput!(tm, "RDCUR", Set{NTuple{2,String}}(rdcur))
    gput!(tm, "DAM_NUM", Set{NTuple{4,String}}()); gput!(tm, "RTDAM", Set{NTuple{4,String}}())
    gput!(tm, "DAM_SIZE", Dict{NTuple{4,String},Float64}()); gput!(tm, "DAM_COEF", Dict{NTuple{4,String},Float64}())
    gput!(tm, "RHS_COMBAL", filter(k -> k[3] != "TOTCO2", gmembers(tm, "RHS_COMBAL", 4)))
    gput!(tm, "RCS_COMBAL", filter(k -> k[3] != "TOTCO2", gmembers(tm, "RCS_COMBAL", 5)))
    # without REG2's DAM_ELAST 'N' L34 takes its balance too
    gput!(tm, "DAM_ELAST", filter(((k, _),) -> k != ("REG2", "TOTCO2", "N"), gvalues(tm, "DAM_ELAST", 3)))
    # one record outside RTC, at a year that is not a milestone: L30 asks for RTC, so it stays out of RXX
    gput!(tm, "DAM_COST", merge(gvalues(tm, "DAM_COST", 4), Dict(DCUR_OUTSIDE => 0.002)))
    return tm
end

@testset "eqdamage.mod L30: RTC is not held to the loop's region (dam_prep!)" begin
    both = [("REG1", "MEuro05"), ("REG2", "MEuro05")]
    a, b, c, d = dcur_state(both), dcur_state(both[1:1]), dcur_state(both[2:2]), dcur_state([])
    want = Set(k[1:3] for k in keys(gvalues(a, "DAM_COST", 4)) if k[1:3] in gset(a, "RTC").members)
    @test Set(k[1] for k in want) == Set(["REG1", "REG2"]) && all(k -> k[4] == "MEuro05", keys(gvalues(a, "DAM_COST", 4)))
    @test DCUR_OUTSIDE[1:3] ∉ gset(a, "RTC").members && haskey(gvalues(a, "DAM_COST", 4), DCUR_OUTSIDE)
    foreach(dam_prep!, (a, b, c, d))
    # one region that discounts in the currency is enough, whichever it is: every set and parameter of the
    # damage costs is the one of both regions discounting in it
    for tm in (a, b, c)
        @test Set(k[1:3] for k in gset(tm, "RTDAM").keys) == want                                       # L30, L69: without the record outside RTC
        @test Set(k[1] for k in gmembers(tm, "RCS_COMBAL", 5) if k[3] == "TOTCO2" && k[5] == "FX") == Set(["REG1", "REG2"])  # L34-35
        for (n, N) in (("DAM_SIZE", 4), ("DAM_COEF", 4), ("DAM_STEP", 3), ("DAM_ELAST", 3), ("DAM_TQTY", 3), ("DAM_TVOC", 4))
            @test gvalues(tm, n, N) == gvalues(a, n, N)
        end
        for (n, N) in (("RHS_COMBAL", 4), ("RCS_COMBAL", 5), ("DAM_NUM", 4), ("RTDAM", 4))
            @test gmembers(tm, n, N) == gmembers(a, n, N)
        end
        @test isempty(gset(tm, "RXX").keys) && isempty(gset(tm, "TRACKC").keys)                          # L160
    end
    # a currency no region discounts in: not in RXX
    @test isempty(gset(d, "RTDAM").keys) && isempty(gvalues(d, "DAM_SIZE", 4)) && isempty(gmembers(d, "DAM_NUM", 4))
    @test !any(k -> k[3] == "TOTCO2", gmembers(d, "RHS_COMBAL", 4))
end

@testset "demo12_damcur from its DD files, TIMES.jl alone (no solve)" begin
    demo = times_demo_dir()
    tm = run_model(joinpath(DCUR_CRAFTED, "demo12_damcur", "demo12_damcur.run");
                   dd=[demo, joinpath(DCUR_CRAFTED, "demo12_damcur")], out=mktempdir(), solve=false, verbose=false).model
    eur = only(k[2] for k in gset(tm, "RDCUR").keys if k[1] == "REG2")
    @test gset(tm, "RDCUR").members == Set([("REG1", eur), ("REG1", "MUSD"), ("REG2", eur)])
    # the costs keep their currencies (no exchange rate: preppm.mod L27-28 do not run curex.gms)
    cost = gvalues(tm, "DAM_COST", 4)
    @test Set((k[1], k[3], k[4]) for k in keys(cost)) ==
          Set([("REG1", "TOTCO2", eur), ("REG2", "TOTCO2", "MUSD"), ("REG2", "COA", "MUSD"), ("REG1", "GAS", "MGBP")])
    damaged = Set([("REG1", "TOTCO2"), ("REG2", "TOTCO2"), ("REG2", "COA")])
    rc(s) = Set((k[1], k[3]) for k in s)
    # RXX (L30, kept in RTDAM, L69): not REG1's GAS, whose currency no region discounts in
    @test rc(gset(tm, "RTDAM").keys) == damaged
    @test rc(keys(gvalues(tm, "DAM_SIZE", 4))) == damaged && rc(keys(gvalues(tm, "DAM_COEF", 4))) == damaged
    @test Set((k[1], k[2]) for k in gmembers(tm, "DAM_NUM", 4)) == damaged
    @test Set((k[1], k[3]) for k in keys(gvalues(tm, "DAM_TVOC", 4))) == Set([("REG2", "COA")])       # L161: DAM_ELAST 'N'
    # L34-35: the balance of the net emissions of both regions is an equality with VAR_COMNET
    net = Set((k[1], k[3]) for k in tm.eqs.families["EQE_COMBAL"].keys)
    @test ("REG1", "TOTCO2") in net && ("REG2", "TOTCO2") in net
    for (k, ref) in tm.eqs.families["EQE_COMBAL"].refs
        k[1] == "REG2" && k[3] == "TOTCO2" || continue
        @test any(v -> startswith(JuMP.name(v), "VAR_COMNET(REG2,"), keys(JuMP.constraint_object(ref).func.terms))
    end
    # L79, L93-94: damage rows and columns for REG1 alone; EQ_OBJDAM of the other two RDCUR is the bare VAR_OBJ
    @test Set((k[1], k[3]) for k in tm.eqs.families["EQ_DAMAGE"].keys) == Set([("REG1", "TOTCO2")])
    @test Set((k[1], k[3]) for k in tm.vars.families["VAR_DAM"].keys) == Set([("REG1", "TOTCO2")])
    rows = tm.eqs.families["EQ_OBJDAM"].refs
    @test Set(keys(rows)) == gset(tm, "RDCUR").members
    nterms(k) = length(JuMP.constraint_object(rows[k]).func.terms)
    @test nterms(("REG1", eur)) > 1 && nterms(("REG1", "MUSD")) == 1 && nterms(("REG2", eur)) == 1
end
