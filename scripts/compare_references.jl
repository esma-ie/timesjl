# Compare two GAMS reference folders with each other: is the reference of a model made on one
# machine the same as the reference of the same model made on another?
#
#   julia --project=test scripts/compare_references.jl LEFT_ROOT RIGHT_ROOT [--model NAME ...]
#         [--common] [--rtol 1e-9] [--out record.json]
#
# LEFT_ROOT and RIGHT_ROOT each hold <model>/<variant>/ folders written by
# reference/python/make_reference.py (variants: reduce_off, as_run). No GAMS and no solver is
# started: the script only reads the two folders, through the library functions of src/reference/
# (load_dump, compare_dumps, canonical_from_dump, compare_lp).
#
# It was written for the platform check (James, 14 Dec 2026; plan-q1): the same references made with
# the same GAMS under two operating systems. If they are the same at 1e-9, the references already
# made stay the record.
#
# Which models: the ones named with --model. With no --model, every model folder found in either
# root, and a model that is in one root only fails. With --common, only the models both roots hold;
# the others are listed as not compared.
#
# What is compared, per model and variant, one output line each:
#
#   manifest   what the two run manifests say about how the reference was made: harness version,
#              TIMES version and commit, overrides, GAMS version and build, the return code of each
#              GAMS run, the list of dumps and their symbol counts, the number of steps, why the
#              post-solve dump was skipped, the rows, columns and nonzeros of the CONVERT run (and
#              whether its steps are those of the solve), and what the harness changed in the run
#              file ("patch").
#              Not compared: the host, the paths, the checksums of the input files, the run times.
#   layer 1    the dumps input, init, prep, prelv, ppm, coef, presolve (and equ in a stepped run):
#              every set and parameter, with the order of one-dimensional sets (compare_dumps). The
#              labels (uels.arrow) must be the same in the same order, and every symbol of every kind
#              must have the same kind, type, dimension, domain and record count.
#   layer 2    (a) matrix and matrix_dictmap as dumps: CONVERT's own labels (e1, x58) are the keys,
#              so "the same" means the same rows and columns in the same order, the same
#              coefficients, right-hand sides and bounds. Of the equation e and the variable x only
#              lower, upper and scale are compared (CONVERT solves nothing).
#              (b) "LP by name": both matrices renamed to their GAMS names and compared entry by
#              entry (compare_lp). If (a) fails on the order alone, (b) says whether the LP is still
#              the same.
#
# Each comparison is first made exactly (relative tolerance 0), then at --rtol (default 1e-9, the
# tolerance of layers 1 and 2); the absolute tolerance is 0. The line says one of:
#
#   PASS (identical ...)      every compared value is exactly equal
#   PASS (within 1e-9 ...)    not exactly equal, but equal at the tolerance
#   FAIL (DIFFERENT ...)      with up to 10 examples
#
# "identical" is about the values the library compares; the explanatory text of set elements is not
# compared.
#
# Left out, and printed as skipped where they exist:
#   TJL_SOLVEINFO   the harness's own record of the run; it holds run times.
#   DUR_MAX         in presolve/ of a stochastic run (manifest: postsolve_skipped.reason = "stages"):
#                   solve.stc L114 and L130 (v4.9.8) set it to the elapsed clock time.
#
# A stepped run (TIMESTEP) has one matrix per step, in steps/<k>/. The matrix of step 1 does not
# depend on any solution and counts like any other. The matrices of step 2 and later are built on
# the optimum of the step before; if the solver lands on another equally good optimum they can
# differ for a good reason. They are reported on their own lines, beside the objective of each
# step: identical or within the tolerance gives PASS, a difference gives LOOK (not FAIL) and is not
# counted in the verdict, so that a person looks at it.
#
# For information only, never part of the verdict (lines starting "info"):
#   - the objective and the status of each solver run from the manifest (objective at 1e-6; the
#     objective of a step is recorded with 4 decimals);
#   - whether the QA log (raw/tjl_presolve_qa_check.log) is the same once the line endings are made
#     the same;
#   - the numbers that layers 1 and 2 leave out, compared exactly: in a checkpoint dump the levels,
#     marginals, bounds and scales of the variables and equations; in a matrix the levels and
#     marginals of e and x (in step 2 and later of a stepped run they hold the solution of the step
#     before).
#
# Not compared at all: the solutions and the reports (final, postsolve, vd: layers 3 and 4).
#
# The last line is "compare_references: PASS" or "compare_references: FAIL", with the counts of what
# was compared, and of the passes how many are identical and how many only within the tolerance.
#
# What must be there is what the two run manifests list under "dumps": a dump that either manifest
# lists and that is missing on one side, or on both, fails and names the folders. A dump that
# neither manifest lists and neither side holds is printed as not compared (the matrix of a run
# that stops before the solve, for example).
#
# Exit code 0 only if every manifest, layer 1 and layer 2 item passed and at least one
# dump was compared; 1 if anything failed or was missing on one side; 2 if the command line is wrong
# or a root folder does not exist, or when both roots are one and the same folder. A variant whose
# two folders are one and the same (through a link) fails. --out writes the same record as JSON.

