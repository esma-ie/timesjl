# The order check: one fingerprint of the generated LP for every public fixture, in one file.
#
# Why: two changes that each add a call in src/model/generate.jl can be merged without a conflict
# and still change the ORDER in which TIMES.jl creates the rows and columns of the LP. Layer 2
# (scripts/m11_probe.jl, test/unit/test_public_parity.jl) matches rows and columns with GAMS's by
# NAME, so it cannot see a change of order. CLAUDE.md asks for "the same rows, columns and order".
# This script makes the order visible: it stores a fingerprint (a set of SHA-256 hashes, short
# strings that change when anything they cover changes) of each fixture's LP, and checks a later
# generation against it.
#
# It translates no GAMS statement and changes nothing in src/. The fingerprint itself is that of
# scripts/p2_identity.jl (lp_record, lp_fingerprint, p2_compare: included here, not copied); read
# that file's header for what each part covers. The state hash of p2_identity.jl is left out: the
# fixtures' pre-solve dumps are committed files, so the state TIMES.jl generates from is fixed.
#
#   julia --project=test scripts/order_fingerprints.jl --write <file.json> [--only <prefix,...>]
#   julia --project=test scripts/order_fingerprints.jl --check <file.json> [--only <prefix,...>]
#
# --write  generates every entry of test/fixtures/public_fixtures.toml from its pre-solve dump and
#          writes the fingerprints to <file.json>. Nothing is written if a fixture fails. The file is
#          written under another name first and renamed at the end, so a run that is stopped half-way
#          leaves the old file as it was.
# --check  generates again and compares. Exit code 0 when every fixture is identical; 1 otherwise,
#          with each fixture and each part that differs named.
# --only   limits either form to the fixtures named (their prefixes, separated by commas). A file
#          written with --only holds those fixtures only: it is for trying things out, not for
#          committing, and --write refuses to put it in the place of the committed file.
#
# The committed file is test/fixtures/order_fingerprints.json. Only the managing session (the one
# Claude session that combines the day's verified changes into the daily pull request) writes it
# again, on the day's combined branch, after layers 2 and 3 (the matrix and the solution checks) have
# passed on the change that moved the order; a lane (an agent working on its own branch) never does.
# See CLAUDE.md, "Parallel lanes" and "Validation". The CI job "order" (.github/workflows/ci.yml)
# runs the check.
#
# --write has nothing to compare with: it accepts whatever order the source in front of it
# generates. So the file is written BEFORE a change to src/ is merged, and --check is run after each
# such merge; written after the merge, it would take that change's order as the right one unseen.
#
# The file, one line per fixture so that a diff shows which fixtures changed:
#
#   format, format_version   what this file is
#   julia                    the Julia version that wrote it. The check is only valid on that
#                            version: the order in which a Dict (Julia's lookup table) hands out
#                            its entries, and the last binary digit of a computed number (the
#                            result of exp, for one), may differ between Julia versions.
#   packages                 the JuMP and MathOptInterface versions that wrote it. These two
#                            packages hold the LP; the CI job installs these versions, and the check
#                            says so when it runs with others.
#   platform, times_version  where and from which TIMES source it was written (for the reader)
#   fixtures                 per fixture: the counts (rows, columns, nonzeros), the whole-LP hash
#                            "lp", and "parts": rows, columns, row_order, column_order, term_order,
#                            coefficients, row_bounds, column_bounds, objective

import JSON, TOML, JuMP
isdefined(@__MODULE__, :p2_fixture_model) || include(joinpath(@__DIR__, "p2_identity.jl"))

const ORDER_FORMAT = "timesjl-order-fingerprints"
const ORDER_FORMAT_VERSION = 1
const ORDER_FIXTURES = joinpath(P2_REPO, "test", "fixtures")
const ORDER_COUNTS = ("rows", "columns", "nonzeros")
# how a count is named in the list of what differs: "rows" and "columns" are also hash parts
const ORDER_COUNT_NAMES = Dict("rows" => "row count", "columns" => "column count", "nonzeros" => "term count")
const ORDER_COMMITTED = joinpath(ORDER_FIXTURES, "order_fingerprints.json")
const ORDER_REWRITE = "julia --project=test scripts/order_fingerprints.jl --write test/fixtures/order_fingerprints.json"

"The prefixes of test/fixtures/public_fixtures.toml, in the order of that file."
order_fixtures(; fixtures=ORDER_FIXTURES) =
    String[f["prefix"] for f in TOML.parsefile(joinpath(fixtures, "public_fixtures.toml"))["fixture"]]

"The versions of the packages that hold the generated LP (written to the file; a note when they differ)."
order_packages() = Dict{String,Any}("JuMP" => string(pkgversion(JuMP)), "MathOptInterface" => string(pkgversion(JuMP.MOI)))

