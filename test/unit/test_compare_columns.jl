# TIMES.Reference's comparison (src/reference/compare.jl, `_compare_columns!`): a value column
# that cannot be compared is a difference, reported by name, never skipped. Before this, only the
# columns both sides had were compared, so a parameter without its `value` column (on one side or
# on both) and a variable without one attribute passed, in layers 1 and 2 and every script that
# calls compare_symbol or compare_dumps.

using TIMES.Reference, JSON
using TIMES.Reference: SymbolRecords, compare_symbol, compare_dumps, ispass, n_mismatches

const CC_K = [("REG1", "2005"), ("REG1", "2010")]
cc_par(vals) = SymbolRecords("P", :parameter, CC_K; values=vals)
cc_var(vals) = SymbolRecords("V", :variable, CC_K; values=vals)
const CC_V5 = Dict("level" => [1.0, 2.0], "marginal" => [0.0, 0.5], "lower" => [0.0, 0.0], "upper" => [Inf, Inf],
                   "scale" => [1.0, 1.0])

@testset "equal columns: unchanged" begin
    @test ispass(compare_symbol(cc_par(Dict("value" => [1.0, 2.0])), cc_par(Dict("value" => [1.0, 2.0]))))
    c = compare_symbol(cc_par(Dict("value" => [1.0, 2.0])), cc_par(Dict("value" => [1.0, 3.0])))
    @test c.counts == Dict(:value => 1)
    @test ispass(compare_symbol(cc_var(CC_V5), cc_var(CC_V5)))
    @test ispass(compare_symbol(cc_var(CC_V5), cc_var(CC_V5); columns=("lower", "upper")))
    # two empty parameters without columns, and an empty one against one with records at 0
    e = SymbolRecords("P", :parameter, NTuple{2,String}[])
    @test ispass(compare_symbol(e, e))
    @test ispass(compare_symbol(e, cc_par(Dict("value" => [0.0, 0.0]))))      # an absent entry is 0
end

@testset "a column on one side only: a difference, by name" begin
    noval = cc_par(Dict{String,Vector{Float64}}())
    c = compare_symbol(noval, cc_par(Dict("value" => [1.0, 2.0])))
    @test !ispass(c) && c.counts[:column_missing_left] == 1
    @test only(m for m in c.examples if m.kind == :column_missing_left).column == "value"
    @test occursin("column_missing_left [value]", sprint(show, c.examples[1]))
    c = compare_symbol(cc_par(Dict("value" => [1.0, 2.0])), noval)
    @test !ispass(c) && c.counts[:column_missing_right] == 1
    # the same when the values would have been equal at 0
    @test !ispass(compare_symbol(noval, cc_par(Dict("value" => [0.0, 0.0]))))
    # a variable without one attribute
    v4 = filter(p -> p.first != "marginal", CC_V5)
    c = compare_symbol(cc_var(v4), cc_var(CC_V5))
    @test c.counts == Dict(:column_missing_left => 1) && c.examples[1].column == "marginal"
    c = compare_symbol(cc_var(CC_V5), cc_var(v4))
    @test c.counts == Dict(:column_missing_right => 1)
    # a column `columns` names that one side lacks: a difference, not an error
    c = compare_symbol(cc_var(v4), cc_var(CC_V5); columns=("marginal", "level"))
    @test c.counts == Dict(:column_missing_left => 1)
    # the other columns are still compared
    v5b = copy(CC_V5); v5b["level"] = [1.0, 2.5]
    c = compare_symbol(cc_var(v4), cc_var(v5b))
    @test c.counts == Dict(:column_missing_left => 1, :value => 1)
    # a side without records lacks no column: nothing to compare
    e = SymbolRecords("P", :parameter, NTuple{2,String}[])
    c = compare_symbol(e, cc_par(Dict("value" => [1.0, 2.0])))
    @test c.counts == Dict(:missing_left => 2)
    @test ispass(compare_symbol(e, cc_par(Dict("value" => [0.0, 0.0]))))
    # `columns=()`: the keys alone, on purpose
    @test ispass(compare_symbol(cc_var(Dict{String,Vector{Float64}}()), cc_var(CC_V5); columns=()))
    @test compare_symbol(SymbolRecords("V", :variable, CC_K[1:1]), cc_var(CC_V5); columns=()).counts == Dict(:missing_left => 1)
end

@testset "a column both sides lack: not equal" begin
    noval = cc_par(Dict{String,Vector{Float64}}())
    c = compare_symbol(noval, noval)
    @test !ispass(c) && c.counts == Dict(:column_missing => 1) && c.examples[1].column == "value"
    # a variable without `level` on both sides, whatever the levels would have been
    nolv = filter(p -> p.first != "level", CC_V5)
    c = compare_symbol(cc_var(nolv), cc_var(nolv))
    @test c.counts == Dict(:column_missing => 1) && c.examples[1].column == "level"
    # one side without records and without the column, the other with records and without it
    e = SymbolRecords("V", :variable, NTuple{2,String}[])
    @test compare_symbol(e, cc_var(nolv)).counts == Dict(:column_missing => 1, :missing_left => 2)
