# M1.7 change 7 (1 Jan 2027): the ABS extension's variables, bounds and equations (src/ext/abs/mod_vars.jl,
# eq_bs.jl, uc_cap.jl). GAMS: mod_vars.abs L11-12, L41, L47-49, equ_ext.abs L35-208, uc_cap.mod L44-50,
# eqlducs.vda L60-61, v4.9.8.
#
# The rows are worked out by hand from the GAMS statements, on the crafted cases demo12_abs, demo12_abstso and
# demo12_absstp (TIMES_Demo demo12, CC BY 4.0). Against GAMS 54 itself all three pass layers 1 to 3 in
# both variants. Hours of REG1's
# timeslices: S 4200 (SD 2187.5, SN 2012.5), W 4560 (WD 2185, WN 2375); 175 days in S, 190 in W.
module AbsRows                                                                 # its short names stay its own in the suite
using Test
using JuMP: JuMP
using HiGHS: HiGHS
using TIMES: TIMES, TimesModel, gput!, gvalues, gmembers, compile_run, write_dump, maindrv_switches, times_demo_dir, PRESOLVE_STEPS,
             generate!, run_model

const ROWS_DD = joinpath(@__DIR__, "..", "..", "reference", "dd")

"The model of a run file, generated; `dirs` are searched before TIMES_Demo's own DD files. `edits` are made just before the step they name; `gen` makes the rows."
function abs_model(run; dirs, gen=generate!, edits...)
    g = compile_run(run; dirs=[dirs; times_demo_dir()], globals=Dict("RUN_NAME" => "demo12"))
    sw = maindrv_switches(g)
    tm = TimesModel(write_dump(g, mktempdir(); source="crafted"); switches=sw,
                    reduce=uppercase(get(sw, "REDUCE", "NO")) == "YES")
    for (_, name, f) in PRESOLVE_STEPS
        haskey(edits, Symbol(name)) && edits[Symbol(name)](tm)
        f(tm)
    end
    gen(tm)
    return tm
end
"A copy of the run file `case`, with `change` made in its text."
function abs_variant(case, change)
    text = read(joinpath(ROWS_DD, case, "$case.run"), String)
    new = replace(text, change; count=1)
    new == text && error("$case.run has no $(first(change))")
    run = joinpath(mktempdir(), "$case.run")
    write(run, new)
    return run
end
"Every row, as name => (Dict(column => coefficient), the set with its right-hand side), and every bound."
function abs_rows(tm)
    rows, bounds = Dict{String,Any}(), Dict{String,Any}()
    for (F, Sx) in JuMP.list_of_constraint_types(tm.model), c in JuMP.all_constraints(tm.model, F, Sx)
        o = JuMP.constraint_object(c)
        F == JuMP.AffExpr ? (rows[JuMP.name(c)] = (Dict(JuMP.name(v) => a for (v, a) in o.func.terms if a != 0), o.set)) :
        (bounds[JuMP.name(o.func) * " " * string(Sx)] = o.set)
    end
    return rows, bounds
end

const TMA = abs_model(joinpath(ROWS_DD, "demo12_abs", "demo12_abs.run"); dirs=[joinpath(ROWS_DD, "demo12_abs")])
const ROWS, BNDS = abs_rows(TMA)

# the columns of one process, vintage and period 2010
prs(p, c, s, l; r="REG1") = "VAR_BSPRS($r,2010,2010,$p,$c,$s,$l)"
ups(p, s, l; r="REG1") = "VAR_UPS($r,2010,2010,$p,$s,$l)"
act(p, s; r="REG1") = "VAR_ACT($r,2010,2010,$p,$s)"
udp(p, s; r="REG1") = "VAR_UDP($r,2010,2010,$p,$s,FX)"
net(c, s) = "VAR_COMNET(REG1,2010,$c,$s)"
lev(typ, c, s) = "VAR_COMLV($typ,REG1,2010,$c,$s)"
rld(s, k) = "VAR_RLD(REG1,2010,$s,$k)"

