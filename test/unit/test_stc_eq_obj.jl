# M1.3 change 74c: the objective of a stochastic model, v4.9.8 (src/ext/stc/eq_obj.jl, src/model/eqobj.jl):
# the uncertain investment cost (eqobjinv.mod L296-299), the uncertain commodity tax (eqobjvar.mod L48) and
# the stochastic objective (eqobj.mod L76-98, L103-125).
#
# In CI: demo12_stc from its input fixture through TIMES.jl's own steps, with the event tree of stages.stc
# (stage 2 from 2020, three SOWs), then the data of one term set by hand, so that each expected coefficient is
# worked out from the GAMS line. The branches of SW_PHASE below zero or at 1 and of SW_LAMBDA below zero are
# checked only here, against the text as read.
# Against GAMS (TIMESJL_STC_REFERENCE): every row and column of the objective on demo12_stc, stc3, stclam and
# stcext is in the family test of test_stc_mod_vars.jl; here, the objective rows of demo12_tradeoff for the one
# SOW of GAMS's exported matrix (SW_PHASE 2).

using TIMES: TimesModel, PRESOLVE_STEPS, stages_stc!, gput!, gmembers, gvalues, eq_objinv!, eq_objvar!, eq_obj_stc!, objective_rows!, eqfamily
import JuMP

const EO_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "NO", "XTQA" => "YES")

"demo12_stc's data at the end of the objective's data statements. STAGES is set from prep_ext to coef_ext only: eqobjinv_prep! refuses it."
function eo_data()
    tm = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=copy(EO_SWITCHES))
    for (_, n, f) in PRESOLVE_STEPS
        n == "prep_ext" && (tm.switches["STAGES"] = "YES")
        n == "coef_cpt" && stages_stc!(tm)
        n == "eqobjinv_prep" && delete!(tm.switches, "STAGES")
        n == "eqobjann_prep" && break
        f(tm)
    end
    return tm.data
end
const EO_DATA = eo_data()
foreach(l -> TIMES.register_uel!(EO_DATA, l), ("UCEXT", "UCNO", "UCLATE", "KSEC"))   # three user constraints and a currency made up below
"A new model on that data, with the stochastic tags."
eo_model() = TimesModel(EO_DATA; switches=merge(EO_SWITCHES, Dict("STAGES" => "YES")))
"Set symbols by hand, run `f`, and put back what was there."
function eo_with(f, sets::Pair...)
    tm = eo_model()
    old = [n => (v isa Set ? gmembers(tm, n, length(first(v))) : gvalues(tm, n, length(first(keys(v))))) for (n, v) in sets if !isempty(v)]
    length(old) == length(sets) || throw(ArgumentError("eo_with: an empty value has no dimension"))
    foreach(((n, v),) -> gput!(tm, n, v), sets)
    try
        return f(tm)
    finally
        foreach(((n, v),) -> gput!(tm, n, v), old)
    end
end
"The coefficients of a row by column name, right-hand side and sense."
function eo_row(tm, eq, key...)
    o = JuMP.constraint_object(eqfamily(tm.eqs, eq).refs[key])
    return Dict(JuMP.name(v) => c for (v, c) in o.func.terms), o.set
end
eo_keys(tm, eq) = haskey(tm.eqs.families, eq) ? Set(eqfamily(tm.eqs, eq).keys) : Set()
eo_scalar(x) = Dict(() => x)                       # 0.0 is an EPS record

@testset "the tree of demo12_stc" begin
    tm = eo_model()
    @test tm.tags.stochastic && tm.tags.sows == ["1", "2", "3"]
    @test TIMES.sw_cols(TIMES.set_sow!(tm, "2"), "2015") == ["1"] && TIMES.sw_cols(tm, "2020") == ["2"]
end

