# M1.6 change 1 (docs/m16-plan.md, "The changes", row 1; gate criterion 6): the Arrow v1 solution
# (src/model/solution.jl; layout in docs/arrow-v1.md), written by every solve TIMES.jl makes.
#
# 1. Round trip on GAMS's LP: demo12 (TIMES_Demo, CC BY 4.0) generated from GAMS's pre-solve
#    fixtures, REDUCE off and on (demo12_off, demo12_red: layer 2 identical to GAMS's CONVERT export
#    in test_public_parity.jl), solved with HiGHS, written, and read back with the harness's reader
#    (TIMES.Reference.load_dump, read_symbol). Every family, every record, every column, exact: the
#    keys and their order, the level (JuMP.value), the marginal (JuMP.reduced_cost of a column,
#    JuMP.dual of a row), the bounds, the scale and the special-value codes. A zero is compared with
#    `==`: the writer gives the solver's -0.0 as 0.0 (-0.0 is the format's EPS).
# 2. A family with no record (possible in a step's model) is listed with its dimension and no file.
# 3. Stepped runs: `solve_stepped!` on the four stepped crafted cases (demo12_step, step2, step3,
#    steplin; test/fixtures/variant_fixtures.toml), with a step hook that writes each step's
#    solution (`write_step_solution`, as run_model's hook does) and reads it back against the
#    step's solved model, exact, as in 1.
# 4. run_model end to end on demo12_step from its run file and DD files (reference/dd/demo12_step):
#    one folder per step, out/steps/<k>/solution, its manifest's step, periods and objective those
#    of the step, as many records as the step's model has columns and rows; no out/solution. Each
#    step's objective against GAMS/CPLEX's of that step (the step fixture's manifest) at 1e-6.
#    With write_solution=false nothing is written.

using Test, TOML, JSON
import JuMP, HiGHS
using TIMES: TimesModel, generate!, write_solution, write_step_solution, step_solution_dir, EqFamily,
             solve_stepped!, times_demo_dir, run_model,
             coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
             eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!
using TIMES.Reference: load_dump, read_symbol, SV_NONE

const RPT_FX = joinpath(@__DIR__, "..", "fixtures")

# The solution in `dir` read back against the solved model `tm`: a list of what differs (empty when
# every value is equal).
function rpt_solution_diffs(tm::TimesModel, dir::AbstractString)
    m = tm.model
    d = load_dump(dir)
    man = JSON.parsefile(joinpath(dir, "manifest.json"))
    bad = String[]
    chk(ok, what) = ok || push!(bad, what)
    chk(man["format"] == "timesjl-dump" && man["format_version"] == 1 && man["content"] == "solution", "manifest header")
    chk(man["objective"] == JuMP.objective_value(m), "objective")
    chk(man["termination"] == string(JuMP.termination_status(m)), "termination")
    chk(man["duals"] == JuMP.has_duals(m) == true, "duals")
    # the symbols: every variable family, then every equation family, in the stores' order
    chk(uppercase.([e["name"] for e in man["symbols"]]) == vcat(tm.vars.order, tm.eqs.order), "symbol order")
    uels = Set(d.uels)
    chk(length(uels) == length(d.uels), "uels unique")
    negzero(v) = any(x -> x == 0 && signbit(x), v)
    function cols!(name, r, keys, lv, mg, lo, up)
        chk(r.keys == keys, "$name: keys")
        chk(all(k -> all(in(uels), k), r.keys), "$name: labels in uels")
        isempty(keys) && return chk(d.symbols[name].file === nothing && d.symbols[name].records == 0, "$name: empty")
        chk(d.symbols[name].records == length(keys), "$name: records")
        for (c, v) in (("level", lv), ("marginal", mg), ("lower", lo), ("upper", up), ("scale", ones(length(keys))))
            chk(r.values[c] == v, "$name: $c")
            chk(!negzero(r.values[c]), "$name: $c has -0.0")
            chk(all(==(SV_NONE), r.special[c]), "$name: $c special values")
        end
    end
    for u in tm.vars.order
        f = tm.vars.families[u]
        vs = [f.refs[k] for k in f.keys]
        chk(d.symbols[u].dimension == TIMES.dimension(f.spec), "$u: dimension")
        lo = [JuMP.is_fixed(v) ? JuMP.fix_value(v) : JuMP.has_lower_bound(v) ? JuMP.lower_bound(v) : -Inf for v in vs]
        up = [JuMP.is_fixed(v) ? JuMP.fix_value(v) : JuMP.has_upper_bound(v) ? JuMP.upper_bound(v) : Inf for v in vs]
        cols!(u, read_symbol(d, u), f.keys, JuMP.value.(vs), JuMP.reduced_cost.(vs), lo, up)
    end
    for u in tm.eqs.order
        f = tm.eqs.families[u]
        cs = [f.refs[k] for k in f.keys]
        sets = [JuMP.constraint_object(c).set for c in cs]
        rb = [TIMES._rowbounds(s) for s in sets]
        # the type from GAMS's input dump where it has one, else from the rows; both the same (=N=: "nonbinding")
        info = get(tm.data.dump.symbols, u, nothing)
        isempty(cs) || chk(d.symbols[u].type == rb[1][3] && (info === nothing || isempty(info.type) || info.type == rb[1][3]),
                           "$u: type")
        cols!(u, read_symbol(d, u), f.keys, JuMP.value.(cs), JuMP.dual.(cs), first.(rb), getindex.(rb, 2))
    end
    return bad
end

function rpt_solve!(tm)
    generate!(tm)
    JuMP.set_optimizer(tm.model, HiGHS.Optimizer)
    JuMP.set_silent(tm.model)
    JuMP.optimize!(tm.model)
    return tm
