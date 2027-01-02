# M1.5 change 8: the run's control variables that TIMES.jl refuses where the DD reader compiles a run
# file (src/dd/compile.jl calls the three hooks below). Decided by James on 19 Dec 2026 (#223 d1 to
# d4; docs/decisions.md): d1, a refusal with a message for each run option the M1.5 inventory found
# read by GAMS and neither translated nor refused (scripts/m15_controls.toml); d2, ERR_ABORT NO
# refused; d3, the names the TIMES source sets for itself with $SETGLOBAL and leaves open to the run: the
# reader stops when a file of the run's own sets one; d4, MERGE YES refused.
#
# Every check mirrors the GAMS test it stands for: `$IF a==b` is case-exact, `$IFI` is not, and
# `$IF SET` is any value. A refusal wider than the GAMS test would stop a run GAMS runs unchanged. Some
# checks of M1.5 change 18 are wider all the same, and their docstrings say where: the stop on a control set
# after the init file that reads it (`INIT_READ`) compares the values as written, and the stops on SOLMIP and
# on a value that keeps quotes of its own take a value as an unquoted `$IF` reads it.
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
    TIMES_SOURCE_FILES

The names of the 257 files of the TIMES source, v4.9.8 (the top folder of `etsap-TIMES/TIMES_model` @
7064680), in lower case. `times_file` tells a file of TIMES's own from a file of the run's that sits in
the same folder by this list, since neither the extension (a run's `opts.gms`) nor the file that includes
it can tell them apart (M1.5 change 18). test/unit/test_m15_switches.jl checks the list against the folder
of the source.

# GAMS: the file list of the source (no line of it), v4.9.8
"""
const TIMES_SOURCE_FILES = Set{String}(split(
    "coef_ext.abs equ_ext.abs init_ext.abs initmty.abs mod_ext.abs mod_vars.abs prep_ext.abs " *
    "solputta.ans solsubta.ans " *
    "coef_ext.cli equ_ext.cli forcupd.cli initmty.cli mod_ext.cli mod_vars.cli ppm_ext.cli rpt_ext.cli " *
    "rpt_par.cli " *
    "globals.def maplists.def units.def " *
    "equ_ext.dsc init_ext.dsc initmty.dsc mod_ext.dsc mod_vars.dsc ppm_ext.dsc prep_ext.dsc prepret.dsc " *
    "equ_ext.ecb ppm_ext.ecb rpt_ext.ecb " *
    "atlearn.etl atlearn1.etl atlearn8.etl atlearn9.etl atsc.etl coef_ext.etl equ_ext.etl initmty.etl " *
    "mod_ext.etl mod_vars.etl " *
    "_times.g00 " *
    "curex.gms fillcost.gms fillparm.gms fillvint.gms fillwave.gms filparam.gms filshape.gms gdxfilter.gms " *
    "prepparm.gms preshape.gms setglobs.gms timesrng.gms " *
    "eqchpelc.ier eqmrkcom.ier eqpk_ect.ier equ_ext.ier initmty.ier mod_ext.ier pp_chp.ier prep_ext.ier " *
    "rpt_ext.ier " *
    "coef_alt.lin eqstgaux.lin eqstgips.lin " *
    "version.log " *
    "authors.md contributing.md readme.md " *
    "calibase.mlf equ_ext.mlf initmty.mlf ppm_ext.mlf prep_ext.mlf presolve.mlf rpt_ext.mlf " *
    "bnd_act.mod bnd_cum.mod bnd_elas.mod bnd_flo.mod bnd_set.mod bnd_stg.mod bnd_ucv.mod bnd_ucw.mod " *
    "bndmain.mod cal_cap.mod cal_caps.mod cal_fflo.mod cal_ire.mod cal_stgn.mod coef_cpt.mod coef_csv.mod " *
    "coef_nio.mod coef_obj.mod coef_ptr.mod coef_shp.mod coefmain.mod dumpsol.mod dumpsol1.mod dumpsolv.mod " *
    "eqactbnd.mod eqactflo.mod eqblnd.mod eqbndcom.mod eqbndcst.mod eqcapact.mod eqcapvac.mod eqcombal.mod " *
    "eqcpt.mod eqcumcom.mod eqcumflo.mod eqdamage.mod eqdeclr.mod eqflobnd.mod eqflofr.mod eqflomrk.mod " *
    "eqfloshr.mod eqire.mod eqirebnd.mod eqmain.mod eqobj.mod eqobjels.mod eqobjfix.mod eqobjinv.mod " *
    "eqobjvar.mod eqobsalv.mod eqpeak.mod eqptrans.mod eqstgaux.mod eqstgflo.mod eqstgips.mod eqstgtss.mod " *
    "equcwrap.mod equserco.mod eqxbnd.mod err_stat.mod initmty.mod initsys.mod main_ext.mod maindrv.mod " *
    "mod_equa.mod mod_vars.mod pp_chp.mod pp_clean.mod pp_lvlbd.mod pp_lvlbr.mod pp_lvlfc.mod pp_lvlff.mod " *
    "pp_lvlfs.mod pp_lvlif.mod pp_lvlpk.mod pp_lvlus.mod pp_micro.mod pp_off.mod pp_qack.mod pp_qafs.mod " *
    "pp_qaput.mod pp_shapr.mod ppmain.mod preppm.mod prepxtra.mod readbprice.mod rpt_dam.mod rptmain.mod " *
    "solve.mod spoint.mod timslice.mod uc_act.mod uc_cap.mod uc_cli.mod uc_com.mod uc_flo.mod uc_ire.mod " *
    "uc_ncap.mod uc_pasti.mod wrtbprice.mod " *
    "ddfupd.msa equ_ext.msa initmty.msa mod_vars.msa preppm.msa rpt_ext.msa solprep.msa solvcoef.msa solve.msa " *
    "writeddf.msa " *
    "version-old.rar " *
    "cal_nored.red cal_red.red pp_reduce.red sol_flo.red " *
    "cost_ann.rpt eqobjels.rpt eqobjfix.rpt eqobjinv.rpt eqobjvar.rpt eqobsalv.rpt par_uc.rpt rpt_obj.rpt " *
    "rpt_objc.rpt rptlite.rpt rptmain.rpt rptmisc.rpt sol_ire.rpt " *
    "clearsol.stc fillsow.stc initmty.stc pextlevs.stc prep_ext.stc recurrin.stc rptmain.stc sensis.stc " *
    "solve.stc stages.stc " *
    "clearsol.stp solve.stp " *
    "bnd_macro.tm eqdeclr.tm eqmacro.tm eqobj.tm eqobjann.tm eqobjcst.tm initmty.tm mod_equa.tm mod_vars.tm " *
    "ppmain.tm prep_ext.tm rptmain.tm " *
    "copying.txt notice-gplv3.txt " *
    "solsetv.v3 solsysd.v3 " *
    "bnd_ire.vda coef_ext.vda dynslite.vda eqactups.vda eqashar.vda eqcaflac.vda eqlducs.vda equ_ext.vda " *
    "equcrtp.vda gasgrids.vda init_ext.vda initmty.vda mod_ext.vda powerflo.vda pp_actef.vda pp_prelv.vda " *
    "ppm_ext.vda prep_ext.vda resloadc.vda ucbet.vda " *
    "times2veda.vdd times2veda_stc.vdd times2veda_v3.vdd"))

"""
    times_file(path)

Whether a file is one of TIMES's own: a file read in source mode (not a `.run` or `.dd` file), in a folder
that holds maindrv.mod (the TIMES source, `times_source()`), under one of the names of the source
(`TIMES_SOURCE_FILES`, any case). Any other file is the run's own, also one that sits beside maindrv.mod
under another name (a `scen.dds` or an `opts.inc` of the run; M1.5 change 18): its `\$SETGLOBAL` values
reach the table of `maindrv_switches`, and the stops on a name the run sets see it.

# GAMS: maindrv.mod L1-133 (the file whose presence marks the folder of the TIMES source); the file list of
# the source, v4.9.8
"""
times_file(path::AbstractString) = gsource(path) && lowercase(basename(path)) in TIMES_SOURCE_FILES &&
                                   isfile(joinpath(dirname(path), "maindrv.mod"))

"""
    times_file(g, path)

`times_file(path)` inside the compile `g`: the run file given to the reader (the first file of the compile)
is the run's own whatever its name and folder (a `model.gms` beside maindrv.mod; M1.5 change 18).

# GAMS: maindrv.mod L1-133 (as `times_file(path)`), v4.9.8
"""
times_file(g, path::AbstractString) = !(!isempty(g.stack) && g.stack[1].file == path) && times_file(path)

"""
    gcontrol_unsure!(g, cmd, name, file, line)

Stops the compile where TIMES.jl cannot tell whose a file is that sets or drops a global: a file read in
source mode, in a folder that holds maindrv.mod, under a name that is not one of the source's
(`TIMES_SOURCE_FILES`), and reached through a file of TIMES's own: one of the files open at the line, at
any depth above it, is TIMES's. A file of TIMES v4.9.8 it is not; it may be
the run's (a hook the user put into the TIMES folder) or a file of another TIMES. The reader does not
guess (M1.5 change 18; James, 31 Dec 2026, plan-q48). A compile made for the table alone (`run_switches`)
does not stop and takes the file as the run's own, so the table holds the value GAMS has.

# GAMS: none (the reader's own guard; the file list of the source), v4.9.8
"""
function gcontrol_unsure!(g, cmd::AbstractString, k::AbstractString, file, line)
    gsnap(g).only && return nothing
    gsource(file) && !(lowercase(basename(file)) in TIMES_SOURCE_FILES) &&
        isfile(joinpath(dirname(file), "maindrv.mod")) || return nothing
    i = findlast(l -> l.file != file && times_file(g, l.file), g.stack)     # the nearest TIMES file open above it
    i === nothing && return nothing
    throw(UnportedError("\$$cmd $k at $(basename(file)) L$line ($(basename(file)) sits in the folder of maindrv.mod, is not a file of " *
                        "TIMES v4.9.8 and is read from inside the TIMES file $(basename(g.stack[i].file)): TIMES.jl cannot tell whether it is " *
                        "the run's own or a file of another TIMES, and does not guess what its global means. Keep the run's files " *
                        "outside the folder of the TIMES source)"))
end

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
    cmd == "SETGLOBAL" && gcontrol_unsure!(g, cmd, k, file, line)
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
    haskey(g.globals, k) && gcontrol_unsure!(g, cmd, k, file, line)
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
- initmty.mod: PGPRIM (L138-141: the group in COM_GRP, ACTCG and COM; L454 RETIRE), MACRO (L424, L485-486),
  VALIDATE (L425), OBJ (L421-423: ALTOBJ), OBJ and OBLONG (L426-432: %CTST%, VARCOST, ALTOBJ), SENSIS,
  SPINES and STAGES (L435-437: initmty.stc), FIXBOH, TIMESTEP, SPOINT and STEPPED (L440-447: STEPPED,
  VAR_UC), DSCAUTO (L453), DSC (L455: RCAP_BLK), and the switches that load an extension, ETL, ECB, CLI,
  ABS, DSC, VDA, MCA (L461-470: %EXTEND%, whose files main_ext.mod includes at every stage).
Left out: ERR_ABORT (err_stat.mod L47, which initmty.mod L480 includes: under ERR_ABORT NO it jumps over
the statement given to it, a declaration of the variable OBJZ, which mod_vars.mod L70-76 declares as well,
and over the abort on a compile error; an ERR_ABORT NO where the run reaches maindrv.mod is refused); RUN_NAME
(L494-496 only name the GDX file of a data load that TIMES.jl refuses; run files set it after their DD
files); DATAGDX, DATAGDXI and INTEXT_ONLY (L479 and L489-490 set a scoped VAR and the global
DATAGDX, which the table holds as GAMS has it, `SOURCE_GLOBALS`, and the check on setglobs.gms L13, L21
reads at the maindrv.mod line; L492-506 is the data load TIMES.jl refuses); and the names
`UNGUARDED_GLOBALS` stops on their own (EXTEND, G2X6, DFLBL).

# GAMS: initsys.mod L19, L35-43; initmty.mod L138-141, L421-432, L435-437, L440-455, L461-470, L478-480,
# L485-486; err_stat.mod L47-52; mod_vars.mod L70-76, v4.9.8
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
(initsys.mod, initmty.mod) and before maindrv.mod: a `\$SETGLOBAL`, `\$DROPGLOBAL`, `\$SET`, `\$EVAL` or
`\$DROP`, in the run file or in any file it includes, at any depth (a `\$SETLOCAL` is seen by no other
file). Keeps the value the name had just before the first such line, which is the value the init file
read: so before the file's own `\$SET` when a `\$SETGLOBAL` of the same name follows it. `controls_unported`
stops the run when the value at the maindrv.mod line is another one; its message names that first line, which
need not be the one that changed the value. That covers a `\$SET` in a file that
itself includes maindrv.mod (the value is still there at that line) and leaves alone a `\$SET` in a DD
file that has ended (the value went with the file, G62). Not noted: a value that changes with no such line
after the init file, as when a file of the run sets a control with `\$SET`, includes initmty.mod itself and
then ends. For STAGES, SENSIS, SPINES, FIXBOH and TIMESTEP such a run is refused all the same, through the
global the source set from the control (`SOURCE_GLOBALS`, M1.5 change 26); for ECB and PGPRIM it goes on.

# GAMS: the lines of `INIT_READ`, v4.9.8
"""
function gcontrol_late!(g, cmd::AbstractString, k::AbstractString, file, line)
    s = gsnap(g)
    (s.seen >= get(INIT_READ, k, 3) && s.at === nothing) || return nothing
    cmd in ("SETGLOBAL", "DROPGLOBAL", "SET", "EVAL", "DROP") || return nothing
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
    yes_ifi(switches, name) -> Bool

`%name%==YES` in any case of letters on a table of controls (upper-case names; `maindrv_switches`, `tm.switches`), as
GAMS's `\$IFI` compares it (`gif_equal`): also true for a value with blanks or tabs around it (`\$SET STAGES "YES "`; G119), which `uppercase(value) == "YES"`
is not. Only for a test the source writes with `\$IFI` and without quotes: `'%name%'==YES` is false for such a value, and a
`\$IF` (init_ext.vda L129, CLI) takes YES in capitals alone: `gif_equal` without `ci`.

# GAMS: maindrv.mod L33-35 (STAGES, SENSIS, SPINES); solve.stp L149, clearsol.stp L26 (CLI), v4.9.8
"""
yes_ifi(switches::AbstractDict, name::AbstractString) = gif_equal(get(switches, name, "%$name%"), "YES"; ci=true)

"""
    gif_quoted(x) -> String

For the messages of `controls_unported`: what GAMS makes of a test written `'%X%'==YES` when the value `x`
of X is one that the unquoted test `%X%==YES` reads as YES without being YES as written, in words that
follow "which". Such a value is YES with blanks (`"YES "`), or YES in quotes of its own. GAMS 54.6.1, 31 Dec
2026 (G119): `'YES '==YES`, `' YES'==YES` and `'"YES"'==YES` compile and are false; `''YES''==YES` is
error 409. In the form `'%X%%OBJ%'==YESALT` with OBJ ALT, `'YES ALT'` and `'"YES"ALT'` are false and `''YES'ALT'`
is error 409.

# GAMS: the quoted tests the messages cite: `'%SOLMIP%'==YES` (solve.mod L31), `'%OBLONG%'==YES` (ppmain.mod L159,
# coef_alt.lin L80, L148), `'%OBLONG%%OBJ%'==YESALT` (eqobj.mod L59, coef_alt.lin L43), v4.9.8
"""
gif_quoted(x::AbstractString) = length(x) >= 2 && x[1] == '\'' && x[end] == '\'' ?
    "GAMS cannot compile for this value (error 409)" : "is false for this value"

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
initmty.mod is also stopped on its own, by the check on `INIT_READ` (M1.5 change 18). The run's own SOLVE_NOW is the one `run_model` keeps (`run_solve_now`,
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
    reports_unported(g) -> Vector{String}

The four run options TIMES.jl refuses for what they do in GAMS's reports, the only place where GAMS reads the
values refused here (SOLVEDA 1, not refused, is also read in the model: recurrin.stc L96, L163) (M1.5 change 27; m16-q6, James, 27 Nov
2026; m16-g4, James, 2 Dec 2026; moved here from M1.6 change 18 by audit-5, James, 1 Jan 2027), before anything is
solved. Each test is the GAMS line's own (`gif_equal`; the twelve values of test/unit/test_m15_report_options.jl
were run on GAMS 54.6.1, compile only, 1 Jan 2027):
- DUMPSOL: rptmain.mod L15, `\$IF %DUMPSOL%  == 'YES'`: the quotes of the right side are taken off (G119), so the
  line is reached; capitals alone, blanks around the value dropped. L14 (`\$IF NOT %STAGES%  ==  YES`, nothing
  after it) governs L15: a run with %STAGES% exactly YES does not write the dump;
- SOLANS: rptmain.mod L47, `\$IFI`: any case, blanks dropped, in every run that has reports. rptmisc.rpt L195 is
  `\$IF`, capitals alone, so `yes` writes the ANSWER report without RPT_OPT('FLO','5'); it is refused all the same;
- BENCOST: rpt_objc.rpt L21, L90, `\$IFI '%BENCOST%'==YES`: any case; a value with a blank (`"YES "`) is not YES.
  L20 (`\$IF %STAGES%==YES \$SET BENCOST NO`) turns it off in a run with %STAGES% exactly YES;
- SOLVEDA YES: rptmain.mod L25, `\$IFI`: any case, blanks dropped; the legacy rptmain.rpt. Not with VDA YES, where
  L17 makes SOLVEDA 1 for L25; nor under SENSIS (L18), MACRO (L20) or %STAGES% exactly YES (L22), which jump over
  L25. VDA is YES in every run that includes initmty.mod (initmty.vda L8) unless the run hides or replaces that
  global, and such a run is refused on its own (`controls_unported`): this message then stands beside that one.
  As far as it was run, GAMS does not get to L25 either: each of the 11 forms of demo12 with a VDA that is not YES
  stopped with error 140 before rptmain.mod (TIMES v4.9.8, GAMS 54.6.1, compile only, 1 Jan 2027).

%STAGES% is the value of maindrv.mod L33-35 (`stages_at_init_ext`): exactly YES under STAGES or SPINES, `Yes` under
SENSIS, whose reports (rptmain.mod L15 and L47; rpt_objc.rpt through solve.stc L56) read the options.

None is refused where GAMS skips the reports at compile time: INTEXT_ONLY YES (maindrv.mod L57), and the run's own
SOLVE_NOW NO (L114, `\$IF`, without quotes: `"NO "` too) unless RPOINT is not NO (L105 jumps past L114). The run's
SOLVE_NOW is the one `run_model` keeps (`run_solve_now`, src/run.jl). A compile without it, such as
`scripts/m13_gate.jl --from-dd`, cannot tell the harness's NO from the run's, and refuses.

Not refused: SOLVEDA 1 set by the run (rptlite.rpt L10 then keeps its arguments), which goes on with no message.
Nor what pp_clean.mod L24-26 does before the solve for any BENCOST that is not NO: it renames a file timesrng.inc of
the work folder, which no other line reads but the BENCOST part of rpt_objc.rpt (L95-98, timesrng.gms L15).

# GAMS: rptmain.mod L14-15, L17-25, L47; rpt_objc.rpt L20-21, L90-126; rptmisc.rpt L195; pp_clean.mod L24-26;
# recurrin.stc L96, L163;
# maindrv.mod L33-35, L57, L105, L114, v4.9.8
"""
function reports_unported(g)
    out = String[]
    lit(k) = something(first(gvisible(g, k)), "%$k%")           # an unset name stays as its text in GAMS
    yesi(k) = gif_equal(lit(k), "YES"; ci=true)                 # `$IFI %K%==YES`
    # maindrv.mod L57 and L114 jump to SKIPTOEND, over the reports of L120; L105 jumps past L114
    yesi("INTEXT_ONLY") && return out
    gif_equal(lit("RPOINT"), "NO") && gif_equal(something(run_solve_now(g), ""), "NO") && return out
    staged = stages_at_init_ext(g) == "YES"                     # rptmain.mod L14, L22, rpt_objc.rpt L20: `$IF`

    !staged && gif_equal(lit("DUMPSOL"), "YES") &&
        push!(out, "rptmain.mod L15 (DUMPSOL YES: dumpsol.mod, the text dump of levels and marginals after the solve; m16-g4. " *
                   "Set DUMPSOL NO, or leave it out)")
    yesi("SOLANS") &&
        push!(out, "rptmain.mod L47 (SOLANS YES: solputta.ans, the ANSWER report; for YES in capitals also RPT_OPT('FLO','5') of rptmisc.rpt L195; m16-g4. " *
                   "Set SOLANS NO, or leave it out)")
    !staged && gif_equal("'" * lit("BENCOST") * "'", "YES"; ci=true) &&
        push!(out, "rpt_objc.rpt L90-126 (BENCOST YES: the cost-benefit and ranging indicators of VAR_NCAP; m16-q6. " *
                   "Set BENCOST NO, or leave it out)")
    !staged && yesi("SOLVEDA") && !yesi("VDA") && !yesi("SENSIS") && !yesi("MACRO") &&
        push!(out, "rptmain.mod L25 (SOLVEDA YES without VDA YES: rptmain.rpt, the legacy report; m16-q6. " *
                   "Set VDA YES, or leave VDA out: L17 then takes rptlite.rpt. In TIMES v4.9.8 no demo12 run with VDA not YES that was " *
                   "tried gets as far as L25: GAMS stops earlier, error 140)")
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
that init_ext.dsc does not run; both are stopped by the DSC checks of change 18, below); and MIXLP, NONLP and SOLMIP are wider than
GAMS under the run's own SOLVE_NOW NO (solve.mod L22, which jumps to L46, over L24-37): these three do not read SOLVE_NOW,
which is `run_model`'s own NO where maindrv.mod is included. Since M1.5 change 10 `run_model` keeps the run's own
value beside it (`run_solve_now`, src/run.jl) and does not solve such a run; the three refusals were left as wide; and
VDA set YES in another case (`Yes`) is refused on every model, deliberately wider than GAMS, which differs from
YES only at uc_cap.mod L36-50 and rpt_ext.ier L9.

