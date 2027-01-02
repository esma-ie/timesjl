# M1.7 change 2 (1 Jan 2027): early retirement in blocks (RCAP_BLK), the first mixed-integer feature.
# GAMS: init_ext.dsc L19; prepret.dsc L10, L45-47, L70, L72, L92-95, L120-128, v4.9.8 (src/ext/dsc).
# The crafted case demo12_rcapblk from its DD files, TIMES.jl alone, with the values worked out by hand
# from rcapblk.dd and demo12's residual capacities. Parity with GAMS is the gate's.
using Test
import JuMP, HiGHS, JSON
using TIMES: TimesModel, UnportedError, GNum, generate!, gvalues, gput!, gscalar, gset, run_model, times_demo_dir, ret_bounds!, bounds,
             blk_mapval, drcap_bounds!, rcap_blk_unported, solmip, mip_gap!, set_mip_gap!, discrete_columns
using TIMES.Reference: canonical_from_jump, compare_lp, evaluate_point, ispass

const RBLK_CASE = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_rcapblk")
rblk_run(; file=joinpath(RBLK_CASE, "demo12_rcapblk.run"), dd=RBLK_CASE, kw...) =
    run_model(file; dd=[times_demo_dir(), dd], out=mktempdir(), verbose=false, threads=2, kw...)
"A copy of the case with its run file and its DD file changed."
function rblk_variant(; run=identity, data=identity, solve=false)
    d = mktempdir()
    write(joinpath(d, "demo12_rcapblk.run"), run(read(joinpath(RBLK_CASE, "demo12_rcapblk.run"), String)))
    write(joinpath(d, "rcapblk.dd"), data(read(joinpath(RBLK_CASE, "rcapblk.dd"), String)))
    return rblk_run(; file=joinpath(d, "demo12_rcapblk.run"), dd=d, solve)
end
sub(p...) = s -> (foreach(q -> occursin(first(q), s) || error("no $(first(q))"), p); replace(s, p...))

const RBLK = rblk_run()
const RBLK_COAL = 89.372771062763          # PRC_RESID of REG1's ELCTECOA00 in 2005, 0 in 2035 (base.dd)

@testset "demo12_rcapblk: the switch and the rows of EQ_DSCRET" begin
    tm = RBLK.model
    @test solmip(tm) && tm.switches["DSC"] == "NO"                                     # init_ext.dsc L19, L23
    v, e = tm.vars.families["VAR_DRCAP"], tm.eqs.families["EQ_DSCRET"]
    @test Set((k[1], k[2], k[4]) for k in e.keys) ==
          Set([("REG1", "2004", "ELCTECOA00"), ("REG1", "1960", "ELCREHYD00"), ("REG1", "1980", "ELCREHYD00"),
               ("REG2", "1960", "ELCREHYD00"), ("REG2", "1980", "ELCREHYD00"), ("REG2", "2004", "ELCTEOIL00"),
               ("REG1", "2010", "ELCTNGAS01"), ("REG1", "2015", "ELCTNGAS01"), ("REG1", "2020", "ELCTNGAS01"),
               ("REG1", "2030", "ELCTNGAS01")])
    # L92: VNTRT leaves out the period the vintage is built in
    @test [k[3] for k in e.keys if k[2] == "2020"] == ["2030", "2050"]
    # L94-95, the coal plant in 2010: 5 of the 30 years of its linear decline are forced (RTFORC)
    row(k...) = JuMP.constraint_object(e.refs[k])
    forc = RBLK_COAL * 5 / 30
    c = row("REG1", "2004", "2010", "ELCTECOA00")
    terms = Dict(JuMP.name(x) => a for (x, a) in c.func.terms)
    s = sign(terms["VAR_SCAP(REG1,2004,2010,ELCTECOA00)"])
    @test length(terms) == 3 && abs(s) == 1
    @test s * terms["VAR_DRCAP(REG1,2004,2010,ELCTECOA00,2)"] == -20
    @test s * terms["VAR_DRCAP(REG1,2004,2010,ELCTECOA00,1)"] ≈ -(RBLK_COAL - forc) rtol = 1e-12
    @test c.set isa JuMP.MOI.EqualTo
    @test s * c.set.value ≈ forc rtol = 1e-12
    # new capacity: NCAP_PASTI 0, so no "all of the rest" column (a zero coefficient)
    @test !haskey(v.refs, ("REG1", "2020", "2030", "ELCTNGAS01", "1")) && haskey(v.refs, ("REG1", "2020", "2030", "ELCTNGAS01", "2"))
    # mod_equa.mod L212: EQ_DSCRET is the first of the four of prepret.dsc
    @test findfirst(==("EQ_DSCRET"), tm.eqs.order) < findfirst(==("EQ_CUMRET"), tm.eqs.order)