"Whether the row `name` is exactly the columns `want`, with the right-hand side `rhs`."
function row_is(rows, name, rhs, want...)
    haskey(rows, name) || return false
    have, set = rows[name]
    b = set isa JuMP.MOI.GreaterThan ? set.lower : set isa JuMP.MOI.LessThan ? set.upper : set.value
    w = Dict{String,Float64}(want...)
    return Set(keys(have)) == Set(keys(w)) && all(k -> isapprox(have[k], w[k]; rtol=1e-10), keys(w)) && isapprox(b, rhs; rtol=1e-10, atol=1e-12)
end
is(name, rhs, want...) = row_is(ROWS, name, rhs, want...)

const H = Dict("SD" => 2187.5, "SN" => 2012.5, "WD" => 2185.0, "WN" => 2375.0, "S" => 4200.0, "W" => 4560.0)
yf(s) = H[s] / 8760
const CA = 31.536                                                              # PRC_CAPACT: PJ for each GW
const EG = "ELCTEGAS00"

@testset "demands: EQ_BS00 to EQ_BS04 (equ_ext.abs L51-100)" begin
    # L51-57: COM_LIM N, so the supply meets VAR_COMPRD at the finest timeslices; the coal plant (SEASON) gives its W level
    # to WD with RS_FR(WD,W)*... = 1 in a power unit
    @test is("EQ_BS00(REG1,2010,FCRP,WD,1)", 0, "VAR_COMPRD(REG1,2010,FCRP,WD)" => 1 / yf("WD"), prs("ELCTECOA00", "FCRP", "W", "N") => -CA,
             prs(EG, "FCRP", "WD", "N") => -CA, prs("ELCTNGAS01", "FCRP", "WD", "N") => -CA, prs("RSVBAT", "FCRP", "WD", "N") => -CA)
    @test Set(split(split(k, ",")[3], ")")[1] for k in keys(ROWS) if startswith(k, "EQ_BS00(REG1,2010")) == Set(["FCRP", "FCRN", "AFRP", "MFRP", "MFRN", "RRP"])
    # L60-70, L = 'N': BS_OMEGA 1 bounds by one type each way, 3 by the difference both ways, 2 has no row (EQ_BS03)
    @test is("EQ_BS01(REG1,2010,FCRP,SD,UP,N,1)", 0, net("FCRP", "SD") => 1 / yf("SD"), lev("PRB", "FCRP", "SD") => -1)
    @test is("EQ_BS01(REG1,2010,FCRP,SD,LO,N,1)", 0, net("FCRP", "SD") => 1 / yf("SD"), lev("DET", "FCRP", "SD") => 1)
    @test is("EQ_BS01(REG1,2010,MFRP,SD,UP,N,1)", 0, net("MFRP", "SD") => 1 / yf("SD"), lev("PRB", "MFRP", "SD") => 1, lev("DET", "MFRP", "SD") => -1)
    @test is("EQ_BS01(REG1,2010,MFRP,SD,LO,N,1)", 0, net("MFRP", "SD") => 1 / yf("SD"), lev("PRB", "MFRP", "SD") => -1, lev("DET", "MFRP", "SD") => 1)
    @test !any(k -> occursin(r"^EQ_BS01\(REG1,2010,AFRP,SD,..,N", k), keys(ROWS))
    # the shares: at least (BDSIG(LO) = 1) and at most (-1); type 3 counts the off-line reserve too
    @test is("EQ_BS01(REG1,2010,FCRP,SD,RSVBAT,LO,1)", 0, prs("RSVBAT", "FCRP", "SD", "N") => CA, net("FCRP", "SD") => -0.2 / yf("SD"))
    @test is("EQ_BS01(REG1,2010,AFRP,SD,THERM,UP,1)", 0, prs(EG, "AFRP", "SD", "N") => -CA, prs("ELCTNGAS01", "AFRP", "SD", "N") => -CA,
             net("AFRP", "SD") => 0.7 / yf("SD"))
    @test is("EQ_BS01(REG1,2010,MFRP,SD,$EG,UP,1)", 0, prs(EG, "MFRP", "SD", "N") => -CA, prs(EG, "MFRP", "SD", "FX") => -CA, net("MFRP", "SD") => 0.6 / yf("SD"))
    # L73-85: a standard process is added whatever the sign of GR_GENMAP; a storage by its sign, the discharge with STG_EFF
    @test is("EQ_BS02(REG1,2010,SD,WIND,1)", 0, act("ELCREWIN00", "SD") => 1, act("ELCRNWIN01", "SD") => 1, rld("SD", "WIND") => -yf("SD"))
    @test is("EQ_BS02(REG1,2010,SD,LOAD,1)", 0, act("FTE-COMELC", "SD") => 1, act("FTE-RSDELC", "SD") => 1, "VAR_SIN(REG1,2010,2010,RSVBAT,ELC,SD)" => 1,
             "VAR_SIN(REG1,2010,2010,RSVP2G,ELC,SD)" => 1, "VAR_SOUT(REG1,2010,2010,RSVBAT,ELC,SD)" => -0.9, rld("SD", "LOAD") => -yf("SD"))
    @test is("EQ_BS02(REG1,2010,SD,TRD,1)", 0, "VAR_IRE(REG1,2010,2010,TB_ELC_REG1_REG2_01,ELC,SD,IMP)" => 1,
             "VAR_IRE(REG1,2010,2010,TB_ELC_REG1_REG2_01,ELC,SD,EXP)" => -1, rld("SD", "TRD") => -yf("SD"))
    # L88-93: BS_OMEGA 1: LAMBDA*PRB >= LAMBDA*DELTA*3*SIGMA*VAR_RLD, DELTA 1.1
    @test is("EQ_BS03(REG1,2010,FCRP,SD,1)", 0, lev("PRB", "FCRP", "SD") => 1, rld("SD", "WIND") => -1.1 * 3 * 0.05, rld("SD", "SOL") => -1.1 * 3 * 0.08,
             rld("SD", "LOAD") => -1.1 * 3 * 0.01, rld("SD", "TRD") => -1.1 * 3 * 0.01)
    # BS_OMEGA 2: the two types weighted by BS_DETWT (0.5; RRP 0.7, traded by season, its row by the finest timeslice)
    @test is("EQ_BS03(REG1,2010,AFRP,SD,1)", 0, net("AFRP", "SD") => 1 / yf("SD"), lev("DET", "AFRP", "SD") => -0.5, rld("SD", "WIND") => -0.5 * 3 * 0.1,
             rld("SD", "LOAD") => -0.5 * 3 * 0.015)
    @test is("EQ_BS03(REG1,2010,RRP,SD,1)", 0, net("RRP", "S") => 1 / yf("S"), lev("DET", "RRP", "S") => -0.7, rld("SD", "LOAD") => -(1 - 0.7) * 3 * 0.01)
    # L96-100: EXOGEN*BS_CAPACT + PRC_CAPACT*WMAXSI*(the coal plant's past capacity*its availability in W)
    pasti, vnt = gvalues(TMA, "NCAP_PASTI", 3), gvalues(TMA, "COEF_VNT", 4)
    old = sum(x * get(pasti, ("REG1", k[4], "ELCTECOA00"), 0.0) for (k, x) in vnt if k[1:3] == ("REG1", "2010", "ELCTECOA00"))
    af = gvalues(TMA, "COEF_AF", 6)[("REG1", "2010", "2010", "ELCTECOA00", "W", "UP")]
    @test old > 0 && is("EQ_BS04(REG1,2010,MFRP,WD,ELCTECOA00,1)", 5 * CA + CA * 0.05 * old * af, lev("DET", "MFRP", "WD") => 1)
    @test is("EQ_BS04(REG1,2010,RRP,W,ELCTECOA00,1)", CA * 0.08 * old * af, lev("DET", "RRP", "W") => 1)
