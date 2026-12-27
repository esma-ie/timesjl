# M1.5 change 8: the run's control variables that TIMES.jl refuses where the DD reader compiles a run
# file (src/dd/compile.jl calls the three hooks below). Decided by James on 19 Dec 2026 (#223 d1 to
# d4; docs/decisions.md): d1, a refusal with a message for each run option the M1.5 inventory found
# read by GAMS and neither translated nor refused (scripts/m15_controls.toml); d2, ERR_ABORT NO
# refused; d3, the names the TIMES source sets for itself with $SETGLOBAL and leaves open to the run: the
# reader stops when a file of the run's own sets one; d4, MERGE YES refused.
#
# Every check mirrors the GAMS test it stands for: `$IF a==b` is case-exact, `$IFI` is not, and
# `$IF SET` is any value. A refusal wider than the GAMS test would stop a run GAMS runs unchanged.
#
# The checks read the compiled state, as the GAMS files that test the names see it: where the run
# file reaches `$BATINCLUDE maindrv.mod`, a name is the run file's scoped value (`$SET`), else its
# global (`$SETGLOBAL`); the run file's own `$SETLOCAL` values are not seen by maindrv.mod and the
# files it includes, and a `$SET` inside an included DD file is gone when that file ends (G62). They
# run where TIMES.jl compiles DD files (`compile_run`: `run_model` and `scripts/m13_gate.jl
# --from-dd`). A model built from a GAMS dump with switches given by hand (`TimesModel(dir;
# switches)`) does not pass through them.
#
# GAMS: setglobs.gms L341-374 (the 14 names GAMS guards itself); the lines each check cites, v4.9.8.

"""
    UNGUARDED_GLOBALS

#223 d3: the 17 names the TIMES source sets for itself with `\$SETGLOBAL` and leaves open to the run, with
the lines that set them (v4.9.8). Sixteen are not guarded at all. CTST is one of the 14 names setglobs.gms
L341-374 guards, but its guard stops only a run file's own `\$SET` (L367-368, `\$ControlAbort: CTST`): a
`\$SETGLOBAL` made after initmty.mod is saved at L367 and put back at L369. By G62 a run file's own `\$SET`
of one hides the source's global in every file the run file includes, and a `\$SETGLOBAL` in the run
file or a DD file after the source's own replaces it; the translated code has the source's value as a
constant. As #223 d3 words it, the DD reader stops when a file of the run's own (the run file, a DD file,
any file that is not TIMES's) sets one, in any form that is compiled, naming it and the GAMS lines
(`gcontrol_set!`). Some of those forms never reach GAMS's files (a `\$SETLOCAL` of the run file, a `\$SET`
inside a DD file, a `\$SETGLOBAL` the source sets again later): they are stopped too, and the message
says only that the run sets a name the source sets itself (for CTST, what setglobs.gms L367-369 does). The list is the header of
scripts/m15_controls.toml; test/unit/test_m15_controls.jl checks each line in the TIMES source.
"""
const UNGUARDED_GLOBALS = Dict{String,Vector{Pair{String,Int}}}(
    "CAL_RED" => ["pp_reduce.red" => 13, "pp_reduce.red" => 59],
    "CL" => ["setglobs.gms" => 316, "setglobs.gms" => 317],
    "CTST" => ["initmty.mod" => 426, "initmty.mod" => 428, "initmty.mod" => 429, "initmty.mod" => 430,
               "setglobs.gms" => 367, "setglobs.gms" => 369],
    "DECLIF" => ["eqobjinv.mod" => 24],
    "DFLBL" => ["initmty.mod" => 367],
    "EXTEND" => ["initmty.mod" => 458, "initmty.mod" => 461, "initmty.mod" => 473],
    "G2X6" => ["initmty.mod" => 20, "initmty.mod" => 22],
    "GG_WN" => ["gasgrids.vda" => 10],
    "INVLIF" => ["eqobjinv.mod" => 23],
    "OBMAC" => ["initmty.mod" => 21],
    "PL" => ["setglobs.gms" => 316, "setglobs.gms" => 317],
    "PRF" => ["initmty.mod" => 417],
    "RL" => ["setglobs.gms" => 316, "setglobs.gms" => 317],
    "RTS" => ["timslice.mod" => 31, "timslice.mod" => 33],
    "SEMICONT" => ["mod_vars.dsc" => 13],
    "SYSPREFIX" => ["initmty.mod" => 417],
    "UPSCAPS" => ["coef_ext.vda" => 30],
)

