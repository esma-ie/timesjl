# M1.7 change 3 (2 Jan 2027): gas grids with pressure points (GG_PP), against gasgrids.vda (v4.9.8) run by GAMS itself
# on random synthetic grids (scripts/make_gasgrid_unit.jl): one-way, two-way, branching, chained and intra-region
# pipelines, points by UP and LO, 'N' counts, both or neither, with EPS, absent values and labels beyond OMG's 51.
# Compared: what the interpolation, the main block and DECL write, and every row, column, bound and type of MODEL.
module GasgridsMip
using Test
using JuMP: JuMP
using TIMES: TIMES, TimesModel, DumpData, InterpState, layer1, powerflo_prep!, gasgrids_main!, gasgrids_decl!, eq_gg!, bnd_gasgrids!,
             gasgrid_switches!, gvalues, gmembers, gscalar, solmip, default_bounds, BoundTable
using TIMES.Reference: ispass, canonical_from_dump, canonical_from_jump, compare_lp, CanonicalLP

const GG_UNIT = get(ENV, "GG_UNIT_DIR", joinpath(@__DIR__, "..", "fixtures", "gasgrid_unit_gams"))
const GG_OUT = ["GG_DENS", "GG_GAMMA", "GG_KGF", "GG_KLP", "GG_PRBD", "GG_PP", "GG_ARC", "GG_TOP", "GG_LINK", "GG_EDGE", "GG_WINK", "GG_RTC",
                "GG_RTPC", "GG_WTX", "OMG", "GG_M1", "GG_MM", "GG_PPM", "GG_PPW", "IRE_FLOSUM"]
const GG_SCRATCH = ["CNT", "F", "Z", "DFUNC", "MY_F", "DONE"]                        # compared by value: a scalar here holds no EPS

"The model of one instance: the preprocessed state after the main block."
function gg_state(dir)
    tm = TimesModel(DumpData(joinpath(dir, "in")); switches=Dict("POWERFLO" => "YES"))
    gasgrid_switches!(tm)
    gscalar(tm, "G_NOINTERP") == 0 && powerflo_prep!(InterpState(tm))
    return gasgrids_main!(tm)
end

"The bounds of DECL on the columns, the declared default elsewhere (as `apply_bounds!`)."
function gg_bounds!(tm)
    bt = bnd_gasgrids!(BoundTable(), tm)
    for (name, f) in tm.vars.families, k in f.keys
        lo, up = get(get(bt.recs, name, Dict()), k, default_bounds(tm, name))
        JuMP.set_lower_bound(f.refs[k], lo)
        isinf(up) ? (JuMP.has_upper_bound(f.refs[k]) && JuMP.delete_upper_bound(f.refs[k])) : JuMP.set_upper_bound(f.refs[k], up)
    end
end

"The rows, columns, bounds and types of the GAMS model, without its dummy objective."
function gg_gams(dir)
    g = canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "dictmap"))
    drop(k) = startswith(k, "OBJZ") || startswith(k, "EQ_OBJ")
    return CanonicalLP(filter(((k, _),) -> !drop(k), g.rows), filter(((k, _),) -> !drop(k), g.cols),
                       filter(((k, _),) -> !(drop(k[1]) || drop(k[2])), g.coefs), :feasibility, 0.0, g.sos)
end

@testset "gasgrids.vda against GAMS on random grids" begin
    n = Dict{String,Int}()
    for seed in sort!(parse.(Int, readdir(GG_UNIT)))
        dir = joinpath(GG_UNIT, string(seed))
        tm = gg_state(dir)
        r = layer1(tm, DumpData(joinpath(dir, "out")), GG_OUT; rtol=1e-12)
        foreach(d -> ispass(d) || println(seed, ": ", d, " ", d.examples), r)
        @test [d.name for d in r] == GG_OUT && all(ispass, r)
        out = TimesModel(DumpData(joinpath(dir, "out")))
        @test all(s -> isapprox(gscalar(tm, s), gscalar(out, s); rtol=1e-12), GG_SCRATCH)
        gasgrids_decl!(tm)
        @test all(ispass, layer1(tm, DumpData(joinpath(dir, "eqire")), ["RPC_EQIRE"]))
        n["seeds"] = get(n, "seeds", 0) + 1
        n["records"] = get(n, "records", 0) + sum(d -> d.n_ref, r)
        isdir(joinpath(dir, "matrix")) || continue        # GAMS stops before CONVERT where a lower bound is above the upper
        eq_gg!(tm)
        gg_bounds!(tm)
        c = compare_lp(canonical_from_jump(tm.model), gg_gams(dir); rtol=1e-11)
        ispass(c) || println(seed, ": ", c, " ", c.examples)
        @test ispass(c)
        foreach(((f, (a, _)),) -> n[f] = get(n, f, 0) + a, c.families)
        n["matrices"] = get(n, "matrices", 0) + 1
    end
    haskey(ENV, "GG_UNIT_DIR") && foreach(println, sort!(collect(n)))
    @test n["EQ_GG_WEYMTX"] > 100 && n["VAR_GG_Y"] > 10 && n["EQ_GG_WEYMST"] > 10
end
end
