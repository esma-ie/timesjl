# M1.5 inventory: every control variable the TIMES source reads, and how
# TIMES.jl treats it (docs/m15-plan.md, Gate, criterion 1).
#
#   julia scripts/m15_inventory.jl <TIMES source dir> [--md out.md] [--check]
#
# The TIMES source is a clone of etsap-TIMES/TIMES_model at the baseline
# commit (v4.9.8 @ 7064680); TIMESJL_TIMES_SOURCE names it when no folder is
# given. The script needs no package and runs no model.
#
# A control variable is a compile-time name of GAMS: set by the run file or by
# the source (`$SET`, `$SETGLOBAL`, `$SETLOCAL NAME value`), tested with
# `$IF SET NAME` or read as `%NAME%`. The script lists each one with the files
# and lines that set, test and read it, whether only files outside Phase 1
# read it (by file extension, below), and whether `src/` names it. It joins
# that list with the classes of scripts/m15_controls.toml:
#
#   translated  TIMES.jl does what GAMS does with it
#   refused     TIMES.jl stops with a message that names the GAMS file
#   outside     outside Phase 1 (CLAUDE.md, Phase 1 scope); refused
#   none        no effect on the model, the solve or the reports (the reason
#               is in the note)
#   internal    a macro the source sets for itself, not an option of the run
#               (text substitution the DD reader and the translated code
#               already follow); the note says where it is set
#
# A table may also carry `pending = "..."`: what of the variable is still
# refused, unchecked against GAMS or without a crafted case. `--check` fails
# while any is pending.
#
# Two classes are proposed by the script when the file gives none: `outside`
# for a name only files outside Phase 1 use, and `internal` for a name that,
# in every file that uses it, is set on an unconditional `$SET`, `$SETGLOBAL`
# or `$SETLOCAL` line above its first use, and is never tested with
# `$IF SET`. That is a reading of line order, not of control flow (`$GOTO`
# can skip a line), so each proposal is a candidate until it is confirmed
# by hand in the file.
#
# `--check` exits with 1 when a control variable has no class, a candidate
# class or something pending, when a class names a variable the source no
# longer has, or when a `translated` or `refused` variable is named nowhere
# in `src/`.
#
# Arguments `%1`..`%9` of `$BATINCLUDE` and GAMS's own `%SYSTEM.x%` and
# `%GAMS.x%` are not control variables of TIMES and are left out.

const ROOT = normpath(joinpath(@__DIR__, ".."))

# File extensions of the TIMES source by where their code belongs.
# Phase 1: the core (.mod, .gms, .def), VDA, the linear part of DSC, the
# reports, REDUCE, the alternative objectives, stepped runs, the Veda
# back end. Stochastic (.stc) is Phase 1 too (docs/m13-plan.md, changes 71-76).
const PHASE1_EXT = Set(["mod", "gms", "def", "vda", "dsc", "rpt", "red", "lin", "stp", "v3", "stc"])
# After M1.7: MACRO (.tm, .msa, .mlf), climate, ECB, IER, ETL, ABS, ANSWER.
const OUTSIDE_EXT = Set(["tm", "msa", "mlf", "cli", "ecb", "ier", "etl", "abs", "ans"])
# Files of an outside extension that belong to Phase 1: eqobjann.tm is %OBJANN%, in the M1.5 gate.
const PHASE1_FILES = Set(["eqobjann.tm"])
outside_file(f) = ext(f) in OUTSIDE_EXT && !(lowercase(f) in PHASE1_FILES)

const NAME = raw"[A-Za-z_][A-Za-z0-9_]*"
const RX_READ = Regex("%($NAME)%")
const RX_SET = Regex(raw"\$\s*(?:SET|SETGLOBAL|SETLOCAL)\s+(" * NAME * ")", "i")
const RX_SETCHAIN = Regex(raw"\b(?:SET|SETGLOBAL|SETLOCAL)\s+(" * NAME * ")", "i")
const RX_IFSET = Regex(raw"\$\s*IF[IE]?\s+(?:NOT\s+)?SET\s+(" * NAME * ")", "i")
const RX_UNCOND = Regex(raw"^\$\s*(?:SET|SETGLOBAL|SETLOCAL)\s", "i")
const RX_DROP = Regex(raw"\$\s*(?:DROP|DROPGLOBAL|DROPLOCAL)\s+(" * NAME * ")", "i")

struct Use
    file::String
    line::Int
end