using TIMES
using TIMES.Reference: load_dump, compare_dumps, canonical_from_dump, compare_lp, ispass
import JSON

"The layer 1 dumps, in the order GAMS writes them. `equ` exists in a stepped run only."
const CHECKPOINTS = ("input", "init", "prep", "prelv", "ppm", "coef", "equ", "presolve")

"Symbols left out of every dump, with the reason (names in upper case)."
const SKIP_EVERYWHERE = Dict("TJL_SOLVEINFO" => "the harness's own record of the run, with run times")

"Symbols left out of presolve/ of a stochastic run."
const SKIP_STAGES_PRESOLVE = Dict("DUR_MAX" => "the elapsed clock time, solve.stc L114 and L130")

"Of CONVERT's equation `e` and variable `x`, the columns that describe the LP."
const BOUND_COLUMNS = ("lower", "upper", "scale")

"How many example differences one output line shows."
const MAX_EXAMPLES = 10

# ---------------------------------------------------------------------------------------------
# Small helpers

"A number as a person writes it: 8695 and not 8695.0."
fmt(v) = v === nothing ? "absent" : (v isa AbstractFloat && isinteger(v) && abs(v) < 1e15) ? string(Int(v)) : string(v)
fmt(v::Tuple) = join(map(fmt, v), ", ")

"A value from a manifest as one line of text, the same whatever order a table's entries come in."
plain(v::AbstractDict) = "{" * join(sort!(["$k: $(plain(x))" for (k, x) in v]), ", ") * "}"
plain(v::AbstractVector) = "[" * join(map(plain, v), ", ") * "]"
plain(v) = string(v)

"The sub-folders of `dir` that hold data: not `_work`, `_logs` or hidden folders."
subfolders(dir) = isdir(dir) ? sort!([n for n in readdir(dir) if isdir(joinpath(dir, n)) && !startswith(n, "_") && !startswith(n, ".")]) : String[]

"Whether `dir` holds a dump (or a run): its manifest.json is written last, so without it the folder is not complete."
has_manifest(dir) = isfile(joinpath(dir, "manifest.json"))

"\"GAMS 54.6.1  20a39885 Oct 24, 2026   WEX-WEI ...\" -> \"54.6.1 build 20a39885\" (the platform code and the date are left out)."
function gams_build(s)
    m = match(r"^GAMS\s+(\S+)\s+(\S+)", String(s))
    return m === nothing ? String(s) : string(m.captures[1], " build ", m.captures[2])
end

"Equal at a relative tolerance, in the same way as the library: exact for infinities."
function close_enough(x, y, rtol)
    x == y && return true
    (isfinite(x) && isfinite(y)) || return false
    return abs(x - y) <= rtol * max(abs(x), abs(y))
end

"Print one result line with its examples, and keep it in the record."
function add_item!(rec, io, model, variant, name, group, verdict, word, text=""; lines=String[], skipped=String[])
    label = isempty(variant) ? model : string(model, "/", variant, " ", name)
    println(io, "== ", label, ": ", verdict, " (", word, isempty(text) ? "" : "; " * text, ")")
    foreach(l -> println(io, "       ", l), lines)
    foreach(l -> println(io, "       skipped ", l), skipped)
    push!(rec["items"], Dict{String,Any}("model" => model, "variant" => variant, "item" => name, "group" => String(group),
                                         "verdict" => verdict, "word" => word, "compared" => text,
                                         "examples" => lines, "skipped" => skipped))
    return verdict
end

"Print one information line (never part of the verdict), and keep it in the record."
function add_info!(rec, io, model, variant, text)
    println(io, "   info ", model, "/", variant, ": ", text)
    push!(rec["info"], Dict{String,Any}("model" => model, "variant" => variant, "text" => text))
    return nothing
end

# ---------------------------------------------------------------------------------------------
# The run manifests

"What a run manifest says about how the reference was made, as a list of `label => value`."
function manifest_facts(m)
    facts = Pair{String,Any}[]
    add(label, value) = value === nothing || push!(facts, label => value)
    add("model", get(m, "model", nothing))
    add("variant", get(m, "variant", nothing))
    add("harness version", get(m, "harness_version", nothing))
    times = something(get(m, "times", nothing), Dict{String,Any}())
    add("TIMES version", get(times, "version", nothing))
    add("TIMES commit", get(times, "commit", nothing))
    overrides = something(get(m, "overrides", nothing), Dict{String,Any}())
    add("overrides", join(sort!(["$k=$v" for (k, v) in overrides]), " "))
    runs = something(get(m, "runs", nothing), Dict{String,Any}())
    for tag in sort!(collect(keys(runs)))
        run = runs[tag]
        add("run $tag: return code", get(run, "returncode", nothing))
        add("run $tag: GAMS", gams_build(get(run, "gams_version", "")))
        tag == "convert" || continue
        # the size of the LP, as GAMS counted it in the CONVERT run (and in each step of a stepped run)
        info = something(get(run, "solveinfo", nothing), Dict{String,Any}())
        for (key, name) in (("numequ", "rows"), ("numvar", "columns"), ("numnz", "nonzeros"))
            add("run convert: $name", get(info, key, nothing))
        end
        for s in something(get(run, "steps", nothing), Any[])
            add("run convert, step $(fmt(s["step"])): rows, columns, nonzeros", (s["rows"], s["columns"], s["nonzeros"]))
        end
        add("run convert: steps match the solve", get(run, "steps_match_solve", nothing))
    end
    # what the harness changed in the run file (the lines it added or took out)
    patch = something(get(m, "patch", nothing), Dict{String,Any}())
    for key in sort!(collect(keys(patch)))
        add("patch $key", plain(patch[key]))
    end
    dumps = something(get(m, "dumps", nothing), Dict{String,Any}())
    for name in sort!(collect(keys(dumps)))
        # the harness writes null for a dump it could not make
        add("dump $name: symbols", dumps[name] === nothing ? "not made" : get(dumps[name], "symbols", nothing))
    end
    add("steps", get(m, "steps", nothing))
    skipped = get(m, "postsolve_skipped", nothing)
    add("postsolve skipped", skipped === nothing ? nothing : get(skipped, "reason", nothing))
    return facts
