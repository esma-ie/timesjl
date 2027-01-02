# M1.7 change 7 (1 Jan 2027): the ABS extension's data statements (src/ext/abs/init_ext.jl, prep_ext.jl,
# coef_ext.jl, mod_vars.jl, equ_ext.jl). GAMS: init_ext.abs L9-33, prep_ext.abs L10-35, coef_ext.abs L10-114,
# mod_vars.abs L39-49, equ_ext.abs L11-31, v4.9.8.
#
# Every expected value is worked out by hand from the GAMS statements. Against GAMS 54 itself demo12_abs passes
# layers 1 to 3 in both variants (reference/dd/README.md). The state is that of the crafted case demo12_abs (TIMES_Demo
# demo12, CC BY 4.0, with reference/dd/demo12_abs/abs.dd) read from its DD files, with some of its data changed before a step to reach a statement's other branch.
# REG1's year fractions: S 0.479, W 0.521; its timeslices S (SD, SN) and W (WD, WN).
using Test
using TIMES: TIMES, TimesModel, gput!, gvalues, gmembers, gset, compile_run, write_dump, maindrv_switches, run_switches, times_demo_dir,
             PRESOLVE_STEPS, abs_on, qa_text, untranslated_families, UnportedError, run_model, init_ext!

const ABS_DD = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_abs")
const ABS_SW = Dict{String,String}()
const ABS_DUMP = let g = compile_run(joinpath(ABS_DD, "demo12_abs.run"); dirs=[times_demo_dir(), ABS_DD], globals=Dict("RUN_NAME" => "demo12"))
    merge!(ABS_SW, maindrv_switches(g))
    write_dump(g, mktempdir(); source="demo12_abs")
end
const ABS_DIR = ABS_DUMP isa AbstractString ? ABS_DUMP : error("write_dump gives the folder")

"The state after the step `upto`; `edits` are made just before the step they name."
function abs_state(upto; edits...)
    tm = TimesModel(ABS_DIR; switches=copy(ABS_SW), reduce=true)
    for (_, name, f) in PRESOLVE_STEPS
        haskey(edits, Symbol(name)) && edits[Symbol(name)](tm)
        f(tm)
        name == upto && break
    end
    return tm
end
"Values of `name` put in place of, or beside, those it has; `nothing` takes one away."
function abs_edit!(tm, name, N, prs...)
    d = gvalues(tm, name, N)
    foreach(((k, x),) -> x === nothing ? delete!(d, k) : (d[k] = x), prs)
    gput!(tm, name, d)
end

@testset "init_ext.abs L9-33" begin
    @test ABS_SW["ABS"] == "YES" && abs_on(abs_state("init_ext"))
    tm = abs_state("init_ext"; init_ext=tm -> begin
        # L12: rounded, at most 5 in size; ROUND(0.4) = 0 is no reserve any more
        abs_edit!(tm, "BS_RTYPE", 2, ("REG1", "FCRP") => 0.6, ("REG1", "FCRN") => 0.4, ("REG1", "MFRN") => -2.5, ("REG1", "RRP") => 7.0)
    end)
    t = gvalues(tm, "BS_RTYPE", 2)
    @test [get(t, ("REG1", c), 0.0) for c in ("FCRP", "FCRN", "AFRP", "MFRP", "MFRN", "RRP")] == [1, 0, 2, 3, -3, 5]
    # L16: out of TOP for a process with BS_RMAX (ELCTEGAS00) and one with BS_STIME (RSVBAT); the rest stays
    input = TimesModel(ABS_DIR; switches=copy(ABS_SW), reduce=true)
    top0, top = gmembers(input, "TOP", 4), gmembers(tm, "TOP", 4)
    @test setdiff(top0, top) == Set([("REG1", "ELCTEGAS00", "AFRP", "OUT"), ("REG1", "RSVBAT", "FCRP", "OUT")])
    # L17: RATE alone; FCRN is no reserve, so it has no type RATE
    nt = gmembers(tm, "NRG_TMAP", 3)
    @test Set(k for k in nt if k[3] in ("FCRP", "FCRN", "AFRP", "MFRP", "MFRN", "RRP")) ==
          Set(vcat([("REG1", "RATE", c) for c in ("FCRP", "AFRP", "MFRP", "MFRN", "RRP")], [("REG2", "RATE", c) for c in ("FCRP", "MFRP", "MFRN")]))
    # L14: one record, for the first process with BS_RMAX
    @test count(k -> k[3] == "FX", gmembers(tm, "RP_UPR", 3)) == 1
    # L21-24
    @test gmembers(tm, "BS_ANEG", 2) == Set([("REG1", "MFRN"), ("REG2", "MFRN")])
    @test ("REG1", "RRP") in gmembers(tm, "BS_APOS", 2) && ("REG1", "RRP", "UP") in gmembers(tm, "BS_ABD", 3)
    # L26-33: nothing left of FCRN; L11: BS_BSC was made before the values went
    for (n, N, c) in (("BS_LAMBDA", 3, 3), ("BS_OMEGA", 4, 3), ("BS_RMAX", 5, 4), ("BS_STIME", 4, 3))
        @test !any(k -> k[1] == "REG1" && k[c] == "FCRN", keys(gvalues(tm, n, N)))
        @test any(k -> k[1] == "REG1" && k[c] == "FCRP", keys(gvalues(tm, n, N)))
    end
    @test ("REG1", "ELCTEGAS00", "FCRN") in gmembers(tm, "BS_BSC", 3)