M1.5 change 18: the translated code takes every control from the table kept at this same place
(`maindrv_switches`), so a form GAMS reads otherwise (a `\$SETLOCAL`, a `\$SETGLOBAL` behind a `\$SET`,
quotes, a `\$IF`) no longer gives it another value. Seven checks here stop the runs in which the table at
this line does not give the translated code what GAMS reads elsewhere (G93, G95, G119); two more are made
where the line is read: the run's `\$DROPGLOBAL` of a global the source set (`gcontrol_drop!`, G120), and a
global set or dropped by a file TIMES.jl cannot tell to be the run's or TIMES's (`gcontrol_unsure!`). The
seven:
- a control that initsys.mod or initmty.mod reads (`INIT_READ`) and the run sets to another value after
  that file (`gcontrol_late!`), in the run file or in any file it includes: STEPPED and VAR_UC after a late
  TIMESTEP, the extensions after a late ETL. Wider than GAMS needs: the values are compared as written;
- OBLONG (initmty.mod L427): the translated code's reading (`oblong_yes`, src/coef/coef_cpt.jl) against
  the value GAMS has here;
- %CTST% (initmty.mod L426-430): GAMS fixes it inside initmty.mod; `ctst` works it out from OBJ and OBLONG
  as they are here. They differ when OBJ or OBLONG is set after initmty.mod or in a DD file;
