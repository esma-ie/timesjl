# M1.5 change 8: the run options the DD reader refuses (src/dd/controls.jl; #223 d1 to d4, James,
# 19 Dec 2026). Each refusal is checked on TIMES_Demo's demo12.run (CC BY 4.0, the pinned download)
# with one line added or changed, together with the near miss the GAMS test lets through: `$IF a==b`
# is case-exact, `$IFI` is not. The lines of the TIMES source each message cites are checked in the
# pinned TIMES v4.9.8 source.
using Test
using TIMES: compile_run, times_demo_dir, times_source, UnportedError, DDSyntaxError, UNGUARDED_GLOBALS,
             RUN_SWITCHES, INITMTY_ARGS, cite_lines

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

@testset "#223 d3: the 17 names the source sets with \$SETGLOBAL and does not guard" begin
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
end

@testset "#223 d1: the solve type, the user's hooks, DATAGDXI" begin
    @test c8_refused(c8_run(; before="\$SET MIXLP MI"), "solve.mod L24, L32 (MIXLP")
    @test c8_passes(c8_run(; before="\$SET MIXLP ''"))
    @test c8_refused(c8_run(; before="\$SET NONLP NL"), "solve.mod L25, L32 (NONLP")
    @test c8_refused(c8_run(; before="\$SET SOLMIP YES"), "solve.mod L31 (SOLMIP YES")
    @test c8_passes(c8_run(; before="\$SET SOLMIP yes"))
    @test c8_refused(c8_run(; before="\$SET GAMS_CGI WWW"), "maindrv.mod L50, solve.mod L44 (GAMS_CGI WWW")
    @test c8_passes(c8_run(; before="\$SET GAMS_CGI www"))
    @test c8_refused(c8_run(; before="\$SET DATAGDXI YES"), "setglobs.gms L21, initmty.mod L489 (DATAGDXI YES")
    @test c8_passes(c8_run(; before="\$SET DATAGDXI NO"))
end

@testset "#223 d1: VDA and XTQA" begin
    vda = "\$   SET VDA                   YES "
    @test c8_refused(c8_run(; subst=[vda => "\$   SET VDA                   Yes "]), "eqmain.mod L23, uc_cap.mod L36 (VDA")
    @test c8_refused(c8_run(; subst=[vda => "\$   SET VDA                   NO "]), "eqmain.mod L23, uc_cap.mod L36 (VDA")
    # no VDA line, with XTQA YES: GAMS runs the extended QA checks (initmty.vda L8), TIMES.jl does not
    @test c8_refused(c8_run(; subst=[vda => "* no VDA line"]), "pp_qack.mod L212-213")
    @test c8_passes(c8_run(; subst=[vda => "* no VDA line", "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO"]))
    # the DEBUG branch of the same rule: XTQA NO, DEBUG YES
    xn = "\$   SET XTQA                  YES" => "\$   SET XTQA                  NO"
    dy = "\$   SET DEBUG                 NO" => "\$   SET DEBUG                 YES"
    @test c8_refused(c8_run(; subst=[vda => "* no VDA line", xn, dy]), "pp_qack.mod L212-213")
    @test c8_passes(c8_run(; subst=[xn, dy]))
end

