# Phase 2, change 0: a warm CPU profile of model generation, to choose the speed changes from
# (docs/phase2-notes.md P2-2, P2-3, P2-6). Measurement only: nothing in src/ changes.
#
#   julia -t 1 --project=test scripts/p2_profile.jl <reference dir> [--variant as_run] [--root name=path ...]
#         [--from presolve|input] [--warm-on <fixture prefix>] [--data all|used|lazy] [--top 40] [--delay 0.01]
#         [--no-identity] --out <folder> <model>
#
# --from presolve (the default) profiles generate! on GAMS's pre-solve dump. --from input (Phase 2
# lever 3, 22 Dec 2026) profiles TIMES.jl's own preprocessing and coefficients too: the warm-up and the
# profiled build run TIMES.PRESOLVE_STEPS on the input dump (scripts/p2_identity.jl p2_chain!, as
# run_model runs them) and then generate!. Each stage runs inside its own function (p2_stage_prep,
# p2_stage_coef, p2_stage_generate), so every sample's stack names its stage, and the summary splits
# the samples by stage as scripts/p2_timing.jl splits prep_s, coef_s and generate_s (prep: the steps
# after input, init, prep and prelv; coef: after ppm and coef), with each step's seconds and bytes.
# --warm-on with --from input warms up on the fixture's input dump (<prefix>_input).
#
# One process: a warm-up build that is thrown away (the model itself, or with --warm-on a public
# fixture such as demo12_off, for a model whose build takes minutes: the code only the model reaches
# is then compiled inside the profiled build, and the summary shows how many samples that was), then
# the model's data held as --data says (scripts/p2_timing.jl: all, the default, holds every set and
# parameter of the dump before the profiler starts; used, those the warm-up build read; lazy, none,
# so that reading the dump is in the profile as before 18 Dec 2026), then one build under Julia's sampling profiler (Profile, one sample every --delay seconds), generate!
# statement by statement as scripts/p2_timing.jl does it, so that the same build also gives the time,
# the bytes allocated and the rows of each statement. Written to <folder> (large; not for the
# repository):
#   <model>-<variant>.summary.txt   the totals, the statements, the top functions and lines, the shares
#   <model>-<variant>.summary.json  the same as data
#   <model>-<variant>.flat.txt      Profile.print(format=:flat), every line with 0.05% of the samples
#   <model>-<variant>.tree.txt      Profile.print(format=:tree), branches with 0.5% of the samples
#   <model>-<variant>.identity.json the fingerprint of the generated LP (scripts/p2_identity.jl), not with --no-identity
#
# How the samples are counted. A sample is one stack. "self" counts it for the innermost Julia frame
# (time inside C code, such as the garbage collector or memory allocation, goes to the Julia function
# that called it); "total" counts it once for every function (or line) on the stack. The shares
# (memory, names, string labels, ...) are of all samples, by what is on the stack; a sample can be in
# several (an allocation inside a name being built counts in both). The memory share is the allocator
# and the collector together; the seconds of collection alone are in the build's totals (@timed).

include(joinpath(@__DIR__, "p2_timing.jl"))       # generate_by_statement!, p2_model, p2_fixture_model, lp_record, lp_fingerprint
import Profile, Printf

"The stacks of the profile buffer: per sample, its frames from the innermost outwards."
function p2_samples(data, lidict)
    Profile.has_meta(data) || error("p2_profile: this Julia's profile buffer has no per-sample metadata; not read")
    out = Vector{Vector{Base.StackTraces.StackFrame}}()
    i = length(data)
    while i > 0
        # a sample ends with threadid, taskid, cpu clock, sleep state, 0, 0 (Profile.nmeta entries and two zeros)
        (data[i] == 0 && data[i-1] == 0) || error("p2_profile: unexpected profile buffer layout")
        j = i - 2 - Profile.nmeta
        k = j
        while k > 0 && data[k] != 0
            k -= 1
        end
        frames = Base.StackTraces.StackFrame[]
        for ip in view(data, k+1:j)
            append!(frames, lidict[ip])                   # innermost first, inlined callees before their caller
        end
        push!(out, frames)
        i = k
    end
    return out
end

