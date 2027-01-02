# M1.7 change 3 (2 Jan 2027): gas grids with pressure points, GG_PP (src/ext/vda/gasgrids.jl): a mixed-integer model.
# GAMS: gasgrids.vda L30-32, L62-81, L88-93, L106-108, L126, L145-206, v4.9.8.
# The crafted case demo12_ggpp from its DD files, TIMES.jl alone, with the rows worked out by hand from the GAMS statements
# and the numbers of gg.dd and ggpp.dd: pressures REG1 30-70, REG2 20-60; GG_KGF 0.003; GG_GAMMA 1.2 (TU_GAS_PIPE at REG1)
# and 1.1 (TU_GAS_PIP2 at REG2). Parity with GAMS: test_gasgrids_mip.jl (random grids) and the gate of the case.
module GgPp
using Test
import JuMP, HiGHS
using TIMES: TIMES, TimesModel, DumpData, UnportedError, generate!, gvalues, gmembers, gput!, gscalar, run_model, times_demo_dir, solmip,
             discrete_columns, gasgrids_unported, gasgrid_switches!, gasgrid_on, gg_taylor, gasgrids_main!
using TIMES.Reference: canonical_from_jump, canonical_from_dump, compare_lp, evaluate_point, ispass, jump_name_key

const DD = joinpath(@__DIR__, "..", "..", "reference", "dd")
gg_run(; file=joinpath(DD, "demo12_ggpp", "demo12_ggpp.run"), dd=joinpath(DD, "demo12_ggpp"), kw...) =
    run_model(file; dd=[times_demo_dir(), dd, joinpath(DD, "demo12_gg"), joinpath(DD, "demo12_gg2")], out=mktempdir(), verbose=false, threads=2, kw...)
"A copy of the case with its run file and its DD file changed, generated."
function gg_variant(; run=identity, data=identity, solve=false)
    d = mktempdir()
    write(joinpath(d, "demo12_ggpp.run"), run(read(joinpath(DD, "demo12_ggpp", "demo12_ggpp.run"), String)))
    write(joinpath(d, "ggpp.dd"), data(read(joinpath(DD, "demo12_ggpp", "ggpp.dd"), String)))
    return gg_run(; file=joinpath(d, "demo12_ggpp.run"), dd=d, solve)
end
sub(p...) = s -> (foreach(q -> occursin(first(q), s) || error("no $(first(q))"), p); replace(s, p...))
nopoints(s) = replace(s, r"PARAMETER GG_PP\n/\n.*?\n/;\n"s => "")

const GG = gg_run()
const TM = GG.model
refs(f) = haskey(TM.eqs.families, f) ? TM.eqs.families[f].refs : Dict()

"The row `f(k...)` with every term on the left: column => coefficient, its sense and its right-hand side."
function row(f, k...)
    o = JuMP.constraint_object(refs(f)[k])
    s = o.set isa JuMP.MOI.LessThan ? ("L", o.set.upper) : o.set isa JuMP.MOI.EqualTo ? ("E", o.set.value) : ("G", o.set.lower)
    return Dict(JuMP.name(x) => a for (x, a) in o.func.terms if a != 0), s...
end
"Whether the row is exactly these terms, sense and right-hand side."
function row_is(r, sense, rhs, want...)
    w = Dict{String,Float64}(want...)
    return r[2] == sense && isapprox(r[3], rhs; rtol=1e-10, atol=1e-12) && keys(r[1]) == keys(w) && all(k -> isapprox(r[1][k], w[k]; rtol=1e-10), keys(w))
end
mf(p, a, b, s="SD") = "VAR_GG_MF($a,2005,$p,GAS,$b,GAS,$s)"
pr(a, s="SD") = "VAR_GG_PR($a,2005,GAS,$s)"
padd(p, a, s="SD") = "VAR_GG_PADD($a,2005,$p,GAS,$s)"
pdif(p, a, b, c="GAS", s="SD") = "VAR_GG_PDIF($a,2005,$p,GAS,$b,$c,$s)"
y(p, a, s="SD") = "VAR_GG_Y($a,2005,$p,GAS,$s)"

