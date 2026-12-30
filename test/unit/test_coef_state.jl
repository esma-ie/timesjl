# M1.2 infrastructure (src/coef/state.jl): GAMS assignment semantics.
# The gput! and layer-1 tests ran on DemoS dumps and were removed
# on 27 Oct 2026 with the DemoS models (docs/test-models.md); layer 1 of the
# coefficient files now runs in test_public_parity.jl on openly licensed
# fixtures.

using TIMES: GNum, GEPS, gassign!

@testset "gassign!: GAMS stores no zero, keeps EPS" begin
    d = Dict{NTuple{2,String},Float64}(("a", "b") => 3.0)
    gassign!(d, ("a", "b"), GNum(0.0))
    @test !haskey(d, ("a", "b"))                       # an exact zero removes the entry
    gassign!(d, ("a", "c"), GEPS)
    @test d[("a", "c")] === 0.0                         # EPS is an entry with value 0.0
    gassign!(d, ("a", "d"), 1.5)
    @test d[("a", "d")] == 1.5
end

@testset "gset: an alias follows its target's current state (PYR, ALIAS(PASTYEAR,PYR))" begin
    # TIMES.jl computes PASTYEAR in preprocessing; PYR read after that must be the new PASTYEAR, as in
    # GAMS, not PASTYEAR's records in the dump (found by the M1.4 from-DD gate on TIMES-NZ, REDUCE YES)
    tm = TIMES.TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_input"))
    @test TIMES.gset(tm, "PYR").keys == TIMES.gset(tm, "PASTYEAR").keys
    new = Set(TIMES.gset(tm, "PASTYEAR").keys)
    pop!(new, first(TIMES.gset(tm, "PASTYEAR").keys))
    TIMES.gput!(tm, "PASTYEAR", new)
    @test Set(TIMES.gset(tm, "PYR").keys) == new
    @test !haskey(tm.data.sets, "PYR")                  # never cached under the alias's own name
end

@testset "gput! of a parameter: keys sorted at their first read (Phase 2, speed change 21)" begin
    fx = joinpath(@__DIR__, "..", "fixtures", "demo12_off_input")
    tm = TIMES.TimesModel(fx)
    d = tm.data
    # (a) `.keys` is what a sort at the write gave: the keys collected from the dictionary, then gams_sort!
    src = TIMES.gparam(tm, "NCAP_COST")                               # a parameter of the dump, in GAMS record order
    vals = Dict(k => src.values[k] for k in reverse(src.keys))        # the same records, entered in another order
    @test length(vals) > 50
    want = TIMES.gams_sort!(collect(keys(vals)), d)
    p = TIMES.gput!(tm, "NCAP_COST", vals)
    @test getfield(p, :pending)[] === d                               # not sorted at the write
    @test getfield(p, :keys) == collect(keys(vals))                   # the dictionary's order at the write
    @test p.values === vals                                           # reading values sorts nothing
    @test getfield(p, :pending)[] === d
    # (c) length, isempty, haskey and p[key] read the dictionary and leave the keys unsorted
    @test length(p) == length(vals) && !isempty(p) && haskey(p, first(want)) && p[first(want)] == vals[first(want)]
    @test getfield(p, :pending)[] === d
    kv = getfield(p, :keys)
    @test p.keys == want == src.keys                                  # sorted at the first read, as before
    @test p.keys === kv                                               # the same vector, sorted in place
    @test getfield(p, :pending)[] === nothing
    @test TIMES.gparam(tm, "NCAP_COST") === p
    # ties: labels that differ only in case have the same rank; the stable sort keeps the order the keys
    # had in the dictionary at the write, at the first read as at the write
    l = first(first(TIMES.gset(tm, "REG").keys)); lo = lowercase(l)
    @test l != lo && TIMES.gams_rank(d, l) == TIMES.gams_rank(d, lo)
    labs = [first(k) for k in TIMES.gset(tm, "ALLYEAR").keys][1:40]
    tie = Dict{NTuple{2,String},Float64}()
    for (i, y) in enumerate(reverse(labs)); tie[(isodd(i) ? l : lo, y)] = i; tie[(isodd(i) ? lo : l, y)] = -i; end
    want = TIMES.gams_sort!(collect(keys(tie)), d)
    q = TIMES.gput!(tm, "X_TIES", tie)
    tie2 = copy(tie)                                                  # a copy keeps the layout: the same order at the write
    @test collect(keys(tie2)) == collect(keys(tie))
    @test q.keys == want
    @test any(i -> lowercase.(want[i]) == lowercase.(want[i+1]), 1:length(want)-1)     # there are ties
    # a later change of the dictionary does not reach the keys collected at the write (as before)
    r = TIMES.gput!(tm, "X_LATER", tie2)
    tie2[(l, "not a label")] = 1.0
    @test r.keys == want
    # 0 or 1 keys: nothing to sort, nothing pending (gams_sort! never ranked them either)
    @test getfield(TIMES.gput!(tm, "X_ONE", Dict(("not a label",) => 1.0)), :pending)[] === nothing
    @test TIMES.gput!(tm, "X_ONE", Dict(("not a label",) => 1.0)).keys == [("not a label",)]
    @test isempty(TIMES.gput!(tm, "X_NONE", Dict{NTuple{2,String},Float64}()).keys)
    # (b) a label outside the unique-element list: no error at the write, the error at the first read of
    # the keys, and again at the next; registered afterwards, the keys sort
    bad = Dict((l, "not a label") => 1.0, (l, labs[1]) => 2.0, (l, labs[2]) => 3.0)
    u = TIMES.gput!(tm, "X_BAD", bad)
    @test length(u) == 3 && u[(l, "not a label")] == 1.0
    @test_throws ArgumentError u.keys
    @test_throws ArgumentError u.keys
    @test getfield(u, :keys) == collect(keys(bad))                    # left as they were
    TIMES.register_uel!(d, "not a label")
    @test u.keys == TIMES.gams_sort!(collect(keys(bad)), d)
    # a deep copy of the data carries the unsorted keys and sorts them by its own copy of the label order
    w = TIMES.gput!(tm, "X_COPY", copy(tie))
    d2 = deepcopy(d)
    w2 = d2.params["X_COPY"]
    @test getfield(w2, :pending)[] === d2
    @test w2.keys == want && getfield(w, :pending)[] === d && w.keys == want
    # a set is sorted at the write, as before
    # (compared with a sort of that same Set object: `tie` has keys of equal rank, and a Set need not
    # iterate in the order of the dictionary `want` was collected from)
    st = Set(keys(tie))
    s = TIMES.gput!(tm, "X_SET", st)
    @test getfield(s, :keys) == TIMES.gams_sort!(collect(st), d)
    @test Set(getfield(s, :keys)) == Set(want) && length(getfield(s, :keys)) == length(want)
