using TIMES.Reference
import TIMES.Reference: canonical_key, jump_name_key, canonical_from_moi
using JuMP
import HiGHS, JSON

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

"Write a CONVERT export by hand: `symbols` holds (name, keys, value columns)."
function write_export(dir, symbols)
    mkpath(dir)
    entries = Dict{String,Any}[]
    for (name, keys, values) in symbols
        kind = name == "x" ? "variable" : name == "e" ? "equation" : haskey(values, :value) ? "parameter" : "set"
        dim = name in ("objcoef", "objconst") ? 0 : isempty(keys) ? 1 : length(first(keys))
        n = isempty(values) ? length(keys) : length(first(values))
        file = n == 0 ? nothing : "$name.arrow"
        if n > 0
            cols = Pair{Symbol,Any}[Symbol("d", i) => String[k[i] for k in keys] for i in 1:dim]
            for (c, v) in pairs(values)
                push!(cols, c => Float64.(v), Symbol(c, "__sv") => zeros(Int8, n))
            end
            kind == "set" && push!(cols, :element_text => fill("", n))
            TIMES.Reference.Arrow.write(joinpath(dir, file), NamedTuple(cols))
        end
        push!(entries, Dict("name" => name, "kind" => kind, "dimension" => dim, "domain" => fill("*", dim),
                            "description" => "", "records" => n, "file" => file))
    end
    write(joinpath(dir, "manifest.json"), JSON.json(Dict("format" => "timesjl-dump", "format_version" => 1,
                                                         "source" => "by hand", "symbols" => entries)))
    return dir
end

# the layout of the probe convert_types (reference/probes): its labels, sets and bounds
const CONVERT_LABELS = ["x1", "x2", "b3", "i4", "sc5", "si6", "s1s1('7')", "s1s1('8')", "s1s2('9')", "s1s2('10')",
                "s2s3('11')", "s2s3('12')", "s2s3('13')"]
const CONVERT_SETS = ["jb" => [("b3",)], "ji" => [("i4",)], "jsc" => [("sc5",)], "jsi" => [("si6",)],
                   "js1" => [("s1", "s1s1('7')"), ("s1", "s1s1('8')"), ("s2", "s1s2('9')"), ("s2", "s1s2('10')")],
                   "js2" => [("s3", "s2s3('11')"), ("s3", "s2s3('12')"), ("s3", "s2s3('13')")]]

"`unlisted`: a column of the dictionary and of the coefficients that `x` leaves out."
function discrete_export(dir; sets=CONVERT_SETS, unlisted=nothing)
    n = length(CONVERT_LABELS)
    lower = [-Inf, 0, 0, 1, 3, 2, zeros(7)...]
    upper = [Inf, 4, 1, 7, 10, 6, fill(5, 4)..., fill(8, 3)...]
    none = NamedTuple()
    kept = findall(!=(unlisted), CONVERT_LABELS)
    write_export(joinpath(dir, "matrix"), Any[
        ("e", [("e1",), ("e2",)], (level=[0, 0], marginal=[0, 0], lower=[0, 2], upper=[0, Inf], scale=[1, 1])),
        ("x", tuple.(CONVERT_LABELS[kept]),
         map(v -> v[kept], (level=zeros(n), marginal=zeros(n), lower=lower, upper=upper, scale=ones(n)))),
        ("A", [("e1", "x1"); [("e1", l) for l in CONVERT_LABELS[2:end]]; [("e2", l) for l in CONVERT_LABELS[2:end]]],
         (value=[1; -(2:n); ones(n - 1)],)),
        ("jobj", [("x1",)], none), ("objcoef", Tuple{}[], (value=[1],)), ("objconst", Tuple{}[], (value=[0],)),
        ((name, keys, none) for (name, keys) in sets)...])
    write_export(joinpath(dir, "dictmap"), Any[
        ("obj_EM", [("e1",)], none), ("lim_EM", [("e2",)], none), ("z_VM", [("x1",)], none), ("co_VM", [("x2",)], none),
        ("bi_VM", [("b3",)], none), ("in1_VM", [("i4",)], none), ("sc_VM", [("sc5",)], none), ("si_VM", [("si6",)], none),
        ("so1_VM", [(CONVERT_LABELS[7], "p1", "i1"), (CONVERT_LABELS[8], "p1", "i2"), (CONVERT_LABELS[9], "p2", "i1"), (CONVERT_LABELS[10], "p2", "i2")], none),
        ("so2_VM", [(CONVERT_LABELS[10+i], "i$i") for i in 1:3], none)])
    return canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "dictmap"))
