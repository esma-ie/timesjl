# M1.3 change 78: the order in which ppmain.mod's BOH/EOH statements write records that land on one target.
#
# GAMS: ppmain.mod L1009, L1011, L1014, L1016, L1020, L1024-1025, v4.9.8:
#
#     X(..,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),..) $= Y(..,BOHYEAR,EOHYEAR,..)
#
# Records that land on one target: a limit given at BOH and one given at the first year; a limit given at EOH and
# one given at the last year; and, since EOHYEAR also holds BOH (initsys.mod L44), an end given at BOH and one given
# at the first year. Up to four records can meet (BOH or first year, with EOH or last year). GAMS takes the
# right-side records by the position of the start in BOHYEAR, then of the end in EOHYEAR, and the last one gives the
# value: the year record beats the BOH record, the EOH record beats the year record (G92 for the statements with one
# symbol on both sides, L1009, L1014, L1020; G118 for those that move another symbol's records, L1011, L1016,
# L1024-1025, where a record already in the target is overwritten when a source record lands on it, also by EPS, and
# kept when none does).
#
# Two testsets. The first gives the three collisions of G92 on many processes and commodities, since the order of a
# Dict gets a single one right by chance; its expected values follow the rule. The second holds the cases the second
# reader of this change ran on GAMS 54.6 (ppmain.mod L1009-1027 of v4.9.8 verbatim, 31 Dec 2026): its expected
# values are GAMS's results.

using TIMES: TimesModel, pp_qafs!, ppmain_dflt!, ppmain_tsattr!, ppmain_flo!, ppmain_flofs!, ppmain_ire!, ppmain_bnd!, ppmain_cum!,
             gset, gparam, gvalues, gput!
import TOML

@testset "ppmain.mod L1009-1025 (v4.9.8): BOH/EOH records on one target, in GAMS order (G92)" begin
    fx = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))
    tm = TimesModel(joinpath(FIXTURES, "demo12_off_prelv"); switches=Dict{String,String}(k => string(v) for (k, v) in fx["switches"]))
    boh, eoh = [k[1] for k in gset(tm, "BOHYEAR").keys], [k[1] for k in gset(tm, "EOHYEAR").keys]
    @test boh[1] == "BOH" && eoh[end] == "EOH"                      # BOH the first start, EOH the last end
    y1, yn = boh[2], eoh[end-1]                                     # where BEOH moves them
    @test (y1, yn) == ("1960", "2200")
    r, u = "REG1", "UC_RNW-PP_LOW"
    procs = sort!([k[2] for k in gset(tm, "RP").keys if k[1] == r])[1:12]
    coms = sort!([k[2] for k in gset(tm, "RC").keys if k[1] == r])[1:12]
    put!(n, N, kv) = (v = gvalues(tm, n, N); foreach(((k, x),) -> v[k] = x, kv); gput!(tm, n, v))
    c = "ELC"
    # the three collisions of G92, values 5 at the label and 7 at the year (the expected values follow the rule)
    #   A: BOH.EOH and y1.yn     -> y1.yn  = 7  (the year record is later: its start is after BOH)
    #   B: BOH.2030 and y1.2030  -> y1.2030 = 7
    #   C: 2010.yn and 2010.EOH  -> 2010.yn = 5 (the EOH record is later: its end is after yn)
    pairs3(mk) = vcat([mk("BOH", "EOH") => 5.0, mk(y1, yn) => 7.0], [mk("BOH", "2030") => 5.0, mk(y1, "2030") => 7.0],
                      [mk("2010", yn) => 7.0, mk("2010", "EOH") => 5.0])
    for p in procs
        put!("UC_CUMFLO", 6, pairs3((b, e) -> (u, r, p, c, b, e)))                       # L1009
        put!("FLO_CUM", 6, pairs3((b, e) -> (r, p, c, b, e, "UP")))                      # L1014
        put!("ACT_CUM", 5, pairs3((b, e) -> (r, p, b, e, "LO")))                         # L1016, into FLO_CUM at %PGPRIM%
        put!("UC_CUMACT", 5, pairs3((b, e) -> (u, r, p, b, e)))                          # L1011, into UC_CUMFLO at %PGPRIM%
    end
    for k in coms
        put!("UC_CUMCOM", 6, pairs3((b, e) -> (u, r, "NET", k, b, e)))                   # L1020
        put!("COM_CUMNET", 5, pairs3((b, e) -> (r, b, e, k, "UP")))                      # L1024
        put!("COM_CUMPRD", 5, pairs3((b, e) -> (r, b, e, k, "UP")))                      # L1025
    end
    foreach(f -> f(tm), (pp_qafs!, ppmain_dflt!, ppmain_tsattr!, ppmain_flo!, ppmain_flofs!, ppmain_ire!, ppmain_bnd!, ppmain_cum!))
    v(n) = gparam(tm, n).values
    want(mk) = [mk(y1, yn) => 7.0, mk(y1, "2030") => 7.0, mk("2010", yn) => 5.0]
    bad = String[]
    chk(n, mk) = for (k, x) in want(mk)
        get(v(n), k, NaN) == x || push!(bad, string(n, k, " = ", get(v(n), k, NaN), ", GAMS order gives ", x))
    end
    for p in procs
        chk("UC_CUMFLO", (b, e) -> (u, r, p, c, b, e))
        chk("FLO_CUM", (b, e) -> (r, p, c, b, e, "UP"))
        chk("FLO_CUM", (b, e) -> (r, p, "ACT", b, e, "LO"))
        chk("UC_CUMFLO", (b, e) -> (u, r, p, "ACT", b, e))
    end
    for k in coms
        chk("UC_CUMCOM", (b, e) -> (u, r, "NET", k, b, e))
        chk("COM_CUM", (b, e) -> (r, "NET", b, e, k, "UP"))
        chk("COM_CUM", (b, e) -> (r, "PRD", b, e, k, "UP"))
    end
    foreach(println, first(bad, 5))
    println("   change 78: ", length(bad), " of ", 3 * (4 * length(procs) + 3 * length(coms)), " colliding targets differ from GAMS's order")
    @test isempty(bad)
    # the records at a label are gone (L1010, L1015, L1021), the sources of the other-symbol statements cleared (L1018, L1026)
    @test !any(k -> k[5] == "BOH" || k[6] == "EOH", keys(v("UC_CUMFLO"))) && !any(k -> k[4] == "BOH" || k[5] == "EOH", keys(v("FLO_CUM")))
    @test isempty(v("ACT_CUM")) && isempty(v("UC_CUMACT")) && isempty(v("COM_CUMNET")) && isempty(v("COM_CUMPRD"))