end

@testset "gput! of a parameter: the label list grows between the write and the first read (speed change 21)" begin
    # What the code does (no GAMS statement is cited for it): the sort at the first read of `.keys` ranks
    # each label by the unique-element list as it is at the read. A label added in between
    # (`register_uel!`: after every known label) changes no known label's rank, so the known keys come
    # out as a sort at the write gave them, and a key holding the late label sorts after them.
    tm = TIMES.TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_input"))
    d = tm.data
    src = TIMES.gparam(tm, "NCAP_COST")
    n0 = length(d.uelorder)
    # an unrelated label is registered between the write and the read: the same keys as a sort at the write
    vals = Dict(k => src.values[k] for k in reverse(src.keys))
    atwrite = TIMES.gams_sort!(collect(keys(vals)), d)
    p = TIMES.gput!(tm, "X_GROW", vals)
    TIMES.register_uel!(d, "late label one")
    @test length(d.uelorder) == n0 + 1 && getfield(p, :pending)[] === d
    @test p.keys == atwrite == src.keys
    # a label of the parameter itself is registered between the write and the read: at the write it was
    # outside the list (a sort then raises); at the read it has the last rank and its key sorts last
    late = "late label two"
    k1 = first(src.keys)
    newkey = (late, k1[2:end]...)
    vals2 = Dict(k => src.values[k] for k in reverse(src.keys)); vals2[newkey] = 1.0
    @test_throws ArgumentError TIMES.gams_sort!(collect(keys(vals2)), d)
    q = TIMES.gput!(tm, "X_GROW2", vals2)
    TIMES.register_uel!(d, late)
    @test TIMES.gams_rank(d, late) == length(d.uelorder) == n0 + 2
    @test q.keys == TIMES.gams_sort!(collect(keys(vals2)), d)        # the labels as they are at the read
    @test q.keys == [src.keys; newkey]                                # the known keys as before, the late one last
end

@testset "GamsParam: ==, and deepcopy of a parameter with a sort pending, as they are (speed change 21)" begin
    # These pin what the code does since speed change 21 (GamsParam's docstring); no method is defined.
    tm = TIMES.TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_input"))
    d = tm.data
    src = TIMES.gparam(tm, "NCAP_COST")
    # == is Base's identity comparison: two wrappers over the same vector and dictionary are not equal
    k = [("a",), ("b",)]; v = Dict(("a",) => 1.0, ("b",) => 2.0)
    a = TIMES.GamsParam{1}("X", k, v); b = TIMES.GamsParam{1}("X", k, v)
    @test a == a && isequal(a, a)
    @test a != b && !isequal(a, b)
    @test a.keys === b.keys && a.values === b.values                  # content is compared through the fields
    # comparing settles nothing
    vals = Dict(kk => src.values[kk] for kk in reverse(src.keys))
    p = TIMES.gput!(tm, "X_EQ", vals)
    p2 = TIMES.gput!(tm, "X_EQ2", vals)
    @test p == p && p != p2
    @test getfield(p, :pending)[] === d && getfield(p2, :pending)[] === d
    # deepcopy of one pending parameter: the DumpData is copied with it, the original stays pending,
    # and the copy sorts by its own copy of the label order
    c = deepcopy(p)
    dc = getfield(c, :pending)[]
    @test dc isa TIMES.DumpData && dc !== d && dc.params["X_EQ"] === c
    @test getfield(p, :pending)[] === d
    @test c.keys == src.keys && getfield(c, :pending)[] === nothing && getfield(p, :pending)[] === d
    @test p.keys == src.keys && p != c
    # a label registered in the original after the copy is unknown to the copy
    bad = Dict(k1 => 1.0 for k1 in src.keys[1:2]); bad[("late label", src.keys[1][2:end]...)] = 2.0
    u = TIMES.gput!(tm, "X_LATE", bad)
    uc = deepcopy(u)
    TIMES.register_uel!(d, "late label")
    @test u.keys == TIMES.gams_sort!(collect(keys(bad)), d)
    @test_throws ArgumentError uc.keys
end