@testset "the switch and the pressure points (L30-32, L62-93)" begin
    @test TM.switches["SOLMIP"] == "YES" && gscalar(TM, "GG_M1") == 1
    @test gmembers(TM, "GG_WTX", 3) == Set((r, p, "GAS") for r in ("REG1", "REG2") for p in ("TU_GAS_PIPE", "TU_GAS_PIP2"))
    pp = gvalues(TM, "GG_PP", 6)
    pts(r, t, p, l) = [pp[(r, t, p, "GAS", l, string(j))] for j in 1:51 if haskey(pp, (r, t, p, "GAS", l, string(j)))]
    # TU_GAS_PIPE: as given, interpolated; from 2015 point 2 falls from 70 to 70: removed (L88)
    @test pts("REG1", "2005", "TU_GAS_PIPE", "UP") == fill(84.0, 6) && pts("REG2", "2005", "TU_GAS_PIPE", "LO") == [80, 70, 60, 50, 35, 20]
    @test pp[("REG1", "2010", "TU_GAS_PIPE", "GAS", "UP", "2")] == 77 && length(pts("REG1", "2050", "TU_GAS_PIPE", "UP")) == 5
    @test !haskey(pp, ("REG1", "2015", "TU_GAS_PIPE", "GAS", "UP", "2")) && haskey(pp, ("REG2", "2015", "TU_GAS_PIPE", "GAS", "LO", "2"))
    # TU_GAS_PIP2: 'N' 12 gives 13 points each way, from 99.9 % of the highest pressure down to the lowest: 70 to 20, and 60*1.1 to 30
    for (a, b, hi, lo) in (("REG1", "REG2", 70, 20), ("REG2", "REG1", 66, 30)), t in ("2005", "2050")
        @test pts(a, t, "TU_GAS_PIP2", "UP") ≈ fill(hi, 13)
        q = pts(b, t, "TU_GAS_PIP2", "LO")
        @test length(q) == 13 && q[1] ≈ 0.999hi && q[13] ≈ lo && issorted(q; rev=true)
        @test all(≈((hi - q[2]) / (hi - q[1])), (hi .- q[2:13]) ./ (hi .- q[1:12]))                 # the drops grow by one factor
    end
    @test !any(k -> k[5] == "N", keys(pp))                                                            # L79
    # the number of points (L93), and no steps, for a pipeline with points; L77: 18.5 in place of 18 for one without
    ppw = gvalues(TM, "GG_PPW", 7)
    at(p, t) = ppw[("REG1", t, p, "GAS", "REG1", "GAS", "1")]
    @test (at("TU_GAS_PIPE", "2005"), at("TU_GAS_PIPE", "2015"), at("TU_GAS_PIP2", "2005")) == (6, 5, 13)
    @test count(k -> k[3] in ("TU_GAS_PIPE", "TU_GAS_PIP2"), keys(ppw)) == 2 * 2 * 6
    ppm = gvalues(TM, "GG_PPM", 7)[("REG1", "2005", "TU_GAS_PIP3", "GAS", "REG2", "GAS", "1")]
    @test ppm ≈ 70 - 50 * 0.767 / 1.283^18.5                                                          # j = 1: F - (F-Z)*(1-.233)/1.283**18.5
end

@testset "gg_taylor: the count of L73" begin
    # a drop of 50/70 is 714.3 thousandths. A count below 9 takes the base 1.25: log(714.3)/log(1.25) = 29.45, so 30 + 1 points
    @test gg_taylor(70.0, 20.0, 8.0) == (1.25, 31.0) == gg_taylor(70.0, 20.0, 1.0)
    b, n = gg_taylor(70.0, 20.0, 9.0)
    @test b^9 ≈ 5000 / 7 && n == 10
    @test gg_taylor(70.0, 20.0, 50.0)[2] == 51                                                       # all of OMG
end