# The stages of a build, each called through its own function so that a sample's stack names its stage
# (not inlined: the frame must stay on the stack).
@noinline p2_stage_prep(@nospecialize(f)) = f()
@noinline p2_stage_coef(@nospecialize(f)) = f()
@noinline p2_stage_generate(@nospecialize(f)) = f()
const P2_STAGES = ("prep", "coef", "generate")
const P2_STAGE_OF_FUNC = Dict("p2_stage_prep" => "prep", "p2_stage_coef" => "coef", "p2_stage_generate" => "generate")
"The stage of a step of TIMES.PRESOLVE_STEPS, by the checkpoint it runs after (as scripts/p2_timing.jl's prep_s and coef_s)."
function p2_step_stage(after)
    after in ("input", "init", "prep", "prelv") && return "prep"
    after in ("ppm", "coef") && return "coef"
    error("p2_profile: a step after checkpoint $after has no stage")
end
"The stage a sample was taken in: the outermost stage function on its stack, or \"other\"."
function p2_sample_stage(fr)
    st = "other"
    for f in fr                                            # innermost first: the last match is the outermost
        f.from_c && continue
        s = get(P2_STAGE_OF_FUNC, string(f.func), nothing)
        s === nothing || (st = s)
    end
    return st
end

p2_file(f) = replace(string(f.file), '\\' => '/')
function p2_shortfile(f)
    p = p2_file(f)
    root = replace(pkgdir(TIMES), '\\' => '/') * "/"
    startswith(lowercase(p), lowercase(root)) && return "TIMES/" * p[length(root)+1:end]
    for mark in ("/src/", "/base/", "/stdlib/")
        i = findlast(mark, p)
        i === nothing && continue
        pkg = mark == "/src/" ? basename(p[1:first(i)-1]) * "/src/" : mark[2:end]
        return pkg * p[last(i)+1:end]
    end
    return basename(p)
end
p2_func(f) = string(f.func)

"What a sample is spent on, by the frames on its stack (it can be several)."
const P2_SHARES = [
    # the collector and the allocator together (the time in collection alone is the build's "garbage collection" seconds)
    ("memory: allocation and garbage collection", f -> f.from_c && occursin(r"gc_collect|gc_mark|gc_sweep|jl_gc_|gc_alloc"i, p2_func(f))),
    ("compilation (not warm)", f -> occursin(r"typeinf|jl_compile|jl_type_infer|emit_function|_jl_compile|codegen"i, p2_func(f))),
    ("dynamic dispatch (jl_apply_generic)", f -> f.from_c && occursin("apply_generic", p2_func(f))),
    ("row and column names (colname, set_name, name strings)", f -> p2_func(f) in ("colname", "set_name") ||
        (p2_func(f) == "set" && occursin(r"Name", string(f.linfo)))),
    ("building strings (string, join, print_to_string)", f -> p2_func(f) in ("string", "join", "print_to_string", "sprint", "repr", "_string")),
    ("upper/lower case of labels", f -> p2_func(f) in ("uppercase", "lowercase", "map") && occursin("strings/", p2_file(f))),
    ("hashing (hash of strings and tuples)", f -> p2_func(f) in ("hash", "memhash", "hash_bytes", "ijl_memhash", "jl_memhash") ||
        occursin("hashing.jl", p2_file(f))),
    ("comparing strings (==, isequal, cmp)", f -> (p2_func(f) in ("==", "isequal", "cmp", "isless", "_memcmp") && occursin("strings/", p2_file(f))) ||
        p2_func(f) == "memcmp"),
    ("Dict and Set lookups (dict.jl, set.jl)", f -> occursin(r"/(dict|set|iddict)\.jl$", p2_file(f))),
    ("sorting (sort.jl; gams_sort!)", f -> occursin(r"/sort\.jl$", p2_file(f)) || p2_func(f) == "gams_sort!"),
    ("reading the dump (Arrow, read_symbol)", f -> p2_func(f) in ("read_symbol", "_read_records") || occursin("/Arrow/", p2_file(f))),
    ("JuMP/MOI: adding rows (add_constraint)", f -> p2_func(f) in ("add_constraint", "add_constraints", "gconstraint!")),
    ("JuMP/MOI: adding columns (add_variable, getvar!)", f -> p2_func(f) in ("add_variable", "getvar!")),
    ("JuMP expressions (add_to_expression!, addterm!)", f -> p2_func(f) in ("add_to_expression!", "addterm!", "_add_or_set!")),
    ("the cancellation test of gconstraint! (_all_cancel)", f -> p2_func(f) == "_all_cancel"),
    ("applying bounds (apply_bounds!)", f -> p2_func(f) == "apply_bounds!"),
]

