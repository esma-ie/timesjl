# M1.5 change 27 (1 Jan 2027): the run options TIMES.jl refuses for what they do in GAMS's reports: BENCOST YES and the
# legacy report (SOLVEDA YES without VDA; m16-q6), DUMPSOL YES and SOLANS YES (m16-g4) (`reports_unported`,
# src/dd/controls.jl).
# GAMS: rptmain.mod L14-15, L17-25, L47; rpt_objc.rpt L20-21, L90; rptmisc.rpt L195; maindrv.mod L33-35, L57,
# L105, L114, v4.9.8.
#
# The runs are TIMES_Demo's demo12.run (CC BY 4.0) and its crafted stochastic cases, compiled up to the include of
# maindrv.mod, with one line added or changed.
using Test
using TIMES: compile_run, gif_equal, run_model, run_switches, solve_now_copy, times_demo_dir, times_source, UnportedError

const C27_DD = normpath(joinpath(@__DIR__, "..", "..", "reference", "dd"))
const C27_DIRS = [times_demo_dir(), joinpath(C27_DD, "demo12_stc")]
# the start of each message, by option
const C27_MSG = Dict(
    :DUMPSOL => "rptmain.mod L15 (DUMPSOL YES: dumpsol.mod",
    :SOLANS => "rptmain.mod L47 (SOLANS YES: solputta.ans",
    :BENCOST => "rpt_objc.rpt L90-126 (BENCOST YES:",
    :SOLVEDA => "rptmain.mod L25 (SOLVEDA YES without VDA YES: rptmain.rpt")
const C27_VDA = "VDA is "                       # the refusal of a VDA that is not YES (M1.5 change 8)

"A run file of demo12 or a crafted case in a new folder: `subst` made, and `before` put just before the include of maindrv.mod."
function c27_run(before=""; case="demo12", subst=Pair{String,String}[], after="", files=Dict{String,String}())
    from = case == "demo12" ? joinpath(times_demo_dir(), "demo12.run") : joinpath(C27_DD, case, "$case.run")
    t = replace(read(from, String), "\r\n" => "\n")
    for p in subst
        occursin(first(p), t) || error("not in the run file: $(first(p))")
        t = replace(t, p)
    end
    i = last(collect(eachmatch(r"^\$\s*BATINCLUDE\s+maindrv\.mod"im, t))).offset
    dir = mktempdir()
    write(joinpath(dir, basename(from)), t[1:prevind(t, i)] * before * "\n" * rstrip(t[i:end]) * "\n" * after * "\n")
    foreach(((n, s),) -> write(joinpath(dir, n), s), files)
    return joinpath(dir, basename(from))
end

"""
The options refused by this change (a set of the keys of `C27_MSG`) and the whole message (empty when the run goes
on). `own`: compiled as `run_model` does, which keeps the run's own SOLVE_NOW (`solve_now_copy`).
"""
function c27_refused(run; own=true)
    msg = try
        compile_run(own ? solve_now_copy(run, mktempdir()) : run; dirs=[dirname(run); C27_DIRS], full=false,
                    globals=Dict("RUN_NAME" => "demo12"))
        ""
    catch e
        e isa UnportedError || rethrow()
        e.what
    end
    return Set(k for (k, s) in C27_MSG if occursin(s, msg)), msg
end
c27(before=""; own=true, kw...) = first(c27_refused(c27_run(before; kw...); own))

const C27_NONE = Set{Symbol}()
const C27_VDA_LINE = "\$   SET VDA                   YES "
const C27_DUMP_LINE = "\$   SET DUMPSOL               NO"
const C27_SOLVEDA_LINE = "\$   SET SOLVEDA               YES"
const C27_ALL = "\$SET DUMPSOL YES\n\$SET SOLANS YES\n\$SET BENCOST YES"