end

@testset "prep_ext.abs L10-35" begin
    tm = abs_state("prep_ext"; prep_ext=tm -> begin
        abs_edit!(tm, "BS_OMEGA", 4, ("REG1", "2005", "FCRP", "ANNUAL") => 1.4)
        abs_edit!(tm, "BS_LAMBDA", 3, ("REG1", "2005", "AFRP") => 0.0)
        abs_edit!(tm, "BS_RMAX", 5, ("REG1", "2005", "ELCTECOA00", "FCRP", "ANNUAL") => 0.0)
    end)
    @test ("REG1", "AFRP") in gmembers(tm, "RC", 2)                                                      # L10
    @test gmembers(tm, "BS_K", 1) == Set((x,) for x in ("UP", "LO", "SI", "WIND", "SOL", "LOAD", "TRD", "THERM", "RSVBAT", "ELCTEGAS00"))  # L11-12
    lam = gvalues(tm, "BS_LAMBDA", 3)
    @test lam[("REG1", "2005", "MFRP")] == 1.0 && lam[("REG1", "2010", "MFRP")] == 1.1 && lam[("REG1", "2050", "MFRP")] == 1.1
    rtcs = gvalues(tm, "BS_RTCS", 5)
    @test rtcs[("OMEGA", "REG1", "2030", "FCRP", "ANNUAL")] == 1.0                                       # L16, L24, L30: ROUND(1.4)
    @test rtcs[("EXOGEN", "REG1", "2020", "MFRP", "S")] == 4.0 && rtcs[("WMAXSI", "REG1", "2020", "RRP", "ANNUAL")] == 0.08   # L15
    @test rtcs[("DELTA", "REG1", "2020", "AFRP", "W")] == 1.2                                            # L17
    # L31, L34: nothing for a reserve with BS_LAMBDA 0 (EPS) at the period
    @test !any(k -> k[2] != "0" && k[3] == "AFRP" && k[1] == "REG1" && k[2] in ("2005", "2010"), keys(gvalues(tm, "BS_SIGMA", 5)))
    @test any(k -> k[3] == "FCRP", keys(gvalues(tm, "BS_SIGMA", 5)))
    # L32, L33, L35: the mark for a positive value in some year; a pair without one loses its values
    rmax = gvalues(tm, "BS_RMAX", 5)
    @test rmax[("REG1", "0", "ELCTEGAS00", "MFRP", "ANNUAL")] == 1.0 && rmax[("REG1", "2020", "ELCTEGAS00", "MFRP", "WD")] == 0.25
    @test !any(k -> k[3] == "ELCTECOA00" && k[4] == "FCRP" && k[1] == "REG1", keys(rmax))
    bsc = gmembers(tm, "BS_BSC", 3)
    @test !(("REG1", "ELCTECOA00", "FCRP") in bsc) && ("REG1", "ELCTECOA00", "AFRP") in bsc
    @test isempty(gvalues(tm, "BS_OMEGA", 4))
end

