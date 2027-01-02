# M1.5 change 9 (30 Dec 2026): the run option DAMAGE NO (#223 d1). With DAM_COST DEFINED eqdamage.mod is
# included whatever %DAMAGE% is (eqmain.mod L262) and runs its data statements (L11-69) and FINISH
# (L158-161); with NO, L73 removes the OBJDAM records of SUM_OBJ, L75 jumps over EQ_DAMAGE (L79-87),
# EQ_OBJDAM (L93-110), DAM_NUM (L140) and the bounds of VAR_DAM (L141-146), and mod_equa.mod L209-210
# keeps the two equations out of the model (TIMES v4.9.8). Both tests are `$IF`, so the value is
# compared as written: `No` is not NO.
#
# These tests need no GAMS reference of the case: they compare TIMES.jl with DAMAGE NO against
# TIMES.jl without it, on demo12_dam's pre-solve state (the public fixture), and say what the GAMS
# source predicts for the difference. Parity with GAMS is the gate's, on the crafted cases
# demo12_damno, demo12_dameps and demo12_damepsno (reference/crafted.toml).
#
# Third round (31 Dec 2026): SUM_OBJ('OBJDAM',ITEM)=0 (L68 when L28 leaves DAM_COST no record, L73 with NO)
# is a data statement, translated in dam_prep! alone; EQ_OBJ takes the OBJDAM record from the stored
# SUM_OBJ (sum_obj). So a state with NO is made here as the preprocessing makes it: dam_prep!, then generate!.
using Test
import JuMP, TOML
using TIMES: TimesModel, generate!, gparam, gset, gput!, gmembers, gvalues, damage_on, damage_no, dam_included, dam_prep!, run_model,
             run_switches, times_demo_dir, stp_unported