- RETIRE under PGPRIM ACT (L454);
- the loading of the DSC extension (L453, L467);
- DSC after init_ext.dsc L23;
- a value that keeps quotes of its own (`\$SET X "'YES'"`), for a name the source tests in a `\$IF`: GAMS
  takes one pair off where it compares `%X%`; a test written `'%X%'` it cannot compile for a value in
  single quotes (error 409) and reads as false for one in double quotes; the translated readers compare
  the value as written. PGPRIM is the exception: its value is meant to carry quotes (initmty.mod L138) and
  its readers take them off.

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
    # L31 is written `'%SOLMIP%'==YES`: a value with a blank or quotes of its own (`"YES "`) is YES for the unquoted
    # test made here and not YES at L31, where GAMS then keeps the LP (for a value in single quotes of its own
    # GAMS cannot compile L31). The stop is wider than GAMS for a value with a blank (M1.5 change 18: left so,
    # with a message that says what L31 does)
    sv = lit("SOLMIP")
    splain = gif_equal("'" * sv * "'", "YES")                   # L31 as written
    is("SOLMIP", "YES") && splain &&
        push!(out, "solve.mod L31 (SOLMIP YES: L31 makes the method a MIP for the solve GAMS runs unless SOLVE_NOW NO skips it (L22); " *
                   "refused until the mixed-integer features are translated)")
    is("SOLMIP", "YES") && !splain &&
        push!(out, "solve.mod L31 (SOLMIP is $(repr(sv)), YES but for a blank or quotes of its own: L31 is written '%SOLMIP%'==YES, which " *
                   "$(gif_quoted(sv)): L31 does not make GAMS's solve a MIP for it. TIMES.jl stops on every SOLMIP that an unquoted " *
                   "test reads as YES, this one too: write SOLMIP YES, or leave it out)")
    # m15-q1 (M1.5 change 24): a stochastic run that sets SOLVE_NOW NO where GAMS does not compile it
    append!(out, solve_now_unported(g))
    # M1.5 change 27: DUMPSOL, SOLANS, BENCOST, and SOLVEDA YES without VDA, read by the reports
    append!(out, reports_unported(g))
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
    # (ogams is the unquoted reading, initmty.mod L429. The files after maindrv.mod test `'%OBLONG%'==YES` (ppmain.mod
    # L159, coef_alt.lin L80, L148) or `'%OBLONG%%OBJ%'==YESALT` (eqobj.mod L59, coef_alt.lin L43), which differ from it
    # for a value with a blank or quotes of its own, `"YES "`: the message then says what each line reads)
    oq = gif_equal("'" * lit("OBLONG") * "'", "YES"; ci=true)
    oreads = ogams == oq ? "the GAMS files after it read OBLONG as $(ogams ? "" : "not ")YES" :
        "initmty.mod L429, written %OBLONG%==YES, reads OBLONG as YES, while for the files after it the test is written " *
        "'%OBLONG%'==YES (ppmain.mod L159, coef_alt.lin L80, L148) or '%OBLONG%%OBJ%'==YESALT (eqobj.mod L59, coef_alt.lin L43), " *
        "which $(gif_quoted(lit("OBLONG")))"
    ojl != ogams &&
        push!(out, "initmty.mod L427 (OBLONG is $(repr(lit("OBLONG"))) and OBJ $(repr(lit("OBJ"))) where the run reaches maindrv.mod, so " *
                   "$oreads; TIMES.jl reads it as $(ojl ? "" : "not ")YES. " *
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
    # `dsc_loaded` (src/ext/dsc/init_ext.jl L152) decides the same from DSC and DSCAUTO as they are here. The two
    # differ when a value was set or hidden between L453 and this line
    ext = "DSC" in split(uppercase(something(val("EXTEND"), "")))
    jl = uppercase(something(val("DSC"), "")) == "YES" || val("DSCAUTO") == "YES"       # `dsc_loaded`: the values as written
    ext != jl &&
        push!(out, "initmty.mod L453, L467 (the DSC extension: GAMS $(ext ? "loaded" : "did not load") it at initmty.mod L467-476 " *
                   "(%EXTEND% is $(repr(lit("EXTEND")))), while DSC is $(repr(lit("DSC"))) and DSCAUTO $(repr(lit("DSCAUTO"))) where the run " *
                   "reaches maindrv.mod, from which TIMES.jl $(jl ? "runs" : "leaves out") init_ext.dsc: a value set after " *
                   "initmty.mod, or a \$SET of the run file that hides the global of L453)")
    # M1.7 change 8. The climate extension, loaded by hand (`$BATINCLUDE initmty.cli`): L10 sets the global CLI YES, which
    # `cli_yes` reads, but CLI is not in %EXTEND% (initmty.mod L466), so GAMS includes no other file of the extension
    if gif_equal("'" * lit("CLI") * "'", "YES"; ci=true) && haskey(g.globals, "EXTEND") && !("CLI" in split(uppercase(something(val("EXTEND"), ""))))
        push!(out, "initmty.mod L466 (the climate extension: CLI is $(repr(lit("CLI"))) where the run reaches maindrv.mod, and initmty.mod did not " *
                   "load it (%EXTEND% is $(repr(lit("EXTEND")))), so GAMS runs no other file of it. Set CLI YES before \$BATINCLUDE initmty.mod)")
    end
    # init_ext.dsc L15, L18, L23: `$SETGLOBAL DSC %DSC%`, NO on a model without PRC_DSCNCAP, which TIMES.jl follows
    # (init_ext_dsc!, src/ext/dsc/init_ext.jl L137). A scoped `$SET DSC YES` of the run file hides that global (G62):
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
                   "reaches maindrv.mod; the first line of the run after $(INIT_READ[k] == 1 ? "initsys.mod" : "initmty.mod") that sets or " *
                   "drops $k, local values apart, is $lf L$ll: what the file fixed from the earlier value stays in GAMS, while the " *
                   "files after it, and TIMES.jl, read the later one. Set $k before \$BATINCLUDE $(INIT_READ[k] == 1 ? "initsys.mod" : "initmty.mod"))")
    end
    # M1.5 change 18 (G119). A value of the run that keeps quotes of its own (`$SET SPINES "'YES'"`: the value is
    # 'YES' with its single quotes). GAMS's `$IF %X%==YES` takes one pair of quotes off the text, so it is true;
    # a test written `'%X%'==YES` (eqmain.mod L30 SPINES, solve.mod L27 DAMAGE, ...) is then `''YES''==YES`,
    # which GAMS cannot compile (error 409); for a value kept in double quotes (`$SET X '"YES"'`) that test is
    # `'"YES"'==YES`, which compiles and is false. The translated readers compare the value as written. PGPRIM
    # is meant to carry quotes (initmty.mod L138) and its readers take them off
    for (k, (v, origin, _)) in sort!(collect(gvisible_all(g)); by=first)
        origin === :run && k != "PGPRIM" && !isempty(v) && v[1] in ('\'', '"') || continue
        src = gfind(g, "maindrv.mod", file)
        src !== nothing && k in if_tested_names(dirname(src)) || continue
        push!(out, "the \$IF lines that test %$k% ($k is $(repr(v)) where the run reaches maindrv.mod, a value that keeps quotes of its " *
                   "own: GAMS takes one pair of quotes off where it compares %$k%, and a test written '%$k%' then has the value's " *
                   "quotes inside its own (GAMS 54.6.1 gives error 409 on ''YES''==YES, and compiles '\"YES\"'==YES as false); " *
                   "TIMES.jl compares the value as written. Write the value without the inner quotes)")
    end
    return out
