# Phase 2, speed change 31 (src/model/gams_data.jl, `indexby`): one shared lookup map per keys vector
# and index positions. No GAMS statement is translated here; the tests are on what the sharing must
# keep: the map a call gets is the map a new build gives (contents, order of the pairs, order of
# every list), a set or parameter written again or copied gets a map of its own, and the maps go with
# their set.

using TIMES: GamsSet, GamsParam, indexby, indexby_build, indexby_mode, indexby_mode!, INDEXBY_CACHE

# the mode the suite runs in (TIMESJL_INDEXBY), put back after each test set
const IB_MODE = indexby_mode()

# the pairs of two maps in iteration order, list by list
same_map(a, b) = length(a) == length(b) && all(((x, y),) -> x.first == y.first && x.second == y.second, zip(a, b))
ibset(keys::Vector{NTuple{N,String}}; name="X") where {N} = GamsSet{N}(name, keys, Set(keys))
ibkeys(n) = [(string("r", i % 3), string("p", i % 11), string("c", i)) for i in 1:n]

@testset "indexby: one shared map per keys vector and dims (Phase 2, speed change 31)" begin
    indexby_mode!(:shared)
    try
        s = ibset(ibkeys(500))
        a = indexby(s, (1, 2))
        @test a isa Dict{NTuple{2,String},Vector{NTuple{3,String}}}
        @test indexby(s, (1, 2)) === a                              # built once
        @test same_map(a, indexby_build(s.keys, (1, 2)))            # and it is the map a new build gives
        b = indexby(s, (2,))
        @test b isa Dict{NTuple{1,String},Vector{NTuple{3,String}}} && same_map(b, indexby_build(s.keys, (2,)))
        @test indexby(s, (1, 2)) === a && indexby(s, (2,)) === b    # one entry per dims
        @test indexby(s, (2, 1)) !== a                              # the order of the positions counts
        @test all(v -> issorted(v; by=k -> parse(Int, k[3][2:end])), values(a))   # lists in record order
        # the map belongs to the keys vector, not to the name: another wrapper of the same vector shares
        # it; another vector with the same name and the same keys has its own
        @test indexby(ibset(s.keys; name="Y"), (1, 2)) === a
        t = ibset(copy(s.keys))
        @test indexby(t, (1, 2)) !== a && same_map(indexby(t, (1, 2)), a)
        # a parameter over the same vector type shares by vector too
        p = GamsParam{3}("P", s.keys, Dict(k => 1.0 for k in s.keys))
        @test indexby(p, (1, 2)) === a
        # deepcopy: a new vector, a map of its own (scripts/m13_gate.jl copies the data)
        c = deepcopy(s)
        @test indexby(c, (1, 2)) !== a && same_map(indexby(c, (1, 2)), a)
        # an empty set is not remembered and gets a new empty map at each call, as before
        e = ibset(NTuple{3,String}[])
        GC.enable(false)                                            # no entry may go between the two counts
        n0 = length(INDEXBY_CACHE)
        @test isempty(indexby(e, (1,))) && indexby(e, (1,)) !== indexby(e, (1,))
        @test length(INDEXBY_CACHE) == n0
        GC.enable(true)
        # the backstop: keys changed in place (no code does it) with another length or another end
        u = ibset(ibkeys(40))
        m1 = indexby(u, (1,))
        push!(u.keys, ("r9", "p9", "c41"))
        m2 = indexby(u, (1,))
        @test m2 !== m1 && haskey(m2, ("r9",)) && same_map(m2, indexby_build(u.keys, (1,)))
        u.keys[end] = ("r8", "p9", "c41")
        m3 = indexby(u, (1,))
        @test m3 !== m2 && haskey(m3, ("r8",)) && !haskey(m3, ("r9",))
        u.keys[1] = ("r7", "p1", "c1")
        @test haskey(indexby(u, (1,)), ("r7",))
        @test indexby(u, (1,)) === indexby(u, (1,))
    finally
        GC.enable(true)
        indexby_mode!(IB_MODE)
    end
end