const DNO_FIXTURES = joinpath(@__DIR__, "..", "fixtures")
const DNO_CRAFTED = joinpath(@__DIR__, "..", "..", "reference", "dd")
const DNO_FX = only(v for v in TOML.parsefile(joinpath(DNO_FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_dam")

dno_model(sw=Dict{String,String}()) =
    TimesModel(joinpath(DNO_FIXTURES, "demo12_dam_presolve"); reduce=DNO_FX["reduce"], switches=merge(DNO_FX["switches"], sw))

"demo12_dam's pre-solve state with DAM_NUM emptied, as before eqdamage.mod L140: what `dam_prep!` starts from."
function dno_state(sw=Dict{String,String}())
    tm = dno_model(sw)
    gput!(tm, "DAM_NUM", Set{NTuple{4,String}}())
    return tm
end

"The same with every DAM_COST value EPS (a stored zero), as the DD files of demo12_dameps give it."
function dno_eps_state(sw=Dict{String,String}())
    tm = dno_state(sw)
    gput!(tm, "DAM_COST", Dict(k => 0.0 for k in keys(gvalues(tm, "DAM_COST", 4))))
    return tm
end

"Each row of the generated model by name: its terms by column name, its sense and its right-hand side."
function dno_rows(tm)
    out = Dict{String,Any}()
    for fam in tm.eqs.order, (_, ref) in tm.eqs.families[fam].refs
        c = JuMP.constraint_object(ref)
        out[JuMP.name(ref)] = (Dict(JuMP.name(v) => x for (v, x) in c.func.terms if x != 0), string(typeof(c.set)), JuMP.normalized_rhs(ref))
    end
    return out
end

"Each column by name: lower bound, upper bound and fixed value where it has one."
function dno_cols(tm)
    out = Dict{String,Any}()
    for v in JuMP.all_variables(tm.model)
        out[JuMP.name(v)] = (JuMP.has_lower_bound(v) ? JuMP.lower_bound(v) : -Inf, JuMP.has_upper_bound(v) ? JuMP.upper_bound(v) : Inf,
                             JuMP.is_fixed(v) ? JuMP.fix_value(v) : nothing)
    end
    return out
end

@testset "damage_no: \$IF %DAMAGE%==NO is case-exact (eqdamage.mod L73, L75; mod_equa.mod L210)" begin
    @test !damage_no(dno_model())                                   # not set: the text %DAMAGE% is not NO
    @test damage_no(dno_model(Dict("DAMAGE" => "NO")))
    for v in ("No", "no", "nO", "N", "NO1", "YES", "LP", "")
        @test !damage_no(dno_model(Dict("DAMAGE" => v)))
    end
    # a value in quotes: the DD reader takes either kind off a $SET value (gsetvalue, src/dd/compile.jl) and off both
    # sides of $IF a==b; run_switches does the same since M1.5 change 18; a stored value may still carry them
    @test damage_no(dno_model(Dict("DAMAGE" => "\"NO\""))) && damage_no(dno_model(Dict("DAMAGE" => "'NO'")))
    @test !damage_no(dno_model(Dict("DAMAGE" => "\"No\""))) && !damage_no(dno_model(Dict("DAMAGE" => "'no'")))
    # only a matched pair is taken off: mismatched quotes leave a stored value that is not NO. In a run file an
    # unclosed quote ('NO", "NO, 'NO) is compile error 191 in GAMS 54.6.1, as ''NO'' is a compile error (G112); NO'
    # keeps its quote and is not NO, for GAMS and for run_switches (M1.5 change 18). $SET DAMAGE "'NO'" is NO in GAMS:
    # run_switches stores 'NO' with its own quotes, which damage_no takes off
    for v in ("'NO\"", "\"NO'", "\"NO", "NO\"", "'NO", "NO'", "\"'NO'\"", "''NO''")
        @test !damage_no(dno_model(Dict("DAMAGE" => v)))
    end
    for (line, isno) in (("\$SET DAMAGE \"NO\"", true), ("\$SET DAMAGE 'NO'", true), ("\$   SET DAMAGE NO", true), ("\$SETGLOBAL DAMAGE NO", true),
                         ("\$SET DAMAGE \"no\"", false), ("\$SET DAMAGE NLP", false), ("* \$SET DAMAGE NO", false),
                         ("\$SET DAMAGE 'NO\"", false), ("\$SET DAMAGE \"NO'", false), ("\$SET DAMAGE NO'", false), ("\$SET DAMAGE \"'NO'\"", true))
        f = joinpath(mktempdir(), "x.run")
        write(f, line * "\n")
        @test damage_no(dno_model(run_switches(f))) == isno
    end
    # a run file's own $SETLOCAL is not seen by the files maindrv.mod includes (G62): GAMS builds the damage form there,
    # and run_switches leaves the control out (M1.5 change 18)
    f = joinpath(mktempdir(), "x.run")
    write(f, "\$SETLOCAL DAMAGE NO\n")
    @test !damage_no(dno_model(run_switches(f)))
    # DAM_COST DEFINED is another test (eqmain.mod L262): NO does not change it
    @test damage_on(dno_model(Dict("DAMAGE" => "NO")))
    # the crafted case's run file sets it on a plain $SET line, which run_switches reads
    @test run_switches(joinpath(DNO_CRAFTED, "demo12_damno", "demo12_damno.run"))["DAMAGE"] == "NO"
    @test !haskey(run_switches(joinpath(DNO_CRAFTED, "demo12_dam", "demo12_dam.run")), "DAMAGE")
end

@testset "DAMAGE NO: the model without EQ_DAMAGE, EQ_OBJDAM and VAR_DAM; every other row as without NO" begin
    # without NO: the fixture as GAMS left it; with NO: the data statements under NO (dam_prep!), then the model
    a, b = dno_model(), dam_prep!(dno_state(Dict("DAMAGE" => "NO")))
    na, nb = generate!(a), generate!(b)
    ra, rb = dno_rows(a), dno_rows(b)
    ca, cb = dno_cols(a), dno_cols(b)
    dam(n) = startswith(n, "EQ_DAMAGE(") || startswith(n, "EQ_OBJDAM(")
    # without NO the fixture has both families (the test is not empty)
    @test count(startswith("EQ_DAMAGE("), keys(ra)) > 0 && count(startswith("EQ_OBJDAM("), keys(ra)) == 2
    @test count(startswith("VAR_DAM("), keys(ca)) > 0
    # eqdamage.mod L75, mod_equa.mod L209-210: no row of either family; no column of VAR_DAM (L139-146 not reached)
    @test !haskey(b.eqs.families, "EQ_DAMAGE") && !haskey(b.eqs.families, "EQ_OBJDAM")
    @test isempty(b.vars.families["VAR_DAM"].keys) && !isempty(a.vars.families["VAR_DAM"].keys)
    @test na - nb == count(dam, keys(ra))
    # the rows: those without NO, less the two families
    @test Set(keys(rb)) == Set(n for n in keys(ra) if !dam(n))
    # every row but EQ_OBJ is the same (EQ_OBJ loses VAR_OBJ(R,'OBJDAM',CUR): eqdamage.mod L73, in dam_prep!)
    @test all(n -> n == "EQ_OBJ" || rb[n] == ra[n], keys(rb))
    # eqdamage.mod L73 with eqobj.mod L86: EQ_OBJ is the one without NO less its two VAR_OBJ(R,'OBJDAM',CUR) terms,
    # and those columns, which no other row reads once EQ_OBJDAM is gone, are not in the model
    ta, tb = ra["EQ_OBJ"][1], rb["EQ_OBJ"][1]
    @test count(n -> occursin("OBJDAM", n), keys(ta)) == 2 && all(n -> ta[n] == 1.0, [n for n in keys(ta) if occursin("OBJDAM", n)])
    @test tb == filter(((n, _),) -> !occursin("OBJDAM", n), ta) && rb["EQ_OBJ"][2:3] == ra["EQ_OBJ"][2:3]
    @test !any(n -> startswith(n, "VAR_OBJ(") && occursin("OBJDAM", n), keys(cb))
    # the columns: those without NO, less VAR_DAM and VAR_OBJ(R,'OBJDAM',CUR), with the same bounds
    objdam(n) = startswith(n, "VAR_OBJ(") && occursin("OBJDAM", n)
    @test count(objdam, keys(ca)) == 2
    @test Set(n for n in keys(cb) if !objdam(n)) == Set(n for n in keys(ca) if !(startswith(n, "VAR_DAM(") || objdam(n)))
    @test all(n -> cb[n] == ca[n], [n for n in keys(cb) if haskey(ca, n)])
    # the data statements still run with NO (L34-35): the commodities with damage data keep their balance as an equality
    # with VAR_COMNET, so EQE_COMBAL of TOTCO2 is there as without NO
    @test any(n -> startswith(n, "EQE_COMBAL(") && occursin("TOTCO2", n), keys(rb))
    # a value that is not NO as written builds the linear form
    c = dam_prep!(dno_state(Dict("DAMAGE" => "No")))
    @test generate!(c) == na
    @test dno_rows(c) == ra && dno_cols(c) == ca
    # the model follows the stored SUM_OBJ, not the switch: the switch alone, on a state whose data statements ran
    # without NO, changes only what L75 and mod_equa.mod L209-210 jump over (EQ_OBJ keeps its OBJDAM terms)
    d = dno_model(Dict("DAMAGE" => "NO"))
    generate!(d)
    @test dno_rows(d)["EQ_OBJ"] == ra["EQ_OBJ"]
end

@testset "DAMAGE NO: the data statements (dam_prep!): DAM_NUM stays as declared (L140 not reached), SUM_OBJ loses OBJDAM (L73)" begin
    state = dno_state
    num0 = gmembers(dno_model(), "DAM_NUM", 4)
    so0 = gvalues(dno_model(), "SUM_OBJ", 2)
    @test !isempty(num0) && get(so0, ("OBJDAM", "OBJDAM"), 0.0) == 1.0
    a = dam_prep!(state(Dict{String,String}()))
    @test gmembers(a, "DAM_NUM", 4) == num0                          # L140, as GAMS left it in the fixture
    @test gvalues(a, "SUM_OBJ", 2) == so0
    b = dam_prep!(state(Dict("DAMAGE" => "NO")))
    @test isempty(gmembers(b, "DAM_NUM", 4))
    sb = gvalues(b, "SUM_OBJ", 2)
    @test !any(k -> k[1] == "OBJDAM", keys(sb))
    @test sb == filter(((k, _),) -> k[1] != "OBJDAM", so0)           # nothing else of SUM_OBJ changes
    @test ("OBJDAM",) in gset(b, "OBV")                              # SET OBV / OBJDAM / (L72) is compiled before L75
    # every other damage symbol as without NO (L11-69 and FINISH L158-161 run in both)
    for n in ("DAM_COST", "DAM_TQTY", "DAM_STEP", "DAM_ELAST", "DAM_SIZE", "DAM_COEF", "DAM_TVOC")
        @test gparam(b, n).values == gparam(a, n).values
    end
    for n in ("RTDAM", "JSUBJ", "RHS_COMBAL", "RCS_COMBAL")
        @test Set(gset(b, n).keys) == Set(gset(a, n).keys)
    end
    c = dam_prep!(state(Dict("DAMAGE" => "no")))
    @test gmembers(c, "DAM_NUM", 4) == num0 && gvalues(c, "SUM_OBJ", 2) == so0
end

@testset "A DAM_COST of EPS records only (eqdamage.mod L28, L68, L73): no OBJDAM in SUM_OBJ or EQ_OBJ, with and without NO" begin
    # where dam_prep! and the model meet: the fixture's state with every DAM_COST value EPS, through the data
    # statements and then the model. The fixture's other damage data stay (they are GAMS's from the run with
    # costs), so this state is not demo12_dameps's; that one is made from its DD files below.
    ref = dno_model()
    so0 = gvalues(ref, "SUM_OBJ", 2)
    generate!(ref)
    r0, c0 = dno_rows(ref), dno_cols(ref)
    objdam(n) = startswith(n, "VAR_OBJ(") && occursin("OBJDAM", n)
    @test count(objdam, keys(c0)) == 2
    for sw in (Dict{String,String}(), Dict("DAMAGE" => "NO"), Dict("DAMAGE" => "no"))
        tm = dno_eps_state(sw)
        @test damage_on(tm)                                              # DEFINED: EPS records are records (L262)
        dam_prep!(tm)
        @test isempty(gvalues(tm, "DAM_COST", 4)) && !damage_on(tm)      # L28
        sb = gvalues(tm, "SUM_OBJ", 2)
        @test !any(k -> k[1] == "OBJDAM", keys(sb))                      # L68 (and L73 with NO)
        @test sb == filter(((k, _),) -> k[1] != "OBJDAM", so0)
        @test ("OBJDAM",) in gset(tm, "OBV")                             # L72: the label stays in OBV
        @test isempty(gset(tm, "RTDAM").keys) && isempty(gmembers(tm, "DAM_NUM", 4))   # RXX, TRACKC empty (L30-31)
        generate!(tm)
        r, c = dno_rows(tm), dno_cols(tm)
        @test !haskey(tm.eqs.families, "EQ_DAMAGE") && !haskey(tm.eqs.families, "EQ_OBJDAM")
        @test !haskey(tm.vars.families, "VAR_DAM") || isempty(tm.vars.families["VAR_DAM"].keys)
        @test !any(objdam, keys(c))                                      # the two columns the second reading found
        @test r["EQ_OBJ"][1] == filter(((n, _),) -> !occursin("OBJDAM", n), r0["EQ_OBJ"][1]) && r["EQ_OBJ"][2:3] == r0["EQ_OBJ"][2:3]
    end
    # one record that is not EPS: CARD(DAM_COST) is not 0, L68 does nothing and OBJDAM stays without NO
    tm = dno_state()
    cost = gvalues(tm, "DAM_COST", 4)
    k1 = first(sort!(collect(keys(cost))))
    gput!(tm, "DAM_COST", Dict(k => (k == k1 ? cost[k] : 0.0) for k in keys(cost)))
    dam_prep!(tm)
    @test collect(keys(gvalues(tm, "DAM_COST", 4))) == [k1] && damage_on(tm)
    @test get(gvalues(tm, "SUM_OBJ", 2), ("OBJDAM", "OBJDAM"), 0.0) == 1.0
    # L28 assigns over R, T, C and CUR: an EPS record at a year that is not a milestone stays, CARD(DAM_COST) is 1
    # at L68 and OBJDAM stays without NO; with NO, L73 removes it all the same
    yr = first(y for (y,) in gset(dno_model(), "ALLYEAR").keys if !((y,) in gset(dno_model(), "MILESTONYR")))
    kx = (k1[1], yr, k1[3], k1[4])
    for (sw, kept) in ((Dict{String,String}(), true), (Dict("DAMAGE" => "NO"), false))
        tm = dno_eps_state(sw)
        gput!(tm, "DAM_COST", merge(gvalues(tm, "DAM_COST", 4), Dict(kx => 0.0)))
        dam_prep!(tm)
        @test collect(keys(gvalues(tm, "DAM_COST", 4))) == [kx]
        @test any(k -> k[1] == "OBJDAM", keys(gvalues(tm, "SUM_OBJ", 2))) == kept
        @test isempty(gset(tm, "RTDAM").keys)                          # RXX is over RTC: the record makes no damage row
        # through the model. Without NO both equations are in the model (mod_equa.mod L209-210): EQ_DAMAGE has no
        # instance (L79), EQ_OBJDAM(R,CUR) has no term on its left (L94: no DAM_COST record at a milestone year) and
        # VAR_OBJ(R,'OBJDAM',CUR) on its right (L110), so the row is -VAR_OBJ(R,OBJDAM,CUR) = 0 (a row with a
        # variable is generated, G22), and EQ_OBJ keeps the two columns. With NO: no damage row or column
        generate!(tm)
        r, c = dno_rows(tm), dno_cols(tm)
        od = sort!([n for n in keys(r) if startswith(n, "EQ_OBJDAM(")])
        @test !any(startswith("EQ_DAMAGE("), keys(r)) && !any(startswith("VAR_DAM("), keys(c))
        @test count(objdam, keys(c)) == (kept ? 2 : 0) && length(od) == (kept ? 2 : 0)
        @test count(objdam, keys(r["EQ_OBJ"][1])) == (kept ? 2 : 0)
        for n in od
            terms, _, rhs = r[n]
            @test length(terms) == 1 && objdam(only(keys(terms))) && only(values(terms)) == -1.0 && rhs == 0.0
        end
        kept && @test Set(only(keys(r[n][1])) for n in od) == Set(n for n in keys(c) if objdam(n))
    end
end

@testset "DAMAGE NO in a stepped run: still refused with the damage data (solve.stp L212 not translated)" begin
    tm = dno_model(Dict("DAMAGE" => "NO", "TIMESTEP" => "20"))
    u = stp_unported(tm)
    @test length(u) == 1 && u[1][1] == "solve.stp L212"
end

@testset "demo12_damno from its DD files, TIMES.jl alone (no solve)" begin
    demo = times_demo_dir()
    r = run_model(joinpath(DNO_CRAFTED, "demo12_damno", "demo12_damno.run");
                  dd=[demo, joinpath(DNO_CRAFTED, "demo12_damno"), joinpath(DNO_CRAFTED, "demo12_dam")], out=mktempdir(), solve=false, verbose=false)
    tm = r.model
    @test damage_on(tm) && damage_no(tm)
    @test !haskey(tm.eqs.families, "EQ_DAMAGE") && !haskey(tm.eqs.families, "EQ_OBJDAM") && isempty(tm.vars.families["VAR_DAM"].keys)
    @test isempty(gset(tm, "DAM_NUM").keys)
    @test !any(k -> k[1] == "OBJDAM", keys(gparam(tm, "SUM_OBJ").values))
    @test !isempty(gset(tm, "RTDAM").keys) && !isempty(gparam(tm, "DAM_SIZE").values)
    @test any(k -> k[3] == "TOTCO2", tm.eqs.families["EQE_COMBAL"].keys)
    @test !any(k -> k[2] == "OBJDAM", tm.vars.families["VAR_OBJ"].keys)      # L73 in EQ_OBJ (dam_prep!; sum_obj reads it)
end

@testset "demo12_dameps and demo12_damepsno from their DD files, TIMES.jl alone (no solve): plain demo12's model but for ppmain.mod L1039" begin
    # DAM_COST EPS in the DD files (dameps.dd): the records reach eqdamage.mod (DEFINED, eqmain.mod L262), L28 removes
    # them, and L68 (L73 with NO) takes OBJDAM out of SUM_OBJ. RXX is empty, so no other statement of the file writes
    # anything the model reads: nothing of eqdamage.mod is in the model. Both cases generate plain demo12's rows and
    # columns and, from a line outside eqdamage.mod that reads the damage data whatever DAM_COST holds,
    #   $IF DEFINED DAM_ELAST RHS_COMPRD(RTCS_VARC(R,T,C,S))$DAM_ELAST(R,C,'N') = YES;        (ppmain.mod L1039, v4.9.8)
    # the rows EQE_COMPRD and the columns VAR_COMPRD of REG2's TOTCO2 (dameps.dd keeps dam.dd's DAM_ELAST 'N').
    # What GAMS's matrix shows is the gate's, on the two references.
    demo = times_demo_dir()
    eps_dir = joinpath(DNO_CRAFTED, "demo12_dameps")
    @test !haskey(run_switches(joinpath(eps_dir, "demo12_dameps.run")), "DAMAGE")
    @test run_switches(joinpath(DNO_CRAFTED, "demo12_damepsno", "demo12_damepsno.run"))["DAMAGE"] == "NO"
    plain = run_model(joinpath(demo, "demo12.run"); dd=[demo], out=mktempdir(), solve=false, verbose=false).model
    rp, cp = dno_rows(plain), dno_cols(plain)
    @test !(("OBJDAM",) in gset(plain, "OBV"))
    comprd(n) = (startswith(n, "EQE_COMPRD(REG2,") || startswith(n, "VAR_COMPRD(REG2,")) && occursin(",TOTCO2,", n)
    @test !any(comprd, keys(rp)) && !any(comprd, keys(cp))
    models = Dict{String,Any}()
    for (case, dd) in (("demo12_dameps", [demo, eps_dir]), ("demo12_damepsno", [demo, joinpath(DNO_CRAFTED, "demo12_damepsno"), eps_dir]))
        tm = run_model(joinpath(DNO_CRAFTED, case, case * ".run"); dd=dd, out=mktempdir(), solve=false, verbose=false).model
        @test damage_no(tm) == (case == "demo12_damepsno")
        @test ("OBJDAM",) in gset(tm, "OBV")                                    # eqdamage.mod was compiled (L72)
        @test isempty(gparam(tm, "DAM_COST").values) && !damage_on(tm)          # L28
        @test !any(k -> k[1] == "OBJDAM", keys(gparam(tm, "SUM_OBJ").values))   # L68, L73
        @test !isempty(gparam(tm, "DAM_TQTY").values)                           # L21-22 ran: the file's data statements
        @test isempty(gset(tm, "RTDAM").keys) && isempty(gset(tm, "DAM_NUM").keys)
        @test !haskey(tm.eqs.families, "EQ_DAMAGE") && !haskey(tm.eqs.families, "EQ_OBJDAM")
        @test !any(k -> k[2] == "OBJDAM", tm.vars.families["VAR_OBJ"].keys)
        r, c = dno_rows(tm), dno_cols(tm)
        @test count(comprd, keys(r)) == 6 && count(comprd, keys(c)) == 6       # one per milestone year, at ANNUAL
        @test filter(((n, _),) -> !comprd(n), r) == rp && filter(((n, _),) -> !comprd(n), c) == cp
        models[case] = (r, c)
    end
    @test models["demo12_dameps"] == models["demo12_damepsno"]                # NO changes nothing once L68 has run
end

@testset "A DAM_COST that is DEFINED with no record (M1.5 change 23; eqmain.mod L262, eqdamage.mod L68, L72): dam_prep! runs whole" begin
    # the fixture's state with DAM_COST emptied: OBV holds OBJDAM (L72), so the file was included and L68 applies
    objdam(n) = startswith(n, "VAR_OBJ(") && occursin("OBJDAM", n)
    so0 = gvalues(dno_model(), "SUM_OBJ", 2)
    @test get(so0, ("OBJDAM", "OBJDAM"), 0.0) == 1.0
    for sw in (Dict{String,String}(), Dict("DAMAGE" => "NO"))
        tm = dno_state(sw)
        gput!(tm, "DAM_COST", Dict{NTuple{4,String},Float64}())
        @test !damage_on(tm) && dam_included(tm)
        dam_prep!(tm)
        sb = gvalues(tm, "SUM_OBJ", 2)
        @test sb == filter(((k, _),) -> k[1] != "OBJDAM", so0)           # L68 (and L73 with NO)
        @test ("OBJDAM",) in gset(tm, "OBV")
        @test isempty(gset(tm, "RTDAM").keys) && isempty(gmembers(tm, "DAM_NUM", 4))
        e = dno_eps_state(sw)                                            # the same state as from EPS records after L28
        dam_prep!(e)
        for (n, N) in (("DAM_TQTY", 3), ("DAM_STEP", 3), ("DAM_VOC", 4), ("DAM_SIZE", 4), ("DAM_COST", 4), ("SUM_OBJ", 2))
            @test gvalues(tm, n, N) == gvalues(e, n, N)
        end
        for (n, N) in (("JSUBJ", 2), ("RTDAM", 3), ("DAM_NUM", 4))
            @test gmembers(tm, n, N) == gmembers(e, n, N)
        end
        generate!(tm); generate!(e)
        @test !any(objdam, keys(dno_cols(tm)))
        @test dno_rows(tm) == dno_rows(e) && dno_cols(tm) == dno_cols(e)
    end
    # under STAGES YES the same (M1.3 change 74e): without an uncertain cost L29 adds nothing and L68 removes OBJDAM;
    # a S_DAM_COST record of stage '1' gives DAM_COST its EPS record (L29), and OBJDAM stays
    for s in (Dict{NTuple{6,String},Float64}(), Dict(("REG1", "2020", "TOTCO2", "MEuro05", "1", "1") => 0.01))
        tm = dno_state(Dict("STAGES" => "YES"))
        gput!(tm, "DAM_COST", Dict{NTuple{4,String},Float64}())
        gput!(tm, "SOW", Set([("1",)])); gput!(tm, "SW_T", Set([("2020", "1")])); gput!(tm, "SW_TSW", Set([("1", "2020", "1")])); gput!(tm, "S_DAM_COST", s)
        @test !damage_on(tm) && dam_included(tm)
        gput!(tm, "JSUBJ", Set{NTuple{2,String}}())
        dam_prep!(tm)
        @test !isempty(gmembers(tm, "JSUBJ", 2))                                  # L65 ran
        @test gvalues(tm, "SUM_OBJ", 2) == (isempty(s) ? filter(((k, _),) -> k[1] != "OBJDAM", so0) : so0)
        @test gvalues(tm, "DAM_COST", 4) == Dict{NTuple{4,String},Float64}(k[1:4] => 0.0 for k in keys(s))
        @test isempty(gmembers(tm, "DAM_NUM", 4)) == isempty(s)
    end
    # a run that did not include the file: OBV has no OBJDAM, dam_prep! returns at once
    px = only(v for v in TOML.parsefile(joinpath(DNO_FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_ashar")
    plain = TimesModel(joinpath(DNO_FIXTURES, "demo12_ashar_presolve"); reduce=px["reduce"], switches=px["switches"])
    @test !dam_included(plain) && !damage_on(plain)
    sp = gvalues(plain, "SUM_OBJ", 2)
    @test isempty(gmembers(plain, "JSUBJ", 2)) && isempty(gvalues(plain, "DAM_TQTY", 3))
    dam_prep!(plain)
    @test gvalues(plain, "SUM_OBJ", 2) == sp
    @test isempty(gmembers(plain, "JSUBJ", 2)) && isempty(gvalues(plain, "DAM_TQTY", 3))   # L65 and L21-22 did not run
    @test isempty(gmembers(plain, "RTDAM", 3)) && isempty(gmembers(plain, "DAM_NUM", 4))
end

@testset "demo12_damempty from its DD files, TIMES.jl alone (no solve): the model and the damage data of demo12_dameps" begin
    # damempty.dd is dameps.dd with a DAM_COST data statement that holds no record: DEFINED (G125), so eqdamage.mod
    # is compiled (eqmain.mod L262), and every statement runs as for the EPS records after L28. What GAMS's matrix
    # shows is the gate's, on the case's reference.
    demo = times_demo_dir()
    run(case) = run_model(joinpath(DNO_CRAFTED, case, case * ".run"); dd=[demo, joinpath(DNO_CRAFTED, case)], out=mktempdir(),
                          solve=false, verbose=false).model
    tm, e = run("demo12_damempty"), run("demo12_dameps")
    @test dam_included(tm) && !damage_on(tm) && !damage_no(tm)
    @test isempty(gvalues(tm, "DAM_COST", 4))
    @test !any(k -> k[1] == "OBJDAM", keys(gvalues(tm, "SUM_OBJ", 2)))        # L68
    @test !any(k -> k[2] == "OBJDAM", tm.vars.families["VAR_OBJ"].keys)
    @test !haskey(tm.eqs.families, "EQ_DAMAGE") && !haskey(tm.eqs.families, "EQ_OBJDAM")
    @test !isempty(gvalues(tm, "DAM_TQTY", 3)) && !isempty(gmembers(tm, "JSUBJ", 2))   # L21-22, L65 ran
    for (n, N) in (("DAM_TQTY", 3), ("DAM_STEP", 3), ("DAM_VOC", 4), ("DAM_SIZE", 4), ("DAM_ELAST", 3), ("DAM_BQTY", 2), ("SUM_OBJ", 2))
        @test gvalues(tm, n, N) == gvalues(e, n, N)
    end
    for (n, N) in (("JSUBJ", 2), ("RTDAM", 3), ("DAM_NUM", 4), ("OBV", 1))
        @test gmembers(tm, n, N) == gmembers(e, n, N)
    end
    @test dno_rows(tm) == dno_rows(e) && dno_cols(tm) == dno_cols(e)
    @test [JuMP.name(v) for v in JuMP.all_variables(tm.model)] == [JuMP.name(v) for v in JuMP.all_variables(e.model)]   # the order too
end