@testset "the cited lines of the TIMES source" begin
    line(f, l) = readlines(joinpath(times_source(), f))[l]
    @test line("rptmain.mod", 14) == "\$IF NOT %STAGES%  ==  YES"            # nothing after it: it governs L15
    @test startswith(line("rptmain.mod", 15), "\$IF %DUMPSOL%  == 'YES'  \$BATINCLUDE dumpsol.%1")
    @test occursin(r"^\$IFI %VDA% == YES +\$SETLOCAL SOLVEDA 1", line("rptmain.mod", 17))
    @test occursin(r"^\$IFI %SENSIS%  == YES +\$GOTO FINISH", line("rptmain.mod", 18))
    @test occursin(r"^\$IFI %MACRO%   == YES +\$GOTO OTHER_REP", line("rptmain.mod", 20))
    @test occursin(r"^\$IF  %STAGES%  == YES +\$GOTO OTHER_REP", line("rptmain.mod", 22))
    @test occursin("\$IFI %SOLVEDA% == 'YES'  \$BATINCLUDE rptmain.rpt", line("rptmain.mod", 25))
    @test occursin(r"^\$IFI %SOLANS% == YES +\$BATINCLUDE solputta.ans", line("rptmain.mod", 47))
    @test startswith(line("rptmisc.rpt", 195), "\$IF %SOLANS%==YES RPT_OPT('FLO','5')=1")
    @test line("rpt_objc.rpt", 20) == "\$IF %STAGES%==YES \$SET BENCOST NO"
    @test startswith(line("rpt_objc.rpt", 21), "\$IFI '%BENCOST%'==YES CNT = 1")
    @test startswith(line("rpt_objc.rpt", 90), "\$IFI NOT '%BENCOST%'==YES \$GOTO FINISH")
    @test occursin("IFI %INTEXT_ONLY% ==YES \$GOTO SKIPTOEND", line("maindrv.mod", 57))
    @test occursin("IF NOT %RPOINT%==NO \$GOTO REPORT", line("maindrv.mod", 105))
    @test occursin(r"IF %SOLVE_NOW% == NO +\$GOTO SKIPTOEND", line("maindrv.mod", 114))
    @test occursin("BATINCLUDE rptmain.%1", line("maindrv.mod", 120))
end

@testset "the four tests on twelve values, as GAMS 54.6.1 takes them" begin
    # a program of these `$IF` lines, compile only, 1 Jan 2027. Columns: is the line run for DUMPSOL (rptmain.mod L15,
    # $IF %X%  == 'YES'), SOLVEDA (L25, $IFI %X% == 'YES'), SOLANS (L47, $IFI %X% == YES; rptmisc.rpt L195, $IF %X%==YES),
    # BENCOST (rpt_objc.rpt L21, $IFI '%X%'==YES)
    for (v, dumpsol, solveda, solans, solans195, bencost) in (
            ("YES", true, true, true, true, true), ("yes", false, true, true, false, true), ("Yes", false, true, true, false, true),
            ("YES ", true, true, true, true, false), (" YES", true, true, true, true, false), ("yes ", false, true, true, false, false),
            ("\"YES\"", true, true, true, true, false), ("NO", false, false, false, false, false), ("", false, false, false, false, false),
            ("1", false, false, false, false, false), ("%X%", false, false, false, false, false))      # %X%: a name not set
        @test gif_equal(v, "YES") == dumpsol == solans195 && gif_equal(v, "'YES'") == dumpsol
        @test gif_equal(v, "YES"; ci=true) == solveda == solans && gif_equal(v, "'YES'"; ci=true) == solveda
        @test gif_equal("'" * v * "'", "YES"; ci=true) == bencost
    end
    # 'YES' in single quotes of its own: true in the lines without quotes; error 409 in those of BENCOST (G119)
    @test gif_equal("'YES'", "YES") && gif_equal("'YES'", "YES"; ci=true)
end