@testset "the rows of a pipeline with points (L163-187)" begin
    f = 0.003
    a = ("REG1", "2005", "TU_GAS_PIPE", "GAS", "REG2", "GAS"); b = ("REG2", "2005", "TU_GAS_PIPE", "GAS", "REG1", "GAS")
    P = "TU_GAS_PIPE"
    # the tangent at 84 to 80: sqrt(84^2-80^2) = sqrt(656); the far pressure less the reverse pressure difference
    u, l = f * 84 / sqrt(656), f * 80 / sqrt(656)
    @test row_is(row("EQ_GG_WEYMTX", a..., "SD", "1"), "L", 0, mf(P, "REG1", "REG2") => 1, pr("REG1") => -u, padd(P, "REG1") => -u,
                 pr("REG2") => l, pdif(P, "REG2", "REG1") => -l)
    # the other way, 60 to 57: sqrt(351); REG1's compressor counts at the far end too (VAR_GG_PRIO)
    u, l = f * 60 / sqrt(351), f * 57 / sqrt(351)
    @test row_is(row("EQ_GG_WEYMTX", b..., "SD", "1"), "L", 0, mf(P, "REG2", "REG1") => 1, pr("REG2") => -u, pr("REG1") => l,
                 padd(P, "REG1") => l, pdif(P, "REG1", "REG2") => -l)
    # the flow is 0 against the direction: 84^2-20^2 = 6656 one way, 60^2-30^2 = 2700 the other (1 - Y)
    @test row_is(row("EQ_GG_MBND", a..., "FX", "SD"), "L", 0, mf(P, "REG1", "REG2") => 1, y(P, "REG1") => -f * sqrt(6656))
    @test row_is(row("EQ_GG_MBND", b..., "FX", "SD"), "L", f * sqrt(2700), mf(P, "REG2", "REG1") => 1, y(P, "REG1") => f * sqrt(2700))
    # big-M: 84 * GG_KGF
    @test row_is(row("EQ_GG_MBND", a..., "N", "SD"), "L", 0, mf(P, "REG1", "REG2") => 1, pr("REG1") => -84f, padd(P, "REG1") => -84f,
                 pr("REG2") => 84f, pdif(P, "REG2", "REG1") => -84f)
    @test row_is(row("EQ_GG_PDIF1", a..., "99", "SD"), "L", 0, pdif(P, "REG1", "REG2") => 1, y(P, "REG1") => -(84 - 20))
    @test row_is(row("EQ_GG_PDIF1", b..., "99", "SD"), "L", 60 - 30, pdif(P, "REG2", "REG1") => 1, y(P, "REG1") => 60 - 30)
    wt = (P, "TU_GAS_PIP2")
    @test all(k -> k[7] == "99" || !(k[3] in wt), keys(refs("EQ_GG_PDIF1")))
    @test !any(k -> k[3] in wt, keys(refs("EQ_GG_PRIO"))) && !any(k -> k[3] in wt, keys(refs("EQ_GG_WEYMST")))
    # 2 regions, timeslices, points: 6 + 4 in 2005 and 2010, 5 + 4 in the other four; 13 + 13 in all six
    ns = length(unique(k[7] for k in keys(refs("EQ_GG_WEYMTX"))))
    @test count(k -> k[3] == P, keys(refs("EQ_GG_WEYMTX"))) == ns * (2 * 10 + 4 * 9)
    @test count(k -> k[3] == "TU_GAS_PIP2", keys(refs("EQ_GG_WEYMTX"))) == ns * 6 * 26
    @test length(keys(refs("EQ_GG_WEYMTX"))) == ns * (56 + 156) == 848
end