end

@testset "EQ_BS02: GR_GENMAP of EPS, and the factor 1+RTCS_FR (equ_ext.abs L73-85)" begin
    TRD = "TB_ELC_REG1_REG2_01"
    # the demand rows alone (EQ_BS00 to EQ_BS04), with RTCS_FR 0.25 on electricity in SD
    demand(maps) = abs_model(joinpath(ROWS_DD, "demo12_abs", "demo12_abs.run"); dirs=[joinpath(ROWS_DD, "demo12_abs")],
        coef_ext=tm -> gput!(tm, "GR_GENMAP", merge!(gvalues(tm, "GR_GENMAP", 3), Dict{NTuple{3,String},Float64}(maps...))),
        gen=tm -> begin
            gput!(tm, "RTCS_FR", merge!(gvalues(tm, "RTCS_FR", 5), Dict(("REG1", "2010", "ELC", "SD", "SD") => 0.25)))
            TIMES.abs_vars!(tm)
            TIMES.eq_bs_demand!(tm, TIMES._bs_context(tm))
        end)
    has(tm, var, key...) = haskey(tm.vars.families, var) && haskey(tm.vars.families[var].refs, key)
    flows(tm) = [has(tm, "VAR_SOUT", "REG1", "2010", "2010", "RSVBAT", "ELC", "SD"), has(tm, "VAR_SIN", "REG1", "2010", "2010", "RSVBAT", "ELC", "SD"),
                 has(tm, "VAR_IRE", "REG1", "2010", "2010", TRD, "ELC", "SD", "IMP"), has(tm, "VAR_IRE", "REG1", "2010", "2010", TRD, "ELC", "SD", "EXP")]
    # the factor stands before the discharge; the charging flow is taken off with 1, outside it (G143)
    tm = demand([])
    rows, _ = abs_rows(tm)
    @test row_is(rows, "EQ_BS02(REG1,2010,SD,LOAD,1)", 0, act("FTE-COMELC", "SD") => 1.25, act("FTE-RSDELC", "SD") => 1.25,
                 "VAR_SIN(REG1,2010,2010,RSVBAT,ELC,SD)" => 1, "VAR_SIN(REG1,2010,2010,RSVP2G,ELC,SD)" => 1,
                 "VAR_SOUT(REG1,2010,2010,RSVBAT,ELC,SD)" => -0.9 * 1.25, rld("SD", "LOAD") => -yf("SD"))
    @test flows(tm) == [true, true, true, true]
    # SIGN(EPS) is EPS (G122): the terms of the storage and of the exchange keep their columns, with the coefficient 0
    # (G5; a stored 0 is an EPS record), here the only rows that name them. A standard process reads GR_GENMAP in the
    # condition alone, where EPS is true (G3), and keeps its coefficient
    tm = demand([("REG1", "RSVBAT", "LOAD") => 0.0, ("REG1", TRD, "TRD") => 0.0, ("REG1", "FTE-RSDELC", "LOAD") => 0.0])
    rows, _ = abs_rows(tm)
    @test row_is(rows, "EQ_BS02(REG1,2010,SD,LOAD,1)", 0, act("FTE-COMELC", "SD") => 1.25, act("FTE-RSDELC", "SD") => 1.25,
                 "VAR_SIN(REG1,2010,2010,RSVP2G,ELC,SD)" => 1, rld("SD", "LOAD") => -yf("SD"))
    @test flows(tm) == [true, true, true, true]
    # the sign of GR_GENMAP, not its value: -0.5 counts as -1, for the storage and for the exchange (its two
    # directions change sign against the row of the +1 in the data)
    tm = demand([("REG1", "RSVBAT", "LOAD") => -0.5, ("REG1", TRD, "TRD") => -0.5])
    rows, _ = abs_rows(tm)
    @test row_is(rows, "EQ_BS02(REG1,2010,SD,LOAD,1)", 0, act("FTE-COMELC", "SD") => 1.25, act("FTE-RSDELC", "SD") => 1.25,
                 "VAR_SIN(REG1,2010,2010,RSVBAT,ELC,SD)" => 1, "VAR_SIN(REG1,2010,2010,RSVP2G,ELC,SD)" => 1,
                 "VAR_SOUT(REG1,2010,2010,RSVBAT,ELC,SD)" => -0.9 * 1.25, rld("SD", "LOAD") => -yf("SD"))
    @test row_is(rows, "EQ_BS02(REG1,2010,SD,TRD,1)", 0, "VAR_IRE(REG1,2010,2010,$TRD,ELC,SD,IMP)" => -1.25,
                 "VAR_IRE(REG1,2010,2010,$TRD,ELC,SD,EXP)" => 1.25, rld("SD", "TRD") => -yf("SD"))