@testset "OBJ_SIC in ES_OBJINV (eqobjinv.mod L296-299)" begin
    P, K = "ELCNNNUC01", "MEuro05"
    # one spread of two years (INVSPRED's Y 2020 and 2021, K the same), and one tax and one subsidy, which L298 leaves out.
    # 2015 is before stage 2: every SOW reads the column of node SOW 1
    sumii = Set(("REG1", t, P, "1", t, "1") for t in ("2015", "2020"))
    spred = Set((t, "1", y, y) for (t, y) in (("2015", "2015"), ("2020", "2020"), ("2020", "2021")))
    eo_with("OBJ_SUMII" => sumii, "INVSPRED" => spred,
            "OBJ_ICUR" => Set(("REG1", t, P, K) for t in ("2015", "2020")),
            "OBJ_DISC" => Dict(("REG1", y, K) => v for (y, v) in (("2015", 0.9), ("2020", 0.8), ("2021", 0.5))),
            "OB_ICOST" => Dict(("REG1", P, K, y) => v for (y, v) in (("2015", 7.0), ("2020", 10.0), ("2021", 20.0))),
            "OB_ITAX" => Dict(("REG1", P, K, y) => 2.0 for y in ("2015", "2020", "2021")),
            "OB_ISUB" => Dict(("REG1", P, K, y) => 0.5 for y in ("2015", "2020", "2021")),
            "SALV_INV" => Dict(("REG1", "2020", P, "2021") => 0.25),
            "OBJ_JD" => Dict(("REG1", K, t, "1") => 2.0 for t in ("2015", "2020")),
            "COR_SALVI" => Dict(("REG1", t, P, K) => 1.1 for t in ("2015", "2020")),
            "OBJ_DIVI" => Dict(("REG1", t, P) => 4.0 for t in ("2015", "2020")),
            "OBJ_SIC" => Dict(("REG1", "2020", P, "2") => 0.3, ("REG1", "2020", P, "3") => -0.2, ("REG1", "2015", P, "1") => 0.1,
                              ("REG1", "2015", P, "2") => 9.0)) do tm                   # SOW 2 is no node SOW in 2015
        eq_objinv!(tm)
        f = 2.0 * 1.1 / 4.0                                                             # %CAPJD% * COR_SALVI / OBJ_DIVI
        det15, det20 = f * 0.9 * 8.5, f * (0.8 * 11.5 + 0.5 * 21.5)                     # ICOST + ITAX - ISUB (L287-289)
        sic15, sic20 = f * 0.9 * 7.0, f * (0.8 * 10.0 + 0.5 * 20.0 * 0.75)              # ICOST alone, 1 - SALV_INV by Y
        for (w, m) in (("1", 0.0), ("2", 0.3), ("3", -0.2))
            c, _ = eo_row(tm, "ES_OBJINV", "REG1", K, w)
            @test c["VAS_NCAP(REG1,2020,$P,$w)"] ≈ det20 + m * sic20 rtol = 1e-12
            @test c["VAS_NCAP(REG1,2015,$P,1)"] ≈ det15 + 0.1 * sic15 rtol = 1e-12      # the node SOW's multiplier
            @test count(startswith("VAS_NCAP(REG1,20"), filter(contains(P), collect(keys(c)))) == 2
        end
        # no $OBJ_ICUR on the uncertain term: with OBJ_ICUR empty for 2020 it stands alone
        gput!(tm, "OBJ_ICUR", Set([("REG1", "2015", P, K)]))
        tm2 = eo_model()
        eq_objinv!(tm2)
        c, _ = eo_row(tm2, "ES_OBJINV", "REG1", K, "2")
        @test c["VAS_NCAP(REG1,2020,$P,2)"] ≈ 0.3 * sic20 rtol = 1e-12
        c, _ = eo_row(tm2, "ES_OBJINV", "REG1", K, "1")
        @test !haskey(c, "VAS_NCAP(REG1,2020,$P,1)")
    end
end

