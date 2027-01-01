# M1.3 change 81: the constant of a row whose variables are all fixed (holdfixed!,
# src/ext/vda/dynslite.jl; GAMS: dynslite.vda L114, %MODEL_NAME%.HOLDFIXED=1, v4.9.8). GAMS does not
# generate such a row; where its constant does not hold it ends the run at the SOLVE ("Equation
# infeasible due to rhs value"). What GAMS 54.6.1 does in each case below was run as a small GAMS
# program (docs/discrepancies.md G134).
#
# On the public fixture demo12_tsoff (TIMES_Demo demo12, CC BY 4.0, with dynamic timeslices), its
# state changed here so that two kinds of row are all fixed:
#   - EQE_UCRT of AU_NUC_MaxCAP, a user constraint in slack form: an FX right-hand side fixes the
#     slack VAR_UCRT (bnd_ucv.mod), a CAP_BND the one capacity;
#   - EQE_CPT of the same technology, an ordinary row: CAP_BND and NCAP_BND fix all its columns.
# Then rows made by hand on that model, one or two at a time, for the limit, the senses, the
# infinities, a free row, EPS bounds and a row that keeps a column.

import JuMP, Test
using TIMES: TIMES, TimesModel, gparam, gput!, generate!, gconstraint!, getvar!, holdfixed!,
             empty_row_violation, empty_row_rounding, GAMS_EMPTY_ROW_TOL
import TOML