function p2_profile_summary(samples; top=40, stages=false, stage_top=20)
    n = length(samples)
    # per stage: its samples, and its functions by self and by total time (with stages=true)
    sn = Dict{String,Int}(); sself = Dict{String,Dict{Tuple{String,String},Int}}(); stot = Dict{String,Dict{Tuple{String,String},Int}}()
    selff, totf = Dict{Tuple{String,String},Int}(), Dict{Tuple{String,String},Int}()
    selfl, totl = Dict{Tuple{String,String,Int},Int}(), Dict{Tuple{String,String,Int},Int}()
    shares = zeros(Int, length(P2_SHARES))
    gen = Dict{String,Int}()                               # samples under each generator (TIMES function called from the statement)
    seenf, seenl = Set{Tuple{String,String}}(), Set{Tuple{String,String,Int}}()
    for fr in samples
        empty!(seenf); empty!(seenl)
        first_julia = true
        for f in fr
            f.from_c && continue
            kf = (p2_func(f), p2_shortfile(f)); kl = (kf[1], kf[2], Int(f.line))
            if first_julia
                selff[kf] = get(selff, kf, 0) + 1; selfl[kl] = get(selfl, kl, 0) + 1
                first_julia = false
            end
            kf in seenf || (push!(seenf, kf); totf[kf] = get(totf, kf, 0) + 1)
            kl in seenl || (push!(seenl, kl); totl[kl] = get(totl, kl, 0) + 1)
        end
        for (i, (_, test)) in enumerate(P2_SHARES)
            any(test, fr) && (shares[i] += 1)
        end
        if stages
            sg = p2_sample_stage(fr)
            sn[sg] = get(sn, sg, 0) + 1
            ds, dt = get!(Dict{Tuple{String,String},Int}, sself, sg), get!(Dict{Tuple{String,String},Int}, stot, sg)
            for f in fr
                f.from_c && continue
                k = (p2_func(f), p2_shortfile(f))
                ds[k] = get(ds, k, 0) + 1
                break
            end
            empty!(seenf)
            for f in fr                                    # innermost first, up to the stage function
                f.from_c && continue
                haskey(P2_STAGE_OF_FUNC, p2_func(f)) && break
                k = (p2_func(f), p2_shortfile(f))
                k in seenf || (push!(seenf, k); dt[k] = get(dt, k, 0) + 1)
            end
        end
    end
    pct(c) = n == 0 ? 0.0 : round(100c / n; digits=2)
    topn(d, m=top) = first(sort!(collect(d); by=x -> (-x[2], x[1])), m)
    stagelist = Any[]
    if stages
        for sg in (P2_STAGES..., "other")
            c = get(sn, sg, 0)
            c == 0 && continue                             # a stage the build did not run (prep, coef from the pre-solve dump)
            ds, dt = get(sself, sg, Dict{Tuple{String,String},Int}()), get(stot, sg, Dict{Tuple{String,String},Int}())
            push!(stagelist, Dict{String,Any}("stage" => sg, "samples" => c, "percent" => pct(c),
                "by_function_self" => [Dict("function" => k[1], "file" => k[2], "samples" => v, "percent" => pct(v)) for (k, v) in topn(ds, stage_top)],
                "by_function_total" => [Dict("function" => k[1], "file" => k[2], "samples" => v, "percent" => pct(v)) for (k, v) in topn(dt, stage_top)]))
        end
    end
    return Dict{String,Any}(
        "stages" => stagelist,
        "samples" => n,
        "by_function_self" => [Dict("function" => k[1], "file" => k[2], "samples" => c, "percent" => pct(c), "total_percent" => pct(get(totf, k, 0))) for (k, c) in topn(selff)],
        "by_function_total" => [Dict("function" => k[1], "file" => k[2], "samples" => c, "percent" => pct(c), "self_percent" => pct(get(selff, k, 0))) for (k, c) in topn(totf)],
        "by_line_self" => [Dict("function" => k[1], "file" => k[2], "line" => k[3], "samples" => c, "percent" => pct(c), "total_percent" => pct(get(totl, k, 0))) for (k, c) in topn(selfl)],
        "by_line_total" => [Dict("function" => k[1], "file" => k[2], "line" => k[3], "samples" => c, "percent" => pct(c), "self_percent" => pct(get(selfl, k, 0))) for (k, c) in topn(totl)],
        "shares" => [Dict("what" => P2_SHARES[i][1], "samples" => shares[i], "percent" => pct(shares[i])) for i in eachindex(P2_SHARES)])