end

@testset "supply: EQ_BS05 to EQ_BS19 (equ_ext.abs L103-149)" begin
    # L103-108: ACT_TIME 6 h is less than half of SD's 12.5 h, so no start-up of the cycle counts
    @test is("EQ_BS05(REG1,2010,2010,$EG,DAYNITE,LO,SD,1)", 0, prs(EG, "ACT", "SD", "UP") => 1, ups(EG, "SD", "N") => -1)
    @test is("EQ_BS05(REG1,2010,2010,$EG,DAYNITE,UP,SD,1)", 0, prs(EG, "ACT", "SD", "LO") => 1, ups(EG, "S", "FX") => -1, ups(EG, "SD", "N") => 1)
    # L111-119: ramping between SN and SD; ON(SD) = UDP(S) + UPS(S,FX) - OFF(SD)
    a = CA * 0.5
    k = 175 * 2 / (yf("SD") + yf("SN")) / 8760
    m = k * CA * 0.3
    @test is("EQ_BS07(REG1,2010,2010,$EG,SD,LO,1)", 0, udp(EG, "S") => a, ups(EG, "S", "FX") => a, ups(EG, "SD", "N") => -a + a + m, ups(EG, "SN", "N") => -a - m,
             prs(EG, "ACT", "SD", "LO") => -a, act(EG, "SD") => k / yf("SD"), act(EG, "SN") => -k / yf("SN"), prs(EG, "FCRN", "SD", "N") => -CA, prs(EG, "MFRN", "SD", "N") => -CA)
    @test is("EQ_BS07(REG1,2010,2010,$EG,SD,UP,1)", 0, udp(EG, "S") => a, ups(EG, "S", "FX") => a, ups(EG, "SD", "N") => -a - m, ups(EG, "SN", "N") => m,
             act(EG, "SD") => -k / yf("SD"), act(EG, "SN") => k / yf("SN"), (prs(EG, c, "SD", "N") => -CA for c in ("FCRP", "AFRP", "MFRP", "RRP"))...)
    # L122-127: every upward reserve, RRP (traded by season) by what the process gives of it in SD
    @test is("EQ_BS09(REG1,2010,2010,$EG,SD,UP,1)", 0, act(EG, "SD") => 1 / yf("SD"), udp(EG, "S") => -CA, ups(EG, "S", "FX") => -CA, ups(EG, "SD", "N") => CA,
             (prs(EG, c, "SD", "N") => CA for c in ("FCRP", "AFRP", "MFRP", "RRP"))...)
    @test is("EQ_BS09(REG1,2010,2010,RSVPSH,SD,UP,1)", 0, "VAR_SOUT(REG1,2010,2010,RSVPSH,ELC,SD)" => 0.75 / yf("SD"), udp("RSVPSH", "S") => -CA, prs("RSVPSH", "AFRP", "SD", "N") => CA)
    # L130-134: down to the minimum level, 0.3 of the capacity on-line less what shuts down (UPR LO)
    ml = CA * 0.3
    @test is("EQ_BS10(REG1,2010,2010,$EG,SD,1)", 0, act(EG, "SD") => -1 / yf("SD"), udp(EG, "S") => ml, ups(EG, "S", "FX") => ml, ups(EG, "SD", "N") => -ml, prs(EG, "ACT", "SD", "LO") => -ml,
             (prs(EG, c, "SD", l) => CA for c in ("FCRN", "MFRN") for l in ("N", "FX"))...)
    @test is("EQ_BS10(REG1,2010,2010,RSVPSH,SD,1)", 0, "VAR_SOUT(REG1,2010,2010,RSVPSH,ELC,SD)" => -0.75 / yf("SD"), prs("RSVPSH", "FCRN", "SD", "N") => CA)
    # L137-139: a type's limit holds the faster types too; downward it loses UPR(LO)
    @test is("EQ_BS11(REG1,2010,2010,$EG,AFRP,SD,UP,1)", 0, prs(EG, "FCRP", "SD", "N") => 1, prs(EG, "AFRP", "SD", "N") => 1, udp(EG, "S") => -0.1, ups(EG, "S", "FX") => -0.1, ups(EG, "SD", "N") => 0.1)
    @test is("EQ_BS11(REG1,2010,2010,$EG,MFRN,SD,LO,1)", 0, prs(EG, "FCRN", "SD", "N") => 1, prs(EG, "MFRN", "SD", "N") => 1, udp(EG, "S") => -0.3, ups(EG, "S", "FX") => -0.3, ups(EG, "SD", "N") => 0.3,
             prs(EG, "ACT", "SD", "LO") => 0.3)
    # L142-144, L147-149: the off-line reserve: at least the minimum level, at most BS_RMAX of what can start
    @test is("EQ_BS18(REG1,2010,2010,$EG,SD,UP,1)", 0, prs(EG, "ACT", "SD", "UP") => 0.3, prs(EG, "MFRP", "SD", "FX") => -1, prs(EG, "RRP", "SD", "FX") => -1)
    @test is("EQ_BS18(REG1,2010,2010,$EG,SD,LO,1)", 0, prs(EG, "ACT", "SD", "LO") => 0.3, prs(EG, "MFRN", "SD", "FX") => -1)
    @test is("EQ_BS19(REG1,2010,2010,$EG,MFRP,SD,UP,1)", 0, prs(EG, "MFRP", "SD", "FX") => 1, prs(EG, "ACT", "SD", "UP") => -0.3)
    @test is("EQ_BS19(REG1,2010,2010,$EG,RRP,SD,UP,1)", 0, prs(EG, "MFRP", "SD", "FX") => 1, prs(EG, "RRP", "SD", "FX") => 1, prs(EG, "ACT", "SD", "UP") => -0.4)
