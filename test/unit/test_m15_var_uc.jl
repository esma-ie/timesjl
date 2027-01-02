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
             eqobsalv_prep!, eqmain_prep!, uc_row!, addterm!, GNum, register_uel!, run_model, times_demo_dir, LICENCE_LEVEL,
             BoundTable, bnd_ucw!, bnd_data!, dynslite_bounds_data!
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

    @testset "the value of VAR_UC (eqmain.mod L197, initmty.mod L446-448; G132)" begin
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
        # a stepped run: YES, or GAMS's abort (solve.stp L14). A table with the scope holds the value GAMS has at
        # maindrv.mod, after initmty.mod L447: a global that is not YES there was set after it, and only L197 replaces it
        @test var_uc(mk("demo12_uc"; TIMESTEP="20"))
        for (var, scope, what) in (("NO", "SET", "VAR_UC is NO, set by the run file's own \$SET"), ("NO", "SETGLOBAL", "VAR_UC is NO, a global"),
                                   (nothing, "UNSET", "VAR_UC is not set"))
            @test_throws what var_uc(mk("demo12_uc"; var, scope, TIMESTEP="20"))
            @test_throws "solve.stp L14" var_uc(mk("demo12_uc"; var, scope, TIMESTEP="20"))
            scope == "SET" || @test var_uc(uctime!(mk("demo12_uc"; var, scope, TIMESTEP="20")))
        end
        @test_throws "solve.stp L14" var_uc(uctime!(mk("demo12_uc"; var="NO", scope="SET", TIMESTEP="20")))
        @test_throws "needs VAR_UC_SCOPE" var_uc(mk("demo12_uc"; var="NO", TIMESTEP="20"))      # by hand, no scope
        # licence level 2 (initmty.mod L448); a table without the level, or with another, is a full licence (K3)
        lv(level; kw...) = (tm = mk("demo12_uc"; kw...); tm.switches[LICENCE_LEVEL] = level; tm)
        for (var, scope, slack) in ((nothing, nothing, true), ("NO", "SETGLOBAL", false), ("yes", "SETGLOBAL", false), ("YES", "SETGLOBAL", true),
                                    (nothing, "UNSET", false), ("YES", "SET", true), ("NO", "SET", false), ("yes", "SET", false))
            @test var_uc(lv("2"; var, scope)) == slack
            @test var_uc(lv("1"; var, scope)) == var_uc(lv("0"; var, scope)) == var_uc(mk("demo12_uc"; var, scope)) == (var == "YES")
            @test var_uc(uctime!(lv("2"; var, scope))) == (slack || scope != "SET")          # L197
        end
        @test_throws ArgumentError var_uc(lv("2"; var="NO"))                            # no scope
        @test_throws ArgumentError var_uc(lv("2"; var="NO", scope="SET", TIMESTEP="20"))  # solve.stp L14
        @test_throws ArgumentError var_uc(lv("2"; var="NO", scope="SETGLOBAL", TIMESTEP="20"))
        # stages.stc L20 with a table made by hand without the scope: read as a $SETGLOBAL
        @test var_uc(var_uc_stages!(mk("demo12_uc"; var="NO")))
        @test var_uc_stages!(mk("demo12_uc"; scope="UNSET")).switches[VAR_UC_SCOPE] == "SETGLOBAL"     # L20 has set it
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

    # a run file of these lines alone, without initmty.mod (the test set after this one has the places)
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

    # The place of the line: before or after the run file's `$BATINCLUDE initmty.mod`, whose L447 and L448 set the global
    # YES in a stepped run and at licence level 2. `want` is GAMS 54.6.1's result on small programs with initmty.mod L445-448,
    # maindrv.mod L33-38, stages.stc L20-21, eqmain.mod L197, L206 and solve.stp L9-16 in their places: for each run in
    # the order of `kinds`, without and with UC_TIME data: S the slack form, n a NO, y a yes, - not set, X GAMS stops.
    @testset "the place of the line (initmty.mod L447-448; G132)" begin
        demo = times_demo_dir()
        text = replace(read(joinpath(demo, "demo12.run"), String), "\r\n" => "\n")
        own = only(eachmatch(r"^\$ +SET VAR_UC .*\n"m, text)).match
        init = "\$BATINCLUDE initmty.mod\n"
        incs = ("i_set.inc" => "\$SET VAR_UC NO\n", "i_global.inc" => "\$SETGLOBAL VAR_UC NO\n", "i_drop.inc" => "\$DROP VAR_UC\n")
        # lines before and after initmty.mod, the licence level; a stochastic run
        step = "\$SET TIMESTEP 20\n"
        kinds = (("", "", 0, false), ("", "", 2, false), (step, "", 0, false), ("", step, 0, false), ("\$SET STAGES YES\n", "", 0, true))
        plain, data = mk("demo12_uc"), mk("demo12_uc")
        gput!(data, "UC_TIME", Dict(("AU_NUC_MaxCAP", "REG1", "2015") => 1.0))
        function form(tm, sw, stochastic)
            empty!(tm.switches)
            merge!(tm.switches, sw)
            try
                stochastic && var_uc_stages!(tm)
                v = var_uc_value(tm)
                # the table carried into another state gives the same again
                again = var_uc_value(TimesModel(tm.data; switches=tm.switches))
                v == again || return "?"
                return v === nothing ? "-" : Dict("YES" => "S", "yes" => "y", "NO" => "n")[v]
            catch e
                e isa ArgumentError && occursin(stochastic ? "stages.stc L21" : "solve.stp L14", e.msg) || rethrow()
                return "X"
            end
        end
        for (before, after, want) in
                (("", "", "-S SS SS XS SS"),
                 ("\$SET VAR_UC NO", "", "nn nn XX XX XX"), ("", "\$SET VAR_UC NO", "nn nn XX XX XX"),
                 ("\$SETGLOBAL VAR_UC NO", "", "nS SS SS XS SS"), ("", "\$SETGLOBAL VAR_UC NO", "nS nS XS XS SS"),
                 ("\$SETLOCAL VAR_UC NO", "", "-S SS SS XS SS"), ("", "\$SETLOCAL VAR_UC NO", "-S SS SS XS SS"),
                 ("", "\$SET VAR_UC yes", "yy yy XX XX XX"), ("", "\$SETGLOBAL VAR_UC yes", "yS yS XS XS SS"),
                 ("\$SETGLOBAL VAR_UC yes", "", "yS SS SS XS SS"),
                 ("\$SET VAR_UC YES", "", "SS SS SS SS SS"), ("", "\$SETGLOBAL VAR_UC YES", "SS SS SS SS SS"),
                 ("\$IF NOT SET VAR_UC \$SET VAR_UC NO", "", "nn nn XX XX XX"), ("", "\$IF NOT SET VAR_UC \$SET VAR_UC NO", "nn SS SS XX XX"),
                 ("", "\$IF NOT SET VAR_UC \$SETGLOBAL VAR_UC NO", "nS SS SS XS SS"),
                 ("\$INCLUDE i_set.inc", "", "-S SS SS XS SS"), ("", "\$INCLUDE i_global.inc", "nS nS XS XS SS"),
                 ("\$INCLUDE i_global.inc", "", "nS SS SS XS SS"), ("\$SET VAR_UC NO", "\$INCLUDE i_drop.inc", "nn nn XX XX XX"),
                 ("\$SET VAR_UC NO", "\$DROP VAR_UC", "-S SS SS XS SS"), ("\$SET VAR_UC NO", "\$DROPGLOBAL VAR_UC", "nn nn XX XX XX"),
                 ("", "\$DROPGLOBAL VAR_UC", "-S -S XS XS SS"), ("\$SETGLOBAL VAR_UC NO", "\$DROPGLOBAL VAR_UC", "-S -S XS XS SS"),
                 ("", "\$SETGLOBAL VAR_UC NO\n\$DROPGLOBAL VAR_UC", "-S -S XS XS SS"),
                 ("\$SETGLOBAL VAR_UC NO", "\$SET VAR_UC YES", "SS SS SS SS SS"))
            got = map(kinds) do (b, a, level, stochastic)
                sw = mktempdir() do dir
                    foreach(((n, s),) -> write(joinpath(dir, n), s), incs)
                    path = joinpath(dir, "case.run")
                    write(path, replace(text, own => "$b$before\n", init => "$init$a$after\n"))
                    run_switches(path; dirs=[demo], licence_level=level)
                end
                form(plain, sw, stochastic) * form(data, sw, stochastic)
            end
            @test (before, after, join(got, " ")) == (before, after, want)
        end
        # a control of the run that has the name of the table's own entry changes nothing
        sw = mktempdir() do dir
            path = joinpath(dir, "case.run")
            write(path, replace(text, own => "\$SET VAR_UC_SCOPE SET\n\$SETGLOBAL VAR_UC NO\n"))
            run_switches(path; dirs=[demo])
        end
        @test sw["VAR_UC"] == "NO" && sw[VAR_UC_SCOPE] == "SETGLOBAL"
    end

    # initmty.mod L448 through `run_model`: demo12_ucnoslk.run with each line in the place of its VAR_UC line, at
    # licence level 0 and 2. The slack LP is the one of `$SET VAR_UC YES`, the typed LP the one of the file as it is.
    @testset "the licence level of run_model (initmty.mod L448)" begin
        crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_ucnoslk")
        text = read(joinpath(crafted, "demo12_ucnoslk.run"), String)
        mark = "* VAR_UC is not set: the user constraints have no slack variables\n"
        @test occursin(mark, text)
        init = "\$BATINCLUDE initmty.mod\n"
        @test count(init, text) == 1
        run(line, level, late="") = mktempdir() do dir
            path = joinpath(dir, "case.run")
            write(path, replace(text, mark => line * "\n", init => init * late * "\n"))
            run_model(path; dd=[times_demo_dir(), crafted], out=joinpath(dir, "out"), solve=false, licence_level=level, verbose=false)
        end
        function lp(line, level, late="")
            r = run(line, level, late)
            c = canonical_from_jump(r.model.model)
            bounds(d, f) = Dict(k => f(x) for (k, x) in d)
            return (; r.model, rows=bounds(c.rows, x -> (x.lo, x.hi)), cols=bounds(c.cols, x -> (x.lb, x.ub)), c.coefs)
        end
        same(a, b) = a.rows == b.rows && a.cols == b.cols && a.coefs == b.coefs
        slack, typed = lp("\$SET VAR_UC YES", 0), lp("* nothing", 0)
        slacks(x) = count(startswith("VAR_UC"), keys(x.cols))
        differ = !same(slack, typed)
        @test differ && slacks(slack) > 0 && slacks(typed) == 0
        @test any(startswith("EQL_UC"), keys(typed.rows)) && !any(startswith("EQL_UC"), keys(slack.rows))
        @test !haskey(typed.model.switches, LICENCE_LEVEL)
        for (line, late, level, form) in (("* nothing", "", 2, slack), ("\$SET VAR_UC NO", "", 0, typed), ("\$SET VAR_UC NO", "", 2, typed),
                                          ("\$SETGLOBAL VAR_UC NO", "", 0, typed), ("\$SETGLOBAL VAR_UC NO", "", 2, slack),
                                          ("* nothing", "\$SETGLOBAL VAR_UC NO", 2, typed),
                                          ("* nothing", "\$SETGLOBAL VAR_UC NO\n\$DROPGLOBAL VAR_UC", 2, typed))
            x = lp(line, level, late)
            equal = same(x, form)                                     # named, so that a failure does not print the models
            @test equal
            @test var_uc(x.model) == (form === slack)
            # the level goes along when the state is carried into another TimesModel, as along the gate's chain
            @test var_uc(TimesModel(x.model.data; switches=x.model.switches)) == (form === slack)
        end
        # a stepped run (initmty.mod L447): a global before initmty.mod becomes YES; one after it, and a $SET, stop. The DD
        # reader compiles solve.stp L14 as GAMS does and stops there; `var_uc_value` stops a table of `run_switches` (above)
        step = "\$SET TIMESTEP 20"
        r = run("$step\n\$SETGLOBAL VAR_UC NO", 0)
        @test r.status === :stepped && var_uc(r.model)
        for (line, late) in ((step, "\$SETGLOBAL VAR_UC NO"), ("$step\n\$SET VAR_UC NO", ""), (step, "\$SETGLOBAL VAR_UC NO\n\$DROPGLOBAL VAR_UC"))
            @test_throws "solve.stp:14: \$ABORT Invalid VAR_UC setting" run(line, 0, late)
        end
        # a TIMESTEP or a $DROPGLOBAL of the source's YES that comes too late for initmty.mod is refused before that (change 18)
        for (line, late) in (("* nothing", step), (step, "\$DROPGLOBAL VAR_UC"))
            r = try
                run(line, 0, late)
            catch e
                e
            end
            @test r isa TIMES.UnportedError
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

    # eqmain.mod L216-225, one record per condition: without the condition its record would be in the map
    @testset "the conditions of the typed maps: REG, T, BD, UC_T_EACH, UC_T_SUCC (eqmain.mod L216-224)" begin
        tm = mk("demo12_uc")
        n, m, r, x = "AU_NUC_MaxCAP", "UC_RNW-PP_LOW", "REG1", "IMPEXP"      # IMPEXP is in ALL_REG and not in REG, 2012 no T
        gput!(tm, "UC_TS_SUM", Set([(r, n, "ANNUAL"), (x, n, "ANNUAL")]))
        gput!(tm, "UC_R_EACH", Set([(r, m), (x, m)]))
        gput!(tm, "UC_TS_EACH", Set([(r, m, "WD"), (x, m, "WD")]))
        gput!(tm, "UC_DS", Set([(r, m, "DAYNITE"), (x, m, "DAYNITE")]))
        gput!(tm, "TS_GROUP", Set([(r, "DAYNITE", "WD"), (x, "DAYNITE", "WD")]))
        gput!(tm, "UC_T_EACH", Set((q, k, t) for k in (n, m) for (q, t) in ((r, "2015"), (x, "2015"), (r, "2012"))))
        gput!(tm, "UC_T_SUCC", Set((q, k, t) for k in (n, m) for (q, t) in ((r, "2030"), (x, "2015"), (r, "2012"))))
        recs = ((r, "2015"), (r, "2030"), (r, "2020"), (x, "2015"), (r, "2012"))   # 2020: in neither UC_T set
        gput!(tm, "UC_RHSRT", merge(Dict((q, n, t, "UP") => 9.0 for (q, t) in recs), Dict((r, n, "2015", "N") => 9.0)))
        gput!(tm, "UC_RHSRTS", merge(Dict((q, m, t, "WD", "LO") => 9.0 for (q, t) in recs), Dict((r, m, "2015", "WD", "N") => 9.0)))
        @test Set(uc_setup(tm).rhsmap.keys) ==
              Set([(r, "2015", n, "SEVERAL", "ANNUAL", "UP"), (r, "2030", n, "DYNAMIC", "ANNUAL", "UP"),
                   (r, "2015", m, "EACH", "WD", "LO"), (r, "2015", m, "DAYNITE", "WD", "LO"), (r, "2030", m, "SUCC", "WD", "LO")])
    end

    # bndmain.mod L69 and dynslite.vda L126: nothing of the slack variables' bounds without VAR_UC YES
    @testset "the bounds of the slack variables only with VAR_UC YES, here $var" for (var, slack) in (("YES", true), (nothing, false))
        tm = mk("demo12_uc"; var)
        @test isempty(bnd_ucw!(BoundTable(), tm).recs) == !slack
        # bnd_ucv.mod L35: an INF beside an 'N' with no 'UP'
        gput!(tm, "UC_RHSRT", Dict(("REG1", "AU_NUC_MaxCAP", "2015", "N") => 1.0))
        bnd_data!(tm)
        @test haskey(gparam(tm, "UC_RHSRT").values, ("REG1", "AU_NUC_MaxCAP", "2015", "UP")) == slack
        # dynslite.vda L126: the rows of a timeslice that is off in a period; UC_RHSMAP has one index more in the typed form
        tm = mk("demo12_tsoff"; var)
        (r, t, s) = first(sort!(collect(keys(gparam(tm, "NORTS").values))))
        k = (r, t, "AU_NUC_MaxCAP", "EACH", s)
        gput!(tm, "UC_RHSMAP", slack ? Set([k]) : Set([(k..., "UP")]))
        dynslite_bounds_data!(tm)
        @test isempty(gset(tm, "UC_RHSMAP").keys) == slack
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

    # The UC_TIME term of every typed family, equserco.mod L117-118 (v4.9.8):
    #
    #   $IF NOT %8==1 +SUM((%7V(T))$UC_TIME(UC_N,R,T), %5 UC_TIME(UC_N,R,T)*FPD(T)))
    #   $IF %8==1     +SUM((%7V(T))$UC_TIME(UC_N,R,T), UC_TIME(UC_N,R,T)*(LEAD(T)$UC_DYNDIR(R,UC_N,'RHS')+LAGT(T)$(NOT UC_DYNDIR(R,UC_N,'RHS'))))
    #
    # Made by hand, no GAMS run behind it. In 2020 FPD is 8, LEAD 5 and LAGT 10, and FPD is 5 in 2010. UC_TIME in 2020 is
    # 2 in REG1 and 3 in REG2; the two families of several periods (2010 and 2020) have 1 in 2010 and, outside their
    # periods, 1000 in 2015, all in REG1. Each row has LO 50 and UP 100: `time` is what the term adds to both.
    @testset "the UC_TIME term of the typed families" begin
        cases = (   # constraint, tail of the row's name, time
            ("TM_UC", "UC(TM_UC)", 45.0),                                # 1*5 + 2*8 + 3*8
            ("TM_UCR", "UCR(REG1,TM_UCR)", 21.0),                        # 1*5 + 2*8
            ("TM_UCT", "UCT(TM_UCT,2020)", 40.0),                        # 2*8 + 3*8
            ("TM_UCRT", "UCRT(REG1,2020,TM_UCRT)", 16.0),                # 2*8
            ("TM_UCTS", "UCTS(TM_UCTS,2020,SD)", 40.0),
            ("TM_UCRTS", "UCRTS(REG1,2020,TM_UCRTS,SD)", 16.0),
            ("TM_UCRS", "UCRS(REG1,2020,TM_UCRS,DAYNITE,SD)", 16.0),     # UC_TSL with LHS: %5 has UC_SIGN 1
            ("TM_UCRSR", "UCRS(REG1,2020,TM_UCRSR,DAYNITE,SD)", -16.0),  # UC_TSL with RHS: UC_SIGN -1
            ("TM_UCSU", "UCSU(TM_UCSU,2020)", 50.0),                     # LAGT: 2*10 + 3*10
            ("TM_UCSUM", "UCSU(TM_UCSUM,2020)", 40.0),                   # UC_DYNDIR RHS in REG1 alone: 2*5 + 3*10
            ("TM_UCRSU", "UCRSU(REG1,2020,TM_UCRSU)", 20.0),             # 2*10
            ("TM_UCRSUR", "UCRSU(REG1,2020,TM_UCRSUR)", 10.0),           # UC_DYNDIR RHS: 2*5
            ("TM_UCRSUS", "UCRSUS(REG1,2020,TM_UCRSUS,SD)", 20.0),
            ("TM_UCRSUSR", "UCRSUS(REG1,2020,TM_UCRSUSR,SD)", 10.0),
            ("TM_UCSUS", "UCSUS(TM_UCSUS,2020,SD)", 50.0),
            ("TM_UCSUSR", "UCSUS(TM_UCSUSR,2020,SD)", 25.0))             # UC_DYNDIR RHS in both: 2*5 + 3*5
        fam(tail) = tail[1:findfirst('(', tail)-1]
        function rows(names)
            tm = mk("demo12_ucrt"; var="NO", scope="SET")
            @test [gparam(tm, p).values[("2020",)] for p in ("FPD", "LEAD", "LAGT")] == [8.0, 5.0, 10.0]
            p, regs, slices = "ELCTEGAS00", ("REG1", "REG2"), ("SD", "SN", "WD", "WN")      # VAR_ACT of an old plant, by timeslice
            foreach(n -> register_uel!(tm.data, n), names)
            tails = Dict(c[1] => c[2] for c in cases)
            f = Dict(n => fam(tails[n]) for n in names)
            of(fs...) = [n for n in names if f[n] in fs]
            summed = ("UC", "UCT", "UCTS", "UCSU", "UCSUS")                                 # over the regions
            add(name, keys) = gput!(tm, name, union(Set(gset_opt(tm.data, name, length(first(keys))).keys), Set(keys)))
            isempty_or_add(name, keys) = isempty(keys) || add(name, keys)
            add("UC_N", [(n,) for n in names])
            add("UC_ON", [(r, n) for r in regs for n in names])
            add("UC_GMAP_P", [(r, n, "ACT", p) for r in regs for n in names])
            isempty_or_add("UC_R_SUM", [(r, n) for r in regs for n in of(summed...)])
            isempty_or_add("UC_R_EACH", [("REG1", n) for n in names if !(f[n] in summed)])
            isempty_or_add("UC_TS_SUM", [(r, n, "ANNUAL") for r in regs for n in of("UC", "UCR", "UCT", "UCRT", "UCSU", "UCRSU")])
            isempty_or_add("UC_TS_EACH", [(r, n, "SD") for r in regs for n in of("UCTS", "UCRTS", "UCSUS", "UCRSUS")])
            isempty_or_add("UC_T_SUM", [(r, n, t) for r in regs for n in of("UC", "UCR") for t in ("2010", "2020")])
            isempty_or_add("UC_T_EACH", [(r, n, "2020") for r in regs for n in of("UCT", "UCRT", "UCTS", "UCRTS", "UCRS")])
            isempty_or_add("UC_T_SUCC", [(r, n, "2020") for r in regs for n in of("UCSU", "UCRSU", "UCSUS", "UCRSUS")])
            isempty_or_add("UC_DS", [("REG1", n, "DAYNITE") for n in of("UCRS")])
            isempty_or_add("UC_TSL", [("REG1", n, n == "TM_UCRSR" ? "RHS" : "LHS", "DAYNITE") for n in of("UCRS")])
            add("G_UDS", [("SD", "RHS", "SN")])
            isempty_or_add("UC_DYNDIR", [(r, n, "RHS") for n in names for r in regs
                                         if n in ("TM_UCRSUR", "TM_UCRSUSR", "TM_UCSUSR") || (n == "TM_UCSUM" && r == "REG1")])
            gput!(tm, "UC_ACT", Dict((n, side, r, t, p, s) => 1.0 for n in names for side in ("LHS", "RHS") for r in regs
                                     for t in ("2010", "2020") for s in ("ANNUAL", slices...)))
            time = Dict((n, r, "2020") => v for n in names for (r, v) in (("REG1", 2.0), ("REG2", 3.0)))
            for n in of("UC", "UCR")
                time[(n, "REG1", "2010")], time[(n, "REG1", "2015")] = 1.0, 1000.0
            end
            gput!(tm, "UC_TIME", time)
            rhs(fs, key, N) = Dict{NTuple{N,String},Float64}((key(n)..., bd) => v for n in of(fs...) for (bd, v) in (("LO", 50.0), ("UP", 100.0)))
            gput!(tm, "UC_RHS", rhs(("UC",), n -> (n,), 2))
            gput!(tm, "UC_RHSR", rhs(("UCR",), n -> ("REG1", n), 3))
            gput!(tm, "UC_RHST", rhs(("UCT", "UCSU"), n -> (n, "2020"), 3))
            gput!(tm, "UC_RHSRT", rhs(("UCRT", "UCRSU"), n -> ("REG1", n, "2020"), 4))
            gput!(tm, "UC_RHSTS", rhs(("UCTS", "UCSUS"), n -> (n, "2020", "SD"), 4))
            gput!(tm, "UC_RHSRTS", rhs(("UCRTS", "UCRS", "UCRSUS"), n -> ("REG1", n, "2020", "SD"), 5))
            eq_uc!(tm)
            return Dict(k => (r.lo, r.hi) for (k, r) in canonical_from_jump(tm.model).rows)
        end
        expected(cs) = merge((Dict("EQG_$tail" => (50.0 + time, Inf), "EQL_$tail" => (-Inf, 100.0 + time)) for (_, tail, time) in cs)...)
        @test Set(fam(c[2]) for c in cases) ==
              Set(["UC", "UCR", "UCT", "UCRT", "UCTS", "UCRTS", "UCRS", "UCSU", "UCRSU", "UCRSUS", "UCSUS"])    # equcwrap.mod L22-42
        @test rows([c[1] for c in cases]) == expected(cases)
        # a model whose only right-hand sides are UC_RHS, UC_RHSR or UC_RHSTS (the map UC_UTS alone) still has its rows
        @test rows(["TM_UC"]) == expected(cases[1:1])
        @test rows(["TM_UCR"]) == expected(cases[2:2])
        @test rows(["TM_UCTS"]) == expected(cases[5:5])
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
