# Running a TIMES model from its own run file and DD files, without GAMS: the order of maindrv.mod,
# compile phase to solve. James, 18 Nov 2026: a function in the package, so TIMES.jl can be used
# without cloning the repository (README, Quick start). This file holds no translated GAMS
# statement: it calls the translated files in maindrv.mod's order, as scripts/run_dd.jl did from
# 10 Nov 2026 (M1.4 change 6).

"""
    PRESOLVE_STEPS

The translated steps from the input data to the pre-solve state, in GAMS's order: each entry is
(checkpoint the step starts after, name, function), the checkpoints being those of the reference
harness (input, init, prep, prelv, ppm, coef; `docs/m13-plan.md`).

GAMS: maindrv.mod L55-113, v4.9.7:
- input -> init, L55: `main_ext.mod init_ext` (init_ext.dsc, init_ext.vda);
- init -> prep -> prelv -> ppm, L56: ppmain.mod (with preppm.mod, prep_ext.vda, pp_prelv.vda),
  then L58: `main_ext.mod ppm_ext` (ppm_ext.dsc, ppm_ext.vda);
- ppm -> coef, L72-73: coefmain.mod (coef_cpt, coef_nio, coef_ptr, coef_obj, coef_alt, coef_shp),
  then `main_ext.mod coef_ext`;
- coef -> presolve, L77-80: mod_vars.mod and eqmain.mod data (with equ_ext.vda); L92: bndmain.mod
  data; L97: pp_qack.mod data; L113: solve.mod L1, pp_clean.mod.

This is the one list of the steps: `run_model` runs it, and `scripts/m13_probe.jl` and
`scripts/m13_gate.jl` take their steps from it to check each one against GAMS. A newly translated
step goes here, in its place in GAMS's order.
"""
const PRESOLVE_STEPS = Tuple{String,String,Function}[
    ("input", "init_ext", init_ext!),               # maindrv.mod L55: the whole input -> init segment
    ("init", "ppmain_head", ppmain_head!),          # ppmain.mod L1-137
    ("init", "ppmain_years", ppmain_years!),        # ppmain.mod L138-191
    ("init", "timslice", timslice!),                # ppmain.mod L196: timslice.mod with pp_off.mod
    ("init", "ppmain_rtp", ppmain_rtp!),            # ppmain.mod L199-247
    ("init", "preppm", preppm!),                    # ppmain.mod L248: preppm.mod L1-212
    ("init", "prep_ext", prep_ext!),                # preppm.mod L213-217: the whole init -> prep segment
    ("prep", "preppm_shape", preppm_shape!),        # preppm.mod L218-252: preshape.gms
    ("prep", "ppmain_topo", ppmain_topo!),          # ppmain.mod L249-328
    ("prep", "ppmain_tslvl", ppmain_tslvl!),        # ppmain.mod L329-460
    ("prep", "ppmain_life", ppmain_life!),          # ppmain.mod L461-611
    ("prep", "pp_prelv", pp_prelv!),                # ppmain.mod L615: pp_prelv.vda, the whole prep -> prelv segment
    ("prelv", "pp_qafs", pp_qafs!),                 # ppmain.mod L617: pp_qafs.mod
    ("prelv", "ppmain_dflt", ppmain_dflt!),         # ppmain.mod L619-682
    ("prelv", "ppmain_tsattr", ppmain_tsattr!),     # ppmain.mod L683-797
    ("prelv", "ppmain_flo", ppmain_flo!),           # ppmain.mod L800-821
    ("prelv", "ppmain_flofs", ppmain_flofs!),       # ppmain.mod L825-845 (v4.9.8)
    ("prelv", "ppmain_ire", ppmain_ire!),           # ppmain.mod L846-933
    ("prelv", "ppmain_bnd", ppmain_bnd!),           # ppmain.mod L936-1001
    ("prelv", "ppmain_cum", ppmain_cum!),           # ppmain.mod L1003-1056
    ("prelv", "ppmain_stg", ppmain_stg!),           # ppmain.mod L1058-1099
    ("prelv", "ppmain_uc", ppmain_uc!),             # ppmain.mod L1101-1179
    ("prelv", "ppmain_ucmap", ppmain_ucmap!),       # ppmain.mod L1181-1226
    ("prelv", "ppmain_blend", ppmain_blend!),       # ppmain.mod L1228-1333
    ("prelv", "ppmain_reduce", ppmain_reduce!),     # ppmain.mod L1336-1357, pp_reduce.red
    ("prelv", "ppm_ext_actef", ppm_ext_actef!),     # maindrv.mod L58: ppm_ext.dsc, ppm_ext.vda L11-58 with pp_actef.vda
    ("prelv", "ppm_ext", ppm_ext!),                 # ppm_ext.vda L59-169 with equcrtp.vda PPM_EXT: the whole prelv -> ppm segment
    ("ppm", "coef_cpt", coef_cpt!),                 # maindrv.mod L72: coefmain.mod in order (M1.2)
    ("ppm", "coef_nio", coef_nio!),
    ("ppm", "coef_ptr", coef_ptr!),
    ("ppm", "coef_obj", coef_obj!),
    ("ppm", "coef_alt", coef_alt!),
    ("ppm", "coef_shp", coef_shp!),
    ("ppm", "coef_ext", coef_ext!),                 # maindrv.mod L73: coef_ext.vda, the whole ppm -> coef segment
    ("coef", "prepret_decl", prepret_decl!),        # mod_vars.mod L94: prepret.dsc DECL (data)
    ("coef", "eqobjinv_prep", eqobjinv_prep!),      # eqmain.mod L34: eqobj.mod L14-39, eqobjinv.mod L18-274
    ("coef", "eqobjfix_prep", eqobjfix_prep!),      # eqobj.mod L54: eqobjfix.mod L19-175 (coef_alt.lin FIX)
    ("coef", "eqobsalv_prep", eqobsalv_prep!),      # eqobj.mod L65: eqobsalv.mod L11-82
    ("coef", "eqobjann_prep", eqobjann_prep!),      # eqobj.mod L70: eqobjann.tm L16-17, L37-100 (%OBJANN% YES)
    ("coef", "eqmain_prep", eqmain_prep!),          # eqmain.mod L65-226, equ_ext.vda L76-90
    ("coef", "bnd_data", bnd_data!),                # maindrv.mod L92: bndmain.mod data statements
    ("coef", "pp_qack_data", pp_qack_data!),        # L97: pp_qack.mod data statements
    ("coef", "pp_clean", pp_clean!),                # L113: solve.mod L1, pp_clean.mod: the whole coef -> presolve segment
]

