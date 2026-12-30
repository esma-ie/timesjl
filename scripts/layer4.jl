# Layer 4 (M1.6 change 2: docs/m16-plan.md, "The changes", row 2; gate criteria 1 and 2): TIMES.jl's
# report code run on GAMS's own solution, compared with GAMS's end-of-run dump and Veda files.
#
#   julia --project=test scripts/layer4.jl <ref>/<model>/<variant> [...] [--rtol 1e-6] [--atol 0]
#         [--worklist FILE] [--examples] [--check-load] [--order-proof] [--gate]
#   julia --project=test scripts/layer4.jl --veda <dir> <ref>/<model>/<variant>
#   julia --project=test scripts/layer4.jl --veda-compare <dir A> <dir B> [--rtol 1e-6]
#
# For each reference run folder (as reference/python/make_reference.py writes it, harness 0.3.10 or
# later, with `postsolve/`, `final/` and `vd/`):
# 1. load `postsolve/` as the state the reports start from (`postsolve_state`: every symbol, the
#    model status of the run that wrote it, its run file's switches); with `--check-load`, check
#    that the state holds the dump without loss (`state_roundtrip`, exact);
# 2. run the translated report code (`run_reports!`; none before change 3);
# 3. compare the state with `final/` (`layer4`, at --rtol and --atol; default 1e-6 and 0) and print
#    each symbol's status: the work list (symbols GAMS's reports change that TIMES.jl does not yet
#    write) and the mismatches (symbols it writes that differ). The work list is also computed
#    with an exact comparison, and any symbol on one list only is named;
# 4. read the run's Veda files (`vd/`: `.vd`, `.vde`, `.vds`) and count them. TIMES.jl writes no
#    Veda file before change 17; `--veda <dir>` compares the files in <dir> with `vd/`.
# `--worklist FILE` writes the work list of every run to FILE (tab-separated: run, symbol, kind,
# records in postsolve/, records in final/, differences by kind). `--examples` prints a few
# differences of each symbol of the work list.
#
# The label order (m16-q13 (b); G71) is GAMS's label table, read from the reference's
# `raw/tjl_presolve.gdx` with GAMS's GDX library (so GAMS must be on this machine: `gams` on the
# PATH or TIMESJL_GAMS_SYSDIR), then the labels it lacks in the order of their first use in
# `postsolve/`. Layer 4 fails a symbol whose records come in another order than `final/`'s, and a
# run whose `final/` has a pair of records against that label order or a label it lacks.
# `--order-proof` measures the label order against every symbol of `final/` (`order_proof`): the
# pairs of records next to each other, those against it and those with a label it lacks (exit 1),
# the labels it lacks (exit 1), those ranked from `postsolve/` rather than the table, and the
# symbols `rpt_sort!` leaves in `final/`'s order (exit 1 if one is not).
#
# `--veda-compare A B` compares the Veda files of two folders (one `.vd`, `.vde`, `.vds` each).
#
# Exit status: 1 when a state is not loaded without loss, a symbol the reports write differs from
# `final/` (its records in another order included), a record pair of `final/` is against the label
# order or a record of `final/` has a label the label order lacks, Veda files differ or `--veda` is given for a run without `vd/`; with `--gate` also when
# a work list is not empty (gate criterion 1: it is empty at the gate). Only open models: the reference folders of
# reference/suite.toml with an open licence (CLAUDE.md, "Test-model licences"); nothing of a run is
# written but symbol names and counts.

using TIMES
using TIMES: postsolve_state, run_reports!, layer4, worklist, mismatches, worklist_table, state_roundtrip_detail,
             read_veda, compare_veda, veda_table, ndiffs, order_proof
using TIMES.Reference: ispass

function parse_layer4_args(args)
    o = Dict{String,Any}("rtol" => 1e-6, "atol" => 0.0, "worklist" => nothing, "examples" => false,
                         "check_load" => false, "order_proof" => false, "gate" => false, "veda" => nothing, "veda_compare" => nothing,
                         "runs" => String[])
    i = 1
    while i <= length(args)
        a = args[i]
        if a in ("--rtol", "--atol")
            o[a[3:end]] = parse(Float64, args[i+1]); i += 1
        elseif a == "--worklist"
            o["worklist"] = args[i+1]; i += 1
        elseif a == "--veda"
            o["veda"] = args[i+1]; i += 1
        elseif a == "--veda-compare"
            o["veda_compare"] = (args[i+1], args[i+2]); i += 2
        elseif a == "--examples"
            o["examples"] = true
        elseif a == "--check-load"
            o["check_load"] = true
        elseif a == "--order-proof"
            o["order_proof"] = true
        elseif a == "--gate"
            o["gate"] = true
        elseif startswith(a, "--")
            error("unknown option $a")
        else
            push!(o["runs"], a)
        end
        i += 1
    end
    return o
end

runname(dir) = joinpath(basename(dirname(normpath(dir))), basename(normpath(dir)))

