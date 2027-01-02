# M1.3 change 81: the constant of a row whose variables are all fixed (holdfixed!,
# src/ext/vda/dynslite.jl; GAMS: dynslite.vda L114, %MODEL_NAME%.HOLDFIXED=1, v4.9.8). GAMS does not
# generate such a row; where its constant misses by more than 1e-15 (its default, the model attribute
# tolInfeas not set) it ends the run at the SOLVE ("Equation infeasible due to rhs value"). TIMES.jl
# removes the row with a warning up to 1e-6 and stops above it: a limit of its own, as it cannot
# repeat GAMS's sum. What GAMS 54.6.1 does was run as small GAMS programs (docs/discrepancies.md G134).
#
# On the public fixture demo12_tsoff (TIMES_Demo demo12, CC BY 4.0, with dynamic timeslices), its
# state changed here so that three kinds of row are all fixed:
#   - EQE_UCRT of AU_NUC_MaxCAP, a user constraint in slack form: an FX right-hand side fixes the
#     slack VAR_UCRT (bnd_ucv.mod), a CAP_BND the one capacity;
#   - EQE_CPT of the same technology, an ordinary row: CAP_BND and NCAP_BND fix all its columns;
#   - EQL_CPT and EQG_CPT of a trade process, with constants on both sides (CAP_BND, NCAP_PASTI).
# Then rows made by hand on that model, one or more at a time, for the limits, the senses, the
# infinities, a free row, EPS bounds, EPS coefficients and a row that keeps a column.

import JuMP, Test
using TIMES: TIMES, TimesModel, gparam, gput!, generate!, gconstraint!, getvar!, holdfixed!,
             empty_row_violation, addterm!, addconst!, GNum
import TOML