"""
    run_switches(runfile; dirs=String[], licence_level=0) -> Dict{String,String}

The control variables of a run file (upper-case names) as GAMS has them where the run reaches
`\$BATINCLUDE maindrv.mod`, for the files included from there: the table `TimesModel` takes
(OBJ, REDUCE, TIMESTEP, ...). It is the table `run_model` uses (`maindrv_switches`), made the same
way: the DD reader compiles the run file, initsys.mod, initmty.mod and the files they include up to
that line (`gdollar!`, src/dd/compile.jl), so `\$SET`, `\$SETGLOBAL` and `\$SETLOCAL`, `\$IF` lines,
`\$GOTO`, `\$DROP`, quotes and the names the TIMES source sets itself are read as GAMS reads them (G62,
G93, G119, G120). The run file given here is the run's own whatever its name (`times_file`).
Until M1.5 change 18 this was a pattern over the run file's lines that kept the last `\$SET`,
`\$SETGLOBAL` or `\$SETLOCAL` of a name.

The place of a line counts, as in GAMS: a `\$SETGLOBAL VAR_UC NO` before `\$BATINCLUDE initmty.mod` is replaced by
the YES of initmty.mod L447 (a stepped run) or L448 (`licence_level=2`), and one after it replaces that YES. Two
entries of the table are not controls of the run but tell `var_uc_value` how to read VAR_UC: `VAR_UC_SCOPE` (a
`\$SET`, a global, or no value) and, when `licence_level` is not 0, `SYSTEM.LICENSELEVEL`.

The compile is made for the table alone: it refuses nothing and ends at the include of maindrv.mod.
`dirs` are the folders of the DD files, searched after the run file's own folder. When a DD file
(`.dd`, `.dds`) is found in none of them, the run file is compiled alone, with every DD file read as
an empty file, so that the table can be made for a run file kept without its data (a reference
folder's `raw/tjl_<run>.run`): a control a DD file sets with `\$SETGLOBAL` is then not seen, and
neither is data a `\$IF` line of the run file tests (U28). Only a DD file named by a plain relative path
is read as empty: one named with an absolute path or with `..` in its path is not, and the compile stops
when it is not found. With the DD files at hand the table is GAMS's.

A run file that never includes maindrv.mod is read to its end (the table an include on a last line
would see). One that includes initmty.tm (MACRO YES) stops with the DD reader's `UnportedError`, and
one that names an extension as an argument of initmty.mod with an `ArgumentError`: the extension
joins %EXTEND% (initmty.mod L473), which the table does not hold.

# GAMS: the run file; initsys.mod L35-36, initmty.mod L138, L415-490, initmty.*, setglobs.gms L339, v4.9.8
"""
function run_switches(path::AbstractString; dirs=String[], licence_level::Integer=0)
    run = abspath(path)
    isfile(run) || throw(ArgumentError("no run file $run"))
    datafile(f) = lowercase(splitext(f)[2]) in (".dd", ".dds") && !isabspath(f) && !occursin("..", f)
    missing_dd(e) = (m = e isa DDSyntaxError ? match(r"^\$(?:BAT)?INCLUDE: (.+) not found$", e.msg) : nothing;
                     m !== nothing && datafile(m[1]) ? String(m[1]) : nothing)
    no_maindrv(e) = e isa DDSyntaxError && occursin("does not reach \$BATINCLUDE maindrv.mod", e.msg)
    function table(runfile, dd)
        g = GamsCompile(; dirs=[times_source(); dd], licencelevel=Int(licence_level), full=false)
        g.snap = ControlSnap(true)
        try
            gams_compile!(g, runfile)
        catch e
            e isa ControlsDone && return maindrv_switches(g)
            rethrow()
        end
        throw(ArgumentError("run_switches: $run was compiled without reaching \$BATINCLUDE maindrv.mod"))
    end
    # a copy of the run file in a folder of its own, with the line that ends the table when the file has none
    function copy_of(runfile, last)
        dir = mktempdir()
        c = joinpath(dir, basename(run))
        write(c, read(runfile, String) * (last ? "\n\$BATINCLUDE maindrv.mod mod\n" : ""))
        return c
    end
    dd = abspath.(String.(dirs))
    file, where = run, dd
    # with every DD file at hand: the run as it is. A file that never includes maindrv.mod is read to its end
    try
        return table(file, where)
    catch e
        if no_maindrv(e)
            file, where = copy_of(run, true), [dirname(run); dd]
            try
                return table(file, where)
            catch e2
                missing_dd(e2) === nothing && rethrow()
            end
        elseif missing_dd(e) === nothing
            rethrow()
        end
    end
    # a DD file is not at hand: the run file alone, in a folder of its own, with every DD file read as empty
    # (some of them without the others would be data without its sets)
    alone = file == run ? copy_of(run, false) : file
    stub!(f) = (mkpath(joinpath(dirname(alone), dirname(f))); write(joinpath(dirname(alone), f), "* a DD file read as empty by run_switches\n"))
    for ln in eachline(run)
        m = match(r"^\$\s*(?:bat)?include\s+['\"]?([^\s'\"]+)"i, ln)
        m === nothing || !datafile(m[1]) || stub!(m[1])
    end
    for _ in 1:1000
        try
            return table(alone, String[])
        catch e
            if no_maindrv(e) && file == run           # no include of maindrv.mod: read to the end
                file = alone
                write(alone, read(alone, String) * "\n\$BATINCLUDE maindrv.mod mod\n")
                continue
            end
            f = missing_dd(e)
            (f === nothing || isfile(joinpath(dirname(alone), f))) && rethrow()
            stub!(f)
        end
    end
    throw(ArgumentError("run_switches: $run includes more than 1000 DD files that are not at hand"))