@testset "indexby: a set or parameter written again gets a new map (gput!, the pending sort)" begin
    indexby_mode!(:shared)
    try
        tm = TIMES.TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_input"))
        d = tm.data
        # a set of the dump, then the same set written again with a member less
        s0 = TIMES.gset(tm, "PASTYEAR")
        m0 = indexby(s0, (1,))
        @test indexby(TIMES.gset(tm, "PASTYEAR"), (1,)) === m0
        new = Set(s0.keys); gone = pop!(new, first(s0.keys))
        s1 = TIMES.gput!(tm, "PASTYEAR", new)
        m1 = indexby(TIMES.gset(tm, "PASTYEAR"), (1,))
        @test m1 !== m0 && !haskey(m1, gone) && haskey(m0, gone)
        @test same_map(m1, indexby_build(s1.keys, (1,)))
        @test indexby(TIMES.gset(tm, "PYR"), (1,)) === m1                  # the alias follows its target
        # a parameter whose keys are still to be sorted (speed change 21): indexby reads the keys, which
        # sorts them, and the lists are in GAMS record order
        src = TIMES.gparam(tm, "NCAP_COST")
        want = indexby_build(src.keys, (1, 3))                              # from the dump's record order
        vals = Dict(k => src.values[k] for k in reverse(src.keys))
        p = TIMES.gput!(tm, "NCAP_COST", vals)
        @test getfield(p, :pending)[] === d
        mp = indexby(p, (1, 3))
        @test getfield(p, :pending)[] === nothing                           # sorted by the read
        @test same_map(mp, want)
        @test indexby(TIMES.gparam(tm, "NCAP_COST"), (1, 3)) === mp
        # written again with fewer records: the new parameter has its own map
        k1 = first(src.keys)
        vals2 = copy(vals); delete!(vals2, k1)
        p2 = TIMES.gput!(tm, "NCAP_COST", vals2)
        mp2 = indexby(TIMES.gparam(tm, "NCAP_COST"), (1, 3))
        @test mp2 !== mp && !(k1 in get(mp2, (k1[1], k1[3]), NTuple{4,String}[])) && k1 in mp[(k1[1], k1[3])]
        @test same_map(mp2, indexby_build(p2.keys, (1, 3)))
        # a copy of the data (scripts/m13_gate.jl): its symbols have their own maps
        d2 = deepcopy(d)
        q = d2.params["NCAP_COST"]
        @test indexby(q, (1, 3)) !== mp2 && same_map(indexby(q, (1, 3)), mp2)
    finally
        GC.enable(true)
        indexby_mode!(IB_MODE)
    end
end

# the sets are made and dropped inside a function, so that nothing of this file's scope holds them
@noinline function ib_make_and_drop(n)
    for i in 1:n
        indexby(ibset(ibkeys(20 + i)), (1,))
    end
    return length(INDEXBY_CACHE)
end

@testset "indexby: the maps go with their keys; the modes" begin
    indexby_mode!(:shared)
    try
        @test isempty(INDEXBY_CACHE)                                # indexby_mode! forgets the maps held
        keep = ibset(ibkeys(30))
        mk = indexby(keep, (1,))
        GC.enable(false)                                            # count before any collection takes an entry
        made = ib_make_and_drop(60)
        GC.enable(true)
        @test made == 61
        for _ in 1:5
            GC.gc(true)
            length(INDEXBY_CACHE) == 1 && break
        end
        @test length(INDEXBY_CACHE) == 1                            # the dropped sets' entries are gone
        @test indexby(keep, (1,)) === mk                            # the live set keeps its map
        # off: a map per call, as before the change
        indexby_mode!(:off)
        @test indexby(keep, (1,)) !== indexby(keep, (1,)) && same_map(indexby(keep, (1,)), mk)
        @test isempty(INDEXBY_CACHE)
        # check: a map that a caller changed, or keys changed in place, stop the next call that finds the map
        indexby_mode!(:check)
        w = ibset(ibkeys(30))
        mw = indexby(w, (1,))
        @test indexby(w, (1,)) === mw
        push!(mw[("r0",)], ("r0", "p0", "zz"))                      # what no caller may do
        @test_throws ErrorException indexby(w, (1,))
        pop!(mw[("r0",)])
        @test indexby(w, (1,)) === mw
        w.keys[2], w.keys[5] = w.keys[5], w.keys[2]                 # in place (two keys of r2), same length and ends: only check sees it
        @test_throws ErrorException indexby(w, (1,))
        @test_throws ArgumentError indexby_mode!(:other)
    finally
        GC.enable(true)
        indexby_mode!(IB_MODE)
    end
end