end

"The same model in JuMP; `sc` is the set of the semi-continuous variable, `order` that of the SOS2 set."
function discrete_model(; sc=MOI.Semicontinuous(3.0, 10.0), order=[1, 2, 3])
    m = Model()
    @variable(m, z)
    @variable(m, 0 <= co <= 4)
    @variable(m, bi, Bin)
    @variable(m, 1 <= in1 <= 7, Int)
    semi = @variable(m, base_name = "sc", set = sc)
    @variable(m, si in MOI.Semiinteger(2.0, 6.0))
    @variable(m, 0 <= so1[["p1", "p2"], ["i1", "i2"]] <= 5)
    @variable(m, 0 <= so2[["i1", "i2", "i3"]] <= 8)
    for p in ("p1", "p2")
        @constraint(m, [so1[p, "i1"], so1[p, "i2"]] in SOS1([1.0, 2.0]))
    end
    @constraint(m, [so2["i$i"] for i in order] in SOS2([1.0, 2.0, 3.0]))
    all = [co, bi, in1, semi, si, so1["p1", "i1"], so1["p1", "i2"], so1["p2", "i1"], so1["p2", "i2"], so2["i1"], so2["i2"], so2["i3"]]
    @constraint(m, obj, z - sum((i + 1) * v for (i, v) in enumerate(all)) == 0)
    @constraint(m, lim, sum(all) >= 2)
    @objective(m, Min, z)
    return canonical_from_jump(m)
end

@testset "a CONVERT export with discrete columns" begin
    fixture = joinpath(@__DIR__, "..", "fixtures", "demo12_off_matrix")
    lp = canonical_from_dump(joinpath(fixture, "matrix"), joinpath(fixture, "dictmap"))
    @test all(c -> c.type === :continuous, values(lp.cols)) && isempty(lp.sos)

    lp = mktempdir(discrete_export)
    @test Dict(k => c.type for (k, c) in lp.cols) == Dict(
        "Z" => :continuous, "CO" => :continuous, "BI" => :binary, "IN1" => :integer, "SC" => :semicont, "SI" => :semiint,
        ("SO1($p,$i)" => :sos1 for p in ("P1", "P2") for i in ("I1", "I2"))..., ("SO2(I$i)" => :sos2 for i in 1:3)...)
    @test lp.sos == Set([(:sos1, ["SO1(P1,I1)", "SO1(P1,I2)"]), (:sos1, ["SO1(P2,I1)", "SO1(P2,I2)"]),
                         (:sos2, ["SO2(I1)", "SO2(I2)", "SO2(I3)"])])
    @test lp.coefs[("LIM", "SO1(P2,I1)")] == 1.0          # its label is s1s2('9')
    @test (lp.cols["SC"].lb, lp.cols["SC"].ub) == (3.0, 10.0)

    # the same model in JuMP has no difference; a changed limit, type or order of it has one
    @test ispass(compare_lp(lp, discrete_model()))
    @test compare_lp(lp, discrete_model(sc=MOI.Semicontinuous(0.0, 10.0))).counts == Dict(:col_bounds => 1)
    @test compare_lp(lp, discrete_model(sc=MOI.Interval(3.0, 10.0))).counts == Dict(:col_type => 1)
    @test compare_lp(lp, discrete_model(order=[1, 3, 2])).counts == Dict(:sos_only_left => 1, :sos_only_right => 1)

    # what no export has shown stops
    change(name, keys) = [n => (n == name ? keys : k) for (n, k) in CONVERT_SETS]
    for (sets, text) in ((change("ji", [("b3",), ("i4",)]), "column BI is in ji and already binary"),
                         (change("js1", [("s1", CONVERT_LABELS[7]), ("s2", CONVERT_LABELS[7])]), "already sos1"),
                         (change("js2", [("s1", CONVERT_LABELS[11])]), "both sos1 and sos2"),
                         (change("jb", [("b99",)]), "b99 is not in the CONVERT dictionary"),
                         (CONVERT_SETS[2:end], "no set jb"))
        err = try mktempdir(dir -> discrete_export(dir; sets)); nothing catch e; e end
        @test err isa ArgumentError && occursin(text, err.msg)
    end
    err = try mktempdir(dir -> discrete_export(dir; unlisted="b3")); nothing catch e; e end
    @test err isa ArgumentError && occursin("column BI is in jb but not in x", err.msg)
