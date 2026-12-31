# M1.3 change 78: the order in which ppmain.mod's BOH/EOH statements write records that land on one target.
#
# GAMS: ppmain.mod L1009, L1011, L1014, L1016, L1020, L1024-1025, v4.9.8:
#
#     X(..,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),..) $= Y(..,BOHYEAR,EOHYEAR,..)
#
# A limit given at BOH and one given at the first year land on one record, as do a limit given at EOH and one given
# at the last year. GAMS takes the right-side records by the position of the start in BOHYEAR, then of the end in
# EOHYEAR, and the last one gives the value (G92, run on GAMS 54.6.1 for the form with X on both sides): the year
# record beats the BOH record, the EOH record beats the year record. Each collision is given on many processes or
# commodities, since the order of a Dict gets a single one right by chance. The expected values are G92's rule,
# not a GAMS run of this state.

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
    # the three collisions of G92, values 5 at the label and 7 at the year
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