@testset "each option and each form of its value" begin
    run = c27_run()
    @test c27_refused(run) == (C27_NONE, "")                        # demo12 as it is: DUMPSOL NO, SOLVEDA YES, VDA YES
    @test c27_refused(run; own=false) == (C27_NONE, "")
    for (k, values) in (:DUMPSOL => ("YES" => true, "\"YES \"" => true, "\" YES\"" => true, "yes" => false, "Yes" => false,
                                     "NO" => false, "1" => false, "''" => false),
                        :SOLANS => ("YES" => true, "yes" => true, "Yes" => true, "\"yes \"" => true, "NO" => false, "''" => false),
                        :BENCOST => ("YES" => true, "yes" => true, "Yes" => true, "\"YES \"" => false, "NO" => false, "MAYBE" => false,
                                     "''" => false)), (v, stop) in values
        ks, msg = c27_refused(c27_run("\$SET $k $v"))
        @test ks == (stop ? Set([k]) : C27_NONE)
        @test stop || msg == ""
    end
    @test c27(; subst=[C27_DUMP_LINE => "* no DUMPSOL line"]) == C27_NONE       # initsys.mod L171's NO is gone (G62): unset
    @test c27(C27_ALL) == Set([:DUMPSOL, :SOLANS, :BENCOST])                      # each named in the one message
    # a value that keeps quotes of its own: stopped by the check of M1.5 change 18 as well
    for k in ("DUMPSOL", "SOLANS", "BENCOST")
        @test occursin("keeps quotes of its own", last(c27_refused(c27_run("\$SET $k \"'YES'\""))))
    end
end

@testset "where the value is set (G62)" begin
    dd(t) = (; files=Dict("extra.dd" => t * "\n"))
    for k in (:DUMPSOL, :SOLANS, :BENCOST)
        # demo12.run's own $SET DUMPSOL NO hides a global; take it out for that one
        subst = [C27_DUMP_LINE => "* no DUMPSOL line"]
        @test c27("\$SETGLOBAL $k YES"; subst) == Set([k])
        @test c27("\$BATINCLUDE extra.dd"; subst, dd("\$SETGLOBAL $k YES")...) == Set([k])
        @test c27("\$BATINCLUDE extra.dd"; subst, dd("\$SET $k YES")...) == C27_NONE   # gone when the file ends
        @test c27("\$SETLOCAL $k YES"; subst) == C27_NONE                              # not seen by an included file
        @test c27(; subst, after="\$SET $k YES") == C27_NONE                           # after maindrv.mod
        @test c27("\$IF SET ZZZ \$SET $k YES"; subst) == C27_NONE                      # not compiled
    end
    @test c27("\$SETGLOBAL DUMPSOL YES") == C27_NONE                                   # hidden by the run file's own NO
end

@testset "SOLVEDA" begin
    vda(v) = [C27_VDA_LINE => "\$SET VDA $v"]
    # YES without VDA YES: rptmain.rpt. The VDA refusal of change 8 stands beside it in every such run
    for s in ("YES", "yes", "\"YES \"")
        ks, msg = c27_refused(c27_run(; subst=[vda("NO"); C27_SOLVEDA_LINE => "\$SET SOLVEDA $s"]))
        @test ks == Set([:SOLVEDA]) && occursin(C27_VDA, msg)
    end
    for (v, s) in (("NO", "NO"), ("NO", "1"), ("Yes", "YES"))      # Yes: L17 is $IFI, so SOLVEDA is 1 at L25
        ks, msg = c27_refused(c27_run(; subst=[vda(v); C27_SOLVEDA_LINE => "\$SET SOLVEDA $s"]))
        @test ks == C27_NONE && occursin(C27_VDA, msg)
    end
    # MACRO YES where rptmain.mod reads it: L20 jumps over L25 (the run is refused for its late MACRO and its VDA)
    ks, msg = c27_refused(c27_run("\$SET MACRO YES"; subst=vda("NO")))
    @test ks == C27_NONE && occursin(C27_VDA, msg) && occursin("MACRO", msg)
    # no VDA line: YES from initmty.vda L8
    @test c27_refused(c27_run(; subst=[C27_VDA_LINE => "* no VDA line"])) == (C27_NONE, "")
    # SOLVEDA 1 set by the run: not decided, goes on without a message (scripts/m15_controls.toml)
    for s in ("1", "NO")
        @test c27_refused(c27_run(; subst=[C27_SOLVEDA_LINE => "\$SET SOLVEDA $s"])) == (C27_NONE, "")
    end
