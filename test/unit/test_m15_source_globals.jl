# M1.5 change 26 (1 Jan 2027): the globals with which the TIMES source says that an extension is loaded, or that
# the run is stepped, are in the table of controls (`SOURCE_GLOBALS`, `switch_table`, src/dd/controls.jl), so that
# the refusals see a feature the run brought in without a control of its own: the extension's file loaded by hand,
# the run's control dropped after initmty.mod, or set in a file that includes initmty.mod and ends. And the refusals
# of a STAGES run compare the control as GAMS's `$IFI` does, with a blank at the end (`yes_ifi`); the one of CLI at
# init_ext.vda L129 as its `$IF` does, in capitals alone.
# GAMS: initmty.stc L10; initmty.abs L8; initmty.tm L8; initmty.mod L435-437, L441-447, L461, L466, L470, L486;
# init_ext.vda L129; maindrv.mod L33-36, L40, v4.9.8.
#
# The values of GAMS in the comments were seen in compile-only runs (TIMES v4.9.8 on GAMS 54.6.1, 1 Jan 2027) of the
# same forms of TIMES_Demo's demo12 and the crafted case demo12_stc (CC BY 4.0), logged where maindrv.mod is included.
using Test
using TIMES: run_model, run_switches, times_demo_dir, UnportedError