@testset "a pipeline without points in the same run (GG_M1 = 1)" begin
    P = "TU_GAS_PIP3"
    a = ("REG1", "2005", P, "GAS", "REG2", "GAS")
    @test isempty(refs("EQ_GG_STEP"))                                                                # L192: GG_M1->0
    @test !any(k -> k[3] == P && k[7] == "N", keys(refs("EQ_GG_MBND")))                             # L163: GG_M1->GG_WTX
    @test count(k -> k[3] == P, keys(refs("EQ_GG_PDIF1"))) == 3 * count(k -> k[3] == P && k[7] == "99", keys(refs("EQ_GG_PDIF1")))
    # L149: one slack, that of its own end; 70^2-20^2 = 4500 with no compressor
    @test row_is(row("EQ_GG_MBND", a..., "FX", "SD"), "L", 0, mf(P, "REG1", "REG2") => 1,
                 "VAR_GG_PDIF(REG1,2005,$P,ACT,REG1,GAS,SD)" => 1, y(P, "REG1") => -0.003 * sqrt(4500))
    @test !isempty(filter(k -> k[3] == P, collect(keys(refs("EQ_GG_WEYMST")))))
end

@testset "the direction is binary (L106, L126)" begin
    v = TM.vars.families["VAR_GG_Y"].refs
    @test length(v) == 72 == discrete_columns(TM.model)
    @test all(x -> JuMP.is_binary(x) && JuMP.lower_bound(x) == 0 && JuMP.upper_bound(x) == 1, values(v))
    @test !any(JuMP.is_binary, values(TM.vars.families["VAR_GG_MF"].refs))
    @test TIMES.default_bounds(TM, "VAR_GG_Y") == (0.0, 1.0) && TIMES.default_bounds(TM, "VAR_GG_MF") == (0.0, Inf)     # before L126
    @test all(c -> c.type === :binary && (c.lb, c.ub) == (0, 1), (canonical_from_jump(TM.model).cols[jump_name_key(JuMP.name(x))] for x in values(v)))
end

@testset "solved at a zero gap" begin
    m = TM.model
    @test GG.ok && GG.termination_status == JuMP.OPTIMAL && ("mip_rel_gap" => 0.0) in GG.solver_options
    v = TM.vars.families["VAR_GG_Y"].refs
    on = [round(Int, JuMP.value(x)) for x in values(v)]
    @test Set(on) == Set((0, 1)) && all(x -> min(abs(JuMP.value(x)), abs(1 - JuMP.value(x))) <= 1e-6, values(v))
    flow(a, t) = sum(JuMP.value(x) for (k, x) in TM.vars.families["VAR_GG_MF"].refs if k[1] == a && k[2] == t)
    @test flow("REG1", "2005") > 0.1 && flow("REG2", "2050") > 0.1                                   # gas goes both ways over the years
    # no flow against the direction
    for (k, x) in v
        q(a, b) = JuMP.value(TM.vars.families["VAR_GG_MF"].refs[(a, k[2], k[3], "GAS", b, "GAS", k[5])])
        @test min(q("REG1", "REG2"), q("REG2", "REG1")) <= 1e-6
    end
    lp = canonical_from_jump(m)
    x = Dict(jump_name_key(JuMP.name(c)) => JuMP.value(c) for c in JuMP.all_variables(m))
    g = evaluate_point(lp, x)
    @test g.feasible && isapprox(g.objective, GG.objective; rtol=1e-9)
    # the saved solution says so
    @test occursin(r"\"name\": \"VAR_GG_Y\",\s+\"records\": 72,\s+\"type\": \"binary\"", read(joinpath(GG.out, "solution", "manifest.json"), String))
    # without the integers the objective is lower by more than layer 3's 1e-6: a lost type cannot pass
    obj = GG.objective
    undo = JuMP.relax_integrality(m)
    JuMP.optimize!(m)
    @test (obj - JuMP.objective_value(m)) / obj > 5e-6
    undo()
end

@testset "the same model from the pre-solve state" begin
    # SOLMIP is not in a dump: gasgrid_switches! sets it from GG_PP, or from GG_M1 where no point is left
    sw = Dict(k => v for (k, v) in TM.switches if k != "SOLMIP")
    b = TimesModel(TM.data; switches=sw, reduce=TM.reduce)
    generate!(b)
    @test ispass(compare_lp(canonical_from_jump(TM.model), canonical_from_jump(b.model); rtol=0.0))
    @test JuMP.name.(JuMP.all_variables(TM.model)) == JuMP.name.(JuMP.all_variables(b.model)) && discrete_columns(b.model) == 72
    pp = gvalues(TM, "GG_PP", 6)
    c = TimesModel(TM.data; switches=copy(sw))
    gput!(c, "GG_PP", empty(pp))
    @test solmip(gasgrid_switches!(c)) && isempty(gasgrids_unported(c))
    gput!(c, "GG_PP", pp)                                                                             # (the data are shared)
