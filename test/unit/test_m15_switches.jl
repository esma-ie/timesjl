# M1.5 change 18: the run's control variables read as GAMS compiles them (src/dd/controls.jl
# `maindrv_switches`, `maindrv_controls`, `report_controls`; src/run.jl `run_switches`). Each case is
# TIMES_Demo's demo12.run (CC BY 4.0, the pinned download) with one or two lines added or changed, in
# both directions: the form GAMS reads one way and the form it reads the other way.
#
# GAMS: initmty.mod L427, L431, L435-437, L445-448, L453-454, L467, L485; initmty.dsc L8, initmty.stc L10,
# initmty.vda L8; setglobs.gms L339; maindrv.mod L23-36; init_ext.dsc L15-23; rptmain.mod L14-22;
# solsetv.v3 L11, L178-183; v4.9.8.
using Test
using TIMES: compile_run, run_switches, maindrv_switches, maindrv_controls, report_controls, gsnap, times_demo_dir,
             times_source, UnportedError, DDSyntaxError, SOURCE_GLOBALS, REPORT_CONTROLS, gif_equal, gcompare, ctst,
             oblong_yes, if_tested_names

const C18_DEMO = times_demo_dir()

"""
demo12.run in a new folder: `top` written before its first line, `before` just before the include of
maindrv.mod, `after` on the line after it, the replacements `subst` made first, the files `files` beside it.
"""
function c18_run(; top="", before="", after="", subst=Pair{String,String}[], files=Dict{String,String}())
    dir = mktempdir()
    t = replace(read(joinpath(C18_DEMO, "demo12.run"), String), "\r\n" => "\n")
    for p in subst
        occursin(first(p), t) || error("not in the run file: $(first(p))")
        t = replace(t, p)
    end
    i = last(collect(eachmatch(r"^\$\s*BATINCLUDE\s+maindrv\.mod"im, t))).offset
    j = something(findnext('\n', t, i), lastindex(t))
    t = top * "\n" * t[1:prevind(t, i)] * before * "\n" * t[i:j] * (t[j] == '\n' ? "" : "\n") * after * "\n" * t[nextind(t, j):end]
    write(joinpath(dir, "demo12.run"), t)
    foreach(((n, s),) -> write(joinpath(dir, n), s), files)
    return joinpath(dir, "demo12.run")
end

"The table of a run file with demo12's DD files at hand (`run_switches`: the table only, nothing refused)."
c18_table(run) = run_switches(run; dirs=[C18_DEMO])

"The message the DD reader stops the run with at maindrv.mod, or nothing."
function c18_refusal(run)
    try
        compile_run(run; dirs=[dirname(run), C18_DEMO], full=false, globals=Dict("RUN_NAME" => "demo12"))
        return nothing
    catch e
        e isa UnportedError || rethrow()
        return e.what
    end
end

const C18_INITMTY = "\$BATINCLUDE initmty.mod\n"

@testset "demo12: the table is the run's own lines, with the source's six globals" begin
    run = joinpath(C18_DEMO, "demo12.run")
    sw = run_switches(run)
    # the run file's own $SET lines, as the one-line reader gave them
    for (k, v) in ("REDUCE" => "YES", "DSCAUTO" => "YES", "VDA" => "YES", "DEBUG" => "NO", "DUMPSOL" => "NO", "SOLVE_NOW" => "YES",
                   "XTQA" => "YES", "VAR_UC" => "YES", "OBJ" => "MOD", "SOLVEDA" => "YES", "DATAGDX" => "YES", "BOTIME" => "1960",
                   "RUN_NAME" => "demo12", "VEDAVDD" => "YES")
        @test sw[k] == v
    end
    # the source's own: initmty.mod L427 (OBJ MOD), L453 (DSCAUTO YES)
    @test sw["OBLONG"] == "YES" && sw["DSC"] == "YES"
    @test length(sw) == 16
    # left out: the globals the translated code has as constants or tests for being set
    for k in ("STEPPED", "RPOINT", "MACRO", "PGPRIM", "EOTIME", "RETIRE", "CTST", "EXTEND", "TIMESED", "GDXPATH", "DFLBL", "G2X6")
        @test !haskey(sw, k)
    end
    # the same table from the compile run_model makes, and without the DD files at hand
    g = compile_run(run; globals=Dict("RUN_NAME" => "demo12"))
    @test maindrv_switches(g) == sw
    @test gsnap(g).file == run && occursin(r"^\$\s*BATINCLUDE\s+maindrv\.mod"i, readlines(run)[gsnap(g).line])
    alone = c18_run()                                # in a folder of its own: no DD file beside it
    @test run_switches(alone) == sw
    @test_throws ArgumentError run_switches(joinpath(dirname(alone), "none.run"))
    # each line SOURCE_GLOBALS cites sets the name with $SETGLOBAL
    for (k, lines) in SOURCE_GLOBALS, (f, l) in lines
        ln = readlines(joinpath(times_source(), f))[l]
        @test occursin(Regex("SETGLOBAL\\s+$k\\b", "i"), ln)
    end
    # a name given from outside is not in the table (U27); the run file's own RUN_NAME line is
    g = compile_run(c18_run(; subst=["\$SET RUN_NAME demo12" => "* no RUN_NAME"]); dirs=[C18_DEMO], globals=Dict("RUN_NAME" => "given"))
    @test !haskey(maindrv_switches(g), "RUN_NAME")