end

@testset "storage and end use: EQ_BS22 to EQ_BS25 (equ_ext.abs L152-188)" begin
    hours(lo, up) = lo / 2 + (up - lo) * max(1, 12.5 / sqrt(1 + up))           # SD: 12.5 h a day
    bat(typ, s) = prs("RSVBAT", typ, s, "N")
    @test is("EQ_BS22(REG1,2010,2010,RSVBAT,SD,1)", 0, act("RSVBAT", "SD") => 1 / 175, bat("FCRP", "SD") => -CA / sqrt(0.9) / 8760 * hours(0.25, 0.5),
             bat("AFRP", "SD") => -CA / sqrt(0.9) / 8760 * hours(0, 1))
    @test is("EQ_BS23(REG1,2010,2010,RSVBAT,SD,1)", 0, act("RSVBAT", "SD") => 1 / 175, "VAR_NCAP(REG1,2005,RSVBAT)" => -0.9 * CA, "VAR_NCAP(REG1,2010,RSVBAT)" => -0.9 * CA,
             bat("FCRN", "SD") => CA * sqrt(0.9) / 8760 * hours(0, 1))
    # the electricity for each unit of activity: 1/ACT_EFF, ACT_FLO at SD, 1, FLO_FUNC, 1/FLO_FUNC; a storage's own input is its activity's
    for (p, x) in (("RSVDRF", 1 / 0.98), ("RSVDRA", 1.03), ("RSVDRI", 1.0), ("RSVDRP", 1.05), ("RSVDRG", 1 / 0.96))
        af = p == "RSVDRF" ? 0.9 : 1.0
        @test is("EQ_BS24(REG1,2010,2010,$p,SD,1)", 0, prs(p, "FCRN", "SD", "N") => 1, udp(p, "S") => -af * x, act(p, "SD") => x / CA / yf("SD"))
        @test is("EQ_BS25(REG1,2010,2010,$p,SD,1)", 0, prs(p, "AFRP", "SD", "N") => CA * yf("SD"), act(p, "SD") => -x)
    end
    @test is("EQ_BS25(REG1,2010,2010,RSVP2G,SD,1)", 0, prs("RSVP2G", "AFRP", "SD", "N") => CA * yf("SD"), "VAR_SIN(REG1,2010,2010,RSVP2G,ELC,SD)" => -1)
    # without REDUCE the flows are columns: the same coefficients by L178-179, but none for RSVDRG, whose FLO_FUNC starts from
    # the input and not from its primary group; EQ_BS25 reads the flow itself
    full, _ = abs_rows(abs_model(abs_variant("demo12_abs", r"^\$SET REDUCE +YES"m => "\$SET REDUCE NO"); dirs=[joinpath(ROWS_DD, "demo12_abs")]))
    for (p, x) in (("RSVDRF", 1 / 0.98), ("RSVDRA", 1.03), ("RSVDRI", 1.0), ("RSVDRP", 1.05))
        af = p == "RSVDRF" ? 0.9 : 1.0
        @test row_is(full, "EQ_BS24(REG1,2010,2010,$p,SD,1)", 0, prs(p, "FCRN", "SD", "N") => 1, udp(p, "S") => -af * x, act(p, "SD") => x / CA / yf("SD"))
    end
    @test row_is(full, "EQ_BS24(REG1,2010,2010,RSVDRG,SD,1)", 0, prs("RSVDRG", "FCRN", "SD", "N") => 1)
    @test row_is(full, "EQ_BS25(REG1,2010,2010,RSVDRF,SD,1)", 0, prs("RSVDRF", "AFRP", "SD", "N") => CA * yf("SD"), "VAR_FLO(REG1,2010,2010,RSVDRF,ELC,SD)" => -1)
    @test Set(k for k in keys(full) if startswith(k, "EQ_BS")) == Set(k for k in keys(ROWS) if startswith(k, "EQ_BS"))