end

@testset "columns=(): the keys alone, for every kind" begin
    # a parameter with 1 record against one with 2, and against an empty side
    p1 = SymbolRecords("P", :parameter, CC_K[1:1]; values=Dict("value" => [1.0]))
    p2 = cc_par(Dict("value" => [1.0, 7.0]))
    c = compare_symbol(p1, p2; columns=())
    @test c.counts == Dict(:missing_left => 1) && c.examples[1].key == CC_K[2]
    @test compare_symbol(p2, p1; columns=()).counts == Dict(:missing_right => 1)
    e = SymbolRecords("P", :parameter, NTuple{2,String}[])
    @test compare_symbol(p2, e; columns=()).counts == Dict(:missing_right => 2)
    @test compare_symbol(e, p2; columns=()).counts == Dict(:missing_left => 2)
    # the same keys with other values: equal, as only keys are compared
    @test ispass(compare_symbol(p2, cc_par(Dict("value" => [5.0, 0.5])); columns=()))
    # through compare_dumps, which passes `columns` to every symbol: tiny_dump against a copy
    # with one record of NCAP_COST dropped
    d = load_dump(joinpath(FIXTURES, "tiny_dump"))
    dir = mktempdir()
    for f in readdir(d.dir)
        cp(joinpath(d.dir, f), joinpath(dir, f)); chmod(joinpath(dir, f), 0o644)
    end
    file = d.symbols["NCAP_COST"].file
    t = Reference.Arrow.Table(joinpath(d.dir, file))
    names = collect(Reference.Tables.columnnames(t))
    Reference.Arrow.write(joinpath(dir, file), NamedTuple{Tuple(names)}(Tuple(collect(Reference.Tables.getcolumn(t, n))[2:end] for n in names)))
    m = JSON.parsefile(joinpath(dir, "manifest.json"))
    foreach(x -> x["name"] == "NCAP_COST" && (x["records"] -= 1), m["symbols"])
    open(io -> JSON.print(io, m), joinpath(dir, "manifest.json"), "w")
    r = compare_dumps(d, load_dump(dir); columns=())
    @test only(x for x in r.symbols if !ispass(x)).counts == Dict(:missing_right => 1)
end

@testset "a parameter against a variable of the same name: not equal" begin
    c = compare_symbol(SymbolRecords("X", :parameter, CC_K; values=Dict("value" => [1.0, 2.0])),
                       SymbolRecords("X", :variable, CC_K; values=CC_V5))
    @test !ispass(c) && c.counts[:column_missing_right] == 1 && c.counts[:column_missing_left] == 5
end

@testset "columns: a bare string is one column; a column named twice counts once" begin
    v4 = filter(p -> p.first != "marginal", CC_V5)
    @test compare_symbol(cc_var(v4), cc_var(CC_V5); columns="marginal").counts == Dict(:column_missing_left => 1)
    @test compare_symbol(cc_var(v4), cc_var(CC_V5); columns=("marginal", "marginal")).counts == Dict(:column_missing_left => 1)
    v5b = copy(CC_V5); v5b["level"] = [1.0, 2.5]
    @test compare_symbol(cc_var(CC_V5), cc_var(v5b); columns=["level", "level"]).counts == Dict(:value => 1)
end

@testset "through compare_dumps: a dump whose parameter lost its value column" begin
    d = load_dump(joinpath(FIXTURES, "tiny_dump"))
    @test ispass(compare_dumps(d, d; kinds=(:set, :parameter, :variable, :equation)))
    dir = mktempdir()
    for f in readdir(d.dir)
        cp(joinpath(d.dir, f), joinpath(dir, f)); chmod(joinpath(dir, f), 0o644)
    end
    file = d.symbols["NCAP_COST"].file
    t = Reference.Arrow.Table(joinpath(d.dir, file))
    names = [n for n in Reference.Tables.columnnames(t) if !(n in (:value, :value__sv))]
    Reference.Arrow.write(joinpath(dir, file), NamedTuple{Tuple(names)}(Tuple(collect(Reference.Tables.getcolumn(t, n)) for n in names)))
    d2 = load_dump(dir)
    r = compare_dumps(d, d2)
    @test !ispass(r)
    s = only(x for x in r.symbols if !ispass(x))
    @test s.name == "NCAP_COST" && s.counts == Dict(:column_missing_right => 1)
end