end

"""
    SOLVE_NOW_INC, SOLVE_NOW_INC_TEXT

M1.5 change 10. The file `run_model` writes to `out` and includes, in its copy of the run file, just
before its own `\$SET SOLVE_NOW NO` and `\$BATINCLUDE maindrv.mod`. It keeps the run's own SOLVE_NOW
in the global TJL_RUN_SOLVE_NOW. Its first line sets that global empty, as initmty.mod L426 does with
CTST, so a TJL_RUN_SOLVE_NOW the run set itself is not followed (the DD reader has no
`\$DROPGLOBAL`: `G_NOEFFECT`, src/dd/compile.jl); the second line sets it to the run's SOLVE_NOW
where that is set. Only `run_solve_now` reads it. An included file sees what
maindrv.mod, included from the same place, sees: the run file's `\$SET` value, else the global
(`\$SETGLOBAL`, from the run file or a DD file), and not the run file's `\$SETLOCAL` (G62). A
`\$SET` inside a DD file is gone when that file ends, and one behind a false `\$IF` is never made.

# GAMS: maindrv.mod L114; solve.mod L22; initsys.mod L178, v4.9.8
"""
const SOLVE_NOW_INC = "tjl_solve_now.inc"
const SOLVE_NOW_INC_TEXT = "* TIMES.jl (run_model): the run's own SOLVE_NOW, as maindrv.mod sees it (src/run.jl)\n" *
                           "\$SETGLOBAL TJL_RUN_SOLVE_NOW\n" *
                           "\$IF SET SOLVE_NOW \$SETGLOBAL TJL_RUN_SOLVE_NOW '%SOLVE_NOW%'\n"