end

@testset "bounds and maintenance: EQ_BS26 to EQ_BS28, mod_vars.abs L41, L47-49" begin
    # L191-194: no PRC_CAPACT; over the year the timeslices by their fractions, the off-line reserve too
    slack(p, c, s; r="REG1") = prs(p, c, s, "UP"; r)
    @test is("EQ_BS26(REG1,2010,$EG,AFRP,SD,1)", 0, prs(EG, "AFRP", "SD", "N") => 1, slack(EG, "AFRP", "SD") => -1)
    @test is("EQ_BS26(REG1,2010,$EG,MFRP,ANNUAL,1)", 0, slack(EG, "MFRP", "ANNUAL") => -1, (prs(EG, "MFRP", s, l) => yf(s) for s in ("SD", "SN", "WD", "WN") for l in ("N", "FX"))...)
    lo(v) = get(BNDS, v * " " * string(JuMP.MOI.GreaterThan{Float64}), nothing)
    up(v) = get(BNDS, v * " " * string(JuMP.MOI.LessThan{Float64}), nothing)
    fx(v) = get(BNDS, v * " " * string(JuMP.MOI.EqualTo{Float64}), nothing)
    @test lo(slack(EG, "AFRP", "SD")).lower == 0.5 && up(slack(EG, "AFRP", "SD")) === nothing
    @test lo(slack(EG, "MFRP", "ANNUAL")).lower == 0 && up(slack(EG, "MFRP", "ANNUAL")).upper == 2
    b = slack("RSVBAT", "FCRP", "WD")                                          # FX: both bounds (mod_vars.abs L45)
    @test fx(b) !== nothing ? fx(b).value == 0.4 : (lo(b).lower == 0.4 && up(b).upper == 0.4)
    @test lo(slack("ELCTNGAS01", "MFRP", "ANNUAL"; r="REG2")).lower == 0.2
    # L41: EXOGEN*BS_CAPACT, whose default is the PRC_CAPACT of the largest unit (GR_GENMAP SI)
    @test lo(lev("DET", "MFRP", "WD")).lower ≈ 5 * CA && lo(lev("DET", "AFRP", "SD")).lower ≈ 3 * CA && lo(lev("PRB", "MFRP", "WD")).lower == 0
    # L197-203: hours as a share of the season, at most 1; over a year, and as a fraction of the capacity, the capacity off-line
    k = "ELCTNGAS01"
    @test is("EQ_BS27(REG1,2010,2010,$k,ANNUAL,1)", 0, ups(k, "S", "N") => 4200 / 8760, ups(k, "W", "N") => 4560 / 8760, "VAR_NCAP(REG1,2010,$k)" => -(1 - 0.85))
    @test is("EQ_BS27(REG1,2010,2010,ELCTNOIL01,W,1)", 0, ups("ELCTNOIL01", "W", "N") => 1, "VAR_NCAP(REG1,2010,ELCTNOIL01)" => -0.15)
    name = "EQ_BS27(REG1,2010,2010,ELCTECOA00,S,1)"
    @test haskey(ROWS, name) && ROWS[name][1] == Dict(prs("ELCTECOA00", "ACT", "S", "N") => ROWS[name][1][prs("ELCTECOA00", "ACT", "S", "N")]) &&
          ROWS[name][1][prs("ELCTECOA00", "ACT", "S", "N")] ≈ 1000 / 4200
    # L206-208: 10 h reach back to the middle of SD (6.25 h), not to SN
    @test haskey(ROWS, "EQ_BS28(REG2,2010,2010,$k,SD,1)") && haskey(ROWS["EQ_BS28(REG2,2010,2010,$k,SD,1)"][1], prs(k, "ACT", "SD", "N"; r="REG2")) &&
          !haskey(ROWS["EQ_BS28(REG2,2010,2010,$k,SD,1)"][1], prs(k, "ACT", "SN", "N"; r="REG2"))