end

@testset "a gas grid without points stays linear" begin
    r = gg_variant(data=nopoints)
    @test r.ok && !haskey(r.model.switches, "SOLMIP") && discrete_columns(r.model.model) == 0 && gscalar(r.model, "GG_M1") == 0
    @test !isempty(r.model.eqs.families["EQ_GG_STEP"].keys) && !haskey(r.model.eqs.families, "EQ_GG_WEYMTX")
    # CARD(GG_PP) is taken at compile time (L30): one EPS record is enough, and no pipeline then has points left
    r = gg_variant(data=s -> nopoints(s) * "\nPARAMETER GG_PP\n/\nREG1.2005.TU_GAS_PIPE.GAS.LO.1 EPS\n/;\n")
    @test r.ok && solmip(r.model) && discrete_columns(r.model.model) == 72 && !haskey(r.model.eqs.families, "EQ_GG_WEYMTX")
end

"The case `c` (demo12_gg, demo12_gg2) with its gg.dd changed, generated."
function gg_case(c, data; kw...)
    d = mktempdir()
    write(joinpath(d, "gg.dd"), data(read(joinpath(DD, "demo12_gg", "gg.dd"), String)))
    return run_model(joinpath(DD, c, "$c.run"); dd=[times_demo_dir(), d, joinpath(DD, c)], out=mktempdir(), verbose=false, solve=false, kw...)
end
points(x...) = s -> s * "\nPARAMETER GG_PP\n/\n" * join(x, "\n") * "\n/;\n"
rows(tm, f) = haskey(tm.eqs.families, f) ? length(tm.eqs.families[f].keys) : 0
pipe_ire(tm) = count(k -> "TU_GAS_PIPE" in k, tm.eqs.families["EQ_IRE"].keys)

@testset "GG_KGF and GG_PP are counted when GAMS compiles the run (L8, L30)" begin
    # the only pipeline has one point with no drop: L88 removes it, L94 empties GG_KGF, and DECL still deletes the
    # EQ_IRE rows at the far end of the pipeline, which has linepack (L111-113)
    none = gg_case("demo12_gg", points("REG1.2005.TU_GAS_PIPE.GAS.UP.1 50", "REG2.2005.TU_GAS_PIPE.GAS.LO.1 50"))
    drop = gg_case("demo12_gg", points("REG1.2005.TU_GAS_PIPE.GAS.UP.1 50", "REG2.2005.TU_GAS_PIPE.GAS.LO.1 30"))
    tm = none.model
    @test none.ok && drop.ok && isempty(gvalues(tm, "GG_KGF", 4)) && !isempty(gvalues(tm, "GG_KLP", 4)) && !isempty(gvalues(drop.model, "GG_KGF", 4))
    @test !any(k -> k[2] == "TU_GAS_PIPE", gmembers(tm, "RPC_EQIRE", 4)) && pipe_ire(tm) == 0 == pipe_ire(drop.model)
    @test rows(tm, "EQ_GG_MFLO") == rows(drop.model, "EQ_GG_MFLO") > 0 && rows(tm, "EQ_GG_WEYMTX") == 0 < rows(drop.model, "EQ_GG_WEYMTX")
    # the same model from the pre-solve state, without a switch: GG_M1 tells
    b = TimesModel(tm.data; switches=Dict("REDUCE" => "YES", "VDA" => "YES"), reduce=tm.reduce)
    @test gasgrid_on(b) && solmip(b) && b.switches["POWERFLO"] == "YES"
    b = TimesModel(tm.data; switches=Dict(k => v for (k, v) in tm.switches if !(k in ("SOLMIP", "POWERFLO", TIMES.GG_KGF_CARD))), reduce=tm.reduce)
    generate!(b)
    @test ispass(compare_lp(canonical_from_jump(tm.model), canonical_from_jump(b.model); rtol=0.0))

    # GG_KGF given as an option at year 0 alone: reset by fillparm, and the main block runs (GG_LINK, GG_DENS)
    k = gg_case("demo12_gg", sub("REG1.2005.TU_GAS_PIPE.GAS 4\n" => "REG1.0.TU_GAS_PIPE.GAS 3\n"))
    @test k.ok && isempty(gvalues(k.model, "GG_KGF", 4)) && k.model.switches["POWERFLO"] == "YES"
    @test length(gmembers(k.model, "GG_LINK", 5)) == 2 && isempty(gmembers(k.model, "GG_RTPC", 4)) && rows(k.model, "EQ_GG_MFLO") == 0
    # no GG_KGF at all: no gas grid
    k = gg_case("demo12_gg", sub("REG1.2005.TU_GAS_PIPE.GAS 4\n" => ""))
    @test k.ok && !gasgrid_on(k.model) && !haskey(k.model.switches, "POWERFLO") && isempty(TIMES.gset_opt(k.model.data, "GG_LINK", 5).keys) && pipe_ire(k.model) > 0
