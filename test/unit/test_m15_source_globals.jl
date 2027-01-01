# M1.5 change 26 (1 Jan 2027): the globals with which the TIMES source says that an extension is loaded, or that
# the run is stepped, are in the table of controls (`SOURCE_GLOBALS`, `switch_table`, src/dd/controls.jl), so that
# the refusals see a feature the run brought in without a control of its own: the extension's file loaded by hand,
# the run's control dropped after initmty.mod, or set in a file that includes initmty.mod and ends. And the refusals
# of a STAGES run compare the control as GAMS's `$IFI` does, with a blank at the end (`yes_ifi`).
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
    # compile it (errors 120, 140)
    run = c26_run(; stc=false, pre="\$SET CLI \"YES \"")
    @test occursin("init_ext.vda L129 (CLI YES", something(c26_stop(run), "the model is generated"))
    # ECB and MCA: tested in quotes alone (initmty.mod L461, L470), so GAMS compiles the plain model, as TIMES.jl does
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
