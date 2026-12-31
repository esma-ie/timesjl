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
    "EXTEND" => ["initmty.mod" => 458; ["initmty.mod" => l for l in 461:470]; "initmty.mod" => 473],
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
The arguments of `\$BATINCLUDE initmty.mod` TIMES.jl takes (initmty.mod L473 adds them to %EXTEND%;
L476 and maindrv.mod L55-84 then load `<stage>.<name>` at every stage, main_ext.mod): VDA, loaded in
every run anyway (initmty.vda L8, initmty.mod L468); DSC when the run's switches load it too
(`dsc_loaded`); and TJLREF, the reference harness's hooks (reference/gams/*.tjlref,
reference/python/runfile.py), which write dumps and change no data.
"""
const INITMTY_ARGS = Set(["VDA", "DSC", "TJLREF"])

"""
The stages main_ext.mod is called for, `\$BATINCLUDE main_ext.mod <stage> %EXTEND%` (v4.9.8: initmty.mod L476;
maindrv.mod L55, L58, L73, L78, L80, L84; preppm.mod L217; ppmain.mod L617; eqobj.mod L95; rptmain.mod L43).
main_ext.mod L19-20 includes `<stage>.<extension>` for each extension named, where the file exists.
"""
const MAIN_EXT_STAGES = ("initmty", "init_ext", "prep_ext", "pp_prelv", "ppm_ext", "coef_ext", "mod_vars", "equ_ext",
                         "obj_ext", "mod_ext", "rpt_ext")

"""
    times_file(path)
    times_file(g, path)

Whether a file is one of TIMES's own: read in source mode (not a `.run` or `.dd` file) and in a folder
that holds maindrv.mod (the TIMES source, `times_source()`). Any other file is the run's own. With the
compile `g`: the run file given to the reader (the first file of the compile) is the run's own whatever
its name and folder (a `model.gms` beside maindrv.mod; M1.5 change 18).

# GAMS: maindrv.mod (the file that marks the folder of the TIMES source), v4.9.8
"""
times_file(path::AbstractString) = gsource(path) && isfile(joinpath(dirname(path), "maindrv.mod"))
times_file(g, path::AbstractString) = !(!isempty(g.stack) && g.stack[1].file == path) && times_file(path)

"""
    gcontrol_set!(g, cmd, name, file, line)

Called by the reader for every `\$SET`, `\$SETGLOBAL`, `\$SETLOCAL` and `\$EVAL...` (src/dd/compile.jl
`gdollar!`), with its name upper-cased and the file and line that hold it, before the value is set.
Records who set each global last (`g.setby`) and the globals a file of the run's own set (`ControlSnap`,
M1.5 change 18), and stops when a file of the run's own sets a name of `UNGUARDED_GLOBALS` (#223 d3). A
`\$SET` behind a false `\$IF` never reaches it.

# GAMS: the lines of `UNGUARDED_GLOBALS`; setglobs.gms L341-374, v4.9.8
"""
function gcontrol_set!(g, cmd::AbstractString, k::AbstractString, file, line)
    gcontrol_late!(g, cmd, k, file, line)
    unguarded = haskey(UNGUARDED_GLOBALS, k)
    (cmd == "SETGLOBAL" || unguarded) || return nothing
    own = !times_file(g, file)
    cmd == "SETGLOBAL" && (g.setby[k] = own)
    cmd == "SETGLOBAL" && own && push!(gsnap(g).runset, k)       # M1.5 change 18: `maindrv_switches`
    own && unguarded || return nothing
    gsnap(g).only && return nothing             # `run_switches`: the table only, no refusal
    why = k == "CTST" ?
        "a name the TIMES source sets itself at these lines; setglobs.gms L367-368 stops a run file's own \$SET CTST, " *
        "and keeps a \$SETGLOBAL made after initmty.mod (L367 saves it, L369 puts it back)" :
        "a name the TIMES source sets itself at these lines and does not guard"
    throw(UnportedError("$(cite_lines(UNGUARDED_GLOBALS[k])) (%$k% set by $(basename(file)) L$line: $why; " *
                        "the DD reader stops when the run sets one, #223 d3)"))
    return nothing
end

"""
    gcontrol_drop!(g, cmd, name, file, line)

Called by the reader for every `\$DROP`, `\$DROPGLOBAL` and `\$DROPLOCAL` (src/dd/compile.jl `gdollar!`),
before the value is taken away (M1.5 change 18, G120). A global the run's own file drops is no longer one
the run set (`ControlSnap.runset`). Stops when a file of the run's own drops, with `\$DROPGLOBAL`, a global
that a TIMES file set last: the files after it then read the name as not set (VDA of initmty.vda L8,
PGPRIM of initmty.mod L138, RETIRE of L454, CTST of L426-430, ...), where the translated code has the
source's value. A compile made for the table alone (`run_switches`) does not stop.

# GAMS: the `\$SETGLOBAL` lines of the source before maindrv.mod (`SOURCE_GLOBALS` and its docstring), v4.9.8
"""
function gcontrol_drop!(g, cmd::AbstractString, k::AbstractString, file, line)
    gcontrol_late!(g, cmd, k, file, line)
    cmd == "DROPGLOBAL" || return nothing
    s = gsnap(g)
    own = !times_file(g, file)
    if own && haskey(g.globals, k) && get(g.setby, k, nothing) === false && !s.only
        throw(UnportedError("\$DROPGLOBAL $k at $(basename(file)) L$line (the run drops a global the TIMES source set itself: the files " *
                            "after it read %$k% as not set, where TIMES.jl takes the source's value)"))
    end
    delete!(s.runset, k)
    return nothing
end

"""
    INIT_READ

The run's controls that initsys.mod (value 1) and initmty.mod (value 2) read, with what the file fixes from
each while GAMS compiles it (v4.9.8). The files after it do not read the control again for that, so a
value the run gives the control only after the file is too late for it in GAMS, while the table of
`maindrv_switches` holds the later value (M1.5 change 18; `gcontrol_late!`, `controls_unported`):
- initsys.mod: BOTIME, EOTIME (L35-36, L40-43: the years of ALLYEAR), SHELL (L37), MAXSOW (L38), RUNTIMES (L19);
- initmty.mod: PGPRIM (L138-139: the group in COM_GRP; L454 RETIRE), MACRO (L424, L485-486), VALIDATE (L425),
  OBJ and OBLONG (L426-432: %CTST%, VARCOST, ALTOBJ), SENSIS, SPINES and STAGES (L435-437: initmty.stc),
  FIXBOH, TIMESTEP, SPOINT and STEPPED (L440-447: STEPPED, VAR_UC), DSCAUTO (L453), and the switches that
  load an extension, ETL, ECB, CLI, ABS, DSC, VDA, MCA (L461-470: %EXTEND%, whose files main_ext.mod
  includes at every stage).
