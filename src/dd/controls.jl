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

"""
    stages_at_init_ext(g)

%STAGES% as init_ext.vda L133 reads it: maindrv.mod L33-35 set it in maindrv.mod's own scope (`\$SET`), before
its L55 includes init_ext.vda: YES when the run's STAGES is YES in any case (L33), then `Yes` when SENSIS is
(L34), then YES when SPINES is (L35); else the value the run gives it.
"""
function stages_at_init_ext(g)
    s = first(gvisible(g, "STAGES"))
    yesi(k) = (x = first(gvisible(g, k)); x !== nothing && uppercase(x) == "YES")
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
    solve_now_unported(g) -> Vector{String}

The refusal of a stochastic run that sets SOLVE_NOW NO where TIMES v4.9.8 on GAMS 54.6.1 does not compile it
(M1.5 change 24; m15-q1, James, 31 Dec 2026). With SOLVE_NOW NO no SOLVE statement is compiled (solve.mod
L22), and two kinds of stochastic run then compile code that reads equation marginals and variable levels
which nothing has assigned: error 141. Each compiles with SOLVE_NOW YES. Seen in compile-only runs of
demo12 forms (GAMS 54.6.1, 31 Dec 2026); the test file holds the result of each form.

1. A SENSIS run without SPINES, not stepped by TIMESTEP. maindrv.mod L34 sets %STAGES% to `Yes` under SENSIS
   (L33 before it, so STAGES YES beside SENSIS changes nothing; L35 after it, so SPINES YES in any case makes
   it `YES`). L110 (`\$IFI`) then takes solve.stc, whose L54 (`\$IF %STAGES%==YES \$GOTO ENDPHASE1`, case-exact)
   does not jump, so L56 includes the report code of rptlite.rpt (first error at eqobjvar.rpt L104; four of
   the six lines in error read equation marginals, two read variable levels). Where STEPPED is set without
   TIMESTEP (by FIXBOH, initmty.mod L445, or by the run itself), maindrv.mod L111 takes solve.stp instead,
   whose L13 does not stop the run (it does only with TIMESTEP), L16 sets STEPPED NO and L292-294 include
   solve.stc: the same L56 (first error at rptmisc.rpt L31, through rptlite.rpt L156).
2. A SPINES run stepped by TIMESTEP, with or without SENSIS, STAGES or FIXBOH. solve.stp L10-11 leave
   STEPPED YES under SPINES, L293 takes solve.mod, and L316 (after L296, which jumps only where STEPPED is not
   YES) includes pextlevs.stc, whose L16-21 read the marginals of the stochastic equations and L41 the level
   of %VAR%_RCAP (first error at pextlevs.stc L16).

Not refused here, because GAMS compiles the run with NO: STAGES YES alone, also with FIXBOH or STEPPED YES
(solve.stc jumps over its three report blocks, L54, L85, L124); SPINES YES without TIMESTEP, also beside SENSIS YES; and
INTEXT_ONLY YES in any case (maindrv.mod L57, `\$IFI`, jumps to SKIPTOEND before L113). Nor is a run that
GAMS fails to compile with SOLVE_NOW YES as well, for another reason: RPOINT other than NO (L105 jumps to
the reports), MERGE YES (L112: solve.mrg, refused on its own), a SENSIS or STAGES run with TIMESTEP and no
SPINES (solve.stp L13, error 343), and STEPPED set to `+` without TIMESTEP (eqobsalv.mod L24-25 then skip
the salvage coefficients, which solve.stp L127 computes only with TIMESTEP: error 66 at the SOLVE statement
with YES).

Forms of the two kinds that get this refusal although GAMS fails them with SOLVE_NOW YES as well, for another
reason (no run GAMS compiles is refused by them): SENSIS or SPINES set only after initmty.mod (error 120, prep_ext.stc L10);
FIXBOH with an LPOINT whose gdx file is not there (spoint.mod L49, error 343); VAR_UC set by the run's own
`\$SET` to anything but exactly YES, which hides the global YES of stages.stc L20 (L21 aborts, error 343); SPINES with an
empty TIMESTEP (solve.stp L43, error 119) or with TIMESED YES (eqobjels.mod L49, error 140); VDA NO (pp_actef.vda L56,
error 140; refused on its own too).

Wider than GAMS in one case: a run that turns error 141 off itself (`\$ONIMPLICITASSIGN`) compiles in GAMS,
in both kinds; the reader keeps no record of that line (`G_NOEFFECT`, src/dd/compile.jl).

The names are read as maindrv.mod sees them where the run includes it; a name the run sets only after
initmty.mod is M1.5 change 18's. The run's own SOLVE_NOW is the one `run_model` keeps (`run_solve_now`,
src/run.jl). A compile without it, such as `scripts/m13_gate.jl --from-dd` on the harness's copy of a
SENSIS run, is not refused: the NO there is the harness's. The check runs where the run reaches maindrv.mod,
before the refusal of the stochastic extension (`init_ext_vda_unported`) and before `run_model` returns
`:stepped` for a stepped run it does not solve, and does not depend on either.