mutable struct Control
    name::String
    sets::Vector{Use}     # $SET, $SETGLOBAL, $SETLOCAL (and $DROP), also behind a $IF
    usets::Vector{Use}    # the same on a line that starts with $SET...: unconditional
    tests::Vector{Use}    # $IF [NOT] SET NAME; %NAME% on a line that starts with $
    reads::Vector{Use}    # %NAME% on any other line
    ifset::Bool           # tested with $IF [NOT] SET NAME somewhere
end
Control(name) = Control(name, Use[], Use[], Use[], Use[], false)

ext(f) = lowercase(lstrip(splitext(f)[2], '.'))

"Scan the source folder; returns Dict(upper-case name => Control)."
function scan(dir)
    out = Dict{String,Control}()
    ctl(n) = get!(() -> Control(uppercase(n)), out, uppercase(n))
    for f in sort(readdir(dir))
        e = ext(f)
        (e in PHASE1_EXT || e in OUTSIDE_EXT) || continue
        path = joinpath(dir, f)
        isfile(path) || continue
        ontext = false
        for (i, raw) in enumerate(eachline(path))
            line = isvalid(raw) ? raw : String(map(c -> isvalid(c) ? c : '?', collect(raw)))
            s = lstrip(line)
            up = uppercase(s)
            if startswith(up, "\$ONTEXT")
                ontext = true
            elseif startswith(up, "\$OFFTEXT")
                ontext = false
                continue
            end
            (ontext || startswith(line, "*")) && continue
            u = Use(f, i)
            dollar = startswith(s, "\$")
            if dollar
                uncond = occursin(RX_UNCOND, s)
                for m in eachmatch(RX_SET, s)
                    push!(ctl(m[1]).sets, u)
                    uncond && push!(ctl(m[1]).usets, u)
                end
                # `$SET A x SETGLOBAL B y` on one line: the later ones have no `$`
                first = true
                for m in eachmatch(RX_SETCHAIN, s)
                    first && (first = false; continue)
                    startswith(uppercase(s[1:m.offset-1]), "\$") || continue
                    n = uppercase(m[1])
                    any(x -> x === u, ctl(n).sets) || push!(ctl(n).sets, u)
                    uncond && (any(x -> x === u, ctl(n).usets) || push!(ctl(n).usets, u))
                end
                for m in eachmatch(RX_DROP, s)
                    push!(ctl(m[1]).sets, u)
                end
                for m in eachmatch(RX_IFSET, s)
                    push!(ctl(m[1]).tests, u)
                    ctl(m[1]).ifset = true
                end
            end
            for m in eachmatch(RX_READ, line)
                n = m[1]
                push!(dollar ? ctl(n).tests : ctl(n).reads, u)
            end
        end
    end
    return out
end

"Upper-case names that appear as a string literal in src/ (\"NAME\")."
function names_in_src(srcdir)
    found = Dict{String,Vector{String}}()
    for (root, _, files) in walkdir(srcdir), f in files
        endswith(f, ".jl") || continue
        rel = replace(relpath(joinpath(root, f), ROOT), "\\" => "/")
        for m in eachmatch(Regex("\"($NAME)\""), read(joinpath(root, f), String))
            v = get!(found, uppercase(m[1]), String[])
            rel in v || push!(v, rel)
        end
        # the DD reader also follows names it meets in the source it compiles; a name in a comment
        # (`%NAME%`) is recorded as mentioned, not as read
    end
    return found
end

"A minimal reader of scripts/m15_controls.toml: `[NAME]` tables with `key = \"value\"` lines."
function read_classes(path)
    out = Dict{String,Dict{String,String}}()
    isfile(path) || return out
    cur = nothing
    for (i, line) in enumerate(eachline(path))
        s = strip(line)
        (isempty(s) || startswith(s, "#")) && continue
        if (m = match(r"^\[([A-Za-z_][A-Za-z0-9_]*)\]$", s)) !== nothing
            cur = get!(out, uppercase(m[1]), Dict{String,String}())
        elseif (m = match(r"^([a-z_]+)\s*=\s*\"(.*)\"$", s)) !== nothing && cur !== nothing
            cur[m[1]] = replace(m[2], "\\\"" => "\"")
        else
            error("$path L$i: not understood: $s")
        end
    end
    return out
end

const CLASSES = ("translated", "refused", "outside", "none", "internal")