@testset "coef_ext.abs L10-114" begin
    tm = abs_state("coef_ext"; coef_ext=tm -> begin
        # a reserve of the gas storage, which has no activity in its primary group's own terms: L33
        abs_edit!(tm, "BS_RMAX", 5, ("REG1", "2010", "RSVP2G", "FCRN", "ANNUAL") => 0.5)
        gput!(tm, "BS_BSC", push!(gmembers(tm, "BS_BSC", 3), ("REG1", "RSVP2G", "FCRN"), ("REG1", "FTE-INDCOA", "AFRP")))
    end)
    R1(n) = Set(k[2] for k in gmembers(tm, n, 2) if k[1] == "REG1")
    dr = ["RSVDRF", "RSVDRA", "RSVDRI", "RSVDRP", "RSVDRG"]
    # L10: a process without capacity provides nothing
    @test !(("REG1", "FTE-INDCOA") in gmembers(tm, "PRC_CAP", 2)) && !(("REG1", "FTE-INDCOA", "AFRP") in gmembers(tm, "BS_BSC", 3))
    # L15-35: the battery, with electricity in and out; the supply; the pumped storage by its BS_RMAX and NCAP_AFC;
    # the end use, where a storage that gives gas stays
    @test R1("BS_STGP") == Set(["RSVBAT"])
    @test R1("BS_SUPP") == Set(["ELCTEGAS00", "ELCTECOA00", "ELCTNGAS01", "RSVPSH"])
    @test R1("BS_ENDP") == Set(["RSVP2G", dr...])
    @test (("REG1", "RSVP2G", "FCRN") in gmembers(tm, "BS_BSC", 3)) == (("REG1", "RSVP2G") in gmembers(tm, "RP_PGACT", 2))        # L33
    @test R1("BS_NEGP") ⊇ Set(["ELCTEGAS00", "ELCTECOA00", "ELCTNGAS01", "RSVPSH", dr...]) && !("RSVBAT" in R1("BS_NEGP"))
    # L20: the largest of LO, FX and UP
    st = gvalues(tm, "BS_STIME", 4)
    @test st[("REG1", "RSVBAT", "FCRP", "UP")] == 0.5 && st[("REG1", "RSVBAT", "FCRP", "LO")] == 0.25 && st[("REG1", "RSVBAT", "AFRP", "UP")] == 1.0
    # L38: the process's own timeslices
    prs(p) = Set(k[3] for k in gmembers(tm, "BS_PRS", 3) if k[1] == "REG1" && k[2] == p)
    @test prs("ELCTECOA00") == Set(["S", "W"]) && prs("RSVBAT") == Set(["SD", "SN", "WD", "WN"])
    # L44-49: from ANNUAL, or the season, to the commodity's level (RRP: SEASON; MFRP: DAYNITE)
    rt, om, de = gvalues(tm, "BS_RTCS", 5), gvalues(tm, "BS_OMEGA", 4), gvalues(tm, "BS_DELTA", 4)
    @test rt[("WMAXSI", "REG1", "2010", "RRP", "S")] == 0.08 && !haskey(rt, ("WMAXSI", "REG1", "2010", "RRP", "SD"))
    @test rt[("EXOGEN", "REG1", "2010", "MFRP", "SN")] == 4.0 && rt[("EXOGEN", "REG1", "2010", "MFRP", "WN")] == 5.0
    @test om[("REG1", "2010", "RRP", "W")] == 2.0 && om[("REG1", "2010", "MFRP", "WD")] == 3.0
    # L69-70, L82: FCRN takes FCRP's 1.1; AFRP has 1.2 in W, and 1 where nothing is given
    @test de[("REG1", "2010", "FCRN", "SD")] == 1.1 && de[("REG1", "2010", "AFRP", "WN")] == 1.2 && de[("REG1", "2010", "AFRP", "SD")] == 1.0
    # L85: COM_LIM N (FCRP) at the finest timeslices, else the commodity's own
    at0(c) = Set(k[4] for k in keys(om) if k[1] == "REG1" && k[2] == "0" && k[3] == c)
    @test at0("FCRP") == at0("MFRP") == Set(["SD", "SN", "WD", "WN"]) && at0("RRP") == Set(["S", "W"])
    # L53: ACT_UPS('N'): hours over the hours of the timeslice where there is no COEF_AF; a value up to 1 as it is
    ups = gvalues(tm, "ACT_UPS", 5)
    @test ups[("REG1", "2010", "ELCTECOA00", "S", "N")] ≈ 1000 / (0.47945205479452 * 8760) && ups[("REG1", "2010", "ELCTNOIL01", "W", "N")] == 0.15
    @test !haskey(ups, ("REG1", "2010", "ELCTNGAS01", "ANNUAL", "N"))                # 300 h, with an ANNUAL availability: MAX(0, 0)
    # L54, at the timeslices one level above the process's own: minus the largest value below them, where they have none; then
    # L55-57, level by level downward: minus the size of the value above, where a timeslice has none. ELCTNOIL01 (DAYNITE) has W:
    # WD and WN get -0.15, ANNUAL is two levels up and gets nothing
    mt(p, s) = get(gvalues(tm, "BS_MAINT", 4), ("REG1", "2010", p, s), nothing)
    @test mt("ELCTECOA00", "ANNUAL") == -1000 && mt("ELCTECOA00", "S") == 1000 && mt("ELCTECOA00", "W") == -1000
    @test mt("ELCTNGAS01", "ANNUAL") == 300 && mt("ELCTNGAS01", "S") == -300 && mt("ELCTNGAS01", "SD") == -300
    @test mt("ELCTNOIL01", "W") == 0.15 && mt("ELCTNOIL01", "WN") == -0.15 && mt("ELCTNOIL01", "ANNUAL") === nothing
    # L56, L95-104: BS_RMAX by timeslice only for a process with values below ANNUAL, and then not at ANNUAL
    rm(p, c, s) = get(gvalues(tm, "BS_RMAX", 5), ("REG1", "2010", p, c, s), nothing)
    @test rm("ELCTEGAS00", "MFRP", "WD") == 0.25 && rm("ELCTEGAS00", "MFRP", "WN") == 0.3 && rm("ELCTEGAS00", "MFRP", "ANNUAL") === nothing
    @test rm("ELCTNGAS01", "MFRP", "ANNUAL") == 0.35 && rm("ELCTNGAS01", "MFRP", "SD") === nothing
    # L96-103: the slower RRP (type 4) at 0.3 is raised to MFRP's 0.35, with a QA line for each vintage
    @test rm("ELCTNGAS01", "RRP", "ANNUAL") == 0.35
    qa = qa_text(tm)
    @test count("Kept at preceding value,  R=REG1", qa) == length(unique(k[2] for k in gmembers(tm, "RTP", 3) if k[1] == "REG1" && k[3] == "ELCTNGAS01"))
    @test occursin("P=ELCTNGAS01   V=2010 C=RRP", qa)
    # L106-108: a limit row for each reserve, but not for MFRP, which RRP's equal limit covers
    con(p) = Set(k[4] for k in gmembers(tm, "RPC_CONLY", 4) if k[1:3] == ("REG1", "2010", p))
    @test con("ELCTNGAS01") == Set(["FCRP", "AFRP", "MFRN", "RRP"]) && con("ELCTECOA00") == Set(["FCRP", "FCRN", "AFRP"])
    # L66-70, L83: FCRN has no BS_SIGMA of its own; L61: the finest timeslices
    sg = gvalues(tm, "BS_SIGMA", 5)
    @test sg[("REG1", "2010", "FCRN", "WIND", "WN")] == 0.05 && sg[("REG2", "2010", "MFRP", "LOAD", "SD")] == 0.02
    @test sg[("REG1", "2010", "AFRP", "WIND", "SD")] == 0.1 && sg[("REG1", "2010", "AFRP", "WIND", "WD")] == 0.12
    # L64
    @test gvalues(tm, "BS_SHARE", 5)[("REG1", "2010", "MFRP", "UP", "N")] == 1.1
    # L73-75: a source by its output (ELCTECOA00 as the largest unit too); a load and a storage by its input, the storage's output too
    bt = gmembers(tm, "BS_TOP", 4)
    @test ("REG1", "ELCREWIN00", "ELC", "OUT") in bt && ("REG1", "FTE-RSDELC", "ELC", "IN") in bt && ("REG1", "RSVBAT", "ELC", "OUT") in bt
    @test !any(k -> k[2] in ("FTE-AGRELC", "RSVPSH"), bt) && ("REG1", "RSVP2G", "ELC", "IN") in bt
    # L76: a process that is a group of BS_K by itself
    gm = gvalues(tm, "GR_GENMAP", 3)
    @test gm[("REG1", "RSVBAT", "RSVBAT")] == 1.0 && gm[("REG1", "RSVBAT", "LOAD")] == -1.0 && !haskey(gm, ("REG1", "WIND", "WIND"))
    # L87-93: the reserves' balance, without a production row
    k = ("REG1", "2010", "AFRP", "SD")
    @test k in gmembers(tm, "RHS_COMBAL", 4) && (k..., "FX") in gmembers(tm, "RCS_COMBAL", 5) && !(k in gmembers(tm, "RHS_COMPRD", 4))
    @test gvalues(tm, "COM_AGG", 4)[("REG1", "2010", "AFRP", "AFRP")] == 1.0 && ("REG1", "AFRP", "FX") in gmembers(tm, "RC_AGP", 3)
    # L109, L112
    @test ("REG1", "SD", "LO") in gmembers(tm, "BS_SBD", 3)
    @test gmembers(tm, "BS_UCMAP", 5) == Set(("RSV_GAS", "LHS", "REG2", p, "MFRP") for p in ("ELCTNGAS01", "ELCTEGAS00"))