"""
    solve_now_copy(run, out) -> String

Write to `out` the copy of the run file `run` that `run_model` compiles, and return its path. As the
reference harness does (make_reference.py, runfile.py), the copy has `\$SET SOLVE_NOW NO` just before
`\$BATINCLUDE maindrv.mod`, so that GAMS's SOLVE statement and report files (solve.mod L22, maindrv.mod
L114) are not compiled; TIMES.jl solves the model itself. Before that line it includes
`SOLVE_NOW_INC`, written to `out` too, which keeps the run's own SOLVE_NOW (M1.5 change 10;
`run_solve_now`). The run file itself is untouched.

# GAMS: maindrv.mod L114; solve.mod L22, v4.9.8
"""
function solve_now_copy(run::AbstractString, out::AbstractString)
    lines = readlines(run)
    i = findlast(l -> occursin(r"^\s*\$\s*batinclude\s+maindrv\.mod"i, l), lines)
    i === nothing && throw(ArgumentError("$run has no \$BATINCLUDE maindrv.mod line"))
    insert!(lines, i, "\$SET SOLVE_NOW NO")
    insert!(lines, i, "\$BATINCLUDE $SOLVE_NOW_INC")
    mkpath(out)
    write(joinpath(out, SOLVE_NOW_INC), SOLVE_NOW_INC_TEXT)
    run2 = joinpath(out, basename(run))
    write(run2, join(lines, "\n") * "\n")
    return run2
end

"""
    run_solve_now(g) -> String or nothing

The run's own SOLVE_NOW after `compile_run` of `run_model`'s copy of the run file: the value
maindrv.mod L114 (`\$IF %SOLVE_NOW% == NO \$GOTO SKIPTOEND`) and solve.mod L22
(`\$IF '%SOLVE_NOW%'==NO \$GOTO NO_SOLVE`) would test in GAMS, had `run_model` not set NO itself
(`SOLVE_NOW_INC`); empty when the run sets none, or sets an empty one (`nothing` after a compile that
did not include `SOLVE_NOW_INC`). Both tests are `\$IF`, case-exact: only `NO`
skips the solve and the reports. Without a setting of the run's, `%SOLVE_NOW%` is not set where
maindrv.mod is included (initsys.mod L178 is a `\$SET` inside initsys.mod, gone when that file ends:
G62), the text `%SOLVE_NOW%` is not `NO`, and GAMS solves. Nothing else in the source sets
SOLVE_NOW but solve.stp L15, under RPOINT. With RPOINT, maindrv.mod L105 jumps to the reports past
the solve file and past L114, so SOLVE_NOW is not tested there at all; solve.stp is then reached
only from rpt_ext.msa L23 (MACRO MSA). TIMES.jl refuses RPOINT (`bounds_unported`) and MACRO.

# GAMS: maindrv.mod L105, L114; solve.mod L22; initsys.mod L178; solve.stp L15; rpt_ext.msa L23, v4.9.8
"""
run_solve_now(g) = get(g.globals, "TJL_RUN_SOLVE_NOW", nothing)