end

@testset "ppmain.mod L1009-1025 (v4.9.8): the cases run on GAMS (G92, G118)" begin
    fx = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))
    tm = TimesModel(joinpath(FIXTURES, "demo12_off_prelv"); switches=Dict{String,String}(k => string(v) for (k, v) in fx["switches"]))
    r, u, c, EPS = "REG1", "UC_RNW-PP_LOW", "ELC", 0.0             # a stored 0.0 is EPS
    procs = sort!([k[2] for k in gset(tm, "RP").keys if k[1] == r])
    coms = sort!([k[2] for k in gset(tm, "RC").keys if k[1] == r])
    put!(n, N, kv) = (v = gvalues(tm, n, N); foreach(((k, x),) -> v[k] = x, kv); gput!(tm, n, v))
    # (records given as start, end, value) => (target start, target end, GAMS's value)
    cases = [
        [("1960", "EOH", 2.0), ("BOH", "2200", 1.0)] => ("1960", "2200", 2.0),                                              # D
        [("1960", "EOH", 3.0), ("BOH", "EOH", 1.0), ("BOH", "2200", 2.0), ("1960", "2200", 4.0)] => ("1960", "2200", 3.0),  # E: four on one target
        [("1962", "1960", 7.0), ("1962", "BOH", 5.0)] => ("1962", "1960", 7.0),                                             # F: an end at BOH
        [("1960", "1960", 4.0), ("BOH", "BOH", 1.0), ("BOH", "1960", 2.0), ("1960", "BOH", 3.0)] => ("1960", "1960", 4.0),  # F2
        [("2010", "EOH", EPS), ("2010", "2200", 7.0)] => ("2010", "2200", EPS),                                             # G: EPS later
        [("1960", "2030", 7.0), ("BOH", "2030", EPS)] => ("1960", "2030", 7.0),                                             # H: EPS earlier
        [("1960", "2030", EPS), ("BOH", "2030", 5.0)] => ("1960", "2030", EPS),                                             # H2: EPS at the year, later
    ]
    for (i, (recs, _)) in enumerate(cases)
        p, k = procs[i], coms[i]
        put!("UC_CUMFLO", 6, [(u, r, p, c, b, e) => x for (b, e, x) in recs])            # L1009
        put!("UC_CUMACT", 5, [(u, r, p, b, e) => x for (b, e, x) in recs])               # L1011
        put!("FLO_CUM", 6, [(r, p, c, b, e, "UP") => x for (b, e, x) in recs])           # L1014
        put!("ACT_CUM", 5, [(r, p, b, e, "LO") => x for (b, e, x) in recs])              # L1016
        put!("UC_CUMCOM", 6, [(u, r, "NET", k, b, e) => x for (b, e, x) in recs])        # L1020
        put!("COM_CUMNET", 5, [(r, b, e, k, "UP") => x for (b, e, x) in recs])           # L1024
        put!("COM_CUMPRD", 5, [(r, b, e, k, "UP") => x for (b, e, x) in recs])           # L1025
    end
    # J1 to J6: the target already holds a record (the statements that move another symbol's records)
    #   (records already in the target, as start, end, value; `nothing` where GAMS's case gave COM_CUM none),
    #   the source records, GAMS's value at 1960.2200
    pre = [
        (("1960", "2200", 9.0), true, [("BOH", "EOH", 5.0)], 5.0),                           # J1: overwritten
        (("BOH", "EOH", 8.0), false, [("BOH", "EOH", 5.0)], 5.0),                            # J2: the target's own label record, then the source
        (("1960", "2200", 9.0), true, Tuple{String,String,Float64}[], 9.0),                 # J3: no source record, kept
        (("1960", "2200", 9.0), true, [("BOH", "EOH", EPS)], EPS),                           # J4: overwritten by EPS
        (("1960", "EOH", 8.0), false, [("1960", "2200", 6.0), ("BOH", "2200", 4.0)], 6.0),   # J5
        (("1960", "2200", 9.0), true, [("1960", "2200", 6.0)], 6.0),                         # J6
    ]
    n0 = length(cases)
    for (i, (d, incom, src, _)) in enumerate(pre)
        p, k = procs[n0+i], coms[n0+i]
        put!("UC_CUMFLO", 6, [(u, r, p, "ACT", d[1], d[2]) => d[3]])
        put!("FLO_CUM", 6, [(r, p, "ACT", d[1], d[2], "LO") => d[3]])
        incom && put!("COM_CUM", 6, [(r, v, d[1], d[2], k, "UP") => d[3] for v in ("NET", "PRD")])
        put!("UC_CUMACT", 5, [(u, r, p, b, e) => x for (b, e, x) in src])
        put!("ACT_CUM", 5, [(r, p, b, e, "LO") => x for (b, e, x) in src])
        put!("COM_CUMNET", 5, [(r, b, e, k, "UP") => x for (b, e, x) in src])
        put!("COM_CUMPRD", 5, [(r, b, e, k, "UP") => x for (b, e, x) in src])
    end
    foreach(f -> f(tm), (pp_qafs!, ppmain_dflt!, ppmain_tsattr!, ppmain_flo!, ppmain_flofs!, ppmain_ire!, ppmain_bnd!, ppmain_cum!))
    v(n) = gparam(tm, n).values
    bad = String[]
    chk(n, k, x) = (haskey(v(n), k) && v(n)[k] == x) || push!(bad, string(n, k, " = ", get(v(n), k, "no record"), ", GAMS has ", x))
    for (i, (_, (b, e, x))) in enumerate(cases)
        p, k = procs[i], coms[i]
        chk("UC_CUMFLO", (u, r, p, c, b, e), x); chk("UC_CUMFLO", (u, r, p, "ACT", b, e), x)
        chk("FLO_CUM", (r, p, c, b, e, "UP"), x); chk("FLO_CUM", (r, p, "ACT", b, e, "LO"), x)
        chk("UC_CUMCOM", (u, r, "NET", k, b, e), x)
        chk("COM_CUM", (r, "NET", b, e, k, "UP"), x); chk("COM_CUM", (r, "PRD", b, e, k, "UP"), x)
    end
    for (i, (_, _, _, x)) in enumerate(pre)
        p, k = procs[n0+i], coms[n0+i]
        chk("UC_CUMFLO", (u, r, p, "ACT", "1960", "2200"), x); chk("FLO_CUM", (r, p, "ACT", "1960", "2200", "LO"), x)
        chk("COM_CUM", (r, "NET", "1960", "2200", k, "UP"), x); chk("COM_CUM", (r, "PRD", "1960", "2200", k, "UP"), x)
    end
    foreach(println, first(bad, 8))
    @test isempty(bad)
end
