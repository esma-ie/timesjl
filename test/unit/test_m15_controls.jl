# M1.5 change 8: the run options the DD reader refuses (src/dd/controls.jl; #223 d1 to d4, James,
# 19 Dec 2026). Each refusal is checked on TIMES_Demo's demo12.run (CC BY 4.0, the pinned download)
# with one line added or changed, together with the near miss the GAMS test lets through: `$IF a==b`
# is case-exact, `$IFI` is not. The lines of the TIMES source each message cites are checked in the
# pinned TIMES v4.9.8 source.
using Test
using TIMES: compile_run, GamsCompile, stages_at_init_ext, times_demo_dir, times_source, UnportedError, DDSyntaxError, UNGUARDED_GLOBALS,
             INITMTY_ARGS, cite_lines

const C8_DEMO = times_demo_dir()
const C8_PF = normpath(joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_pf"))

"""
demo12.run in a new folder, with `before` written just before `\$ BATINCLUDE maindrv.mod` and `after`
on the line after it, the replacements `subst` made first, and the extra files `files` beside it.
Returns the run file's path.
"""
function c8_run(; before="", after="", subst=Pair{String,String}[], files=Dict{String,String}(),
                from=joinpath(C8_DEMO, "demo12.run"))
    dir = mktempdir()
    t = replace(read(from, String), "\r\n" => "\n")
    for p in subst
        occursin(first(p), t) || error("not in the run file: $(first(p))")
        t = replace(t, p)
    end
    i = last(collect(eachmatch(r"^\$\s*BATINCLUDE\s+maindrv\.mod"im, t))).offset
    j = something(findnext('\n', t, i), lastindex(t))
    t = t[1:prevind(t, i)] * before * "\n" * t[i:j] * (t[j] == '\n' ? "" : "\n") * after * "\n" * t[nextind(t, j):end]
    write(joinpath(dir, basename(from)), t)
    foreach(((n, s),) -> write(joinpath(dir, n), s), files)
    return joinpath(dir, basename(from))
end

c8_compile(run; dirs=[C8_DEMO], full=false) =
    compile_run(run; dirs=[dirname(run); dirs], full, globals=Dict("RUN_NAME" => "demo12"))

"The message of the UnportedError the compile stops with, or nothing when it compiles."
function c8_refusal(run; kw...)
    try
        c8_compile(run; kw...)
        return nothing
    catch e
        e isa UnportedError || rethrow()
        return e.what
    end
end

c8_refused(run, needle; kw...) = (m = c8_refusal(run; kw...); m !== nothing && occursin(needle, m))
c8_passes(run; kw...) = c8_refusal(run; kw...) === nothing

@testset "demo12 and the pf case compile with none of the refused options" begin
    @test c8_passes(c8_run())
    @test c8_passes(c8_run(; from=joinpath(C8_PF, "demo12_pf.run")); dirs=[C8_DEMO, C8_PF])
end

@testset "#223 d3: the 17 names the source sets with \$SETGLOBAL and leaves open to the run (16 unguarded; CTST's guard stops a \$SET only)" begin
    @test length(UNGUARDED_GLOBALS) == 17
    # each cited line of the TIMES source sets the name with $SETGLOBAL
    src = times_source()
    for (k, lines) in UNGUARDED_GLOBALS, (f, l) in lines
        @test occursin(Regex("SETGLOBAL\\s+$k\\b", "i"), readlines(joinpath(src, f))[l])
    end
    @test cite_lines(UNGUARDED_GLOBALS["CTST"]) == "initmty.mod L426, L428, L429, L430; setglobs.gms L367, L369"
    # set by the run file, in any form that is compiled
    for (k, line) in (("CTST", "\$SET CTST **0"), ("OBMAC", "\$SETGLOBAL OBMAC YES"), ("INVLIF", "\$SETLOCAL INVLIF TLIFE"),
                      ("G2X6", "\$IF NOT SET ZZZ \$SETGLOBAL G2X6 YES"), ("PRF", "\$EVAL PRF 1"),
                      ("SYSPREFIX", "\$SET TMPX '1' SETGLOBAL SYSPREFIX X"))
        m = c8_refusal(c8_run(; before=line))
        @test m !== nothing && occursin("%$k% set by demo12.run L", m) && occursin("#223 d3", m) &&
              occursin(cite_lines(UNGUARDED_GLOBALS[k]), m)
    end
    # set by a DD file: named with its line
    m = c8_refusal(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "* a DD file\n\$SETGLOBAL DFLBL '0'\n")))
    @test m !== nothing && occursin("%DFLBL% set by extra.dd L2", m) && occursin("initmty.mod L367", m)
    # CTST: setglobs.gms L367-368 stops a run file's $SET; a $SETGLOBAL after initmty.mod is kept (L367, L369)
    for line in ("\$SET CTST **0", "\$SETGLOBAL CTST **0")
        m = c8_refusal(c8_run(; before=line))
        @test m !== nothing && occursin("setglobs.gms L367-368 stops a run file's own \$SET CTST", m) &&
              occursin("L369 puts it back", m) && !occursin("does not guard", m)
    end
    # the message says only that the run sets an unguarded name, true also of forms GAMS never takes
    # (a run file's $SETLOCAL, a $SET in a DD file, a name the source sets again later)
    for (before, files) in (("\$SETLOCAL DECLIF TLIFE", Dict{String,String}()),
                            ("\$BATINCLUDE extra.dd", Dict("extra.dd" => "\$SET CL '1'\n")))
        m = c8_refusal(c8_run(; before, files))
        @test m !== nothing && occursin("does not guard; the DD reader stops when the run sets one, #223 d3", m) &&
              !occursin("would take", m)
    end
    # behind a false $IF: not compiled, not refused
    @test c8_passes(c8_run(; before="\$IF SET ZZZ \$SET OBMAC YES"))
    # GAMS's own guard (setglobs.gms L355-357) stops a run file's $SET SCUM (the 14 guarded names)
    e = try c8_compile(c8_run(; before="\$SET SCUM 1"); full=true); nothing catch x; x end
    @test e isa DDSyntaxError && occursin("setglobs.gms:357", sprint(showerror, e)) && occursin("SCUM", sprint(showerror, e))