end

@testset "coef_ext.abs L28 and L35: what makes a supply, and which supply gives a downward reserve" begin
    # the shadow group of these thermal plants is their fuel. L28: a standard process whose whole shadow group is electricity
    # is no supply (the product over no member is 1); one commodity of another type is enough to stay
    tm = abs_state("coef_ext"; coef_ext=tm -> begin
        spg = filter(k -> !(k[1:2] in (("REG1", "ELCTECOA00"), ("REG2", "ELCTECOA00"))), gmembers(tm, "RPC_SPG", 3))
        gput!(tm, "RPC_SPG", push!(spg, ("REG1", "ELCTECOA00", "ELC"), ("REG1", "ELCTNGAS01", "ELC")))
    end)
    supp, endp = gmembers(tm, "BS_SUPP", 2), gmembers(tm, "BS_ENDP", 2)
    @test !(("REG1", "ELCTECOA00") in supp) && ("REG1", "ELCTECOA00") in endp                            # ELC alone
    @test !(("REG2", "ELCTECOA00") in supp) && ("REG2", "ELCTECOA00") in endp                            # no member
    @test ("REG1", "ELCTNGAS01") in supp && !(("REG1", "ELCTNGAS01") in endp)                            # ELCGAS and ELC
    # L35: without a negative reserve in BS_BSC (L34), a supply with RP_UPL 'FX' counts all the same, the coal plant does not
    tm = abs_state("coef_ext"; coef_ext=tm -> begin
        gput!(tm, "BS_BSC", filter(k -> !(k[1] == "REG1" && k[2] in ("ELCTEGAS00", "ELCTNGAS01", "ELCTECOA00") && k[3] in ("FCRN", "MFRN")),
                                   gmembers(tm, "BS_BSC", 3)))
        upl = gmembers(tm, "RP_UPL", 3)
        @test ("REG1", "ELCTEGAS00", "FX") in upl && ("REG1", "ELCTNGAS01", "FX") in upl && !(("REG1", "ELCTECOA00", "FX") in upl)
    end)
    @test Set(["ELCTEGAS00", "ELCTNGAS01", "ELCTECOA00"]) ⊆ Set(k[2] for k in gmembers(tm, "BS_SUPP", 2) if k[1] == "REG1")
    negp = gmembers(tm, "BS_NEGP", 2)
    @test ("REG1", "ELCTEGAS00") in negp && ("REG1", "ELCTNGAS01") in negp && !(("REG1", "ELCTECOA00") in negp)