"""
    run_model(runfile; dd=String[], out=nothing, solve=true, optimizer=HiGHS.Optimizer,
              threads=TIMESJL_THREADS or 12, optfile=nothing, licence_level=0, write_solution=true,
              verbose=true, pool_markers=false)

Run a TIMES model from its run file and DD files, without GAMS:

1. compile the run file and its DD files as GAMS's compile phase does (`compile_run`), with
   `SOLVE_NOW NO` set just before `maindrv.mod` (in a copy in `out`; the run file is not changed),
   and write the result as an input dump to `out`. The run's own SOLVE_NOW is read first, as
   maindrv.mod sees it (`run_solve_now`);
2. preprocess and compute the coefficients (`PRESOLVE_STEPS`), and write TIMES's QA log to
   `out/QA_CHECK.LOG`;
3. generate the model;
4. with `solve=true`, solve it (HiGHS by default, with `threads` threads; another JuMP optimizer
   takes its own options, e.g. `JuMP.optimizer_with_attributes`) and, with
   `write_solution=true`, write the level and marginal of every variable and equation to
   `out/solution/` (Arrow files; layout in docs/arrow-v1.md). A model with integer columns (retirement in
   blocks, RCAP_BLK) is solved by HiGHS to a zero relative gap unless the option file gives
   `mip_rel_gap`; another optimizer keeps its own gap. Where the solver gives no marginals for it, as
   HiGHS, they are written as NA, with a message, and step 5 is left out;
5. after an optimal solve with %TIMESED% neither 0 nor YES (an elastic demand base run, maindrv.mod
   L121-122), write the base prices to `out/com_bprice` and `out/%GDXPATH%%RUN_NAME%_DP`, Arrow
   folders that a later run with %TIMESED% YES reads in place of GAMS's GDX files (`write_bprice`;
   docs/known-differences.md K4).

A run that sets `SOLVE_NOW NO` is not solved, whatever `solve` says (M1.5 change 10; #223 d1). GAMS
then compiles no SOLVE statement (solve.mod L22) and skips everything from maindrv.mod L115 to L131
(L114): the reports (rptmain.mod, L120), the base prices (wrtbprice.mod, L121-122), the renaming of
the saved point (spoint.mod, L123) and the error checks after the reports (L128-129). What comes
before L114 runs as in any run: the preprocessing, the coefficients, the equation declarations and
bounds, the QA checks (pp_qack.mod, L97) with their log, and solve.mod L12-18. So the run ends after
step 3 with `status = :generated` (a stepped run: `:stepped`) and `ok = true`; there is no
`out/solution/` and no base price folder. The test is GAMS's: `\$IF %SOLVE_NOW% == NO`, case-exact,
so `No` or `no` is not NO and the run is solved; so is a run that does not set it (initsys.mod L178
sets YES in its own file only). TIMES.jl generates the model under NO, which GAMS does not (it
generates a model at a SOLVE statement only): the model is the one a solve would get. Except a
stepped run: it returns before any model is generated, and `pp_clean!` is not run there, where
solve.mod L12 runs pp_clean.mod in every step; nothing is written from that state.

A sensitivity run (SENSIS YES without SPINES YES, and without TIMESTEP) with SOLVE_NOW NO does not compile
in GAMS (solve.stc L56), nor does a SPINES run stepped by TIMESTEP (solve.stp L316, pextlevs.stc); both compile
with YES. They are refused where maindrv.mod is reached, with an `UnportedError`, before a stepped run's
`:stepped` return (`solve_now_unported`, src/dd/controls.jl; M1.5 change 24).

Under NO, TIMES.jl stops in two places where GAMS does not. The option file is looked for and read
before the run's SOLVE_NOW is known: an `optfile` path that does not exist throws, the notes on
`highs.opt` are printed, and the result carries `optfile` and `solver_options`; GAMS under NO never
opens the file. And a stop raised while the model is generated (`generate!`) ends the run, where
GAMS under NO generates nothing.

A stepped (myopic) run (`TIMESTEP`) has no single model: with `solve=true` it is solved step by step
(`solve_stepped!`); with `write_solution=true` the solution of each step, as that step's SOLVE leaves
it, goes to `out/steps/<k>/solution/` (`write_step_solution`), and there is no `out/solution/`.

- `dd`: the folders holding the DD files, searched in order; by default the run file's folder.
- `out`: where the output goes; a new temporary folder by default.
- `optfile`: the solver option file, as GAMS TIMES reads one (solve.mod L14-15). By default
  (`nothing`), `highs.opt` in the run file's folder if there is one, as GAMS reads `<solver>.opt`
  from its working folder; a path names another file; `false` reads none. It is read for HiGHS
  only (`optimizer=HiGHS.Optimizer`): GAMS option-file lines (`solver ipm`, `run_crossover=off`,
  `*` comments) with HiGHS's own option names. A line HiGHS does not take is left out with a note,
  and `threads` stays the limit (`highs_options`). Another solver's file in the run folder, such as
  VEDA's `cplex.opt`, is not read: the run says so.
- `licence_level`: GAMS's `%SYSTEM.LICENSELEVEL%`, 0 as a full licence (`docs/known-differences.md` K3). 2, a
  demo licence, sets VAR_UC YES (initmty.mod L448) unless the run file's own `\$SET`, or its `\$SETGLOBAL` after
  `\$BATINCLUDE initmty.mod`, says otherwise.
- `verbose`: print one line per stage, starting `==` (as `scripts/run_dd.jl` does).
- `pool_markers`: tell the workstation's run pool when the solve is over (`pool_phase`), so that the
  run keeps one thread from there. Only for a process whose last solve this is (`scripts/run_dd.jl`),
  and only read under the pool's launcher (`reference/python/pool_run.py`); otherwise nothing changes.

A TIMES feature TIMES.jl does not translate yet ends the run with `status = :not_translated` and
the error, which names the GAMS file it would need.

Returns a named tuple: `ok` (true when the run got as far as asked: solved to optimality with
`solve=true`), `status` (`:not_translated`, `:failed`, `:generated`, `:stepped` (a stepped run not
solved), `:solved`), `termination_status` (JuMP's, or `nothing`), `objective` (or `nothing`),
`model` (the `TimesModel`; its JuMP model is `model.model`), `steps` (a stepped run's steps, or
`nothing`), `out`, `error` (or `nothing`), `optfile` (the option file read, or `nothing`) and
`solver_options` (the `name => value` pairs given to the solver, `threads` among them for HiGHS).

The results come with no comparison with GAMS: `scripts/m13_gate.jl --from-dd` checks a model of
the reference suite against its GAMS runs.

# Example
```julia
using TIMES
r = run_model(joinpath(TIMES.times_demo_dir(), "demo12.run"); out="demo12_out")
r.objective
```
"""
function run_model(runfile::AbstractString; dd=String[], out=nothing, solve::Bool=true, optimizer=HiGHS.Optimizer,
                   threads::Integer=parse(Int, get(ENV, "TIMESJL_THREADS", "12")), optfile=nothing,
                   licence_level::Integer=0, write_solution::Bool=true, verbose::Bool=true,
                   pool_markers::Bool=false)
    say(x...) = verbose && println(x...)
    highs = optimizer === HiGHS.Optimizer
    label = highs ? "HiGHS" : "the solver"
    attrs = Pair{String,Any}[]
    highs && push!(attrs, "threads" => Int(threads))
    # HiGHS keeps one thread scheduler per process, sized by the first solve; a later solve that asks
    # for more threads stops with OTHER_ERROR ("the scheduler has already been initialized"). As the
    # HiGHS.jl README says (Threads), reset it before a solve with `threads`, so that they apply, and
    # after it, so that a later solve in the same session with HiGHS's own default is not refused.
    reset_highs() = highs && HiGHS.Highs_resetGlobalScheduler(1)
    # The job scheduler's solve gate (src/pool.jl): under `tq` the solve waits for its threads and may be
    # granted fewer than it asks for. It asks for the threads the solve is set to (`threads`, or fewer
    # from the option file); any other run goes on at once with those.
    function gate!()
        k = findfirst(p -> first(p) == "threads", attrs)
        want = k === nothing ? Int(threads) : Int(last(attrs[k]))
        n = pool_gate(want)
        k === nothing || (attrs[k] = "threads" => n)
        return n
    end
    run = abspath(runfile)
    isfile(run) || throw(ArgumentError("no run file $run"))
    dirs = isempty(dd) ? [dirname(run)] : [abspath(d) for d in dd]
    out = out === nothing ? mktempdir() : abspath(out)
    name = splitext(basename(run))[1]

    # The solver option file (solver_options.jl; GAMS: solve.mod L14-15), read before the run starts
    # so that a wrong path stops it at once. Its options follow `threads`, so a smaller `threads` in
    # the file wins; highs_options keeps a larger one to the limit.
    opt, notes = nothing, String[]
    if optfile === nothing && solve && highs
        opt, notes = find_optfile(dirname(run), "HiGHS")
    elseif optfile === nothing && solve        # another solver: its option file is not read
        for f in sort(readdir(dirname(run)))
            lf = lowercase(f)
            endswith(lf, ".opt") && lf != "convert.opt" && push!(notes, "$f not read: option files are read for HiGHS only")
        end
    elseif optfile !== nothing && optfile !== false
        opt = abspath(optfile)
        isfile(opt) || throw(ArgumentError("no option file $opt"))
        highs || throw(ArgumentError("option files are read for HiGHS only (optimizer=HiGHS.Optimizer); " *
                                     "give another solver its options with JuMP.optimizer_with_attributes"))
    end
    if opt !== nothing
        given, bad = highs_options(read_optfile(opt); threads=threads)
        append!(notes, bad)
        for p in given
            filter!(q -> q.first != p.first, attrs)
            push!(attrs, p)
        end
        say("== $name: HiGHS options from $opt: ", join(("$k $v" for (k, v) in attrs), ", "))
    end
    foreach(n -> say("== $name: option file: ", n), notes)

    result(ok, status; tm=nothing, ts=nothing, obj=nothing, steps=nothing, err=nothing) =
        (ok=ok, status=status, termination_status=ts, objective=obj, model=tm, steps=steps, out=out, error=err,
         optfile=opt, solver_options=attrs)

    run2 = solve_now_copy(run, out)
    t = @elapsed g = compile_run(run2; dirs=dirs, licencelevel=Int(licence_level), globals=Dict("RUN_NAME" => name))
    # maindrv.mod L114, solve.mod L22: with the run's own SOLVE_NOW NO, GAMS has no SOLVE and no reports
    now_no = run_solve_now(g) == "NO"
    now_no && say("== $name: the run sets SOLVE_NOW NO: no solve and no reports (solve.mod L22, maindrv.mod L114)",
                  solve ? "; solve=true is not followed" : "")
    solve = solve && !now_no
    tw = @elapsed write_dump(g, out; source="$name: compiled from its DD files by TIMES.jl")
    say("== $name: compiled in $(round(t; digits=1)) s ($(g.warnings) compile warnings), input written to $out in ",
        round(tw; digits=1), " s")
    sw = maindrv_switches(g)                       # the controls as GAMS compiled them (M1.5 change 18)
    tm = TimesModel(out; switches=sw, reduce=uppercase(get(sw, "REDUCE", "NO")) == "YES")
    dsc_empty_blocks!(tm, g)                      # init_ext.dsc L19: RCAP_BLK DEFINED with no record
    qa_warnings!(tm, g.warnings)                  # $IF WARNINGS (ppmain.mod L35)

    tp = 0.0
    stp = stepped(tm)
    for (a, b) in zip(("input", "init", "prep", "prelv", "ppm", "coef"), ("init", "prep", "prelv", "ppm", "coef", "presolve"))
        try
            # a stepped run: pp_clean.mod runs inside each step (solve.mod L12), not before the loop
            tp += @elapsed for (s, _, f) in PRESOLVE_STEPS
                s == a && !(stp && f === pp_clean!) && f(tm)
            end
        catch e
            e isa UnportedError || rethrow()
            say("== $name: not translated, in $a -> $b: ", sprint(showerror, e))
            return result(false, :not_translated; tm=tm, err=e)
        end
    end
    write(joinpath(out, "QA_CHECK.LOG"), qa_text(tm))
    say("== $name: preprocessed in $(round(tp; digits=1)) s; QA log in ", joinpath(out, "QA_CHECK.LOG"))

    if stp          # M1.5: one model per step (solve.stp), generated as each step is solved
        if !solve
            say("== $name: stepped run (TIMESTEP ", gswitch(tm, "TIMESTEP", ""),
                "): one model per step, generated as each step is solved",
                now_no ? "; not solved, the run sets SOLVE_NOW NO" : "; run with --solve")
            return result(true, :stepped; tm=tm)
        end
        function hook(tm, st, info)
            say("== $name: step ", info.step, " (periods ", join(info.periods, ", "), "): ", info.rows, " rows, ",
                info.columns, " columns; ", label, " ", info.status, ", objective ", info.objective,
                "; prepared, generated, solved in ", round(info.prepare_s; digits=1), ", ",
                round(info.generate_s; digits=1), ", ", round(info.solve_s; digits=1), " s")
            write_solution || return
            tw = @elapsed sdir = write_step_solution(st, out, info; source="$name: step $(info.step) of the stepped run, solved by TIMES.jl from its DD files",
                                                     solver=highs ? "HiGHS.jl $(pkgversion(HiGHS))" : JuMP.solver_name(st.model))
            say("== $name: solution of step ", info.step, " written to $sdir in ", round(tw; digits=1), " s")
        end
        gate!()
        reset_highs()
        steps = try
            solve_stepped!(tm, optimizer; attributes=attrs, step_hook=hook)
        catch e
            reset_highs()
            pool_release()
            e isa Union{UnportedError,ErrorException} || rethrow()
            say("== $name: ", e isa UnportedError ? "not translated, in the stepped solve: " : "", sprint(showerror, e))
            return result(false, e isa UnportedError ? :not_translated : :failed; tm=tm, err=e)
        end
        reset_highs()
        pool_release()
        pool_markers && pool_phase("reporting")       # the last step is solved
        say("== $name: stepped run solved in ", length(steps), " steps; objective of the last step ", steps[end].objective,
            write_solution ? "; the solution of each step in " * joinpath(out, "steps", "<k>", "solution") : "")
        return result(true, :solved; tm=tm, obj=steps[end].objective, steps=steps)
    end

    tg = @elapsed generate!(tm)
    m = tm.model
    say("== $name: model generated in $(round(tg; digits=1)) s: ", JuMP.num_constraints(m; count_variable_in_set_constraints=false),
        " rows, ", JuMP.num_variables(m), " columns")
    solve || return result(true, :generated; tm=tm)
    highs && mip_gap!(attrs, m) && say("== $name: ", discrete_columns(m), " integer columns: solved to a zero relative gap (mip_rel_gap 0)")
    JuMP.set_optimizer(m, optimizer)
    JuMP.set_silent(m)
    gate!()
    foreach(((a, v),) -> JuMP.set_attribute(m, a, v), attrs)
    reset_highs()
    ts = @elapsed JuMP.optimize!(m)
    reset_highs()
    pool_release()
    pool_markers && pool_phase("reporting")
    st = JuMP.termination_status(m)
    obj = st == JuMP.OPTIMAL ? JuMP.objective_value(m) : nothing
    say("== $name: ", JuMP.solver_name(m), " ", st, " in ", round(ts; digits=1), " s", obj === nothing ? "" : ", objective $obj")
    JuMP.has_values(m) && !JuMP.has_duals(m) && discrete_columns(m) > 0 &&
        say("== $name: the solver gives no marginals for a mixed-integer model: ",
            write_solution ? "the saved solution has levels only (marginals NA), and no base prices" : "levels only")
    if write_solution && JuMP.has_values(m)
        sdir = joinpath(out, "solution")
        tw = @elapsed TIMES.write_solution(tm, sdir; source="$name: solved by TIMES.jl from its DD files",
                                           solver=highs ? "HiGHS.jl $(pkgversion(HiGHS))" : JuMP.solver_name(m))
        say("== $name: solution written to $sdir in ", round(tw; digits=1), " s")
    end
    # maindrv.mod L121-122: the base prices for a later elastic demand run (%TIMESED% neither 0 nor YES)
    if st == JuMP.OPTIMAL && JuMP.has_duals(m)
        bp = write_bprice_after_solve(tm, out)
        isempty(bp) || say("== $name: base prices written to ", join(bp, " and "))
    end
    return result(st == JuMP.OPTIMAL, :solved; tm=tm, ts=st, obj=obj)
end