function layer4_run(dir, o, wl_io)
    ok = true
    name = runname(dir)
    println("== ", name)
    t = @elapsed st = postsolve_state(dir)
    println("   postsolve/: ", length(st.order), " symbols, ", length(st.uels), " labels; model status ",
            st.modelstat, ", solve status ", st.solvestat, ", ", length(st.switches), " switches (", round(t; digits=1), " s)")
    if o["check_load"]
        t = @elapsed (bad, zeros0, n) = state_roundtrip_detail(st, joinpath(dir, "postsolve"))
        println("   load without loss: ", isempty(bad) ? "PASS" : "FAIL", " (", n.symbols, " symbols, ", n.records,
                " records, ", n.values, " values, exact; ", round(t; digits=1), " s)")
        isempty(zeros0) || println("      scalars with a plain 0, read as absent (the same value): ", join(zeros0, ", "))
        foreach(b -> println("      ", b), first(bad, 20))
        ok &= isempty(bad)
    end
    nb = st.table + length(st.from_records)              # the order as built (`_ranked`)
    hl = [get(st.rank, h, 0) for h in TIMES.HARNESS_LABELS]
    htail = !isempty(st.from_records) && hl == collect(nb-length(hl)+1:nb)
    println("   label order: ", st.table, " labels from the label table of ", st.label_source,
            htail ? " (the harness's $(length(hl)) among them, ranked last)" : "", ", ",
            length(st.from_records), " from the records of postsolve/",
            htail ? " ranked before the harness's" : "", "; ", length(st.rank) - nb,
            " of postsolve/'s label list that no record uses, ranked after that order (a record of final/ with one fails)")
    if o["order_proof"]
        t = @elapsed p = order_proof(st, joinpath(dir, "final"))
        println("   label order against final/'s records: ", p.pairs, " pairs of records next to each other in ", p.symbols,
                " symbols, ", p.against, " against it, ", p.unranked, " with a label it lacks; ", p.late_pairs,
                " pairs with a label ranked from postsolve/ (", p.late_against, " against); rpt_sort! leaves ", p.sorted,
                " of ", p.symbols, " symbols in final/'s order (", round(t; digits=1), " s)")
        println("      labels ranked from postsolve/'s records, in order: ", join(repr.(st.from_records), " "))
        isempty(p.unsorted) || println("      not in final/'s order after rpt_sort!: ", join(first(p.unsorted, 20), ", "))
        foreach(e -> println("      ", e), p.examples)
        isempty(p.new_labels) || println("      labels of final/ the label order lacks: ", join(p.new_labels, ", "))
        ok &= p.against == 0 && p.unranked == 0 && isempty(p.new_labels) && isempty(p.unsorted)
    end
    run_reports!(st)
    println("   report steps run: ", length(TIMES.RPT_STEPS), "; symbols written: ", length(st.written))
    r = layer4(st, joinpath(dir, "final"); rtol=o["rtol"], atol=o["atol"])
    println("   ", r)
    print(join(("   " * l for l in split(chomp(worklist_table(r; examples=o["examples"])), '\n')), "\n"), "\n")
    isempty(r.new_labels) || println("   labels of final/ not in the state's label order: ", join(r.new_labels, ", "))
    exact = layer4(st, joinpath(dir, "final"); rtol=0.0, atol=0.0)
    a, b = Set(s.name for s in worklist(r)), Set(s.name for s in worklist(exact))
    println("   work list at rtol=", o["rtol"], ": ", length(a), " symbols; exact: ", length(b),
            a == b ? " (the same symbols)" : "; on one list only: " * join(sort!(collect(symdiff(a, b))), ", "))
    ok &= isempty(mismatches(r)) && TIMES.label_order_ok(r)
    o["gate"] && (ok &= isempty(worklist(r)))
    if wl_io !== nothing
        for s in worklist(r)
            println(wl_io, join((name, s.name, s.kind, s.n_post, s.n_final,
                                 join(("$k=$v" for (k, v) in sort!(collect(s.counts))), " ")), '\t'))
        end
    end
    vd = joinpath(dir, "vd")
    if isdir(vd)
        g = read_veda(vd)
        println("   vd/: ", length(g.vd), " values in ", length(unique(g.vd.attrs)), " attributes, ", length(g.vde),
                " descriptions, ", length(g.vds), " set memberships")
        if o["veda"] === nothing
            println("   Veda files of TIMES.jl: none to compare (written from change 17)")
        else
            c = compare_veda(read_veda(o["veda"]), g; rtol=o["rtol"], atol=o["atol"])
            print(join(("   " * l for l in split(chomp(veda_table(c)), '\n')), "\n"), "\n")
            ok &= ispass(c)
        end
    elseif o["veda"] !== nothing
        println("   --veda: no vd/ in this reference to compare with: FAIL")
        ok = false
    else
        println("   no vd/ in this reference")
    end
    println("   ", ok ? "OK" : "FAIL")
    return ok
end

function main(args)
    o = parse_layer4_args(args)
    if o["veda_compare"] !== nothing
        a, b = o["veda_compare"]
        c = compare_veda(a, b; rtol=o["rtol"], atol=o["atol"])
        println("== ", a, " vs ", b)
        print(veda_table(c))
        return ispass(c) ? 0 : 1
    end
    isempty(o["runs"]) && error("usage: layer4.jl <ref>/<model>/<variant> [...]; see the head of scripts/layer4.jl")
    o["veda"] !== nothing && length(o["runs"]) > 1 && error("--veda compares one run's Veda files: give one run")
    wl_io = o["worklist"] === nothing ? nothing : open(o["worklist"], "w")
    wl_io === nothing || println(wl_io, join(("run", "symbol", "kind", "postsolve", "final", "differences"), '\t'))
    ok = true
    try
        for d in o["runs"]
            ok &= layer4_run(d, o, wl_io)
        end
    finally
        wl_io === nothing || close(wl_io)
    end
    return ok ? 0 : 1
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(main(ARGS))
end
