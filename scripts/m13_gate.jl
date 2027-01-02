# The M1.3 gate (docs/m13-plan.md "Gate"): the whole preprocessing chain from
# the input dump, TIMES.jl's own state carried from one segment to the next,
# compared with GAMS at every checkpoint (init, prep, prelv, ppm), then on
# through the M1.2 coefficient stage (coef) and the coef -> pre-solve step
# (presolve, M1.3 change 25), on every set and parameter at 1e-9.
#
#   julia --project=test scripts/m13_gate.jl <reference dir> [--root name=path ...] [<model> ...]
#   julia --project=test scripts/m13_gate.jl <reference dir> --from-dd <timesjl-sources> [--solve [--solver cplex]] [--local] [<model> ...]
#
# --from-dd (M1.4 change 5): no GAMS state at all. The input is compiled from the model's own run and
# DD files (src/dd/compile.jl, the TIMES source from times_source()) and written as a dump
# (write_dump), checked against GAMS's input dump, then the chain runs on TIMES.jl's state alone: no
# checkpoint dump is read into it (no carry), they are only compared. Past pre-solve the model is
# generated and compared with GAMS's CONVERT matrix (layer 2); with --solve, HiGHS solves it and the
# objective is compared with GAMS/CPLEX's (layer 3, 1e-6). The DD folders are the suite's (scripts/m14_models.jl);
# TIM and JRC-EU-TIMES need --local (James's workstation only, logs kept there).
#
# --solver cplex (James, 22 Nov 2026; #182 d5 option (b)): the same LP is solved with CPLEX inside GAMS,
# through GAMS.jl (scripts/gams_cplex.jl), with the cplex.opt the GAMS/CPLEX reference run read (its
# manifest's record, scripts/ref_optfile.jl; a reference override if it had one), instead of HiGHS; its line reads "CPLEX solve vs GAMS/CPLEX". It needs a licensed GAMS with
# CPLEX (James's workstation), so it is never run in CI. A stepped run is not solved with CPLEX.
# ref-q1 (James, 27 Dec 2026): where the reference's option file does not bring TIMES.jl's form of the
# LP to a clean optimum, a TIMES.jl-side file (reference/tjl-solver-opts/<model>/<variant>/cplex.opt,
# with its reason) is read instead; the CPLEX line names it, its reason, the file it replaces and the
# options changed. Layer 2 still comes first and layer 3 is unchanged.
# Its timings are a Restricted Solver's: local board only (scripts/run_timing.jl, #182 d6, #184).
#
# scripts/m13_probe.jl starts each segment from GAMS's own state; here only
# the input dump comes from GAMS. At a checkpoint the state goes on in a
# TimesModel of that checkpoint's dump, so that the symbols the GAMS code
# declares after the previous checkpoint exist with their declared data; every
# symbol TIMES.jl read or wrote so far keeps TIMES.jl's value (the dump's
# value is never used for it). A symbol that neither TIMES.jl nor the
# segment's check touched is the same in both dumps (the segment ends compare
# every symbol of their start dump). Compared at each checkpoint: every set
# and parameter of the segment's start dump that the checkpoint's own dump
# declares, less the harness's TJL_SOLVEINFO. ppm/ and coef/ come from another
# GAMS run (the solve), which also declares the reports' symbols: the dumps
# after them lack those, and the checkpoint's line says how many. A symbol
# that is missing for no such reason is named in the last line. The QA log
# TIMES.jl wrote is compared with GAMS's (raw/tjl_presolve_qa_check.log,
# harness 0.3.2 or reference/python/keep_qa_log.py): at ppm as the start of GAMS's, which goes
# on with pp_qack.mod's groups, and at presolve whole (M1.3 change 25b). The
# run's compilation warnings (ppmain.mod L35) are read from the pre-solve
# listing. Both variants. A path TIMES.jl does not translate yet
# (UnportedError) ends the chain there; the checkpoints before it still count.
#
# A stepped (myopic) run (TIMESTEP; M1.3 change 30) has one more checkpoint, equ (harness 0.3.3:
# after eqmain.mod and the extensions' equ_ext, maindrv.mod L79-80), compared on every symbol. Its
# pre-solve dump is not a pre-solve state: with SOLVE_NOW=NO the run still goes through the loop of
# solve.stp, every step without a solve, so the dump holds the state after the last step. It is
# compared less the symbols that loop assigns (STEPPED_LOOP_SYMBOLS). A stepped run has no single
# model: with the per-step reference (harness 0.3.4, steps/<k>/) the run is solved step by step to
# its end (M1.5 change 4, `solve_stepped!`, HiGHS), twice. First with GAMS's levels loaded between
# the steps: each step's sets and parameters against GAMS's dump after its SOLVE (layer 1), its LP
# against the LP GAMS solved (layer 2, 1e-9), and its objective against GAMS/CPLEX's, each optimum
# evaluated in the other LP (layer 3, 1e-6). Then on TIMES.jl's own levels: each step's objective
# against GAMS/CPLEX's and the last against GAMS/HiGHS's (1e-6).
#
# The wall timer (James, 14 Nov 2026; dashboard slide 12): run as a script, each (model, variant) ends
# with a line "whole run <seconds> s": the wall time from the end of the run before it to its own end,
# so with everything the run does, the comparisons with GAMS included. The first run's time starts
# where this file starts, so it also holds the loading and compilation of TIMES.jl (not Julia's own
# start, a fraction of a second). scripts/run_timing.jl reads the line.
#
# The exit code (1 Jan 2027; scripts/gate_exit.jl, which says why): 0 every comparison made passed, 1 one failed
# or the script ended in an error, 4 TIMES.jl refuses a run ("not translated") and nothing failed, 5 something
# asked for was not compared: nothing at all, no run of a model named on the command line, the matrix or solve of
# an option, or the steps of a stepped run, which are part of the gate without any option. The last line gives
# the code and the counts, and names what the reference lacks for a comparison of the gate. These alone leave the
# code at 0: the coef and pre-solve dumps of a plain gate, the symbols of a dump, the QA logs, the pre-solve listing
# (its count of warnings), and for a stepped run GAMS's status codes of a step and the objective of GAMS/HiGHS. The
# code is 5 where a missing dump also keeps the gate from something asked for: the equ, coef or pre-solve dump of a
# stepped run (its steps cannot be run), the coef or pre-solve dump with --from-dd or --solve.
# A stepped run counts each step and then the run as a whole. Where a dump holds none of the symbols, the line says
# so, without a verdict.