end

# the five- and four-argument forms other scripts use (scripts/m11_large.jl) are a linear model as before
@test ColData(0.0, 1.0, 2.0, false).type === :continuous && ColData(0.0, 1.0, 2.0, true).type === :integer
@test isempty(CanonicalLP(a.rows, a.cols, a.coefs, a.objsense, a.objconstant).sos)
@test_throws ArgumentError ColData(0.0, 1.0, 2.0, :bin)

# Layer 3 with discrete columns: V(1) to V(6), each in [0,1] unless semi-continuous ([2,9] or 0).
@testset "evaluate_point: discrete columns and special ordered sets" begin
    at(v...) = Dict("V($i)" => Float64(x) for (i, x) in enumerate(v))
    lp = typed([:binary, :integer, :semicont, :semiint, :continuous, :continuous])
    e = evaluate_point(lp, at(1, 0, 0, 0, 0.4, 0))                          # semi-continuous at 0: allowed
    @test e.feasible && e.max_bound_violation == e.max_integrality_violation == e.max_sos_violation == 0 && e.objective == 1.4
    @test evaluate_point(lp, at(1, 0, 2.5, 3, 0, 0)).feasible               # both within [2,9]
    for (i, v, what, by) in ((1, 0.25, :max_integrality_violation, 0.25), (2, 0.6, :max_integrality_violation, 0.4),
                             (4, 2.5, :max_integrality_violation, 0.5), (3, 1.5, :max_bound_violation, 0.5 / 9),
                             (3, 0.3, :max_bound_violation, 1.7 / 9), (4, 1.0, :max_bound_violation, 1 / 9),
                             (3, 10.0, :max_bound_violation, 1 / 9), (2, 2.0, :max_bound_violation, 1.0))
        x = at(1, 0, 0, 0, 1, 0)
        x["V($i)"] = v
        e = evaluate_point(lp, x)
        @test !e.feasible && getproperty(e, what) ≈ by && e.max_row_violation == 0
    end
    # near 0, a semi-continuous column breaks what it lies above 0, not what it lacks to its lower bound
    @test evaluate_point(lp, at(1, 0, 5e-7, 0, 0, 0)).max_bound_violation == 5e-7
    # the two tolerances are separate, and the integrality one is not scaled
    x = at(1, 1e-5, 0, 0, 0, 0)
    @test !evaluate_point(lp, x).feasible && evaluate_point(lp, x; int_tol=1e-4).feasible
    # the same levels in the LP without types: nothing but rows and bounds
    lin = typed(plain)
    @test (e = evaluate_point(lin, at(0.25, 0.6, 0.5, 0.5, 1, 0)); e.feasible && e.max_integrality_violation == 0 && e.max_sos_violation == 0)

    s1, s2 = typed(plain; sos1=[[1, 2, 3]]), typed(plain; sos2=[[1, 2, 3, 4]])
    @test evaluate_point(s1, at(0, 1, 0, 1, 1, 1)).feasible                  # one of three; the others are no members
    e = evaluate_point(s1, at(0.2, 1, 0.1, 0, 0, 0)); @test !e.feasible && e.max_sos_violation == 0.2
    @test evaluate_point(s2, at(0, 0.5, 0.5, 0, 1, 1)).feasible              # two neighbours
    e = evaluate_point(s2, at(0.5, 0, 0.3, 0, 0, 1)); @test !e.feasible && e.max_sos_violation == 0.3
    e = evaluate_point(s2, at(0.5, 0.5, 0.5, 0, 0, 0)); @test !e.feasible && e.max_sos_violation == 0.5
    # the order of a SOS2 set is that of its weights
    @test evaluate_point(typed(plain; sos2=[[1, 2, 3, 4]], weights=[1.0, 3.0, 2.0, 4.0]), at(0.5, 0, 0.5, 0, 0, 0)).feasible
end