end

@testset "demo12_rcapblk: integer columns and their bounds (L45-46, L122-128)" begin
    v = RBLK.model.vars.families["VAR_DRCAP"].refs
    @test length(v) == 57 == discrete_columns(RBLK.model.model)
    @test all(x -> JuMP.is_integer(x) && !JuMP.is_binary(x) && JuMP.lower_bound(x) == 0, values(v))
    up(k...) = JuMP.has_upper_bound(v[k]) ? JuMP.upper_bound(v[k]) : Inf
    for (k, blocks, rest) in ((("REG1", "2004", "2010", "ELCTECOA00"), 4, 1),          # 89.37 / 20 = 4.47; 74.48 / 20 = 3.72
                              (("REG1", "1960", "2005", "ELCREHYD00"), 3, 1),          # 15 / 4 = 3.75
                              (("REG1", "1980", "2005", "ELCREHYD00"), 4, 0),          # 16 / 4 = 4: the blocks can retire it all
                              (("REG2", "1960", "2005", "ELCREHYD00"), 6, 0),          # 15 / 2.5 = 6
                              (("REG2", "1980", "2005", "ELCREHYD00"), 2, 1),          # 16 / 6 = 2.67
                              (("REG2", "2004", "2010", "ELCTEOIL00"), 10, Inf))       # not in PRC_RCAP: VAR_SCAP.UP INF; L125 skips it
        @test (up(k..., "2"), up(k..., "1")) == (blocks, rest)
    end
    @test up("REG1", "2020", "2030", "ELCTNGAS01", "2") == 10
    # VAR_SCAP stays continuous
    @test !any(JuMP.is_integer, values(RBLK.model.vars.families["VAR_SCAP"].refs))
end

@testset "drcap_bounds!: a rest of more than 10 blocks" begin
    # L125: |COEF - MIN(10,ROUND(COEF))| > 1E-9. 16 / 1.6 = 10 blocks: '1' not needed; 16 / 1 = 16: needed; 16 / 32 = 0.5
    tm = TimesModel(RBLK.model.data; switches=RBLK.model.switches)
    k = ("REG1", "1980", "ELCREHYD00")
    for (b, blocks, rest) in ((1.6, 10, 0), (1.0, 10, 1), (32.0, 0, 1), (16.0, 1, 0))
        gput!(tm, "RCAP_BLK", Dict(k => b))
        bt = ret_bounds!(TIMES.BoundTable(), tm)
        @test bounds(bt, tm, "VAR_DRCAP", ("REG1", "1980", "2005", "ELCREHYD00", "2")) == (0, blocks)
        @test bounds(bt, tm, "VAR_DRCAP", ("REG1", "1980", "2005", "ELCREHYD00", "1")) == (0, rest)
        # L125 reaches every process of PRC_RCAP: without a block COEF_CAP is 0, so the bound is 0
        @test bounds(bt, tm, "VAR_DRCAP", ("REG2", "2004", "2005", "ELCTEGAS00", "1")) == (0, 0)
    end
    gput!(tm, "RCAP_BLK", Dict{NTuple{3,String},Float64}())
    @test !haskey(ret_bounds!(TIMES.BoundTable(), tm).recs, "VAR_DRCAP")                   # IF(CARD(RCAP_BLK)
    gput!(tm, "RCAP_BLK", Dict(k => 4.0))
end

