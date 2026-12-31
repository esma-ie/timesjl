# M1.3 change 80: the order in which prep_ext.stc L26-27 (v4.9.8) write records that land on one target.
#
#     S_COM_CUM(R,'NET',ALLYEAR(BOHYEAR+BEOH(BOHYEAR)),LL(EOHYEAR+BEOH(EOHYEAR)),C,BD,J,WW) $= S_COM_CUMNET(R,BOHYEAR,EOHYEAR,C,BD,J,WW);
#     S_COM_CUM(R,'PRD',ALLYEAR(BOHYEAR+BEOH(BOHYEAR)),LL(EOHYEAR+BEOH(EOHYEAR)),C,BD,J,WW) $= S_COM_CUMPRD(R,BOHYEAR,EOHYEAR,C,BD,J,WW);
#
# The source's domain is (R,BOHYEAR,EOHYEAR,C,BD,J,ALLSOW) (initmty.stc L44-45). A limit given at BOH and one given
# at the first year land on one record, as do one at EOH and one at the last year, and an end given at BOH and one
# at the first year (EOHYEAR holds BOH, initsys.mod L44). GAMS takes the source records in the order of the domain
# and the last one on a target gives the value, over a record already there too (G118). Records on one target share
# R, C, BD, J and WW, so between them the order is the start's place in BOHYEAR, then the end's in EOHYEAR.
#
# Two testsets. The first puts one collision on many commodities, since the order of a Dict gets a single one right
# by chance; its expected value follows the rule. The second holds the cases run on GAMS 54.6.1 for this change
# (L26-27 verbatim, the sets of initsys.mod L40-45 with years 1960 to 2200, 31 Dec 2026; no model, no solve): its
# expected values are GAMS's results.

using TIMES: TimesModel, gset, gparam, gvalues, gput!

const C80_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "YES", "XTQA" => "YES")
c80_model() = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=copy(C80_SWITCHES))
c80_put!(tm, n, N, kv) = (v = gvalues(tm, n, N); foreach(((k, x),) -> v[k] = x, kv); gput!(tm, n, v))

@testset "prep_ext.stc L26-27: one collision on many commodities (the rule of G118)" begin
    tm = c80_model()
    boh, eoh = [k[1] for k in gset(tm, "BOHYEAR").keys], [k[1] for k in gset(tm, "EOHYEAR").keys]
    @test boh[1] == "BOH" && eoh[1] == "BOH" && eoh[end] == "EOH" && (boh[2], eoh[end-1]) == ("1960", "2200")
    r = "REG1"
    coms = sort!([k[1] for k in gset(tm, "COM").keys])[1:16]
    for c in coms, n in ("S_COM_CUMNET", "S_COM_CUMPRD")
        # BOH.EOH = 5 with 1960.2200 = 7 gives 7; 2010.2200 = 7 with 2010.EOH = 5 gives 5
        c80_put!(tm, n, 7, [(r, "BOH", "EOH", c, "UP", "2", "3") => 5.0, (r, "1960", "2200", c, "UP", "2", "3") => 7.0,
                            (r, "2010", "2200", c, "UP", "2", "3") => 7.0, (r, "2010", "EOH", c, "UP", "2", "3") => 5.0])
    end
    TIMES.cum_stc!(tm)
    v = gparam(tm, "S_COM_CUM").values
    nbad = count(((c, cv),) -> get(v, (r, cv, "1960", "2200", c, "UP", "2", "3"), NaN) != 7.0, Iterators.product(coms, ("NET", "PRD"))) +
           count(((c, cv),) -> get(v, (r, cv, "2010", "2200", c, "UP", "2", "3"), NaN) != 5.0, Iterators.product(coms, ("NET", "PRD")))
    println("   change 80: ", nbad, " of ", 4 * length(coms), " colliding targets differ from GAMS's order")
    @test nbad == 0
    @test length(v) == 4 * length(coms) && isempty(gparam(tm, "S_COM_CUMNET").values) && isempty(gparam(tm, "S_COM_CUMPRD").values)   # L28
end