const GATE_T0 = time()
include(joinpath(@__DIR__, "m13_probe.jl"))      # M13_STEPS, M13_SEGMENTS, run_switches, runfile_of, suite_switches
include(joinpath(@__DIR__, "m14_models.jl"))     # REFGAMS, dd_model_dirs, take_local!
include(joinpath(@__DIR__, "gams_status.jl"))    # gams_status_notes: GAMS's raw status codes next to a verdict
include(joinpath(@__DIR__, "gate_highs.jl"))     # stepped_highs_attributes: time limit, no infeasibility certificate
include(joinpath(@__DIR__, "ref_optfile.jl"))    # reference_optfile: the option file the reference solve read
import HiGHS, JuMP
using TIMES: compile_run, write_dump, generate!
using TIMES.Reference: load_dump, compare_dumps, canonical_from_jump, canonical_from_dump, compare_lp
using TIMES: coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, qa_warnings!, gams_warnings,
             qa_carry!, qa_text, qa_compare

"The M1.2 coefficient stage, ppm -> coef: coefmain.mod in order, then coef_ext.vda (maindrv.mod L62-73)."
const M12_COEF = Tuple(f for (a, _, f) in TIMES.PRESOLVE_STEPS if a == "ppm")   # src/run.jl

"The gate's segments: M1.3's preprocessing, the M1.2 coefficient stage, then the coef -> pre-solve step."
const GATE_SEGMENTS = [filter(s -> s[1] != "coef", M13_SEGMENTS)..., ("ppm", "coef"), ("coef", "presolve")]
"The coef -> pre-solve steps up to the equ checkpoint of a stepped run (mod_vars.mod, eqmain.mod, equ_ext.vda)."
const EQU_STEPS = ("prepret_decl", "eqobjinv_prep", "eqobjfix_prep", "eqobsalv_prep", "eqobjann_prep", "eqmain_prep")

"The steps of the segment `a` -> `b`."
function gate_steps(a, b="presolve")
    a == "ppm" && return collect(M12_COEF)
    a == "equ" && return [s[3] for s in M13_STEPS if s[1] == "coef" && !(s[2] in EQU_STEPS)]
    b == "equ" && return [s[3] for s in M13_STEPS if s[1] == "coef" && s[2] in EQU_STEPS]
    return [s[3] for s in M13_STEPS if s[1] == a]
end

"The segments of one run: a stepped run with an equ checkpoint (harness 0.3.3) goes coef -> equ -> presolve."
gate_segments(tm, dir) = TIMES.stepped(tm) && isdir(joinpath(dir, "equ")) ?
                         [GATE_SEGMENTS[1:end-1]..., ("coef", "equ"), ("equ", "presolve")] : GATE_SEGMENTS

"Carry `tm`'s state (every symbol read or written, and the switches) into a TimesModel of `dir`."
function carry(tm, dir)
    nt = TimesModel(dir; switches=tm.switches, reduce=tm.reduce)
    merge!(nt.switches, tm.switches)
    merge!(nt.data.sets, tm.data.sets)
    merge!(nt.data.params, tm.data.params)
    return qa_carry!(nt, tm)
end

"The symbols `names` that a dump lacks, as the last line names them: how many, and the first three."
symbols_text(names) = string(length(names), length(names) == 1 ? " symbol" : " symbols", " not in its dump (", join(first(names, 3), ", "),
                             length(names) > 3 ? ", ..." : "", ")")

"Every set and parameter of the dump `d`, less the harness's own (and the QA-log scalars unless `qa`)."
gate_symbols(d; qa=true) = sort([i.name for i in values(d.dump.symbols) if i.kind in (:set, :parameter) && i.name != "TJL_SOLVEINFO" &&
                                 (qa || !(i.name in ("PUTOUT", "PUTGRP", "ERRLEV")))])