@testset "demo12_rcapblk: solved in whole blocks" begin
    tm, m = RBLK.model, RBLK.model.model
    @test RBLK.ok && RBLK.termination_status == JuMP.OPTIMAL
    @test ("mip_rel_gap" => 0.0) in RBLK.solver_options
    val(n, k...) = JuMP.value(tm.vars.families[n].refs[k])
    for (r, v, t, p) in tm.eqs.families["EQ_DSCRET"].keys, j in ("1", "2")
        haskey(tm.vars.families["VAR_DRCAP"].refs, (r, v, t, p, j)) || continue
        x = val("VAR_DRCAP", r, v, t, p, j)
        @test abs(x - round(x)) <= 1e-6
    end
    @test val("VAR_SCAP", "REG1", "2004", "2005", "ELCTECOA00") ≈ 20 atol = 1e-6              # one block of four
    @test val("VAR_SCAP", "REG1", "2004", "2010", "ELCTECOA00") ≈ RBLK_COAL atol = 1e-6       # all of the rest
    # layer 3's evaluation: the optimum is a point of the model, and half a block is not
    lp = canonical_from_jump(m)
    x = Dict(TIMES.Reference.jump_name_key(JuMP.name(c)) => JuMP.value(c) for c in JuMP.all_variables(m))
    g = evaluate_point(lp, x)
    @test g.feasible
    @test g.objective ≈ RBLK.objective rtol = 1e-9
    key(n) = TIMES.Reference.jump_name_key(n)
    y = copy(x); y[key("VAR_DRCAP(REG1,2004,2005,ELCTECOA00,2)")] += 0.5; y[key("VAR_SCAP(REG1,2004,2005,ELCTECOA00)")] += 10
    b = evaluate_point(lp, y)
    @test !b.feasible
    @test b.max_integrality_violation ≈ 0.5 atol = 1e-6
    # no marginals from the solver: written as NA, said in the manifest, and no base prices
    @test !JuMP.has_duals(m)
    man = JSON.parsefile(joinpath(RBLK.out, "solution", "manifest.json"))
    @test man["duals"] == false
    @test !isdir(joinpath(RBLK.out, "com_bprice"))
    # without the integers the objective is lower by 3.6e-5 of it: a lost type cannot pass layer 3
    obj = RBLK.objective
    undo = JuMP.relax_integrality(m)
    JuMP.optimize!(m)
    @test (obj - JuMP.objective_value(m)) / obj > 1e-5
    undo()
end

@testset "the same model from the pre-solve state" begin
    # SOLMIP is not in a dump: dsc_data_switches! sets it from RCAP_BLK and the run's own controls
    a = rblk_run(solve=false).model
    sw = Dict(k => v for (k, v) in a.switches if k != "SOLMIP")
    b = TimesModel(a.data; switches=sw, reduce=a.reduce)
    generate!(b)
    la, lb = canonical_from_jump(a.model), canonical_from_jump(b.model)
    @test ispass(compare_lp(la, lb; rtol=0.0))
    @test JuMP.name.(JuMP.all_variables(a.model)) == JuMP.name.(JuMP.all_variables(b.model))
end

@testset "an EPS block: MAPVAL(RCAP_BLK) of L70 and L72" begin
    # REG1 gas: RCAP_BND LO 5 and no 'N' record (RCAP_BND data, so PRC_RCAP comes from L24), with and without an EPS block
    bnd = "\nPARAMETER\nRCAP_BND ' '/\nREG1.2005.ELCTEGAS00.LO 5\nREG1.2030.ELCTEGAS00.LO 5\n/\n"
    lower(s) = s * bnd
    epsb(s) = sub("REG2.2005.ELCTEOIL00 2\n" => "REG2.2005.ELCTEOIL00 2\nREG1.2005.ELCTEGAS00 0\n")(s) * bnd
    a, b = rblk_variant(data=lower).model, rblk_variant(data=epsb).model
    k = ("REG1", "2004", "2010", "ELCTEGAS00")
    @test isempty(blk_mapval(a)) && ("REG1", "2004", "ELCTEGAS00") in blk_mapval(b) && all(x -> x[1] == "REG1" && x[3] == "ELCTEGAS00", blk_mapval(b))
    @test !haskey(gvalues(b, "RCAP_BLK", 3), ("REG1", "2004", "ELCTEGAS00"))                  # L122
    ba, bb = ret_bounds!(TIMES.BoundTable(), a), ret_bounds!(TIMES.BoundTable(), b)
    forc = 41.4504377831498 * 5 / 20                                                          # PRC_RESID to 0 in 2025
    k5 = ("REG1", "2004", "2005", "ELCTEGAS00")                                               # RCAP_BND is not interpolated: 2005 has the LO
    @test bounds(ba, a, "VAR_RCAP", k5)[1] ≈ 5 && bounds(bb, b, "VAR_RCAP", k5)[1] == 0       # L72: no LO
    @test bounds(ba, a, "VAR_SCAP", k)[2] ≈ 41.4504377831498
    @test all(≈(forc), bounds(bb, b, "VAR_SCAP", k))                                          # L70 and L78: PASTSUM 1, fixed to RTFORC
    @test !any(x -> x[4] == "ELCTEGAS00", b.eqs.families["EQ_DSCRET"].keys)