@testset "prep_ext.stc L26-27: the cases run on GAMS" begin
    tm = c80_model()
    r, EPS = "REG1", 0.0                                           # a stored 0.0 is EPS
    c = sort!([k[1] for k in gset(tm, "COM").keys])[1:10]
    src(cc, recs; bd="UP", j="2", w="3") = for n in ("S_COM_CUMNET", "S_COM_CUMPRD")
        c80_put!(tm, n, 7, [(r, b, e, cc, bd, j, w) => x for (b, e, x) in recs])
    end
    dst(cc, b, e, x) = c80_put!(tm, "S_COM_CUM", 8, [(r, cv, b, e, cc, "UP", "2", "3") => x for cv in ("NET", "PRD")])
    src(c[1], [("1960", "2200", 7.0), ("BOH", "EOH", 5.0)])                                             # A
    src(c[2], [("1960", "EOH", 2.0), ("BOH", "2200", 1.0)])                                             # D
    src(c[3], [("1960", "EOH", 3.0), ("BOH", "EOH", 1.0), ("BOH", "2200", 2.0), ("1960", "2200", 4.0)]) # E: four on one target
    src(c[4], [("1962", "1960", 7.0), ("1962", "BOH", 5.0)])                                            # F: an end at BOH
    src(c[5], [("2010", "EOH", EPS), ("2010", "2200", 7.0)])                                            # G: EPS later
    src(c[6], [("1960", "2030", EPS), ("BOH", "2030", 5.0)])                                            # H2: EPS at the year, later
    dst(c[7], "1960", "2200", 9.0); src(c[7], [("BOH", "EOH", 5.0)])                                    # J1: the target holds a record
    dst(c[8], "1960", "2200", 9.0); src(c[8], [("BOH", "EOH", EPS)])                                    # J4: overwritten by EPS
    src(c[9], [("BOH", "EOH", 5.0)]; w="1"); src(c[9], [("1960", "2200", 7.0)]; w="2")                  # K: other SOW, other stage:
    src(c[9], [("BOH", "EOH", 6.0)]; j="3", w="2")                                                      #    no shared target
    src(c[10], [("BOH", "EOH", 5.0), ("1960", "2200", 7.0)]; bd="LO")                                   # L: the pair under LO and FX
    src(c[10], [("1960", "2200", 7.0), ("BOH", "EOH", 5.0)]; bd="FX")
    TIMES.cum_stc!(tm)
    v = gparam(tm, "S_COM_CUM").values
    # GAMS's S_COM_CUM after L27, for 'NET' and for 'PRD' alike: (start, end, commodity, BD, J, WW) => value
    gams = [("1960", "2200", c[1], "UP", "2", "3") => 7.0, ("1960", "2200", c[2], "UP", "2", "3") => 2.0,
            ("1960", "2200", c[3], "UP", "2", "3") => 3.0, ("1962", "1960", c[4], "UP", "2", "3") => 7.0,
            ("2010", "2200", c[5], "UP", "2", "3") => EPS, ("1960", "2030", c[6], "UP", "2", "3") => EPS,
            ("1960", "2200", c[7], "UP", "2", "3") => 5.0, ("1960", "2200", c[8], "UP", "2", "3") => EPS,
            ("1960", "2200", c[9], "UP", "2", "1") => 5.0, ("1960", "2200", c[9], "UP", "2", "2") => 7.0,
            ("1960", "2200", c[9], "UP", "3", "2") => 6.0, ("1960", "2200", c[10], "FX", "2", "3") => 7.0,
            ("1960", "2200", c[10], "LO", "2", "3") => 7.0]
    want = Dict((r, cv, k[1], k[2], k[3], k[4], k[5], k[6]) => x for (k, x) in gams for cv in ("NET", "PRD"))
    @test length(want) == 26
    bad = [string(k, " = ", get(v, k, "no record"), ", GAMS has ", x) for (k, x) in want if !(haskey(v, k) && v[k] == x)]
    foreach(println, first(bad, 8))
    @test isempty(bad)
    @test Set(keys(v)) == Set(keys(want))                          # GAMS's 26 records and no other
end