"""
    dd_input(dir, model, variant, sources, sw) -> (TimesModel, ok)

M1.4: compile the run's own run file (raw/tjl_presolve.run, the harness's patched copy) and DD files
without GAMS, write the result as a dump, and compare it with GAMS's input dump: every set and
parameter at 1e-9, and the label list.
"""
function dd_input(dir, model, variant, sources, sw)
    run = joinpath(dir, "raw", "tjl_presolve.run")
    out = mktempdir()
    t = @elapsed g = compile_run(run; dirs=[dd_model_dirs(sources, model); REFGAMS], globals=Dict("RUN_NAME" => model))
    tw = @elapsed write_dump(g, out; source="$model $variant: compiled from its DD files by TIMES.jl")
    mine, theirs = load_dump(out), load_dump(joinpath(dir, "input"))
    r = compare_dumps(mine, theirs)
    bad = filter(!ispass, r.symbols)
    ok = isempty(bad) && isempty(r.only_left) && isempty(r.only_right) && mine.uels == theirs.uels
    say("== ", model, "/", variant, " DD files -> input: ", ok ? "PASS" : "FAIL", " (", length(r.symbols),
            " sets and parameters, ", length(mine.uels), " labels; compiled in ", round(t; digits=1), " s, written in ",
            round(tw; digits=1), " s, ", g.warnings, " compile warnings)")
    foreach(d -> say("     ", d), first(bad, 10))
    isempty(r.only_left) || say("     reader only: ", first(r.only_left, 10))
    isempty(r.only_right) || say("     GAMS only: ", first(r.only_right, 10))
    mine.uels == theirs.uels || say("     the label lists differ")
    # M1.5 change 18: the controls as this compile has them where the run reaches maindrv.mod, as run_model
    # takes them (TIMES.maindrv_switches), not the table made from the run file alone (`sw`: run_switches
    # without the DD files, which a DD file's $SETGLOBAL does not reach). A difference is shown.
    swc = TIMES.maindrv_switches(g)
    for k in sort!(collect(union(keys(sw), keys(swc))))
        get(sw, k, nothing) == get(swc, k, nothing) ||
            say("     switch ", k, ": ", repr(get(swc, k, nothing)), " compiled with the DD files, ", repr(get(sw, k, nothing)), " from the run file alone")
    end
    sw = swc
    # REDUCE YES generates the reduced model (cal_red.red), as scripts/m13_cross_eval.jl sets it
    tm = TimesModel(out; switches=sw, reduce=uppercase(get(sw, "REDUCE", "NO")) == "YES")
    TIMES.dsc_empty_blocks!(tm, g)          # init_ext.dsc L19: RCAP_BLK DEFINED with no record
    qa_warnings!(tm, g.warnings)            # $IF WARNINGS (ppmain.mod L35) from the reader's own count
    return tm, ok
end

"""
The time limit of the layer-3 HiGHS solve, in seconds: 24 hours for every model (James, 19 Nov
2026; an hour until then, which HiGHS rarely met on TIMES-NZ shift with REDUCE off).
"""
const HIGHS_TIME_LIMIT = 86400.0

"The solvers of the layer-3 solve: HiGHS (the default) and CPLEX inside GAMS (--solver cplex)."
const GATE_SOLVERS = Dict("highs" => "HiGHS", "cplex" => "CPLEX")

"""
The CPLEX option file of TIMES.jl's solve of the run in `dir` (scripts/ref_optfile.jl): a TIMES.jl-side
file for the model and variant when there is one (ref-q1, `reference/tjl-solver-opts/`, source
`tjl_override`), else the one the GAMS/CPLEX reference solve read: the text its manifest records, or,
for a reference without that record, the suite's file in make_reference.py's order (the reference
override `solver_opt_override_dir`, its `<variant>/` first, then the model's own `solver_opt_dir`;
harness 0.3.11), found in `sources`. `nothing`: no option file.
A folder whose root `resolve_root` does not know (a local root not in SOURCE_DIRS) is not looked in,
and the CPLEX line says so (`note`), rather than stopping the gate; `resolve_root` itself still
stops on it for its other callers.
"""
function cplex_optfile(dir, model, variant, sources)
    resolve = sources === nothing ? nothing : (p -> resolve_root(p, sources))
    return reference_optfile(dir, suite_model(model), variant, "cplex"; resolve)
end