end

@testset "#223 d4 MERGE, d2 ERR_ABORT: as GAMS tests them" begin
    @test c8_refused(c8_run(; before="\$SET MERGE yes"), "maindrv.mod L83, L112-113 (MERGE YES")       # $IFI
    @test c8_passes(c8_run(; before="\$SET MERGE NO"))
    @test c8_refused(c8_run(; before="\$SET ERR_ABORT NO"), "err_stat.mod L47, L65 (ERR_ABORT NO")     # $IF, case-exact
    @test c8_passes(c8_run(; before="\$SET ERR_ABORT no"))
    @test c8_passes(c8_run(; before="\$SET ERR_ABORT YES"))
    # before initsys.mod: its own `$SET ERR_ABORT YES` (L174) is scoped to initsys.mod and gone at its end (G62),
    # so the run file's NO is what err_stat.mod reads
    ini = "\$SET BOTIME 1960\n\$BATINCLUDE initsys.mod"
    @test c8_refused(c8_run(; subst=[ini => "\$SET ERR_ABORT NO\n" * ini]), "err_stat.mod L47, L65 (ERR_ABORT NO")
    # forms err_stat.mod never sees: a $SETLOCAL of the run file, a $SET inside a DD file
    @test c8_passes(c8_run(; before="\$SETLOCAL ERR_ABORT NO"))
    @test c8_passes(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SET ERR_ABORT NO\n")))
    @test c8_refused(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL ERR_ABORT NO\n")), "ERR_ABORT NO")
    @test c8_passes(c8_run(; after="\$SET MERGE YES"))                     # after maindrv.mod: not read
end

@testset "#223 d1: the solve type, the user's hooks, DATAGDXI" begin
    @test c8_refused(c8_run(; before="\$SET MIXLP MI"), "solve.mod L24, L32 (MIXLP")
    @test c8_passes(c8_run(; before="\$SET MIXLP ''"))
    # the method is '%MIXLP%%NONLP%P' (solve.mod L32): only a method other than LP is refused
    @test c8_passes(c8_run(; before="\$SET MIXLP L"))                       # USING LP
    @test c8_passes(c8_run(; before="\$SET NONLP l"))                       # USING lP: LP
    @test c8_refused(c8_run(; before="\$SET MIXLP RMI"), "L32 makes the method RMIP, not LP")
    @test c8_refused(c8_run(; before="\$SET NONLP NL"), "solve.mod L25, L32 (NONLP")
    @test c8_refused(c8_run(; before="\$SET SOLMIP YES"), "solve.mod L31 (SOLMIP YES")
    @test c8_passes(c8_run(; before="\$SET SOLMIP yes"))
    @test c8_refused(c8_run(; before="\$SET GAMS_CGI WWW"), "maindrv.mod L50, solve.mod L44 (GAMS_CGI WWW")
    @test c8_passes(c8_run(; before="\$SET GAMS_CGI www"))
    # demo12.run sets DATAGDX YES: setglobs.gms L13 lets the run through to L21
    @test c8_refused(c8_run(; before="\$SET DATAGDXI YES"), "setglobs.gms L13, L21 (DATAGDXI YES")
    @test c8_passes(c8_run(; before="\$SET DATAGDXI NO"))
    @test c8_passes(c8_run(; before="\$SET DATAGDXI yes"))                  # L21 is case-exact
    # third reading B1: without DATAGDX YES where setglobs.gms reads it, L13 jumps over L21
    dg = "\$   SET DATAGDX               YES"
    im = "\$BATINCLUDE initmty.mod\n"
    @test c8_passes(c8_run(; subst=[dg => "\$   SET DATAGDX               NO"], before="\$SET DATAGDXI YES"))
    @test c8_passes(c8_run(; subst=[dg => "* no DATAGDX line"], before="\$SET DATAGDXI YES"))   # after initmty.mod: L489 not reached
    @test c8_passes(c8_run(; subst=[dg => "\$   SET DATAGDX               yes"], before="\$SET DATAGDXI YES"))   # L13 is case-exact
    # before initmty.mod, DATAGDXI YES makes the global DATAGDX YES (initmty.mod L489) ...
    @test c8_refused(c8_run(; subst=[dg => "* no DATAGDX line", im => "\$SET DATAGDXI YES\n" * im]), "setglobs.gms L13, L21 (DATAGDXI YES")
    # ... which a run file's own $SET DATAGDX NO hides (G62)
    @test c8_passes(c8_run(; subst=[dg => "\$   SET DATAGDX               NO", im => "\$SET DATAGDXI YES\n" * im]))
end

@testset "#223 d1: VDA and XTQA" begin
    vda = "\$   SET VDA                   YES "
    m = c8_refusal(c8_run(; subst=[vda => "\$   SET VDA                   Yes "]))
    @test m !== nothing && occursin("eqmain.mod L23, uc_cap.mod L36 (VDA is \"Yes\"", m) && occursin("GAMS includes the VDA equations", m)
    m = c8_refusal(c8_run(; subst=[vda => "\$   SET VDA                   NO "]))
    @test m !== nothing && occursin("eqmain.mod L23, uc_cap.mod L36 (VDA is \"NO\"", m) && occursin("GAMS leaves out the VDA equations", m)
    # a $SETGLOBAL VDA after initmty.mod replaces initmty.vda L8's global; one before it does not
    @test c8_refused(c8_run(; subst=[vda => "* no VDA line"], before="\$SETGLOBAL VDA NO"), "(VDA is \"NO\"")
    # (XTQA NO here, so that the QA rule below has nothing to compare: run_switches reads the NO line)
    @test c8_passes(c8_run(; subst=[vda => "* no VDA line", "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO",
                                    "\$BATINCLUDE initmty.mod\n" => "\$SETGLOBAL VDA NO\n\$BATINCLUDE initmty.mod\n"]))
    # no VDA line, with XTQA YES: GAMS runs the extended QA checks (initmty.vda L8), TIMES.jl does not
    @test c8_refused(c8_run(; subst=[vda => "* no VDA line"]), "pp_qack.mod L212-213")
    @test c8_passes(c8_run(; subst=[vda => "* no VDA line", "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO"]))
    # the DEBUG branch of the same rule: XTQA NO, DEBUG YES
    xn = "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO"
    dy = "\$   SET DEBUG                 NO" => "\$   SET DEBUG                 YES"
    @test c8_refused(c8_run(; subst=[vda => "* no VDA line", xn, dy]), "pp_qack.mod L212-213")
    @test c8_passes(c8_run(; subst=[xn, dy]))
    # fifth reading B1: GAMS takes `"YES"` as YES (the reader strips the quotes, as GAMS does); TIMES.jl compares
    # run_switches' raw value, which keeps double quotes (src/run.jl L84; qack_prep.jl L317-318), and skips the checks
    xq = "\$   SET XTQA                  YES"
    @test c8_refused(c8_run(; subst=[xq => "\$   SET XTQA                  \"YES\""]), "GAMS runs them")
    @test c8_refused(c8_run(; subst=[vda => "\$   SET VDA                   \"YES\""]), "GAMS runs them")
    @test c8_refused(c8_run(; subst=[xn, "\$   SET DEBUG                 NO" => "\$   SET DEBUG                 \"YES\""]), "GAMS runs them")
    # both skip: XTQA NO where GAMS reads it, `"YES"` after maindrv.mod (run_switches reads it, raw: not YES)
    @test c8_passes(c8_run(; subst=[xn], after="\$SET XTQA \"YES\""))
    @test c8_passes(c8_run(; subst=[xq => "\$   SET XTQA                  \"NO\""]))
    # L213 compares the two values joined: VDA YESYES with an empty XTQA passes it in GAMS
    m = c8_refusal(c8_run(; subst=[vda => "\$   SET VDA                   YESYES", "\$   SET XTQA                  YES" => "\$   SET XTQA ''"]))
    @test m !== nothing && occursin("pp_qack.mod L212-213 (the extended QA checks: GAMS runs them", m)
end

@testset "#223 d1: POWERFLO and IREAUXBAL set by the run" begin
    pf = joinpath(C8_PF, "demo12_pf.run")
    @test c8_refused(c8_run(; from=pf, before="\$SET POWERFLO NO"), "init_ext.vda L134-135 (POWERFLO"; dirs=[C8_DEMO, C8_PF])
    @test c8_passes(c8_run(; from=pf, before="\$SET POWERFLO YES"); dirs=[C8_DEMO, C8_PF])
    @test c8_passes(c8_run(; before="\$SET POWERFLO NO"))                       # no grid data: GAMS leaves it off too
    # a $SETLOCAL of the run file is not seen by the files it includes (G62): init_ext.vda L134 sets the global
    # YES, as data_switches! does (third reading B2: the generic rule refused this)
    @test c8_passes(c8_run(; from=pf, before="\$SETLOCAL POWERFLO NO"); dirs=[C8_DEMO, C8_PF])
    @test c8_refused(c8_run(; before="\$SET IREAUXBAL +0"), "cal_ire.mod L30 (IREAUXBAL set by the run file's own \$SET")
    # every GAMS read of POWERFLO is $IFI: yes and Yes are YES (second reading B1)
    for v in ("yes", "Yes")
        @test c8_passes(c8_run(; from=pf, before="\$SET POWERFLO $v"); dirs=[C8_DEMO, C8_PF])
    end
    @test c8_refused(c8_run(; from=pf, before="\$SET IREAUXBAL +0"), "cal_ire.mod L30 (IREAUXBAL"; dirs=[C8_DEMO, C8_PF])
    # a global set by the run: powerflo.vda L221 replaces it where DECL is included (mod_vars.mod L95, PRC_REACT
    # DEFINED: demo12_pf has it); elsewhere GAMS pastes the run's text
    @test c8_refused(c8_run(; before="\$SETGLOBAL IREAUXBAL +0"), "cal_ire.mod L30 (IREAUXBAL set by the run with \$SETGLOBAL")
    @test c8_passes(c8_run(; from=pf, before="\$SETGLOBAL IREAUXBAL +0"); dirs=[C8_DEMO, C8_PF])
    @test c8_refused(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL IREAUXBAL +0\n")),
                     "cal_ire.mod L30 (IREAUXBAL set by the run with \$SETGLOBAL")
    # under POWERFLO YES, powerflo.vda PREP assigns PRC_REACT (L191-192), which makes it DEFINED at mod_vars.mod L95 (G35)
    @test c8_passes(c8_run(; before="\$SET POWERFLO YES\n\$SETGLOBAL IREAUXBAL +0"))
    # forms cal_ire.mod never sees: a $SET inside a DD file, a $SETLOCAL of the run file
    @test c8_passes(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SET IREAUXBAL +0\n")))
    @test c8_passes(c8_run(; before="\$SETLOCAL IREAUXBAL +0"))
end

@testset "#223 d1: an extension named as an argument of initmty.mod" begin
    im = "\$BATINCLUDE initmty.mod\n"
    m = c8_refusal(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod ECB\n"]))
    @test m !== nothing && occursin("initmty.mod L473, L476 (the extension ECB", m) && occursin("equ_ext.ecb", m)
    # an argument with no stage file includes nothing (main_ext.mod L20, $IF EXIST): GAMS runs as without it
    @test c8_passes(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod ZZZ\n"]))
    @test c8_passes(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod TJLREF\n"]))
    @test c8_passes(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod VDA\n"]))
    @test c8_passes(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod DSC\n"]))      # DSCAUTO YES loads DSC anyway
    @test c8_refused(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod DSC\n",
                                  "\$   SET DSCAUTO               YES" => "\$   SET DSCAUTO               NO"]), "the extension DSC")
    @test issubset(["VDA", "DSC", "TJLREF"], INITMTY_ARGS)
end

@testset "#223 d1: DATAGDX, the data loaded from a GDX file (initmty.mod L492-506)" begin
    @test c8_refused(c8_run(; files=Dict("demo12~data.gdx" => "")), "initmty.mod L492-506 (DATAGDX")
end

"The refusal message when the run is compiled with `--NAME=value` globals (GAMS's command line), or nothing."
function c8_refusal_given(run, given::Dict{String,String}; dirs=[C8_DEMO])
    try
        compile_run(run; dirs=[dirname(run); dirs], full=false, globals=merge(Dict("RUN_NAME" => "demo12"), given))
        return nothing
    catch e
        e isa UnportedError || rethrow()
        return e.what
    end
end

@testset "#223 d1, d2, d4: the spellings of the switch table (28 Dec 2026)" begin
    dd(t) = (; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => t * "\n"))
    pf = joinpath(C8_PF, "demo12_pf.run")
    # (where the line goes, the needle or nothing for a pass)
    for (kw, needle) in (((; before="\$SETGLOBAL MERGE YES"), "(MERGE YES"),
                         (dd("\$SETGLOBAL MERGE yes"), "(MERGE YES"),
                         ((; before="\$SETLOCAL MERGE YES"), nothing),        # not seen by maindrv.mod's files (G62)
                         (dd("\$SET MERGE YES"), nothing),                    # gone at the end of the DD file
                         ((; before="\$SETLOCAL GAMS_CGI WWW"), nothing),
                         (dd("\$SETGLOBAL GAMS_CGI WWW"), "(GAMS_CGI WWW"),
                         ((; before="\$SETGLOBAL SOLMIP YES"), "(SOLMIP YES"),
                         ((; before="\$SETLOCAL SOLMIP YES"), nothing),
                         ((; before="\$SETGLOBAL MIXLP MI"), "(MIXLP \"MI\""))
        m = c8_refusal(c8_run(; kw...))
        @test needle === nothing ? m === nothing : (m !== nothing && occursin(needle, m))
    end
    # --NAME=value on GAMS's command line: a global, seen by maindrv.mod's files
    @test occursin("(MERGE YES", something(c8_refusal_given(c8_run(), Dict("MERGE" => "Yes")), ""))
    @test occursin("(ERR_ABORT NO", something(c8_refusal_given(c8_run(), Dict("ERR_ABORT" => "NO")), ""))
    @test occursin("(GAMS_CGI WWW", something(c8_refusal_given(c8_run(), Dict("GAMS_CGI" => "WWW")), ""))
    @test occursin("IREAUXBAL set by the run with \$SETGLOBAL", something(c8_refusal_given(c8_run(), Dict("IREAUXBAL" => "+0")), ""))
    # ... and hidden by the run file's own $SET (demo12.run sets VDA YES)
    @test c8_refusal_given(c8_run(), Dict("VDA" => "NO")) === nothing
    # a $SETGLOBAL POWERFLO NO on a grid model: init_ext.vda L134 sets it YES again, as data_switches! does
    @test c8_passes(c8_run(; from=pf, before="\$SETGLOBAL POWERFLO NO"); dirs=[C8_DEMO, C8_PF])
    # an initmty.mod argument in lower case is the same extension (main_ext.mod L19: once per name)
    @test c8_passes(c8_run(; subst=["\$BATINCLUDE initmty.mod\n" => "\$BATINCLUDE initmty.mod vda\n"]))
    # %STAGES% as maindrv.mod L33-35 leave it for init_ext.vda L133
    st(gl) = (g = GamsCompile(); merge!(g.globals, gl); stages_at_init_ext(g))
    @test st(Dict{String,String}()) === nothing
    @test st(Dict("STAGES" => "yes")) == "YES"
    @test st(Dict("STAGES" => "NO")) == "NO"
    @test st(Dict("SENSIS" => "YES")) == "Yes"              # L34: case-exact `$IF %STAGES%==YES` at L133 then fails
    @test st(Dict("SENSIS" => "YES", "SPINES" => "yes")) == "YES"
end