"""
    order_store_rows(tm) -> Int

Check that the equation store of `tm` lists only rows that are in the JuMP model, and return how
many it lists. A row that generation created and then deleted from the model must leave the store
with it (`deleteeqs!`, src/model/equations.jl; its one caller is `holdfixed!`,
src/ext/vda/dynslite.jl; GAMS: dynslite.vda L114, HOLDFIXED). Before the fix of #221 d4
`holdfixed!` left such rows in the store (14 rows of EQ_ACTRMPC on demo12_tsoff_disp) and this
script took them out of its own copy before the fingerprint. Now it is an error, with the rows
named: the fingerprint is that of the LP the solver receives, and a store that lists other rows is
a fault in src/.
"""
function order_store_rows(tm)
    n, dead = 0, String[]
    for u in tm.eqs.order
        f = tm.eqs.families[u]
        n += length(f.keys)
        length(f.refs) == length(f.keys) ||
            error("the equation store's family $u has $(length(f.keys)) keys and $(length(f.refs)) references")
        for k in f.keys
            JuMP.is_valid(tm.model, f.refs[k]) || push!(dead, string(u, "(", join(k, ","), ")"))
        end
    end
    isempty(dead) ||
        error("the equation store lists $(length(dead)) rows that are not in the JuMP model (", join(first(dead, 3), ", "),
              length(dead) > 3 ? ", ..." : "", "): a row was deleted from the model and left in the store; ",
              "delete rows with deleteeqs! (src/model/equations.jl)")
    return n
end

"""
    order_fingerprint(prefix; fixtures, generate=generate!) -> Dict

Generate the LP of one public fixture from its pre-solve dump and return its counts, its whole-LP
hash and the hashes of its parts (`lp_fingerprint` of scripts/p2_identity.jl, without the state and
the per-family hashes). Stops if the equation store lists a row that is not in the model
(`order_store_rows`).
"""
function order_fingerprint(prefix; fixtures=ORDER_FIXTURES, generate=generate!)
    tm = p2_fixture_model(prefix; fixtures)
    u = untranslated_families(tm)
    isempty(u) || error("not generated, needs " * join(unique(x.family for x in u), ", "))
    stepped(tm) && error("a stepped run has one LP per step; not fingerprinted")
    generate(tm)
    order_store_rows(tm)
    fp = lp_fingerprint(lp_record(tm))
    out = Dict{String,Any}(c => fp[c] for c in ORDER_COUNTS)
    out["lp"] = fp["lp"]
    out["parts"] = Dict{String,Any}(p => fp["parts"][p] for p in P2_LP_PARTS)
    return out
end

"""
    order_compare(old, new) -> (parts, lines)

Compare the stored fingerprint of one fixture with a new one. `parts` names what differs (the keys
of "parts", then "lp", then any count as "row count", "column count" or "term count"); `lines` says
it in words, with `p2_compare`'s sentences. Both are empty when the two are identical.
"""
function order_compare(old::AbstractDict, new::AbstractDict)
    po, pn = get(old, "parts", Dict()), get(new, "parts", Dict())
    parts = String[p for p in P2_LP_PARTS if get(po, p, nothing) != get(pn, p, nothing)]
    get(old, "lp", nothing) == get(new, "lp", nothing) || push!(parts, "lp")
    append!(parts, ORDER_COUNT_NAMES[c] for c in ORDER_COUNTS if get(old, c, nothing) != get(new, c, nothing))
    isempty(parts) && return parts, String[]
    # p2_compare reads a whole p2_identity.jl fingerprint: give it the parts this file does not keep
    # (the state, the equation families) as the same empty value on both sides
    whole(x) = Dict{String,Any}("format_version" => 1, "families" => Any[],
                                "state" => Dict("sha256" => "", "symbols" => 0, "records" => 0),
                                "lp" => get(x, "lp", ""), (c => get(x, c, "?") for c in ORDER_COUNTS)...,
                                "parts" => Dict{String,Any}(p => get(get(x, "parts", Dict()), p, "(not in the file)") for p in P2_LP_PARTS))
    lines = p2_compare(whole(old), whole(new))
    for c in ORDER_COUNTS
        get(old, c, nothing) == get(new, c, nothing) ||
            push!(lines, "$(ORDER_COUNT_NAMES[c]): $(get(old, c, "no")) in the file, $(get(new, c, "no")) generated")
    end
    return parts, lines
end