# GAMS: solve.stc L54-56, L85-86, L124-125; solve.stp L9-13, L16, L127, L292-296, L316; pextlevs.stc L16-21, L41;
# maindrv.mod L33-35, L38, L57, L105, L110-113; initmty.mod L445-446; eqobsalv.mod L24-25; solve.mod L22, v4.9.8
"""
function solve_now_unported(g)
    out = String[]
    run_solve_now(g) == "NO" || return out
    val(k) = first(gvisible(g, k))
    # maindrv.mod L57 (INTEXT_ONLY: no solve file is compiled), L105 (RPOINT: the reports, with YES too),
    # L112 (MERGE: solve.mrg)
    (isi_visible(g, "INTEXT_ONLY", "YES") || val("RPOINT") != "NO" || isi_visible(g, "MERGE", "YES")) && return out
    timestep = val("TIMESTEP") !== nothing          # `$IF SET TIMESTEP`: maindrv.mod L38, solve.stp L13, L16
    stepped = val("STEPPED")                        # `$IF SET STEPPED`: maindrv.mod L111
    if isi_visible(g, "SPINES", "YES")              # solve.stp L10, L293, L316: `$IFI`
        timestep &&
            push!(out, "solve.stp L316 (SOLVE_NOW NO in a SPINES run stepped by TIMESTEP: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141, " *
                       "first at pextlevs.stc L16. L316 includes pextlevs.stc, which reads the marginals and levels of the stochastic model, and " *
                       "with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without " *
                       "a solve, leave SOLVE_NOW NO out and call run_model with solve=false)")
    elseif stages_at_init_ext(g) == "Yes" && !timestep        # SENSIS; with TIMESTEP solve.stp L13 stops the run
        if stepped === nothing
            push!(out, "solve.stc L56 (SOLVE_NOW NO in a SENSIS run: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141. " *
                       "L56 includes the report code of rptlite.rpt, and " *
                       "with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without " *
                       "a solve, leave SOLVE_NOW NO out and call run_model with solve=false)")
        elseif stepped != "+"                       # `+`: eqobsalv.mod L24-25, error 66 with YES
            push!(out, "solve.stc L56, through solve.stp L292-294 (SOLVE_NOW NO in a SENSIS run with STEPPED set, by FIXBOH or by the run, " *
                       "and no TIMESTEP: TIMES v4.9.8 on GAMS 54.6.1 does not compile it, error 141. " *
                       "L56 includes the report code of rptlite.rpt, and " *
                       "with SOLVE_NOW NO there is no SOLVE statement before it (solve.mod L22). To check the data without " *
                       "a solve, leave SOLVE_NOW NO out and call run_model with solve=false)")
        end
    end
    return out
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
GAMS under the run's own SOLVE_NOW NO (solve.mod L22, which jumps to L46, over L24-37): these three do not read SOLVE_NOW,
which is `run_model`'s own NO where maindrv.mod is included. Since M1.5 change 10 `run_model` keeps the run's own
value beside it (`run_solve_now`, src/run.jl) and does not solve such a run; the three refusals were left as wide; and
VDA set YES in another case (`Yes`) is refused on every model, deliberately wider than GAMS, which differs from
YES only at uc_cap.mod L36-50 and rpt_ext.ier L9. A name the translated code takes from
`run_switches` set in a form GAMS reads otherwise is M1.5 change 18's.
"""
function controls_unported(g, file, line)
    out = String[]
    val(k) = first(gvisible(g, k))
    is(k, v) = val(k) == v                                     # `$IF %K%==v`: case-exact
    isi(k, v) = (x = val(k); x !== nothing && uppercase(x) == uppercase(v))   # `$IFI`
    lit(k) = something(val(k), "%$k%")                         # an unset name stays as its text in GAMS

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
    # m15-q1 (M1.5 change 24): a stochastic run that sets SOLVE_NOW NO where GAMS does not compile it
    append!(out, solve_now_unported(g))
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
    # d1. pp_qack.mod L212 ($IFI '%DEBUG%'==YES $SET XTQA YES), L213 ($IFI NOT '%VDA%%XTQA%'==YESYES $GOTO FINISH):
    # the extended QA checks. TIMES.jl takes the three from the run file's own $SET lines (src/model/qack_prep.jl
    # L317-318). Nothing else sets them after maindrv.mod; initmty.vda L8 sets the global VDA YES before it
    sw = run_file_switches(g)
    jyes(k) = uppercase(get(sw, k, "")) == "YES"     # as qack_prep.jl L317-318 compare run_switches' raw value (src/run.jl L84 strips ' only)
    gx = uppercase(lit("VDA") * (isi("DEBUG", "YES") ? "YES" : lit("XTQA"))) == "YESYES"
    jx = jyes("VDA") && (jyes("XTQA") || jyes("DEBUG"))
    gx != jx &&
        push!(out, "pp_qack.mod L212-213 (the extended QA checks: GAMS $(gx ? "runs" : "skips") them, with VDA, XTQA and DEBUG as its " *
                   "files see them (VDA is YES from initmty.vda L8 unless the run file's own \$SET hides it); TIMES.jl " *
                   "$(jx ? "runs" : "skips") them, reading the three from the run file's own \$SET lines. A run file " *
                   "without `\$SET VDA YES` is the usual cause)")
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
        # initmty.mod L453 ($IF, case-exact) and L467 ($IFI): the DSC extension is loaded by the switches
        dsc = isi_visible(g, "DSC", "YES") || first(gvisible(g, "DSCAUTO")) == "YES"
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

isi_visible(g, k, v) = (x = first(gvisible(g, k)); x !== nothing && uppercase(x) == uppercase(v))