end

"The facts that differ between two run manifests, as text, and the number of facts compared."
function manifest_differences(ml, mr)
    left, right = manifest_facts(ml), manifest_facts(mr)
    dl, dr = Dict(left), Dict(right)
    labels = unique!(vcat(first.(left), first.(right)))
    diffs = String[]
    for label in labels
        a, b = get(dl, label, nothing), get(dr, label, nothing)
        isequal(a, b) || push!(diffs, string(label, ": ", fmt(a), " vs ", fmt(b)))
    end
    return diffs, length(labels)
end

"Information only: the objective and the statuses of each solver run, left against right."
function solver_lines(ml, mr)
    lines = String[]
    rl = something(get(ml, "runs", nothing), Dict{String,Any}())
    rr = something(get(mr, "runs", nothing), Dict{String,Any}())
    for tag in sort!(collect(union(keys(rl), keys(rr))))
        a = something(get(get(rl, tag, Dict()), "solveinfo", nothing), Dict{String,Any}())
        b = something(get(get(rr, tag, Dict()), "solveinfo", nothing), Dict{String,Any}())
        (haskey(a, "objval") || haskey(b, "objval")) || continue
        if !(haskey(a, "objval") && haskey(b, "objval"))
            push!(lines, "$tag: no objective on the $(haskey(a, "objval") ? "right" : "left") (return code " *
                         "$(fmt(get(get(rl, tag, Dict()), "returncode", nothing))) vs $(fmt(get(get(rr, tag, Dict()), "returncode", nothing))))")
            continue
        end
        x, y = Float64(a["objval"]), Float64(b["objval"])
        how = x == y ? "exactly equal" : close_enough(x, y, 1e-6) ? "same within 1e-6" : "DIFFERENT at 1e-6"
        push!(lines, "$tag: objective $(repr(x)) vs $(repr(y)), $how; model status $(fmt(get(a, "modelstat", nothing))) vs " *
                     "$(fmt(get(b, "modelstat", nothing))), solver status $(fmt(get(a, "solvestat", nothing))) vs $(fmt(get(b, "solvestat", nothing)))")
    end
    return lines
end

"Information only: the objective of step `k` of a stepped run in each solver run, left against right."
function step_lines(ml, mr, k)
    lines = String[]
    rl = something(get(ml, "runs", nothing), Dict{String,Any}())
    rr = something(get(mr, "runs", nothing), Dict{String,Any}())
    step(run) = (i = findfirst(s -> s["step"] == k, something(get(run, "steps", nothing), Any[])); i === nothing ? nothing : run["steps"][i])
    for tag in sort!(collect(union(keys(rl), keys(rr))))
        startswith(tag, "solve") || continue
        a, b = step(get(rl, tag, Dict())), step(get(rr, tag, Dict()))
        (a === nothing && b === nothing) && continue
        if a === nothing || b === nothing
            push!(lines, "step $k, $tag: no record on the $(a === nothing ? "left" : "right")")
            continue
        end
        # the harness reads a step's objective from the SOLVE SUMMARY of the listing, which prints 4 decimals
        x, y = Float64(a["objective"]), Float64(b["objective"])
        how = x == y ? "equal as recorded (4 decimals)" : close_enough(x, y, 1e-6) ? "same within 1e-6" : "DIFFERENT at 1e-6"
        push!(lines, "step $k, $tag: objective $(repr(x)) vs $(repr(y)), $how; model status $(fmt(a["model_status"])) vs " *
                     "$(fmt(b["model_status"])), solver status $(fmt(a["solver_status"])) vs $(fmt(b["solver_status"]))")
    end
    return lines
end

