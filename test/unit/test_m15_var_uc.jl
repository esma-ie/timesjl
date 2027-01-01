# M1.5 change 25: user constraints with VAR_UC not YES (eqmain.mod L197, L205-232, equcwrap.mod L13,
# equserco.mod L112-114, pp_qack.mod L53, v4.9.8).
#
# The slack form of these fixtures is checked against GAMS's matrix (test_public_parity.jl). The typed
# form is derived here from it, row by row, by the rule of the source: a row `LHS - VAR_UC* = k`
# whose slack has a lower bound b is `LHS >= k + b`, an upper bound `<=`, a fixed one `=`. The whole
# matrices of GAMS for the typed form are those of the crafted cases demo12_ucnoslk, demo12_ucnot and
# demo12_ucyes (reference/crafted.toml).

using TIMES: TimesModel, generate!, gput!, gset, gset_opt, gparam, var_uc, var_uc_value,
             var_uc_anycase, uc_includes, uc_setup, eq_uc!, VAR_UC_SCOPE, pp_qack_data!,
             note_uc_card!, var_uc_stages!, run_switches, qa_carry!, GamsSet, GEPS, PRESOLVE_STEPS, coef_cpt!, coef_nio!,
             coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!, eqobjinv_prep!, eqobjfix_prep!,
             eqobsalv_prep!, eqmain_prep!, uc_row!, addterm!, GNum, register_uel!
using TIMES.Reference: canonical_from_jump, family
import TOML, JuMP
isdefined(@__MODULE__, :check_family_parity) || include("parity_helpers.jl")

