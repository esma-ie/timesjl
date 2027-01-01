# M1.3 change 85: dynslite.vda L80-89 (REDUCE), v4.9.8, under dynamic timeslices. RCS_COMBAL and
# RCS_COMPRD are declared over LIM (setglobs.gms L40-41: LO, FX, UP, N), and L85-86 take the records
# of the timeslices turned off out over BD, which is LO, FX and UP only (initsys.mod L71-73): an 'N'
# record (ppmain.mod L1225, a commodity whose COM_LIM is 'N') stays.
#
# On the public fixture demo12_tsoff (TIMES_Demo demo12, CC BY 4.0, with dynamic timeslices), with
# records planted in one timeslice that is off and one that is on. The 'N' record of RCS_COMPRD is
# planted only to see the label: ppmain.mod L1228 writes 'FX' alone.

using TIMES: TIMES, TimesModel, gparam, gset, gmembers, gput!, generate!
using TIMES.Reference: canonical_from_jump, compare_lp, ispass
import TOML

@testset "dynslite.vda REDUCE: the records of a timeslice turned off, by label" begin
    fx = only(filter(f -> f["prefix"] == "demo12_tsoff", TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))
    state() = TimesModel(joinpath(FIXTURES, "demo12_tsoff_presolve"); reduce=get(fx, "reduce", false), switches=fx["switches"])
    tm = state()
    norts = gparam(tm, "NORTS").values
    r, t, s = first(sort!(collect(keys(norts))))
    on = first(sort!([k[3] for k in gset(tm, "TS_GROUP").keys if k[1] == r && !haskey(norts, (r, t, k[3]))]))
    c = first(sort!([k[2] for k in gset(tm, "RC").keys if k[1] == r]))
    for name in ("RCS_COMBAL", "RCS_COMPRD")
        m = gmembers(tm, name, 5)
        foreach(sl -> foreach(l -> push!(m, (r, t, c, sl, l)), ("LO", "FX", "UP", "N")), (s, on))
        gput!(tm, name, m)
    end
    for name in ("RTCS_VARC", "RHS_COMBAL")
        gput!(tm, name, union!(gmembers(tm, name, 4), [(r, t, c, s), (r, t, c, on)]))
    end
    none = Set{NTuple{4,String}}()
    TIMES.dynslite_reduce!(tm, copy(none), Set{NTuple{5,String}}(), copy(none))
    left(name, sl) = sort!([k[5] for k in gmembers(tm, name, 5) if k[1:4] == (r, t, c, sl)])
    for name in ("RCS_COMBAL", "RCS_COMPRD")
        @test left(name, s) == ["N"]                            # L85-86: BD does not hold 'N'
        @test left(name, on) == ["FX", "LO", "N", "UP"]
    end
    for name in ("RTCS_VARC", "RHS_COMBAL")                      # L84, L87: no label, the record leaves
        @test !((r, t, c, s) in gmembers(tm, name, 4)) && (r, t, c, on) in gmembers(tm, name, 4)
    end
end

@testset "the kept 'N' records of RCS_COMBAL reach no row, column or right side" begin
    fx = only(filter(f -> f["prefix"] == "demo12_tsoff", TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))
    state() = TimesModel(joinpath(FIXTURES, "demo12_tsoff_presolve"); reduce=get(fx, "reduce", false), switches=fx["switches"])
    a, b = state(), state()
    m = gmembers(b, "RCS_COMBAL", 5)
    n0 = length(m)
    for (r, t, s) in keys(gparam(b, "NORTS").values), k in gset(b, "RC").keys
        k[1] == r && push!(m, (r, t, k[2], s, "N"))
    end
    @test length(m) > n0
    gput!(b, "RCS_COMBAL", m)
    generate!(a); generate!(b)
    d = compare_lp(canonical_from_jump(a.model), canonical_from_jump(b.model))
    @test ispass(d)
end