"""
    order_check(file, new; names, listed=names, io=stdout) -> Vector{String}

Compare the fingerprints `new` (prefix => fingerprint, or prefix => an error message for a fixture
that could not be generated) with those of the parsed file `file`, for the fixtures `names`. Prints
one block per fixture that differs and returns the prefixes that differ. `listed` is every fixture
of public_fixtures.toml: with all of them checked, an entry of the file that is no longer listed
counts as a difference too.
"""
function order_check(file::AbstractDict, new::AbstractDict; names=sort!(collect(keys(new))), listed=names, io::IO=stdout)
    stored = get(file, "fixtures", Dict())
    bad = String[]
    for p in names
        if !haskey(stored, p)
            println(io, "== ", p, ": DIFFERENT: no fingerprint in the file (a new fixture: the file is written again)")
            push!(bad, p)
        elseif new[p] isa AbstractString
            println(io, "== ", p, ": DIFFERENT: could not be generated: ", new[p])
            push!(bad, p)
        else
            parts, lines = order_compare(stored[p], new[p])
            isempty(parts) && continue
            println(io, "== ", p, ": DIFFERENT in ", join(parts, ", "))
            foreach(l -> println(io, "     ", l), lines)
            push!(bad, p)
        end
    end
    if Set(names) == Set(listed)
        for p in sort!(collect(setdiff(keys(stored), listed)))
            println(io, "== ", p, ": DIFFERENT: in the file, but no longer in public_fixtures.toml")
            push!(bad, p)
        end
    end
    return bad
end

"""
    order_write(path, fps, names; partial=false) -> path

Write the file: the header one key per line, then one line per fixture in the order `names`. It is
written under a temporary name in the same folder and renamed to `path` at the end, so a run that
is stopped while writing leaves no half-written file at `path`.
"""
function order_write(path, fps::AbstractDict, names; partial::Bool=false)
    head = Dict{String,Any}("format" => ORDER_FORMAT, "format_version" => ORDER_FORMAT_VERSION,
                            "julia" => string(VERSION), "packages" => order_packages(),
                            "platform" => Sys.MACHINE,
                            "times_version" => string(TIMES.TIMES_GAMS_VERSION, " @ ", TIMES.TIMES_GAMS_COMMIT))
    partial && (head["partial"] = "written with --only: not every public fixture is in this file; do not commit it")
    one(x::AbstractDict, ks) = "{" * join((JSON.json(k) * ": " * (x[k] isa AbstractDict ? one(x[k], sort!(collect(keys(x[k])))) : JSON.json(x[k])) for k in ks), ", ") * "}"
    mkpath(dirname(abspath(path)))
    tmp = abspath(path) * ".writing"
    try
        open(tmp, "w") do io
            println(io, "{")
            for k in sort!(collect(keys(head)))
                println(io, " ", JSON.json(k), ": ", head[k] isa AbstractDict ? one(head[k], sort!(collect(keys(head[k])))) : JSON.json(head[k]), ",")
            end
            println(io, " \"fixtures\": {")
            for (n, p) in enumerate(names)
                # the parts in the order of P2_LP_PARTS, the order p2_identity.jl hashes them in
                fp = fps[p]
                line = "{" * join((JSON.json(c) * ": " * JSON.json(fp[c]) for c in (ORDER_COUNTS..., "lp")), ", ") *
                       ", \"parts\": " * one(fp["parts"], P2_LP_PARTS) * "}"
                println(io, "  ", JSON.json(p), ": ", line, n < length(names) ? "," : "")
            end
            println(io, " }")
            println(io, "}")
        end
        mv(tmp, path; force=true)
    finally
        rm(tmp; force=true)
    end
    return path
end

"Whether two paths name the same file (the file itself need not exist; links in its folder are followed)."
function order_same_file(a, b)
    full(p) = (d = dirname(abspath(p)); joinpath(isdir(d) ? realpath(d) : d, basename(p)))
    return full(a) == full(b)
end

"""
    order_generate(names; fixtures, io=stdout, fingerprint=order_fingerprint) -> Dict

Generate the fixtures `names` one after another and print one line each: prefix => fingerprint, or
=> the error message of a fixture that failed (the run goes on with the next one). An interrupt
(Ctrl-C) is not such a failure: it stops the run. `fingerprint` is there for the unit test.
"""
function order_generate(names; fixtures=ORDER_FIXTURES, io::IO=stdout, fingerprint=order_fingerprint)
    fps = Dict{String,Any}()
    for (n, p) in enumerate(names)
        t = @elapsed fps[p] = try
            fingerprint(p; fixtures)
        catch e
            # Ctrl-C stops the whole run; it is not one fixture that failed
            e isa InterruptException && rethrow()
            sprint(showerror, e)
        end
        fp = fps[p]
        println(io, "   ", lpad(n, ndigits(length(names))), "/", length(names), " ", p, ": ",
                fp isa AbstractString ? "FAILED: " * fp :
                string(fp["rows"], " rows, ", fp["columns"], " columns, ", fp["nonzeros"], " terms; lp ", first(fp["lp"], 16)),
                " (", round(t; digits=1), " s)")
        flush(io)
    end
    return fps
