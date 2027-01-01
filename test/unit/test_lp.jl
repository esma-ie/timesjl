using TIMES.Reference
import TIMES.Reference: canonical_key, jump_name_key, canonical_from_moi
using JuMP
import HiGHS

@test canonical_key("eqe_combal", ("reg1", 2020, "elc")) == "EQE_COMBAL(REG1,2020,ELC)"
@test jump_name_key("VAR_ACT[REG1,2020,2020,ELC01,ANNUAL]") == "VAR_ACT(REG1,2020,2020,ELC01,ANNUAL)"
@test jump_name_key("EQ_OBJ") == "EQ_OBJ"
@test jump_name_key("VAR_ACT('REG1','2020')") == "VAR_ACT(REG1,2020)"
@test_throws ArgumentError jump_name_key("")

"A two-region toy LP written the way TIMES.jl will write its models: named containers."
function toy(; cost=2.0, cap=10.0, extra_row=false)
    m = Model()
    R = ["REG1", "REG2"]
    @variable(m, VAR_ACT[r in R] >= 0)
    @variable(m, VAR_NCAP[r in R] >= 0, upper_bound = cap)
    @variable(m, objZ)
    @constraint(m, EQG_COMBAL[r in R], VAR_ACT[r] >= 3.0)
    @constraint(m, EQL_CAPACT[r in R], VAR_ACT[r] - VAR_NCAP[r] <= 0)
    @constraint(m, EQ_OBJ, objZ == sum(cost * VAR_ACT[r] + 1.0 * VAR_NCAP[r] for r in R))
    extra_row && @constraint(m, EXTRA, VAR_ACT["REG1"] <= 100)
    @objective(m, Min, objZ)
    return m
end

a = canonical_from_jump(toy())
@test length(a.rows) == 5 && length(a.cols) == 5
@test a.rows["EQG_COMBAL(REG1)"] == RowData(3.0, Inf)
@test a.coefs[("EQ_OBJ", "VAR_ACT(REG2)")] == -2.0
@test a.cols["VAR_NCAP(REG1)"].ub == 10.0
@test a.cols["OBJZ"].obj == 1.0 && a.objsense == :min

@test ispass(compare_lp(a, canonical_from_jump(toy())))
c = compare_lp(a, canonical_from_jump(toy(; cost=2.0 + 1e-6)))
@test !ispass(c) && c.counts[:coef_value] == 2
c = compare_lp(a, canonical_from_jump(toy(; cap=11.0)))
@test c.counts[:col_bounds] == 2
c = compare_lp(a, canonical_from_jump(toy(; extra_row=true)))
@test c.counts[:row_only_right] == 1
@test c.families["EXTRA"] == (0, 1) && c.families["EQG_COMBAL"] == (2, 2)

# A constant inside a constraint function is moved to the bounds.
m = Model(); @variable(m, x[1:1] >= 0); @constraint(m, c1, x[1] + 5 >= 7); @objective(m, Min, x[1])
@test canonical_from_jump(m).rows["C1"] == RowData(2.0, Inf)

# MPS round trip: the route used for GAMS CONVERT exports.
mktempdir() do dir
    path = joinpath(dir, "toy.mps")
    write_to_file(toy(), path)
    b = canonical_from_mps(path)
    @test ispass(compare_lp(a, b))
end

# Layer 3: an optimum found in one model, evaluated in the other.
m = toy(); set_optimizer(m, HiGHS.Optimizer); set_silent(m); optimize!(m)
@test termination_status(m) == OPTIMAL
x = Dict(jump_name_key(name(v)) => value(v) for v in all_variables(m))
ev = evaluate_point(a, x)
@test ev.feasible && isapprox(ev.objective, objective_value(m); rtol=1e-9)
x["VAR_ACT(REG1)"] = 1.0
ev = evaluate_point(a, x)
@test !ev.feasible
@test Set(first.(ev.worst_rows)) == Set(["EQG_COMBAL(REG1)", "EQ_OBJ"])

# Column types: read from a JuMP model and compared, each of them, and the special ordered sets.
using TIMES.Reference: CanonicalLP, ColData, canonical_from_dump, COL_TYPES

"Six columns, the one at `i` of the type `types[i]`; the SOS sets by their members' positions."
function typed(types; sos1=Vector{Int}[], sos2=Vector{Int}[], weights=nothing)
    m = Model()
    @variable(m, V[1:6])
    for (i, t) in enumerate(types)
        t === :semicont && (@constraint(m, V[i] in MOI.Semicontinuous(2.0, 9.0)); continue)
        t === :semiint && (@constraint(m, V[i] in MOI.Semiinteger(2.0, 9.0)); continue)
        set_lower_bound(V[i], 0.0); set_upper_bound(V[i], 1.0)
        t === :binary && set_binary(V[i])
        t === :integer && set_integer(V[i])
    end
    for (sets, S) in ((sos1, SOS1), (sos2, SOS2)), g in sets
        @constraint(m, V[g] in S(weights === nothing ? collect(1.0:length(g)) : weights))
    end
    @constraint(m, ROW, sum(V) >= 1)
    @objective(m, Min, sum(V))
    return canonical_from_jump(m)