end

@testset "blocks with no retirement data, with REDUCE NO, with DC power flow" begin
    dd(c) = joinpath(@__DIR__, "..", "..", "reference", "dd", c)
    # no PRC_RCAP, RCAP_BND or PRC_REFIT: prepret.dsc exits at L20 (no VNRET), so RCAP_BLK does nothing
    off = rblk_variant(data=s -> replace(s, r"SET PRC_RCAP\n/\n.*?/\n"s => ""))
    @test off.ok && solmip(off.model) && discrete_columns(off.model.model) == 0
    @test !haskey(off.model.eqs.families, "EQ_DSCRET") || isempty(off.model.eqs.families["EQ_DSCRET"].keys)
    # the variant REDUCE NO of the gate: more rows, the same optimum
    full = rblk_variant(run=sub("\$SET REDUCE  YES" => "\$SET REDUCE  NO"), solve=true)
    @test full.ok && discrete_columns(full.model.model) == 57
    @test full.objective ≈ RBLK.objective rtol = 1e-6
    # SOLMIP YES with %DSC% NO leaves the PTDF equations linear (powerflo.vda L165, L229 ask for both)
    ptdf = rblk_variant(data=s -> s * "\n" * join((read(joinpath(dd("demo12_" * f), f * ".dd"), String) for f in ("pf", "pfa", "pfd", "ptdf")), "\n"))
    @test ptdf.ok && discrete_columns(ptdf.model.model) == 57 && !isempty(gvalues(ptdf.model, "GR_PTDF", 6))
end

@testset "what stays refused" begin
    stop(r, text) = !r.ok && r.status === :not_translated && r.error isa UnportedError && occursin(text, sprint(showerror, r.error))
    # the DSC extension is not loaded: GAMS clears the blocks (L120) and solves an LP
    @test stop(rblk_variant(run=sub("DSCAUTO               YES" => "DSCAUTO               NO")), "SOLMIP is not YES")
    @test stop(rblk_variant(data=sub("ELCTECOA00 20" => "ELCTECOA00 INF")), "infinite retirement block")
    # lumpy investments
    @test stop(rblk_variant(data=s -> s * "\nPARAMETER\nNCAP_SEMI ' '/\nREG1.2005.ELCTNGAS01 1\n/\n"), "NCAP_SEMI")
    tm = TimesModel(RBLK.model.data; switches=merge(RBLK.model.switches, Dict("TIMESTEP" => "15")))
    @test any(contains("TIMESTEP"), rcap_blk_unported(tm))
    tm.switches["SOLMIP"] = "NO"
    @test any(contains("SOLMIP is not YES"), rcap_blk_unported(tm))
end

# a two-way gas pipeline (demo12_gg2): the direction columns are binary under SOLMIP YES, whatever set it (gasgrids.vda L62, L106)
const RBLK_GG = "\n" * join((read(joinpath(@__DIR__, "..", "..", "reference", "dd", f...), String) for f in (("demo12_gg", "gg.dd"), ("demo12_gg2", "gg2.dd"))), "\n")

@testset "RCAP_BLK with a gas grid (M1.7 change 3)" begin
    r = rblk_variant(data=s -> s * RBLK_GG, solve=true)
    tm = r.model
    gg(f) = haskey(tm.eqs.families, f) ? tm.eqs.families[f].keys : Tuple[]
    y = tm.vars.families["VAR_GG_Y"].refs
    @test r.ok && r.termination_status == JuMP.OPTIMAL && gscalar(tm, "GG_M1") == 1
    @test !isempty(y) && all(JuMP.is_binary, values(y)) && discrete_columns(tm.model) == 57 + length(y)
    # GG_M1 = 1 and no pressure point: no N row of EQ_GG_MBND (L163), no EQ_GG_STEP (L192), all three EQ_GG_PDIF1 (L183)
    @test isempty(gg("EQ_GG_STEP")) && isempty(gg("EQ_GG_WEYMTX")) && !isempty(gg("EQ_GG_WEYMST"))
    @test !isempty(gg("EQ_GG_MBND")) && all(k -> k[7] == "FX", gg("EQ_GG_MBND")) && Set(k[7] for k in gg("EQ_GG_PDIF1")) == Set(("1", "2", "99"))
    # the gas grid leaves the retirement rows as they are
    @test Set(gg("EQ_DSCRET")) == Set(RBLK.model.eqs.families["EQ_DSCRET"].keys)