let fixtures = joinpath(@__DIR__, "..", "fixtures"), P = "ELCNNNUC01", UC = "AU_NUC_MaxCAP"
    fx = only(filter(f -> f["prefix"] == "demo12_tsoff", TOML.parsefile(joinpath(fixtures, "public_fixtures.toml"))["fixture"]))
    fixture() = TimesModel(joinpath(fixtures, "demo12_tsoff_presolve"); reduce=get(fx, "reduce", false),
                           switches=Dict{String,String}(k => string(v) for (k, v) in get(fx, "switches", Dict())))
    function state(; cap, ncap, slack)
        tm = fixture()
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
        # what TIMES.jl knows, and nothing about what GAMS would do
        @test occursin("cannot hold with their variables fixed", msg) && !occursin("GAMS", msg)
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

    @testset "constants on both sides: EQL_CPT and EQG_CPT with CAP_BND and NCAP_PASTI (eqcpt.mod L18-27)" begin
        # the rows hold on paper and in GAMS's sum; here CAP_BND less NCAP_PASTI is rounded before
        # VAR_NCAP is taken off. Nothing in the row shows the size of the two constants.
        Q = "TU_GAS_REG2_REG1_01"
        function cptstate(bd, cap, pasti, ncap)
            t1 = fixture()
            edit(n, kv) = (d = copy(gparam(t1, n).values); d[kv.first] = kv.second; gput!(t1, n, d))
            edit("COEF_CPT", ("REG1", "2004", "2005", Q) => 1.0)
            edit("NCAP_PASTI", ("REG1", "2004", Q) => pasti)
            edit("NCAP_BND", ("REG1", "2005", Q, "FX") => ncap)
            edit("CAP_BND", ("REG1", "2005", Q, bd) => cap)
            return t1
        end
        for (bd, e, cap, pasti, ncap) in (("LO", "L", 2838.5, 2831.2, 7.3), ("UP", "G", 5364.2, 5337.8, 26.4))
            row = "EQ$(e)_CPT(REG1,2005,$Q)"
            @test cap - (pasti + ncap) == 0 && abs((cap - pasti) - ncap) > 1e-13
            t2 = cptstate(bd, cap, pasti, ncap)
            @test_logs (:warn, Regex("1 row.*\\Q$row\\E")) generate!(t2)
            @test !haskey(t2.eqs.families, "EQ$(e)_CPT") && nrows(t2) == stored(t2)
            # the same row one unit short, or one too many: no capacity can make it hold
            msg = message(() -> generate!(cptstate(bd, cap + (bd == "LO" ? 1 : -1), pasti, ncap)))
            @test startswith(msg, "1 row(s)") && occursin("$row (0 =$e= ", msg)
        end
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
        # the last column is GAMS's own verdict on the row: :stops also where TIMES.jl only warns
        for (sense, terms, b, want, gams) in (
                ("E", [(2.0, 1.0)], 2.0, :removed, :passes), ("E", [(2.0, 1.0)], 2.5, :stop, :stops),
                ("E", [(2.0, 1.0)], 1.5, :stop, :stops),
                ("L", [(2.0, 1.0)], 2.5, :removed, :passes), ("L", [(2.0, 1.0)], 1.5, :stop, :stops),
                ("G", [(2.0, 1.0)], 1.5, :removed, :passes), ("G", [(2.0, 1.0)], 2.5, :stop, :stops),
                ("E", [(-3.0, 2.0), (1.0, 1.0)], -5.0, :removed, :passes),
                ("E", [(-3.0, 2.0), (1.0, 1.0)], -4.0, :stop, :stops),
                ("N", [(2.0, 1.0)], 5.0, :removed, :passes),
                ("E", [(1.0, 1.0)], 1.0 + 1e-12, :warned, :stops), ("L", [(1.0, 1.0)], 1.0 - 1e-12, :warned, :stops),
                ("G", [(1.0, 1.0)], 1.0 + 1e-12, :warned, :stops),
                ("E", [(1.0, 100.1), (1.0, 200.2)], 300.3000001, :warned, :stops),
                ("E", [(1.0, 100.1), (1.0, 200.2)], 300.30001, :stop, :stops))
            @test verdict(sense, terms, b) === want
            @test gams === :stops || want === :removed                  # no stop where GAMS passes
        end
    end

    @testset "the two limits, 1e-15 (GAMS's) and 1e-6 (TIMES.jl's)" begin
        # the numbers are written out, so that a changed constant in the source turns this red
        for (s, g) in (("E", 1), ("E", -1), ("G", 1), ("L", -1))
            @test verdict(s, [(1.0, 0.0)], g * 1.0000000000000013e-15) === :removed   # GAMS: passes
            @test verdict(s, [(1.0, 0.0)], g * 1.0000000000000015e-15) === :warned    # GAMS: stops, the next double
            @test verdict(s, [(1.0, 0.0)], g * 1e-6) === :warned                      # GAMS: stops
            @test verdict(s, [(1.0, 0.0)], g * nextfloat(1e-6)) === :stop             # GAMS: stops
        end
        @test nextfloat(1.0000000000000013e-15) == 1.0000000000000015e-15
    end

    @testset "rounding: no stop, whatever the size of the terms and wherever the constants are" begin
        # 100.1 + 200.2 is one rounding away from 300.3: 5.7e-14, GAMS stops on its own sum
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
        # 120 rows CAP_BND =sense= NCAP_PASTI + VAR_NCAP, capacities of one decimal and up to 500,000,
        # that hold on paper; then the same rows with one unit of capacity missing
        function cptrows(miss)
            for (i, hi) in enumerate((20, 8_000, 500_000)), j in 1:40
                past, new = mod(7919 * (41i + j), 10hi), mod(104_729 * (43i + j), hi)      # in tenths
                e = ("E", "L", "G")[mod1(j, 3)]
                v = newcol()
                JuMP.set_lower_bound(v, new / 10); JuMP.set_upper_bound(v, new / 10)
                gconstraint!(tm, "EQ_C81", ("R$i", "$j"), e, JuMP.AffExpr((past + new + (e == "G" ? -miss : miss)) / 10),
                             past / 10 + 1.0 * v)
            end
        end
        cptrows(0)
        logger = Test.TestLogger()
        @test Base.CoreLogging.with_logger(() -> holdfixed!(tm), logger) == 120
        @test length(logger.logs) == 1
        nwarned = parse(Int, match(r"^(\d+) row", logger.logs[1].message)[1])
        @test 20 < nwarned < 100                                        # both kinds: clean sums and rounded ones
        cptrows(10)
        @test startswith(message(() -> holdfixed!(tm)), "120 row(s)")
        TIMES.deleteeqs!(tm, [tm.eqs.families["EQ_C81"].refs[k] for k in tm.eqs.families["EQ_C81"].keys])
        @test_logs holdfixed!(tm)
        @test nrows(tm) == stored(tm) == 3083
    end

    @testset "more rows than a message names" begin
        c = [(v = newcol(); JuMP.set_lower_bound(v, 1.0); JuMP.set_upper_bound(v, 1.0);
              gconstraint!(tm, "EQ_C81", ("R$i",), "E", 1.0 * v, JuMP.AffExpr(3.0))) for i in 1:23]
        msg = message(() -> holdfixed!(tm))
        @test startswith(msg, "23 row(s)") && endswith(msg, "; and 3 more") && count("EQ_C81(", msg) == 20
        TIMES.deleteeqs!(tm, c[21:23])
        msg = message(() -> holdfixed!(tm))
        @test startswith(msg, "20 row(s)") && !occursin(" more", replace(msg, "more than" => "")) && endswith(msg, "(0 =E= 2.0)")
        foreach(k -> JuMP.set_normalized_rhs(k, 1.0 + 1e-9), c[1:20])
        @test_logs (:warn, r"^20 row") holdfixed!(tm)
        @test nrows(tm) == stored(tm) == 3083
    end

    @testset "a stop leaves the model as it was" begin
        held, other = newcol(), newcol()
        JuMP.set_lower_bound(held, 2.0); JuMP.set_upper_bound(held, 2.0)
        bad = gconstraint!(tm, "EQ_C81", ("A",), "E", 1.0 * held, JuMP.AffExpr(5.0))
        part = gconstraint!(tm, "EQ_C81", ("B",), "L", 3.0 * held + 1.0 * other, JuMP.AffExpr(10.0))
        before = nrows(tm)
        for _ in 1:2                                                    # the same message both times
            @test occursin("EQ_C81(A) (0 =E= 3.0)", message(() -> holdfixed!(tm)))
            @test JuMP.normalized_rhs(bad) == 5.0 && JuMP.normalized_rhs(part) == 10.0
            @test nrows(tm) == before && JuMP.is_valid(m, held) && JuMP.normalized_coefficient(part, held) == 3.0
        end
        JuMP.set_normalized_rhs(bad, 2.0)
        @test_logs holdfixed!(tm)
        @test !JuMP.is_valid(m, bad) && JuMP.normalized_rhs(part) == 4.0 && !JuMP.is_valid(m, held)
        TIMES.deleteeqs!(tm, [part])
        @test nrows(tm) == stored(tm) == 3083
    end

    @testset "a free variable with an EPS coefficient does not keep the row (a limit of TIMES.jl)" begin
        # GAMS keeps the row: at 3 the solver reports the model infeasible (modelstat 19), at 2 + 9e-7
        # CPLEX accepts it and HiGHS does not
        for (b, want) in ((2.0, :removed), (2.0 + 9e-7, :warned), (3.0, :stop))
            held = newcol()
            JuMP.set_lower_bound(held, 1.0); JuMP.set_upper_bound(held, 1.0)
            n = "C81_EPS$b"
            lhs = JuMP.AffExpr(0.0)
            JuMP.add_to_expression!(lhs, 2.0, held)
            addterm!(lhs, GNum(0.0, true), tm, "VAR_CAP", "REG1", "2050", n)
            con = gconstraint!(tm, "EQ_C81", ("A",), "E", lhs, JuMP.AffExpr(b))
            @test con !== nothing && JuMP.is_valid(m, con)
            logger = Test.TestLogger()
            msg = message(() -> Base.CoreLogging.with_logger(() -> holdfixed!(tm), logger))
            @test (isempty(msg) ? isempty(logger.logs) ? :removed : :warned : :stop) === want
            @test JuMP.is_valid(m, con) == (want === :stop)
            @test haskey(tm.vars.families["VAR_CAP"].refs, ("REG1", "2050", n))      # the free column stays
            want === :stop && TIMES.deleteeqs!(tm, [con])
        end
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
