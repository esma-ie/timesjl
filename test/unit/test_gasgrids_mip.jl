# M1.7 change 3 (2 Jan 2027): gas grids with pressure points (GG_PP), against gasgrids.vda (v4.9.8) run by GAMS itself
# on random synthetic grids (scripts/make_gasgrid_unit.jl): one-way, two-way, branching, chained and intra-region
# pipelines, points by UP and LO, 'N' counts, both or neither, with EPS, absent values and labels beyond OMG's 51.
# Since 2 Jan 2027, round 2: grids whose GG_KGF or GG_PP has records when GAMS compiles the run and none later, and
# grids under SOLMIP YES without GG_PP (the kinds of the script's header), each built in two ways (`gg_state`).
# Compared: what the interpolation, the main block and DECL write, and every row, column, bound and type of MODEL.
module GasgridsMip
using Test
using JuMP: JuMP
using TIMES: TIMES, TimesModel, DumpData, InterpState, layer1, powerflo_prep!, gasgrids_main!, gasgrids_decl!, eq_gg!, bnd_gasgrids!,
             gvalues, gmembers, gscalar, solmip, default_bounds, BoundTable
using TIMES.Reference: ispass, canonical_from_dump, canonical_from_jump, compare_lp, CanonicalLP

const GG_UNIT = get(ENV, "GG_UNIT_DIR", joinpath(@__DIR__, "..", "fixtures", "gasgrid_unit_gams"))
const GG_OUT = ["GG_DENS", "GG_GAMMA", "GG_KGF", "GG_KLP", "GG_PRBD", "GG_PP", "GG_ARC", "GG_TOP", "GG_LINK", "GG_EDGE", "GG_WINK", "GG_RTC",
                "GG_RTPC", "GG_WTX", "OMG", "GG_M1", "GG_MM", "GG_PPM", "GG_PPW", "IRE_FLOSUM"]
const GG_SCRATCH = ["CNT", "F", "Z", "DFUNC", "MY_F", "DONE"]                        # compared by value: a scalar here holds no EPS

"""
The model of one instance, after the main block. What GAMS counts when it compiles (GG_KGF: L8; GG_PP: L30) is known
- `:data`: from the records of the input state alone: the dump's signs (GG_M1 declared, the type of VAR_GG_Y, which a
  run from DD files does not have) are taken away, and the switches go along from step to step. SOLMIP is given where GG_PP does not set it;
- `:dump`: from the signs of a GAMS dump alone: a new model without a switch at every step.
"""
function gg_state(dir, way)
    dd = DumpData(joinpath(dir, "in"))
    mip = dd.dump.symbols["VAR_GG_Y"].type == "binary"
    sw = Dict{String,String}()
    if way === :data
        foreach(n -> delete!(dd.dump.symbols, n), ("GG_M1", "VAR_GG_Y"))
        mip && isempty(gvalues(TimesModel(dd), "GG_PP", 6)) && (sw["SOLMIP"] = "YES")
    end
    tm = TimesModel(dd; switches=sw)
    @test solmip(tm) == mip && tm.switches["POWERFLO"] == "YES"
    gscalar(tm, "G_NOINTERP") == 0 && powerflo_prep!(InterpState(tm))
    return gg_again(gasgrids_main!(gg_again(tm, way)), way)
end
"The same state in a new model that has to find the switches again, for `:dump`."
gg_again(tm, way) = way === :dump ? TimesModel(tm.data) : tm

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
    add(k, x=1) = n[k] = get(n, k, 0) + x
    for name in sort!(readdir(GG_UNIT)), way in (:data, :dump)
        dir = joinpath(GG_UNIT, name)
        kind = occursin('-', name) ? first(split(name, '-')) : "any"
        tm = gg_state(dir, way)
        r = layer1(tm, DumpData(joinpath(dir, "out")), GG_OUT; rtol=1e-12)
        foreach(d -> ispass(d) || println(name, " ", way, ": ", d, " ", d.examples), r)
        @test [d.name for d in r] == GG_OUT && all(ispass, r)
        out = TimesModel(DumpData(joinpath(dir, "out")))
        @test all(s -> isapprox(gscalar(tm, s), gscalar(out, s); rtol=1e-12), GG_SCRATCH)
        gasgrids_decl!(tm)
        eqire = layer1(tm, DumpData(joinpath(dir, "eqire")), ["RPC_EQIRE"])
        all(ispass, eqire) || println(name, " ", way, ": ", eqire)
        @test all(ispass, eqire)
        # past the main block GG_M1 alone tells
        own = TimesModel(tm.data)
        @test solmip(own) == solmip(tm) && own.switches["POWERFLO"] == "YES"
        if way === :data
            add("$kind grids")
            add("$kind records", sum(d -> d.n_ref, r))
            isempty(gvalues(tm, "GG_KGF", 4)) && add("$kind grids, GG_KGF empty after the main block")
            length(gmembers(tm, "RPC_EQIRE", 4)) < length(gmembers(TimesModel(DumpData(joinpath(dir, "in"))), "RPC_EQIRE", 4)) &&
                isempty(gvalues(tm, "GG_KGF", 4)) && add("$kind grids, GG_KGF empty and EQ_IRE rows deleted")
        end
        isdir(joinpath(dir, "matrix")) || continue        # GAMS stops before CONVERT where a lower bound is above the upper
        tm = gg_again(tm, way)
        eq_gg!(tm)
        gg_bounds!(tm)
        c = compare_lp(canonical_from_jump(tm.model), gg_gams(dir); rtol=1e-11)
        ispass(c) || println(name, " ", way, ": ", c, " ", c.examples)
        @test ispass(c)
        way === :data || continue
        foreach(((f, (a, _)),) -> (add(f, a); add("$kind $f", a)), c.families)
        add("$kind matrices")
    end
    haskey(ENV, "GG_UNIT_DIR") && foreach(println, sort!(collect(n)))
    @test n["EQ_GG_WEYMTX"] > 100 && n["VAR_GG_Y"] > 10 && n["EQ_GG_WEYMST"] > 10
    # the fixture reaches what it is for
    @test n["emptied grids, GG_KGF empty and EQ_IRE rows deleted"] > 0 && n["kgfoption grids, GG_KGF empty after the main block"] > 0
    @test all(k -> n["$k VAR_GG_Y"] > 10 && !haskey(n, "$k EQ_GG_WEYMTX"), ("ppoption", "solmip"))
end
end