end

@testset "the reserve in eq_sudload and in user constraints (eqlducs.vda L60-61, uc_cap.mod L44-50)" begin
    row = ROWS[only(k for k in keys(ROWS) if startswith(uppercase(k), "EQ_SUDLOAD(REG2,2010,2010,$EG,SD"))][1]
    @test Dict(k => x for (k, x) in row if startswith(k, "VAR_BSPRS")) == Dict(prs(EG, "FCRP", "SD", "N"; r="REG2") => 1.0, prs(EG, "MFRP", "SD", "N"; r="REG2") => 1.0)
    @test is("EQE_UCRS(REG2,2010,RSV_GAS,DAYNITE,WD)", 0, "VAR_UCRTS(RSV_GAS,REG2,2010,WD)" => -1, (prs("ELCTNGAS01", "MFRP", "WD", l; r="REG2") => CA for l in ("N", "FX"))...,
             (prs(EG, "MFRP", "WD", l; r="REG2") => 0.5 * CA for l in ("N", "FX"))...)
end

@testset "ABS YES with no reserve data: the LP of the run without it" begin
    run = abs_variant("demo12_uc", r"^(\$ +SET VDA .*)$"m => s"\1\n$SET ABS YES")
    with = abs_model(run; dirs=[joinpath(ROWS_DD, "demo12_uc")])
    @test uppercase(with.switches["ABS"]) == "YES"
    @test abs_rows(with) == abs_rows(abs_model(joinpath(ROWS_DD, "demo12_uc", "demo12_uc.run"); dirs=[joinpath(ROWS_DD, "demo12_uc")]))