end

@testset "the solution of a single solve, read back (demo12, GAMS's LP)" begin
    for p in ("demo12_off", "demo12_red")
        spec = only(f for f in TOML.parsefile(joinpath(RPT_FX, "public_fixtures.toml"))["fixture"] if f["prefix"] == p)
        tm = rpt_solve!(TimesModel(joinpath(RPT_FX, p * "_presolve"); reduce=spec["reduce"],
                                   switches=Dict{String,String}(k => string(v) for (k, v) in spec["switches"])))
        @test JuMP.termination_status(tm.model) == JuMP.OPTIMAL
        @test (JuMP.num_constraints(tm.model; count_variable_in_set_constraints=false), JuMP.num_variables(tm.model)) ==
              (spec["rows"], spec["cols"])
        dir = write_solution(tm, mktempdir(); source=p, solver="HiGHS")
        bad = rpt_solution_diffs(tm, dir)
        isempty(bad) || println(p, ": ", first(bad, 10))
        @test isempty(bad)
        man = JSON.parsefile(joinpath(dir, "manifest.json"))
        @test !haskey(man, "step") && !haskey(man, "periods")
        # the solver's -0.0 is written as 0.0 (HiGHS gives -0.0 for levels and duals of demo12)
        @test any(x -> x == 0 && signbit(x), JuMP.dual.(JuMP.all_constraints(tm.model; include_variable_in_set_constraints=false)))
        if p == "demo12_off"
            # a family with no record: listed with its dimension, no file
            push!(tm.eqs.order, "EQ_NORECORD")
            tm.eqs.families["EQ_NORECORD"] = EqFamily("EQ_NORECORD", 3)
            d = load_dump(write_solution(tm, mktempdir()))
            @test d.symbols["EQ_NORECORD"].dimension == 3 && d.symbols["EQ_NORECORD"].records == 0
            @test d.symbols["EQ_NORECORD"].file === nothing && isempty(read_symbol(d, "EQ_NORECORD").keys)
            pop!(tm.eqs.order); delete!(tm.eqs.families, "EQ_NORECORD")
        end
    end
end

@testset "the solution of each step of a stepped run, read back ($p)" for p in ("demo12_step", "demo12_step2", "demo12_step3", "demo12_steplin")
    vx = only(v for v in TOML.parsefile(joinpath(RPT_FX, "variant_fixtures.toml"))["variant"] if v["prefix"] == p)
    tm = TimesModel(joinpath(RPT_FX, p * "_ppm"); reduce=vx["reduce"], switches=Dict{String,String}(vx["switches"]))
    foreach(f -> f(tm), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                         eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!))
    out = mktempdir()
    seen = Int[]
    hook = function (tm, st, info)
        dir = write_step_solution(st, out, info; source=p, solver="HiGHS")
        push!(seen, info.step)
        @test dir == step_solution_dir(out, info.step) == joinpath(out, "steps", string(info.step), "solution")
        bad = rpt_solution_diffs(st, dir)
        isempty(bad) || println(p, " step ", info.step, ": ", first(bad, 10))
        @test isempty(bad)
        man = JSON.parsefile(joinpath(dir, "manifest.json"))
        @test man["step"] == info.step && man["periods"] == info.periods && man["objective"] == info.objective
        d = load_dump(dir)
        @test sum(s.records for s in values(d.symbols) if s.kind === :variable) == info.columns
        @test sum(s.records for s in values(d.symbols) if s.kind === :equation) == info.rows
    end
    steps = solve_stepped!(tm, HiGHS.Optimizer; attributes=("time_limit" => 600.0,), step_hook=hook)
    @test seen == 1:length(steps) && length(steps) >= 2
    @test sort(readdir(joinpath(out, "steps"))) == string.(1:length(steps))
end

@testset "run_model on a stepped run: one solution folder per step (demo12_step)" begin
    case = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_step")
    run = joinpath(case, "demo12_step.run")
    gams = [JSON.parsefile(joinpath(RPT_FX, "demo12_step_step$k", "manifest.json"))["tjl_step_solve"] for k in 1:3]
    out = mktempdir()
    r = run_model(run; dd=[times_demo_dir(), case], out=out, verbose=false)
    @test r.ok && r.status == :solved && length(r.steps) == 3
    @test !isdir(joinpath(out, "solution"))
    @test sort(readdir(joinpath(out, "steps"))) == ["1", "2", "3"]
    for (k, s) in enumerate(r.steps)
        dir = step_solution_dir(out, k)
        man = JSON.parsefile(joinpath(dir, "manifest.json"))
        @test man["step"] == k && man["periods"] == s.periods && man["objective"] == s.objective
        @test man["termination"] == "OPTIMAL" && man["duals"] == true && startswith(man["solver"], "HiGHS.jl")
        d = load_dump(dir)
        @test sum(x.records for x in values(d.symbols) if x.kind === :variable) == s.columns == gams[k]["columns"]
        @test sum(x.records for x in values(d.symbols) if x.kind === :equation) == s.rows == gams[k]["rows"]
        @test only(read_symbol(d, "OBJZ").values["level"]) == s.objective
        @test abs(s.objective - gams[k]["objective"]) <= 1e-6 * max(1.0, abs(gams[k]["objective"]))
    end
    out2 = mktempdir()
    r2 = run_model(run; dd=[times_demo_dir(), case], out=out2, verbose=false, write_solution=false)
    @test r2.ok && !isdir(joinpath(out2, "steps")) && !isdir(joinpath(out2, "solution"))
end
