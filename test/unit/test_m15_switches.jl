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
             oblong_yes, if_tested_names, times_file, gif_quoted, TIMES_SOURCE_FILES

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

@testset "demo12: the table is the run's own lines, with the source's globals" begin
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
    @test sw["VAR_UC_SCOPE"] == "SET"        # how the run set VAR_UC, for `var_uc_value` (M1.5 change 25)
    @test length(sw) == 17
    # GAMS's licence level is an entry only when it is not 0; level 2 changes nothing else here (the run's own $SET VAR_UC YES)
    @test run_switches(run; licence_level=2) == merge(sw, Dict("SYSTEM.LICENSELEVEL" => "2"))
    # neither entry reaches the tables made from this one for maindrv.mod's own lines and for the report code
    bare = filter(p -> !(p.first in ("VAR_UC_SCOPE", "SYSTEM.LICENSELEVEL")), sw)
    @test report_controls(bare) == report_controls(run_switches(run; licence_level=2))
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
    # SENSIS alone: initmty.mod L435-437 bring in initmty.stc, whose global STAGES YES the run did not set: in the table
    # since M1.5 change 26 (test_m15_source_globals.jl)
    # (SENSIS is set before initmty.mod: set after it, GAMS cannot compile the run, error 75 in prep_ext.stc)
    sw = c18_table(c18_run(; subst=[C18_INITMTY => "\$SET SENSIS YES\n" * C18_INITMTY]))
    @test sw["SENSIS"] == "YES" && sw["STAGES"] == "YES"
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
    # a value with a blank, without OBJ MOD (the second reader's m2_obl_blank, GAMS 54.6.1, 31 Dec 2026): the
    # unquoted test of initmty.mod L429 reads YES (%CTST% is `**0`), the quoted tests of the files after it do not.
    # The message says what each line reads, and no longer that the later files read YES
    sw, m = check(c18_run(; subst=[auto, C18_INITMTY => "\$SET OBLONG \"YES \"\n" * C18_INITMTY]), true, "**0")
    @test sw["OBLONG"] == "YES " && !oblong_yes(sw)
    @test occursin("initmty.mod L429, written %OBLONG%==YES, reads OBLONG as YES, while for the files after it the test is " *
                   "written '%OBLONG%'==YES (ppmain.mod L159, coef_alt.lin L80, L148) or '%OBLONG%%OBJ%'==YESALT (eqobj.mod L59, " *
                   "coef_alt.lin L43), which is false for this value; " *
                   "TIMES.jl reads it as not YES", m)
    @test !occursin("the GAMS files after it read OBLONG as", m)
    @test gif_quoted("YES ") == gif_quoted("\"YES\"") == "is false for this value"
    @test gif_quoted("'YES'") == "GAMS cannot compile for this value (error 409)"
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
    # A $SET in a file of the run that itself includes maindrv.mod is still there at that line (the second reader's
    # t_pgprim, t_etl, t_botime, GAMS 54.6.1, 31 Dec 2026: PGPRIM NRG with RETIRE YES, ETL YES with EXTEND `VDA`,
    # BOTIME 1960): stopped, as the same line in the run file is
    function tail_run(lines)         # demo12.run with its include of maindrv.mod moved into tail.dd, after `lines`
        run = c18_run()
        t = read(run, String)
        m = last(collect(eachmatch(r"^\$\s*BATINCLUDE\s+maindrv\.mod[^\n]*"im, t)))
        write(joinpath(dirname(run), "tail.dd"), lines * "\n" * m.match * "\n")
        write(run, replace(t, m.match => "\$BATINCLUDE tail.dd"))
        return run
    end
    @test late(tail_run("\$SET PGPRIM NRG"), "PGPRIM")
    @test late(tail_run("\$SET ETL YES"), "ETL")
    @test late(tail_run("\$SET BOTIME 1900"), "BOTIME")
    @test occursin("PGPRIM was \"'ACT'\" there and is \"NRG\" where the run reaches maindrv.mod; the first line of the run after " *
                   "initmty.mod that sets or drops PGPRIM, local values apart, is tail.dd L1:",
                   c18_refusal(tail_run("\$SET PGPRIM NRG")))
    # not stopped there: the same value again, a name the two files do not read, and a plain move of the include
    @test !late(tail_run("\$SET OBJ MOD"), "OBJ")
    @test c18_refusal(tail_run("\$SET ANNCOST LEV")) === nothing && c18_refusal(tail_run("* nothing")) === nothing
    @test c18_table(tail_run("\$SET ANNCOST LEV"))["ANNCOST"] == "LEV"
    # A DD file after initmty.mod with $SET X v and then $SETGLOBAL X v (m1_ddscoped_pg, _etl, _fix: GAMS has the
    # later value with RETIRE YES, EXTEND `VDA`, STEPPED not set): the value before is the one before the file's
    # own $SET, not that $SET
    dd(lines) = c18_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => lines))
    @test late(dd("\$SET PGPRIM NRG\n\$SETGLOBAL PGPRIM NRG\n"), "PGPRIM")
    @test late(dd("\$SET ETL YES\n\$SETGLOBAL ETL YES\n"), "ETL")
    @test late(dd("\$SET FIXBOH 2030\n\$SETGLOBAL FIXBOH 2030\n"), "FIXBOH")
    @test occursin("PGPRIM was \"'ACT'\" there and is \"NRG\" where the run reaches maindrv.mod; the first line of the run after " *
                   "initmty.mod that sets or drops PGPRIM, local values apart, is extra.dd L1:",
                   c18_refusal(dd("\$SET PGPRIM NRG\n\$SETGLOBAL PGPRIM NRG\n")))
    # the message names the first line after initmty.mod, which need not be the one that changed the value (the third
    # reader's m6b_noop_then: a $DROP of a name that is not set, then the $SETGLOBAL of the run file)
    @test occursin("that sets or drops TIMESTEP, local values apart, is extra.dd L1:",
                   c18_refusal(c18_run(; before="\$BATINCLUDE extra.dd\n\$SETGLOBAL TIMESTEP 5", files=Dict("extra.dd" => "\$DROP TIMESTEP\n"))))
    # not stopped: the global the DD file sets is hidden by the run file's own $SET OBJ MOD, as before the file
    @test !late(dd("\$SET OBJ ALT\n\$SETGLOBAL OBJ ALT\n"), "OBJ")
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
    # blanks and tabs go, no other character: a no-break space stays (GAMS 54.6.1, 2 Jan 2027: false, and it compiles)
    @test gif_equal("YES\t", "YES") && gif_equal("\t 'YES' \t", "YES") && !gif_equal("YES\u00a0", "YES") && !gif_equal("\u00a0YES", "YES")
    @test gcompare("'YES\t'==YES", false) == (false, "") && gcompare("YES\t==\tYES\t\$SET A", false) == (true, "\$SET A")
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
    # the message: what GAMS 54.6.1 did with the two kinds of quotes, not "cannot compile" for both
    m = c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SET ANNCOST '\"LEV\"'\n" * C18_INITMTY]))
    @test occursin("error 409 on ''YES''==YES, and compiles '\"YES\"'==YES as false", m) && !occursin("and cannot compile", m)
    # SOLMIP with a blank (the second reader's w_solmip_blank): solve.mod L31 is written '%SOLMIP%'==YES, false in
    # GAMS for "YES "; the stop stays, and its message no longer says that L31 makes a MIP
    m = c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SET SOLMIP \"YES \"\n" * C18_INITMTY]))
    @test occursin("solve.mod L31 (SOLMIP is \"YES \"", m) && occursin("which is false for this value: L31 does not make GAMS's solve a MIP for it", m) &&
          occursin("this one too", m) && !occursin("L31 makes the method a MIP", m)
    m = c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SET SOLMIP \"'YES'\"\n" * C18_INITMTY]))      # GAMS: error 409 at L31
    @test occursin("solve.mod L31 (SOLMIP is \"'YES'\"", m) && !occursin("L31 makes the method a MIP", m) &&
          occursin("which GAMS cannot compile for this value (error 409): L31 does not make GAMS's solve a MIP for it", m)
    m = c18_refusal(c18_run(; subst=[C18_INITMTY => "\$SET SOLMIP YES\n" * C18_INITMTY]))
    @test occursin("solve.mod L31 (SOLMIP YES: L31 makes the method a MIP", m) && !occursin("this one too", m)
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
    # $DROP takes only the scoped value of the file that holds the line (the second reader's m3_dropdd_pre and
    # m3_dropdd, GAMS 54.6.1, 31 Dec 2026: in a DD file it leaves the run file's $SET TA, the $SET TB over a global
    # and $SET OBJ in place, before initmty.mod and after it; its $DROPGLOBAL does take the global)
    sets = "\$SET TA run\n\$SETGLOBAL TB g\n\$SET TB s\n\$SETGLOBAL TC g\n"
    drops = Dict("x.dd" => "\$DROP TA\n\$DROP TB\n\$DROP OBJ\n\$DROPGLOBAL TC\n")
    for run in (c18_run(; subst=[C18_INITMTY => sets * "\$BATINCLUDE x.dd\n" * C18_INITMTY], files=drops),
                c18_run(; subst=[C18_INITMTY => sets * C18_INITMTY], before="\$BATINCLUDE x.dd", files=drops))
        sw = c18_table(run)
        @test sw["TA"] == "run" && sw["TB"] == "s" && sw["OBJ"] == "MOD" && sw["OBLONG"] == "YES" && !haskey(sw, "TC")
        @test c18_refusal(run) === nothing            # nothing changed for initmty.mod: neither the %CTST% nor the late stop
    end
    # an included file drops its own $SET: the including file's value shows again, for the file and its own includes
    sw = c18_table(c18_run(; subst=[C18_INITMTY => "\$SET TA run\n\$BATINCLUDE x.dd\n" * C18_INITMTY],
                           files=Dict("x.dd" => "\$SET TA kid\n\$IF %TA%==kid \$SETGLOBAL TK1 kid\n\$DROP TA\n" *
                                                "\$IF %TA%==run \$SETGLOBAL TK2 run\n\$BATINCLUDE y.dd\n",
                                      "y.dd" => "\$IF %TA%==run \$SETGLOBAL TK3 run\n\$DROP TA\n\$IF %TA%==run \$SETGLOBAL TK4 run\n")))
    @test sw["TA"] == "run" && sw["TK1"] == "kid" && sw["TK2"] == "run" && sw["TK3"] == "run" && sw["TK4"] == "run"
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