end

"""
    IF_TESTED

What `if_tested_names` has read, kept by folder of the TIMES source: the names that folder's files test in
a `\$IF`, `\$IFI` or `\$IFE` line.

# GAMS: every `\$IF` line of the source, v4.9.8
"""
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
  in the run file or a file it includes, each with the value it had just before (nothing: not set) and
  the file and line of that first change (`gcontrol_late!`);
- `blk`: `\$IF DEFINED RCAP_BLK` at that line, which is what init_ext.dsc L19 sees: maindrv.mod reaches it at
  L55 and no line between changes its DEFINED (`dsc_empty_blocks!`, src/ext/dsc/init_ext.jl). With %DATAGDX% YES and
  compile warnings, setglobs.gms L24 (maindrv.mod L23) runs gdxfilter.gms MAIN, which loads the data symbols that
  have records again (not scalars and symbols of one dimension, gdxfilter.gms L11), RCAP_BLK among them; one without a record is not loaded and keeps its DEFINED. Kept here because
  fillparm.gms (prepret.dsc L25), compiled later, makes it DEFINED in every run with early retirement;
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
    blk::Bool
end
"""
    ControlSnap(only=false)

An empty record, before the compile: nothing kept, no init file seen. `only=true` is the compile made for
the table alone (`run_switches`).

# GAMS: none (the reader's own record), v4.9.8
"""
ControlSnap(only::Bool=false) = ControlSnap(only, nothing, "", 0, nothing, Set{String}(), 0,
                                            Dict{String,Tuple{Union{Nothing,String},String,Int}}(), false)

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
the lines (v4.9.8). Each carries a choice of the run to the files that read the name. The translated code
reads the first six with GAMS's meaning:
- VDA: initmty.vda L8 (YES in every run; the extended QA checks, pp_qack.mod L213);
- OBLONG: initmty.mod L427 (YES under OBJ MOD); VARCOST: L431 (LIN under OBLONG with OBJ ALT);
- VAR_UC: initmty.mod L447 (a stepped run), L448 (a GAMS licence of level 2);
- DSC: initmty.mod L453 (DSCAUTO exactly YES), initmty.dsc L8 (the extension is loaded);
- DATAGDX: initmty.mod L489 (DATAGDXI YES).
The other five say that a feature is on which TIMES.jl refused when they were added, so that its refusals see it also when the run
loads the extension's file by hand (`\$BATINCLUDE initmty.stc`, `\$BATINCLUDE main_ext.mod initmty STC`),
or takes its own control away again after initmty.mod (`\$DROP STAGES`, or a `\$SET` in a file that includes
initmty.mod and ends); M1.5 change 26:
- STAGES: initmty.stc L10. Also under SENSIS and SPINES (initmty.mod L435-437): YES is the value GAMS has at
  the include of maindrv.mod; what its L33-36 make of it (`Yes` under SENSIS) the readers work out (`stages_stc`,
  `maindrv_controls`);