@testset "S_COM_TAX in ES_OBJVAR (eqobjvar.mod L48)" begin
    K = "MEuro05"
    key(y, cv, j, w; c="TRACO2") = ("REG1", y, c, "ANNUAL", cv, K, j, w)
    net(t, w) = "VAS_COMNET(REG1,$t,TRACO2,ANNUAL,$w)"
    prd(t, w) = "VAS_COMPRD(REG1,$t,TRACO2,ANNUAL,$w)"
    # the rows without an uncertain tax, to subtract; a record for another region keeps the symbol's dimension
    none = Dict(("REG2", "2020", "TRACO2", "ANNUAL", "NET", K, "2", "2") => 1.0)
    rows(tm) = (eq_objvar!(tm); Dict(w => eo_row(tm, "ES_OBJVAR", "REG1", K, w)[1] for w in ("1", "2", "3")))
    r0 = eo_with(rows, "S_COM_TAX" => none)
    tax = Dict(key("2020", "NET", "1", "2") => 0.05, key("2030", "NET", "1", "2") => 0.07, key("2020", "PRD", "1", "3") => 0.01,
               key("2015", "NET", "1", "1") => 0.02, key("2015", "NET", "1", "3") => 9.0,     # SOW 3 is no node SOW in 2015
               key("2050", "NET", "2", "2") => 9.0)                                          # stage 2: not read
    lint = Dict(("REG1", t, y, K) => v for (t, y, v) in (("2015", "2015", 2.0), ("2020", "2020", 3.0), ("2020", "2030", 4.0), ("2030", "2030", 5.0)))
    r = eo_with(rows, "S_COM_TAX" => tax, "OBJ_LINT" => merge(gvalues(eo_model(), "OBJ_LINT", 4), lint))
    # OBJ_LINT at the years of each period that hold a tax: 2020 reads 2020 and 2030, by Y and not by T
    lint_all = merge(gvalues(eo_model(), "OBJ_LINT", 4), lint)
    l(t, y) = get(lint_all, ("REG1", t, y, K), 0.0)
    w2(t) = l(t, "2020") * 0.05 + l(t, "2030") * 0.07
    d(w, col) = get(r[w], col, 0.0) - get(r0[w], col, 0.0)
    @test l("2020", "2020") == 3.0 && w2("2020") ≈ 3.0 * 0.05 + 4.0 * 0.07
    @test d("2", net("2020", "2")) ≈ w2("2020") atol = 1e-12
    @test d("2", net("2030", "2")) ≈ w2("2030") atol = 1e-12
    @test d("3", prd("2020", "3")) ≈ 3.0 * 0.01 atol = 1e-12
    @test d("2", net("2050", "2")) == 0.0
    for w in ("1", "2", "3")                                        # 2015: the column of node SOW 1, in every row
        @test d(w, net("2015", "1")) ≈ l("2015", "2015") * 0.02 atol = 1e-12
        @test !any(x -> haskey(r[w], net("2015", x)), ("2", "3"))
    end
    # nothing else of the rows changes
    touched = Set(vcat(net("2015", "1"), net("2020", "2"), net("2030", "2"), prd("2020", "3")))
    @test all(d(w, c) == 0.0 for w in ("1", "2", "3") for c in union(keys(r[w]), keys(r0[w])) if !(c in touched))
    # one period alone (the argument of EQ_ANNVAR's body)
    eo_with("S_COM_TAX" => tax, "OBJ_LINT" => lint) do tm
        e = JuMP.AffExpr(0.0)
        TIMES.com_tax_stc!(e, TIMES.set_sow!(tm, "2"), TIMES.objective_context(tm), "REG1", K; period="2030")
        @test Dict(JuMP.name(v) => c for (v, c) in e.terms) == Dict(net("2030", "2") => 5.0 * 0.07)
    end
end