@testset "a file of the run beside maindrv.mod is the run's own (TIMES_SOURCE_FILES)" begin
    # the list is the file list of the pinned source
    src = times_source()
    there = Set(lowercase(f) for f in readdir(src) if isfile(joinpath(src, f)) && !startswith(f, "."))
    @test length(TIMES_SOURCE_FILES) == 257
    @test sort!(collect(setdiff(TIMES_SOURCE_FILES, there))) == String[]       # every name is a file of the source
    @test sort!(collect(setdiff(there, TIMES_SOURCE_FILES))) == String[]       # and every file of the source is named
    @test times_file(joinpath(src, "initmty.mod")) && times_file(joinpath(src, "setglobs.gms"))
    dir = mktempdir()
    foreach(n -> write(joinpath(dir, n), "* a file\n"), ("maindrv.mod", "INITMTY.MOD", "opts.inc", "scen.dds", "scen2.dd", "model.gms", "other.mod"))
    @test times_file(joinpath(dir, "maindrv.mod")) && times_file(joinpath(dir, "INITMTY.MOD"))
    @test !any(n -> times_file(joinpath(dir, n)), ("opts.inc", "scen.dds", "scen2.dd", "model.gms", "other.mod"))
    @test !times_file(joinpath(mktempdir(), "initmty.mod"))                     # no maindrv.mod in the folder
    # The second reader's model3.run (GAMS 54.6.1, 31 Dec 2026: TA dds, TB dd, DAMAGE NO, TIMESTEP 5, STEPPED not set,
    # with a maindrv.mod in the folder and without): the globals of a .dds and an .inc file beside maindrv.mod reach
    # the table, and the stops see those files
    files = Dict("scen.dds" => "\$SETGLOBAL TA dds\n", "scen2.dd" => "\$SETGLOBAL TB dd\n", "opts.inc" => "\$SETGLOBAL DAMAGE NO\n",
                 "late.dds" => "\$SETGLOBAL TIMESTEP 5\n", "quiet.dds" => "* nothing\n")
    top = "\$BATINCLUDE scen.dds\n\$BATINCLUDE scen2.dd\n\$BATINCLUDE opts.inc"
    # the run in a folder of its own, and the run inside a copy of the TIMES source (a folder that holds maindrv.mod)
    inside_dir = mktempdir()                       # one copy of the source, used by each case in turn
    foreach(f -> isfile(joinpath(src, f)) && !startswith(f, ".") && cp(joinpath(src, f), joinpath(inside_dir, f)), readdir(src))
    function m7_run(inside; before, more=Dict{String,String}())
        run = c18_run(; top, before, files=merge(files, more))
        inside || return run
        foreach(f -> cp(joinpath(dirname(run), f), joinpath(inside_dir, f); force=true), readdir(dirname(run)))
        return joinpath(inside_dir, "demo12.run")
    end
    for inside in (false, true)
        run = m7_run(inside; before="\$BATINCLUDE late.dds")
        @test times_file(joinpath(dirname(run), "initmty.mod")) == inside && !times_file(joinpath(dirname(run), "opts.inc"))
        sw = c18_table(run)
        @test sw["TA"] == "dds" && sw["TB"] == "dd" && sw["DAMAGE"] == "NO" && sw["TIMESTEP"] == "5"
        m = c18_refusal(run)
        @test m !== nothing && occursin("initmty.mod reads %TIMESTEP% (TIMESTEP was not set there and is \"5\"", m) &&
              occursin("after initmty.mod that sets or drops TIMESTEP, local values apart, is late.dds L1:", m)
        run = m7_run(inside; before="\$BATINCLUDE quiet.dds")
        @test c18_refusal(run) === nothing
        @test c18_table(run) == merge(c18_table(joinpath(C18_DEMO, "demo12.run")), Dict("TA" => "dds", "TB" => "dd", "DAMAGE" => "NO"))
        # a name the source sets itself (#223 d3), and a $DROPGLOBAL of a global the source set
        m = c18_refusal(m7_run(inside; before="\$BATINCLUDE quiet.dds", more=Dict("opts.inc" => "\$SETGLOBAL G2X6 YES\n")))
        @test m !== nothing && occursin("%G2X6% set by opts.inc L1", m)
        m = c18_refusal(m7_run(inside; before="\$BATINCLUDE quiet.dds", more=Dict("quiet.dds" => "\$DROPGLOBAL RETIRE\n")))
        @test m !== nothing && occursin("\$DROPGLOBAL RETIRE at quiet.dds L1 (the run drops a global the TIMES source set itself", m)
        # a value that keeps quotes of its own, set as a global by such a file
        m = c18_refusal(m7_run(inside; before="\$BATINCLUDE quiet.dds", more=Dict("opts.inc" => "\$SETGLOBAL SPINES \"'YES'\"\n")))
        @test m !== nothing && occursin("the \$IF lines that test %SPINES% (SPINES is \"'YES'\"", m)
    end
    # Whose file it is cannot be told: a file beside maindrv.mod, under a name that is not the source's, included
    # by a file of TIMES's own. It stops where it sets or drops a global; the table alone takes it as the run's
    function hooked(hook, hook2="* nothing\n")
        dir = mktempdir()
        write(joinpath(dir, "maindrv.mod"), "* a folder that holds a maindrv.mod\n")
        write(joinpath(dir, "initsys.mod"), "\$BATINCLUDE hook.inc\n")
        write(joinpath(dir, "hook.inc"), hook)
        write(joinpath(dir, "hook2.inc"), hook2)
        write(joinpath(dir, "m.run"), "\$BATINCLUDE initsys.mod\n\$BATINCLUDE maindrv.mod mod\n")
        return joinpath(dir, "m.run")
    end
    m = c18_refusal(hooked("\$SETGLOBAL TA hook\n"))
    @test m !== nothing && occursin("\$SETGLOBAL TA at hook.inc L1 (hook.inc sits in the folder of maindrv.mod, is not a file of " *
                                    "TIMES v4.9.8 and is read from inside the TIMES file initsys.mod: TIMES.jl cannot tell", m)
    # the same one level further down: a file under another name that such a file includes
    m = c18_refusal(hooked("\$BATINCLUDE hook2.inc\n", "\$SETGLOBAL TA hook2\n"))
    @test m !== nothing && occursin("\$SETGLOBAL TA at hook2.inc L1 (hook2.inc sits in the folder of maindrv.mod", m) &&
          occursin("read from inside the TIMES file initsys.mod", m)
    @test c18_refusal(hooked("\$BATINCLUDE hook2.inc\n", "\$SET TA hook2\n")) === nothing
    m = c18_refusal(hooked("\$SETGLOBAL TA hook\n\$DROPGLOBAL TA\n"))
    @test m !== nothing && occursin("\$SETGLOBAL TA at hook.inc L1", m)
    @test c18_refusal(hooked("\$SET TA hook\n\$SETLOCAL TB hook\n\$DROPGLOBAL NOSUCH\n")) === nothing
    @test run_switches(hooked("\$SETGLOBAL TA hook\n"))["TA"] == "hook"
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
    @test_throws ArgumentError c18_table(run)                         # STC joins %EXTEND%, which the table does not hold: it stops
    @test occursin("initmty.mod L473, L476", something(c18_refusal(run), ""))        # and the run stops (change 8)
    @test c18_table(c18_run(; subst=[C18_INITMTY => "\$BATINCLUDE initmty.mod VDA\n"])) == c18_table(c18_run())
end