"""
    model_check(tm, dir, model, variant; solve, solver="highs", sources=nothing, pool_last=false, tally) -> Bool

Layer 2: the model generated from TIMES.jl's state against GAMS's CONVERT matrix (1e-9). Layer 3
with `solve`: HiGHS (TIMESJL_THREADS threads, 24 hours at most, HIGHS_TIME_LIMIT) against
GAMS/CPLEX's objective (1e-6). With `solver="cplex"` the same LP is solved by CPLEX inside GAMS
(scripts/gams_cplex.jl), with the cplex.opt the reference solve read, or the TIMES.jl-side one that
replaces it (`cplex_optfile`, ref-q1), the same threads and time limit; "solved in" is then CPLEX's own time (GAMS's etSolver), and the line adds
the handover through GAMS.jl.

`pool_last`: this is the last solve of the process, so the run pool's launcher is told when it is
over (`TIMES.pool_phase`; reference/python/pool_run.py). A stepped run (`stepped_check`) tells it
nothing and keeps its threads to the end.
"""
function model_check(tm, dir, model, variant; solve=false, solver="highs", sources=nothing, pool_last::Bool=false,
                     tally::GateTally=GateTally())
    ok = true
    t = @elapsed generate!(tm)
    mine = canonical_from_jump(tm.model)
    if isdir(joinpath(dir, "matrix")) && isdir(joinpath(dir, "matrix_dictmap"))
        cmp = compare_lp(mine, canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "matrix_dictmap")))
        ok &= verdict!(tally, ispass(cmp))
        say("== ", model, "/", variant, " model vs GAMS's matrix: ", ispass(cmp) ? "PASS" : "FAIL", " (",
                length(mine.rows), " rows, ", length(mine.cols), " columns, ", length(mine.coefs), " nonzeros; generated in ",
                round(t; digits=1), " s)")
        ispass(cmp) || foreach(e -> say("     ", e), first(cmp.examples, 10))
    else
        push!(tally.unmade, "$model/$variant matrix")
        say("== ", model, "/", variant, " model: generated in ", round(t; digits=1), " s; no CONVERT matrix to compare")
    end
    solve || return ok
    m = JSON.parsefile(joinpath(dir, "manifest.json"))
    si = get(get(get(m, "runs", Dict()), "solve_cplex", Dict()), "solveinfo", Dict())
    # the job scheduler's solve gate (TIMES.pool_gate): under `tq` the solve waits for its threads
    threads = TIMES.pool_gate(parse(Int, get(ENV, "TIMESJL_THREADS", "12")))
    name = GATE_SOLVERS[solver]
    via = ""                                  # the handover through GAMS.jl (CPLEX only)
    r = nothing                               # the solve through GAMS.jl, for its raw status codes
    if solver == "cplex"
        ref_opt = cplex_optfile(dir, model, variant, sources)
        opt = ref_opt === nothing ? nothing : ref_opt.file
        r = solve_cplex_in_gams!(tm.model; optfile=opt, threads, time_limit=HIGHS_TIME_LIMIT)
        st = r.status
        ts = something(r.solver, r.wall)
        r.handover === nothing || (via = string("; GAMS.jl handover ", round(r.handover; digits=1), " s"))
        # which file and why (scripts/ref_optfile.jl optfile_text): as before ref-q1 for the reference's
        # own file; for a TIMES.jl-side file, its path, reason, the file it replaces and what changed
        say("== ", model, "/", variant, " CPLEX in GAMS (GAMS.jl ", pkgversion(GAMS), "): ",
                optfile_text(ref_opt, r.options; read=TIMES.read_optfile), "; threads ", threads)
    else
        JuMP.set_optimizer(tm.model, HiGHS.Optimizer)
        JuMP.set_silent(tm.model)
        JuMP.set_attribute(tm.model, "threads", threads)
        TIMES.set_mip_gap!(tm.model)          # a mixed-integer model: a zero relative gap, as its reference (plan-q38)
        JuMP.set_time_limit_sec(tm.model, HIGHS_TIME_LIMIT)
        ts = @elapsed JuMP.optimize!(tm.model)
        st = JuMP.termination_status(tm.model)
    end
    TIMES.pool_release()
    pool_last && TIMES.pool_phase("reporting")
    raw = gams_status_notes(r, si)            # printed only; the verdict is unchanged
    if st != JuMP.OPTIMAL
        verdict!(tally, false)
        say("== ", model, "/", variant, " ", name, " solve: FAIL (", st, " after ", round(ts; digits=1), " s", via, raw, ")")
        return false
    end
    obj = JuMP.objective_value(tm.model)
    gobj = get(si, "objval", nothing)
    if gobj === nothing
        push!(tally.unmade, "$model/$variant objective")
        say("== ", model, "/", variant, " ", name, " solve: optimal, objective ", obj, " in ", round(ts; digits=1),
                " s", via, raw, "; no GAMS/CPLEX objective to compare")
        return ok
    end
    rel = abs(obj - gobj) / max(1.0, abs(gobj))
    ok &= verdict!(tally, rel <= 1e-6)
    say("== ", model, "/", variant, " ", name, " solve vs GAMS/CPLEX: ", rel <= 1e-6 ? "PASS" : "FAIL", " (objective ",
            obj, " vs ", gobj, ", relative difference ", round(rel; sigdigits=2), "; solved in ", round(ts; digits=1), " s", via, raw, ")")
    return ok
end

"""
    stepped_state(snap) -> TimesModel

The state of a stepped run before solve.stp, from a snapshot `snap` taken at the equ checkpoint:
a copy of its data with the rest of maindrv.mod L81-108 run on it (the steps of equ -> presolve
less `pp_clean!`, which solve.mod L12 runs inside each step). The run's REDUCE switch selects the
reduced model, as scripts/m11_probe.jl sets it.
"""
function stepped_state(snap)
    sw = snap.switches
    nt = qa_carry!(TimesModel(deepcopy(snap.data); reduce=strip(get(sw, "REDUCE", "")) == "YES", switches=sw), snap)
    foreach(f -> f(nt), filter(f -> f !== TIMES.pp_clean!, gate_steps("equ", "presolve")))
    return nt