end

@testset "GG_PP as an interpolation option alone: a MIP without a pressure point" begin
    # fillparm resets the option (3); the direction is binary, and GG_M1 is 1 for the pipeline
    r = gg_case("demo12_gg2", points("REG1.0.TU_GAS_PIPE.GAS.UP.1 3"))
    f = gg_case("demo12_gg2", identity)
    tm = r.model
    @test r.ok && solmip(tm) && gscalar(tm, "GG_M1") == 1 && isempty(gvalues(tm, "GG_PP", 6)) && isempty(gmembers(tm, "GG_WTX", 3))
    @test discrete_columns(tm.model) == length(tm.vars.families["VAR_GG_Y"].refs) > 0 == discrete_columns(f.model.model)
    @test rows(tm, "EQ_GG_WEYMTX") == rows(tm, "EQ_GG_STEP") == 0 < rows(f.model, "EQ_GG_STEP")                 # L192
    @test rows(tm, "EQ_GG_WEYMST") == rows(f.model, "EQ_GG_WEYMST") > 0 && !any(x -> x[7] == "N", tm.eqs.families["EQ_GG_MBND"].keys)
    # -1, no interpolation, stays (MIN(0,-1)): the pipeline end keeps its place in GG_WTX, without a point to use
    r = gg_case("demo12_gg2", points("REG1.0.TU_GAS_PIPE.GAS.UP.1 -1"))
    @test r.ok && gmembers(r.model, "GG_WTX", 3) == Set([("REG1", "TU_GAS_PIPE", "GAS")]) && rows(r.model, "EQ_GG_WEYMTX") == 0
end

@testset "a negative pressure bound (L53-54: `\$=` assigns what is not 0)" begin
    bound(up, lo) = gg_case("demo12_gg", sub("REG2.2005.GAS.LO 20\n" => lo, "REG2.2005.GAS.UP 60\n" => up))
    prbd(r) = Dict(k[4] => v for (k, v) in gvalues(r.model, "GG_PRBD", 4) if k[1] == "REG2" && k[2] == "2010")
    @test prbd(bound("REG2.2005.GAS.UP -5\n", "")) == Dict("UP" => -5.0, "LO" => -5.0)          # no LO: L53 assigns nothing, L54 lowers LO
    @test prbd(bound("REG2.2005.GAS.UP -5\n", "REG2.2005.GAS.LO EPS\n")) == Dict("UP" => 0.0, "LO" => 0.0)
    @test prbd(bound("REG2.2005.GAS.UP -5\n", "REG2.2005.GAS.LO 20\n")) == Dict("UP" => 20.0, "LO" => 20.0)
end