- ABS: initmty.abs L8; CLI: initmty.cli L10. Both extensions are translated since (M1.7 changes 7 and 8); the value
  says that the file was read, and for CLI `controls_unported` stops a run that read it without initmty.mod L466;
- SPOINT: initmty.tm L8, which the DD reader reads only when the run loads it through main_ext.mod (it stops at an
  `\$INCLUDE` or `\$BATINCLUDE` of initmty.tm, as in initmty.mod L486 and initmty.mlf L8, so that initmty.mlf L10 is
  never reached);
- STEPPED: initmty.mod L445-446, kept only when neither TIMESTEP nor FIXBOH is visible at the include of
  maindrv.mod (`switch_table`): with one of them the translated code works STEPPED out (`stepped`) or refuses the run.
Every other global the source sets before maindrv.mod is left out of the table, as before M1.5 change 18:
the translated code has it as a constant or works it out itself, and some readers test whether a name is
set at all (RPOINT in src/model/bndmain.jl L139; MACRO, `N` from initmty.mod L485, in
src/ext/vda/prep_ext.jl L41 and src/coef/coef_ext.jl L58). They are: initsys.mod L35-36 BOTIME and
EOTIME (the readers' defaults), L107 MAXSOW (96), initmty.mod L20-22 G2X6 and OBMAC, L138 PGPRIM (the readers' default), L367
DFLBL, L415-417 GDXPATH, SYSPREFIX and PRF, L426-430 CTST (`ctst`, src/coef/coef_cpt.jl), L441 RPOINT,
L454 RETIRE and DSCAUTO (`retire_switch`, src/ext/dsc/prepret.jl), L458-473 EXTEND, L485 MACRO, and
initmty.mlf L9 MACRO (never reached, as above). The remaining extension files set no global: initmty.etl (its L12
is a `\$SET`, gone with the file), initmty.ier, initmty.msa; loaded by hand they declare the symbols on which
`untranslated_families` (src/model/generate.jl) stops.
Checked against GAMS 54.6.1, compile only: the table equals GAMS's values at the maindrv.mod line on 62
run files (31 Dec 2026, G119); the values of STAGES, ABS, SPOINT and STEPPED on 62 forms of demo12 (1 Jan 2027, change 26).