Left out: RUN_NAME (L494-496 only name the GDX file of a data load that TIMES.jl refuses; run files set it
after their DD files); DATAGDX, DATAGDXI and INTEXT_ONLY (L479 and L489-490 set a scoped VAR and the global
DATAGDX, which the table holds as GAMS has it, `SOURCE_GLOBALS`, and the check on setglobs.gms L13, L21
reads at the maindrv.mod line; L492-506 is the data load TIMES.jl refuses); and the names
`UNGUARDED_GLOBALS` stops on their own (EXTEND, G2X6, DFLBL).

# GAMS: initsys.mod L19, L35-43; initmty.mod L138-139, L424-432, L435-437, L440-454, L461-470, L485-486, v4.9.8
"""
const INIT_READ = Dict{String,Int}(
    "BOTIME" => 1, "EOTIME" => 1, "SHELL" => 1, "MAXSOW" => 1, "RUNTIMES" => 1,
    "PGPRIM" => 2, "MACRO" => 2, "VALIDATE" => 2, "OBJ" => 2, "OBLONG" => 2, "SENSIS" => 2, "SPINES" => 2, "STAGES" => 2,
    "FIXBOH" => 2, "TIMESTEP" => 2, "SPOINT" => 2, "STEPPED" => 2, "DSCAUTO" => 2, "ETL" => 2, "ECB" => 2, "CLI" => 2,
    "ABS" => 2, "DSC" => 2, "VDA" => 2, "MCA" => 2,
)

"""
    gcontrol_late!(g, cmd, name, file, line)

Notes a name of `INIT_READ` that a file of the run's own sets or drops after the file that reads it
(initsys.mod, initmty.mod) and before maindrv.mod, in a form the files after it see: a `\$SETGLOBAL` or
`\$DROPGLOBAL` anywhere, a `\$SET`, `\$EVAL` or `\$DROP` in the run file itself. Keeps the value the name
had just before the first such line. `controls_unported` stops the run when the value at the maindrv.mod
line is another one.

# GAMS: the lines of `INIT_READ`, v4.9.8
"""
function gcontrol_late!(g, cmd::AbstractString, k::AbstractString, file, line)
    s = gsnap(g)
    (s.seen >= get(INIT_READ, k, 3) && s.at === nothing) || return nothing
    (cmd in ("SETGLOBAL", "DROPGLOBAL") || (cmd in ("SET", "EVAL", "DROP") && length(g.stack) == 1)) || return nothing
    times_file(g, file) && return nothing
    haskey(s.late, k) || (s.late[k] = (first(gvisible(g, k)), String(basename(file)), Int(line)))
    return nothing
end

"""
    gif_equal(text, v; ci=false) -> Bool

`\$IF text==v` (`ci`: `\$IFI`) as GAMS compares it, `text` being what stands on the left once the `%name%`
are replaced (a name that is not set stays as `%NAME%`): `gcompare` of the DD reader, so a value that
carries its own quotes loses one pair (`'YES'` equals YES; `'YES'` kept in double quotes by the run's
`\$SET X "'YES'"` is the value `'YES'` and equals YES too; G119). False for a text GAMS could not read as
one side of a comparison (a blank inside it).

# GAMS: maindrv.mod L25-26, L33-36; the `\$IF` lines `controls_unported` cites, v4.9.8
"""
gif_equal(text::AbstractString, v::AbstractString; ci::Bool=false) =
    (r = gcompare(string(text, "==", v), ci); r !== nothing && first(r))

"""
    gvisible(g, name) -> (value or nothing, origin, scoped)