@testset "STAGES YES clears GG_KGF (init_ext.vda L133), SENSIS does not" begin
    on(sw...) = gasgrid_on(TimesModel(GG.model.data; switches=Dict{String,String}(sw...)))
    @test on() && on("SENSIS" => "YES") && !on("STAGES" => "YES") && !on("SPINES" => "YES") && on("STAGES" => "YES", "SENSIS" => "YES")
    @test TimesModel(GG.model.data; switches=Dict("SENSIS" => "YES")).switches["SOLMIP"] == "YES"
    @test !haskey(TimesModel(GG.model.data; switches=Dict("STAGES" => "YES")).switches, "SOLMIP")
    # nor does GG_KGF set POWERFLO then (L135, after L133); GR_TOP, which the run compiled without STAGES declares, taken away
    function input(sw)
        dd = DumpData(GG.out)
        delete!(dd.dump.symbols, "GR_TOP")
        return TimesModel(dd; switches=Dict(sw => "YES")).switches
    end
    @test !haskey(input("STAGES"), "POWERFLO") && input("SENSIS")["POWERFLO"] == input("REDUCE")["POWERFLO"] == "YES"
end

@testset "GR_TOP declared and no grid data left: POWERFLO is YES (powerflo.vda L16, pp_prelv.vda L114)" begin
    # a dump made after powerflo.vda has emptied PRC_REACT, GR_PTDF and GG_KGF: that GR_TOP is declared is the one sign left
    function emptied(gone...)
        dd = DumpData(GG.out)
        foreach(n -> delete!(dd.dump.symbols, n), ("PRC_REACT", "GR_PTDF", "GG_KGF", "GG_M1", gone...))
        return TimesModel(dd; switches=Dict("REDUCE" => "YES"))
    end
    tm = emptied()
    @test !gasgrid_on(tm) && isempty(TIMES.gparam_opt(tm.data, "PRC_REACT", 3)) && isempty(TIMES.gparam_opt(tm.data, "GR_PTDF", 6))
    @test TIMES.declared(tm.data, "GR_TOP") && get(tm.switches, "POWERFLO", "") == "YES"
    @test !haskey(emptied("GR_TOP").switches, "POWERFLO")
end

@testset "demo12_gg and demo12_gg2 from their DD files: GAMS's matrix (no points, the main block run here)" begin
    for c in ("demo12_gg", "demo12_gg2")
        dd = [times_demo_dir(), joinpath(DD, "demo12_gg"), joinpath(DD, c)]
        r = run_model(joinpath(DD, c, "$c.run"); dd, out=mktempdir(), verbose=false, solve=false)
        fix = joinpath(@__DIR__, "..", "fixtures", c * "_matrix")
        cmp = compare_lp(canonical_from_jump(r.model.model), canonical_from_dump(joinpath(fix, "matrix"), joinpath(fix, "dictmap")); rtol=1e-9)
        @test r.ok && ispass(cmp)
        ispass(cmp) || println(c, ": ", cmp, " ", cmp.examples)
    end
end

@testset "a node without a density takes its grid's (L35)" begin
    # REG2.GAS has none: both nodes are in one grid, so it gets REG1's 0.75, and the rows are the same
    d = mktempdir()
    write(joinpath(d, "gg.dd"), sub("REG2.GAS 0.75\n" => "")(read(joinpath(DD, "demo12_gg", "gg.dd"), String)))
    r = run_model(joinpath(DD, "demo12_gg2", "demo12_gg2.run"); dd=[times_demo_dir(), d, joinpath(DD, "demo12_gg2")], out=mktempdir(), verbose=false, solve=false)
    f = run_model(joinpath(DD, "demo12_gg2", "demo12_gg2.run"); dd=[times_demo_dir(), joinpath(DD, "demo12_gg"), joinpath(DD, "demo12_gg2")], out=mktempdir(), verbose=false, solve=false)
    @test r.ok && gvalues(r.model, "GG_DENS", 2)[("REG2", "GAS")] == 0.75
    @test ispass(compare_lp(canonical_from_jump(r.model.model), canonical_from_jump(f.model.model); rtol=0.0))
end