const C26_STC = normpath(joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_stc"))
const C26_FIXTURES = normpath(joinpath(@__DIR__, "..", "fixtures"))
const C26_DIRS = [times_demo_dir(), C26_STC]
const C26_INITMTY = "\$BATINCLUDE initmty.mod\n"

"""
A run file in a new folder: demo12_stc without its STAGES line (`stc=true`) or demo12, with `pre` before and `post`
after the include of initmty.mod and `late` before the include of maindrv.mod. `own`: the include of initmty.mod is
moved into a file of the run's own, after the lines `own`.
"""
function c26_run(; stc=true, pre="", post="", late="", own=nothing)
    t = replace(read(stc ? joinpath(C26_STC, "demo12_stc.run") : joinpath(times_demo_dir(), "demo12.run"), String), "\r\n" => "\n")
    once(r) = length(collect(eachmatch(r, t))) == 1 || error("not once in the run file: $r")
    if stc
        once(r"^\$ +SET STAGES +YES.*$"m)
        t = replace(t, r"^\$ +SET STAGES +YES.*$"m => "* no STAGES line")
    end
    once(r"^\$BATINCLUDE initmty\.mod\n"m)
    once(r"^\$ BATINCLUDE maindrv\.mod mod"m)
    dir = mktempdir()
    own === nothing || write(joinpath(dir, "own.inc"), own * "\n" * C26_INITMTY)
    t = replace(t, C26_INITMTY => pre * "\n" * (own === nothing ? C26_INITMTY : "\$BATINCLUDE own.inc\n") * post * "\n")
    t = replace(t, "\$ BATINCLUDE maindrv.mod mod" => late * "\n\$ BATINCLUDE maindrv.mod mod")
    run = joinpath(dir, "demo12.run")
    write(run, t)
    return run
end

c26_table(run) = run_switches(run; dirs=C26_DIRS)

"What `run_model` does with the run, without a solve: the message it stops with, or nothing when it generates the model."
function c26_stop(run)
    try
        r = run_model(run; dd=[dirname(run); C26_DIRS], solve=false, verbose=false)
        r.ok && return nothing
        return sprint(showerror, r.error)
    catch e
        e isa UnportedError || rethrow()
        return sprint(showerror, e)
    end
end

const C26_STAGES = "init_ext.vda L133 (STAGES YES)"

@testset "a stochastic run without a STAGES of its own at maindrv.mod is refused" begin
    # in each GAMS has the global STAGES YES of initmty.stc L10 and compiles the stochastic model
    for (name, run) in (
            "STAGES dropped after initmty.mod" => c26_run(; pre="\$SET STAGES YES", late="\$DROP STAGES"),
            "initmty.stc included by hand" => c26_run(; post="\$BATINCLUDE initmty.stc"),
            "initmty.stc through main_ext.mod" => c26_run(; post="\$BATINCLUDE main_ext.mod initmty STC"),
            "STAGES set in a file that ends" => c26_run(; own="\$SET STAGES YES"),
            "SENSIS set in a file that ends" => c26_run(; own="\$SET SENSIS YES"),
            "SENSIS with a blank" => c26_run(; pre="\$SET SENSIS \"YES \""))
        @testset "$name" begin
            @test c26_table(run)["STAGES"] == "YES"
            @test occursin(C26_STAGES, something(c26_stop(run), "the model is generated"))
        end
    end
end

@testset "STAGES: what hides, replaces or drops the source's global" begin
    hand = "\$BATINCLUDE initmty.stc"
    # the run's own $SET hides it, before or after (GAMS: NO); a $SETGLOBAL after it replaces it, one before it does not
    @test c26_table(c26_run(; pre="\$SET STAGES NO", post=hand))["STAGES"] == "NO"
    @test c26_table(c26_run(; post=hand, late="\$SET STAGES NO"))["STAGES"] == "NO"
    @test c26_table(c26_run(; post=hand, late="\$SETGLOBAL STAGES NO"))["STAGES"] == "NO"
    @test c26_table(c26_run(; pre="\$SETGLOBAL STAGES NO", post=hand))["STAGES"] == "YES"
    # $DROP takes only a scoped value: the global stays (G120); $DROPGLOBAL takes it away, which stops the run
    @test c26_table(c26_run(; post=hand, late="\$DROP STAGES"))["STAGES"] == "YES"
    run = c26_run(; post=hand, late="\$DROPGLOBAL STAGES")
    @test !haskey(c26_table(run), "STAGES")
    @test occursin("\$DROPGLOBAL STAGES", something(c26_stop(run), ""))
    # the crafted SENSIS and SPINES forms: GAMS has STAGES YES at the include of maindrv.mod, whose L33-36 come after
    for k in ("SENSIS", "SPINES")
        sw = c26_table(c26_run(; pre="\$SET $k YES"))
        @test sw[k] == "YES" && sw["STAGES"] == "YES"
    end
    # a run in which nothing loads the extension has no STAGES, set or not
    @test !haskey(c26_table(c26_run()), "STAGES")
    @test c26_table(c26_run(; pre="\$SET STAGES NO"))["STAGES"] == "NO"
end

@testset "the other extensions: ABS, SPOINT" begin
    # initmty.abs L8 (the table only: with ABS loaded, run_model stops in the DD reader, at eqlducs.vda)
    for run in (c26_run(; stc=false, pre="\$SET ABS YES", late="\$DROP ABS"), c26_run(; stc=false, post="\$BATINCLUDE initmty.abs"),
                c26_run(; stc=false, post="\$BATINCLUDE main_ext.mod initmty ABS"))
        @test c26_table(run)["ABS"] == "YES"
    end
    @test c26_table(c26_run(; stc=false, pre="\$SET ABS NO", post="\$BATINCLUDE initmty.abs"))["ABS"] == "NO"
    # initmty.tm L8 through main_ext.mod: GAMS has SPOINT 3 and compiles the run
    run = c26_run(; stc=false, post="\$BATINCLUDE main_ext.mod initmty TM")
    @test c26_table(run)["SPOINT"] == "3"
    @test occursin("bounds under SPOINT", something(c26_stop(run), "the model is generated"))
end

@testset "STEPPED (initmty.mod L445-446) without the control it follows from" begin
    # GAMS: STEPPED `-` with FIXBOH not set, `+` with TIMESTEP not set
    run = c26_run(; stc=false, own="\$SET FIXBOH 2010")
    sw = c26_table(run)
    @test sw["STEPPED"] == "-" && !haskey(sw, "FIXBOH")
    @test occursin("bounds under STEPPED", something(c26_stop(run), "the model is generated"))
    sw = c26_table(c26_run(; stc=false, own="\$SET TIMESTEP 20"))
    @test sw["STEPPED"] == "+" && !haskey(sw, "TIMESTEP")
    # with TIMESTEP or FIXBOH in the table STEPPED is left out, as before
    for (k, v) in ("TIMESTEP" => "20", "FIXBOH" => "2010")
        sw = c26_table(c26_run(; stc=false, pre="\$SET $k $v"))
        @test sw[k] == v && !haskey(sw, "STEPPED")
    end
end

@testset "a control YES with a blank (G119)" begin
    # STAGES: `$IFI %STAGES%==YES` (initmty.mod L437, maindrv.mod L33) is true: GAMS compiles the stochastic model. The
    # run's own value, which hides the source's global, is the one in the table
    run = c26_run(; pre="\$SET STAGES \"YES \"")
    @test c26_table(run)["STAGES"] == "YES "
    @test occursin(C26_STAGES, something(c26_stop(run), "the model is generated"))
    # SENSIS, SPINES (initmty.mod L435-436, maindrv.mod L34-35) beside a STAGES NO of the run's own, which hides the
    # source's global: GAMS compiles the sensitivity run (sensis.stc); the one with SPINES it does not (error 140)
    for k in ("SENSIS", "SPINES")
        run = c26_run(; stc=false, pre="\$SET STAGES NO\n\$SET $k \"YES \"")
        @test c26_table(run)["STAGES"] == "NO"
        @test c26_stop(run) == "not yet translated: maindrv.mod L33-36 ($k YES: the stochastic extension)"
    end
    # CLI: initmty.mod L466 tests '%CLI%', which is false, and init_ext.vda L129 %CLI%, which is true: GAMS does not
    # compile it (errors 120, 140, 170), and the refusal stays since CLI YES is translated (M1.7 change 8); the other
    # values of CLI: the last test set
    run = c26_run(; stc=false, pre="\$SET CLI \"YES \"")
    @test occursin("init_ext.vda L129 (CLI YES", something(c26_stop(run), "the model is generated"))
    # ECB and MCA: initmty.mod L461, L470 have quotes (the tests without them need data with RTC_MS, mod_ext.vda L51-52,
    # or a stochastic run), so GAMS compiles the plain model, as TIMES.jl does
    @test c26_stop(c26_run(; stc=false, pre="\$SET ECB \"YES \"\n\$SET MCA \"YES \"")) === nothing
    # the other refusals of a STAGES run, on a model whose table is given by hand
    sw = Dict("OBJ" => "MOD", "STAGES" => "YES ")
    tm = TIMES.TimesModel(joinpath(C26_FIXTURES, "demo12_cumc_presolve"); switches=sw)
    @test "(variant STAGES)" in [x.family for x in TIMES.untranslated_families(tm)]
    @test_throws "stochastic bounds (STAGES)" TIMES.bounds_unported(tm)
    @test_throws "stochastic objective (STAGES)" TIMES.objective_unported(tm)
    @test TIMES.eqobjinv_prep_unported(tm) == ["eqobjinv.mod L296: %STAGES% YES"]
    @test "solve.stp L10-13" in first.(TIMES.stp_unported(tm))
    plain = TIMES.TimesModel(joinpath(C26_FIXTURES, "demo12_cumc_presolve"); switches=Dict("OBJ" => "MOD", "STAGES" => "NO"))
    @test TIMES.bounds_unported(plain) === TIMES.objective_unported(plain) === nothing
    @test isempty(TIMES.eqobjinv_prep_unported(plain)) && !("solve.stp L10-13" in first.(TIMES.stp_unported(plain)))
end

# The six values of the as-built note of change 26 (docs/m15-plan.md), as `$SET X <value>` gives them
const C26_VALUES = ["YES", "yes", "YES ", "yes ", " YES", "NO"]
c26_set(k, v) = "\$SET $k " * (v == strip(v) ? v : "\"$v\"")

@testset "YES, yes, \"YES \", \"yes \", \" YES\", NO: each test of change 26 against its GAMS line" begin
    # The four ways the source writes the test, in GAMS 54.6.1 (a small program, 1 Jan 2027): with quotes a blank counts
    for (form, ci, want) in (("%X%==YES", false, [true, false, true, false, true, false]),
                             ("%X%==YES", true, [true, true, true, true, true, false]),
                             ("'%X%'==YES", false, [true, false, false, false, false, false]),
                             ("'%X%'==YES", true, [true, true, false, false, false, false]))
        @test [first(TIMES.gcompare(replace(form, "%X%" => v), ci)) for v in C26_VALUES] == want
    end
    any_case, capitals = [true, true, true, true, true, false], [true, false, true, false, true, false]
    quoted = [true, true, false, false, false, false]
    tm = TIMES.TimesModel(joinpath(C26_FIXTURES, "demo12_cumc_presolve"); switches=Dict("OBJ" => "MOD"))
    "`f` under each of the six values of `k`, alone"
    function six(f, k)
        r = Bool[]
        for v in C26_VALUES
            tm.switches[k] = v
            push!(r, f())
        end
        delete!(tm.switches, k)
        return r
    end
    stops(f) = try (f(); false) catch e; e isa UnportedError || rethrow(); true end
    init(text) = () -> any(x -> occursin(text, x), TIMES.init_ext_vda_unported(tm))
    # init_ext.vda L129 `$IF %CLI%==YES` where initmty.mod L466 `'%CLI%'` has loaded no extension (M1.7 change 8); L133 `$IF %STAGES%==YES` after maindrv.mod L33 `$IFI %STAGES% == YES`; L34, L35 `$IFI`
    @test six(init("L129 (CLI YES"), "CLI") == (capitals .& .!quoted) == [false, false, true, false, true, false]
    for v in C26_VALUES                               # the extension's own two readers, L466 and L129
        m = TIMES.TimesModel(tm.data; switches=Dict("CLI" => v))
        @test TIMES.cli_yes(m) == (v in ("YES", "yes")) && TIMES.cli_exact(m) == (strip(v) == "YES")
    end
    @test six(init("L133 (STAGES YES)"), "STAGES") == any_case
    for k in ("SENSIS", "SPINES")
        @test six(init("L33-36 ($k YES"), k) == any_case
    end
    # STAGES after maindrv.mod L33: the bound files, eqobj.mod L75-76, eqobjinv.mod L296
    @test six(() -> stops(() -> TIMES.bounds_unported(tm)), "STAGES") == any_case
    @test six(() -> stops(() -> TIMES.objective_unported(tm)), "STAGES") == any_case
    @test six(() -> !isempty(TIMES.eqobjinv_prep_unported(tm)), "STAGES") == any_case
    # the families: STAGES, SPINES by maindrv.mod L33, L35; the extensions by initmty.mod L461-470, `$IFI` with quotes
    family(k) = () -> "(variant $k)" in [x.family for x in TIMES.untranslated_families(tm)]
    for (k, want) in ("STAGES" => any_case, "SPINES" => any_case, "ETL" => quoted,
                      "ECB" => quoted, "MCA" => quoted)
        @test six(family(k), k) == want
    end
    @test !any(six(family("ABS"), "ABS"))             # translated (M1.7 change 7): refused for no value
    @test !any(six(family("CLI"), "CLI"))             # translated (M1.7 change 8)
    # solve.stp L10-13 (`$IFI`) and L149 with clearsol.stp L26 (`$IFI %CLI%==YES`)
    for k in ("STAGES", "SENSIS", "SPINES")
        @test six(() -> "solve.stp L10-13" in first.(TIMES.stp_unported(tm)), k) == any_case
    end
    @test six(() -> "solve.stp L149, clearsol.stp L26" in first.(TIMES.stp_unported(tm)), "CLI") == any_case
    # the reports read STAGES after maindrv.mod L33-35
    for k in ("STAGES", "SENSIS", "SPINES")
        @test [TIMES.rpt_stages(TIMES.ReportState(joinpath(C26_FIXTURES, "demo12_cumc_presolve"); labels=String[],
                                                  switches=Dict(k => v))) for v in C26_VALUES] == any_case
    end
    # the SOW tags: maindrv.mod L66-67, `$IF %STAGES%==YES` after L33-35. GAMS has SW_TAGS for the same forms of demo12_stc
    # (under SPINES with a blank it does not compile the run)
    tags(k) = [TIMES.sow_tags(tm.data, Dict(k => v)).stochastic for v in C26_VALUES]
    @test tags("STAGES") == any_case && tags("SPINES") == any_case && !any(tags("SENSIS"))
    # STEPPED: initmty.mod L445-446 are `$IF SET`, no comparison: any value counts
    for k in ("TIMESTEP", "FIXBOH"), v in C26_VALUES
        sw = TIMES.switch_table(Dict("STEPPED" => ("+", :times, false), k => (v, :run, true)), Set([k]))
        @test sw == Dict(k => v)
    end
end

# The join with M1.3 change 74, M1.5 change 25 and M1.6 change 16: the other readers of these controls, each against its line
@testset "the six values: the readers corrected at the join" begin
    dump = joinpath(C26_FIXTURES, "demo12_cumc_presolve")
    any_case = [true, true, true, true, true, false]
    for v in C26_VALUES, k in ("STAGES", "SPINES", "SENSIS")
        # one comparison under two names: `switch_yes` (sow_tags.jl) and `yes_ifi` (controls.jl)
        @test TIMES.switch_yes(Dict(k => v), k) == TIMES.yes_ifi(Dict(k => v), k)
    end
    model(sw...) = TIMES.TimesModel(dump; switches=Dict("OBJ" => "MOD", "STAGES" => "NO", sw...))
    # maindrv.mod L33-36: OBJANN goes off under STAGES or SPINES, and stays on under SENSIS (then refused)
    for k in ("STAGES", "SPINES")
        @test [!TIMES.objann_on(model("OBJANN" => "YES", k => v)) for v in C26_VALUES] == any_case
    end
    for (v, on) in zip(C26_VALUES, any_case)
        tm = model("OBJANN" => "YES", "SENSIS" => v)
        @test TIMES.objann_on(tm) && any(contains("SENSIS YES"), TIMES.objann_unported(tm)) == on
    end
    # eqobjinv.mod L296 `$IFI NOT %STAGES%==YES` after maindrv.mod L33-35, so under SENSIS and SPINES too
    for k in ("SENSIS", "SPINES")
        @test [!isempty(TIMES.eqobjinv_prep_unported(model(k => v))) for v in C26_VALUES] == any_case
    end
    # rptlite.rpt L131 `$IFI %SENSIS%==YES` after maindrv.mod L36
    sensis(sw...) = TIMES.rpt_sensis(TIMES.ReportState(dump; labels=String[], switches=Dict{String,String}(sw...)))
    @test [sensis("SENSIS" => v) for v in C26_VALUES] == any_case
    @test [!sensis("SENSIS" => "YES", "SPINES" => v) for v in C26_VALUES] == any_case
    # initmty.mod L429 `$IFI %OBLONG%==YES`, no quotes: %CTST% is `**0`; L431 is `'%OBLONG%%OBJ%'==YESALT`, with quotes
    for (v, on) in zip(C26_VALUES, any_case)
        tm = model("OBJ" => "ALT", "OBLONG" => v)
        want = on ? "**0" : "**EPS"
        @test TIMES.ctst(tm) == TIMES.objective_switches(tm).ctst == want
        @test TIMES.rpt_ctst(TIMES.ReportState(dump; labels=String[], switches=Dict("OBJ" => "ALT", "OBLONG" => v))) == want
        @test TIMES.varcost(tm) == TIMES.objective_switches(tm).varcost == (v in ("YES", "yes") ? "LIN" : "")
    end
end

# GAMS has blanks where a line of the run file has a tab (compile-only runs of maindrv.mod L33-36, GAMS 54.6.1, 2 Jan 2027).
# So each reader gives for a tab what it gives for a blank, whether its GAMS line has quotes or not
# (every mixture of blanks and tabs, on `switch_yes` and `gif_equal`: MV_QUOTED in test_stc_mod_vars.jl)
const C26_TABS = ["YES\t", "yes\t", "\tYES", "\tYES\t", "NO\t"]

@testset "a tab beside the value reads as a blank" begin
    dump = joinpath(C26_FIXTURES, "demo12_cumc_presolve")
    data = TIMES.DumpData(dump)
    model(sw) = TIMES.TimesModel(data; switches=merge(Dict("OBJ" => "ALT"), sw))
    rst = TIMES.ReportState(dump; labels=String[])
    report(sw) = (empty!(rst.switches); merge!(rst.switches, Dict("OBJ" => "ALT"), sw); rst)
    stop(f) = try (f(); "") catch e; e isa UnportedError || rethrow(); sprint(showerror, e) end
    "What the readers of the control `k` make of the value `v`, each under its name"
    function readers(k, v)
        sw = Dict(k => v)
        tm = model(sw)
        ann = model(merge(sw, Dict("OBJANN" => "YES")))
        return ["switch_yes" => TIMES.switch_yes(sw, k), "yes_ifi" => TIMES.yes_ifi(sw, k),
                "gif_equal" => TIMES.gif_equal(v, "YES"), "stages_switch" => TIMES.stages_switch(sw),
                "maindrv_controls" => strip(get(TIMES.maindrv_controls(sw), "STAGES", "")),
                "stages_yes" => TIMES.stages_yes(tm), "sensis_stc" => TIMES.sensis_stc(tm), "tags" => tm.tags.stochastic,
                "init_ext_vda_unported" => TIMES.init_ext_vda_unported(tm),
                "untranslated_families" => [x.family for x in TIMES.untranslated_families(tm)],
                "bounds_unported" => stop(() -> TIMES.bounds_unported(tm)),
                "objective_unported" => stop(() -> TIMES.objective_unported(tm)),
                "eqobjinv_prep_unported" => TIMES.eqobjinv_prep_unported(tm), "stp_unported" => first.(TIMES.stp_unported(tm)),
                "objann_on" => TIMES.objann_on(ann), "objann_unported" => TIMES.objann_unported(ann),
                "rpt_sensis" => TIMES.rpt_sensis(report(sw)), "rpt_stages" => TIMES.rpt_stages(report(sw)),
                "ctst" => TIMES.ctst(tm), "objective_switches" => TIMES.objective_switches(tm), "varcost" => TIMES.varcost(tm),
                "rpt_ctst" => TIMES.rpt_ctst(report(sw)), "waver_yes" => TIMES.waver_yes(tm)]
    end
    for k in ("STAGES", "SENSIS", "SPINES", "CLI", "OBLONG", "WAVER", "DATAGDX"), v in C26_TABS
        for (tab, blank) in zip(readers(k, v), readers(k, replace(v, '\t' => ' ')))
            @testset "$k = $(repr(v)), $(first(tab))" begin
                @test tab == blank
            end
        end
    end
    # and the blank itself is YES for the tests without quotes: the comparison above is not one of two refusals missed
    for v in C26_TABS
        yes = !occursin("NO", v)
        @test !isempty(TIMES.init_ext_vda_unported(model(Dict("STAGES" => v)))) == yes
        @test TIMES.ctst(model(Dict("OBLONG" => v))) == (yes ? "**0" : "**EPS")
        @test TIMES.waver_yes(model(Dict("WAVER" => v))) == yes
    end
end

@testset "a tab in the run file: the stochastic run is refused" begin
    # the second reader's forms: GAMS compiles the stochastic model, or the sensitivity run, for each
    for v in ("YES\t", "\tYES")
        run = c26_run(; pre=c26_set("STAGES", v))
        @test occursin(C26_STAGES, something(c26_stop(run), "the model is generated"))
        for k in ("SENSIS", "SPINES")
            run = c26_run(; stc=false, pre="\$SET STAGES NO\n" * c26_set(k, v))
            @test c26_stop(run) == "not yet translated: maindrv.mod L33-36 ($k YES: the stochastic extension)"
        end
    end
    @test c26_stop(c26_run(; stc=false, pre=c26_set("STAGES", "NO\t"))) === nothing
end

# The forms a run adds to the table above, the value read from the run file ("YES " is in the set before it)
@testset "the values in a run" begin
    # GAMS compiles the stochastic model, or the sensitivity run; SPINES with a blank it does not compile (error 140)
    for (k, text) in ("STAGES" => C26_STAGES, "SENSIS" => "(SENSIS YES", "SPINES" => "(SPINES YES"), v in ("yes ", " YES")
        @test occursin(text, something(c26_stop(c26_run(; pre=c26_set(k, v))), "the model is generated"))
    end
    # CLI. "yes ", "Yes ": initmty.mod L466 and init_ext.vda L129 are both false: GAMS compiles the plain model. YES, yes:
    # L466 loads the extension (M1.7 change 8). "YES ", " YES": errors 120, 140, 170 at L129
    @test c26_stop(c26_run(; stc=false, pre=c26_set("CLI", "yes "))) === nothing
    @test c26_stop(c26_run(; stc=false, pre="\$SETGLOBAL CLI \"yes \"")) === nothing
    @test occursin("init_ext.vda L129 (CLI YES", something(c26_stop(c26_run(; stc=false, pre=c26_set("CLI", " YES"))), "the model is generated"))
    for v in ("YES", "yes")
        r = run_model(c26_run(; stc=false, pre=c26_set("CLI", v)); dd=C26_DIRS, solve=false, verbose=false)
        @test r.ok && TIMES.cli_yes(r.model) && haskey(r.model.eqs.families, "EQ_CLICONC")
    end
    r = run_model(c26_run(; stc=false, pre=c26_set("CLI", "yes ")); dd=C26_DIRS, solve=false, verbose=false)
    @test r.ok && !haskey(r.model.eqs.families, "EQ_CLICONC") && !haskey(r.model.vars.families, "VAR_CLITOT")
    # the run's control gone after initmty.mod: the global of initmty.cli L10 stays, as for STAGES, and %EXTEND% has CLI
    for run in (c26_run(; stc=false, pre="\$SET CLI YES", late="\$DROP CLI"), c26_run(; stc=false, own="\$SET CLI YES"))
        @test c26_table(run)["CLI"] == "YES" && c26_stop(run) === nothing
    end
    # initmty.cli by hand: the global is YES and %EXTEND% has no CLI (L466), so GAMS includes no other file of the extension
    for post in ("\$BATINCLUDE initmty.cli", "\$BATINCLUDE main_ext.mod initmty CLI")
        run = c26_run(; stc=false, post)
        @test c26_table(run)["CLI"] == "YES"
        @test occursin("initmty.mod L466 (the climate extension", something(c26_stop(run), "the model is generated"))
    end
end