end

function order_main(args; io::IO=stdout, fixtures=ORDER_FIXTURES)
    args = collect(String, args)
    opt = Dict{String,String}()
    for o in ("--write", "--check", "--only")
        i = findfirst(==(o), args)
        i === nothing && continue
        i < length(args) || error("$o needs a value")
        opt[o] = args[i+1]
        deleteat!(args, i:i+1)
    end
    usage = "usage: order_fingerprints.jl (--write | --check) <file.json> [--only <prefix,...>]"
    isempty(args) || error("not understood: " * join(args, " ") * "\n" * usage)
    haskey(opt, "--write") != haskey(opt, "--check") || error("give one of --write <file.json> and --check <file.json>\n" * usage)
    listed = order_fixtures(; fixtures)
    allunique(listed) || error("public_fixtures.toml lists a prefix twice")
    names = listed
    if haskey(opt, "--only")
        only = filter!(!isempty, String.(strip.(split(opt["--only"], ","))))
        unknown = setdiff(only, listed)
        isempty(unknown) || error("--only: not in public_fixtures.toml: " * join(unknown, ", "))
        names = filter(in(only), listed)
    end
    isempty(names) && error("no fixture to generate: " * (isempty(listed) ? "public_fixtures.toml lists none" : "--only names none"))
    partial = length(names) < length(listed)
    if haskey(opt, "--write") && partial && order_same_file(opt["--write"], ORDER_COMMITTED)
        error("--write with --only would put a part of the fixtures in the place of the committed file " *
              "test/fixtures/order_fingerprints.json: give another file name, or leave --only out")
    end

    if haskey(opt, "--write")
        println(io, "== order fingerprints: generating ", length(names), " of ", length(listed), " public fixtures with Julia ", VERSION)
        t = @elapsed fps = order_generate(names; fixtures, io)
        failed = [p for p in names if fps[p] isa AbstractString]
        if !isempty(failed)
            println(io, "== order fingerprints: NOT written, ", length(failed), " fixtures could not be generated: ", join(failed, ", "))
            return 1
        end
        order_write(opt["--write"], fps, names; partial)
        println(io, "== order fingerprints: ", length(names), " fixtures written to ", opt["--write"], " (", round(t; digits=1), " s)",
                partial ? "; a part of the fixtures only (--only): not for committing" : "")
        return 0
    end

    file = JSON.parsefile(opt["--check"])
    get(file, "format", nothing) == ORDER_FORMAT || error("$(opt["--check"]) is not a $ORDER_FORMAT file")
    get(file, "format_version", nothing) == ORDER_FORMAT_VERSION ||
        error("$(opt["--check"]) has format version $(get(file, "format_version", "?")), this script writes $ORDER_FORMAT_VERSION: write the file again")
    println(io, "== order check: generating ", length(names), " of ", length(listed), " public fixtures with Julia ", VERSION,
            "; the file was written with Julia ", get(file, "julia", "?"))
    notes = String[]
    get(file, "julia", nothing) == string(VERSION) ||
        push!(notes, "this is Julia $VERSION, the file was written with Julia $(get(file, "julia", "?")): the check is only valid on the same Julia version")
    pk = order_packages()
    for (k, v) in get(file, "packages", Dict())
        get(pk, k, v) == v || push!(notes, "this is $k $(pk[k]), the file was written with $k $v")
    end
    foreach(l -> println(io, "   note: ", l), notes)
    t = @elapsed new = order_generate(names; fixtures, io)
    bad = order_check(file, new; names, listed, io)
    if isempty(bad)
        println(io, "== order check: all ", length(names), " fixtures IDENTICAL to ", opt["--check"],
                " (rows, columns, order, coefficients, bounds, objective; ", round(t; digits=1), " s)")
        return 0
    end
    println(io, "== order check: ", length(bad), " DIFFERENT, ", length(names) - count(in(names), bad), " of ", length(names),
            " identical (", round(t; digits=1), " s): ", join(bad, ", "))
    foreach(l -> println(io, "   note: ", l, "; that alone can change the order or the last bit of a value"), notes)
    println(io, "   How to read this: row_order, column_order and term_order alone mean the same LP in another order;")
    println(io, "   any other part means the content of the LP changed. If the change is meant and layers 2 and 3 pass,")
    println(io, "   the managing session (nobody else) writes the file again on the day's combined branch:")
    println(io, "     ", ORDER_REWRITE)
    return 1
end

if abspath(PROGRAM_FILE) == @__FILE__
    exit(order_main(ARGS))
end