"`file Lm, Ln; file2 Lp` for a list of (file => line)."
function cite_lines(c::Vector{Pair{String,Int}})
    files = unique(first.(c))
    join((f * " " * join(("L$(l)" for (g, l) in c if g == f), ", ") for f in files), "; ")
end

"""
    RUN_SWITCHES

The names the translated code takes from the run's switches (`run_switches`, src/run.jl: the run
file's own `\$SET` lines), not from the compiled state. Where the value GAMS's files see differs from
the one `run_switches` reads, TIMES.jl would follow another run than GAMS: the DD reader stops
(`controls_unported`). test/unit/test_m15_controls.jl checks that every name `src/` reads through
`gswitch`, `tm.switches` or a `yes(...)` of a switch is here; a name read through a loop variable
(`for sw in ("STAGES", ...)`: src/model/generate.jl, bndmain.jl, src/ext/vda/init_ext.jl) is not seen by
that test and is listed by hand. A lane that makes `src/` read a new switch adds it here.
"""
const RUN_SWITCHES = Set([
    "ABS", "ANNCOST", "BOTIME", "CLI", "CUCSCAL", "CUFSCAL", "DAMAGE", "DATAGDX", "DEBUG", "DEF_IEBD",
    "DISCSHIFT", "DSC", "DSCAUTO", "DUC", "DYNTS", "ECB", "EOTIME", "ETL", "FIXBOH", "GDXPATH", "GDX_IPRIC", "GDX_IREBND",
    "INTEXT_ONLY", "IREAUXBAL", "LPOINT", "MACRO", "MCA", "MEMCLEAN", "MICRO", "MID_YEAR", "OBJ",
    "OBJANN", "OBLONG", "PEAKCHP", "PGPRIM", "POWERFLO", "PREP_ANS", "REDUCE", "RETIRE", "RPOINT",
    "RUNTIMES", "RUN_NAME", "SENSIS", "SHARELAX", "SHARETOL", "SHELL", "SOLMIP", "SPINES", "SPOINT",
    "STAGES", "STEPPED", "STSFLX", "TIMESED", "TIMESTEP", "TRIVINT", "VALIDATE", "VARCOST", "VAR_UC",
    "VDA", "VINTOPT", "WAVER", "XTQA",
])

"""
The arguments of `\$BATINCLUDE initmty.mod` TIMES.jl takes (initmty.mod L473 adds them to %EXTEND%;
L476 and maindrv.mod L55-84 then load `<stage>.<name>` at every stage, main_ext.mod): VDA, loaded in
every run anyway (initmty.vda L8, initmty.mod L468); DSC when the run's switches load it too
(`dsc_loaded`); and TJLREF, the reference harness's hooks (reference/gams/*.tjlref,
reference/python/runfile.py), which write dumps and change no data.
"""
const INITMTY_ARGS = Set(["VDA", "DSC", "TJLREF"])

"""
    times_file(path)

Whether a file is one of TIMES's own: read in source mode (not a `.run` or `.dd` file) and in a folder
that holds maindrv.mod (the TIMES source, `times_source()`). Any other file is the run's own.
"""
times_file(path::AbstractString) = gsource(path) && isfile(joinpath(dirname(path), "maindrv.mod"))