# GAMS: initmty.vda L8; initmty.mod L427, L431, L445-448, L453, L489; initmty.dsc L8; initmty.stc L10; initmty.abs L8;
# initmty.cli L10; initmty.tm L8; initmty.mlf L10; the lines named above, v4.9.8
"""
const SOURCE_GLOBALS = Dict{String,Vector{Pair{String,Int}}}(
    "VDA" => ["initmty.vda" => 8],
    "OBLONG" => ["initmty.mod" => 427],
    "VARCOST" => ["initmty.mod" => 431],
    "VAR_UC" => ["initmty.mod" => 447, "initmty.mod" => 448],
    "DSC" => ["initmty.mod" => 453, "initmty.dsc" => 8],
    "DATAGDX" => ["initmty.mod" => 489],
    "STAGES" => ["initmty.stc" => 10],                      # M1.5 change 26, this line and the next four
    "ABS" => ["initmty.abs" => 8],
    "CLI" => ["initmty.cli" => 10],
    "SPOINT" => ["initmty.tm" => 8, "initmty.mlf" => 10],
    "STEPPED" => ["initmty.mod" => 445, "initmty.mod" => 446],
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
- a `\$DROP` takes away the `\$SET` value of the file that holds the line and no other: in a DD file it
  leaves the run file's `\$SET` in place; `\$DROPGLOBAL` takes the global away, from any file, and
  `\$DROPLOCAL` the file's own `\$SETLOCAL` (G120).

Of the globals the TIMES source sets itself, the table holds the eleven of `SOURCE_GLOBALS` (STEPPED only
when neither TIMESTEP nor FIXBOH is visible), and any other
name the run also set with `\$SETGLOBAL` before the source set it again, with the source's value, which is
the one GAMS reads (a run's RPOINT, set to NO by initmty.mod L441); unless a `\$SET` of the run
file hides them. TIMESED: setglobs.gms L339 (`\$SETGLOBAL TIMESED 0`), in the first file
maindrv.mod includes (L23), sets the global again, so a global TIMESED of the run never reaches a file
that reads it: the value is the run file's own `\$SET`, else 0 (G94). A name given to the compile from
outside (`compile_run`'s `globals`: `run_model` gives RUN_NAME) is left out, as before this change (U27).

Two entries are no control of the run, for `var_uc_value` alone (M1.5 change 25): `VAR_UC_SCOPE`, what VAR_UC is at
this line (`switch_table`; "UNSET" when it has no value in a run with TIMESTEP or at licence level 2), and
`LICENCE_LEVEL`, GAMS's licence level when it is not 0.

The lines of maindrv.mod after L23 are not applied here: the translated steps apply L25-26, L33-36 and
L71 where they read the names, and make the source's later settings themselves (init_ext.dsc L23,
init_ext.vda L134-135, stages.stc L20). `maindrv_controls` applies L25-26 and L33-36 for the report code.

# GAMS: the lines of `SOURCE_GLOBALS`; setglobs.gms L339, maindrv.mod L23, v4.9.8
"""
function maindrv_switches(g)
    s = gsnap(g)
    s.at === nothing && throw(ArgumentError("maindrv_switches: the compile did not reach \$BATINCLUDE maindrv.mod"))
    sw = switch_table(s.at, s.runset)
    g.licencelevel == 0 || (sw[LICENCE_LEVEL] = string(g.licencelevel))             # initmty.mod L448 (`var_uc_value`; K3)
    # initmty.mod L447-448 leave VAR_UC without a value only when TIMESTEP or a $DROPGLOBAL came after them, or when
    # the run file never includes initmty.mod (`run_switches` takes such a file): say so
    !haskey(sw, "VAR_UC") && (haskey(sw, "TIMESTEP") || g.licencelevel == 2) && (sw[VAR_UC_SCOPE] = "UNSET")
    return sw