function places(us::Vector{Use}; max=4)
    isempty(us) && return ""
    byfile = Dict{String,Vector{Int}}()
    order = String[]
    for u in us
        haskey(byfile, u.file) || push!(order, u.file)
        push!(get!(byfile, u.file, Int[]), u.line)
    end
    parts = String[]
    for f in order[1:min(end, max)]
        ls = unique(byfile[f])
        push!(parts, f * " L" * join(ls[1:min(end, 4)], ",") * (length(ls) > 4 ? ",..." : ""))
    end
    length(order) > max && push!(parts, "and $(length(order) - max) more files")
    return join(parts, "; ")
end

"""
True when, in every file that uses the name, an unconditional `\$SET` line stands above its first use,
and no file asks whether it is set: a candidate for a macro of the source (line order only).
"""
function file_macro(c::Control)
    (isempty(c.usets) || c.ifset) && return false
    firstset = Dict{String,Int}()
    for u in c.usets
        firstset[u.file] = min(get(firstset, u.file, typemax(Int)), u.line)
    end
    return all(u -> get(firstset, u.file, typemax(Int)) < u.line, vcat(c.tests, c.reads))
end

only_outside(c::Control) = all(u -> outside_file(u.file), vcat(c.sets, c.tests, c.reads))

function main(args)
    md = nothing
    check = false
    dir = get(ENV, "TIMESJL_TIMES_SOURCE", "")
    i = 1
    while i <= length(args)
        if args[i] == "--md"
            md = args[i+1]; i += 2
        elseif args[i] == "--check"
            check = true; i += 1
        else
            dir = args[i]; i += 1
        end
    end
    isfile(joinpath(dir, "maindrv.mod")) || error("no maindrv.mod in $(repr(dir)): give the TIMES source folder")
    ctls = scan(dir)
    insrc = names_in_src(joinpath(ROOT, "src"))
    classes = read_classes(joinpath(@__DIR__, "m15_controls.toml"))

    names = sort(collect(keys(ctls)))
    problems = String[]
    rows = String[]
    counts = Dict{String,Int}()
    ncand = 0
    for n in names
        c = ctls[n]
        cl = get(classes, n, nothing)
        class = cl === nothing ? (only_outside(c) ? "outside" : file_macro(c) ? "internal" : "") : get(cl, "class", "")
        auto = cl === nothing && class != ""
        if class == ""
            push!(problems, "no class: $n (set: $(places(c.sets; max=2)); tested: $(places(c.tests; max=2)); read: $(places(c.reads; max=2)))")
        elseif !(class in CLASSES)
            push!(problems, "$n: unknown class $(repr(class))")
        elseif class in ("translated", "refused") && !haskey(insrc, n)
            push!(problems, "$n is classed $class but src/ does not name it")
        end
        pend = cl === nothing ? "" : get(cl, "pending", "")
        pend == "" || push!(problems, "pending: $n ($class): $pend")
        cand = auto && class == "internal"
        cand && (ncand += 1)
        counts[class == "" ? "(no class)" : class] = get(counts, class == "" ? "(no class)" : class, 0) + 1
        note = cl !== nothing ? get(cl, "note", "") : !auto ? "" :
               class == "outside" ? "only in files outside Phase 1 (by extension); found by the script" :
               "candidate: an unconditional \$SET above its first use in each file that uses it, never tested with \$IF SET; to confirm by hand"
        shown = class == "" ? "**none yet**" : cand ? "internal (candidate)" : pend == "" ? class : class * ", **pending**: " * pend
        push!(rows, "| $n | $shown | $(places(c.sets)) | $(places(vcat(c.tests, c.reads))) | " *
                    "$(haskey(insrc, n) ? join(insrc[n][1:min(end, 3)], ", ") * (length(insrc[n]) > 3 ? ", ..." : "") : "") | $note |")
    end
    for n in sort(collect(keys(classes)))
        haskey(ctls, n) || push!(problems, "$n has a class but the source does not set, test or read it")
    end

    println("TIMES source: $dir")
    println("control variables: $(length(names))")
    for k in sort(collect(keys(counts)))
        println("  ", rpad(k, 12), counts[k])
    end
    println("  of internal, candidates not confirmed by hand: $ncand")
    if md !== nothing
        open(md, "w") do io
            println(io, "| Control variable | Class | Set in the source | Tested or read | Named in `src/` | Note |")
            println(io, "| --- | --- | --- | --- | --- | --- |")
            foreach(r -> println(io, r), rows)
        end
        println("table: $md")
    end
    if !isempty(problems)
        println("\n$(length(problems)) to settle:")
        foreach(p -> println("  ", p), problems)
    end
    check && (!isempty(problems) || ncand > 0) && exit(1)
    return nothing
end

main(ARGS)