@testset "S_COM_TAX: currency, timeslice, W(WW), RTCS_VARC and Y_EOH (eqobjvar.mod L48)" begin
    K = "MEuro05"
    lint = Dict(("REG1", t, y, m) => v for (t, y, m, v) in (("2015", "2015", K, 2.0), ("2020", "2020", K, 3.0), ("2020", "2030", K, 4.0), ("2020", "2020", "KSEC", 10.0)))
    tax = Dict(("REG1", "2020", "TRACO2", "ANNUAL", "NET", K, "1", "2") => 0.05, ("REG1", "2030", "TRACO2", "ANNUAL", "NET", K, "1", "2") => 0.07,
               ("REG1", "2020", "TRACO2", "ANNUAL", "NET", "KSEC", "1", "2") => 0.6,         # the same flow taxed in a second currency
               ("REG1", "2020", "ELC", "WD", "NET", K, "1", "2") => 0.11, ("REG1", "2020", "ELC", "WD", "PRD", K, "1", "3") => 0.13,
               ("REG1", "2020", "TRACO2", "WD", "NET", K, "1", "2") => 9.0,                  # TRACO2 is ANNUAL: WD is not in RTCS_VARC
               ("REG1", "2015", "TRACO2", "ANNUAL", "NET", K, "1", "1") => 0.02)
    yeoh = gmembers(eo_model(), "Y_EOH", 1)
    @test ("2030",) in yeoh && ("REG1", "2020", "ELC", "WD") in TIMES.gset(eo_model(), "RTCS_VARC")
    terms(w, cur; sows=nothing, more=()) = eo_with("S_COM_TAX" => tax, "OBJ_LINT" => lint, more...) do tm
        sows === nothing || (tm.tags.sows = sows)
        e = JuMP.AffExpr(0.0)
        TIMES.com_tax_stc!(e, TIMES.set_sow!(tm, w), TIMES.objective_context(tm), "REG1", cur)
        return Dict(JuMP.name(v) => c for (v, c) in e.terms)
    end
    same(a, b) = keys(a) == keys(b) && all(isapprox(a[k], b[k]; rtol=1e-12) for k in keys(b))
    co2(t, w) = "VAS_COMNET(REG1,$t,TRACO2,ANNUAL,$w)"
    elc = "VAS_COMNET(REG1,2020,ELC,WD,2)"
    first15 = co2("2015", "1") => 2.0 * 0.02                                                 # the column of node SOW 1
    @test same(terms("2", K), Dict(first15, co2("2020", "2") => 3.0 * 0.05 + 4.0 * 0.07, elc => 3.0 * 0.11))
    @test same(terms("2", "KSEC"), Dict(co2("2020", "2") => 10.0 * 0.6))
    @test same(terms("3", K), Dict(first15, "VAS_COMPRD(REG1,2020,ELC,WD,3)" => 3.0 * 0.13))
    # SOW set to SOW 3 alone, as solve.stc does: node SOW 1 is not in SOW, so W(WW) drops the 2015 term
    @test same(terms("3", K; sows=["3"]), Dict("VAS_COMPRD(REG1,2020,ELC,WD,3)" => 3.0 * 0.13))
    # 2030 taken out of Y_EOH: the tax of 2030 is not read
    @test same(terms("2", K; more=("Y_EOH" => setdiff(yeoh, [("2030",)]),)), Dict(first15, co2("2020", "2") => 3.0 * 0.05, elc => 3.0 * 0.11))
end