end

"""
    switch_table(at, runset) -> Dict{String,String}

The table of `maindrv_switches` from the names visible at a line (`at`, as `gvisible_all` gives them) and
the globals the run set (`runset`, `ControlSnap.runset`): a name the run set, one of `SOURCE_GLOBALS`, or a
global the run set and the source set again; TIMESED from a global is 0 (setglobs.gms L339). The source's
STEPPED (initmty.mod L445-446) is left out when TIMESTEP or FIXBOH, from which it follows, is visible too. With
VAR_UC goes `VAR_UC_SCOPE`, "SET" for a `\$SET` and "SETGLOBAL" for a global. Also used by `controls_unported` on
the names visible where the run reaches maindrv.mod.

# GAMS: the lines of `SOURCE_GLOBALS`; setglobs.gms L339, v4.9.8
"""
function switch_table(at, runset)
    sw = Dict{String,String}()
    source(k) = haskey(SOURCE_GLOBALS, k) && !(k == "STEPPED" && (haskey(at, "TIMESTEP") || haskey(at, "FIXBOH")))
    for (k, (v, origin, scoped)) in at
        (origin === :run || (origin === :times && (source(k) || k in runset))) || continue
        k == "TIMESED" && !scoped && (v = "0")                                     # setglobs.gms L339
        sw[k] = v
    end
    # whether VAR_UC is a $SET, which hides eqmain.mod L197's global (`var_uc_value`; G132). The key is the table's own
    haskey(sw, "VAR_UC") ? (sw[VAR_UC_SCOPE] = at["VAR_UC"][3] ? "SET" : "SETGLOBAL") : delete!(sw, VAR_UC_SCOPE)
    return sw