"""
    gcontrol_set!(g, cmd, name, file, line)

Called by the reader for every `\$SET`, `\$SETGLOBAL`, `\$SETLOCAL` and `\$EVAL...` (src/dd/compile.jl
`gdollar!`), with its name upper-cased and the file and line that hold it, before the value is set.
Records who set each global last (`g.setby`), and stops when a file of the run's own sets a name of
`UNGUARDED_GLOBALS` (#223 d3). A `\$SET` behind a false `\$IF` never reaches it.
"""
function gcontrol_set!(g, cmd::AbstractString, k::AbstractString, file, line)
    unguarded = haskey(UNGUARDED_GLOBALS, k)
    (cmd == "SETGLOBAL" || unguarded) || return nothing
    own = !times_file(file)
    cmd == "SETGLOBAL" && (g.setby[k] = own)
    own && unguarded || return nothing
    why = k == "CTST" ?
        "a name the TIMES source sets itself at these lines; setglobs.gms L367-368 stops a run file's own \$SET CTST, " *
        "and keeps a \$SETGLOBAL made after initmty.mod (L367 saves it, L369 puts it back)" :
        "a name the TIMES source sets itself at these lines and does not guard"
    throw(UnportedError("$(cite_lines(UNGUARDED_GLOBALS[k])) (%$k% set by $(basename(file)) L$line: $why; " *
                        "the DD reader stops when the run sets one, #223 d3)"))
    return nothing
end

"""
    gvisible(g, name) -> (value or nothing, origin, scoped)

The value of a name as a file included from the current one sees it (GAMS: scoped variables of every
enclosing level, then the global; not the current file's `\$SETLOCAL`, G62). `origin` is `:run` (set by a
file of the run's own), `:times` (by a TIMES file), `:given` (a global set before the compile, as
GAMS's `--name=value`), or `:none`; `scoped` is true for a `\$SET` value.
"""
function gvisible(g, k::AbstractString)
    for l in Iterators.reverse(g.stack)
        haskey(l.scoped, k) && return (l.scoped[k], times_file(l.file) ? :times : :run, true)
    end
    haskey(g.globals, k) || return (nothing, :none, false)
    s = get(g.setby, k, nothing)
    return (g.globals[k], s === nothing ? :given : s ? :run : :times, false)
end

# a switch's value as run_switches reads it from `$SET NAME value`: the first word, without quotes
switch_word(v::AbstractString) = (m = match(r"^['\"]?([^'\"\s]*)", lstrip(v)); m === nothing ? "" : String(m[1]))