end

# the three cases from their DD files; the optima are TIMES.jl's own (1 Jan 2027), not GAMS's
@testset "the crafted cases solve, and their reserve rows bind" begin
    solved(case, others...) = run_model(joinpath(ROWS_DD, case, "$case.run"); dd=[[joinpath(ROWS_DD, d) for d in (case, others...)]; times_demo_dir()],
                                        out=mktempdir(), threads=4, write_solution=false, verbose=false)
    families(r) = Set(split(JuMP.name(c), "(")[1] for (F, Sx) in JuMP.list_of_constraint_types(r.model.model) if F == JuMP.AffExpr
                      for c in JuMP.all_constraints(r.model.model, F, Sx) if startswith(JuMP.name(c), "EQ_BS") && abs(JuMP.dual(c)) > 1e-9)
    a = solved("demo12_abs")
    @test isapprox(a.objective, 2.396591124e7; rtol=1e-6)
    b = solved("demo12_abstso", "demo12_abs", "demo12_tsoff", "demo12_tsoff2")
    @test isapprox(b.objective, 2.375804429e7; rtol=1e-6)
    # every equation binds in one of the two
    @test families(a) ∪ families(b) == Set("EQ_BS" * lpad(i, 2, '0') for i in (0:5..., 7, 9, 10, 11, 18, 19, 22:28...))
    # the rows by the timeslices of their period only: A (AD, AN) in 2010, S and W (SD, SN, WD, WN) in 2020
    slices(t) = Set(m[1] for (F, Sx) in JuMP.list_of_constraint_types(b.model.model) if F == JuMP.AffExpr for c in JuMP.all_constraints(b.model.model, F, Sx)
                    for m in (match(Regex("^EQ_BS09\\(REG1,[^,]*,$t,$EG,([^,]*),"), JuMP.name(c)),) if m !== nothing)
    @test slices("2010") == Set(["AD", "AN"]) && slices("2020") == Set(["SD", "SN", "WD", "WN"])
    c = solved("demo12_absstp", "demo12_abs")
    @test length(c.steps) == 3 && isapprox(c.steps[end].objective, 2.396591124e7; rtol=1e-6)
end

end # module AbsRows