end

"""
    maindrv_controls(switches) -> Dict{String,String}

The table `switches` (`maindrv_switches`, `run_switches`: the controls where the run reaches the include
of maindrv.mod) after maindrv.mod L25-26 and L33-36, which `\$SET` in maindrv.mod's own scope, so that
every file it includes afterwards reads these values (ppmain.mod at L56 to rptmain.mod at L120). One line
between them is not applied here: L30 (`\$ %MX% SETGLOBAL MX`) runs the text readbprice.mod left in the
global MX, also in maindrv.mod's own scope. When the base prices were loaded that text is `SET TIMESED
'YES'` (readbprice.mod L23), and under MACRO MLF, which TIMES.jl refuses, `SET MACRO 'Yes'` before it
(L20). So in a run that loads base prices the files after L30 read TIMESED YES, whatever this function
returns for TIMESED (two small GAMS programs, 31 Dec 2026). The lines applied:
- L25 `\$IFI %MICRO%%TIMESED%==YES0 \$SET TIMESED YES`; a table without TIMESED has the 0 of setglobs.gms L339;
- L26 `\$IFI %MACRO%==YES \$SET MACRO 'YES' SET TIMESED 0`;
- L33 `\$IFI %STAGES% == YES \$SET STAGES YES`, L34 `\$IFI %SENSIS% == YES \$SET STAGES Yes`,
  L35 `\$IFI %SPINES% == YES \$SET STAGES YES`;
- L36 `\$IF %STAGES% == YES \$SET SENSIS 'NO' SET OBJANN NO` (case-exact: not after L34's `Yes`).
A name that is not set is in GAMS its own text (`%MICRO%`), which equals no value tested here. Each test
is GAMS's comparison (`gif_equal`): a value that keeps quotes of its own loses one pair, so the run's
`\$SET SENSIS "'YES'"` gives STAGES `Yes` at L34 and its `\$SET STAGES "'YES'"` gives STAGES YES, SENSIS NO
and OBJANN NO (G119).

# GAMS: maindrv.mod L25-26, L30, L33-36, readbprice.mod L20, L23, setglobs.gms L339, v4.9.8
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
rptmain.mod sees. One line before L36 does, and is not applied here: maindrv.mod L30 runs the text
readbprice.mod L20 and L23 left in the global MX, in maindrv.mod's own scope, which sets MACRO to `Yes`
under MACRO MLF (a run TIMES.jl refuses) and TIMESED, which is not one of the seven. Two names
are never unset in GAMS, and the table leaves the source's own setting of them out (`SOURCE_GLOBALS`), so
they get GAMS's value here when the table has none: PGPRIM is `'ACT'`, with its single quotes (initmty.mod
L138, `\$IF NOT SET PGPRIM \$SETGLOBAL PGPRIM "'ACT'"`), and MACRO is `N` (L485, `\$IF NOT SET MACRO
\$SETGLOBAL MACRO N`). VDA is YES from initmty.vda L8 in a compiled table; a table written by hand
without VDA gives `nothing`.

# GAMS: rptmain.mod L14-22, solsetv.v3 L11, L178-179, L183, maindrv.mod L25-26, L30, L33-36, L120,
# readbprice.mod L20, L23, initmty.mod L138, L485, v4.9.8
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
        s.at === nothing && (s.at = gvisible_all(g); s.file = String(file); s.line = line;
                             s.blk = first(gcondition1(g, "DEFINED RCAP_BLK", false, file, line)))
        s.only && throw(ControlsDone())
        u = controls_unported(g, file, line)
        isempty(u) || throw(UnportedError(join(u, "; ")))
    elseif f == "err_stat.mod" && lowercase(basename(file)) == "maindrv.mod" && s.at !== nothing && s.l45 === nothing
        s.l45 = Dict(k => first(v) for (k, v) in gvisible_all(g))      # maindrv.mod L45: after setglobs.gms and L24-41
    elseif s.only
        # the table only: no refusal. But an extension named as an argument of initmty.mod joins %EXTEND% (L473),
        # which the table leaves out (`SOURCE_GLOBALS`), and its files are then included at every stage, so the table
        # would not say what the run chose: stop
        if f in ("initmty.mod", "initmty")
            bad = [a for a in parts[2:end] if !isempty(a) && !(uppercase(a) in INITMTY_ARGS) &&
                   gfind(g, "initmty.$(lowercase(a))", file) !== nothing]
            isempty(bad) || throw(ArgumentError("run_switches: $(basename(file)) L$line names the extension $(join(bad, ", ")) as an " *
                "argument of \$BATINCLUDE initmty.mod; it joins %EXTEND%, whose files GAMS includes at every stage, and the table of " *
                "switches does not hold %EXTEND% (initmty.mod L473, L476). Set the extension's switch in the run file instead"))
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