"""
    controls_unported(g, file, line) -> Vector{String}

The run options TIMES.jl refuses, read from the compiled state where the run reaches `\$BATINCLUDE
maindrv.mod` (`gcontrol_include!`), each with the GAMS lines that read it (#223 d1, d2, d4). Empty when
the run uses none.
"""
function controls_unported(g, file, line)
    out = String[]
    val(k) = first(gvisible(g, k))
    is(k, v) = val(k) == v                                     # `$IF %K%==v`: case-exact
    isi(k, v) = (x = val(k); x !== nothing && uppercase(x) == uppercase(v))   # `$IFI`
    filled(k) = (x = val(k); x !== nothing && !isempty(strip(x)))

    # d4. maindrv.mod L83 ($IFI): the MODEL statement is skipped; L112-113: solve.mrg, not in the source
    isi("MERGE", "YES") &&
        push!(out, "maindrv.mod L83, L112-113 (MERGE YES: solve.mrg, and clears.mrg of spoint.mod L36, are not in the TIMES source; #223 d4)")
    # d2. err_stat.mod L47 ($IF, case-exact): no abort on an input or compile error; L65: none after a bad solve
    is("ERR_ABORT", "NO") &&
        push!(out, "err_stat.mod L47, L65 (ERR_ABORT NO: GAMS goes on after an error where TIMES.jl stops; #223 d2)")
    # d1. the solve type, solve.mod L24-25, L31-32
    filled("MIXLP") &&
        push!(out, "solve.mod L24, L32 (MIXLP set by the run: GAMS puts it in front of the solve type, MI for a MIP; " *
                   "refused until the mixed-integer features are translated)")
    filled("NONLP") &&
        push!(out, "solve.mod L25, L32 (NONLP set by the run: GAMS puts it in front of the solve type, NL for an NLP; " *
                   "refused until after the M1.7 release)")
    is("SOLMIP", "YES") &&
        push!(out, "solve.mod L31 (SOLMIP YES: GAMS solves USING MIP; refused until the mixed-integer features are translated)")
    # d1. the user's hooks: www_in.cgi before the preprocessing, www_out.cgi after every SOLVE
    is("GAMS_CGI", "WWW") &&
        push!(out, "maindrv.mod L50, solve.mod L44 (GAMS_CGI WWW: the user's files www_in.cgi and www_out.cgi)")
    # d1. setglobs.gms L21: a second GAMS run writes %RUN_NAME%_iedata.gdx; initmty.mod L489: DATAGDX YES
    is("DATAGDXI", "YES") &&
        push!(out, "setglobs.gms L21, initmty.mod L489 (DATAGDXI YES: the internal data written to a GDX file by a second GAMS run)")
    # d1. VDA: initmty.vda L8 sets it YES; a run file's own $SET hides it (G62). eqmain.mod L23 ($IFI)
    # declares the VDA equations, uc_cap.mod L36 ($IF, case-exact) adds the ON-line term
    v = val("VDA")
    v !== nothing && v != "YES" &&
        push!(out, "eqmain.mod L23, uc_cap.mod L36 (VDA is $(repr(v)) where GAMS reads it, not YES: GAMS then leaves out the VDA " *
                   "equations (L23, \$IFI) or the ON-line term (L36, case-exact); TIMES.jl follows VDA YES only, initmty.vda L8)")
    # d1. pp_qack.mod L212-213 ($IFI): the extended QA checks run with VDA and XTQA (or DEBUG) YES; TIMES.jl
    # takes the three from the run file's own $SET lines (src/model/qack_prep.jl)
    sw = run_file_switches(g)
    gyes(k) = isi(k, "YES")
    jyes(k) = uppercase(switch_word(get(sw, k, ""))) == "YES"
    gx = gyes("VDA") && (gyes("XTQA") || gyes("DEBUG"))
    jx = jyes("VDA") && (jyes("XTQA") || jyes("DEBUG"))
    gx != jx &&
        push!(out, "pp_qack.mod L212-213 (the extended QA checks: GAMS $(gx ? "runs" : "skips") them, with VDA, XTQA and DEBUG as its " *
                   "files see them (VDA is YES from initmty.vda L8 unless the run file's own \$SET hides it); TIMES.jl " *
                   "$(jx ? "runs" : "skips") them, reading the three from the run file's own \$SET lines. A run file " *
                   "without `\$SET VDA YES` is the usual cause)")
    # d1. init_ext.vda L134-135: with grid data the source sets the global POWERFLO YES, which a run file's
    # own $SET hides (G62); TIMES.jl turns POWERFLO on from the data (data_switches!, src/model/equations.jl).
    # GAMS still includes powerflo.vda DECL, which tests PRC_REACT and not POWERFLO (mod_vars.mod L95; G72)
    pv, po, ps = gvisible(g, "POWERFLO")
    if ps && po === :run && uppercase(pv) != "YES"          # every read is $IFI: prep_ext.vda L37, pp_prelv.vda L114, mod_ext.vda L45, equ_ext.vda L101
        kgf = is("STAGES", "YES") ? 0 : gevalexpr(g, "CARD(GG_KGF)", file, line)        # init_ext.vda L133
        grid = first(gcondition1(g, "DEFINED PRC_REACT", false, file, line)) || gevalexpr(g, "CARD(GR_PTDF)", file, line) + kgf > 0
        grid && push!(out, "init_ext.vda L134-135 (POWERFLO set by the run to a value that is not YES in any case, on a model with grid data: " *
                           "GAMS then leaves out powerflo.vda PREP (prep_ext.vda L37), the include at pp_prelv.vda L114 and the " *
                           "grid equations (mod_ext.vda L45-46, equ_ext.vda L101), while it still includes powerflo.vda DECL " *
                           "when PRC_REACT is defined (mod_vars.mod L95); TIMES.jl turns POWERFLO on from the data)")
    end
    # d1. cal_ire.mod L30: a run file's own $SET IREAUXBAL is pasted into the trade balance, in place of the
    # global of powerflo.vda L221 (G62); without POWERFLO it is refused where the balance is built (#149 d1)
    _, io, is_ = gvisible(g, "IREAUXBAL")
    is_ && io === :run &&
        push!(out, "cal_ire.mod L30 (IREAUXBAL set by the run: GAMS pastes the run's text into the trade balance, powerflo.vda L221)")
    # d1. an option set where run_switches does not read it, or read by run_switches where GAMS does not see
    # it: behind a $IF, second on a dollar line, a $SETGLOBAL in an included file, a $SETLOCAL of the run
    # file, inside $ONTEXT, or after $BATINCLUDE maindrv.mod (G62; src/run.jl run_switches)
    for k in sort!(collect(RUN_SWITCHES))
        c, o, _ = gvisible(g, k)
        t = get(sw, k, nothing)
        if t === nothing
            (o === :run && c !== nothing) || continue
        else
            c !== nothing && switch_word(c) == switch_word(t) && continue
        end
        push!(out, "maindrv.mod L23 onward (%$k% is $(c === nothing ? "not set" : repr(c)) where GAMS reads it and " *
                   "$(t === nothing ? "not set" : repr(t)) in the run file's own \$SET lines, which TIMES.jl reads: " *
                   "set it with `\$SET $k value` on a line of its own in the run file, before maindrv.mod (G62: the TIMES " *
                   "files do not see a `\$SETLOCAL` of the run file, and may replace a `\$SETGLOBAL`))")
    end
    return out