@testset "the stochastic objective (eqobj.mod L76-98, L103-125)" begin
    prob = ("1" => 0.3, "2" => 0.5, "3" => 0.2)
    z(w) = "VAS_UC(OBJZ,$w)"
    o1(w) = "VAS_UC(OBJ1,$w)"
    objz = Dict("OBJZ" => -1.0)
    run(f; lambda=nothing, phase=nothing, norm=1.0, more=()) = begin
        sets = Pair[]
        lambda === nothing || push!(sets, "SW_LAMBDA" => eo_scalar(lambda))
        phase === nothing || push!(sets, "SW_PHASE" => eo_scalar(phase))
        eo_with(tm -> (eq_obj_stc!(tm); f(tm)), "SW_PROB" => Dict((w,) => p for (w, p) in prob), "SW_NORM" => eo_scalar(norm), sets..., more...)
    end
    @testset "SW_LAMBDA 0, SW_PHASE 0" begin
        run(; norm=2.0) do tm
            for r in ("REG1", "REG2"), w in ("1", "2", "3")                             # L76: one row per region and SOW
                c, s = eo_row(tm, "ES_ROBJ", r, w)
                @test c == Dict("VAS_UCR(OBJZ,$r,$w)" => -1.0, "VAS_OBJ($r,OBJINV,MEuro05,$w)" => 1.0, "VAS_OBJ($r,OBJFIX,MEuro05,$w)" => 1.0,
                                "VAS_OBJ($r,OBJVAR,MEuro05,$w)" => 1.0, "VAS_OBJ($r,OBJSAL,MEuro05,$w)" => -1.0)
                @test s == JuMP.MOI.EqualTo(0.0)
            end
            @test length(eo_keys(tm, "ES_ROBJ")) == 6
            @test eo_row(tm, "EQ_EXPOBJ", "1") == (Dict(z("1") => 0.15, z("2") => 0.25, z("3") => 0.1, "VAS_EXPOBJ" => -1.0), JuMP.MOI.EqualTo(0.0))
            @test eo_keys(tm, "EQ_EXPOBJ") == Set([("1",)])                             # AUXSOW
            @test isempty(eo_keys(tm, "EQ_UPDEV"))                                      # $SW_LAMBDA
            for w in ("1", "2", "3")
                @test eo_row(tm, "ES_SOBJ", "N", w)[1] == Dict(z(w) => -1.0, "VAS_UCR(OBJZ,REG1,$w)" => 1.0, "VAS_UCR(OBJZ,REG2,$w)" => 1.0)
            end
            @test eo_row(tm, "EQ_OBJ") == (Dict("VAS_EXPOBJ" => 1.0, "OBJZ" => -1.0), JuMP.MOI.EqualTo(0.0))
            @test isempty(eo_keys(tm, "EQ_ROBJ")) && isempty(eo_keys(tm, "EQ_SOBJ"))
        end
    end
    @testset "SW_LAMBDA above 0 (L114-116, L121)" begin
        run(; lambda=0.5, norm=2.0) do tm
            for w in ("1", "2", "3")
                @test eo_row(tm, "EQ_UPDEV", w) == (Dict(z(w) => 1.0, "VAS_EXPOBJ" => -1.0, "VAS_UPDEV($w)" => -1.0), JuMP.MOI.LessThan(0.0))
            end
            @test eo_row(tm, "EQ_OBJ")[1] == merge(objz, Dict("VAS_EXPOBJ" => 1.0, "VAS_UPDEV(1)" => 0.075, "VAS_UPDEV(2)" => 0.125, "VAS_UPDEV(3)" => 0.05))
        end
    end
    @testset "SW_LAMBDA below 0: minimax regret (L115-116, L122)" begin
        run(; lambda=-1.0) do tm
            for w in ("1", "2", "3")
                @test eo_row(tm, "EQ_UPDEV", w)[1] == Dict(z(w) => 1.0, o1(w) => -1.0, "VAS_UPDEV(1)" => -1.0)
            end
            @test eo_row(tm, "EQ_OBJ")[1] == merge(objz, Dict("VAS_UPDEV(1)" => 1.0))   # -MIN(0,-1)
        end
    end
    @testset "SW_LAMBDA EPS: true for \$, 0 in the comparisons (G3, G12)" begin
        run(; lambda=0.0) do tm
            @test eo_row(tm, "EQ_UPDEV", "2")[1] == Dict(z("2") => 1.0)
            @test eo_row(tm, "EQ_OBJ")[1]["VAS_EXPOBJ"] == 1.0
        end
    end
    # the tradeoff phases: weights of three user constraints; UCNO is in UC_R_SUM and UC_T_SUM for
    # different regions, UCLATE in UC_T_SUM for a year that is no period (T): neither counts
    ucobj = Dict(("OBJZ", "1") => 1.0, ("OBJZ", "2") => 2.0, ("OBJZ", "3") => 3.0, ("UCEXT", "1") => 0.05, ("UCEXT", "2") => 0.2, ("UCNO", "1") => 7.0, ("UCLATE", "1") => 8.0)
    tm0 = eo_model()
    more = ("S_UCOBJ" => ucobj, "UC_N" => union(gmembers(tm0, "UC_N", 1), Set([("OBJZ",), ("UCEXT",), ("UCNO",), ("UCLATE",)])),
            "UC_R_SUM" => Set([("REG1", "OBJZ"), ("REG2", "OBJZ"), ("REG1", "UCEXT"), ("REG2", "UCNO"), ("REG1", "UCLATE")]),
            "UC_T_SUM" => Set([("REG1", "OBJZ", "2005"), ("REG2", "OBJZ", "2005"), ("REG1", "UCEXT", "2020"), ("REG1", "UCNO", "2020"), ("REG1", "UCLATE", "2021")]))
    @testset "SW_PHASE $p above 0 (L107-108, L123)" for p in (1.0, 2.0)
        run(; phase=p, more) do tm
            @test eo_row(tm, "EQ_EXPOBJ", "1")[1] == Dict(z("1") => 1.0, z("2") => 2.0, z("3") => 3.0, "VAS_UC(UCEXT,1)" => 0.05, "VAS_UC(UCEXT,2)" => 0.2,
                                                          o1("1") => -1.0, o1("2") => -1.0, o1("3") => -1.0)
            v = p == 1 ? o1 : z
            @test eo_row(tm, "EQ_OBJ")[1] == merge(objz, Dict(v("1") => 1.0, v("2") => 1.0, v("3") => 1.0))
        end
    end
    @testset "SW_PHASE -1 (L109-110, L123): a row per AUXSOW, the weights of its SOW" begin
        run(; phase=-1.0, more=(more..., "AUXSOW" => Set([("1",), ("2",)]))) do tm
            @test eo_keys(tm, "EQ_EXPOBJ") == Set([("1",), ("2",)])
            @test eo_row(tm, "EQ_EXPOBJ", "2")[1] == Dict(z("1") => 2.0, z("2") => 2.0, z("3") => 2.0, "VAS_UC(UCEXT,1)" => 0.2, "VAS_UC(UCEXT,2)" => 0.2,
                                                          "VAS_UC(UCEXT,3)" => 0.2, o1("2") => -3.0)
            @test eo_row(tm, "EQ_OBJ")[1] == merge(objz, Dict(o1("1") => 1.0, o1("2") => 1.0, o1("3") => 1.0))
        end
    end