end

@testset "\$SETLOCAL, \$SET and \$SETGLOBAL (G62)" begin
    # a $SETLOCAL of the run file is not seen by the files it includes
    @test !haskey(c18_table(c18_run(; before="\$SETLOCAL DAMAGE NO")), "DAMAGE")
    @test c18_table(c18_run(; before="\$SET DAMAGE NO"))["DAMAGE"] == "NO"
    @test c18_table(c18_run(; before="\$SETGLOBAL DAMAGE NO"))["DAMAGE"] == "NO"
    @test c18_table(c18_run(; before="\$SET DAMAGE NO\n\$SETLOCAL DAMAGE YES"))["DAMAGE"] == "NO"
    # a scoped $SET hides a $SETGLOBAL, whichever comes last; the one-line reader kept the last line
    @test c18_table(c18_run(; before="\$SET ANNCOST LEV\n\$SETGLOBAL ANNCOST NO"))["ANNCOST"] == "LEV"
    @test c18_table(c18_run(; before="\$SETGLOBAL ANNCOST NO\n\$SET ANNCOST LEV"))["ANNCOST"] == "LEV"
    @test c18_table(c18_run(; before="\$SETGLOBAL ANNCOST NO\n\$SETGLOBAL ANNCOST LEV"))["ANNCOST"] == "LEV"
    # a $SETGLOBAL of the run that the source sets again keeps its place in the table, with the source's value:
    # initmty.abs L8 (loaded by the run's own switch, initmty.mod L469), initmty.stc L10 (L437)
    # (CLI is the same case, initmty.cli L10, but the DD reader stops at the TABLE of initmty.cli L120 before any table is made)
    for k in ("ABS", "STAGES")
        sw = c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL $k YES\n" * C18_INITMTY]))
        @test get(sw, k, nothing) == "YES"
        @test get(c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL $k yes\n" * C18_INITMTY])), k, nothing) == "YES"
        @test get(c18_table(c18_run(; subst=[C18_INITMTY => "\$SET $k yes\n" * C18_INITMTY])), k, nothing) == "yes"   # hides the global
        @test get(c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL $k NO\n" * C18_INITMTY])), k, nothing) == "NO"
    end
    # initmty.mod L441 sets the global RPOINT NO again; L415 the global GDXPATH
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL RPOINT YES\n" * C18_INITMTY]))["RPOINT"] == "NO"
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$SET RPOINT YES\n" * C18_INITMTY]))["RPOINT"] == "YES"
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL GDXPATH 'x/'\n" * C18_INITMTY]))["GDXPATH"] == ""
    # SENSIS alone: initmty.mod L435-437 bring in initmty.stc, whose global STAGES YES the run did not set: not in the table
    # (SENSIS is set before initmty.mod: set after it, GAMS cannot compile the run, error 75 in prep_ext.stc)
    sw = c18_table(c18_run(; subst=[C18_INITMTY => "\$SET SENSIS YES\n" * C18_INITMTY]))
    @test sw["SENSIS"] == "YES" && !haskey(sw, "STAGES")
    # a $SET inside a DD file is gone when the file ends; its $SETGLOBAL stays
    dd = Dict("extra.dd" => "\$SET ANNCOST LEV\n\$SETGLOBAL MID_YEAR YES\n")
    sw = c18_table(c18_run(; before="\$BATINCLUDE extra.dd", files=dd))
    @test !haskey(sw, "ANNCOST") && sw["MID_YEAR"] == "YES"
    # a line after the include of maindrv.mod is not seen by it
    @test !haskey(c18_table(c18_run(; after="\$SET ANNCOST LEV")), "ANNCOST")
end

@testset "quotes, \$IF lines and \$GOTO" begin
    # quotes of either kind are taken off; the one-line reader kept double quotes
    @test c18_table(c18_run(; before="\$SET ANNCOST \"LEV\""))["ANNCOST"] == "LEV"
    @test c18_table(c18_run(; before="\$SET ANNCOST 'LEV'"))["ANNCOST"] == "LEV"
    # two controls on one line (initmty.mod L454 writes so)
    sw = c18_table(c18_run(; before="\$SET ANNCOST 'LEV' SET MID_YEAR YES"))
    @test sw["ANNCOST"] == "LEV" && sw["MID_YEAR"] == "YES"
    # $IF on the line: read when true only; the one-line reader never read such a line
    @test c18_table(c18_run(; before="\$IF SET OBJ \$SET ANNCOST LEV"))["ANNCOST"] == "LEV"
    @test !haskey(c18_table(c18_run(; before="\$IF NOT SET OBJ \$SET ANNCOST LEV")), "ANNCOST")
    @test c18_table(c18_run(; before="\$IFI %OBJ%==mod \$SET ANNCOST LEV"))["ANNCOST"] == "LEV"
    @test !haskey(c18_table(c18_run(; before="\$IF %OBJ%==mod \$SET ANNCOST LEV")), "ANNCOST")      # case-exact
    # a bare $IF governs the next line; the one-line reader read that line in every case
    @test !haskey(c18_table(c18_run(; before="\$IF NOT SET OBJ\n\$SET ANNCOST LEV")), "ANNCOST")
    @test c18_table(c18_run(; before="\$IF SET OBJ\n\$SET ANNCOST LEV"))["ANNCOST"] == "LEV"
    # $GOTO jumps over lines
    @test !haskey(c18_table(c18_run(; before="\$IF SET OBJ \$GOTO PAST\n\$SET ANNCOST LEV\n\$LABEL PAST")), "ANNCOST")
    @test c18_table(c18_run(; before="\$IF NOT SET OBJ \$GOTO PAST\n\$SET ANNCOST LEV\n\$LABEL PAST"))["ANNCOST"] == "LEV"
    # a comment block: the one-line reader read its lines
    @test !haskey(c18_table(c18_run(; before="\$ONTEXT\n\$SET ANNCOST LEV\n\$OFFTEXT")), "ANNCOST")
end

@testset "OBLONG under OBJ MOD (initmty.mod L427; G93)" begin
    # a $SETGLOBAL OBLONG NO before initmty.mod: L427 sets the global YES again (a GAMS 54 run of 30 Dec 2026)
    run = c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL OBLONG NO\n" * C18_INITMTY])
    @test c18_table(run)["OBLONG"] == "YES"
    @test c18_refusal(run) === nothing
    # The two stops, written so that they hold for any reading of the translated code (`oblong_yes`, `ctst`:
    # this branch reads OBLONG as YES under OBJ MOD; M1.5 change 21 reads the run's own OBLONG first): the run
    # stops on OBLONG where the reading differs from GAMS's value at the maindrv.mod line, and on %CTST% where
    # `ctst` of the table differs from GAMS's %CTST%. GAMS's values: G93 and the second reader's runs of 31 Dec 2026
    function check(run, gams_oblong_yes, gams_ctst)
        sw = c18_table(run)
        m = something(c18_refusal(run), "")
        @test occursin("initmty.mod L427 (OBLONG is", m) == (oblong_yes(sw) != gams_oblong_yes)
        @test occursin("initmty.mod L426-430 (%CTST% is", m) == (ctst(sw) != gams_ctst)
        return sw, m
    end
    # a $SET OBLONG NO of the run file before initmty.mod hides L427's global: GAMS reads NO, %CTST% is empty
    sw, m = check(c18_run(; subst=[C18_INITMTY => "\$SET OBLONG NO\n" * C18_INITMTY]), false, "")
    @test sw["OBLONG"] == "NO"
    oblong_yes(sw) && @test occursin("read OBLONG as not YES; TIMES.jl reads it as YES", m)
    # the same line after initmty.mod: %CTST% is `**0` (fixed inside initmty.mod), OBLONG NO for the files after
    sw, m = check(c18_run(; before="\$SET OBLONG NO"), false, "**0")
    @test sw["OBLONG"] == "NO" && occursin("initmty.mod reads %OBLONG% (OBLONG was \"YES\" there and is \"NO\"", m)
    # a $SETGLOBAL OBLONG NO after initmty.mod replaces L427's global
    sw, m = check(c18_run(; before="\$SETGLOBAL OBLONG NO"), false, "**0")
    @test sw["OBLONG"] == "NO" && occursin("initmty.mod reads %OBLONG%", m)
    # OBJ MOD set only after initmty.mod: L427 did not run, GAMS has no OBLONG and an empty %CTST%
    auto = "\$   SET OBJ                   MOD" => "\$   SET OBJ                   AUTO"
    sw, m = check(c18_run(; subst=[auto], before="\$SET OBJ MOD"), false, "")
    @test !haskey(sw, "OBLONG") && occursin("initmty.mod reads %OBJ% (OBJ was \"AUTO\" there and is \"MOD\"", m)
    # in any case YES ($IFI at every read): no refusal; and OBJ in another case is MOD too (L427 is $IFI)
    @test c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SET OBLONG Yes\n" * C18_INITMTY])) === nothing
    run = c18_run(; subst=["\$   SET OBJ                   MOD" => "\$   SET OBJ                   Mod"])
    @test c18_table(run)["OBLONG"] == "YES" && c18_refusal(run) === nothing
    # without OBJ MOD an OBLONG NO is the run's own choice
    obj = "\$   SET OBJ                   MOD" => "\$   SET OBJ                   AUTO"
    run = c18_run(; subst=[obj, C18_INITMTY => "\$SET OBLONG NO\n" * C18_INITMTY])
    @test c18_table(run)["OBLONG"] == "NO" && c18_refusal(run) === nothing
    @test !haskey(c18_table(c18_run(; subst=[obj])), "OBLONG")
    # L431: OBLONG with OBJ ALT makes the global VARCOST LIN; the run's own $SET hides it
    alt = "\$   SET OBJ                   MOD" => "\$   SET OBJ                   ALT"
    @test c18_table(c18_run(; subst=[alt, C18_INITMTY => "\$SET OBLONG YES\n" * C18_INITMTY]))["VARCOST"] == "LIN"
    @test !haskey(c18_table(c18_run(; subst=[alt])), "VARCOST")
end

@testset "%CTST% is fixed inside initmty.mod (L426-430): OBJ or OBLONG set after it, or in a DD file" begin
    # the readings on a table: `ctst` and `oblong_yes` (src/coef/coef_cpt.jl)
    @test ctst(Dict("OBJ" => "MOD")) == "**0" && ctst(Dict("OBJ" => "alt")) == "**EPS" && ctst(Dict("OBJ" => "LIN", "OBLONG" => "YES")) == "**EPS"
    @test ctst(Dict("OBJ" => "ALT", "OBLONG" => "Yes")) == "**0" && ctst(Dict("OBJ" => "AUTO")) == "" && ctst(Dict{String,String}()) == ""
    @test oblong_yes(Dict("OBJ" => "Mod")) && oblong_yes(Dict("OBLONG" => "yes")) && !oblong_yes(Dict("OBJ" => "ALT"))
    obj(v) = "\$   SET OBJ                   MOD" => (v === nothing ? "* no OBJ line" : "\$   SET OBJ                   $v")
    ctstmsg(run) = (m = c18_refusal(run); m !== nothing && occursin("initmty.mod L426-430 (%CTST% is", m))
    # the cases run on GAMS 54.6.1 on 31 Dec 2026 (the second reader's objalt_mid, objlin_dd, objalt_then_std, obl_after, oblong_dd)
    run = c18_run(; subst=[obj("AUTO")], before="\$SET OBJ ALT")                   # GAMS: CTST empty; from the table: **EPS
    @test c18_table(run)["OBJ"] == "ALT" && ctstmsg(run)
    @test occursin("%CTST% is \"\" in GAMS", c18_refusal(run)) && occursin("TIMES.jl works out \"**EPS\"", c18_refusal(run))
    run = c18_run(; subst=[obj(nothing)], before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL OBJ LIN\n"))
    @test c18_table(run)["OBJ"] == "LIN" && ctstmsg(run)                           # GAMS: empty; table: **EPS
    run = c18_run(; subst=[obj("ALT")], before="\$SET OBJ STD")                    # GAMS: **EPS; table: empty
    @test c18_table(run)["OBJ"] == "STD" && ctstmsg(run)
    run = c18_run(; subst=[obj("AUTO")], before="\$SET OBLONG YES")                # GAMS: empty; table: **0
    @test ctstmsg(run) && !occursin("initmty.mod L427 (OBLONG is", c18_refusal(run))
    run = c18_run(; subst=[obj("AUTO")], before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL OBLONG YES\n"))
    @test ctstmsg(run)
    # the same lines before initmty.mod: GAMS and the table agree, no stop on %CTST%
    for run in (joinpath(C18_DEMO, "demo12.run"), c18_run(; subst=[obj("ALT")]), c18_run(; subst=[obj("LIN")]), c18_run(; subst=[obj("AUTO")]),
                c18_run(; subst=[obj("AUTO"), C18_INITMTY => "\$SET OBLONG YES\n" * C18_INITMTY]),
                c18_run(; subst=[obj(nothing), C18_INITMTY => "\$SETGLOBAL OBJ LIN\n" * C18_INITMTY]))
        @test !ctstmsg(run)
    end
end

@testset "a control initsys.mod or initmty.mod reads, set by the run after that file (INIT_READ)" begin
    late(run, k) = (m = c18_refusal(run); m !== nothing && occursin(Regex("init(sys|mty)\\.mod reads %$k% \\("), m))
    # the second reader's tstep_mid, GAMS 54.6.1, 31 Dec 2026: $SET TIMESTEP 10 after initmty.mod leaves STEPPED and
    # VAR_UC not set (initmty.mod L446-447), where `stepped` and `var_uc` read the table's TIMESTEP
    @test late(c18_run(; before="\$SET TIMESTEP 10"), "TIMESTEP")
    @test !late(c18_run(; subst=[C18_INITMTY => "\$SET TIMESTEP 10\n" * C18_INITMTY]), "TIMESTEP")
    # an extension's switch after initmty.mod loads nothing (L461-470); a $SETGLOBAL in a DD file is as late
    @test late(c18_run(; before="\$SET ETL YES"), "ETL")
    @test late(c18_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL VALIDATE YES\n")), "VALIDATE")
    @test late(c18_run(; before="\$DROP OBJ"), "OBJ")
    # initsys.mod: the years (L35-43); between initsys.mod and initmty.mod is late for BOTIME, not for OBJ
    @test late(c18_run(; subst=[C18_INITMTY => "\$SET BOTIME 1900\n" * C18_INITMTY]), "BOTIME")
    @test !late(c18_run(; subst=[C18_INITMTY => "\$SET OBJ ALT\n" * C18_INITMTY]), "OBJ")
    # not stopped: the same value again; a $SET inside a DD file (gone when the file ends); a $SETLOCAL; a name the
    # two files do not read (RUN_NAME is set after the DD files in every run file of the suite)
    @test !late(c18_run(; before="\$SET OBJ MOD"), "OBJ")
    @test !late(c18_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SET VALIDATE YES\n")), "VALIDATE")
    @test !late(c18_run(; before="\$SETLOCAL TIMESTEP 10"), "TIMESTEP")
    @test c18_refusal(c18_run(; before="\$SET RUN_NAME other\n\$SET ANNCOST LEV")) === nothing ||
          !occursin("reads %", c18_refusal(c18_run(; before="\$SET RUN_NAME other\n\$SET ANNCOST LEV")))
    @test c18_refusal(joinpath(C18_DEMO, "demo12.run")) === nothing
    # the list against the source: every name of INIT_READ is read by its file
    for (k, n) in TIMES.INIT_READ
        t = read(joinpath(times_source(), n == 1 ? "initsys.mod" : "initmty.mod"), String)
        @test occursin(Regex("%$k%|SET\\s+$k\\b", "i"), t)
    end
end

@testset "\$IF a==b takes one pair of quotes off (G119): gcompare, gif_equal, maindrv_controls, the stop" begin
    # GAMS 54.6.1, 31 Dec 2026: `$IF 'ACT'==ACT` true, `$IFI 'YES' == YES` true, `$IF "'ACT'"==ACT` false
    @test gcompare("'ACT'==ACT", false) == (true, "") && gcompare("'YES' == YES", true) == (true, "")
    @test first(gcompare("\"'ACT'\"==ACT", false)) == false
    @test gcompare("a b==c", false) === nothing
    @test gif_equal("'YES'", "YES") && gif_equal("\"yes\"", "YES"; ci=true) && !gif_equal("yes", "YES") && gif_equal("yes", "YES"; ci=true)
    @test !gif_equal("%STAGES%", "YES") && !gif_equal("", "YES") && !gif_equal("a b", "YES")
    # $SET SENSIS "'YES'": the value is 'YES' with its quotes; GAMS has STAGES Yes after maindrv.mod L34
    c = maindrv_controls(Dict("SENSIS" => "'YES'"))
    @test c["STAGES"] == "Yes" && c["SENSIS"] == "'YES'" && !haskey(c, "OBJANN")
    # $SET STAGES "'YES'": GAMS has STAGES YES, SENSIS NO and OBJANN NO after L36
    c = maindrv_controls(Dict("STAGES" => "'YES'"))
    @test c["STAGES"] == "YES" && c["SENSIS"] == "NO" && c["OBJANN"] == "NO"
    @test report_controls(Dict("STAGES" => "'YES'"))["STAGES"] == "YES"
    c = maindrv_controls(Dict("MACRO" => "'yes'", "TIMESED" => "YES"))
    @test c["MACRO"] == "YES" && c["TIMESED"] == "0"
    # the table keeps the value as GAMS has it
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$SET SENSIS \"'YES'\"\n" * C18_INITMTY]))["SENSIS"] == "'YES'"
    # the stop: a value that keeps quotes of its own, for a name the source tests in a $IF
    names = if_tested_names(times_source())
    @test all(in(names), ("SPINES", "DAMAGE", "STAGES", "SENSIS", "OBJ", "VDA", "PGPRIM")) && !("MYNAME" in names)
    quoted(run) = (m = c18_refusal(run); m !== nothing && occursin("a value that keeps quotes of its own", m))
    for line in ("\$SET SPINES \"'YES'\"", "\$SET DAMAGE \"'NO'\"", "\$SET STAGES \"'YES'\"", "\$SET SENSIS \"'YES'\"",
                 "\$SET ANNCOST '\"LEV\"'")
        @test quoted(c18_run(; subst=[C18_INITMTY => line * "\n" * C18_INITMTY]))
    end
    # not stopped: one pair of quotes (taken off by $SET), PGPRIM (meant to carry quotes), a name the source does not test
    for line in ("\$SET ANNCOST \"LEV\"", "\$SET DAMAGE 'NO'", "\$SET PGPRIM \"'ACT'\"", "\$SET MYNAME \"'x'\"")
        @test !quoted(c18_run(; subst=[C18_INITMTY => line * "\n" * C18_INITMTY]))
    end
end

@testset "\$DROP, \$DROPGLOBAL, \$DROPLOCAL (G120)" begin
    # the second reader's case `drop`, GAMS 54.6.1, 31 Dec 2026: TA unset, TB unset, TC g, TD s, OBJ ALT
    lines = "\$SET TA 1\n\$DROP TA\n\$SETGLOBAL TB 1\n\$DROPGLOBAL TB\n\$SETGLOBAL TC g\n\$SET TC s\n\$DROP TC\n" *
            "\$SETLOCAL TD l\n\$SET TD s\n\$DROPLOCAL TD\n"
    sw = c18_table(c18_run(; subst=[C18_INITMTY => lines * C18_INITMTY]))
    @test !haskey(sw, "TA") && !haskey(sw, "TB") && sw["TC"] == "g" && sw["TD"] == "s"
    sw = c18_table(c18_run(; subst=["\$   SET OBJ                   MOD" => "\$SET OBJ MOD\n\$DROP OBJ\n\$SET OBJ ALT"]))
    @test sw["OBJ"] == "ALT" && !haskey(sw, "OBLONG")
    # without the drops: the values stay (the other direction)
    sw = c18_table(c18_run(; subst=[C18_INITMTY => "\$SET TA 1\n\$SETGLOBAL TB 1\n\$SETGLOBAL TC g\n\$SET TC s\n" * C18_INITMTY]))
    @test sw["TA"] == "1" && sw["TB"] == "1" && sw["TC"] == "s"
    # a name that is not set: no effect, no error
    @test !haskey(c18_table(c18_run(; before="\$DROP NOSUCH\n\$DROPGLOBAL NOSUCH\n\$DROPLOCAL NOSUCH")), "NOSUCH")
    # a $SETLOCAL is dropped in its own file only: seen by no included file before or after
    @test !haskey(c18_table(c18_run(; before="\$SETLOCAL ANNCOST LEV\n\$DROPLOCAL ANNCOST")), "ANNCOST")
    # a global the run set and dropped is no longer the run's: the source's later RPOINT NO (initmty.mod L441) is left out
    @test !haskey(c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL RPOINT YES\n\$DROPGLOBAL RPOINT\n" * C18_INITMTY])), "RPOINT")
    # the run drops a global the source set: the files after it read it as not set; stopped
    m = c18_refusal(c18_run(; before="\$DROPGLOBAL VDA", subst=["\$   SET VDA                   YES " => "* no VDA line"]))
    @test m !== nothing && occursin("\$DROPGLOBAL VDA", m) && occursin("the run drops a global the TIMES source set itself", m)
    @test c18_refusal(c18_run(; before="\$SETGLOBAL MYNAME 1\n\$DROPGLOBAL MYNAME")) === nothing
end

@testset "the run file is the run's own whatever its name (a .gms beside a maindrv.mod)" begin
    dir = mktempdir()
    write(joinpath(dir, "maindrv.mod"), "* a folder that holds a maindrv.mod\n")
    t = read(c18_run(; before="\$SET ANNCOST LEV\n\$SETGLOBAL MID_YEAR YES"), String)
    for n in ("model.run", "model.gms")
        write(joinpath(dir, n), t)
    end
    a, b = run_switches(joinpath(dir, "model.run"); dirs=[C18_DEMO]), run_switches(joinpath(dir, "model.gms"); dirs=[C18_DEMO])
    @test a == b && b["ANNCOST"] == "LEV" && b["MID_YEAR"] == "YES" && b["OBJ"] == "MOD" && b["OBLONG"] == "YES"
end

@testset "TIMESED (setglobs.gms L339; G94)" begin
    # a global TIMESED is set to 0 again by the first file maindrv.mod includes; a $SET of the run file is not
    @test c18_table(c18_run(; before="\$SETGLOBAL TIMESED YES"))["TIMESED"] == "0"
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL TIMESED YES\n" * C18_INITMTY]))["TIMESED"] == "0"
    @test c18_table(c18_run(; before="\$SET TIMESED YES"))["TIMESED"] == "YES"
    @test c18_table(c18_run(; before="\$SET TIMESED NO"))["TIMESED"] == "NO"
    @test c18_table(c18_run(; before="\$SETGLOBAL TIMESED NO"))["TIMESED"] == "0"
    @test c18_table(c18_run(; before="\$SET TIMESED YES\n\$SETGLOBAL TIMESED NO"))["TIMESED"] == "YES"
    @test !haskey(c18_table(c18_run()), "TIMESED")
    # the reader's own compile of setglobs.gms and maindrv.mod L24-41 gives the same value (kept at maindrv.mod L45)
    g = compile_run(c18_run(; before="\$SETGLOBAL TIMESED YES"); dirs=[C18_DEMO], globals=Dict("RUN_NAME" => "demo12"))
    @test gsnap(g).l45["TIMESED"] == "0" == maindrv_controls(maindrv_switches(g))["TIMESED"]
end

@testset "maindrv.mod L25-26, L33-36: the pure function against the reader's compile of those lines" begin
    names = ("TIMESED", "MACRO", "MICRO", "STAGES", "SENSIS", "SPINES", "OBJANN", "VDA", "PUNITS", "PGPRIM")
    function both(before)
        g = try
            compile_run(c18_run(; before); dirs=[C18_DEMO], globals=Dict("RUN_NAME" => "demo12"))
        catch e
            e isa UnportedError || rethrow()
            nothing
        end
        g === nothing && return nothing
        c = maindrv_controls(maindrv_switches(g))
        l45 = gsnap(g).l45
        # MACRO N (initmty.mod L485) and PGPRIM 'ACT' (L138) are the source's own, left out of the table
        return [(k, get(c, k, k == "MACRO" ? "N" : k == "PGPRIM" ? "'ACT'" : nothing), get(l45, k, nothing)) for k in names]
    end
    n = 0
    for before in ("", "\$SET OBJANN YES", "\$SETGLOBAL TIMESED YES", "\$SET MICRO NO", "\$SET PUNITS YES", "\$SETLOCAL STAGES YES",
                   "\$SET SENSIS NO\n\$SET SPINES NO\n\$SET STAGES NO", "\$SET PGPRIM 'FLO'")
        r = both(before)
        r === nothing && continue
        n += 1
        for (k, mine, gams) in r
            @test (k, mine) == (k, gams)
        end
    end
    @test n >= 6
    # the lines themselves, in both directions
    c = maindrv_controls(Dict("STAGES" => "yes", "OBJANN" => "YES", "SENSIS" => "X"))
    @test c["STAGES"] == "YES" && c["SENSIS"] == "NO" && c["OBJANN"] == "NO"                  # L33, L36
    c = maindrv_controls(Dict("SENSIS" => "yes", "OBJANN" => "YES"))
    @test c["STAGES"] == "Yes" && c["SENSIS"] == "yes" && c["OBJANN"] == "YES"                # L34; L36 is case-exact
    c = maindrv_controls(Dict("SENSIS" => "YES", "SPINES" => "Yes"))
    @test c["STAGES"] == "YES" && c["SENSIS"] == "NO" && c["OBJANN"] == "NO"                  # L35 after L34, then L36
    c = maindrv_controls(Dict("STAGES" => "YES", "SENSIS" => "YES"))
    @test c["STAGES"] == "Yes" && c["SENSIS"] == "YES" && !haskey(c, "OBJANN")                # L34 undoes L33's YES
    c = maindrv_controls(Dict("STAGES" => "NO", "OBJANN" => "YES"))
    @test c["STAGES"] == "NO" && c["OBJANN"] == "YES" && !haskey(c, "SENSIS")
    @test maindrv_controls(Dict("MICRO" => "yes"))["TIMESED"] == "YES"                        # L25, on the 0 of setglobs.gms L339
    @test maindrv_controls(Dict("MICRO" => "YES", "TIMESED" => "NO"))["TIMESED"] == "NO"
    @test maindrv_controls(Dict("MICRO" => "NO"))["TIMESED"] == "0"
    c = maindrv_controls(Dict("MACRO" => "Yes", "TIMESED" => "YES"))
    @test c["MACRO"] == "YES" && c["TIMESED"] == "0"                                          # L26
    c = maindrv_controls(Dict("MACRO" => "MSA", "TIMESED" => "YES"))
    @test c["MACRO"] == "MSA" && c["TIMESED"] == "YES"
    @test maindrv_controls(Dict("micro" => "YES"))["TIMESED"] == "YES"                        # names in any case
end

@testset "report_controls: the seven controls of rptmain.mod L14-22 and solsetv.v3 (plan-q42)" begin
    @test REPORT_CONTROLS == ("VDA", "STAGES", "SENSIS", "SPINES", "MACRO", "PUNITS", "PGPRIM")
    r = report_controls(run_switches(joinpath(C18_DEMO, "demo12.run")))
    # PGPRIM 'ACT' (initmty.mod L138) and MACRO N (L485) are GAMS's values in a run that sets neither
    @test r["VDA"] == "YES" && r["PGPRIM"] == "'ACT'" && r["MACRO"] == "N"
    @test all(r[k] === nothing for k in ("STAGES", "SENSIS", "SPINES", "PUNITS"))
    @test report_controls(Dict{String,String}())["PGPRIM"] == "'ACT'" && report_controls(Dict("MACRO" => "MSA"))["MACRO"] == "MSA"
    # VDA is YES from initmty.vda L8 without a line of the run; a $SETLOCAL changes nothing; a $SET hides it
    vda = "\$   SET VDA                   YES "
    @test report_controls(c18_table(c18_run(; subst=[vda => "* no VDA line"])))["VDA"] == "YES"
    @test report_controls(c18_table(c18_run(; subst=[vda => "\$SETLOCAL VDA NO"])))["VDA"] == "YES"
    @test report_controls(c18_table(c18_run(; subst=[vda => "\$SETGLOBAL VDA NO"])))["VDA"] == "YES"     # before initmty.vda L8
    @test report_controls(c18_table(c18_run(; subst=[vda => "\$SET VDA NO"])))["VDA"] == "NO"
    @test report_controls(c18_table(c18_run(; before="\$SETGLOBAL VDA NO")))["VDA"] == "YES"             # hidden by the run's $SET
    @test report_controls(c18_table(c18_run(; subst=[vda => "* no VDA line"], before="\$SETGLOBAL VDA NO")))["VDA"] == "NO"
    # STAGES, SENSIS, SPINES after maindrv.mod L33-36
    r = report_controls(c18_table(c18_run(; subst=[C18_INITMTY => "\$SET SENSIS YES\n" * C18_INITMTY])))
    @test r["STAGES"] == "Yes" && r["SENSIS"] == "YES"
    r = report_controls(c18_table(c18_run(; before="\$SET STAGES yes\n\$SET SENSIS maybe")))
    @test r["STAGES"] == "YES" && r["SENSIS"] == "NO"
    r = report_controls(c18_table(c18_run(; before="\$SETLOCAL STAGES YES")))
    @test r["STAGES"] === nothing
    r = report_controls(c18_table(c18_run(; before="\$SET PUNITS \"YES\"\n\$SET PGPRIM 'FLO'")))
    @test r["PUNITS"] == "YES" && r["PGPRIM"] == "FLO"
    @test report_controls(Dict("MACRO" => "yes"))["MACRO"] == "YES"                                       # maindrv.mod L26
end

@testset "the DSC extension (initmty.mod L453, L467; init_ext.dsc L15-23; G95)" begin
    @test c18_refusal(c18_run()) === nothing                         # $SET DSCAUTO YES: L453 sets the global DSC YES
    dsl = "\$   SET DSCAUTO               YES "
    dsa = dsl => "* no DSCAUTO line"
    @test c18_refusal(c18_run(; subst=[dsa])) === nothing            # not loaded, in GAMS and in TIMES.jl
    @test !haskey(c18_table(c18_run(; subst=[dsa])), "DSC")
    # the run file's own $SET DSC YES on a model without PRC_DSCNCAP: it hides the global NO of init_ext.dsc L23
    m = c18_refusal(c18_run(; subst=[dsl => "\$SET DSC YES"]))
    @test m !== nothing && occursin("init_ext.dsc L15-23 (DSC set YES by the run file's own \$SET", m)
    # in another case GAMS stops at compile time (initmty.dsc L9, `$IF NOT %DSC%==YES $ABORT`), and so does the reader
    @test_throws DDSyntaxError c18_refusal(c18_run(; subst=[dsl => "\$SET DSC yes"]))
    # a $SETGLOBAL DSC YES before initmty.mod loads the extension, and init_ext.dsc's global NO is read: no refusal
    @test c18_refusal(c18_run(; subst=[dsl => "\$SETGLOBAL DSC YES"])) === nothing
    # ... after initmty.mod it does not load it (L467 is past), but TIMES.jl would run init_ext.dsc
    m = c18_refusal(c18_run(; subst=[dsa], before="\$SETGLOBAL DSC YES"))
    @test m !== nothing && occursin("initmty.mod L453, L467 (the DSC extension: GAMS did not load it", m)
    # DSCAUTO YES with the run's own $SET DSC NO: L453's global YES is hidden at L467
    m = c18_refusal(c18_run(; subst=[dsl => "\$   SET DSCAUTO               YES \n\$SET DSC NO"]))
    @test m !== nothing && occursin("initmty.mod L453, L467 (the DSC extension: GAMS did not load it", m)
    # DSCAUTO set YES after initmty.mod: L453 is past
    m = c18_refusal(c18_run(; subst=[dsa], before="\$SET DSCAUTO YES"))
    @test m !== nothing && occursin("initmty.mod L453, L467", m)
    # L453 is case-exact: DSCAUTO Yes loads nothing, in GAMS and in TIMES.jl
    @test c18_refusal(c18_run(; subst=[dsl => "\$   SET DSCAUTO               Yes "])) === nothing
end

@testset "RETIRE under PGPRIM ACT (initmty.mod L454; G93)" begin
    @test c18_refusal(c18_run(; before="\$SET RETIRE YES")) === nothing
    @test c18_refusal(c18_run(; before="\$SET RETIRE yes")) === nothing                  # every read is $IFI
    m = c18_refusal(c18_run(; before="\$SET RETIRE NO"))                                  # hides L454's global YES
    @test m !== nothing && occursin("initmty.mod L454 (RETIRE is \"NO\" where GAMS reads it", m)
    @test c18_refusal(c18_run(; before="\$SETLOCAL RETIRE NO")) === nothing              # not seen
    # a $SETGLOBAL RETIRE NO before initmty.mod is replaced by L454; after it, it replaces L454's
    @test c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SETGLOBAL RETIRE NO\n" * C18_INITMTY])) === nothing
    @test occursin("initmty.mod L454", something(c18_refusal(c18_run(; before="\$SETGLOBAL RETIRE NO")), ""))
end

@testset "the extended QA checks (pp_qack.mod L212-213): GAMS and TIMES.jl read the same three values" begin
    # until change 18 these run files stopped (#223 d1): TIMES.jl read VDA, XTQA and DEBUG from the run file's lines
    qa(sw) = uppercase(get(sw, "VDA", "")) == "YES" && (uppercase(get(sw, "XTQA", "")) == "YES" || uppercase(get(sw, "DEBUG", "")) == "YES")
    vda = "\$   SET VDA                   YES " => "* no VDA line"
    xn = "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO"
    dy = "\$   SET DEBUG                 NO" => "\$   SET DEBUG                 YES"
    xq = "\$   SET XTQA                  YES"
    for (subst, runs) in (([vda], true),                       # no VDA line: YES from initmty.vda L8; both run
                          ([vda, xn], false),                  # XTQA NO: both skip
                          ([vda, xn, dy], true),               # DEBUG YES: both run (L212)
                          ([xq => "\$   SET XTQA                  \"YES\""], true),      # quotes taken off: both run
                          ([xn, "\$   SET DEBUG                 NO" => "\$   SET DEBUG                 \"YES\""], true),
                          ([xq => "\$   SET XTQA                  \"NO\""], false))
        run = c18_run(; subst)
        @test c18_refusal(run) === nothing
        @test qa(c18_table(run)) == runs
    end
    @test qa(c18_table(c18_run(; subst=[xn], after="\$SET XTQA \"YES\""))) == false          # after maindrv.mod: not seen
end

@testset "a file that never includes maindrv.mod is read to its end" begin
    dir = mktempdir()
    f = joinpath(dir, "t.run")
    write(f, "\$SET VDA YES\n* \$SET NOT THIS\n\$ SETGLOBAL SYSPREFIX ''\n\$SETLOCAL DAMAGE NO\n\$SET OBJ \"LIN\"\n\$BATINCLUDE none.dd\n")
    sw = run_switches(f)
    @test sw == Dict("VDA" => "YES", "SYSPREFIX" => "", "OBJ" => "LIN")
end

@testset "an extension named as an argument of initmty.mod" begin
    run = c18_run(; subst=[C18_INITMTY => "\$BATINCLUDE initmty.mod STC\n"])
    @test_throws ArgumentError c18_table(run)                         # initmty.stc L10 sets the global STAGES: the table stops
    @test occursin("initmty.mod L473, L476", something(c18_refusal(run), ""))        # and the run stops (change 8)
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$BATINCLUDE initmty.mod VDA\n"])) == c18_table(c18_run())
end