end

"The run file's own `\$SET` lines as `run_switches` (src/run.jl) reads them: the file at the bottom of the include stack."
run_file_switches(g) = isempty(g.stack) || !isfile(g.stack[1].file) ? Dict{String,String}() : run_switches(g.stack[1].file)

"""
    gcontrol_include!(g, parts, file, line)

Called by the reader for every `\$BATINCLUDE` and `\$INCLUDE` (`parts`: the file and its arguments),
before the file is looked for. Stops the run with an `UnportedError`:
- at `maindrv.mod`, when the run uses an option of `controls_unported`;
- at `initmty.mod`, for an argument TIMES.jl does not take (`INITMTY_ARGS`; initmty.mod L473, L476);
- at initmty.mod L502, the `\$INCLUDE _dd_.dd` of the data loaded from a GDX file (DATAGDX, L492-506).
"""
function gcontrol_include!(g, parts, file, line)
    f = lowercase(basename(parts[1]))
    if f == "maindrv.mod"
        u = controls_unported(g, file, line)
        isempty(u) || throw(UnportedError(join(u, "; ")))
    elseif f in ("initmty.mod", "initmty")
        dsc = isi_visible(g, "DSC", "YES") || first(gvisible(g, "DSCAUTO")) == "YES"
        bad = [a for a in parts[2:end] if !isempty(a) && !(uppercase(a) in INITMTY_ARGS && (uppercase(a) != "DSC" || dsc))]
        isempty(bad) || throw(UnportedError(
            "initmty.mod L473, L476 (the extension $(join(bad, ", ")) named as an argument of \$BATINCLUDE initmty.mod: " *
            "main_ext.mod L19 includes its `<stage>.<name>` file at every stage where one exists, \$IF EXIST; TIMES.jl does not)"))
    elseif f == "_dd_.dd" && lowercase(basename(file)) == "initmty.mod"
        throw(UnportedError("initmty.mod L492-506 (DATAGDX: the data loaded from %RUN_NAME%~data.gdx or _dd_.gdx)"))
    end
    return nothing
end

isi_visible(g, k, v) = (x = first(gvisible(g, k)); x !== nothing && uppercase(x) == uppercase(v))