@testset "#223 d1: POWERFLO and IREAUXBAL set by the run" begin
    pf = joinpath(C8_PF, "demo12_pf.run")
    @test c8_refused(c8_run(; from=pf, before="\$SET POWERFLO NO"), "init_ext.vda L134-135 (POWERFLO"; dirs=[C8_DEMO, C8_PF])
    @test c8_passes(c8_run(; from=pf, before="\$SET POWERFLO YES"); dirs=[C8_DEMO, C8_PF])
    @test c8_passes(c8_run(; before="\$SET POWERFLO NO"))                       # no grid data: GAMS leaves it off too
    @test c8_refused(c8_run(; before="\$SET IREAUXBAL +0"), "cal_ire.mod L30 (IREAUXBAL")
    # every GAMS read of POWERFLO is $IFI: yes and Yes are YES (second reading B1)
    for v in ("yes", "Yes")
        @test c8_passes(c8_run(; from=pf, before="\$SET POWERFLO $v"); dirs=[C8_DEMO, C8_PF])
    end
    @test c8_refused(c8_run(; from=pf, before="\$SET IREAUXBAL +0"), "cal_ire.mod L30 (IREAUXBAL"; dirs=[C8_DEMO, C8_PF])
    # a $SETGLOBAL of the run file is not the scoped $SET the refusal looks for: the reader takes it (powerflo.vda
    # L221 replaces it under POWERFLO; without POWERFLO the balance refuses it, src/model/eqcombal.jl L40)
    @test c8_passes(c8_run(; before="\$SETGLOBAL IREAUXBAL +0"))
    @test c8_passes(c8_run(; from=pf, before="\$SETGLOBAL IREAUXBAL +0"); dirs=[C8_DEMO, C8_PF])
end

@testset "#223 d1: an option set where run_switches does not read it" begin
    @test c8_refused(c8_run(; before="\$IF NOT SET ZZZ \$SET BOTIME 1970"), "%BOTIME% is \"1970\" where GAMS reads it and \"1960\"")
    @test c8_refused(c8_run(; before="\$SETLOCAL TIMESTEP 20"), "%TIMESTEP% is not set where GAMS reads it and \"20\"")
    @test c8_refused(c8_run(; before="\$SET ZZZ '1' SET STSFLX YES"), "%STSFLX%")
    # run_switches reads every line not starred: inside $ONTEXT, and after maindrv.mod, GAMS does not
    @test c8_refused(c8_run(; before="\$ONTEXT\n\$SET STSFLX YES\n\$OFFTEXT"), "%STSFLX% is not set where GAMS reads it")
    @test c8_refused(c8_run(; after="\$SET STSFLX YES"), "%STSFLX% is not set where GAMS reads it")
    # a $SETGLOBAL in a DD file is seen by GAMS, not by run_switches; a $SET there is gone at the file's end
    @test c8_refused(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL STSFLX YES\n")), "%STSFLX%")
    @test c8_passes(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SET STSFLX YES\n")))
    # the run file's own $SET REDUCE hides a DD file's global: GAMS and TIMES.jl both read YES
    @test c8_passes(c8_run(; before="\$BATINCLUDE extra.dd", files=Dict("extra.dd" => "\$SETGLOBAL REDUCE NO\n")))
end

@testset "#223 d1: an extension named as an argument of initmty.mod" begin
    im = "\$BATINCLUDE initmty.mod\n"
    @test c8_refused(c8_run(; subst=[im => "\$BATINCLUDE initmty.mod ECB\n"]), "initmty.mod L473, L476 (the extension ECB")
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

@testset "RUN_SWITCHES holds every switch name src/ reads from the run's switches" begin
    srcdir = normpath(joinpath(@__DIR__, "..", "..", "src"))
    pats = [r"gswitch\(\w+, \"(\w+)\"", r"\byes\(\"(\w+)\"\)", r"\bifi\(\"(\w+)\"\)", r"switches, \"(\w+)\"",
            r"switches\[\"(\w+)\"\]", r"get\(sw, \"(\w+)\""]
    found = Set{String}()
    for (root, _, fs) in walkdir(srcdir), f in fs
        endswith(f, ".jl") || continue
        t = read(joinpath(root, f), String)
        for p in pats, m in eachmatch(p, t)
            push!(found, m[1])
        end
    end
    @test !isempty(found)
    @test isempty(setdiff(found, RUN_SWITCHES))
    # and the other way: each name of RUN_SWITCHES is read somewhere in src/ (as a string literal)
    txt = String[]
    for (root, _, fs) in walkdir(srcdir), f in fs
        endswith(f, ".jl") && joinpath(root, f) != joinpath(srcdir, "dd", "controls.jl") &&
            push!(txt, read(joinpath(root, f), String))
    end
    @test isempty(filter(k -> !any(t -> occursin("\"$k\"", t), txt), collect(RUN_SWITCHES)))
end