end

"A reference step that GAMS did not solve to optimality (reference_step_fault): the steps after it are not compared."
struct ReferenceStepFault <: Exception
    step::Int
    fault::Tuple
end

"""
    stepped_check(snap, dir, model, variant; tally) -> Bool

M1.5 change 4 (docs/m15-plan.md): a stepped (myopic) run solved to its end by `solve_stepped!` with
HiGHS (TIMESJL_THREADS threads; each step within TIMESJL_GATE_TIME_LIMIT seconds, default 24 hours (#173), and no
infeasibility certificate: scripts/gate_highs.jl), against the per-step reference `steps/<k>/` (harness 0.3.4), twice:

- with GAMS's levels loaded after each step, so that a difference in one step cannot hide in the
  next: the sets and parameters of the step against GAMS's dump after its SOLVE (layer 1, 1e-9), its
  LP against the LP GAMS solved (layer 2, 1e-9), its objective against GAMS/CPLEX's of that step,
  GAMS's optimum evaluated in TIMES.jl's LP and HiGHS's optimum in GAMS's LP (layer 3, 1e-6);
- on TIMES.jl's own levels (the run as a user makes it): the objective of each step against
  GAMS/CPLEX's, and of the last step against GAMS/HiGHS's (1e-6). The LPs of the later steps are
  not compared there: where a step has more than one optimum, HiGHS and CPLEX may fix the periods
  solved at different levels.

A step of the reference GAMS/CPLEX run that did not end model status 1, solve status 1 (its raw codes,
`runs.solve_cplex.steps` of the manifest) is compared, but its point is not loaded: the run on GAMS's
levels stops there with a CHECK line, and the check is not a pass (19 Dec 2026).
"""
function stepped_check(snap, dir, model, variant; tally::GateTally=GateTally())
    m = JSON.parsefile(joinpath(dir, "manifest.json"))
    runs = get(m, "runs", Dict())
    gsteps = get(get(runs, "solve_cplex", Dict()), "steps", Any[])
    hfinal = get(get(get(runs, "solve_highs", Dict()), "solveinfo", Dict()), "objval", nothing)
    threads = parse(Int, get(ENV, "TIMESJL_THREADS", "12"))
    rel(a, b) = abs(a - b) / max(1.0, abs(b))
    absent!(what) = push!(tally.absent, "$model/$variant $what")     # not in the reference: named in the last line
    hfinal === nothing && absent!("last objective of the steps against GAMS/HiGHS")
    ok = true
    for own in (false, true)
        tag = string("== ", model, "/", variant, " stepped run on ", own ? "TIMES.jl's own" : "GAMS's", " levels")
        tm = stepped_state(snap)
        allok = true
        hook = function (tm, st, info)
            k = info.step
            d = joinpath(dir, "steps", string(k))
            parts, good = String[], true
            if !own
                ref = DumpData(joinpath(d, "final"))
                names = sort!([i.name for i in values(ref.dump.symbols) if i.kind in (:set, :parameter) &&
                               !startswith(i.name, "TJL_") && i.name != "Z" &&       # Z: err_stat.mod L56-63 after the SOLVE
                               (haskey(tm.data.dump.symbols, i.name) || haskey(tm.data.sets, i.name) || haskey(tm.data.params, i.name))])
                r = layer1(tm, ref, names)
                bad = filter(!ispass, r)
                good &= isempty(bad)
                lost = sort!([i.name for i in values(tm.data.dump.symbols) if i.kind in (:set, :parameter) &&
                              !startswith(i.name, "TJL_") && i.name != "Z" && !haskey(ref.dump.symbols, i.name)])
                isempty(r) ? absent!("step $k (its dump holds none of the symbols)") :
                    isempty(lost) || absent!(string("step ", k, ": ", symbols_text(lost)))
                push!(parts, isempty(r) ? "layer 1 not compared (no symbol)" :
                             string("layer 1 ", isempty(bad) ? "PASS" : "FAIL", " (", length(r), " symbols)"))
                foreach(x -> say("     ", x, " ", x.examples), first(bad, 10))
                mine = canonical_from_jump(st.model)
                theirs = canonical_from_dump(joinpath(d, "matrix"), joinpath(d, "matrix_dictmap"))
                cmp = compare_lp(mine, theirs)
                good &= ispass(cmp)
                push!(parts, string("layer 2 ", ispass(cmp) ? "PASS" : "FAIL", " (", length(mine.rows), " rows, ", length(mine.cols),
                                    " columns, ", length(mine.coefs), " nonzeros)"))
                ispass(cmp) || foreach(e -> say("     ", e), first(cmp.examples, 10))
                # each optimum in the other LP
                g = evaluate_point(mine, solution_levels(joinpath(d, "final"); columns=keys(mine.cols)); nworst=typemax(Int))
                gref = g.feasible ? g : evaluate_point(theirs, solution_levels(joinpath(d, "final"); columns=keys(theirs.cols)); nworst=typemax(Int))
                e = evaluate_point(theirs, Dict(jump_name_key(JuMP.name(v)) => JuMP.value(v) for v in JuMP.all_variables(st.model)))
                cross = as_feasible_as(g, gref) && e.feasible && isempty(e.missing_columns) && isempty(g.missing_columns) &&
                        rel(e.objective, info.objective) <= 1e-6
                good &= cross
                push!(parts, string("each optimum in the other LP ", cross ? "PASS" : "FAIL", " (GAMS's here: objective ", g.objective,
                                    ", largest row violation ", round(g.max_row_violation; sigdigits=2), "; HiGHS's in GAMS's LP: ",
                                    round(e.max_row_violation; sigdigits=2), ")"))
            end
            gobj = k <= length(gsteps) ? get(gsteps[k], "objective", nothing) : nothing
            if gobj === nothing
                good = false
                push!(parts, string("objective ", info.objective, "; no GAMS/CPLEX objective of this step"))
            else
                same = rel(info.objective, gobj) <= 1e-6
                good &= same
                push!(parts, string("objective vs GAMS/CPLEX ", same ? "PASS" : "FAIL", " (", info.objective, " vs ", gobj,
                                    ", relative difference ", round(rel(info.objective, gobj); sigdigits=2), ")"))
            end
            allok &= verdict!(tally, good)
            say(tag, ", step ", k, " (periods ", join(info.periods, ", "), "): ", good ? "PASS" : "FAIL", "; ", join(parts, "; "),
                    "; prepared, generated, solved in ", round(info.prepare_s; digits=2), ", ", round(info.generate_s; digits=2), ", ",
                    round(info.solve_s; digits=2), " s")
            if !own
                # a reference step GAMS did not solve to optimality is no start for the next step: stop here
                fault = reference_step_fault(gsteps, k)
                fault === nothing || throw(ReferenceStepFault(k, fault))
                k <= length(gsteps) && all(c -> get(gsteps[k], c, nothing) === nothing, ("model_status", "solver_status")) &&
                    absent!("GAMS's status codes of step $k")
                TIMES.stp_load_point!(tm, DumpData(joinpath(d, "final")))
            end
        end
        # the job scheduler's solve gate, once for the steps of this run (the threads are one attribute for all)
        granted = TIMES.pool_gate(threads)
        steps = try
            TIMES.solve_stepped!(tm, HiGHS.Optimizer; attributes=stepped_highs_attributes(granted), step_hook=hook)
        catch e
            TIMES.pool_release()
            if e isa ReferenceStepFault
                # not a PASS: whether such a reference step may count as one is James's to decide
                tally.faults += 1
                say(tag, ": ", reference_step_note(e.step, e.fault))
                ok = false
                continue
            end
            e isa ErrorException || rethrow()
            verdict!(tally, false)
            say(tag, ": FAIL (", sprint(showerror, e), ")")
            ok = false
            continue
        end
        TIMES.pool_release()
        allok &= length(steps) == length(gsteps)
        note = string(length(steps), " steps, GAMS ", length(gsteps))
        if own && hfinal !== nothing && !isempty(steps)
            same = rel(steps[end].objective, hfinal) <= 1e-6
            allok &= same
            note *= string("; last objective vs GAMS/HiGHS ", same ? "PASS" : "FAIL", " (", steps[end].objective, " vs ", hfinal, ")")
        elseif own && hfinal === nothing
            note *= "; no GAMS/HiGHS objective to compare the last one with"
        end
        ok &= verdict!(tally, allok)
        say(tag, ": ", allok ? "PASS" : "FAIL", " (", note, ")")
    end
    return ok