let fixtures = joinpath(@__DIR__, "..", "fixtures"), P = "ELCNNNUC01", UC = "AU_NUC_MaxCAP"
    fx = only(filter(f -> f["prefix"] == "demo12_tsoff", TOML.parsefile(joinpath(fixtures, "public_fixtures.toml"))["fixture"]))
    function state(; cap, ncap, slack)
        tm = TimesModel(joinpath(fixtures, "demo12_tsoff_presolve"); reduce=get(fx, "reduce", false),
                        switches=Dict{String,String}(k => string(v) for (k, v) in get(fx, "switches", Dict())))
        c = copy(gparam(tm, "CAP_BND").values)
        c[("REG1", "2050", P, "FX")] = cap
        gput!(tm, "CAP_BND", c)
        n = copy(gparam(tm, "NCAP_BND").values)
        for t in ("2005", "2010", "2015", "2020", "2030", "2050")
            n[("REG1", t, P, "FX")] = ncap
        end
        gput!(tm, "NCAP_BND", n)
        u = copy(gparam(tm, "UC_RHSRT").values)
        delete!(u, ("REG1", UC, "2050", "UP"))
        u[("REG1", UC, "2050", "FX")] = slack
        gput!(tm, "UC_RHSRT", u)
        return tm
    end
    nrows(tm) = JuMP.num_constraints(tm.model; count_variable_in_set_constraints=false)
    stored(tm) = sum(length(f.keys) for f in values(tm.eqs.families))
    message(f) = try f(); "" catch e; e isa ArgumentError ? e.msg : rethrow() end

    @testset "a user constraint in slack form and an ordinary row that cannot hold stop the run" begin
        uc, cpt = "EQE_UCRT(REG1,2050,$UC)", "EQE_CPT(REG1,2050,$P)"
        msg = message(() -> generate!(state(cap=0.0, ncap=0.0, slack=5.0)))
        @test occursin("$uc (0 =E= 5.0)", msg) && !occursin(cpt, msg) && startswith(msg, "1 row(s)")
        @test occursin("Equation infeasible due to rhs value", msg)
        # two families: both rows are named
        tm = state(cap=5.0, ncap=0.0, slack=7.0)
        msg = message(() -> generate!(tm))
        @test occursin("$uc (0 =E= 2.0)", msg) && occursin("$cpt (0 =E= -5.0)", msg) && startswith(msg, "2 row(s)")
        # nothing was removed before the stop
        @test nrows(tm) == stored(tm) && haskey(tm.eqs.families["EQE_CPT"].refs, ("REG1", "2050", P))
        @test haskey(tm.vars.families["VAR_CAP"].refs, ("REG1", "2050", P))
    end

    # the same rows with constants that hold: removed without a word, as before
    tm = state(cap=0.0, ncap=0.0, slack=0.0)
    @testset "the same rows with constants that hold are removed" begin
        @test_logs generate!(tm)
        @test !haskey(tm.eqs.families["EQE_CPT"].refs, ("REG1", "2050", P))
        @test !haskey(tm.eqs.families["EQE_UCRT"].refs, ("REG1", "2050", UC))
        @test haskey(tm.eqs.families["EQE_UCRT"].refs, ("REG2", "2050", UC))
        @test nrows(tm) == stored(tm) == 3083                            # 3085 on the fixture itself
    end

    m = tm.model
    newcol = let n = 0
        () -> getvar!(tm, "VAR_CAP", "REG1", "2050", "C81_$(n += 1)")
    end
    # one row sum(a*x) =sense= b, each x fixed: what holdfixed! does with it
    function verdict(sense, terms, b)
        lhs = JuMP.AffExpr(0.0)
        for (a, x) in terms
            v = newcol()
            JuMP.set_lower_bound(v, x); JuMP.set_upper_bound(v, x)
            JuMP.add_to_expression!(lhs, a, v)
        end
        con = gconstraint!(tm, "EQ_C81", ("A",), sense, lhs, JuMP.AffExpr(isinf(b) ? 0.0 : b))
        # JuMP refuses a row made with an infinite constant, so such a one is set afterwards
        isinf(b) && JuMP.set_normalized_rhs(con, b)
        before = nrows(tm)
        out = :removed
        logger = Test.TestLogger()
        msg = message(() -> Base.CoreLogging.with_logger(() -> holdfixed!(tm), logger))
        if !isempty(msg)
            @test occursin("EQ_C81(A)", msg) && nrows(tm) == before && JuMP.is_valid(m, con)
            out = :stop
            TIMES.deleteeqs!(tm, [con])                                 # clean up for the next case
            holdfixed!(tm)
        elseif !isempty(logger.logs)
            @test length(logger.logs) == 1 && occursin("EQ_C81(A)", logger.logs[1].message)
            out = :warned
        end
        @test !haskey(tm.eqs.families, "EQ_C81") && nrows(tm) == stored(tm) == 3083
        return out
    end

    @testset "each sense; no column-free row in the model afterwards" begin
        # GAMS stops on exactly the rows marked :stop
        for (sense, terms, b, want) in (
                ("E", [(2.0, 1.0)], 2.0, :removed), ("E", [(2.0, 1.0)], 2.5, :stop), ("E", [(2.0, 1.0)], 1.5, :stop),
                ("L", [(2.0, 1.0)], 2.5, :removed), ("L", [(2.0, 1.0)], 1.5, :stop),
                ("G", [(2.0, 1.0)], 1.5, :removed), ("G", [(2.0, 1.0)], 2.5, :stop),
                ("E", [(-3.0, 2.0), (1.0, 1.0)], -5.0, :removed), ("E", [(-3.0, 2.0), (1.0, 1.0)], -4.0, :stop),
                ("N", [(2.0, 1.0)], 5.0, :removed),
                ("E", [(1.0, 1.0)], 1.0 + 1e-12, :stop), ("L", [(1.0, 1.0)], 1.0 - 1e-12, :stop),
                ("G", [(1.0, 1.0)], 1.0 + 1e-12, :stop),
                ("E", [(1.0, 100.1), (1.0, 200.2)], 300.3000001, :stop))
            @test verdict(sense, terms, b) === want
        end
    end

    @testset "the absolute limit of GAMS, 1e-15" begin
        t = GAMS_EMPTY_ROW_TOL
        for s in ("E", "G")
            @test verdict(s, [(1.0, 0.0)], t) === :removed              # GAMS: passes
            @test verdict(s, [(1.0, 0.0)], nextfloat(t)) in (:warned, :stop)     # GAMS: stops
            @test verdict(s, [(1.0, 0.0)], 1.1e-15) === :stop           # GAMS: stops
        end
        @test verdict("L", [(1.0, 0.0)], -t) === :removed
        @test verdict("L", [(1.0, 0.0)], -1.1e-15) === :stop
    end

    @testset "rounding: no stop within what the order of adding can do, but a warning" begin
        # 100.1 + 200.2 is one rounding away from 300.3: 5.7e-14, GAMS stops on its own sum; the same
        # terms in another equation could come out clean there, so TIMES.jl warns
        @test 100.1 + 200.2 != 300.3
        @test verdict("E", [(1.0, 100.1), (1.0, 200.2)], 300.3) === :warned
        @test verdict("E", [(1.0, 0.1), (1.0, 0.2)], 0.3) === :removed  # 5.5e-17: under GAMS's own limit
        # a sum clean in one order and not in the other: no order stops
        x = [1000.1, 2000.2, 3000.3, -4000.7, 5000.9]
        b = foldl(+, x)
        orders = [b - foldl(+, x[p]) for p in ([1, 2, 3, 4, 5], [5, 4, 3, 2, 1], [4, 1, 5, 2, 3], [3, 5, 1, 4, 2])]
        @test any(iszero, orders) && any(d -> abs(d) > 1e-13, orders)
        for p in ([1, 2, 3, 4, 5], [5, 4, 3, 2, 1], [4, 1, 5, 2, 3], [3, 5, 1, 4, 2])
            @test verdict("E", [(1.0, v) for v in x[p]], b) in (:removed, :warned)
        end
        # just outside the allowance: n = 1, scale 2, (1 + 16)*eps*2 = 34 eps
        @test verdict("E", [(1.0, 1.0)], 1.0 + 30eps()) === :warned
        @test verdict("E", [(1.0, 1.0)], 1.0 + 50eps()) === :stop
        # it grows with the terms, not with the right-hand side alone: 1e6 - 1e6 against 1e-9 and 1e-7
        @test verdict("E", [(1.0, 1.0e6), (-1.0, 1.0e6)], 1e-9) === :warned
        @test verdict("E", [(1.0, 1.0e6), (-1.0, 1.0e6)], 1e-7) === :stop
        @test empty_row_rounding(3, 10.0) == 19 * eps() * 10 && empty_row_rounding(3, Inf) == 0.0
    end

    @testset "infinite constants: +INF stops =E= and =G=, -INF nothing" begin
        for (s, b, want) in (("E", Inf, :stop), ("G", Inf, :stop), ("L", Inf, :removed),
                             ("E", -Inf, :removed), ("L", -Inf, :removed), ("G", -Inf, :removed))
            @test verdict(s, [(1.0, 1.0)], b) === want
        end
        @test empty_row_violation(JuMP.MOI.EqualTo(0.0), NaN) == 0.0
        # a generator cannot bring one here today: gconstraint! stops first
        v = newcol()
        @test_throws ErrorException gconstraint!(tm, "EQ_C81", ("A",), "L", 1.0 * v, JuMP.AffExpr(Inf))
        @test_throws ArgumentError empty_row_violation(JuMP.MOI.ZeroOne(), 1.0)
    end

    @testset "a row that keeps a column is not checked" begin
        free, held, eps_up = newcol(), newcol(), newcol()
        JuMP.set_lower_bound(held, 1.0); JuMP.set_upper_bound(held, 1.0)
        # a variable between 0 and EPS is not fixed in GAMS: its row stays
        JuMP.set_lower_bound(eps_up, 0.0); JuMP.set_upper_bound(eps_up, 0.0)
        bt = TIMES.bndmain(tm)
        ek = only(k for (k, v) in tm.vars.families["VAR_CAP"].refs if v == eps_up)
        ef = get!(() -> Dict{Tuple,Tuple{Bool,Bool}}(), bt.eps, "VAR_CAP")
        ef[ek] = (false, true)
        c1 = gconstraint!(tm, "EQ_C81", ("A",), "E", 1.0 * held + 1.0 * free, JuMP.AffExpr(-5.0))     # free >= 0: infeasible
        c2 = gconstraint!(tm, "EQ_C81", ("B",), "E", 1.0 * eps_up, JuMP.AffExpr(1.0))
        c3 = gconstraint!(tm, "EQ_C81", ("C",), "N", 2.0 * held + 1.0 * free, JuMP.AffExpr(5.0))      # =N=, part fixed
        @test_logs holdfixed!(tm)
        @test all(c -> JuMP.is_valid(m, c), (c1, c2, c3)) && !JuMP.is_valid(m, held)
        @test JuMP.normalized_rhs(c1) == -6.0 && JuMP.normalized_rhs(c2) == 1.0
        # fixed at EPS, both bounds: fixed, and its value is 0
        ef[ek] = (true, true)
        @test occursin("EQ_C81(B) (0 =E= 1.0)", message(() -> holdfixed!(tm)))
        @test JuMP.is_valid(m, c2)
    end
end