end

function p2_profile_text(io, s)
    m, t, p = s["meta"], s["build"], s["profile"]
    inp = m["from"] == "input"
    println(io, m["model"], "/", m["variant"], ": warm profile of ", inp ? "preprocessing, coefficients and model generation (TIMES.PRESOLVE_STEPS, then generate!)" :
                "model generation (generate!)", ", from the ", m["from"], " dump")
    println(io, "TIMES.jl ", m["commit"], ", Julia ", m["julia"], ", ", m["threads"], " thread, ", m["date"], "; warm-up: ", m["warm_up"])
    println(io, "one build, ", inp ? "the steps one by one, then " : "", "generate! statement by statement, under Profile (one sample every ", m["delay"], " s)")
    d = get(m, "data", "lazy")
    println(io, "data: ", d == "lazy" ? "read lazily, inside the profiled build (--data lazy)" :
                "--data $d, $(m["held"]["symbols"]) sets and parameters held before the profiler started")
    println(io)
    if inp
        Printf.@printf(io, "preprocessing   %10.2f s   (of which garbage collection %.2f s), %.2f GiB allocated\n", t["prep_s"], t["prep_gc_s"], t["prep_bytes"] / 2^30)
        Printf.@printf(io, "coefficients    %10.2f s   (of which garbage collection %.2f s), %.2f GiB allocated\n", t["coef_s"], t["coef_gc_s"], t["coef_bytes"] / 2^30)
    end
    Printf.@printf(io, "generation      %10.2f s   (of which garbage collection %.2f s)\n", t["generate_s"], t["generate_gc_s"])
    Printf.@printf(io, "allocated       %10.2f GiB (%.0f bytes per row)\n", t["generate_bytes"] / 2^30, t["generate_bytes"] / max(t["rows"], 1))
    Printf.@printf(io, "model           %10d rows, %d columns, %d terms\n", t["rows"], t["columns"], get(t, "nonzeros", 0))
    Printf.@printf(io, "samples         %10d\n\n", p["samples"])
    if !isempty(get(p, "stages", Any[]))
        println(io, "Samples by stage (share of all samples), with the stage's functions by self time and by total time")
        for sg in p["stages"]
            Printf.@printf(io, "  %-9s %6.2f%%  (%d samples)\n", sg["stage"], sg["percent"], sg["samples"])
            for (key, title) in (("by_function_self", "self"), ("by_function_total", "total"))
                println(io, "      by ", title, ":")
                for r in sg[key]
                    Printf.@printf(io, "        %6.2f%%  %-40s %s\n", r["percent"], r["function"], r["file"])
                end
            end
        end
        println(io)
    end
    if inp
        ptot = max(t["prep_s"] + t["coef_s"], 1e-9)
        println(io, "Steps of preprocessing and coefficients, slowest first (seconds, share of prep + coef, GiB allocated, stage, step)")
        for st in sort(t["steps"]; by=x -> -x["seconds"])
            Printf.@printf(io, "  %9.2f s %5.1f%% %8.2f GiB  %-5s %s\n", st["seconds"], 100 * st["seconds"] / ptot, st["bytes"] / 2^30, st["stage"], st["step"])
        end
        println(io)
    end
    println(io, "Statements of generate!, slowest first (seconds, share, GiB allocated, rows, columns created)")
    tot = max(t["generate_s"], 1e-9)
    for st in sort(t["statements"]; by=x -> -x["seconds"])
        st["seconds"] < 0.0005 * tot && st["rows"] == 0 && continue
        Printf.@printf(io, "  %9.2f s %5.1f%% %8.2f GiB %9d rows %9d cols  %s\n", st["seconds"], 100 * st["seconds"] / tot, st["bytes"] / 2^30,
                       st["rows"], st["columns"], st["statement"])
    end
    println(io, "\nWhat the samples are spent on (share of all samples; a sample can be in several)")
    for sh in p["shares"]
        Printf.@printf(io, "  %6.2f%%  %s\n", sh["percent"], sh["what"])
    end
    for (key, title, other) in (("by_function_self", "Functions by self time (innermost Julia frame)", "total_percent"),
                                ("by_function_total", "Functions by total time (anywhere on the stack)", "self_percent"),
                                ("by_line_self", "Lines by self time", "total_percent"),
                                ("by_line_total", "Lines by total time", "self_percent"))
        println(io, "\n", title, ": share, (", replace(other, "_percent" => ""), " share), function, file", occursin("line", key) ? ":line" : "")
        for r in p[key]
            Printf.@printf(io, "  %6.2f%% (%6.2f%%)  %-40s %s%s\n", r["percent"], r[other], r["function"], r["file"],
                           haskey(r, "line") ? ":" * string(r["line"]) : "")
        end
    end