end

plain = fill(:continuous, 6)
@testset "column types" begin
    lp = typed([:binary, :integer, :semicont, :semiint, :continuous, :continuous])
    @test [lp.cols["V($i)"].type for i in 1:6] == [:binary, :integer, :semicont, :semiint, :continuous, :continuous]
    @test [lp.cols["V($i)"].integer for i in 1:6] == [true, true, true, true, false, false]
    @test (lp.cols["V(3)"].lb, lp.cols["V(3)"].ub) == (2.0, 9.0)
    @test ispass(compare_lp(lp, typed([:binary, :integer, :semicont, :semiint, :continuous, :continuous])))

    # a type that one side lacks fails, whichever side it is, with equal bounds too
    for t in COL_TYPES[2:end]
        with, without = typed(plain), typed(plain)
        with.cols["V(1)"].type = t
        for (x, y) in ((with, without), (without, with))
            c = compare_lp(x, y)
            @test !ispass(c) && c.counts == Dict(:col_type => 1)
        end
        @test ispass(compare_lp(with, with))
    end
    # two discrete types are not the same: an integer between 0 and 1 is not declared binary
    c = compare_lp(typed([:binary; plain[2:end]]), typed([:integer; plain[2:end]]))
    @test c.counts == Dict(:col_type => 1) && occursin("V(1) binary vs integer", only(c.examples))
end

@testset "special ordered sets" begin
    a = typed(plain; sos1=[[1, 2, 3]])
    @test a.sos == Set([(:sos1, ["V(1)", "V(2)", "V(3)"])]) && a.cols["V(2)"].type == :sos1
    @test ispass(compare_lp(a, typed(plain; sos1=[[3, 1, 2]])))              # the order of a SOS1 says nothing
    for (x, y) in ((a, typed(plain)), (typed(plain), a))
        c = compare_lp(x, y)
        @test !ispass(c) && c.counts[:col_type] == 3
        @test get(c.counts, :sos_only_left, 0) + get(c.counts, :sos_only_right, 0) == 1
    end
    # the same columns in other sets: the types agree, the sets do not
    c = compare_lp(typed(plain; sos1=[[1, 2], [3, 4]]), typed(plain; sos1=[[1, 3], [2, 4]]))
    @test c.counts == Dict(:sos_only_left => 2, :sos_only_right => 2)
    # a SOS2 is ordered by its weights, and the same read backwards
    b = typed(plain; sos2=[[1, 2, 3]])
    @test ispass(compare_lp(b, typed(plain; sos2=[[3, 2, 1]])))
    @test ispass(compare_lp(b, typed(plain; sos2=[[2, 1, 3]], weights=[2.0, 1.0, 3.0])))
    @test !ispass(compare_lp(b, typed(plain; sos2=[[1, 3, 2]])))
    @test !ispass(compare_lp(b, a))
    # a GAMS variable has one type
    @test_throws ArgumentError typed([:binary; plain[2:end]]; sos1=[[1, 2]])
end

@testset "a CONVERT export with discrete columns" begin
    fixture = joinpath(@__DIR__, "..", "fixtures", "demo12_off_matrix")
    lp = canonical_from_dump(joinpath(fixture, "matrix"), joinpath(fixture, "dictmap"))
    @test all(c -> c.type === :continuous, values(lp.cols)) && isempty(lp.sos)
    for name in ("jb", "ji", "jsc", "jsi", "js1", "js2")
        mktempdir() do dir
            cp(joinpath(fixture, "matrix"), joinpath(dir, "matrix"))
            f = joinpath(dir, "matrix", "manifest.json")
            text = read(f, String)
            one = replace(text, Regex("(\"name\": \"$name\".*?\"records\": )0", "s") => s"\g<1>1"; count=1)
            @test one != text
            chmod(f, 0o644); write(f, one)
            err = try canonical_from_dump(joinpath(dir, "matrix"), joinpath(fixture, "dictmap")); nothing catch e; e end
            @test err isa ArgumentError && occursin("discrete columns", err.msg) && occursin("$name (", err.msg)
        end
    end
end

# the five- and four-argument forms other scripts use (scripts/m11_large.jl) are a linear model as before
@test ColData(0.0, 1.0, 2.0, false).type === :continuous && ColData(0.0, 1.0, 2.0, true).type === :integer
@test isempty(CanonicalLP(a.rows, a.cols, a.coefs, a.objsense, a.objconstant).sos)
@test_throws ArgumentError ColData(0.0, 1.0, 2.0, :bin)