end

@testset "stochastic runs: what %STAGES% lets GAMS read" begin
    # STAGES and SPINES: %STAGES% is YES (maindrv.mod L33, L35): no dump (rptmain.mod L14), BENCOST NO (rpt_objc.rpt L20);
    # SENSIS: it is `Yes` (L34), and all three are read
    for (case, want) in ("demo12_stc" => Set([:SOLANS]), "demo12_spines" => Set([:SOLANS]),
                         "demo12_sensis" => Set([:DUMPSOL, :SOLANS, :BENCOST]))
        @test c27(; case) == C27_NONE
        @test c27(C27_ALL; case) == want
    end
    # the legacy report: jumped over in all three (L18, L22)
    for case in ("demo12_stc", "demo12_spines", "demo12_sensis")
        ks, msg = c27_refused(c27_run("\$SET VDA NO"; case))
        @test ks == C27_NONE && occursin(C27_VDA, msg)
    end
end

@testset "a run whose reports GAMS skips" begin
    now(v) = ["\$   SET SOLVE_NOW             YES" => "\$SET SOLVE_NOW $v"]
    @test c27(C27_ALL; subst=now("NO")) == C27_NONE                                    # maindrv.mod L114
    @test c27(C27_ALL; subst=now("\"NO \"")) == C27_NONE                               # L114 has no quotes
    @test c27(C27_ALL; subst=now("no")) == Set([:DUMPSOL, :SOLANS, :BENCOST])          # $IF, case-exact
    @test c27(C27_ALL * "\n\$SET INTEXT_ONLY yes") == C27_NONE                         # L57, $IFI
    @test c27(C27_ALL * "\n\$SET RPOINT YES"; subst=now("NO")) == Set([:DUMPSOL, :SOLANS, :BENCOST])   # L105 jumps past L114
    # a compile that does not keep the run's SOLVE_NOW (the gate from DD files) cannot tell whose NO it is: refused
    @test c27(C27_ALL; subst=now("NO"), own=false) == Set([:DUMPSOL, :SOLANS, :BENCOST])
end

@testset "run_model stops before the solve; the table of controls is made as before" begin
    run = c27_run("\$SET SOLANS YES")
    out = mktempdir()
    e = try run_model(run; dd=C27_DIRS, out, verbose=false); nothing catch x; x end
    @test e isa UnportedError && occursin(C27_MSG[:SOLANS], e.what)
    @test !isdir(joinpath(out, "solution")) && !isdir(joinpath(out, "input"))
    # `run_switches` (a check against a GAMS reference; the report state) refuses nothing and gives the values
    sw = run_switches(c27_run(C27_ALL); dirs=C27_DIRS)
    @test all(sw[k] == "YES" for k in ("DUMPSOL", "SOLANS", "BENCOST", "SOLVEDA", "VDA"))
end

@testset "no run file or DD file of the crafted cases sets one of the options" begin
    sets(t, name, values) = any(m -> occursin(values, strip(m[1], ['\'', '"', ' ', '\t', '\r'])),
                                eachmatch(Regex(raw"^\$.*\bSET(?:GLOBAL|LOCAL)?\s+" * name * raw"\b(.*)$", "im"), t))
    @test sets("\$   SET DUMPSOL  'YES'", "DUMPSOL", r"^YES"i) && !sets("\$   SET VDA  YES ", "VDA", r"^(?!YES$)")
    files = [joinpath(d, f) for (d, _, fs) in walkdir(C27_DD) for f in fs if lowercase(splitext(f)[2]) in (".run", ".dd", ".dds")]
    @test count(endswith(".run"), files) > 100
    bad = filter(files) do f
        t = String(filter(isascii, collect(Char, read(f))))
        any(k -> sets(t, k, r"^YES"i), ("DUMPSOL", "SOLANS", "BENCOST")) || sets(t, "VDA", r"^(?!YES$)")   # SOLVEDA YES goes with VDA YES
    end
    @test isempty(bad)
end