end

"""
    p2_profile_build!(tm, fs, from) -> (steps, statements)

One build as the profile takes it: with `from="input"` the steps of TIMES.PRESOLVE_STEPS one by one,
each inside its stage's function (`p2_stage_prep`, `p2_stage_coef`) and timed, then the refusals of
generate! (`untranslated_families`, not in a stage), then generate! statement by statement inside
`p2_stage_generate`. The warm-up runs this same function, so that the profiled build compiles nothing new.
"""
function p2_profile_build!(tm, fs, from)
    stepped(tm) && error("p2_profile: a stepped run has one model per step")
    steps = Any[]
    if from == "input"
        p2_chain!(tm; each=(a, name, f) -> begin
            sg = p2_step_stage(a)
            r = @timed (sg == "prep" ? p2_stage_prep(f) : p2_stage_coef(f))
            push!(steps, Dict{String,Any}("after" => a, "step" => name, "stage" => sg, "seconds" => r3(r.time), "bytes" => r.bytes,
                                          "gc_seconds" => r3(r.gctime)))
        end)
    end
    u = untranslated_families(tm)
    isempty(u) || error("p2_profile: not generated, needs " * join(unique(x.family for x in u), ", "))
    st = p2_stage_generate(() -> generate_by_statement!(tm, fs))
    return steps, st
end