end

@testset "RCAP_BLK DEFINED without a record: SOLMIP YES (init_ext.dsc L19)" begin
    # DEFINED after initmty.mod L455's $KILL, as GAMS 54.6.1 gives it (compile only, 1 Jan 2027; G141). With a gas grid GAMS
    # then has binary columns (gasgrids.vda L62, L106); without one nothing is integer
    gg = RBLK_GG
    blocks(new) = s -> replace(s, r"PARAMETER\nRCAP_BLK ' '/\n.*?\n/\n"s => new)
    @test !occursin("RCAP_BLK ' '/", blocks("")(read(joinpath(RBLK_CASE, "rcapblk.dd"), String)))
    for (stmt, defined) in (("", false), ("PARAMETER RCAP_BLK(REG,ALLYEAR,PRC);\n", false), ("PARAMETER RCAP_BLK //;\n", true),
                            ("PARAMETER\nRCAP_BLK ' '/\n/\n", true), ("PARAMETER\nRCAP_BLK ' '/\nREG1.2005.ELCTECOA00 0\n/\n", true),
                            ("\$OFFEPS\nPARAMETER RCAP_BLK / REG1.2005.ELCTECOA00 0 /;\n\$ONEPS\n", true),
                            # G141: no data statement, but a line that clears the symbol
                            ("\$CLEAR RCAP_BLK\n", true), ("OPTION CLEAR=RCAP_BLK;\n", true), ("option Kill = rcap_blk;\n", true),
                            ("\$KILL RCAP_BLK\n", false), ("\$CLEAR RCAP_BLK\n\$KILL RCAP_BLK\n", false))
        r = rblk_variant(data=s -> blocks(stmt)(s) * gg)
        @test solmip(r.model) == defined
        if defined
            @test r.ok && r.status === :generated && discrete_columns(r.model.model) == length(r.model.vars.families["VAR_GG_Y"].refs) > 0
        else
            @test r.ok && r.status === :generated && !haskey(r.model.switches, "SOLMIP") && discrete_columns(r.model.model) == 0
        end
    end
    plain = rblk_variant(data=blocks("PARAMETER RCAP_BLK //;\n"))
    @test plain.ok && plain.status === :generated && solmip(plain.model) && discrete_columns(plain.model.model) == 0
    # a SOLMIP of the run: L19 replaces a $SETGLOBAL, the run file's own $SET hides L19's global; no DSC extension, no L19
    for (run, want) in ((sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SETGLOBAL SOLMIP NO"), true),
                        (sub("\$SET REDUCE  YES" => "\$SET REDUCE  YES\n\$SET SOLMIP NO"), false),
                        (sub("DSCAUTO               YES" => "DSCAUTO               NO"), false))
        r = rblk_variant(; run, data=s -> blocks("PARAMETER RCAP_BLK //;\n")(s) * gg)
        @test r.ok && solmip(r.model) == want == (discrete_columns(r.model.model) > 0)
    end
end

@testset "mip_gap!: a zero gap for discrete columns alone, and the user's own kept" begin
    m = JuMP.Model()
    JuMP.@variable(m, 0 <= x <= 4)
    @test discrete_columns(m) == 0
    at = Pair{String,Any}["threads" => 2]
    @test !mip_gap!(at, m) && at == ["threads" => 2]
    JuMP.set_integer(x)
    @test discrete_columns(m) == 1 && mip_gap!(at, m) && at == ["threads" => 2, "mip_rel_gap" => 0.0]
    own = Pair{String,Any}["mip_rel_gap" => 0.01]
    @test !mip_gap!(own, m) && own == ["mip_rel_gap" => 0.01]
    JuMP.@variable(m, y in JuMP.Semicontinuous(1.0, 2.0)); JuMP.@variable(m, z, Bin)
    JuMP.@variable(m, w[1:3] in JuMP.SOS1())
    @test discrete_columns(m) == 6
    JuMP.set_optimizer(m, HiGHS.Optimizer)
    @test JuMP.get_attribute(set_mip_gap!(m), "mip_rel_gap") == 0.0
    f = joinpath(mktempdir(), "highs.opt"); write(f, "mip_rel_gap 0.5\n")
    r = rblk_run(optfile=f, write_solution=false)
    @test r.ok && last(only(p for p in r.solver_options if first(p) == "mip_rel_gap")) == 0.5
end