end

"""
    gate13(refdir, model; roots, variant, from_dd=nothing, solve=false, solver="highs", pool_last=false, tally) -> Bool

The chain input -> init -> prep -> prelv -> ppm -> coef -> presolve on one
reference run, as far as TIMES.jl translates it; true when every checkpoint
reached matches GAMS and the chain reaches ppm at least. `tally` counts what was compared, refused and
skipped, for the script's exit code: false alone does not say which (scripts/gate_exit.jl).
"""
function gate13(refdir, model; roots=Dict{String,String}(), variant="reduce_off", from_dd=nothing, solve=false, solver="highs",
                pool_last::Bool=false, tally::GateTally=GateTally())
    dir = joinpath(refdir, model, variant)
    isfile(joinpath(dir, "manifest.json")) ||
        (push!(tally.skipped, "$model/$variant"); say("== ", model, "/", variant, ": no reference"); return false)
    missing_cp = filter(c -> !isdir(joinpath(dir, c)), ["input", "init", "prep", "prelv", "ppm"])
    isempty(missing_cp) || (push!(tally.skipped, "$model/$variant");
                            say("== ", model, "/", variant, ": no checkpoint dump ", join(missing_cp, ", ")); return false)
    m = JSON.parsefile(joinpath(dir, "manifest.json"))
    rf = runfile_of(refdir, model, variant)
    sw = rf === nothing ? suite_switches(model, m, roots) : run_switches(rf)
    ok, t_all, reached = true, 0.0, "input"
    if from_dd === nothing
        # REDUCE YES generates the reduced model (carry keeps it from checkpoint to checkpoint). The value is compared
        # as written, as pp_reduce.red does (L15 `$IF %REDUCE% == NO`, L58 `$IF NOT %REDUCE% == YES $GOTO REDDONE`,
        # v4.9.8: `$IF`, not `$IFI`): only YES as written runs the reduction of L59 on. L17-56 run for any value
        # that is not NO as written, so a value that is neither (`yes`, `Yes`) runs L17-56 and not the rest: this
        # boolean does not carry that case, it treats such a value as NO. dd_input (above) still upper-cases it
        tm = TimesModel(joinpath(dir, "input"); switches=sw, reduce=get(sw, "REDUCE", "") == "YES")
        qa_warnings!(tm, gams_warnings(joinpath(dir, "raw", "tjl_presolve.lst")))   # $IF WARNINGS, ppmain.mod L35
    else
        tm, ok = dd_input(dir, model, variant, from_dd, sw)
        verdict!(tally, ok)
    end
    stp = TIMES.stepped(tm)
    refused = false         # TIMES.jl refuses a segment: the chain ends there
    absent!(what) = push!(tally.absent, "$model/$variant $what")     # not in the reference: named in the last line
    no_dump = ""            # the checkpoint the chain stops before, because the reference has no dump of it
    from_dd === nothing && !isfile(joinpath(dir, "raw", "tjl_presolve.lst")) &&         # gams_warnings then gives 0
        absent!("count of compile warnings (no listing of the pre-solve run: taken as 0)")
    stp && !isdir(joinpath(dir, "equ")) && absent!("equ")           # gate_segments then goes on without it
    declared = Set{String}()        # the symbols of the dumps of the pre-solve run so far
    compared, empty_at = 0, String[]        # symbols compared, over the checkpoints; the checkpoints without any
    snap = nothing          # a stepped run: TIMES.jl's state at the equ checkpoint, for the steps
    for (a, b) in gate_segments(tm, dir)
        if !isdir(joinpath(dir, b))
            say("== ", model, "/", variant, ": no ", b, " dump; the chain ends at ", a)
            segs = [s[2] for s in gate_segments(tm, dir)]
            foreach(absent!, segs[findfirst(==(b), segs):end])      # the later ones are not compared either
            "presolve" in segs && absent!("QA log at presolve")
            no_dump = b
            break
        end
        stp && a == "equ" && isdir(joinpath(dir, "steps")) &&
            (snap = qa_carry!(TimesModel(deepcopy(tm.data); switches=tm.switches), tm))
        names = gate_symbols(tm.data)                 # the segment's start dump
        a in ("ppm", "coef") || union!(declared, names)
        # a stepped run's pre-solve dump is the state after the loop of solve.stp (STEPPED_LOOP_SYMBOLS, scripts/stepped_loop.jl)
        stp && b == "presolve" && filter!(n -> !(n in STEPPED_LOOP_SYMBOLS), names)
        t = try
            @elapsed foreach(f -> f(tm), gate_steps(a, b))
        catch e
            e isa TIMES.UnportedError || rethrow()
            refused = true
            tally.refused += 1
            # Before ppm a refusal fails the gate ("not translated", as run_overnight.ps1 counts it); past
            # ppm it only ends the chain, worded so that run_overnight.ps1 does not count it as a failure
            past_gate = reached in ("ppm", "coef", "equ")
            say("== ", model, "/", variant, past_gate ? ": the chain ends before $b (" : " $a -> $b: not translated (",
                    sprint(showerror, e), ")")
            break
        end
        t_all += t
        ref = DumpData(joinpath(dir, b))
        r = layer1(tm, ref, filter(n -> haskey(ref.dump.symbols, n), names))
        bad = filter(!ispass, r)
        compared += length(r)
        # coef/ is a dump of the solve run, which declares the reports' symbols too: the pre-solve run's dumps lack
        # those by design. A symbol GAMS has declared in the same run does not go away: without it a dump is incomplete
        lacks = filter(n -> !haskey(ref.dump.symbols, n), names)
        lost = a == "coef" ? filter(in(declared), lacks) : lacks
        if isempty(r)
            absent!("$b (its dump holds none of the symbols)")
            push!(empty_at, b)
        else
            ok &= verdict!(tally, isempty(bad))
            isempty(lost) || absent!(string(b, ": ", symbols_text(lost)))
        end
        # no symbol, no verdict: the log readers count the word after the colon
        say("== ", model, "/", variant, " input -> ", b, ": ", isempty(r) ? "no symbol compared" : isempty(bad) ? "PASS" : "FAIL", " (",
                length(r), " symbols, ", isempty(lacks) ? "" : "$(length(lacks)) of the start dump are not in this one, ",
                sum(d -> d.n_ref, r; init=0), " GAMS records; ", a, " -> ", b, " in ", round(t; digits=1), " s",
                stp && b == "presolve" ? "; stepped run: less the $(length(STEPPED_LOOP_SYMBOLS)) symbols the loop of solve.stp assigns" : "", ")")
        for d in bad
            say("     ", d)
            foreach(e -> say("        ", e), d.examples)
        end
        qalog = joinpath(dir, "raw", "tjl_presolve_qa_check.log")
        if b in ("ppm", "presolve")
            if isfile(qalog)
                qok, note = qa_compare(qa_text(tm), read(qalog, String); complete=b == "presolve")
                ok &= verdict!(tally, qok)
                say("== ", model, "/", variant, " QA log at ", b, ": ", qok ? "PASS" : "FAIL", " (", note, ")")
            else
                absent!("QA log at $b")
                say("== ", model, "/", variant, " QA log at ", b, ": no GAMS log (reference/python/keep_qa_log.py)")
            end
        end
        reached = b
        # from DD files, TIMES.jl's state goes on alone: the checkpoint dumps are only compared
        from_dd === nothing && (tm = carry(tm, joinpath(dir, b)))
    end
    # The gate asks for the chain to ppm (docs/m13-plan.md "Gate"); past it, the coefficient stage and
    # the coef -> pre-solve step go as far as TIMES.jl translates them (reduced flows under REDUCE are
    # refused by the M1.2 coefficient stage, coef_ptr.mod L38-42 and coef_ext.vda L62-69)
    gate = reached in ("ppm", "coef", "equ", "presolve")
    say("== ", model, "/", variant, ": M1.3 chain", from_dd === nothing ? " " : " from DD files ",
            !(ok && gate) ? "FAIL" : compared > 0 ? "PASS" : "not compared", " to ", reached, " (TIMES.jl ", round(t_all; digits=1), " s",
            isempty(empty_at) ? "" : "; no symbol compared at " * join(empty_at, ", "), ")")
    # asked for and not made, because the reference lacks a dump it needs (a refusal is counted already)
    unmade!(what) = refused || push!(tally.unmade, "$model/$variant $what")
    # M1.4: the model from TIMES.jl's own state, against GAMS's matrix and objective
    if stp
        # M1.5: no single model; the steps of solve.stp, each against GAMS's (stepped_check). They are part of
        # the gate without any option: not made, they give code 5 (1 Jan 2027)
        if snap === nothing || reached != "presolve"
            unmade!(string("steps (", !isdir(joinpath(dir, "steps")) ? "no steps folder" : !isdir(joinpath(dir, "equ")) ? "no equ dump" :
                                      "no $no_dump dump", ")"))
            say("== ", model, "/", variant, ": stepped run (TIMESTEP ", TIMES.gswitch(tm, "TIMESTEP", ""), "): ",
                    !isdir(joinpath(dir, "steps")) ? "no per-step reference (steps/, harness 0.3.4), the steps are not run" :
                    !isdir(joinpath(dir, "equ")) ? "no equ dump (harness 0.3.3), the steps are not run" :
                                       "the chain did not reach the pre-solve state, the steps are not run")
            return ok && gate
        end
        if solve && solver != "highs"
            unmade!("steps (the stepped solve is HiGHS only)")
            say("== ", model, "/", variant, ": stepped run: not solved with ", GATE_SOLVERS[solver],
                    " (the stepped solve is HiGHS only)")
            return ok && gate
        end
        return stepped_check(snap, dir, model, variant; tally) && ok && gate
    end
    if reached != "presolve"
        from_dd === nothing && !solve || unmade!("model")
    elseif from_dd !== nothing || solve
        ok &= model_check(tm, dir, model, variant; solve, solver, sources=from_dd, pool_last, tally)
    end
    return ok && gate