"Information only: the QA log of the pre-solve run, the same or not once the line endings are the same."
function qa_line(ldir, rdir)
    name = joinpath("raw", "tjl_presolve_qa_check.log")
    pl, pr = joinpath(ldir, name), joinpath(rdir, name)
    (isfile(pl) || isfile(pr)) || return "QA log: on neither side, not compared"
    (isfile(pl) && isfile(pr)) || return "QA log: only on the $(isfile(pl) ? "left" : "right")"
    a = split(replace(read(pl, String), "\r\n" => "\n"), '\n')
    b = split(replace(read(pr, String), "\r\n" => "\n"), '\n')
    a == b && return "QA log: the same, $(length(a)) lines (line endings aside)"
    i = something(findfirst(k -> a[k] != b[k], 1:min(length(a), length(b))), min(length(a), length(b)) + 1)
    show_line(v) = i <= length(v) ? repr(v[i]) : "(no such line)"
    return "QA log: DIFFERENT, $(length(a)) vs $(length(b)) lines, first at line $i: $(show_line(a)) vs $(show_line(b))"
end

# ---------------------------------------------------------------------------------------------
# Two dumps (layer 1, and layer 2 form (a))

"Up to `n` examples from comparison reports: the first of each differing symbol, then the rest."
function pick_examples(reports, n)
    bad = [s for r in reports for s in r.symbols if !ispass(s)]
    firsts = [string(first(s.examples)) for s in bad if !isempty(s.examples)]
    rest = [string(e) for s in bad for e in s.examples[2:end]]
    return first(vcat(firsts, rest), n)
end

"""
Compare the dump in `ldir` with the dump in `rdir`. `skip` maps the upper-case names of the
symbols to leave out to the reason. With `with_bounds`, variables and equations are compared on
lower, upper and scale (the CONVERT matrix); otherwise sets and parameters only.

Returns the verdict word (`identical`, `within <rtol>` or `DIFFERENT`), a text that says what was
compared, the example lines, and the skipped symbols.
"""
function compare_dump_pair(ldir, rdir; rtol, rtol_text, skip=SKIP_EVERYWHERE, with_bounds=false)
    L, R = load_dump(ldir), load_dump(rdir)
    # load_dump reads a labels file that is not there as "no labels": two such dumps must not look equal
    for D in (L, R)
        file = get(D.manifest, "uels", nothing)
        (file !== nothing && isfile(joinpath(D.dir, file))) || error("no labels file ($(something(file, "uels"))) in $(D.dir)")
    end
    structure = String[]      # differences that no tolerance can excuse

    # The labels, in GAMS's own order: every record order in the dump follows from it.
    if L.uels != R.uels
        n = min(length(L.uels), length(R.uels))
        i = something(findfirst(k -> L.uels[k] != R.uels[k], 1:n), n + 1)
        at(v) = i <= length(v) ? repr(v[i]) : "(none)"
        push!(structure, "labels (uels.arrow): $(length(L.uels)) vs $(length(R.uels)), first difference at position $i: $(at(L.uels)) vs $(at(R.uels))")
    end

    # Every symbol of every kind: there on both sides, with the same kind, dimension and record count.
    by_value, by_bounds, vars_equs, by_shape_only = String[], String[], String[], 0
    for name in sort!(collect(union(keys(L.symbols), keys(R.symbols))))
        haskey(skip, name) && continue
        a, b = get(L.symbols, name, nothing), get(R.symbols, name, nothing)
        if a === nothing || b === nothing
            push!(structure, "$(something(a, b).name): only on the $(a === nothing ? "right" : "left")")
            continue
        end
        # type: free or positive for a variable, eq, ge or le for an equation; domain: the sets it is declared over
        shape(s) = (s.kind, s.type, s.dimension, s.domain, s.records, s.alias_with)
        describe(s) = "$(s.kind)$(isempty(s.type) ? "" : " " * s.type), dimension $(s.dimension), $(s.records) records"
        if shape(a) != shape(b)
            push!(structure, "$(a.name): $(describe(a)) vs $(describe(b))" *
                             (a.domain == b.domain ? "" : " (domain $(join(a.domain, ",")) vs $(join(b.domain, ",")))") *
                             (a.alias_with == b.alias_with ? "" : " (alias of $(a.alias_with) vs $(b.alias_with))"))
        end
        a.kind == b.kind || continue
        if a.kind in (:set, :parameter)
            push!(by_value, name)
        elseif with_bounds && a.kind in (:variable, :equation)
            push!(by_bounds, name)
        else
            by_shape_only += 1
            a.kind in (:variable, :equation) && push!(vars_equs, name)
        end
    end

    # Two dumps with nothing in them to compare must not come out as a pass.
    isempty(structure) && isempty(by_value) && isempty(by_bounds) && error("no set or parameter to compare in $ldir and $rdir")

    # The values: exactly first, then at the tolerance.
    function reports(tol)
        out = [compare_dumps(L, R; symbols=by_value, rtol=tol, atol=0.0, check_order=true, max_examples=MAX_EXAMPLES)]
        isempty(by_bounds) || push!(out, compare_dumps(L, R; symbols=by_bounds, columns=BOUND_COLUMNS, rtol=tol, atol=0.0,
                                                       check_order=true, max_examples=MAX_EXAMPLES))
        return out
    end
    differing(reps) = [s for r in reps for s in r.symbols if !ispass(s)]
    n_differences(reps) = sum(sum(values(s.counts); init=0) for s in differing(reps); init=0)
    exact = reports(0.0)
    records = sum(s.n_left for r in exact for s in r.symbols; init=0)

    text = "$(length(by_value)) sets and parameters" * (isempty(by_bounds) ? "" : " and $(length(by_bounds)) variables and equations (lower, upper, scale)") *
           ", $records records, $(length(L.uels)) labels" *
           (by_shape_only == 0 ? "" : "; $by_shape_only other symbols on kind, type, dimension, domain and record count only")
    # Information only: the numbers that layers 1 and 2 leave out, compared exactly all the same.
    info = vcat(outside_lines(L, R, vars_equs, nothing, "levels, marginals, bounds and scales of variables and equations (not part of layer 1)"; rtol, rtol_text),
                outside_lines(L, R, by_bounds, ("level", "marginal"), "levels and marginals of the equation e and the variable x (not part of layer 2)"; rtol, rtol_text))
    skipped = ["$(name): $(skip[name])" for name in sort!(collect(keys(skip))) if haskey(L.symbols, name) || haskey(R.symbols, name)]

    if isempty(structure) && all(ispass, exact)
        return (word="identical", text=text, lines=String[], skipped=skipped, info=info)
    end
    close = reports(rtol)
    if isempty(structure) && all(ispass, close)
        bad = differing(exact)
        text = "$(n_differences(exact)) values in $(length(bad)) symbols not exactly equal; of " * text
        return (word="within $rtol_text", text=text, lines=pick_examples(exact, 3), skipped=skipped, info=info)
    end
    bad = differing(close)
    lines = first(structure, MAX_EXAMPLES)
    length(structure) > MAX_EXAMPLES && push!(lines, "... and $(length(structure) - MAX_EXAMPLES) more differences of this kind")
    if !isempty(bad)
        push!(lines, "$(length(bad)) symbols differ in their values at $rtol_text: " * join(("$(s.name) ($(join(("$k=$v" for (k, v) in sort!(collect(s.counts))), " ")))" for s in first(bad, MAX_EXAMPLES)), ", ") *
                     (length(bad) > MAX_EXAMPLES ? ", ..." : ""))
        append!(lines, pick_examples(close, MAX_EXAMPLES))
    end
    text = "$(length(structure)) differences in labels, symbols or record counts; $(n_differences(close)) differences in values in $(length(bad)) symbols; of " * text
    return (word="DIFFERENT", text=text, lines=lines, skipped=skipped, info=info)