end

@testset "SW_PHASE -2 and EPS in EQ_OBJ and EQ_EXPOBJ (L106-110, L121-123)" begin
    for (p, want) in ((-2.0, Dict("VAS_UC(OBJZ,$w)" => 1.0 for w in ("1", "2", "3"))), (0.0, Dict{String,Float64}()))
        eo_with("SW_PHASE" => eo_scalar(p), "S_UCOBJ" => Dict(("OBJZ", "1") => 1.0)) do tm
            eq_obj_stc!(tm)
            @test eo_row(tm, "EQ_OBJ")[1] == merge(Dict("OBJZ" => -1.0), want)
            # EPS: true for NOT (G3), 0 for GT and LT (G12), so EQ_EXPOBJ is empty and makes no row
            p == 0 && @test isempty(eo_keys(tm, "EQ_EXPOBJ"))
        end
    end
end

@testset "a STAGES run stays refused; a deterministic one has none of it" begin
    @test_throws TIMES.UnportedError TIMES.eq_obj!(eo_model())
    tm = TimesModel(EO_DATA; switches=copy(EO_SWITCHES))
    @test TIMES.eq_obj!(tm) == 9                                                         # 4 components by 2 regions, and EQ_OBJ
    @test eo_keys(tm, "EQ_OBJ") == Set([()]) && !any(startswith("ES_"), keys(tm.eqs.families)) && !haskey(tm.eqs.families, "EQ_EXPOBJ")
end

if haskey(ENV, "TIMESJL_STC_REFERENCE")
    # GAMS's exported matrix of demo12_tradeoff is a phase 2 solve of SOW 3 alone (solve.stc L80-82: SOW is set to one
    # branch); the pre-solve dump holds SW_PHASE 2 and all three SOWs
    @testset "the objective rows of demo12_tradeoff, phase 2, $var" for var in ("reduce_off", "as_run")
        dir = joinpath(ENV["TIMESJL_STC_REFERENCE"], "TIMES_Demo-demo12_tradeoff", var)
        sw = TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run"))
        tm = TimesModel(joinpath(dir, "presolve"); reduce=strip(get(sw, "REDUCE", "")) == "YES", switches=sw)
        @test TIMES.gparam(tm, "SW_PHASE").values[()] == 2.0
        tm.tags.sows = ["3"]                                                             # SOW as solve.stc leaves it
        objective_rows!(tm)
        mine = TIMES.Reference.canonical_from_jump(tm.model)
        ref = TIMES.Reference.canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "matrix_dictmap"))
        fams = ("ES_OBJINV", "ES_OBJFIX", "ES_OBJSALV", "ES_OBJVAR", "ES_ROBJ", "ES_SOBJ", "EQ_EXPOBJ", "EQ_UPDEV", "EQ_OBJ")
        gr = Set(k for k in keys(ref.rows) if TIMES.Reference.family(k) in fams)
        @test Set(keys(mine.rows)) == gr && length(gr) == 13
        gc = Dict(k => v for (k, v) in ref.coefs if k[1] in gr)
        @test keys(gc) == keys(mine.coefs) && all(isapprox(v, mine.coefs[k]; rtol=1e-9) for (k, v) in gc)
        @test all(isapprox(mine.rows[k].hi, ref.rows[k].hi; rtol=1e-9) && isapprox(mine.rows[k].lo, ref.rows[k].lo; rtol=1e-9) for k in gr)
    end
end