end

@testset "mod_vars.abs L39-46, equ_ext.abs L11-31" begin
    before, after = abs_state("eqobjann_prep"), abs_state("eqmain_prep")
    # L39: the capacity unit of the largest unit (SI); REG2 has none: L40, of the supply processes
    @test gvalues(after, "BS_CAPACT", 1) == Dict(("REG1",) => 31.536, ("REG2",) => 31.536)
    @test gvalues(after, "RPT_OPT", 2)[("RATE", "1")] == 31.536
    given = abs_state("prepret_decl"; prepret_decl=tm -> (gput!(tm, "BS_CAPACT", Dict(("REG1",) => 2.0)); abs_edit!(tm, "RPT_OPT", 2, ("RATE", "1") => -1.0)))
    @test gvalues(given, "BS_CAPACT", 1)[("REG1",)] == 2.0 && !haskey(gvalues(given, "RPT_OPT", 2), ("RATE", "1"))     # L42: below 0 gives 0
    # L45-46
    b(p, c, s) = Dict(k[6] => x for (k, x) in gvalues(after, "BS_BNDPRS", 6) if k[2] == "2010" && k[3:5] == (p, c, s))
    @test b("RSVBAT", "FCRP", "WD") == Dict("FX" => 0.4, "LO" => 0.4, "UP" => 0.4, "N" => 1.0)
    @test b("ELCTEGAS00", "MFRP", "ANNUAL") == Dict("UP" => 2.0, "N" => 1.0)
    # L11-14: ramping and cycling of the supply processes go to EQ_BS07 and EQ_BS05
    @test gmembers(after, "BS_UPL", 3) == Set((r, p, l) for (r, p) in (("REG1", "ELCTEGAS00"), ("REG2", "ELCTNGAS01")) for l in ("LO", "UP"))
    @test ("REG1", "ELCTEGAS00", "UP") in gmembers(before, "RP_UPL", 3) && !(("REG1", "ELCTEGAS00", "UP") in gmembers(after, "RP_UPL", 3))
    @test gmembers(after, "BS_UPC", 4) == Set((r, p, "DAYNITE", l) for (r, p) in (("REG1", "ELCTEGAS00"), ("REG1", "ELCTNGAS01"), ("REG2", "ELCTNGAS01")) for l in ("LO", "UP"))
    # L16-18
    ups(p) = Set(k[3:4] for k in gmembers(after, "RP_UPS", 4) if k[1:2] == ("REG1", p))
    @test ("REG1", "RSVDRF", "N") in gmembers(after, "RP_UPL", 3) && ups("RSVPSH") == Set([("SEASON", "LO")]) && ("SEASON", "FX") in ups("ELCTNGAS01")
    # L24-26: AFS at the timeslices of EQ_BS09 and EQ_BS23, AFUPS, and the battery's availability in NCAP_AFC
    afs = gmembers(after, "AFS", 5)
    @test any(k -> k[4] == "ANNUAL" && k[3] == "ELCTECOA00", afs)
    @test !any(k -> k[3] in ("RSVBAT", "ELCTECOA00") && k[4] != "ANNUAL" && k[5] == "UP" && k[1] == "REG1", afs)
    @test !any(k -> k[3] == "ELCTEGAS00", gmembers(after, "AFUPS", 4))
    # L28-30: 300 h over the year is longer than a day at S and W (24 h), not than the year's own cycle (8760 h): the loop passes S
    # and W, whose tree holds ANNUAL too, and leaves EPS there and nothing below; 10 h (REG2) stays
    mt(r, p) = Dict(k[4] => x for (k, x) in gvalues(after, "BS_MAINT", 4) if k[1] == r && k[2] == "2010" && k[3] == p)
    @test mt("REG1", "ELCTNGAS01") == Dict("ANNUAL" => 0.0)
    @test mt("REG1", "ELCTNOIL01") == Dict("W" => 0.0)
    @test mt("REG2", "ELCTNGAS01") == Dict("S" => 10.0, "SD" => -10.0, "SN" => -10.0)
    rps(p) = Set(k[3] for k in gmembers(after, "RPS_UPS", 3) if k[1] == "REG1" && k[2] == p)
    @test rps("ELCTNOIL01") == Set(["S", "W"]) && rps("ELCTNGAS01") == Set(["S", "W", "SD", "SN", "WD", "WN"])
    # L31: the vintages of every period with a reserve; REG2's start in 2010 but BS_LAMBDA is extrapolated back
    @test ("REG1", "2005", "2010") in gmembers(after, "BS_RVT", 3) && !(("REG1", "2015", "2010") in gmembers(after, "BS_RVT", 3))
end

@testset "without \$SET ABS YES" begin
    # nothing of the extension acts
    plain = TimesModel(joinpath(@__DIR__, "..", "fixtures", "demo12_off_prep"))
    @test !abs_on(plain) && !any(x -> occursin("ABS", x.family), untranslated_families(plain))
    tm = TimesModel(ABS_DIR; switches=ABS_SW, reduce=true)
    @test abs_on(tm) && !any(x -> occursin("ABS", x.family), untranslated_families(tm))
end
