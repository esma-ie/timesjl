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
             note_uc_card!, var_uc_stages!, run_switches
using TIMES.Reference: canonical_from_jump, family
import TOML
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
        # the CARD is the data's: UC_TIME emptied later (coef_ext.vda L55-57) still counts, a state without the
        # note (from a later GAMS dump) is read as it is
        tm = note_uc_card!(uctime!(mk("demo12_uc")))
        gput!(tm, "UC_TIME", Dict{NTuple{3,String},Float64}())
        @test var_uc(tm)
        tm = uctime!(mk("demo12_uc"))
        gput!(tm, "UC_TIME", Dict{NTuple{3,String},Float64}())
        @test !var_uc(tm)
        # a stepped run: YES, or GAMS's abort with a scoped value (solve.stp L14)
        @test var_uc(mk("demo12_uc"; TIMESTEP="20"))
        @test var_uc(mk("demo12_uc"; var="NO", scope="SETGLOBAL", TIMESTEP="20"))
        @test_throws ArgumentError var_uc(mk("demo12_uc"; var="NO", scope="SET", TIMESTEP="20"))
        @test uc_includes(mk("demo12_uc"; var="YES")) == (("E", nothing),)
        @test uc_includes(mk("demo12_uc")) == (("E", "FX"), ("G", "LO"), ("L", "UP"))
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

    @testset "an infinite right-hand side (G133)" begin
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