end

"""
Information only: the symbols `names` of two dumps compared on `columns` (`nothing`: all of them),
exactly and then at `rtol`. Returns one line that says what was found, and up to 3 examples.
"""
function outside_lines(L, R, names, columns, what; rtol, rtol_text)
    isempty(names) && return String[]
    report(tol) = compare_dumps(L, R; symbols=names, columns, rtol=tol, atol=0.0, check_order=false, max_examples=3)
    n_bad(rep) = sum(sum(values(s.counts); init=0) for s in rep.symbols if !ispass(s); init=0)
    exact = report(0.0)
    records = sum(s.n_left for s in exact.symbols; init=0)
    n0 = n_bad(exact)
    n0 == 0 && return ["$what: exactly equal, $(length(names)) symbols, $records records"]
    n1 = n_bad(report(rtol))
    return vcat("$what: $n0 values NOT exactly equal, $(n1 == 0 ? "all of them within $rtol_text" : "$n1 of them beyond $rtol_text"); of $(length(names)) symbols, $records records",
                ["    " * l for l in pick_examples([exact], 3)])
end

"""
Layer 2 form (b): the two CONVERT matrices by GAMS name. Returns the verdict word, a text with the
size of the LP, and the example lines.
"""
function compare_lp_pair(lmatrix, ldict, rmatrix, rdict; rtol, rtol_text)
    a, b = canonical_from_dump(lmatrix, ldict), canonical_from_dump(rmatrix, rdict)
    size_text(lp) = "$(length(lp.rows)) rows, $(length(lp.cols)) columns, $(length(lp.coefs)) nonzeros"
    text = size_text(a) == size_text(b) ? size_text(a) : size_text(a) * " vs " * size_text(b)
    exact = compare_lp(a, b; rtol=0.0, atol=0.0, max_examples=MAX_EXAMPLES)
    ispass(exact) && return (word="identical", text=text, lines=String[])
    counts(c) = join(("$k=$v" for (k, v) in sort!(collect(c.counts)) if v > 0), " ")
    close = compare_lp(a, b; rtol=rtol, atol=0.0, max_examples=MAX_EXAMPLES)
    ispass(close) && return (word="within $rtol_text", text="not exactly equal: $(counts(exact)); " * text, lines=first(exact.examples, 3))
    return (word="DIFFERENT", text="$(counts(close)); " * text, lines=close.examples)
end

# ---------------------------------------------------------------------------------------------
# One variant of one model