@testset "with CLI YES and ABS YES: the gas grid's rows are those of its own run" begin
    # no file of the climate extension or of ABS names a symbol of gasgrids.vda or %SOLMIP%; gasgrids.vda names none of theirs
    d = mktempdir()
    f = joinpath(d, "demo12_ggpp.run")
    write(f, sub("\$BATINCLUDE ggpp.dd\n" => "\$BATINCLUDE ggpp.dd\n\$BATINCLUDE cli.dd\n\$BATINCLUDE abs.dd\n",
                 "\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET CLI YES\n\$SET ABS YES")(read(joinpath(DD, "demo12_ggpp", "demo12_ggpp.run"), String)))
    r = run_model(f; dd=[times_demo_dir(); [joinpath(DD, "demo12_" * c) for c in ("ggpp", "gg", "gg2", "cli", "abs")]], out=mktempdir(), verbose=false, solve=false)
    @test r.ok
    both = r.model
    @test both.switches["SOLMIP"] == "YES" && gscalar(both, "GG_M1") == 1 && discrete_columns(both.model) == 72
    @test all(JuMP.is_binary, values(both.vars.families["VAR_GG_Y"].refs))
    flat(c) = (o = JuMP.constraint_object(c); (Dict(JuMP.name(x) => a for (x, a) in o.func.terms if a != 0), o.set))
    gg(tm) = Dict((n, k) => flat(c) for (n, x) in tm.eqs.families if startswith(n, "EQ_GG_") for (k, c) in x.refs)
    @test length(gg(both)) > 848 && gg(both) == gg(TM)
    @test rows(both, "EQ_CLITOT") > 0 && rows(both, "EQ_BS00") > 0
    # the bounds of DECL (L115-126) with those of mod_vars.cli beside them
    bnds(tm) = Dict(JuMP.name(x) => (JuMP.has_lower_bound(x) ? JuMP.lower_bound(x) : -Inf, JuMP.has_upper_bound(x) ? JuMP.upper_bound(x) : Inf)
                    for x in JuMP.all_variables(tm.model) if startswith(JuMP.name(x), "VAR_GG_"))
    @test bnds(both) == bnds(TM) && JuMP.lower_bound(both.vars.families["VAR_CLITOT"].refs[("CO2-GTC", "2030")]) == -15
    # mod_vars.mod (powerflo.vda DECL) before mod_vars.cli and mod_vars.abs (maindrv.mod L77-78); equ_ext.cli before
    # equ_ext.vda, which has the gas grid (L101), and equ_ext.abs (initmty.mod L466-469)
    at(v, n) = something(findfirst(==(n), v))
    @test at(both.vars.order, "VAR_GG_Y") < at(both.vars.order, "VAR_CLITOT") < at(both.vars.order, "VAR_BSPRS")
    @test at(both.eqs.order, "EQ_CLITOT") < at(both.eqs.order, "EQ_GG_MFLO") < at(both.eqs.order, "EQ_BS00")
end

@testset "what stays refused" begin
    stop(r, text) = !r.ok && r.status === :not_translated && r.error isa UnportedError && occursin(text, sprint(showerror, r.error))
    @test stop(gg_variant(run=sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET SOLMIP NO")), "the run sets SOLMIP itself")
    @test stop(gg_variant(run=sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET TIMESTEP 20")), "in a stepped run, TIMESTEP")
    # without a point, a SOLMIP the reader lets through (solve.mod L31 is not true for it) and L62, L106 take as YES
    yes = s -> sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET SOLMIP yes")(s)
    @test stop(gg_variant(run=yes, data=nopoints), "YES but for its letters") && stop(gg_variant(run=yes), "the run sets SOLMIP itself")
    # SOLMIP YES in the run file: the DD reader refuses it, with or without GG_PP (src/dd/controls.jl, solve.mod L31).
    # A gas grid without GG_PP under the SOLMIP YES of RCAP_BLK is translated: test_rcap_blk.jl
    @test_throws r"SOLMIP YES" gg_variant(run=sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET SOLMIP YES"))
end
end