The value of a name as a file included from the current one sees it (GAMS: scoped variables of every
enclosing level, then the global; not the current file's `\$SETLOCAL`, G62). `origin` is `:run` (set by a
file of the run's own), `:times` (by a TIMES file), `:given` (a global set before the compile, as
GAMS's `--name=value`), or `:none`; `scoped` is true for a `\$SET` value.
"""
function gvisible(g, k::AbstractString)
    for l in Iterators.reverse(g.stack)
        haskey(l.scoped, k) && return (l.scoped[k], times_file(g, l.file) ? :times : :run, true)
    end
    haskey(g.globals, k) || return (nothing, :none, false)
    s = get(g.setby, k, nothing)
    return (g.globals[k], s === nothing ? :given : s ? :run : :times, false)
end

"""
    stages_at_init_ext(g)

%STAGES% as init_ext.vda L133 reads it: maindrv.mod L33-35 set it in maindrv.mod's own scope (`\$SET`), before
its L55 includes init_ext.vda: YES when the run's STAGES is YES in any case (L33), then `Yes` when SENSIS is
(L34), then YES when SPINES is (L35); else the value the run gives it.
"""
function stages_at_init_ext(g)
    s = first(gvisible(g, "STAGES"))
    yesi(k) = (x = first(gvisible(g, k)); x !== nothing && gif_equal(x, "YES"; ci=true))
    yesi("STAGES") && (s = "YES")
    yesi("SENSIS") && (s = "Yes")
    yesi("SPINES") && (s = "YES")
    return s
end

"""
    powerflo_gams(g, file, line) -> (; on, grid, react, scoped_run)

%POWERFLO% as the files after init_ext.vda read it (prep_ext.vda L37, pp_prelv.vda L114, mod_ext.vda L45,
equ_ext.vda L101: all `\$IFI`, so `on` is YES in any case). init_ext.vda L134-135 set the global YES on a
model with grid data (`grid`: PRC_REACT DEFINED, or `CARD(GR_PTDF)+CARD(GG_KGF)` above 0, GG_KGF cleared
when L133 finds %STAGES% exactly YES); a scoped `\$SET` of the run file hides that global (G62), and
nothing else in the source sets POWERFLO. `react`: PRC_REACT DEFINED. The data are those compiled where
the run reaches maindrv.mod (U15).
"""
function powerflo_gams(g, file, line)
    pv, po, ps = gvisible(g, "POWERFLO")
    react = first(gcondition1(g, "DEFINED PRC_REACT", false, file, line))
    kgf = stages_at_init_ext(g) == "YES" ? 0 : gevalexpr(g, "CARD(GG_KGF)", file, line)        # init_ext.vda L133
    grid = react || gevalexpr(g, "CARD(GR_PTDF)", file, line) + kgf > 0                       # L134-135
    v = ps ? pv : grid ? "YES" : pv
    return (on=v !== nothing && uppercase(v) == "YES", grid=grid, react=react, scoped_run=ps && po === :run)
end

"""
    controls_unported(g, file, line) -> Vector{String}

The run options TIMES.jl refuses, read from the compiled state where the run reaches `\$BATINCLUDE
maindrv.mod` (`gcontrol_include!`), each with the GAMS lines that read it (#223 d1, d2, d4). Empty when
the run uses none. Each check is exact at that line only for a name the source does not set again
after it, or whose later setting the check models (POWERFLO: init_ext.vda L134-135; IREAUXBAL:
powerflo.vda L221; XTQA: pp_qack.mod L212); the switch table of lane B's change 8 handoff (28 Dec 2026)
lists, for each name, the source lines that set it and the guards that read it. Not exact: SOLMIP, whose
global the source sets again at five places after maindrv.mod (all refused on their own data but prepret.dsc
L39, which any DSC YES that reaches it past init_ext.dsc L23's global NO reaches: a run file's own `\$SET DSC YES`,
or a `\$SETGLOBAL DSC YES` after `\$BATINCLUDE initmty.mod` where the DSC extension was not loaded there (L467), so
that init_ext.dsc does not run; change 18); and MIXLP, NONLP and SOLMIP are wider than
GAMS under the run's own SOLVE_NOW NO (solve.mod L22), which the compile cannot tell from run_model's line; and
VDA set YES in another case (`Yes`) is refused on every model, deliberately wider than GAMS, which differs from
YES only at uc_cap.mod L36-50 and rpt_ext.ier L9.

M1.5 change 18: the translated code takes every control from the table kept at this same place
(`maindrv_switches`), so a form GAMS reads otherwise (a `\$SETLOCAL`, a `\$SETGLOBAL` behind a `\$SET`,
quotes, a `\$IF`) no longer gives it another value. Seven checks stop the runs in which the table at this
line does not give the translated code what GAMS reads elsewhere (G93, G95, G119):
- a control that initsys.mod or initmty.mod reads (`INIT_READ`) and the run sets to another value after
  that file (`gcontrol_late!`): STEPPED and VAR_UC after a late TIMESTEP, the extensions after a late ETL;
- OBLONG (initmty.mod L427): the translated code's reading (`oblong_yes`, src/coef/coef_cpt.jl) against
  the value GAMS has here;
- %CTST% (initmty.mod L426-430): GAMS fixes it inside initmty.mod; `ctst` works it out from OBJ and OBLONG
  as they are here. They differ when OBJ or OBLONG is set after initmty.mod or in a DD file;
- RETIRE under PGPRIM ACT (L454);
- the loading of the DSC extension (L453, L467);
- DSC after init_ext.dsc L23;
- a value that keeps quotes of its own (`\$SET X "'YES'"`), for a name the source tests in a `\$IF`: GAMS
  takes one pair off where it compares `%X%` and cannot compile a test written `'%X%'`; the translated
  readers compare the value as written. PGPRIM is the exception: its value is meant to carry quotes
  (initmty.mod L138) and its readers take them off.

# GAMS: maindrv.mod L50, L83, L112-113; err_stat.mod L47, L65; solve.mod L22-33, L44; setglobs.gms L13, L21;
# eqmain.mod L23, L30; uc_cap.mod L36; init_ext.vda L134-135; cal_ire.mod L30; initmty.mod L426-430, L453-454,
# L467; init_ext.dsc L15-23, v4.9.8
"""
function controls_unported(g, file, line)
    out = String[]
    val(k) = first(gvisible(g, k))
    lit(k) = something(val(k), "%$k%")                         # an unset name stays as its text in GAMS
    is(k, v) = gif_equal(lit(k), v)                            # `$IF %K%==v`: case-exact, one pair of quotes off (G119)
    isi(k, v) = gif_equal(lit(k), v; ci=true)                  # `$IFI`

    # d4. maindrv.mod L83 ($IFI): the MODEL statement is skipped; L112-113: solve.mrg, not in the source
    isi("MERGE", "YES") &&
        push!(out, "maindrv.mod L83, L112-113 (MERGE YES: solve.mrg, and clears.mrg of spoint.mod L36, are not in the TIMES source; #223 d4)")
    # d2. err_stat.mod L47 ($IF, case-exact): no abort on an input or compile error; L65: none after a bad solve
    is("ERR_ABORT", "NO") &&
        push!(out, "err_stat.mod L47, L65 (ERR_ABORT NO: GAMS goes on after an error where TIMES.jl stops; #223 d2)")
    # d1. the solve type: solve.mod L24-25 keep the run's MIXLP and NONLP (else ''), L32 makes the method
    # '%MIXLP%%NONLP%P', L33 turns P into LP. Only a method other than LP is refused (L27-31 force NL or MI
    # under DAMAGE NLP, MICRO, MACRO, ETL and SOLMIP YES, which are refused on their own)
    mx, nl = something(val("MIXLP"), ""), something(val("NONLP"), "")
    method = strip(mx * nl * "P")
    if !(uppercase(method) in ("P", "LP"))
        isempty(strip(mx)) ||
            push!(out, "solve.mod L24, L32 (MIXLP $(repr(mx)) set by the run: L32 makes the method $method, not LP, for the solve " *
                       "GAMS runs unless SOLVE_NOW NO skips it (L22); refused until the mixed-integer features are translated)")
        isempty(strip(nl)) ||
            push!(out, "solve.mod L25, L32 (NONLP $(repr(nl)) set by the run: L32 makes the method $method, not LP, for the solve " *
                       "GAMS runs unless SOLVE_NOW NO skips it (L22); refused until after the M1.7 release)")
    end
    is("SOLMIP", "YES") &&
        push!(out, "solve.mod L31 (SOLMIP YES: L31 makes the method a MIP for the solve GAMS runs unless SOLVE_NOW NO skips it (L22); " *
                   "refused until the mixed-integer features are translated)")
    # d1. the user's hooks: www_in.cgi before the preprocessing, www_out.cgi after every SOLVE
    is("GAMS_CGI", "WWW") &&
        push!(out, "maindrv.mod L50, solve.mod L44 (GAMS_CGI WWW: the user's files www_in.cgi and www_out.cgi)")
    # d1. setglobs.gms (maindrv.mod L23) L13: `$IF NOT %DATAGDX%==YES $GOTO SYSD`, case-exact; only past it does
    # L21 (`$IF %DATAGDXI%==YES`, case-exact) start a second GAMS run that writes %RUN_NAME%_iedata.gdx.
    # initmty.mod L489 sets the global DATAGDX YES when DATAGDXI is YES there; a run file's own $SET hides it
    is("DATAGDX", "YES") && is("DATAGDXI", "YES") &&
        push!(out, "setglobs.gms L13, L21 (DATAGDXI YES, with DATAGDX YES where setglobs.gms reads it: a second GAMS run writes " *
                   "the interpolated data to %RUN_NAME%_iedata.gdx; initmty.mod L489 sets the global DATAGDX YES when DATAGDXI is YES there)")
    # d1. VDA: initmty.vda L8 sets the global YES; a run file's own $SET hides it (G62). eqmain.mod L23 ($IFI)
    # declares the VDA equations, uc_cap.mod L36 (case-exact) adds the ON-line capacity term of a user constraint.
    # A VDA YES in another case (Yes) is refused on every model, deliberately wider than GAMS: GAMS differs from YES
    # only at uc_cap.mod L36-50 (UC_ATTR ONLINE, ABS reserve flows) and rpt_ext.ier L9 (IER reports)
    v = val("VDA")
    if v !== nothing && v != "YES" && uppercase(v) == "YES"
        push!(out, "eqmain.mod L23, uc_cap.mod L36 (VDA is $(repr(v)) where GAMS reads it, not exactly YES: GAMS includes the VDA " *
                   "equations (L23, \$IFI) but jumps over the rest of uc_cap.mod (L36, case-exact): the ON-line capacity term of a " *
                   "user constraint with UC_ATTR ONLINE (L37-43) and, under ABS YES, its reserve-flow term (L44-50); TIMES.jl follows " *
                   "VDA YES, initmty.vda L8)")
    elseif v !== nothing && v != "YES"
        push!(out, "eqmain.mod L23, uc_cap.mod L36 (VDA is $(repr(v)) where GAMS reads it, not YES: GAMS leaves out the VDA " *
                   "equations (L23, \$IFI) and the rest of uc_cap.mod (L36-50: the ON-line capacity and reserve-flow terms of a user " *
                   "constraint); TIMES.jl follows VDA YES, initmty.vda L8)")
    end
    # pp_qack.mod L212-213 (the extended QA checks) had a refusal here until M1.5 change 18: TIMES.jl read VDA,
    # XTQA and DEBUG from the run file's own lines and GAMS from its compiled state. Both now read the compiled
    # values (`maindrv_switches`; src/model/qack_prep.jl L317-318), VDA being YES from initmty.vda L8.
    # d1. init_ext.vda L134-135: with grid data the source sets the global POWERFLO YES, which a run file's
    # own $SET hides (G62); TIMES.jl turns POWERFLO on from the data (data_switches!, src/model/equations.jl).
    # GAMS still includes powerflo.vda DECL where PRC_REACT is DEFINED (mod_vars.mod L95; G72)
    pf = nothing
    pfg() = (pf === nothing && (pf = powerflo_gams(g, file, line)); pf)
    if gvisible(g, "POWERFLO")[3]
        p = pfg()
        p.scoped_run && p.grid && !p.on &&
            push!(out, "init_ext.vda L134-135 (POWERFLO set by the run to a value that is not YES in any case, on a model with grid data: " *
                       "GAMS then leaves out powerflo.vda PREP (prep_ext.vda L37), the include at pp_prelv.vda L114 and the " *
                       "grid equations (mod_ext.vda L45-46, equ_ext.vda L101), while it still includes powerflo.vda DECL " *
                       "when PRC_REACT is defined (mod_vars.mod L95); TIMES.jl turns POWERFLO on from the data)")
    end
    # d1. cal_ire.mod L30 (`$IF SET IREAUXBAL %IREAUXBAL% %2 %5`): GAMS pastes the run's text into the trade
    # balance unless powerflo.vda L221 replaced it with its own global. L221 is in DECL, included where PRC_REACT
    # is DEFINED (mod_vars.mod L95): by data, or by powerflo.vda PREP's assignment (L191-192, G35), which runs under
    # POWERFLO (prep_ext.vda L37). A scoped $SET of the run file hides L221's global (G62). TIMES.jl never pastes
    # the run's text (src/model/eqcombal.jl L40 refuses it without POWERFLO, ireaux! builds L221's)
    iv, io, iscoped = gvisible(g, "IREAUXBAL")
    if iv !== nothing && io in (:run, :given)
        if iscoped
            push!(out, "cal_ire.mod L30 (IREAUXBAL set by the run file's own \$SET, which hides the global of powerflo.vda L221 (G62): " *
                       "GAMS pastes the run's text into the trade balance)")
        elseif !(pfg().react || pfg().on)
            push!(out, "cal_ire.mod L30 (IREAUXBAL set by the run with \$SETGLOBAL on a model where GAMS does not include powerflo.vda DECL " *
                       "(mod_vars.mod L95: PRC_REACT not DEFINED, POWERFLO not YES), so nothing replaces it at powerflo.vda L221: " *
                       "GAMS pastes the run's text into the trade balance)")
        end
    end
    # M1.5 change 18 (G93). initmty.mod L427 (`$IFI %OBJ%==MOD $SETGLOBAL OBLONG YES`). The translated code reads
    # OBLONG with `oblong_yes` (src/coef/coef_cpt.jl) from the table kept at this line. GAMS reads %OBLONG% with
    # `$IFI` (ppmain.mod L159, eqobj.mod L59, coef_alt.lin L43): the global of L427 unless a scoped `$SET OBLONG` of
    # the run file hides it or a `$SETGLOBAL OBLONG` after initmty.mod replaced it; and L427 did nothing when
    # OBJ became MOD only after initmty.mod. Stop when the two readings differ
    sw = switch_table(gvisible_all(g), gsnap(g).runset)
    ojl, ogams = oblong_yes(sw), isi("OBLONG", "YES")
    ojl != ogams &&
        push!(out, "initmty.mod L427 (OBLONG is $(repr(lit("OBLONG"))) and OBJ $(repr(lit("OBJ"))) where the run reaches maindrv.mod, so " *
                   "the GAMS files after it read OBLONG as $(ogams ? "" : "not ")YES; TIMES.jl reads it as $(ojl ? "" : "not ")YES. " *
                   "L427 sets the global OBLONG YES under OBJ MOD, as OBJ is inside initmty.mod; the run file's own \$SET OBLONG hides " *
                   "that global, a \$SETGLOBAL OBLONG after initmty.mod replaces it, and an OBJ MOD set after initmty.mod does not set it)")
    # M1.5 change 18. initmty.mod L426-430 fix the global %CTST% from OBJ and OBLONG as they are inside initmty.mod
    # (`**EPS` under OBJ ALT or LIN, `**0` under OBLONG YES); nothing sets it afterwards (a run's own setting is
    # stopped: `gcontrol_set!`). `ctst` (src/coef/coef_cpt.jl) works it out from OBJ and OBLONG of the table, which
    # are their values at this line: different when one was set after initmty.mod or with `$SETGLOBAL` in a DD
    # file. (A compile without initmty.mod has no global CTST and is not checked)
    if haskey(g.globals, "CTST")
        cg, cj = something(val("CTST"), ""), ctst(sw)
        cg != cj &&
            push!(out, "initmty.mod L426-430 (%CTST% is $(repr(cg)) in GAMS, fixed inside initmty.mod from OBJ and OBLONG as they are there; " *
                       "TIMES.jl works out $(repr(cj)) from OBJ $(repr(lit("OBJ"))) and OBLONG $(repr(lit("OBLONG"))) as they are where the " *
                       "run reaches maindrv.mod: OBJ or OBLONG was set after \$BATINCLUDE initmty.mod, or with \$SETGLOBAL in a DD file, " *
                       "or the run's own \$SET OBLONG hides the global of L427)")
    end
    # M1.5 change 18 (G93). initmty.mod L454 (`$IF %PGPRIM%==ACT $SETGLOBAL RETIRE 'YES'`, case-exact, PGPRIM being
    # `'ACT'` from L138 unless the run set it): `retire_switch` (src/ext/dsc/prepret.jl L24-27) takes RETIRE as YES
    # when PGPRIM is ACT in any case, else as the run's value. GAMS reads %RETIRE% with `$IFI` (prepret.dsc L16, L18,
    # L39-40) and `$IF SET` (preppm.mod L57): the global of L454 unless the run file's own `$SET RETIRE` hides it
    # or a `$SETGLOBAL RETIRE` after initmty.mod replaced it
    # (PGPRIM is set in every run that includes initmty.mod, L138; a compile without it is not checked)
    pgj = uppercase(strip(something(val("PGPRIM"), ""), ['\'', '"']))
    rg = uppercase(something(val("RETIRE"), ""))
    rj = pgj == "ACT" ? "YES" : rg
    val("PGPRIM") !== nothing && rj != rg &&
        push!(out, "initmty.mod L454 (RETIRE is $(repr(lit("RETIRE"))) where GAMS reads it, with PGPRIM $(repr(lit("PGPRIM"))): L454 sets " *
                   "the global RETIRE YES when PGPRIM is exactly ACT; the run file's own \$SET RETIRE hides it, and a \$SETGLOBAL " *
                   "RETIRE after initmty.mod replaces it; TIMES.jl takes RETIRE as YES whenever PGPRIM is ACT in any case)")
    # M1.5 change 18 (G95). The DSC extension. initmty.mod L453 (`$IF %DSCAUTO%==YES $SETGLOBAL DSC YES`, case-exact)
    # and L467 (`$IFI '%DSC%' == YES`: DSC joins %EXTEND%, whose files main_ext.mod then includes at every stage);
    # `dsc_loaded` (src/ext/dsc/init_ext.jl L60) decides the same from DSC and DSCAUTO as they are here. The two
    # differ when a value was set or hidden between L453 and this line
    ext = "DSC" in split(uppercase(something(val("EXTEND"), "")))
    jl = uppercase(something(val("DSC"), "")) == "YES" || val("DSCAUTO") == "YES"       # `dsc_loaded`: the values as written
    ext != jl &&
        push!(out, "initmty.mod L453, L467 (the DSC extension: GAMS $(ext ? "loaded" : "did not load") it at initmty.mod L467-476 " *
                   "(%EXTEND% is $(repr(lit("EXTEND")))), while DSC is $(repr(lit("DSC"))) and DSCAUTO $(repr(lit("DSCAUTO"))) where the run " *
                   "reaches maindrv.mod, from which TIMES.jl $(jl ? "runs" : "leaves out") init_ext.dsc: a value set after " *
                   "initmty.mod, or a \$SET of the run file that hides the global of L453)")
    # init_ext.dsc L15, L18, L23: `$SETGLOBAL DSC %DSC%`, NO on a model without PRC_DSCNCAP, which TIMES.jl follows
    # (init_ext_dsc!, src/ext/dsc/init_ext.jl L55). A scoped `$SET DSC YES` of the run file hides that global (G62):
    # the files after it read YES (prep_ext.dsc L12, ppm_ext.dsc L12, equ_ext.dsc L11, mod_ext.dsc L9, prepret.dsc L39)
    dv, _, dscoped = gvisible(g, "DSC")
    ext && jl && dscoped && dv !== nothing && uppercase(dv) == "YES" && !first(gcondition1(g, "DEFINED PRC_DSCNCAP", false, file, line)) &&
        push!(out, "init_ext.dsc L15-23 (DSC set YES by the run file's own \$SET on a model without PRC_DSCNCAP: L23 sets the global " *
                   "DSC NO, which the run's \$SET hides (G62), so prep_ext.dsc L12, ppm_ext.dsc L12, equ_ext.dsc L11, mod_ext.dsc L9 " *
                   "and prepret.dsc L39 read YES in GAMS; TIMES.jl follows the global NO. \$SET DSCAUTO YES loads the extension without this)")
    # M1.5 change 18 (G119). A control initsys.mod or initmty.mod reads (`INIT_READ`), given another value by the run
    # after that file: what the file fixed from it stays as for the earlier value (the years, %CTST%, STEPPED and
    # VAR_UC, the extensions loaded), while every later file, and the table TIMES.jl reads, has the later one
    for k in sort!(collect(keys(gsnap(g).late)))
        was, lf, ll = gsnap(g).late[k]
        was == val(k) && continue
        show(x) = x === nothing ? "not set" : repr(x)
        push!(out, "$(INIT_READ[k] == 1 ? "initsys.mod" : "initmty.mod") reads %$k% ($k was $(show(was)) there and is $(show(val(k))) where the run " *
                   "reaches maindrv.mod, changed at $lf L$ll: what the file fixed from the earlier value stays in GAMS, while the " *
                   "files after it, and TIMES.jl, read the later one. Set $k before \$BATINCLUDE $(INIT_READ[k] == 1 ? "initsys.mod" : "initmty.mod"))")
    end
    # M1.5 change 18 (G119). A value of the run that keeps quotes of its own (`$SET SPINES "'YES'"`: the value is
    # 'YES' with its single quotes). GAMS's `$IF %X%==YES` takes one pair of quotes off the text, so it is true;
    # a test written `'%X%'==YES` (eqmain.mod L30 SPINES, solve.mod L27 DAMAGE, ...) is then `''YES''==YES`,
    # which GAMS cannot compile (error 409). The translated readers compare the value as written. PGPRIM is
    # meant to carry quotes (initmty.mod L138) and its readers take them off
    for (k, (v, origin, _)) in sort!(collect(gvisible_all(g)); by=first)
        origin === :run && k != "PGPRIM" && !isempty(v) && v[1] in ('\'', '"') || continue
        src = gfind(g, "maindrv.mod", file)
        src !== nothing && k in if_tested_names(dirname(src)) || continue
        push!(out, "the \$IF lines that test %$k% ($k is $(repr(v)) where the run reaches maindrv.mod, a value that keeps quotes of its " *
                   "own: GAMS takes one pair of quotes off where it compares %$k%, and cannot compile a test written '%$k%'; " *
                   "TIMES.jl compares the value as written. Write the value without the inner quotes)")
    end
    return out
end

const IF_TESTED = Dict{String,Set{String}}()

"""
    if_tested_names(dir) -> Set{String}

The names the TIMES source in `dir` tests in a `\$IF`, `\$IFI` or `\$IFE` line (every `%NAME%` on such a
line), upper-cased; read once per folder. For the check of `controls_unported` on values that keep quotes
of their own (M1.5 change 18, G119).

# GAMS: every `\$IF` line of the source, v4.9.8
"""
function if_tested_names(dir::AbstractString)
    get!(IF_TESTED, String(dir)) do
        names = Set{String}()
        for f in readdir(dir; join=true)
            isfile(f) || continue
            for ln in eachline(f)
                isvalid(ln) && occursin(r"^\$\s*if[ie]?\s"i, ln) || continue
                foreach(m -> push!(names, uppercase(m[1])), eachmatch(r"%(\w+)%", ln))
            end
        end
        names
    end
end

# ---- M1.5 change 18: the controls as GAMS compiles them -----------------------------------------

"""
    ControlSnap

What the reader keeps of the run's control variables (`g.snap`, made by `gsnap`):
- `at`: every name with a value where the run reaches `\$BATINCLUDE maindrv.mod`, as `gvisible` gives it
  (value, origin, scoped): the value maindrv.mod and the files it includes see (G62);
- `file`, `line`: that line;
- `l45`: the same names where maindrv.mod reaches its L45 (a compile with `full=true`), after setglobs.gms
  (L23) and maindrv.mod L24-41: kept to check `maindrv_switches` and `maindrv_controls` against the
  reader's own compile of those lines (test/unit/test_m15_switches.jl);
- `runset`: the globals a file of the run's own has set with `\$SETGLOBAL` at any time, also those the
  source set again afterwards (`gcontrol_set!`);
- `seen`: 1 once the run has included initsys.mod, 2 once it has included initmty.mod;
- `late`: the names of `INIT_READ` a file of the run's own set or dropped after the file that reads them,
  each with the value it had just before (nothing: not set) and the file and line of that first change
  (`gcontrol_late!`);
- `only`: a compile made for the table alone (`run_switches`): it refuses nothing and ends at the include
  of maindrv.mod (`ControlsDone`).

# GAMS: maindrv.mod L23-45 (what the files it includes see); setglobs.gms L339, v4.9.8
"""
mutable struct ControlSnap
    only::Bool
    at::Union{Nothing,Dict{String,Tuple{String,Symbol,Bool}}}
    file::String
    line::Int
    l45::Union{Nothing,Dict{String,String}}
    runset::Set{String}
    seen::Int
    late::Dict{String,Tuple{Union{Nothing,String},String,Int}}
end
ControlSnap(only::Bool=false) = ControlSnap(only, nothing, "", 0, nothing, Set{String}(), 0,
                                            Dict{String,Tuple{Union{Nothing,String},String,Int}}())

"""
Thrown at the include of maindrv.mod by a compile made for the table of controls alone (`run_switches`).

# GAMS: the run file's `\$BATINCLUDE maindrv.mod` line (no line of the source), v4.9.8
"""
struct ControlsDone <: Exception end

"""
The compile's `ControlSnap`, made on first use.

# GAMS: none (the reader's own record), v4.9.8
"""
gsnap(g) = (g.snap === nothing && (g.snap = ControlSnap()); g.snap::ControlSnap)

"""
Every name with a value a file included from the current one sees, as `gvisible` gives it: the scoped
values (`\$SET`) of every file open at this line, then the globals; no `\$SETLOCAL` (G62, G119).

# GAMS: the scoping of `\$SET`, `\$SETGLOBAL` and `\$SETLOCAL` (e.g. initmty.mod L435-437 with initmty.stc L10), v4.9.8
"""
function gvisible_all(g)
    names = Set{String}(keys(g.globals))
    foreach(l -> union!(names, keys(l.scoped)), g.stack)
    out = Dict{String,Tuple{String,Symbol,Bool}}()
    for k in names
        v, o, s = gvisible(g, k)
        v === nothing || (out[k] = (v, o, s))
    end
    return out
end

"""
    SOURCE_GLOBALS

The names whose `\$SETGLOBAL` by the TIMES source, made before maindrv.mod, `maindrv_switches` keeps, with
the lines (v4.9.8). Each carries a choice of the run to the files that read the name, and the translated
code reads it with GAMS's meaning:
- VDA: initmty.vda L8 (YES in every run; the extended QA checks, pp_qack.mod L213);
- OBLONG: initmty.mod L427 (YES under OBJ MOD); VARCOST: L431 (LIN under OBLONG with OBJ ALT);
- VAR_UC: initmty.mod L447 (a stepped run), L448 (a GAMS licence of level 2);
- DSC: initmty.mod L453 (DSCAUTO exactly YES), initmty.dsc L8 (the extension is loaded);
- DATAGDX: initmty.mod L489 (DATAGDXI YES).
Every other global the source sets before maindrv.mod is left out of the table, as before M1.5 change 18:
the translated code has it as a constant or works it out itself, and some readers test whether a name is
set at all (STEPPED and RPOINT in src/model/bndmain.jl L136-139; MACRO, `N` from initmty.mod L485, in
src/ext/vda/prep_ext.jl L41 and src/coef/coef_ext.jl L57). They are: initsys.mod L35-36 BOTIME and
EOTIME (the readers' defaults), L107 MAXSOW (96), initmty.mod L20-22 G2X6 and OBMAC, L138 PGPRIM (the readers' default), L367
DFLBL, L415-417 GDXPATH, SYSPREFIX and PRF, L426-430 CTST (`ctst`, src/coef/coef_alt.jl), L441 RPOINT,
L445-446 STEPPED (`stepped`), L454 RETIRE and DSCAUTO (`retire_switch`, src/ext/dsc/prepret.jl), L458-473
EXTEND, L485 MACRO; and the globals the extension files set when they are named as arguments of
`\$BATINCLUDE initmty.mod` or loaded by a switch: initmty.stc L10 STAGES (also under SENSIS and SPINES,
initmty.mod L435-437, where the translated code works STAGES out from the run's three values as maindrv.mod
L33-35 do), initmty.mlf L9-10 and initmty.tm L8 MACRO and SPOINT, initmty.abs L8 ABS, initmty.cli L10 CLI.
Checked against GAMS 54.6.1 on 31 Dec 2026: the table equals GAMS's values at the maindrv.mod line on 62
run files (G119).

# GAMS: initmty.vda L8; initmty.mod L427, L431, L447-448, L453, L489; initmty.dsc L8; the lines named above, v4.9.8
"""
const SOURCE_GLOBALS = Dict{String,Vector{Pair{String,Int}}}(
    "VDA" => ["initmty.vda" => 8],
    "OBLONG" => ["initmty.mod" => 427],
    "VARCOST" => ["initmty.mod" => 431],
    "VAR_UC" => ["initmty.mod" => 447, "initmty.mod" => 448],
    "DSC" => ["initmty.mod" => 453, "initmty.dsc" => 8],
    "DATAGDX" => ["initmty.mod" => 489],
)

"""
    maindrv_switches(g) -> Dict{String,String}

The run's control variables as the translated code takes them (`TimesModel(...; switches)`, `gswitch`): the
value each name the run set has in GAMS where the run reaches `\$BATINCLUDE maindrv.mod`, as the files
included from there see it. The reader compiled the run file, initsys.mod, initmty.mod, the extension
files initmty.* and the DD files to that line as GAMS does, so (G62, G93, G94):
- a `\$SET` of the run file is seen, and hides a `\$SETGLOBAL` of the same name, whoever made it and when;
- a `\$SETLOCAL` of the run file is not seen, and a `\$SET` inside an included file is gone when it ends;
- a `\$SETGLOBAL` of the run (the run file or a DD file) is seen unless hidden, with its last value, or
  with the source's value when the source set the name again after it;
- a line behind a false `\$IF` or jumped over by a `\$GOTO` is not read; one pair of quotes of either kind
  is taken off a value; a line after the include of maindrv.mod is not seen by it;
- a `\$DROP`, `\$DROPGLOBAL` or `\$DROPLOCAL` takes the value away (G120).

Of the globals the TIMES source sets itself, the table holds the six of `SOURCE_GLOBALS`, and any other
name the run also set with `\$SETGLOBAL` before the source set it again, with the source's value, which is
the one GAMS reads (a run's `\$SETGLOBAL ABS YES`, CLI or STAGES before initmty.mod, set again by initmty.abs
L8, initmty.cli L10, initmty.stc L10; its RPOINT, set to NO by initmty.mod L441); unless a `\$SET` of the run
file hides them. TIMESED: setglobs.gms L339 (`\$SETGLOBAL TIMESED 0`), in the first file
maindrv.mod includes (L23), sets the global again, so a global TIMESED of the run never reaches a file
that reads it: the value is the run file's own `\$SET`, else 0 (G94). A name given to the compile from
outside (`compile_run`'s `globals`: `run_model` gives RUN_NAME) is left out, as before this change (U27).

The lines of maindrv.mod after L23 are not applied here: the translated steps apply L25-26, L33-36 and
L71 where they read the names, and make the source's later settings themselves (init_ext.dsc L23,
init_ext.vda L134-135, stages.stc L20). `maindrv_controls` applies L25-26 and L33-36 for the report code.

# GAMS: initmty.mod L427, L431, L447-448, L453, L489, initmty.dsc L8, initmty.vda L8, setglobs.gms L339,
# maindrv.mod L23, v4.9.8
"""
function maindrv_switches(g)
    s = gsnap(g)
    s.at === nothing && throw(ArgumentError("maindrv_switches: the compile did not reach \$BATINCLUDE maindrv.mod"))
    return switch_table(s.at, s.runset)
end

# the table of `maindrv_switches` from the names visible at the maindrv.mod line (`gvisible_all`) and the
# globals the run set (`ControlSnap.runset`)
function switch_table(at, runset)
    sw = Dict{String,String}()
    for (k, (v, origin, scoped)) in at
        (origin === :run || (origin === :times && (haskey(SOURCE_GLOBALS, k) || k in runset))) || continue
        k == "TIMESED" && !scoped && (v = "0")                                     # setglobs.gms L339
        sw[k] = v
    end
    return sw
end

"""
    maindrv_controls(switches) -> Dict{String,String}

The table `switches` (`maindrv_switches`, `run_switches`: the controls where the run reaches the include
of maindrv.mod) after maindrv.mod L25-26 and L33-36, which `\$SET` in maindrv.mod's own scope, so that
every file it includes afterwards reads these values (ppmain.mod at L56 to rptmain.mod at L120):
- L25 `\$IFI %MICRO%%TIMESED%==YES0 \$SET TIMESED YES`; a table without TIMESED has the 0 of setglobs.gms L339;
- L26 `\$IFI %MACRO%==YES \$SET MACRO 'YES' SET TIMESED 0`;
- L33 `\$IFI %STAGES% == YES \$SET STAGES YES`, L34 `\$IFI %SENSIS% == YES \$SET STAGES Yes`,
  L35 `\$IFI %SPINES% == YES \$SET STAGES YES`;
- L36 `\$IF %STAGES% == YES \$SET SENSIS 'NO' SET OBJANN NO` (case-exact: not after L34's `Yes`).
A name that is not set is in GAMS its own text (`%MICRO%`), which equals no value tested here. Each test
is GAMS's comparison (`gif_equal`): a value that keeps quotes of its own loses one pair, so the run's
`\$SET SENSIS "'YES'"` gives STAGES `Yes` at L34 and its `\$SET STAGES "'YES'"` gives STAGES YES, SENSIS NO
and OBJANN NO (G119).

# GAMS: maindrv.mod L25-26, L33-36, setglobs.gms L339, v4.9.8
"""
function maindrv_controls(switches::AbstractDict)
    c = Dict{String,String}(uppercase(String(k)) => String(v) for (k, v) in switches)
    haskey(c, "TIMESED") || (c["TIMESED"] = "0")                                  # setglobs.gms L339
    lit(k) = get(c, k, "%$k%")
    isi(k) = gif_equal(lit(k), "YES"; ci=true)
    gif_equal(lit("MICRO") * lit("TIMESED"), "YES0"; ci=true) && (c["TIMESED"] = "YES")   # L25
    isi("MACRO") && (c["MACRO"] = "YES"; c["TIMESED"] = "0")                       # L26
    isi("STAGES") && (c["STAGES"] = "YES")                                         # L33
    isi("SENSIS") && (c["STAGES"] = "Yes")                                         # L34
    isi("SPINES") && (c["STAGES"] = "YES")                                         # L35
    gif_equal(lit("STAGES"), "YES") && (c["SENSIS"] = "NO"; c["OBJANN"] = "NO")    # L36
    return c
end

"""
    REPORT_CONTROLS

Seven of the controls rptmain.mod and solsetv.v3 read at compile time, the ones plan-q42 names: STAGES
(rptmain.mod L14, L22 and solsetv.v3 L11: `\$IF`, case-exact), VDA (rptmain.mod L17, `\$IFI`), SENSIS (L18,
`\$IFI`), MACRO (L20, `\$IFI`), PGPRIM (solsetv.v3 L178-179, pasted as text), PUNITS (L183, `\$IFI`); and
SPINES, which decides STAGES at maindrv.mod L35. A chosen subset: the report files read more controls,
left out here and read from the table by their own readers: DUMPSOL (rptmain.mod L15), SOLVEDA (L19;
solsetv.v3 L15-16), CLI (solsetv.v3 L14), RPT_TOP (solsetv.v3 L204).

# GAMS: rptmain.mod L14-22; solsetv.v3 L11, L14-16, L178-179, L183, L204, v4.9.8
"""
const REPORT_CONTROLS = ("VDA", "STAGES", "SENSIS", "SPINES", "MACRO", "PUNITS", "PGPRIM")

"""
    report_controls(switches) -> Dict{String,Union{String,Nothing}}

The seven `REPORT_CONTROLS` as rptmain.mod (maindrv.mod L120) and solsetv.v3 (rptmain.mod L19) read them:
the table `switches` (`maindrv_switches`, `run_switches`, a model's `tm.switches`) after maindrv.mod
L25-26 and L33-36 (`maindrv_controls`); `nothing` for a name that is not set (GAMS then compares the
text `%NAME%`). Nothing in the source sets one of the seven between maindrv.mod L36 and L120 in a scope
rptmain.mod sees (readbprice.mod L20 and rpt_ext.mlf set MACRO and TIMESED in their own scope). Two names
are never unset in GAMS, and the table leaves the source's own setting of them out (`SOURCE_GLOBALS`), so
they get GAMS's value here when the table has none: PGPRIM is `'ACT'`, with its single quotes (initmty.mod
L138, `\$IF NOT SET PGPRIM \$SETGLOBAL PGPRIM "'ACT'"`), and MACRO is `N` (L485, `\$IF NOT SET MACRO
\$SETGLOBAL MACRO N`). VDA is YES from initmty.vda L8 in a compiled table; a table written by hand
without VDA gives `nothing`.

# GAMS: rptmain.mod L14-22, solsetv.v3 L11, L178-179, L183, maindrv.mod L25-26, L33-36, L120,
# initmty.mod L138, L485, v4.9.8
"""
function report_controls(switches::AbstractDict)
    c = maindrv_controls(switches)
    haskey(c, "PGPRIM") || (c["PGPRIM"] = "'ACT'")                                 # initmty.mod L138
    haskey(c, "MACRO") || (c["MACRO"] = "N")                                       # initmty.mod L485
    return Dict{String,Union{String,Nothing}}(k => get(c, k, nothing) for k in REPORT_CONTROLS)
end

"""
    gcontrol_include!(g, parts, file, line)

Called by the reader for every `\$BATINCLUDE` and `\$INCLUDE` (`parts`: the file and its arguments),
before the file is looked for. Stops the run with an `UnportedError`:
- at `maindrv.mod`, when the run uses an option of `controls_unported`; there it first keeps the table of
  controls (`ControlSnap`, `maindrv_switches`; M1.5 change 18);
- at `initmty.mod`, for an argument TIMES.jl does not take (`INITMTY_ARGS`; initmty.mod L473, L476);
- at initmty.mod L502, the `\$INCLUDE _dd_.dd` of the data loaded from a GDX file (DATAGDX, L492-506).

# GAMS: maindrv.mod L23-45; initmty.mod L453, L467, L473, L476, L492-506; main_ext.mod L19-20, v4.9.8
"""
function gcontrol_include!(g, parts, file, line)
    f = lowercase(basename(parts[1]))
    s = gsnap(g)
    f in ("initsys.mod", "initsys") && (s.seen = max(s.seen, 1))                   # `gcontrol_late!`
    f in ("initmty.mod", "initmty") && (s.seen = 2)
    if f == "maindrv.mod"
        # M1.5 change 18: the controls as maindrv.mod and its files see them, kept for `maindrv_switches`
        s.at === nothing && (s.at = gvisible_all(g); s.file = String(file); s.line = line)
        s.only && throw(ControlsDone())
        u = controls_unported(g, file, line)
        isempty(u) || throw(UnportedError(join(u, "; ")))
    elseif f == "err_stat.mod" && lowercase(basename(file)) == "maindrv.mod" && s.at !== nothing && s.l45 === nothing
        s.l45 = Dict(k => first(v) for (k, v) in gvisible_all(g))      # maindrv.mod L45: after setglobs.gms and L24-41
    elseif s.only
        # the table only: no refusal. But an extension named as an argument of initmty.mod sets globals the table
        # leaves out (`SOURCE_GLOBALS`: initmty.stc L10 STAGES, initmty.mlf L9-10 MACRO and SPOINT, initmty.abs L8,
        # initmty.cli L10), so the table would not say what the run chose: stop
        if f in ("initmty.mod", "initmty")
            bad = [a for a in parts[2:end] if !isempty(a) && !(uppercase(a) in INITMTY_ARGS) &&
                   gfind(g, "initmty.$(lowercase(a))", file) !== nothing]
            isempty(bad) || throw(ArgumentError("run_switches: $(basename(file)) L$line names the extension $(join(bad, ", ")) as an " *
                "argument of \$BATINCLUDE initmty.mod; initmty.$(lowercase(bad[1])) sets controls with \$SETGLOBAL that the table of " *
                "switches does not hold (initmty.mod L473, L476). Set the extension's switch in the run file instead"))
        end
    elseif f in ("initmty.mod", "initmty")
        # initmty.mod L453 ($IF, case-exact) and L467 ($IFI): the DSC extension is loaded by the switches
        dsc = isi_visible(g, "DSC", "YES") || gif_equal(something(first(gvisible(g, "DSCAUTO")), "%DSCAUTO%"), "YES")
        # an argument whose stage files exist nowhere is added to %EXTEND% and includes nothing (main_ext.mod L20)
        found(a) = [basename(p) for p in (gfind(g, "$s.$(lowercase(a))", file) for s in MAIN_EXT_STAGES) if p !== nothing]
        bad = [(a, found(a)) for a in parts[2:end] if !isempty(a) && !(uppercase(a) in INITMTY_ARGS && (uppercase(a) != "DSC" || dsc))]
        filter!(b -> !isempty(b[2]), bad)
        isempty(bad) || throw(UnportedError(
            "initmty.mod L473, L476 (the extension $(join(first.(bad), ", ")) named as an argument of \$BATINCLUDE initmty.mod: " *
            "main_ext.mod L19-20 includes $(join(unique(vcat(last.(bad)...)), ", ")) at their stages; TIMES.jl does not)"))
    elseif f == "_dd_.dd" && lowercase(basename(file)) == "initmty.mod"
        throw(UnportedError("initmty.mod L492-506 (DATAGDX: the data loaded from %RUN_NAME%~data.gdx or _dd_.gdx)"))
    end
    return nothing
end

isi_visible(g, k, v) = (x = first(gvisible(g, k)); x !== nothing && gif_equal(x, v; ci=true))