end

if abspath(PROGRAM_FILE) == @__FILE__
    args = collect(ARGS)
    take_local!(args)
    solve = "--solve" in args
    filter!(!=("--solve"), args)
    solver = lowercase(something(take_option!(args, "--solver"), "highs"))
    haskey(GATE_SOLVERS, solver) || error("--solver is highs or cplex, not $solver")
    solver == "highs" || solve || error("--solver $solver needs --solve")
    solver == "cplex" && include(joinpath(@__DIR__, "gams_cplex.jl"))   # GAMS.jl only when asked for
    from_dd = take_option!(args, "--from-dd")
    from_dd === nothing || (from_dd = abspath(from_dd))
    named = !isempty(named_models(args))        # and an unknown option is an error
    refdir, roots, models = parse_probe_args(args)
    # the run pool (reference/python/pool_run.py): the last run of this process that has a reference; after
    # its solve the run keeps 1 thread. Not known (a model named twice): nothing is told, the class stays.
    runs = [(m, v) for m in models for v in ("reduce_off", "as_run") if isfile(joinpath(refdir, m, v, "manifest.json"))]
    last_run = allunique(models) && !isempty(runs) ? last(runs) : nothing
    gate_exit("m13_gate.jl") do tally
        t0 = GATE_T0
        whole_run = function (model, variant)
            t1 = time()
            say("== ", model, "/", variant, ": whole run ", round(t1 - t0; digits=1), " s (wall time, with the checks against GAMS",
                    t0 == GATE_T0 ? " and the loading of TIMES.jl" : "", ")")
            t0 = t1
        end
        gate_runs(tally, models, ("reduce_off", "as_run"); named, after=whole_run) do model, variant
            before = not_passed(tally)
            ok = Base.invokelatest(gate13, refdir, model; roots, variant, from_dd, solve, solver,
                                   pool_last=(model, variant) == last_run, tally)
            # gate13 says no and counted no reason: never a pass
            ok || not_passed(tally) > before || verdict!(tally, false)
        end
    end
end