"""
Run one comparison and print its line. A dump that is not on both sides fails and names each
folder it is missing from; an error while comparing fails too. `group` is `:layer1`, `:layer2` or `:later_step`; in
the last a difference gives LOOK, not FAIL.
"""
function compare_item!(compare, rec, io, model, variant, name, group, needed)
    missing_dirs = [d for d in needed if !has_manifest(d)]
    if !isempty(missing_dirs)
        return add_item!(rec, io, model, variant, name, group, "FAIL", "MISSING", "nothing compared";
                         lines=["no dump (manifest.json) in $d" for d in missing_dirs])
    end
    result = try
        compare()
    catch err
        return add_item!(rec, io, model, variant, name, group, "FAIL", "ERROR", "nothing compared"; lines=[sprint(showerror, err)])
    end
    verdict = result.word != "DIFFERENT" ? "PASS" : group == :later_step ? "LOOK" : "FAIL"
    text = verdict == "LOOK" ? "built on the optimum of the step before, not counted in the verdict; " * result.text : result.text
    add_item!(rec, io, model, variant, name, group, verdict, result.word, text;
              lines=result.lines, skipped=get(result, :skipped, String[]))
    foreach(l -> add_info!(rec, io, model, variant, "$name: $l"), get(result, :info, String[]))
    return verdict
end

"""
Layer 2 for one matrix: `prefix` is \"\" or \"steps/<k>/\". `listed(name)` says whether a run
manifest lists the dump `name`: a listed dump that is on neither side fails as missing.
"""
function compare_matrix!(rec, io, model, variant, ldir, rdir, prefix, group, listed; rtol, rtol_text)
    dirs(name) = (joinpath(ldir, split(prefix * name, '/')...), joinpath(rdir, split(prefix * name, '/')...))
    (lm, rm), (ld, rd) = dirs("matrix"), dirs("matrix_dictmap")
    wanted(name, pair) = any(has_manifest, pair) || listed(prefix * name)
    if !wanted("matrix", (lm, rm)) && !wanted("matrix_dictmap", (ld, rd))
        println(io, "   ", model, "/", variant, " ", prefix, "matrix: in neither run manifest and on neither side, not compared")
        return nothing
    end
    # compare_item! fails, and names the folders, for a dump that is not on both sides
    compare_item!(rec, io, model, variant, prefix * "matrix", group, (lm, rm)) do
        compare_dump_pair(lm, rm; rtol, rtol_text, with_bounds=true)
    end
    compare_item!(rec, io, model, variant, prefix * "matrix_dictmap", group, (ld, rd)) do
        compare_dump_pair(ld, rd; rtol, rtol_text)
    end
    # by name only when all four dumps are there: a missing one has its FAIL line already
    all(has_manifest, (lm, rm, ld, rd)) || return nothing
    compare_item!(rec, io, model, variant, prefix * "LP by name", group, (lm, rm, ld, rd)) do
        compare_lp_pair(lm, ld, rm, rd; rtol, rtol_text)
    end
    return nothing
end

"Everything for one variant of one model: the manifest, the information lines, layer 1, layer 2."
function compare_variant!(rec, io, model, variant, ldir, rdir; rtol, rtol_text)
    ml = JSON.parsefile(joinpath(ldir, "manifest.json"); dicttype=Dict{String,Any})
    mr = JSON.parsefile(joinpath(rdir, "manifest.json"); dicttype=Dict{String,Any})
    made(m) = string(get(m, "created_utc", "?"), " on ", get(something(get(m, "host", nothing), Dict()), "platform", "?"))
    add_info!(rec, io, model, variant, "left made $(made(ml)); right made $(made(mr))")

    diffs, n_facts = manifest_differences(ml, mr)
    if isempty(diffs)
        add_item!(rec, io, model, variant, "manifest", :manifest, "PASS", "same", "$n_facts facts")
    else
        add_item!(rec, io, model, variant, "manifest", :manifest, "FAIL", "DIFFERENT", "$(length(diffs)) of $n_facts facts";
                  lines=vcat(first(diffs, MAX_EXAMPLES), length(diffs) > MAX_EXAMPLES ? ["... and $(length(diffs) - MAX_EXAMPLES) more"] : String[]))
    end
    foreach(l -> add_info!(rec, io, model, variant, l), solver_lines(ml, mr))
    add_info!(rec, io, model, variant, qa_line(ldir, rdir))

    # What must be there: every dump that a run manifest lists (the harness writes null for a dump
    # it could not make, which is not a listing). A listed dump that is on neither side is a
    # failure; without this, a dump lost on both sides would be passed over.
    dumps_of(m) = something(get(m, "dumps", nothing), Dict{String,Any}())
    listed(name) = get(dumps_of(ml), name, nothing) !== nothing || get(dumps_of(mr), name, nothing) !== nothing

    # Layer 1: the checkpoint dumps.
    stages(m) = get(something(get(m, "postsolve_skipped", nothing), Dict()), "reason", nothing) == "stages"
    n_before = length(rec["items"])
    for name in CHECKPOINTS
        l, r = joinpath(ldir, name), joinpath(rdir, name)
        if !has_manifest(l) && !has_manifest(r) && !listed(name)
            # equ is there in a stepped run only; any other checkpoint is said to be absent
            name == "equ" || println(io, "   ", model, "/", variant, " ", name, ": in neither run manifest and on neither side, not compared")
            continue
        end
        skip = name == "presolve" && (stages(ml) || stages(mr)) ? merge(SKIP_EVERYWHERE, SKIP_STAGES_PRESOLVE) : SKIP_EVERYWHERE
        compare_item!(rec, io, model, variant, name, :layer1, (l, r)) do
            compare_dump_pair(l, r; rtol, rtol_text, skip)
        end
    end
    # A reference with no checkpoint dump at all has nothing to show at layer 1: that is not a pass.
    if length(rec["items"]) == n_before
        add_item!(rec, io, model, variant, "layer 1", :layer1, "FAIL", "MISSING", "nothing compared";
                  lines=["no checkpoint dump in the run manifests, in $ldir or in $rdir"])
    end

    # Layer 2: the matrix, or one matrix per step.
    compare_matrix!(rec, io, model, variant, ldir, rdir, "", :layer2, listed; rtol, rtol_text)
    on_disk(dir) = maximum((parse(Int, n) for n in subfolders(joinpath(dir, "steps")) if all(isdigit, n)); init=0)
    steps = max(Int(something(get(ml, "steps", nothing), 0)), Int(something(get(mr, "steps", nothing), 0)), on_disk(ldir), on_disk(rdir))
    for k in 1:steps
        foreach(l -> add_info!(rec, io, model, variant, l), step_lines(ml, mr, k))
        compare_matrix!(rec, io, model, variant, ldir, rdir, "steps/$k/", k == 1 ? :layer2 : :later_step, listed; rtol, rtol_text)
    end

    # What this script does not look at, so that nobody takes it as compared.
    compared = Set(vcat(collect(CHECKPOINTS), ["matrix", "matrix_dictmap"], ["steps/$k/$n" for k in 1:steps for n in ("matrix", "matrix_dictmap")]))
    others = sort!(collect(setdiff(union(keys(dumps_of(ml)), keys(dumps_of(mr))), compared)))
    isempty(others) || println(io, "   ", model, "/", variant, " not compared here (solutions, layers 3 and 4): ", join(others, ", "))
    return nothing
