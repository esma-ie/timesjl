# M1.5 change 9 (30 Dec 2026): the run option DAMAGE NO (#223 d1). With DAM_COST DEFINED eqdamage.mod is
# included whatever %DAMAGE% is (eqmain.mod L262) and runs its data statements (L11-69) and FINISH
# (L158-161); with NO, L73 removes the OBJDAM records of SUM_OBJ, L75 jumps over EQ_DAMAGE (L79-87),
# EQ_OBJDAM (L93-110), DAM_NUM (L140) and the bounds of VAR_DAM (L141-146), and mod_equa.mod L209-210
# keeps the two equations out of the model (TIMES v4.9.8). Both tests are `$IF`, so the value is
# compared as written: `No` is not NO.
#
# These tests need no GAMS reference of the case: they compare TIMES.jl with DAMAGE NO against
# TIMES.jl without it, on demo12_dam's pre-solve state (the public fixture), and say what the GAMS
# source predicts for the difference. Parity with GAMS is the gate's, on the crafted case
# demo12_damno (reference/crafted.toml), once its reference exists.
using Test
import JuMP, TOML
using TIMES: TimesModel, generate!, gparam, gset, gput!, gmembers, gvalues, damage_on, damage_no, dam_prep!, run_model,
             run_switches, times_demo_dir, stp_unported

const DNO_FIXTURES = joinpath(@__DIR__, "..", "fixtures")
const DNO_CRAFTED = joinpath(@__DIR__, "..", "..", "reference", "dd")
const DNO_FX = only(v for v in TOML.parsefile(joinpath(DNO_FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_dam")

dno_model(sw=Dict{String,String}()) =
    TimesModel(joinpath(DNO_FIXTURES, "demo12_dam_presolve"); reduce=DNO_FX["reduce"], switches=merge(DNO_FX["switches"], sw))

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
    # sides of $IF a==b; run_switches takes off single quotes only, so damage_no takes off both
    @test damage_no(dno_model(Dict("DAMAGE" => "\"NO\""))) && damage_no(dno_model(Dict("DAMAGE" => "'NO'")))
    @test !damage_no(dno_model(Dict("DAMAGE" => "\"No\""))) && !damage_no(dno_model(Dict("DAMAGE" => "'no'")))
    for (line, isno) in (("\$SET DAMAGE \"NO\"", true), ("\$SET DAMAGE 'NO'", true), ("\$   SET DAMAGE NO", true), ("\$SETGLOBAL DAMAGE NO", true),
                         ("\$SET DAMAGE \"no\"", false), ("\$SET DAMAGE NLP", false), ("* \$SET DAMAGE NO", false))
        f = joinpath(mktempdir(), "x.run")
        write(f, line * "\n")
        @test damage_no(dno_model(run_switches(f))) == isno
    end
    # known gap, M1.5 change 18 (run switches read as GAMS compiles them): run_switches also reads a run file's own
    # $SETLOCAL, which the files maindrv.mod includes do not see (G62), so GAMS builds the linear form there
    f = joinpath(mktempdir(), "x.run")
    write(f, "\$SETLOCAL DAMAGE NO\n")
    @test damage_no(dno_model(run_switches(f)))            # what TIMES.jl does today, not what GAMS does
    # DAM_COST DEFINED is another test (eqmain.mod L262): NO does not change it
    @test damage_on(dno_model(Dict("DAMAGE" => "NO")))
    # the crafted case's run file sets it on a plain $SET line, which run_switches reads
    @test run_switches(joinpath(DNO_CRAFTED, "demo12_damno", "demo12_damno.run"))["DAMAGE"] == "NO"
    @test !haskey(run_switches(joinpath(DNO_CRAFTED, "demo12_dam", "demo12_dam.run")), "DAMAGE")
end

@testset "DAMAGE NO: the model without EQ_DAMAGE, EQ_OBJDAM and VAR_DAM; every other row as without NO" begin
    a, b = dno_model(), dno_model(Dict("DAMAGE" => "NO"))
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
    # every row but EQ_OBJ is the same (EQ_OBJ loses VAR_OBJ(R,'OBJDAM',CUR): eqdamage.mod L73, in sum_obj)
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
    c = dno_model(Dict("DAMAGE" => "No"))
    @test generate!(c) == na
    @test dno_rows(c) == ra && dno_cols(c) == ca
end

@testset "DAMAGE NO: the data statements (dam_prep!): DAM_NUM stays as declared (L140 not reached), SUM_OBJ loses OBJDAM (L73)" begin
    # demo12_dam's pre-solve state with DAM_NUM emptied, as before eqdamage.mod L140
    function state(sw)
        tm = dno_model(sw)
        gput!(tm, "DAM_NUM", Set{NTuple{4,String}}())
        return tm
    end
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
    @test !any(k -> k[2] == "OBJDAM", tm.vars.families["VAR_OBJ"].keys)      # L73 in EQ_OBJ (sum_obj)
end