function p2_profile(refdir, model, outdir; variant="reduce_off", roots=Dict{String,String}(), from="presolve", warm_on=nothing, top=40, delay=0.01,
                    threads=1, identity=true, data="all")
    Threads.nthreads() == threads || error("p2_profile: Julia runs on $(Threads.nthreads()) threads; start it with `julia -t $threads`")
    data in P2_DATA || error("--data is one of $(join(P2_DATA, ", ")), not $data")
    from in ("presolve", "input") || error("--from is presolve or input, not $from")
    data == "used" && warm_on !== nothing && error("--data used takes its list from a build of the model itself; not with --warm-on")
    say(x...) = (println(x...); flush(stdout))
    make() = p2_model(refdir, model; variant, roots, from)
    used = nothing
    fs = statement_functions()
    t = @elapsed begin
        # the same build as the profiled one (p2_profile_build!), on the model itself or on the fixture
        tmw = warm_on === nothing ? make() : p2_fixture_model(warm_on; from)
        p2_hold_as!(tmw, data == "used" ? "lazy" : data)
        p2_profile_build!(tmw, fs, from)
        data == "used" && (used = p2_used(tmw))
        (identity || warm_on !== nothing) && lp_fingerprint(lp_record(tmw))
        tmw = nothing
    end
    say("== ", model, "/", variant, ": warmed up on ", warm_on === nothing ? "the model itself" : "fixture $warm_on", " in ", round(t; digits=1), " s (thrown away)")
    GC.gc(true)
    tm = make()
    held = p2_hold_as!(tm, data; used)
    GC.gc(true)
    Profile.init(n=2^27, delay=delay)
    Profile.clear()
    steps, st = Profile.@profile p2_profile_build!(tm, fs, from)
    build = Dict{String,Any}("statements" => st, "generate_s" => r3(sum(s["seconds"] for s in st)),
                             "generate_bytes" => sum(s["bytes"] for s in st), "generate_gc_s" => r3(sum(s["gc_seconds"] for s in st)),
                             "rows" => JuMP.num_constraints(tm.model; count_variable_in_set_constraints=false),
                             "columns" => JuMP.num_variables(tm.model))
    if from == "input"
        build["steps"] = steps
        for sg in ("prep", "coef")
            ss = [x for x in steps if x["stage"] == sg]
            build[sg * "_s"] = r3(sum((x["seconds"] for x in ss); init=0.0))
            build[sg * "_bytes"] = sum((x["bytes"] for x in ss); init=0)
            build[sg * "_gc_s"] = r3(sum((x["gc_seconds"] for x in ss); init=0.0))
        end
        say("== ", model, "/", variant, ": preprocessing ", build["prep_s"], " s, coefficients ", build["coef_s"], " s under the profiler")
    end
    say("== ", model, "/", variant, ": generated under the profiler in ", build["generate_s"], " s, ", round(build["generate_bytes"] / 2^30; digits=2),
        " GiB allocated, GC ", build["generate_gc_s"], " s; ", build["rows"], " rows, ", build["columns"], " columns")
    mkpath(outdir)
    base = joinpath(outdir, "$model-$variant")
    pbuf, lidict = Profile.retrieve()
    Profile.is_buffer_full() && say("== ", model, "/", variant, ": the profile buffer filled up: the last part of the build has no samples")
    samples = p2_samples(pbuf, lidict)
    prof = p2_profile_summary(samples; top, stages=true)
    prof["buffer_full"] = Profile.is_buffer_full()
    n = length(samples)
    open(base * ".flat.txt", "w") do io
        Profile.print(IOContext(io, :displaysize => (100000, 250)), pbuf, lidict; format=:flat, sortedby=:count, C=false, mincount=max(1, n ÷ 2000))
    end
    open(base * ".tree.txt", "w") do io
        Profile.print(IOContext(io, :displaysize => (100000, 400)), pbuf, lidict; format=:tree, C=false, mincount=max(1, n ÷ 200), maxdepth=60)
    end
    samples = nothing; pbuf = nothing; lidict = nothing
    Profile.clear()
    if identity
        fp = lp_fingerprint(lp_record(tm))
        build["nonzeros"] = fp["nonzeros"]
        build["lp"] = fp["lp"]
        fp["format"] = P2_FORMAT; fp["note"] = "LP only (no state): written by scripts/p2_profile.jl"
        p2_write(base * ".identity.json", fp)
    end
    red = get(get(Dict(m["name"] => m for m in TOML.parsefile(joinpath(P2_REPO, "reference", "suite.toml"))["model"]), model, Dict()), "redistribute", "?")
    s = Dict{String,Any}(
        "meta" => Dict{String,Any}("model" => model, "variant" => variant, "from" => from, "commit" => p2_commit(), "julia" => string(VERSION),
                                   "threads" => threads, "date" => string(Dates.now(Dates.UTC)), "delay" => delay, "redistribute" => red,
                                   "data" => data, "held" => held,
                                   "warm_up" => warm_on === nothing ? "one build of the model itself, thrown away" :
                                                "fixture $warm_on, from its $from dump (code only this model reaches is compiled inside the profiled build)"),
        "build" => build, "profile" => prof)
    p2_write(base * ".summary.json", s)
    open(io -> p2_profile_text(io, s), base * ".summary.txt", "w")
    say("== ", model, "/", variant, ": ", n, " samples; written ", base, ".summary.txt, .summary.json, .flat.txt, .tree.txt", identity ? ", .identity.json" : "")
    return s
end

function p2_profile_main(args)
    args = collect(args)
    opt = Dict{String,String}()
    for o in ("--variant", "--from", "--warm-on", "--top", "--delay", "--out", "--threads", "--data")
        i = findfirst(==(o), args)
        i === nothing && continue
        opt[o] = args[i+1]
        deleteat!(args, i:i+1)
    end
    identity = !("--no-identity" in args)
    filter!(!=("--no-identity"), args)
    haskey(opt, "--out") || error("usage: p2_profile.jl <reference dir> [--variant v] [--root n=p ...] [--from presolve|input] [--warm-on <fixture>] [--data all|used|lazy] [--top 40] [--delay 0.01] [--no-identity] --out <folder> <model>")
    refdir, roots, models = parse_probe_args(args)
    length(models) == 1 || error("one model per call, got $(length(models))")
    p2_profile(refdir, models[1], opt["--out"]; variant=get(opt, "--variant", "reduce_off"), roots, from=get(opt, "--from", "presolve"), warm_on=get(opt, "--warm-on", nothing),
               top=parse(Int, get(opt, "--top", "40")), delay=parse(Float64, get(opt, "--delay", "0.01")),
               threads=parse(Int, get(opt, "--threads", "1")), identity, data=get(opt, "--data", "all"))
end

if abspath(PROGRAM_FILE) == @__FILE__
    p2_profile_main(ARGS)
end