end

# ---------------------------------------------------------------------------------------------
# Two roots

"""
    compare_roots(left, right; models=nothing, common=false, rtol=1e-9, rtol_text="1e-9", io=stdout) -> (ok, record)

Compare the references of `models` (default: every model folder in either root; with `common`,
the ones in both) in the two root folders. Prints one line per item to `io` and returns whether
everything that counts passed, with the record that `--out` writes.
"""
function compare_roots(left, right; models=nothing, common::Bool=false, rtol::Real=1e-9, rtol_text::AbstractString="1e-9", io::IO=stdout)
    rec = Dict{String,Any}("left" => String(left), "right" => String(right), "rtol" => Float64(rtol), "atol" => 0.0,
                           "items" => Any[], "info" => Any[], "models" => String[], "not_compared_models" => String[])
    println(io, "Comparing references: left ", left, ", right ", right, " (relative tolerance ", rtol_text, ", absolute 0)")
    inl, inr = subfolders(left), subfolders(right)
    if models === nothing
        models = common ? intersect(inl, inr) : union(inl, inr)
        if common
            rec["not_compared_models"] = sort!(collect(symdiff(inl, inr)))
            only_l, only_r = setdiff(inl, inr), setdiff(inr, inl)
            isempty(only_l) || println(io, "   not compared, on the left only (", length(only_l), "): ", join(only_l, ", "))
            isempty(only_r) || println(io, "   not compared, on the right only (", length(only_r), "): ", join(only_r, ", "))
        end
    end
    rec["models"] = collect(String, models)
    n_variants = 0
    for model in models
        lmodel, rmodel = joinpath(left, model), joinpath(right, model)
        gone = [d for d in (lmodel, rmodel) if !isdir(d)]
        if !isempty(gone)
            add_item!(rec, io, model, "", "", :missing, "FAIL", "MISSING", "nothing compared"; lines=["no folder $d" for d in gone])
            continue
        end
        # reduce_off first, as in the gate scripts, then any other variant by name
        found = union(subfolders(lmodel), subfolders(rmodel))
        variants = vcat(intersect(["reduce_off", "as_run"], found), setdiff(found, ["reduce_off", "as_run"]))
        isempty(variants) && add_item!(rec, io, model, "", "", :missing, "FAIL", "MISSING", "nothing compared";
                                       lines=["no variant folder in $lmodel or $rmodel"])
        for variant in variants
            ldir, rdir = joinpath(lmodel, variant), joinpath(rmodel, variant)
            gone = vcat(["no folder $d" for d in (ldir, rdir) if !isdir(d)],
                        ["no manifest.json in $d (the reference is not complete)" for d in (ldir, rdir) if isdir(d) && !has_manifest(d)])
            if !isempty(gone)
                add_item!(rec, io, model, variant, "reference", :missing, "FAIL", "MISSING", "nothing compared"; lines=gone)
                continue
            end
            if realpath(ldir) == realpath(rdir)
                # a folder compared with itself would pass and say nothing about two references
                add_item!(rec, io, model, variant, "reference", :missing, "FAIL", "SAME FOLDER", "nothing compared";
                          lines=["left and right are one and the same folder: $(realpath(ldir))"])
                continue
            end
            n_variants += 1
            try
                compare_variant!(rec, io, model, variant, ldir, rdir; rtol, rtol_text)
            catch err
                # for example a run manifest that cannot be read: say where, and go on with the next variant
                add_item!(rec, io, model, variant, "reference", :missing, "FAIL", "ERROR", "the comparison stopped here";
                          lines=[sprint(showerror, err), "while comparing $ldir and $rdir"])
            end
        end
    end

    # The totals: what was compared, and what passed.
    # "identical" and "within the tolerance" are counted apart: both pass, but they are not the same thing.
    count_of(group, verdicts...) = count(i -> i["group"] == group && (isempty(verdicts) || i["verdict"] in verdicts), rec["items"])
    count_word(group, word) = count(i -> i["group"] == group && i["verdict"] == "PASS" && startswith(i["word"], word), rec["items"])
    totals = Dict{String,Any}("models" => length(models), "variants_compared" => n_variants)
    totals["manifest"] = Dict("compared" => count_of("manifest"), "pass" => count_of("manifest", "PASS"))
    for (key, group) in (("layer1", "layer1"), ("layer2", "layer2"), ("later_steps", "later_step"))
        totals[key] = Dict("compared" => count_of(group), "pass" => count_of(group, "PASS"),
                           "identical" => count_word(group, "identical"), "within" => count_word(group, "within"))
    end
    totals["later_steps"]["look"] = count_of("later_step", "LOOK")
    totals["missing"] = count_of("missing")
    n_fail = count(i -> i["verdict"] == "FAIL", rec["items"])
    n_dumps = totals["layer1"]["compared"] + totals["layer2"]["compared"]
    ok = n_fail == 0 && n_dumps > 0
    rec["totals"] = totals
    rec["verdict"] = ok ? "PASS" : "FAIL"
    part(name, t) = "$name $(t["pass"]) of $(t["compared"]) pass"
    words(t) = " ($(t["identical"]) identical, $(t["within"]) within $rtol_text)"
    println(io, "compare_references: ", rec["verdict"], " (", n_variants, " variants of ", length(models), " models compared; ",
            part("manifest", totals["manifest"]), "; ", part("layer 1", totals["layer1"]), words(totals["layer1"]), "; ",
            part("layer 2", totals["layer2"]), words(totals["layer2"]), "; ",
            part("later steps of stepped runs", totals["later_steps"]), words(totals["later_steps"]), ", ",
            totals["later_steps"]["look"], " to look at; ", totals["missing"], " missing or unreadable",
            n_dumps == 0 ? "; no dump was compared" : "", ")")
    return ok, rec