let fixtures = TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]
    fx(prefix) = only(f for f in fixtures if f["prefix"] == prefix)
    function mk(prefix; var=nothing, scope=nothing, more...)
        f = fx(prefix)
        sw = Dict{String,String}(k => string(v) for (k, v) in f["switches"] if k != "VAR_UC")
        var === nothing || (sw["VAR_UC"] = var)
        scope === nothing || (sw[VAR_UC_SCOPE] = scope)
        for (k, v) in more
            sw[string(k)] = v
        end
        return TimesModel(joinpath(FIXTURES, prefix * "_presolve"); reduce=f["reduce"], switches=sw)
    end

    @testset "the value of VAR_UC (eqmain.mod L197, initmty.mod L446-447; G132)" begin
        uctime!(tm) = (gput!(tm, "UC_TIME", Dict(("AU_NUC_MaxCAP", "REG1", "2015") => 1.0)); tm)
        # no UC_TIME, no UC_UCN: the run's own value; only YES, in capitals, is YES
        for (v, yes, any) in ((nothing, false, false), ("", false, false), ("YES", true, true), ("'YES'", true, true),
                              ("\"YES\"", true, true), ("yes", false, true), ("NO", false, false), ("N", false, false))
            tm = mk("demo12_uc"; var=v)
            @test var_uc(tm) == yes
            @test var_uc_anycase(tm) == any
        end
        # with UC_TIME data
        @test var_uc(uctime!(mk("demo12_uc")))
        for (v, yes, any) in (("YES", true, true), ("yes", false, true), ("NO", false, false))
            tm = uctime!(mk("demo12_uc"; var=v, scope="SET"))         # scoped: the run's value stays
            @test var_uc(tm) == yes && var_uc_anycase(tm) == any
            @test var_uc(uctime!(mk("demo12_uc"; var=v, scope="SETGLOBAL")))   # L197 replaces it
        end
        # a table made by hand that does not say which of the two: an error, never a guess
        @test_throws ArgumentError var_uc(uctime!(mk("demo12_uc"; var="NO")))
        @test_throws ArgumentError var_uc(uctime!(mk("demo12_uc"; var="yes")))
        @test var_uc(uctime!(mk("demo12_uc"; var="YES")))
        # UC_UCN data alone does the same
        @test var_uc(mk("demo12_ucn"))
        @test !var_uc(mk("demo12_ucn"; var="NO", scope="SET"))
        # the CARD is the data's (the test set below has the case where the interpolation empties UC_UCN); a
        # state without the note (from a later GAMS dump) is read as it is, and no data leaves no note
        @test !var_uc(note_uc_card!(mk("demo12_uc")))
        # a stepped run: YES, or GAMS's abort with a scoped value (solve.stp L14)
        @test var_uc(mk("demo12_uc"; TIMESTEP="20"))
        @test var_uc(mk("demo12_uc"; var="NO", scope="SETGLOBAL", TIMESTEP="20"))
        @test_throws ArgumentError var_uc(mk("demo12_uc"; var="NO", scope="SET", TIMESTEP="20"))
        @test uc_includes(mk("demo12_uc"; var="YES")) == (("E", nothing),)
        @test uc_includes(mk("demo12_uc")) == (("E", "FX"), ("G", "LO"), ("L", "UP"))
    end

    # UC_UCN with nothing but an interpolation option at year 0: eqmain.mod L197 counts the record when GAMS
    # compiles, fillparm.gms L54 resets it to MIN(0,option) when it runs. The records left are those of GAMS
    # 54.6.1 (small programs that include fillparm.gms and filparam.gms as preppm.mod L174-175 do).
    @testset "CARD(UC_UCN) before the interpolation, option $opt" for (opt, left) in ((3.0, 0), (1.0, 0), (5.0, 0), (2007.0, 0), (-1.0, 1))
        tm = TimesModel(joinpath(FIXTURES, "demo12_uc_input"); switches=filter(p -> p.first != "VAR_UC", fx("demo12_uc")["switches"]))
        key = ("UC_RNW-PP_LOW", "LHS", "REG1", "0", "AU_NUC_MaxCAP")
        gput!(tm, "UC_UCN", Dict(key => opt))
        foreach(s -> s[3](tm), filter(s -> s[1] in ("input", "init"), PRESOLVE_STEPS))
        @test length(gparam(tm, "UC_UCN").keys) == left
        @test var_uc(tm)
        # the gate's chain from the input dump carries the state into the next checkpoint's TimesModel so
        nt = TimesModel(joinpath(FIXTURES, "demo12_uc_ppm"); switches=tm.switches)
        merge!(nt.data.sets, tm.data.sets); merge!(nt.data.params, tm.data.params)
        @test var_uc(qa_carry!(nt, tm))
        # without the note the state is read (a chain that starts from a dump made after the interpolation; U50)
        delete!(nt.switches, TIMES.UC_CARD)
        @test var_uc(nt) == (left > 0)
    end
    # UC_TIME keeps its record at year 0: filparam.gms resets no option
    @testset "CARD(UC_TIME) after the interpolation, option $opt" for opt in (3.0, -13.0)
        tm = TimesModel(joinpath(FIXTURES, "demo12_uc_input"); switches=filter(p -> p.first != "VAR_UC", fx("demo12_uc")["switches"]))
        gput!(tm, "UC_TIME", Dict(("AU_NUC_MaxCAP", "REG1", "0") => opt))
        foreach(s -> s[3](tm), filter(s -> s[1] in ("input", "init"), PRESOLVE_STEPS))
        @test gparam(tm, "UC_TIME").keys == [("AU_NUC_MaxCAP", "REG1", "0")]
        @test var_uc(tm)
    end

    # M1.5 change 18 replaces run_switches by a table of the compiled controls: this must hold there too
    @testset "the form of the run file's line: $line" for (line, slack, slack_data, any) in
            (("* nothing", false, true, false), ("\$SET VAR_UC YES", true, true, true), ("\$SETGLOBAL VAR_UC YES", true, true, true),
             ("\$SET VAR_UC NO", false, false, false), ("\$SETGLOBAL VAR_UC NO", false, true, false),
             ("\$SET VAR_UC yes", false, false, true), ("\$SETGLOBAL VAR_UC yes", false, true, true),
             ("\$SET VAR_UC 'YES'", true, true, true), ("\$SETLOCAL VAR_UC YES", false, true, false),
             ("\$SET VAR_UC NO\n\$SETGLOBAL VAR_UC YES", false, false, false),
             ("\$SETGLOBAL VAR_UC YES\n\$SET VAR_UC NO", false, false, false))
        sw = mktempdir() do dir
            path = joinpath(dir, "case.run")
            write(path, line * "\n")
            run_switches(path)
        end
        plain, data = mk("demo12_uc"), mk("demo12_uc")
        gput!(data, "UC_TIME", Dict(("AU_NUC_MaxCAP", "REG1", "2015") => 1.0))
        merge!(plain.switches, sw); merge!(data.switches, sw)
        @test var_uc(plain) == slack && var_uc_anycase(plain) == any
        @test var_uc(data) == slack_data
        # stages.stc L20-21: YES, or the abort with a scoped value
        if get(sw, VAR_UC_SCOPE, "") == "SET" && !slack
            @test_throws ArgumentError var_uc_stages!(plain)
        else
            @test var_uc(var_uc_stages!(plain))
        end
    end

    # The typed rows the slack form `s` gives by the rule above: name => (lo, hi, coefficients)
    function typed_from_slack(s)
        coefs = Dict{String,Dict{String,Float64}}()
        for ((i, j), v) in s.coefs
            get!(() -> Dict{String,Float64}(), coefs, i)[j] = v
        end
        out = Dict{String,Tuple{Float64,Float64,Dict{String,Float64}}}()
        for (name, row) in s.rows
            (startswith(name, "EQE_UC") && !startswith(name, "EQE_UCRTP")) || continue
            c = coefs[name]
            slack = only(j for j in keys(c) if startswith(j, "VAR_UC") && c[j] == -1.0 && is_own_slack(name, j))
            body = Dict(j => v for (j, v) in c if j != slack)
            isempty(body) && continue                                   # no variable but the slack: no typed row (G5)
            col = s.cols[slack]
            tail = name[5:end]                                          # UC...(...)
            if col.lb == col.ub
                out["EQE_" * tail] = (row.hi + col.lb, row.hi + col.lb, body)
            else
                isfinite(col.lb) && (out["EQG_" * tail] = (row.hi + col.lb, Inf, body))
                isfinite(col.ub) && (out["EQL_" * tail] = (-Inf, row.hi + col.ub, body))
            end
        end
        return out
    end
    # the slack of a row holds the row's own constraint name (a nested one holds another's)
    is_own_slack(row, col) = any(==(ucname(row)), split(col[findfirst('(', col)+1:end-1], ","))
    function ucname(row)
        k = split(row[findfirst('(', row)+1:end-1], ",")
        return startswith(row, r"EQE_UC(T|TS|SU|SUS)?\(") ? k[1] : startswith(row, "EQE_UCR(") ? k[2] : k[3]
    end

    @testset "the typed rows of $prefix" for (prefix, var) in
            (("demo12_ucv", nothing), ("demo12_ucattr", nothing), ("demo12_ucann", nothing), ("demo12_uconl", nothing),
             ("demo12_ucdyn", "NO"), ("demo12_ucn", "yes"))
        s = (tm = mk(prefix; var="YES"); generate!(tm); canonical_from_jump(tm.model))
        tm = mk(prefix; var, scope=var === nothing ? nothing : "SET")
        for name in ("UC_RHSRT",)                     # the dump is the slack form's: bnd_ucv.mod L35 put an INF beside each 'N'
            vals = gparam(tm, name).values
            any(isinf, values(vals)) && gput!(tm, name, filter(kv -> isfinite(kv[2]), vals))
        end
        generate!(tm)
        t = canonical_from_jump(tm.model)
        expected = typed_from_slack(s)
        typed = Dict(k => r for (k, r) in t.rows if startswith(k, r"EQ[EGL]_UC") && !startswith(k, "EQE_UCRTP"))
        @test !isempty(expected)
        @test setdiff(keys(typed), keys(expected)) == Set{String}()
        @test setdiff(keys(expected), keys(typed)) == Set{String}()
        coefs = Dict(k => Dict{String,Float64}() for k in keys(typed))
        for ((i, j), v) in t.coefs
            haskey(coefs, i) && (coefs[i][j] = v)
        end
        for (k, (lo, hi, body)) in expected
            haskey(typed, k) || continue
            @test isapprox(typed[k].lo, lo; rtol=1e-12) && isapprox(typed[k].hi, hi; rtol=1e-12)
            @test coefs[k] == body
        end
        # the rest of the model is the same, and no slack is left but a nested constraint's
        rest(c) = Dict(k => r for (k, r) in c.rows if !(startswith(k, r"EQ[EGL]_UC") && !startswith(k, "EQE_UCRTP")))
        @test rest(s) == rest(t)
        left = [k for k in keys(t.cols) if startswith(k, "VAR_UC")]
        @test prefix == "demo12_ucn" ? !isempty(left) && all(contains("GASCAP"), left) : isempty(left)
    end

    @testset "the maps and the right-hand sides: LO with UP, EPS, N (eqmain.mod L207-226)" begin
        tm = mk("demo12_uc")
        rhsrt = Dict(k => gparam(tm, "UC_RHSRT").values[k] for k in gparam(tm, "UC_RHSRT").keys)
        key(y, b) = ("REG1", "AU_NUC_MaxCAP", y, b)
        rhsrt[key("2015", "LO")] = 3.0                # LO and UP on one key: two rows
        rhsrt[key("2020", "N")] = 7.0                 # N: no row
        delete!(rhsrt, key("2020", "UP"))
        gput!(tm, "UC_RHSRT", rhsrt)
        m = uc_setup(tm).rhsmap
        @test ("REG1", "2015", "AU_NUC_MaxCAP", "SEVERAL", "ANNUAL", "LO") in m
        @test ("REG1", "2015", "AU_NUC_MaxCAP", "SEVERAL", "ANNUAL", "UP") in m
        @test !any(k -> k[1:3] == ("REG1", "2020", "AU_NUC_MaxCAP"), m)
        eq_uc!(tm)
        c = canonical_from_jump(tm.model)
        # row names are matched without regard to case, as labels are in GAMS
        rows = Dict(uppercase(k) => r for (k, r) in c.rows)
        @test rows["EQG_UCRT(REG1,2015,AU_NUC_MAXCAP)"].lo == 3.0
        @test haskey(rows, "EQL_UCRT(REG1,2015,AU_NUC_MAXCAP)")
        @test !any(contains("REG1,2020,AU_NUC_MAXCAP"), keys(rows))
    end

    @testset "the conditions of the typed maps: UC_TS_SUM, UC_R_EACH (eqmain.mod L216-224)" begin
        tm = mk("demo12_uc")
        has(r, n) = any(k -> k[1] == r && k[3] == n, uc_setup(tm).rhsmap)
        # R_UC < UC_TS_SUM: a UC_RHSRT record whose constraint has no UC_TS_SUM in the region is not mapped
        gput!(tm, "UC_RHSRT", Dict(("REG1", "AU_NUC_MaxCAP", "2015", "UP") => 9.0, ("REG2", "AU_NUC_MaxCAP", "2015", "UP") => 9.0))
        gput!(tm, "UC_TS_SUM", Set([("REG2", "AU_NUC_MaxCAP", "ANNUAL")]))
        gput!(tm, "UC_T_EACH", Set((r, n, "2015") for r in ("REG1", "REG2") for n in ("AU_NUC_MaxCAP", "UC_RNW-PP_LOW")))
        gput!(tm, "UC_T_SUCC", Set((r, n, "2015") for r in ("REG1", "REG2") for n in ("AU_NUC_MaxCAP", "UC_RNW-PP_LOW")))
        # UC_R_EACH: a UC_RHSRTS record outside it is not mapped, by UC_TS_EACH (L222-223) or by UC_DS (L224)
        n = "UC_RNW-PP_LOW"
        gput!(tm, "UC_RHSRTS", Dict((r, n, "2015", "WD", "LO") => 0.1 for r in ("REG1", "REG2")))
        gput!(tm, "UC_TS_EACH", Set((r, n, "WD") for r in ("REG1", "REG2")))
        gput!(tm, "UC_DS", Set((r, n, "DAYNITE") for r in ("REG1", "REG2")))
        gput!(tm, "TS_GROUP", Set((r, "DAYNITE", "WD") for r in ("REG1", "REG2")))
        gput!(tm, "UC_R_EACH", Set([("REG1", "AU_NUC_MaxCAP"), ("REG2", "AU_NUC_MaxCAP"), ("REG2", n)]))
        @test Set(uc_setup(tm).rhsmap.keys) ==
              Set([("REG2", "2015", "AU_NUC_MaxCAP", "SEVERAL", "ANNUAL", "UP"), ("REG2", "2015", "AU_NUC_MaxCAP", "DYNAMIC", "ANNUAL", "UP"),
                   ("REG2", "2015", n, "EACH", "WD", "LO"), ("REG2", "2015", n, "SUCC", "WD", "LO"),
                   ("REG2", "2015", n, "DAYNITE", "WD", "LO")])
    end

    # eqmain.mod L207, L209 with L206's UCBD ',BD' and TMP ',LIM': one index more than with VAR_UC YES
    @testset "the dimensions of UC_RHSTMP and RUCTS, VAR_UC $var" for (var, ntmp, nructs) in (("YES", 5, 4), (nothing, 6, 5))
        f = fx("demo12_uc")
        sw = filter(p -> p.first != "VAR_UC", f["switches"])
        var === nothing || (sw["VAR_UC"] = var)
        tm = TimesModel(joinpath(FIXTURES, "demo12_uc_ppm"); reduce=f["reduce"], switches=sw)
        foreach(g -> g(tm), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                             eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!))
        @test gset(tm, "UC_RHSTMP") isa GamsSet{ntmp} && isempty(gset(tm, "UC_RHSTMP"))
        @test gset(tm, "RUCTS") isa GamsSet{nructs} && isempty(gset(tm, "RUCTS"))
        @test gset(tm, "UC_RHSMAP") isa GamsSet{ntmp} && !isempty(gset(tm, "UC_RHSMAP"))
    end

    # The families summed over the regions. The constraints are four of reference/dd/demo12_ucnoslk, put on
    # another demo12 state; the expected rows are those GAMS 54.6.1 exported for that case (CONVERT,
    # as_run), which also follow by hand: gas activity (two processes, vintaged from 2010) with coefficient
    # 1 per period, and with FPD(T) (5 in 2010, 8 in 2020) in the several-period family UC (UC_DT).
    @testset "the typed families UC, UCT and UCTS" begin
        tm = mk("demo12_ucrt")
        regs, gas, slices = ("REG1", "REG2"), ("ELCTEGAS00", "ELCTNGAS01"), ("SD", "SN", "WD", "WN")
        years = [k[1] for k in gset(tm, "MILESTONYR").keys]
        names = ("NS_UC", "NS_UCF", "NS_UCT", "NS_UCTF", "NS_UCTS")
        procs(n) = endswith(n, "F") ? ("MINCOA3",) : gas
        foreach(n -> register_uel!(tm.data, n), names)
        add(name, keys) = gput!(tm, name, union(Set(gset(tm, name).keys), Set(keys)))
        add("UC_N", ((n,) for n in names))
        add("UC_ON", ((r, n) for r in regs for n in names))
        add("UC_R_SUM", ((r, n) for r in regs for n in names))
        add("UC_DT", ((r, n) for r in regs for n in ("NS_UC", "NS_UCF")))
        add("UC_GMAP_P", ((r, n, "ACT", p) for r in regs for n in names for p in procs(n)))
        add("UC_TS_SUM", ((r, n, "ANNUAL") for r in regs for n in names if n != "NS_UCTS"))
        add("UC_TS_EACH", ((r, "NS_UCTS", s) for r in regs for s in ("SN", "WD")))
        add("UC_T_EACH", ((r, n, t) for r in regs for n in ("NS_UCT", "NS_UCTF", "NS_UCTS") for t in years))
        add("UC_T_SUM", [(r, n, t) for r in regs for (n, t) in (("NS_UC", "2010"), ("NS_UC", "2020"), ("NS_UCF", "2010"))])
        gput!(tm, "UC_ACT", Dict((n, "LHS", r, t, p, s) => 1.0 for n in names for r in regs for t in years for p in procs(n)
                                 for s in (p == "MINCOA3" ? ("ANNUAL",) : ("ANNUAL", slices...))))
        gput!(tm, "UC_RHS", Dict(("NS_UC", "LO") => 1.0, ("NS_UC", "UP") => 200000.0, ("NS_UCF", "FX") => 40.0))
        gput!(tm, "UC_RHST", Dict(("NS_UCT", "2010", "LO") => 10.0, ("NS_UCT", "2010", "UP") => 9000.0, ("NS_UCT", "2015", "UP") => 9500.0,
                                  ("NS_UCT", "2020", "N") => 5.0, ("NS_UCTF", "2015", "FX") => 20.0))
        gput!(tm, "UC_RHSTS", Dict(("NS_UCTS", "2010", "SN", "UP") => 4000.0, ("NS_UCTS", "2010", "WD", "LO") => 1.0,
                                   ("NS_UCTS", "2010", "WD", "UP") => 5000.0, ("NS_UCTS", "2015", "WD", "N") => 2.0))
        eq_uc!(tm)
        c = canonical_from_jump(tm.model)
        # the vintages of the gas plants in a period
        vint(p, t) = p == "ELCTEGAS00" ? (t,) : t == "2010" ? ("2010",) : t == "2015" ? ("2010", "2015") : ("2010", "2015", "2020")
        act(t, k, ss) = Dict("VAR_ACT($r,$v,$t,$p,$s)" => k for r in regs for p in gas for v in vint(p, t) for s in ss)
        uc = merge(act("2010", 5.0, slices), act("2020", 8.0, slices))
        expected = Dict(
            "EQE_UC(NS_UCF)" => (40.0, 40.0, Dict("VAR_ACT(REG1,2010,2010,MINCOA3,ANNUAL)" => 5.0)),
            "EQG_UC(NS_UC)" => (1.0, Inf, uc), "EQL_UC(NS_UC)" => (-Inf, 200000.0, uc),
            "EQE_UCT(NS_UCTF,2015)" => (20.0, 20.0, Dict("VAR_ACT(REG1,2015,2015,MINCOA3,ANNUAL)" => 1.0)),
            "EQG_UCT(NS_UCT,2010)" => (10.0, Inf, act("2010", 1.0, slices)),
            "EQL_UCT(NS_UCT,2010)" => (-Inf, 9000.0, act("2010", 1.0, slices)),
            "EQL_UCT(NS_UCT,2015)" => (-Inf, 9500.0, act("2015", 1.0, slices)),
            "EQG_UCTS(NS_UCTS,2010,WD)" => (1.0, Inf, act("2010", 1.0, ("WD",))),
            "EQL_UCTS(NS_UCTS,2010,SN)" => (-Inf, 4000.0, act("2010", 1.0, ("SN",))),
            "EQL_UCTS(NS_UCTS,2010,WD)" => (-Inf, 5000.0, act("2010", 1.0, ("WD",))))
        mine = Dict(k => (r.lo, r.hi, Dict(j => v for ((i, j), v) in c.coefs if i == k)) for (k, r) in c.rows if occursin(r"^EQ[EGL]_UC(T|TS)?\(", k))
        @test mine == expected
    end

    @testset "an infinite right-hand side (G133)" begin
        # the table of GAMS 54.6.1: (=E=, =G=, =L=) for a row with a variable (an EPS coefficient counts as
        # one) and for a row with none (no term, terms that cancel, or a constant alone)
        stop, free, none = :stop, :free, :none
        for (b, withvar, without) in ((Inf, (stop, stop, free), (stop, stop, none)), (-Inf, (stop, free, stop), (none, none, none)))
            for (form, results) in ((:var, withvar), (:eps, withvar), (:empty, without), (:cancel, without), (:constant, without)),
                (eq, result) in zip(("E", "G", "L"), results)
                tm = mk("demo12_uc")
                x = ("VAR_CAP", "REG1", "2015", "ELCTNGAS01")
                lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(b)
                form == :var && addterm!(lhs, GNum(1.0), tm, x...)
                form == :eps && addterm!(lhs, GEPS, tm, x...)
                form == :cancel && (addterm!(lhs, GNum(1.0), tm, x...); addterm!(lhs, GNum(-1.0), tm, x...))
                form == :constant && (lhs.constant = 3.0)
                row() = uc_row!(tm, "EQ$(eq)_UCRT", ("REG1", "2015", "AU_NUC_MaxCAP"), eq, lhs, rhs)
                if result == stop
                    @test_throws ArgumentError row()
                else
                    con = row()
                    @test (con === nothing) == (result == none)
                    result == free && @test only(values(canonical_from_jump(tm.model).rows)) |> r -> r.lo == -Inf && r.hi == Inf
                end
            end
        end
        # +INF and -INF add to 0, and the UC_TIME sum over the regions comes before the right-hand side (GAMS 54.6.1,
        # small programs with FPD 5): right-hand side of an EQL_UCT row, UC_TIME of REG1 and of REG2 => the result
        for (v, t1, t2, hi) in ((Inf, -Inf, 0.0, 0.0), (-Inf, Inf, 0.0, 0.0), (Inf, -Inf, 2.0, 0.0), (Inf, 2.0, -Inf, 0.0), (-Inf, 2.0, Inf, 0.0),
                                (7.0, Inf, -Inf, 7.0), (7.0, -Inf, Inf, 7.0), (Inf, Inf, -Inf, Inf), (7.0, 1.0, 2.0, 22.0))
            tm = mk("demo12_uc"; var="NO", scope="SET")
            n = "AU_NUC_MaxCAP"
            gput!(tm, "UC_RHSRT", Dict{NTuple{4,String},Float64}()); gput!(tm, "UC_RHSRTS", Dict{NTuple{5,String},Float64}())
            gput!(tm, "UC_R_SUM", Set((r, n) for r in ("REG1", "REG2")))
            gput!(tm, "UC_TS_SUM", Set((r, n, "ANNUAL") for r in ("REG1", "REG2")))
            gput!(tm, "UC_T_EACH", Set((r, n, "2015") for r in ("REG1", "REG2")))
            gput!(tm, "UC_RHST", Dict((n, "2015", "UP") => v))
            gput!(tm, "UC_TIME", Dict((n, r, "2015") => t for (r, t) in (("REG1", t1), ("REG2", t2)) if t != 0))
            eq_uc!(tm)
            @test only(r.hi for (k, r) in canonical_from_jump(tm.model).rows if startswith(k, "EQL_UCT(")) == hi
        end
        # the same through the data: no term is left in the row when the constraint has no capacity term
        for (b, eq, v) in (("UP", "EQL", -Inf), ("FX", "EQE", -Inf), ("LO", "EQG", -Inf), ("UP", "EQL", Inf))
            tm = mk("demo12_uc")
            gput!(tm, "UC_CAP", filter(kv -> kv[1][1] != "AU_NUC_MaxCAP", gparam(tm, "UC_CAP").values))
            gput!(tm, "UC_RHSRT", Dict(("REG1", "AU_NUC_MaxCAP", "2015", b) => v))
            eq_uc!(tm)
            @test !any(startswith("$(eq)_UCRT("), keys(canonical_from_jump(tm.model).rows))
        end
        rhs_inf(b, v) = (tm = mk("demo12_uc"); gput!(tm, "UC_RHSRT", Dict(("REG1", "AU_NUC_MaxCAP", "2015", b) => v)); eq_uc!(tm); tm)
        for (b, v, eq) in (("UP", Inf, "EQL"), ("LO", -Inf, "EQG"))
            c = canonical_from_jump(rhs_inf(b, v).model)
            row = only(r for (k, r) in c.rows if startswith(k, "$(eq)_UCRT("))    # GAMS's =N=: a free row
            @test row.lo == -Inf && row.hi == Inf
        end
        for (b, v) in (("LO", Inf), ("UP", -Inf), ("FX", Inf))
            @test_throws ArgumentError rhs_inf(b, v)
        end
    end

    @testset "UC_GMAP_U: the one test blind to case (pp_qack.mod L53)" begin
        for (v, n) in (("YES", 3), ("yes", 3), ("NO", 0))
            tm = mk("demo12_ucn"; var=v, scope="SET")
            nested = pp_qack_data!(tm) === nothing ? 0 : length(gset_opt(tm.data, "UC_GMAP_U", 3))
            @test (nested > 0) == (n > 0)
        end
    end
end