end

"The command line. Returns the exit code."
function main(args)
    usage = "usage: julia --project=test scripts/compare_references.jl LEFT_ROOT RIGHT_ROOT [--model NAME ...] [--common] [--rtol 1e-9] [--out record.json]"
    roots, models, rtol_text, out, common = String[], String[], "1e-9", nothing, false
    i = 1
    while i <= length(args)
        a = args[i]
        if a == "--model"
            # one or more names follow; --model with no name is a mistake, not "every model"
            n_before = length(models)
            while i < length(args) && !startswith(args[i+1], "--")
                push!(models, args[i+=1])
            end
            if length(models) == n_before
                println(stderr, "compare_references: --model needs at least one name\n", usage)
                return 2
            end
        elseif a == "--common"
            common = true
        elseif a in ("--rtol", "--out") && i < length(args)
            a == "--rtol" ? (rtol_text = args[i+=1]) : (out = args[i+=1])
        elseif startswith(a, "--")
            println(stderr, "compare_references: unknown or incomplete option ", a, "\n", usage)
            return 2
        else
            push!(roots, a)
        end
        i += 1
    end
    unique!(models)       # a model named twice is compared, and counted, once
    rtol = tryparse(Float64, rtol_text)
    if length(roots) != 2 || rtol === nothing || !isfinite(rtol) || rtol < 0 || (common && !isempty(models))
        println(stderr, "compare_references: two root folders are needed, --rtol is a finite number that is not negative, and --common goes without --model\n", usage)
        return 2
    end
    for root in roots
        if !isdir(root)
            println(stderr, "compare_references: FAIL, no such folder: ", root)
            return 2
        end
    end
    if realpath(roots[1]) == realpath(roots[2])
        println(stderr, "compare_references: FAIL, left and right are one and the same folder: ", realpath(roots[1]))
        return 2
    end
    # the folder of --out is checked now, not after the whole comparison
    if out !== nothing && !isdir(dirname(abspath(out)))
        println(stderr, "compare_references: FAIL, no such folder for --out: ", dirname(abspath(out)))
        return 2
    end
    ok, rec = compare_roots(roots[1], roots[2]; models=isempty(models) ? nothing : models, common, rtol, rtol_text)
    if out !== nothing
        open(out, "w") do f
            JSON.print(f, rec, 1)
        end
        println("record written to ", out)
    end
    return ok ? 0 : 1
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
