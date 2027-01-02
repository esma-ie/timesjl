# M1.4 changes 2-4 and 2b: GAMS's compile phase for a TIMES run, the whole program.
#
# GAMS: the .run file, initsys.mod L17-187 (with units.def, maplists.def, globals.def), initmty.mod
# L19-508, main_ext.mod L1-23 and the extension declarations initmty.dsc, initmty.vda; v4.9.7. With
# `full=true` (change 2b) also maindrv.mod and every file it includes, for their declarations and
# compile-time data: GAMS compiles the whole program before it runs any of it, so the input dump
# holds every symbol TIMES declares and the data its later files give at compile time. Their
# executable statements run after the input checkpoint, in TIMES.jl's own translation, so are skipped.
# The run file and the TIMES files are read with src/dd/ddparse.jl; this file does what the GAMS
# compiler does with them, in order: the dollar-control lines ($SET, $IF, $BATINCLUDE, $KILL, $ONEPS,
# ...), the declarations (with $ONMULTI), the data statements (domain checks, $ONEPS, label order),
# and it queues the executable statements, which run when compilation ends, as GAMS runs them, by the
# hand-written Julia in `INIT_EXEC` (each cites its line). The result is what the harness's input
# dump holds (`execute_unload` just before maindrv.mod): every symbol, its records, and the labels;
# `g.trace` is the listing's Include File Summary, checked against GAMS's by scripts/m14_probe.jl.
#
# DEFINED (G35): a data statement (an empty `//` list too), a `$MACRO` name, and an assignment compiled
# before the `$IF` (gassigned!: preppm.mod L27-28, R_CUREX made DEFINED by an assignment that never
# runs, `$NO`). The variants of issue #87 (an assignment in a branch not taken, to an attribute) are
# still to be checked with GAMS. G141: `$CLEAR x`, and an OPTION statement with CLEAR=x or KILL=x compiled
# before the `$IF` (gcleared!), give DEFINED; `$KILL x` takes it away, but gives it to a set that holds no
# member (gkill!).
#
# GAMS rules followed (GAMS 54 manual: Dollar Control Options; Data Entry; Compile-Time Variables),
# and the checks that confirm each against the input/ dumps are in docs/m14-plan.md. Behaviour not
# confirmed is marked UNCONFIRMED here and refused or flagged, never guessed silently.

"A GAMS symbol as compiled: declaration, then its data."
mutable struct GSym
    name::String                      # spelling of the first declaration
    kind::Symbol                      # :set, :parameter, :scalar, :alias
    domain::Vector{String}            # domain set names ("*" = universe); empty if not written (yet)
    text::String                      # first non-blank declaration text
    order::Int                        # declaration order (the dump's symbol order)
    alias::String                     # :alias: the set it names
    dim::Int                          # -1 until a domain or a record fixes it
    hasdata::Bool
    assigned::Bool                    # DEFINED without a data statement: an assignment (G35), $CLEAR, OPTION CLEAR or KILL (G141) compiled
    members::Dict{Vector{String},String}                 # sets: member => element text
    vals::Dict{Vector{String},Tuple{Float64,Symbol}}     # parameters, scalars: value, special (:eps, ...)
end
GSym(name, kind, order) = GSym(name, kind, String[], "", order, "", -1, false, false,
    Dict{Vector{String},String}(), Dict{Vector{String},Tuple{Float64,Symbol}}())

"One include level: its file, arguments %1..%n, its \$SETLOCAL and \$SET (scoped) variables."
struct GLevel
    file::String
    args::Vector{String}
    locals::Dict{String,String}
    scoped::Dict{String,String}
end

"The state of a GAMS compilation (one TIMES run up to maindrv.mod)."
mutable struct GamsCompile
    globals::Dict{String,String}      # $SETGLOBAL (names upper case)
    stack::Vector{GLevel}
    syms::Dict{String,GSym}           # upper-case name => symbol
    nsym::Int
    labels::LabelTable
    onmulti::Bool
    onempty::Bool
    oneps::Bool
    onwarning::Bool
    warnings::Int                     # compile warnings (domain violations under $ONWARNING; G54)
    warnlog::Vector{String}
    outside::Vector{Tuple{GSym,Vector{String}}}   # records dropped for a label outside its domain set (G56)
    exec::Vector{Tuple{String,Int,String}}    # executable statements queued: file, line, text
    dirs::Vector{String}              # include search path after the including file's folder
    done::Bool                        # reached $BATINCLUDE maindrv.mod (or, with `full`, the end of the run file)
    licencelevel::Int                 # %SYSTEM.LICENSELEVEL% (run option; docs/m14-plan.md, decision 1 of #84)
    full::Bool                        # compile maindrv.mod and what it includes too (change 2b)
    later::Bool                       # past `$BATINCLUDE maindrv.mod`: executable statements are not queued
    pending::String                   # a statement of TIMES code still open at a dollar line
    pendline::Int
    pendsegs::Vector{Tuple{Int,String,Int}}   # where its lines stand: for each block, lines of `pending` before it, file, first line
    eolcom::String                    # $EOLCOM marker ("" when off)
    trace::Vector{Tuple{Int,String}}  # the files included: level, name (the listing's Include File Summary)
    macros::Set{String}               # $MACRO names (upper case): DECLARED and DEFINED hold for them (VNRET)
    refs::Set{String}                 # names compiled code refers to (G57: GDX leaves out unreferenced variables)
    gdxin::String                     # readbprice.mod: the base-price folder $GDXIN opened ("" when none; q1, 19 Nov 2026)
    errors::Int                       # compile errors not yet cleared ($LOAD without a file; ERRORFREE, $CLEARERROR)
    setby::Dict{String,Bool}          # a global's last $SETGLOBAL: true when a file of the run's own set it (src/dd/controls.jl)
    snap::Any                         # the controls kept where the run reaches maindrv.mod (ControlSnap, src/dd/controls.jl; M1.5 change 18)
end

function GamsCompile(; dirs=String[], licencelevel::Int=0, full::Bool=false)
    GamsCompile(Dict{String,String}(), GLevel[], Dict{String,GSym}(), 0, LabelTable(),
        false, false, false, false, 0, String[], Tuple{GSym,Vector{String}}[], Tuple{String,Int,String}[], String.(dirs), false, licencelevel,
        full, false, "", 0, Tuple{Int,String,Int}[], "", Tuple{Int,String}[], Set{String}(), Set{String}(), "", 0, Dict{String,Bool}(), nothing)
end

compile_error(file, line, msg) = throw(DDSyntaxError(file, line, msg))

# ---- compile-time variables ---------------------------------------------------------------------

# %name%: a local of the current level, then a scoped variable of this or an enclosing level, then a
# global (GAMS manual, "Compile-Time Variables": local, scoped and global, searched in that order; G119: a
# $SET value is read before a global of the same name, whichever line comes last)
function gvar(g::GamsCompile, name::AbstractString)
    k = uppercase(name)
    isempty(g.stack) || haskey(g.stack[end].locals, k) && return g.stack[end].locals[k]
    for l in Iterators.reverse(g.stack)
        haskey(l.scoped, k) && return l.scoped[k]
    end
    get(g.globals, k, nothing)
end
gisset(g::GamsCompile, name) = gvar(g, name) !== nothing

const G_SYSTEM = Dict("SYSTEM.TITLE" => "TIMES", "SYSTEM.INCPARENT" => "")

# what may follow a `%`: digits, a `$`, a name and its closing `%`, or a name with a dot of one of GAMS's own tables
const G_PERCENT = r"%(?:([0-9]+)|(\$)|([A-Za-z][A-Za-z0-9_]*)%|((?:system|gams|sysenv|solvelink|solprint|modelstat|solvestat|handlestatus)\.[A-Za-z0-9_.]+)%)"i

"""
    gsubst(g, s) -> String

The line `s` with its compile-time variables and arguments replaced, as GAMS does it: one pass from left to
right over the line as written, before anything else on the line is read, and what is put in is not read again
(G183; GAMS 54.6.1, compile only, 2 Jan 2027). At each `%`, the first of these that fits:

- digits: the argument of that number of the current include level, all digits taken, leading zeros allowed
  (`%12`, `%01`); empty when there is no such argument. `%0` is the file's own path. So `%3%SOLVEDA%%3`
  (rptlite.rpt L134) is `%3`, `%SOLVEDA%`, `%3`, and `%1A%` is `%1` and the text `A%`;
- `\$`: the `%` is dropped;
- a name between two `%`: its value. When the name is not set, `%NAME` stays and its closing `%` may open the
  next one: `%NOPE%A%` is `%NOPE` and the value of A;
- otherwise the `%` is text.

`%SYSTEM.TITLE%`, `%SYSTEM.INCPARENT%` and `%SYSTEM.LICENSELEVEL%` have the values TIMES.jl gives them; the other
names with a dot of GAMS's own tables (`%SYSTEM.FILESYS%`, `%gams.idir1%`, `%solvelink.AsyncGrid%`) stay as
written, whole.

# GAMS: every line with a `%`; where the order decides: rptlite.rpt L134, v4.9.8
"""
function gsubst(g::GamsCompile, s::AbstractString)
    occursin('%', s) || return String(s)
    out = IOBuffer()
    i = firstindex(s)
    while (m = match(G_PERCENT, s, i)) !== nothing
        write(out, SubString(s, i, prevind(s, m.offset)))
        i = m.offset + ncodeunits(m.match)
        if m[1] !== nothing
            k = something(tryparse(Int, m[1]), typemax(Int))
            lv = isempty(g.stack) ? nothing : g.stack[end]
            lv === nothing || write(out, k == 0 ? lv.file : k <= length(lv.args) ? lv.args[k] : "")
        elseif m[2] !== nothing
            write(out, '$')
        elseif m[3] !== nothing
            v = gvar(g, m[3])
            v === nothing ? (i -= 1; write(out, '%', m[3])) : write(out, v)
        else
            u = uppercase(m[4])
            write(out, u == "SYSTEM.LICENSELEVEL" ? string(g.licencelevel) : get(G_SYSTEM, u, m.match))
        end
    end
    write(out, SubString(s, i))
    String(take!(out))
end

# the value of $SET name value: a quoted value loses its quotes, and what follows it on the line is
# another dollar command ($SETGLOBAL RETIRE 'YES' SETGLOBAL DSCAUTO Yes, initmty.mod L454)
function gsetvalue(rest::AbstractString)
    rest = lstrip(rest)
    if !isempty(rest) && (rest[1] == '\'' || rest[1] == '"')
        q = rest[1]
        j = findnext(q, rest, 2)
        j === nothing && return (String(rest[2:end]), "")
        return (String(rest[2:prevind(rest, j)]), String(strip(rest[nextind(rest, j):end])))
    end
    (String(rstrip(rest)), "")
end

# ---- symbols and data ---------------------------------------------------------------------------

# "*", or an alias of it (ITEM, initsys.mod L33): no domain check
guniverse(g::GamsCompile, d::AbstractString) = d == "*" || (x = get(g.syms, uppercase(d), nothing); x !== nothing && x.kind === :alias && x.alias == "*")

function gsym(g::GamsCompile, name::AbstractString)
    s = get(g.syms, uppercase(name), nothing)
    s !== nothing && s.kind === :alias && return gsym(g, s.alias)
    s
end

function gdeclare!(g::GamsCompile, kind::Symbol, name::AbstractString, domain, text, file, line)
    k = uppercase(name)
    s = get(g.syms, k, nothing)
    if s === nothing
        g.nsym += 1
        s = GSym(String(name), kind, g.nsym)
        g.syms[k] = s
    else
        # $ONMULTI lets a symbol be declared again; without it GAMS stops (error 150)
        (s.kind === kind || (kind === :parameter && s.kind === :scalar) || (kind === :scalar && s.kind === :parameter)) ||
            compile_error(file, line, "$name declared again as a $(kind), it is a $(s.kind)")
    end
    if !isempty(domain)
        if isempty(s.domain)
            s.domain = [guniverse(g, d) ? (d == "*" ? "*" : g.syms[uppercase(d)].name) :
                        (x = gsym(g, d); x === nothing ? compile_error(file, line, "unknown domain set $d of $name") : x.name) for d in domain]
            s.dim = length(domain)
        else
            length(domain) == length(s.domain) || compile_error(file, line, "$name declared again with $(length(domain)) dimensions, not $(length(s.domain))")
        end
    end
    kind === :scalar && (s.dim = 0)
    # the first non-blank text is kept (ALL_TS: demo12_ts.dd none, initsys.mod L49; UNIT: initmty.dsc, not .vda)
    isempty(strip(s.text)) && !isempty(strip(text)) && (s.text = String(text))
    s
end

function galias!(g::GamsCompile, names, file, line)
    # the set is the name that exists (or *), in any position: ALIAS(LIFE,AGE), setglobs.gms L283
    ti = findfirst(n -> n == "*" || (x = get(g.syms, uppercase(n), nothing); x !== nothing && x.kind !== :alias), names)
    ti === nothing && (ti = findfirst(n -> haskey(g.syms, uppercase(n)), names))
    ti === nothing && compile_error(file, line, "ALIAS of unknown sets $(join(names, ", "))")
    target = names[ti]
    t = target == "*" ? nothing : gsym(g, target)
    for (j, n) in enumerate(names)
        j == ti && continue
        k = uppercase(n)
        haskey(g.syms, k) && (g.syms[k].kind === :alias || compile_error(file, line, "ALIAS $n: already a $(g.syms[k].kind)"))
        haskey(g.syms, k) && continue
        g.nsym += 1
        s = GSym(String(n), :alias, g.nsym)
        s.alias = target == "*" ? "*" : t.name
        s.dim = 1
        s.domain = target == "*" ? ["*"] : t.domain
        g.syms[k] = s
    end
end

# members of a 1-dimensional set, as canonical labels (for domain checks)
gmembers1(s::GSym) = Set(k[1] for k in keys(s.members) if length(k) == 1)

# Apply one data statement. Labels enter the label list in the order they are read; a record whose
# label is outside a domain set is dropped with a warning under $ONWARNING (GAMS error 170 as a
# warning), and is an error without it (G32). The domain sets are taken as they stand at this point.
# GAMS itself keeps such a record until TIMES filters the data (setglobs.gms L13-24); the cases
# where that differs from dropping it here stop the run: gdomain_filter! (G56).
# A key given twice in one data statement is GAMS error 172 ("Element is redefined"), with or
# without $ONMULTI, also through SET.name and for a record outside its domain; a zero that is not
# stored (no $ONEPS) does not count (G59; GAMS experiments, 14 Nov 2026).
function gdata!(g::GamsCompile, s::GSym, recs::Vector{DDRecord}, file, line)
    s.hasdata && !g.onmulti && !isempty(recs) && compile_error(file, line, "data for $(s.name) given twice without \$ONMULTI")
    s.hasdata = true
    doms = [guniverse(g, d) ? nothing : gmembers1(gsym(g, d)) for d in s.domain]
    seen = Set{Vector{String}}()        # the keys this statement has given a record
    for r in recs
        if r.special === :setref
            src = gsym(g, r.labels[1])
            src === nothing && compile_error(file, r.line, "SET.$(r.labels[1]): unknown set")
            for (k, t) in sort!(collect(src.members); by=x -> [labelpos(g.labels, l) for l in x[1]])
                gput!(g, s, k, t, (NaN, :none), doms, seen, file, r.line)
            end
            continue
        end
        if any(l -> startswith(l, SETREF_TAG), r.labels)
            # (SET.name) in a key: one record for each member of that 1-dimensional set, in label order
            i = findfirst(l -> startswith(l, SETREF_TAG), r.labels)
            name = r.labels[i][length(SETREF_TAG)+1:end]
            src = gsym(g, name)
            src === nothing && compile_error(file, r.line, "SET.$name: unknown set")
            for m in sort!(collect(gmembers1(src)); by=l -> labelpos(g.labels, l))
                labs = copy(r.labels); labs[i] = m
                any(l -> startswith(l, SETREF_TAG), labs) && compile_error(file, r.line, "two SET.name in one record key")
                key = [intern!(g.labels, l) for l in labs]
                gput!(g, s, key, r.text, (r.value, r.special), doms, seen, file, r.line)
            end
            continue
        end
        key = [intern!(g.labels, l) for l in r.labels]
        gput!(g, s, key, r.text, (r.value, r.special), doms, seen, file, r.line)
    end
end

function gput!(g::GamsCompile, s::GSym, key::Vector{String}, text, val, doms, seen, file, line)
    if s.dim < 0
        s.dim = length(key)
    elseif length(key) != s.dim
        compile_error(file, line, "$(s.name) has $(s.dim) dimensions, a record has $(length(key))")
    end
    # a zero of a parameter is not a record without $ONEPS (a scalar's zero is)
    nozero = s.kind !== :set && val[2] === :none && val[1] == 0.0 && !isempty(key) && !g.oneps
    if !nozero
        key in seen && compile_error(file, line, "$(s.name) $(join(key, '.')): given twice in one data statement (GAMS error 172, element is redefined)")
        push!(seen, key)
    end
    # GAMS marks every label outside its domain set ($170) and counts one warning for each, so a
    # record with two such labels counts two warnings and is dropped once (TIMES-NZ: 84 records,
    # 88 warnings; G56)
    bad = 0
    for (i, d) in enumerate(doms)
        d === nothing && continue
        key[i] in d && continue
        g.onwarning || compile_error(file, line, "domain violation for $(s.name): $(join(key, '.'))")
        g.warnings += 1
        push!(g.warnlog, "$file:$line: domain violation for $(s.name): $(join(key, '.')) (position $i)")
        bad += 1
    end
    if bad > 0
        push!(g.outside, (s, copy(key)))
        return
    end
    if s.kind === :set
        # a member given again takes its new text (OTNYC COM_DESC: base.dd, then techelc.dd, whose text
        # GAMS keeps); a blank new text keeps the old one (UNCONFIRMED: no suite model shows that case)
        old = get(s.members, key, nothing)
        s.members[key] = old === nothing || !isempty(strip(text)) ? String(text) : old
    else
        v, sp = val
        if sp === :none && v == 0.0 && isempty(key)
            # a scalar's 0 stays 0 under $ONEPS (ACL, ERRLEV, ... in the input dumps)
            s.vals[key] = (0.0, :none)
        elseif sp === :none && v == 0.0
            # a zero in data: EPS under $ONEPS; otherwise not stored, and it removes the value an
            # earlier data statement gave ($ONMULTI) but not one given earlier in this statement
            # (G59; GAMS experiment, 14 Nov 2026)
            g.oneps ? (s.vals[key] = (0.0, :eps)) : (key in seen || delete!(s.vals, key))
        else
            s.vals[key] = (v, sp)
        end
    end
end

# ---- statements ---------------------------------------------------------------------------------

# GAMS: setglobs.gms L13-24 (the first file maindrv.mod includes, L23) with gdxfilter.gms L4-19, v4.9.7.
# Under $ONWARNING GAMS keeps a record with a label outside its domain set in memory. TIMES
# removes those records before any of its code runs: with %DATAGDX% YES and compile warnings it
# unloads all data to _dd_.gdx and loads it again filtered (`$onFiltered`, `$LOADR`), and the
# filter checks each record against the domain sets as GAMS holds them then. The reader drops the
# record where it is read (gput!), which gives the same data (the TIMES-NZ input dumps: 84
# records) except in three cases. None is translated; each stops the run here, where maindrv.mod
# starts, and no suite model has one (GAMS experiments, 14 Nov 2026: small programs, and demo12
# with such records, displayed before maindrv.mod runs):
#  1. no filter runs (%DATAGDX% is not YES): GAMS keeps the records;
#  2. the record is of a one-dimensional set or parameter: GAMS keeps it, and TIMES's code runs
#     with it, because the filter loads no scalar and no one-dimensional symbol again
#     (gdxfilter.gms L11: sed deletes their `$LOAD` lines). A member kept this way also counts for
#     the data that follows: a region outside ALL_REG stays in REG, and its records in other
#     parameters get no warning and stay. GAMS's dumps do not show such a record: an
#     `execute_unload` of all symbols leaves out the records outside their domains;
#  3. every label of the record is in its domain set by now (the member was given later, under
#     $ONMULTI): the filter keeps the record.
# %G2X6% (L24) is YES on every GAMS from 23.6 (initmty.mod L22).
function gdomain_filter!(g::GamsCompile, file, line)
    isempty(g.outside) && return nothing
    n, first1 = length(g.outside), g.warnlog[1]
    # setglobs.gms L13, `$IF NOT %DATAGDX%==YES` without quotes: capitals alone, blanks dropped (G119)
    gif_equal(something(gvar(g, "DATAGDX"), "%DATAGDX%"), "YES") || throw(UnportedError(
        "$n records with a label outside its domain set, without \$SET DATAGDX YES: GAMS keeps them " *
        "(setglobs.gms L13: no GDX filter). First: $first1"))
    for (s, key) in g.outside
        s.dim == 1 && throw(UnportedError(
            "$(s.name) $(key[1]): a label outside its domain set in a one-dimensional symbol: GAMS keeps " *
            "the record, because TIMES's GDX filter loads no one-dimensional symbol again (gdxfilter.gms L11)"))
        doms = [guniverse(g, d) ? nothing : gmembers1(gsym(g, d)) for d in s.domain]
        all(i -> doms[i] === nothing || key[i] in doms[i], eachindex(doms)) && throw(UnportedError(
            "$(s.name) $(join(key, '.')): a label outside its domain set where the record is given, and " *
            "in the set by the end of the data: GAMS keeps the record (gdxfilter.gms L12-16)"))
    end
    return nothing
end

# One block of lines, already substituted, from line `firstline` of `file`. An error names the file and the line the
# text stands on, also where the statement began in another file or before a dollar line (`g.pendsegs`).
function gstatements!(g::GamsCompile, text::AbstractString, file, firstline; source::Bool, final::Bool=false)
    segs = [(0, String(file), Int(firstline))]
    # TIMES code: a statement still open at the end (it goes on after a dollar line) waits in g.pending
    if source && !isempty(g.pending)
        segs = [g.pendsegs; (count('\n', g.pending), String(file), Int(firstline))]
        text = g.pending * text
        firstline = g.pendline
        g.pending = ""
    end
    try
        gstatements1!(g, text, file, firstline; source, final)
    catch e
        e isa DDSyntaxError || rethrow()
        o = e.line - firstline
        k = findlast(x -> x[1] <= o, segs)
        k === nothing && rethrow()
        throw(DDSyntaxError(segs[k][2], segs[k][3] + o - segs[k][1], e.msg))
    end
    if !isempty(g.pending) && source
        o = g.pendline - firstline            # the lines before the open statement are done
        k = something(findlast(x -> x[1] <= o, segs), 1)
        g.pendsegs = [(0, segs[k][2], segs[k][3] + o - segs[k][1]); [(a - o, f, l) for (a, f, l) in segs[k+1:end]]]
    end
    nothing
end

function gstatements1!(g::GamsCompile, text::AbstractString, file, firstline; source::Bool, final::Bool)
    rest = source && !final ? Ref(("", 0)) : nothing
    items = parse_dd(text; file, source, firstline, rest)
    if source && !isempty(first(rest[]))
        g.pending, g.pendline = rest[]
    end
    for it in items
        if it isa DDSymbol && it.kind === :set && guniverse(g, it.name)
            # data for an alias of the universe (SET ITEM / "%FIXBOH%", ... /, initmty.mod L440;
            # SET ITEM / OBJ /, initmty.vda L72): the labels enter the label list, nothing else
            for r in it.records, l in r.labels
                intern!(g.labels, l)
            end
        elseif it isa DDSymbol
            s = gdeclare!(g, it.kind, it.name, it.domain, it.text, it.file, it.line)
            it.hasdata && gdata!(g, s, it.records, it.file, it.line)
        elseif it isa DDAlias
            galias!(g, it.names, it.file, it.line)
        elseif it isa DDOther
            # a MODEL statement does not count as naming its equations (G57)
            it.keyword in ("MODEL", "MODELS") || gnoterefs!(g, it.text)
            # an assignment makes its symbol DEFINED for a later $IF DEFINED, whether or not it would
            # change anything when run (G35; preppm.mod L27 `R_CUREX(R,CURR,CUR)$NO=0`, tested at L28)
            it.keyword == "EXEC" && gassigned!(g, it.text)
            # executable statements before maindrv.mod run after compilation (INIT_EXEC); those after it
            # run after the input checkpoint, in TIMES.jl's own translation (M1.1-M1.3), so are skipped
            it.keyword == "EXEC" && !g.later && push!(g.exec, (basename(it.file), it.line, it.text))
            # OPTION CLEAR=x and KILL=x make x DEFINED from here on, also inside an IF or a LOOP (G141). What they
            # do to the data, when the program runs, is not followed; other OPTION, MODEL, FILE statements do not
            # change data
            it.keyword == "EXEC" ? gcleared!(g, it.text) :
                uppercase(it.keyword) in ("OPTION", "OPTIONS") && gcleared!(g, "OPTION\n" * it.text)
        else
            compile_error(it.file, it.line, "a dollar line inside a statement block")   # not reached
        end
    end
end

# ---- files and dollar lines ---------------------------------------------------------------------

function gfind(g::GamsCompile, name::AbstractString, from::AbstractString)
    # a file named without an extension is looked for as `name.gms` (GAMS's default; setglobs, maindrv.mod L23)
    names = isempty(splitext(name)[2]) ? [name * ".gms", name] : [name]
    for d in [dirname(from); g.dirs], n in names
        p = joinpath(d, n)
        isfile(p) && return p
    end
    # GAMS on Windows, where the references run, finds a file whatever the case of its name; so does
    # the reader on any system, so a run file written on Windows compiles on Linux (M1.4 change 2c)
    for d in [dirname(from); g.dirs], n in names
        dir = joinpath(d, dirname(n))
        isdir(dir) || continue
        m = findfirst(f -> lowercase(f) == lowercase(basename(n)), readdir(dir))
        m === nothing || return joinpath(dir, readdir(dir)[m])
    end
    nothing
end

"""
    gams_compile!(g, runfile) -> g

Compile a TIMES run file as GAMS does, up to `\$BATINCLUDE maindrv.mod`, then run the queued
executable statements. `g.dirs` must hold the TIMES source folder (GAMS's `idir`).
"""
function gams_compile!(g::GamsCompile, runfile::AbstractString)
    ginclude!(g, runfile, String[])
    g.full ? (g.done = true) : (g.done || compile_error(runfile, 0, "the run file does not reach \$BATINCLUDE maindrv.mod"))
    # a declaration still open at the end of the program is complete (no ';' needed before the end)
    isempty(strip(g.pending)) || gstatements!(g, "", runfile, g.pendline; source=true, final=true)
    run_exec!(g)
    g
end

"""
A source or DD file's text. GAMS reads bytes; a byte that is not part of valid UTF-8 becomes the four
characters `\\xNN` (lower-case hex), as the label stands in the dumps the harness writes (rptlite.rpt
L53 `SET PASTCV / '0','¤' /` with the Latin-1 byte 0xA4 is the label `\\xa4` in GAMS's input dump of
a SENSIS run).
"""
function gread(path::AbstractString)
    s = read(path, String)
    isvalid(s) && return s
    io = IOBuffer()
    for c in s
        if isvalid(c)
            print(io, c)
        else
            foreach(b -> print(io, "\\x", string(b; base=16, pad=2)), codeunits(string(c)))
        end
    end
    String(take!(io))
end

function ginclude!(g::GamsCompile, path::AbstractString, args::Vector{String})
    push!(g.stack, GLevel(String(path), args, Dict{String,String}(), Dict{String,String}()))
    push!(g.trace, (length(g.stack) - 1, basename(path)))
    eolcom = g.eolcom                 # $EOLCOM holds for the file that sets it and what it includes
    lines = split(gread(path), '\n')
    i = 1
    n = length(lines)
    block = IOBuffer()
    bstart = 1
    mcont = 0                         # the line that continues a `$MACRO` ending with `\` (eqlducs.vda L60-61 SPRSV, ABS)
    flush!() = begin
        t = String(take!(block))
        # after maindrv.mod the run file is TIMES code too (the harness's TJL_SOLVEINFO statements)
        isempty(strip(t)) || gstatements!(g, t, path, bstart; source=gsource(path) || g.later)
    end
    while i <= n && !g.done
        # the end-of-line comment goes from the line as written, also on a dollar line, and then the line is
        # substituted, once (G183). One that starts with %1 (err_stat.mod L52) may become a dollar line by it
        l = gsubst(g, isempty(g.eolcom) ? lines[i] : gstripeol(lines[i], g.eolcom))
        if startswith(l, '$')
            flush!()
            # options without arguments may share a line ($ onlisting ontext, initsys.mod L5);
            # $ONTEXT starts a comment block that ends at $OFFTEXT
            rest = String(rstrip(l[2:end], '\r'))
            ontext = false
            while (m = match(r"^\s*(\w+)\s*(.*)$"s, rest)) !== nothing && uppercase(m[1]) in G_NOARG
                u = uppercase(m[1])
                u == "ONTEXT" ? (ontext = true) : gdollar!(g, u, path, i)
                rest = m[2]
            end
            if ontext
                i += 1
                while i <= n && !occursin(r"^\$\s*offtext"i, lines[i])
                    i += 1
                end
                i += 1
                bstart = i
                continue
            end
            jump = gdollar!(g, rest, path, i)
            jump === :exit && break       # $EXIT: the rest of this file is not read
            occursin(r"^\s*macro\b.*\\\s*$"i, rest) && (mcont = i + 1)
            if jump isa Tuple && i == mcont
                # code from a $IF line that continues a macro: part of the macro's body, not a statement
                gnoterefs!(g, jump[2])
                i += 1
                bstart = i
                continue
            end
            if jump isa Tuple
                # code from a $IF line: the start of the next block
                i += 1
                bstart = i - 1
                write(block, jump[2], '\n')
                continue
            end
            if jump === :skipnext
                i += 2
                bstart = i
                continue
            end
            if jump !== nothing
                # $GOTO: to the first line from the top that is `$LABEL name`, the name substituted
                # (`$LABEL %P1%`, solsysd.v3 L12); that line is read next, so the dollar commands after
                # the name run (`$LABEL SYSUC SHIFT`, L8). G63.
                function isl(x)
                    m = match(r"^\$\s*label\s+(\S+)"i, rstrip(x, '\r'))
                    m !== nothing && uppercase(gsubst(g, m[1])) == uppercase(jump)
                end
                j = something(findfirst(isl, lines), 0)
                j == 0 && compile_error(path, i, "\$GOTO $jump: no \$LABEL")
                i = j
                bstart = i
                continue
            end
            i += 1
            bstart = i
        else
            write(block, l, '\n')
            i += 1
        end
    end
    g.done || flush!()
    pop!(g.stack)
    g.eolcom = eolcom
end

# a code line without its end-of-line comment ($EOLCOM marker outside quotes)
function gstripeol(l::AbstractString, m::AbstractString)
    occursin(m, l) || return l
    q = '\0'
    i = firstindex(l)
    while i <= lastindex(l)
        c = l[i]
        if q != '\0'
            c == q && (q = '\0')
        elseif c == '\'' || c == '"'
            q = c
        elseif startswith(SubString(l, i), m)
            return l[firstindex(l):prevind(l, i)]
        end
        i = nextind(l, i)
    end
    l
end

# TIMES's own files are read in source mode; the model's DD files in DD mode
gsource(path) = !(lowercase(splitext(path)[2]) in (".dd", ".run"))

# One dollar line (without the '$', switches substituted). Returns a label name for $GOTO, else nothing.
function gdollar!(g::GamsCompile, s::AbstractString, file, line)
    s = strip(s)
    isempty(s) && return nothing
    m = match(r"^(\S+)\s*(.*)$"s, s)
    cmd, rest = uppercase(m[1]), m[2]
    if cmd in ("SET", "SETGLOBAL", "SETLOCAL")
        nm = match(r"^(\S+)\s*(.*)$"s, rest)
        nm === nothing && compile_error(file, line, "\$$cmd without a name")
        v, more = gsetvalue(nm[2])
        k = uppercase(nm[1])
        gcontrol_set!(g, cmd, k, file, line)      # src/dd/controls.jl: #223 d3; who set each global
        target = cmd == "SETGLOBAL" ? g.globals : cmd == "SETLOCAL" ? g.stack[end].locals : g.stack[end].scoped
        target[k] = v
        # a name set in several scopes keeps a value in each, and `gvar` takes the local, then the scoped,
        # then the global one; $SETGLOBAL clears neither of the others (discrepancies G62: STAGES under SENSIS,
        # initmty.mod L435, initmty.stc L10, maindrv.mod L34)
        isempty(more) || return gdollar!(g, more, file, line)
    elseif cmd in ("DROP", "DROPGLOBAL", "DROPLOCAL")
        # M1.5 change 18 (G120): $DROP name takes away the scoped value ($SET) of the file that holds the line,
        # and no other: not the scoped value of a file that includes this one (in an included file the
        # including file's $SET stays, for this file too), not a local and not a global. Where this file's own
        # value goes, what was behind it shows again (an including file's $SET, else the global).
        # $DROPGLOBAL takes away the global; $DROPLOCAL the local of this file (readbprice.mod L16). A name
        # that is not set there is left as it is. Run in GAMS 54.6.1 on 31 Dec 2026 (G120).
        nm = match(r"^(\S+)\s*(.*)$"s, rest)
        nm === nothing && compile_error(file, line, "\$$cmd without a name")
        k = uppercase(nm[1])
        gcontrol_drop!(g, cmd, k, file, line)     # src/dd/controls.jl
        if cmd == "DROPGLOBAL"
            delete!(g.globals, k)
            delete!(g.setby, k)
        elseif cmd == "DROPLOCAL"
            delete!(g.stack[end].locals, k)
        else
            delete!(g.stack[end].scoped, k)
        end
        isempty(strip(nm[2])) || return gdollar!(g, nm[2], file, line)
    elseif cmd in ("IF", "IFI")
        ok, tail = gcondition(g, rest, cmd == "IFI", file, line)
        return gtail!(g, ok, tail, file, line)
    elseif cmd == "IFE"
        ok, tail = gife(g, rest, file, line)
        return gtail!(g, ok, tail, file, line)
    elseif cmd in ("BATINCLUDE", "INCLUDE")
        parts = gargs(rest)
        isempty(parts) && compile_error(file, line, "\$$cmd without a file")
        f = parts[1]
        gcontrol_include!(g, parts, file, line)   # src/dd/controls.jl: the run options refused (#223 d1, d2, d4)
        if lowercase(basename(f)) == "maindrv.mod"
            gdomain_filter!(g, file, line)      # setglobs.gms L13-24 (maindrv.mod L23)
            if !g.full
                # stop here; a declaration still open before maindrv.mod is complete
                isempty(strip(g.pending)) || gstatements!(g, "", file, g.pendline; source=true, final=true)
                g.done = true
                return nothing
            end
            g.later = true
        end
        lowercase(basename(f)) == "main_ext.mod" && return (main_ext!(g, parts[2:end], file, line); nothing)
        if lowercase(splitext(basename(f))[1]) == "gdxfilter" && !isempty(parts) && length(parts) >= 2 && uppercase(parts[2]) == "MAIN"
            # setglobs.gms L13 (%DATAGDX% YES and compile warnings): gdxfilter.gms MAIN reloads all data
            # from the _dd_.gdx it wrote (L12-14), with $onFiltered, so the reload drops the records
            # outside their domains, which the compile has dropped already (G56; the TIMES-NZ input dumps
            # match without it). The cases where GAMS keeps such a record have stopped the run where
            # maindrv.mod starts (gdomain_filter!). Its includes are traced as GAMS lists them: itself, then _dd_.dd (L12);
            # the listing shows no second gdxfilter.gms for the $ONRECURSE line (L11).
            lv = length(g.stack)
            append!(g.trace, [(lv, "gdxfilter.gms"), (lv + 1, "_dd_.dd")])
            return nothing
        end
        p = gfind(g, f, file)
        p === nothing && compile_error(file, line, "\$$cmd: $f not found")
        lowercase(basename(f)) in G_REFUSED_INCLUDES && throw(UnportedError("$(basename(f)) (\$$cmd at $(basename(file)) L$line)"))
        ginclude!(g, p, cmd == "BATINCLUDE" ? String.(parts[2:end]) : String[])
    elseif cmd in ("KILL", "CLEAR")
        # compile-time removal of a symbol's data ($KILL also allows a new data statement; $CLEAR
        # resets to the defaults, which for sets and parameters is no records)
        for n in split(rest, r"[\s,]+"; keepempty=false)
            x = gsym(g, n)
            x === nothing && continue
            # DEFINED afterwards (G141): `$CLEAR` always gives it; `$KILL` gives it to a set without a member and
            # takes it from every other symbol (RCAP_BLK, initmty.mod L455), until a later statement gives it back
            cmd == "KILL" ? gkill!(x) : (x.assigned = true)
            empty!(x.members); empty!(x.vals)
        end
    elseif cmd in ("ONMULTI", "OFFMULTI")
        g.onmulti = cmd == "ONMULTI"
    elseif cmd in ("ONEMPTY", "OFFEMPTY")
        g.onempty = cmd == "ONEMPTY"
    elseif cmd in ("ONEPS", "OFFEPS")
        g.oneps = cmd == "ONEPS"
    elseif cmd in ("ONWARNING", "OFFWARNING")
        g.onwarning = cmd == "ONWARNING"
    elseif cmd in G_NOEFFECT
        # listing, layout, environment and compiler settings with no effect on the data
    elseif cmd == "EOLCOM"
        # one marker; more dollar commands may follow (`$SHIFT SHIFT EOLCOM %P2% GOTO %1`, solsysd.v3 L7)
        m2 = match(r"^(\S+)\s*(.*)$"s, strip(rest))
        if m2 === nothing
            # the marker in use given again is cut as a comment (GAMS: error 286); it stays in use, as before
            isempty(g.eolcom) && compile_error(file, line, "\$EOLCOM without a marker")
            return nothing
        end
        g.eolcom = String(m2[1])
        isempty(m2[2]) || return gdollar!(g, m2[2], file, line)
    elseif cmd == "LABEL"
        # the label's name; more dollar commands may follow (`$LABEL SYSUC SHIFT`, solsysd.v3 L8). They run
        # when the line is reached in order and after a $GOTO to it (G63)
        m2 = match(r"^\S+\s*(.*)$"s, strip(rest))
        (m2 === nothing || isempty(m2[1])) || return gdollar!(g, m2[1], file, line)
    elseif cmd == "MACRO"
        # a macro is expanded in executable code only, which TIMES.jl does not compile; its name counts
        # for $IF DECLARED and DEFINED (prepret.dsc L41 VNRET, tested at mod_vars.mod L94, eqobj.mod L39)
        mm = match(r"^\s*([A-Za-z_][A-Za-z0-9_]*)", rest)
        mm === nothing || push!(g.macros, uppercase(mm[1]))
        gnoterefs!(g, rest)
    elseif cmd == "SHIFT"
        isempty(g.stack[end].args) || popfirst!(g.stack[end].args)
        r = strip(rest)
        isempty(r) || return gdollar!(g, r, file, line)
    elseif cmd == "EXIT"
        return :exit
    elseif cmd == "SETNAMES"
        # $SETNAMES file pathvar namevar extvar ('.' = not set), as locals
        a = gargs(rest)
        length(a) == 4 || compile_error(file, line, "\$SETNAMES needs four arguments")
        f = a[1]
        for (v, x) in zip(a[2:4], (dirname(f), splitext(basename(f))[1], splitext(f)[2]))
            v == "." || (g.stack[end].locals[uppercase(v)] = x)
        end
    elseif cmd == "SETARGS"
        # names for the arguments; a name with no argument is set empty (setglobs.gms L13 is called
        # with one argument and tests '%X2%'=='' at L342)
        for (i, v) in enumerate(split(rest))
            g.stack[end].locals[uppercase(v)] = i <= length(g.stack[end].args) ? g.stack[end].args[i] : ""
        end
    elseif cmd == "GOTO"
        return String(strip(rest))
    elseif cmd == "ABORT" || cmd == "ERROR"
        compile_error(file, line, "\$$cmd $(strip(rest))")
    elseif cmd in ("GDXOUT", "UNLOAD") || (cmd == "GDXIN" && isempty(strip(rest)))
        # writing a GDX file at compile time (setglobs.gms L9-13) changes no data; $GDXIN alone closes one
        cmd == "GDXIN" && (g.gdxin = "")
    elseif cmd == "GDXIN" && lowercase(basename(file)) == "readbprice.mod"
        # readbprice.mod L18: the base prices of elastic demand. TIMES.jl reads them from its own Arrow
        # folder of the same name (q1, 19 Nov 2026; docs/known-differences.md K4); a missing one is a
        # compile error that L19 tests (ERRORFREE) and L48 clears, as GAMS's missing GDX file is
        p = bprice_find(g, strip(rest), file)
        g.gdxin = p === nothing ? "" : p
        p === nothing && (g.errors += 1)
    elseif cmd == "LOAD" && lowercase(basename(file)) == "readbprice.mod"
        gload_bprice!(g, rest, file, line)
    elseif cmd == "CLEARERROR"
        g.errors = 0
    elseif cmd in ("EVAL", "EVALGLOBAL", "EVALLOCAL")
        nm = match(r"^(\S+)\s*(.*)$"s, rest)
        nm === nothing && compile_error(file, line, "\$$cmd without a name")
        expr, more = gsetvalue(nm[2])
        v = gevalnum(expr, file, line)
        gcontrol_set!(g, cmd == "EVALGLOBAL" ? "SETGLOBAL" : cmd, uppercase(nm[1]), file, line)   # src/dd/controls.jl
        target = cmd == "EVALGLOBAL" ? g.globals : cmd == "EVALLOCAL" ? g.stack[end].locals : g.stack[end].scoped
        target[uppercase(nm[1])] = isinteger(v) ? string(Int(v)) : string(v)
        isempty(more) || return gdollar!(g, more, file, line)
    elseif cmd == "HIDDENCALL"
        # a shell command (prepxtra.mod L91: renaming the saved GDX file): no data effect by itself; data
        # could only come back through $INCLUDE or $LOAD, which are read or refused on their own
    elseif cmd in ("GDXIN", "LOAD", "LOADDC", "LOADM", "LOADR", "CALL", "EXECUTE", "SETCOMPS")
        throw(UnportedError("\$$cmd ($(basename(file)) L$line)"))
    elseif startswith(cmd, "%")
        # a dollar line whose command is an undefined switch (maindrv.mod: `$ %MX% SETGLOBAL MX`):
        # no effect (UNCONFIRMED: GAMS compiles such lines without error in every suite run)
    else
        compile_error(file, line, "the dollar control \$$cmd is outside what TIMES.jl reads")
    end
    nothing
end

const G_NOEFFECT = Set(["OFFLISTING", "ONLISTING", "TITLE", "STITLE", "PHANTOM", "ONSYMLIST", "OFFSYMLIST",
    "ONUELLIST", "OFFUELLIST", "ONMIXED", "USE999", "SETENV", "ECHO", "ECHON", "ONRECURSE",
    "OFFRECURSE", "ONUNI", "OFFUNI", "HIDDEN", "OFFINCLUDE", "ONINCLUDE", "OFFUPPER", "ONUPPER", "LOG", "SHOW",
    "STARS", "SINGLE", "DOUBLE", "EJECT", "LINES", "ONDOLLAR", "OFFDOLLAR", "ONGLOBAL", "OFFGLOBAL",
    "ONVERBATIM", "OFFVERBATIM", "ONECHO", "OFFECHO",
    # error 141 on or off (the harness's SENSIS pre-solve run, runfile.py); the implied .L of variables in
    # executable code (the report writer that solve.stc L7 compiles under SENSIS, rptlite.rpt L171)
    "ONIMPLICITASSIGN", "OFFIMPLICITASSIGN", "ONDOTL", "OFFDOTL"])

# what follows a true $IF condition: nothing, another dollar command, or TIMES code
function gtail!(g::GamsCompile, ok::Bool, tail, file, line)
    tail = strip(tail)
    # nothing after the condition: the condition governs the next line (eqobjfix.mod L205-207,
    # main_ext.mod L13-14, maindrv.mod L35-36); a false one skips it
    isempty(tail) && return ok ? nothing : :skipnext
    ok || return nothing
    startswith(tail, '$') && return gdollar!(g, tail[2:end], file, line)
    # TIMES code: it joins the code that follows, as a line in its place (prepret.dsc L45, `$ IF %MIP%
    # INTEGER`, puts INTEGER in front of the VARIABLE statement of L46)
    (:code, String(tail))
end

# $IFE [NOT] expression rest: a compile-time numeric test. The expressions TIMES writes use numbers,
# CARD(symbol) (its records at this point of compilation), + - * /, comparisons (= > < >= <= <>),
# NOT, AND, OR, and parentheses (eqmain.mod L197, init_ext.vda L135, gasgrids.vda, powerflo.vda L198)
function gife(g::GamsCompile, s::AbstractString, file, line)
    # the expression ends at the first blank outside parentheses that is followed by '$' or by text
    # not part of an expression; TIMES always writes it without inner blanks except after NOT
    s = lstrip(s)
    neg = false
    if (m = match(r"^not\s+"i, s)) !== nothing
        neg = true
        s = s[length(m.match)+1:end]
    end
    depth = 0
    j = lastindex(s) + 1
    for (k, c) in pairs(s)
        c == '(' && (depth += 1)
        c == ')' && (depth -= 1)
        if depth == 0 && isspace(c)
            j = k
            break
        end
    end
    expr, tail = s[firstindex(s):prevind(s, j)], j > lastindex(s) ? "" : s[j:end]
    v = gevalexpr(g, expr, file, line)
    (xor(v != 0, neg), tail)
end

function gevalexpr(g::GamsCompile, e::AbstractString, file, line)
    x = replace(e, r"CARD\(\s*([A-Za-z_][A-Za-z0-9_]*)\s*\)"i => m -> begin
        n = match(r"\(\s*([A-Za-z_][A-Za-z0-9_]*)"i, m)[1]
        s = gsym(g, n)
        string(s === nothing ? 0 : s.kind === :set ? length(s.members) : (s.dim == 0 ? 1 : length(s.vals)))
    end)
    occursin(r"^[0-9+\-*/().<>=\s]*$", x) || compile_error(file, line, "an \$IFE expression outside what TIMES.jl reads: $e")
    x = replace(x, "<>" => "!=", ">=" => "≥", "<=" => "≤")
    x = replace(x, r"(?<![<>!≥≤=])=(?!=)" => "==")
    x = replace(x, "≥" => ">=", "≤" => "<=")
    v = eval(Meta.parse(x))
    v isa Bool ? Int(v) : v
end

# $EVAL expressions (prepxtra.mod L88-89: a timestamp for a file name): numbers, + - * / **, MOD,
# TRUNC, LOG10, and GYEAR/GMONTH/GDAY/GHOUR/GMINUTE/GSECOND of JSTART (now)
function gevalnum(e::AbstractString, file, line)
    tm = Libc.TmStruct(time())
    now = Dict("YEAR" => tm.year + 1900, "MONTH" => tm.month + 1, "DAY" => tm.mday, "HOUR" => tm.hour,
        "MINUTE" => tm.min, "SECOND" => tm.sec)
    x = replace(e, r"G(YEAR|MONTH|DAY|HOUR|MINUTE|SECOND)\(\s*JSTART\s*\)"i => m -> string(now[uppercase(match(r"^G([A-Za-z]+)"i, m)[1])]))
    x = replace(x, "**" => "^")
    x = replace(x, r"\bMOD\("i => "mod(", r"\bTRUNC\("i => "trunc(", r"\bLOG10\("i => "log10(")
    # only numbers, operators, parentheses and the three functions may remain
    occursin(r"^([0-9+\-*/^().,\s]|mod|trunc|log10)*$", x) ||
        compile_error(file, line, "an \$EVAL expression outside what TIMES.jl reads: $e")
    v = eval(Meta.parse(isempty(strip(x)) ? "0" : x))
    Float64(v)
end

# dollar options without arguments (several may share a line)
const G_NOARG = Set(["ONTEXT", "ONLISTING", "OFFLISTING", "ONMULTI", "OFFMULTI", "ONEMPTY", "OFFEMPTY", "ONEPS",
    "OFFEPS", "ONWARNING", "OFFWARNING", "ONSYMLIST", "OFFSYMLIST", "ONUELLIST", "OFFUELLIST",
    "ONIMPLICITASSIGN", "OFFIMPLICITASSIGN"])

"""
    bprice_find(g, name, from) -> String or nothing

The folder of base prices that readbprice.mod names (L12-18: `com_bprice`, or `%GDXPATH%%TIMESED%`
with `_DP`): TIMES.jl's Arrow form of the GDX file write_bprice writes (a dump folder with
`manifest.json`; q1, 19 Nov 2026). A `.gdx` ending is dropped. GAMS reads the file from its working
folder; TIMES.jl looks in the run file's folder, then along the include path (docs/known-differences.md K4).
"""
function bprice_find(g::GamsCompile, name::AbstractString, from::AbstractString)
    n = String(strip(name, ['"', ''']))
    endswith(lowercase(n), ".gdx") && (n = n[1:end-4])
    isempty(n) && return nothing
    top = isempty(g.stack) ? from : g.stack[1].file
    for d in (isabspath(n) ? [""] : unique([dirname(top); dirname(from); g.dirs]))
        p = isempty(d) ? n : joinpath(d, n)
        isfile(joinpath(p, "manifest.json")) && return abspath(p)
    end
    nothing
end

"""
    gload_bprice!(g, rest, file, line)

readbprice.mod L21-26: `\$LOAD` of the base prices (SOL_BPRICE) and, under DAM_ELAST, DAM_COEF and
DAM_TVOC, from the folder `\$GDXIN` opened. Without an open folder each `\$LOAD` is a compile error, as
in GAMS (L22 then skips the rest). A record outside the symbol's domain is left out, as GAMS's
`\$LOAD` filters it (UNCONFIRMED: no base price falls outside its domain in the crafted cases).
"""
function gload_bprice!(g::GamsCompile, rest::AbstractString, file, line)
    if isempty(g.gdxin)
        g.errors += 1
        return
    end
    d = Reference.load_dump(g.gdxin)
    for n in split(rest, r"[\s,]+"; keepempty=false)
        s = gsym(g, n)
        s === nothing && compile_error(file, line, "\$LOAD $n: no such symbol")
        if !Reference.has_symbol(d, n)
            g.errors += 1                 # GAMS: the symbol is not in the GDX file
            continue
        end
        r = Reference.read_symbol(d, n)
        doms = [guniverse(g, x) ? nothing : gmembers1(gsym(g, x)) for x in s.domain]
        s.dim < 0 && (s.dim = r.info.dimension)
        s.hasdata = true
        for (i, k) in enumerate(r.keys)
            key = [intern!(g.labels, l) for l in k]
            any(j -> doms[j] !== nothing && !(key[j] in doms[j]), eachindex(doms)) && continue
            if s.kind === :set
                s.members[key] = isempty(r.text) ? "" : r.text[i]
            else
                sv = r.special["value"][i]
                s.vals[key] = sv == Reference.SV_EPS ? (0.0, :eps) : sv == Reference.SV_NONE ? (r.values["value"][i], :none) :
                              compile_error(file, line, "\$LOAD $n: a special value TIMES.jl does not read")
            end
        end
    end
end

# the files GAMS would include here that TIMES.jl refuses (docs/m14-plan.md)
const G_REFUSED_INCLUDES = Set(["initmty.tm"])

# the arguments of $BATINCLUDE: blank-separated, quoted ones kept whole
gargs(s) = [m[1] !== nothing ? m[1] : m[2] !== nothing ? m[2] : m[3] for m in eachmatch(r"'([^']*)'|\"([^\"]*)\"|(\S+)", s)]

# $IF [NOT] condition rest: SET name, EXIST file, a==b (IFI: case-insensitive), gamsversion n,
# FUNTYPE name, ERRORFREE, WARNINGS (G54). Returns (true/false, the rest of the line).
function gcondition(g::GamsCompile, s::AbstractString, ci::Bool, file, line)
    s = lstrip(s)
    neg = false
    if (m = match(r"^not\s+"i, s)) !== nothing
        neg = true
        s = s[length(m.match)+1:end]
    end
    ok, rest = gcondition1(g, s, ci, file, line)
    (xor(ok, neg), rest)
end

function gcondition1(g::GamsCompile, s::AbstractString, ci::Bool, file, line)
    if (m = match(r"^(set|setglobal|setlocal)\s+(\S+)\s*(.*)$"is, s)) !== nothing
        w = lowercase(m[1])
        k = uppercase(m[2])
        ok = w == "set" ? gisset(g, m[2]) : w == "setglobal" ? haskey(g.globals, k) : haskey(g.stack[end].locals, k)
        return (ok, m[3])
    elseif (m = match(r"^(declared|defined)\s+(\S+)\s*(.*)$"is, s)) !== nothing
        # DECLARED: the symbol exists; DEFINED: it also has a data statement (G35: whether an empty
        # list // counts is UNCONFIRMED; it counts here, as a data statement)
        x = get(g.syms, uppercase(m[2]), nothing)
        ok = uppercase(m[2]) in g.macros ||
             (x !== nothing && (lowercase(m[1]) == "declared" || x.kind === :alias || x.hasdata || x.assigned))
        return (ok, m[3])
    elseif (m = match(r"^exist\s+(\S+)\s*(.*)$"is, s)) !== nothing
        # readbprice.mod L15-16 test the base-price GDX files, which TIMES.jl reads as Arrow folders (K4)
        lowercase(basename(file)) == "readbprice.mod" && endswith(lowercase(m[1]), ".gdx") &&
            return (bprice_find(g, m[1], file) !== nothing, m[2])
        return (gfind(g, m[1], file) !== nothing, m[2])
    elseif (m = match(r"^gamsversion\s+(\d+)\s*(.*)$"is, s)) !== nothing
        return (true, m[2])          # GAMS 54 (CLAUDE.md): later than every version TIMES tests
    elseif (m = match(r"^funtype\s+\S+\s*(.*)$"is, s)) !== nothing
        return (true, m[1])
    elseif (m = match(r"^dimension\s+(\d+)\s+(\S+)\s*(.*)$"is, s)) !== nothing
        x = gsym(g, m[2])
        return (x !== nothing && x.dim == parse(Int, m[1]), m[3])
    elseif (m = match(r"^(settype|partype|vartype|equtype|pretype)\s+(\S+)\s*(.*)$"is, s)) !== nothing
        # the symbol's type: a set, a parameter (scalars too), a variable, an equation, undeclared
        x = gsym(g, m[2])
        w = lowercase(m[1])
        k = x === nothing ? :none : x.kind
        ok = w == "settype" ? k === :set : w == "partype" ? k in (:parameter, :scalar) :
             w == "vartype" ? k === :variable : w == "equtype" ? k === :equation : k === :none
        return (ok, m[3])
    elseif (m = match(r"^warnings\s*(.*)$"is, s)) !== nothing
        return (g.warnings > 0, m[1])     # compile warnings so far (G54)
    elseif (m = match(r"^errorfree\s*(.*)$"is, s)) !== nothing
        return (g.errors == 0, m[1])
    end
    r = gcompare(s, ci)
    r === nothing && compile_error(file, line, "a \$IF condition outside what TIMES.jl reads: $s")
    return r
end

"""
    gcompare(s, ci) -> (true/false, the rest of the line), or nothing

The comparison of `\$IF a==b` (`ci`: `\$IFI`, any case) on the text `s` in which the `%name%` are already
replaced: each side is a quoted text, which loses that one pair of quotes, or a run of non-blank
characters. So `'ACT'==ACT` and `'YES' == YES` are true and `"'ACT'"==ACT` is false (the left side is then
`'ACT'` with its single quotes). Blanks and tabs around a side go; no other character does: with a no-break
space beside it `YES` is not YES in GAMS, and a form feed or a vertical tab is a compile error there. `nothing` when the text is not of that form. One limit: an unquoted left
side cannot hold a `=` (`a=b==a=b` is true in GAMS and gives `nothing` here); no control the source tests
has such a value. The one comparison of the DD
reader, of `maindrv_controls`, of `controls_unported` and of the model's switches (`gif_equal`, `yes_ifi`,
src/dd/controls.jl; `switch_yes`, src/model/sow_tags.jl). Checked with GAMS 54.6.1 on 31 Dec 2026 (G119) and, for
tabs, on 2 Jan 2027: GAMS puts blanks up to the next tab stop where a line has a tab, so `'YES<tab>'==YES` is false.

# GAMS: the `\$IF` and `\$IFI` lines of the source, e.g. maindrv.mod L25-26, L33-36, initmty.mod L454, v4.9.8
"""
function gcompare(s::AbstractString, ci::Bool)
    # a == b: each side quoted, or a run of non-blank characters
    tok = r"^[ \t]*('([^']*)'|\"([^\"]*)\"|([^ \t=]*))[ \t]*==[ \t]*('([^']*)'|\"([^\"]*)\"|([^ \t]*))[ \t]*(.*)$"s
    m = match(tok, s)
    m === nothing && return nothing
    a = something(m[2], m[3], m[4], "")
    b = something(m[6], m[7], m[8], "")
    ok = ci ? lowercase(a) == lowercase(b) : a == b
    return (ok, m[9])
end

# main_ext.mod L1-23: include `<stage>.<ext>` (when the file exists) for each extension named after the
# stage, with the extension and the calling file's name as arguments, once each: L13 (`$IF NOT
# SETLOCAL %1`, nothing after it) governs the next line, the include.
function main_ext!(g::GamsCompile, args, file, line)
    isempty(args) && return
    stage = args[1]
    parent = splitext(basename(file))[1]
    push!(g.trace, (length(g.stack), "main_ext.mod"))
    push!(g.stack, GLevel(String(file), String[], Dict{String,String}(), Dict{String,String}()))
    seen = Set{String}()
    for ext in args[2:end]
        isempty(ext) && continue
        uppercase(ext) in seen && continue
        p = gfind(g, "$(stage).$(lowercase(ext))", file)
        p === nothing || ginclude!(g, p, [String(ext), parent])
        push!(seen, uppercase(ext))
    end
    pop!(g.stack)
end

# ---- the executable statements before maindrv.mod -----------------------------------------------

"""
The executable statements GAMS compiles before maindrv.mod, translated by hand, keyed by file and
line. They run after compilation, in program order, as GAMS runs them.
"""
const INIT_EXEC = Dict{Tuple{String,Int},Function}()

# err_stat.mod L51: IF(execerror, PUT END_GAMS ...; PUTCLOSE): no data effect (execerror is 0 here)
INIT_EXEC[("err_stat.mod", 51)] = (g, text) -> nothing

# initsys.mod L43: YEARVAL(ALLYEAR) = %BOTIME% + ORD(ALLYEAR)-1, over ALLYEAR as it stands at execution
# (with the year 0 that L79 adds last)
INIT_EXEC[("initsys.mod", 43)] = function (g, text)
    m = match(r"=\s*(-?\d+)\s*\+", text)
    m === nothing && error("initsys.mod L43: unexpected text $(repr(text))")
    bo = parse(Int, m[1])
    ay, yv = gsym(g, "ALLYEAR"), gsym(g, "YEARVAL")
    for (i, k) in enumerate(gsorted(g, ay))
        v = Float64(bo + i - 1)
        v == 0 ? delete!(yv.vals, k) : (yv.vals[k] = (v, :none))
    end
end
# initmty.mod L368: YEARVAL('%DFLBL%') = 0;
INIT_EXEC[("initmty.mod", 368)] = function (g, text)
    m = match(r"YEARVAL\('([^']*)'\)\s*=\s*0"i, text)
    m === nothing && error("initmty.mod L368: unexpected text $(repr(text))")
    delete!(gsym(g, "YEARVAL").vals, [intern!(g.labels, m[1])])
end
# initmty.mod L369: Z=SUM(LASTLL(LL),ORD(LL)); ABORT$(Z NE CARD(LL)) 'FATAL';
INIT_EXEC[("initmty.mod", 369)] = function (g, text)
    if startswith(uppercase(strip(text)), "Z")
        ll = gsorted(g, gsym(g, "ALLYEAR"))
        last = collect(keys(gsym(g, "LASTLL").members))
        z = sum((findfirst(==(k), ll) for k in last); init=0)
        gsym(g, "Z").vals[String[]] = (Float64(z), :none)
    else
        z = first(gsym(g, "Z").vals[String[]])
        z == length(gsym(g, "ALLYEAR").members) || error("initmty.mod L369: ABORT 'FATAL' (the last year is not last)")
    end
end

# initmty.mod L421-423 and L432: the alternative objective controls. Each statement arrives only when
# its `$IFI` holds, and assigns a constant to the scalar ALTOBJ (1 from its declaration, L420):
#   L421 $IFI %OBJ%==STD ALTOBJ=0;      L422 $IFI %OBJ%==ALT ALTOBJ=2;      L423 $IFI %OBJ%==LIN ALTOBJ=3;
#   L432 $IFI '%OBLONG%%OBJ%'==YESALT ALTOBJ = -2;
# L424 (MACRO) and L425 (VALIDATE) are not translated: a run with either stops here.
function init_altobj(g, text, line)
    m = match(r"^\s*ALTOBJ\s*=\s*(-?\d+)\s*;?\s*$"i, text)
    m === nothing && error("initmty.mod L$line: unexpected text $(repr(text))")
    gsym(g, "ALTOBJ").vals[String[]] = (parse(Float64, m[1]), :none)
    nothing
end
for l in (421, 422, 423, 432)
    INIT_EXEC[("initmty.mod", l)] = (g, text) -> init_altobj(g, text, l)
end

# initmty.mod L442-444: the controls of restart and stepped runs, each checked only when it is set
# (`$IF SET SPOINT`, `$IF SET TIMESTEP`, `$IF SET FIXBOH`):
#   L442 IF((NOT J('%SPOINT%'))$(NOT SAMEAS('%SPOINT%','YES')), ABORT 'Invalid Control: SPOINT');
#   L443 IF(NOT AGE('%TIMESTEP%'), ABORT 'Invalid Control: TIMESTEP');
#   L444 IF(NOT ALLYEAR('%FIXBOH%'), ABORT 'Invalid Control: FIXBOH');
# The text arrives with the control substituted. The statements name labels and add none: GAMS wants
# a label named in an executable statement to be known already (error 116 otherwise), which is what
# SET ITEM at L440 is for; YES is known from initsys.mod L124 (checked on GAMS 54.6.1). SPOINT may be
# a member of J (1*999) or YES; TIMESTEP a member of AGE (1*200); FIXBOH a member of ALLYEAR.
function init_control(g, text, line, set, name)
    m = match(Regex("NOT\\s+" * set * "\\(\\s*'([^']*)'\\s*\\)", "i"), text)
    m === nothing && error("initmty.mod L$line: unexpected text $(repr(text))")
    i = labelpos(g.labels, m[1])
    ok = i > 0 && haskey(gsym(g, set).members, [g.labels.labels[i]])
    name == "SPOINT" && uppercase(rstrip(m[1])) == "YES" && (ok = true)
    ok || error("initmty.mod L$line: ABORT 'Invalid Control: $name' ($name is $(m[1]), not a member of $set" *
                (name == "SPOINT" ? " and not YES)" : ")"))
    nothing
end
INIT_EXEC[("initmty.mod", 442)] = (g, text) -> init_control(g, text, 442, "J", "SPOINT")
INIT_EXEC[("initmty.mod", 443)] = (g, text) -> init_control(g, text, 443, "AGE", "TIMESTEP")
INIT_EXEC[("initmty.mod", 444)] = (g, text) -> init_control(g, text, 444, "ALLYEAR", "FIXBOH")

# a set's members in GAMS order (by label positions)
gsorted(g::GamsCompile, s::GSym) = sort!(collect(keys(s.members)); by=k -> [labelpos(g.labels, l) for l in k])

function run_exec!(g::GamsCompile)
    for (f, l, t) in g.exec
        fn = get(INIT_EXEC, (f, l), nothing)
        fn === nothing && throw(UnportedError("executable statement at $f L$l: $(first(replace(t, r"\s+" => " "), 80))"))
        fn(g, t)
    end
end

"""
    gassignees(text) -> Vector{String}

The symbols a compiled statement assigns to: each `name`, `name(...)`, with any `\$` conditions
(`\$name`, `\$name(...)`, `\$(...)`) and `\$=`, before an `=` that is not part of `==`, `=l=`, `=g=`,
`=e=`, `<=` or `>=`, and that starts the statement or follows `;` or `,` (an `=` after `(` is a
comparison: `IF(CNT=DONE+1,CNT=DONE)` assigns CNT once). An attribute (`V.UP(i) = 1`) is not
counted. Lines of LOOP and IF bodies count as GAMS compiles them all.
"""
function gassignees(text::AbstractString)
    s = collect(text)
    n = length(s)
    out = String[]
    isid(c) = isletter(c) || isdigit(c) || c == '_'
    back(j) = (while j >= 1 && isspace(s[j]); j -= 1; end; j)
    function openparen(j)                     # s[j] == ')': index of its '('
        d = 0
        while j >= 1
            s[j] == ')' && (d += 1)
            s[j] == '(' && (d -= 1; d == 0 && return j)
            j -= 1
        end
        return 0
    end
    for i in 1:n
        s[i] == '=' || continue
        (i < n && s[i+1] == '=') && continue
        (i > 1 && s[i-1] in ('=', '<', '>')) && continue
        (i + 2 <= n && lowercase(s[i+1]) in ('l', 'g', 'e', 'n', 'x', 'c', 'b') && s[i+2] == '=') && continue
        (i > 2 && s[i-2] == '=' && lowercase(s[i-1]) in ('l', 'g', 'e', 'n', 'x', 'c', 'b')) && continue
        j = back(i - 1)
        j >= 1 && s[j] == '\$' && (j = back(j - 1))           # \$=
        name = ""
        while j >= 1
            if s[j] == ')'
                k = openparen(j)
                k == 0 && break
                j = back(k - 1)
                if j >= 1 && s[j] == '\$'                     # \$(...)
                    j = back(j - 1); continue
                end
            end
            j >= 1 && isid(s[j]) || break
            e = j
            while j >= 1 && isid(s[j]); j -= 1; end
            id = String(s[j+1:e])
            j = back(j)
            if j >= 1 && s[j] == '\$'                         # \$name or \$name(...)
                j = back(j - 1); continue
            end
            (j >= 1 && s[j] == '.') && break                 # an attribute
            (j < 1 || s[j] in (';', ',')) && (isletter(id[1]) || id[1] == '_') && (name = id)
            break
        end
        isempty(name) || push!(out, name)
    end
    return out
end

"Mark the symbols a compiled statement assigns to as DEFINED (G35)."
function gassigned!(g::GamsCompile, text::AbstractString)
    for n in gassignees(text)
        x = get(g.syms, uppercase(n), nothing)
        x === nothing || (x.assigned = true)
    end
end

"""
    gkill!(x::GSym)

DEFINED after `\$KILL x` (G141; GAMS 54.6.1, compile only): a set that holds no member, whether only declared,
given an empty list or emptied before, becomes DEFINED; a set with members, and any parameter, scalar,
variable or equation, is not DEFINED any more. Called before the records are removed.
"""
function gkill!(x::GSym)
    x.assigned = x.kind === :set && isempty(x.members)
    x.hasdata = false
    return x
end

"""
    gclearnames(text) -> Vector{String}

The symbols that the OPTION statements in `text` name in a `CLEAR=` or `KILL=` item, in any letter case. The
items of one OPTION are separated by commas, blanks or line ends; the OPTION may stand inside an IF or a LOOP.
Comment lines and quoted strings do not count.
"""
function gclearnames(text::AbstractString)
    occursin(r"option"i, text) || return String[]
    t = replace(text, r"^\*.*$"m => "", r"'[^'\n]*'|\"[^\"\n]*\"" => "''")
    return [String(i[1]) for o in eachmatch(r"\boptions?\b([^;)]*)"i, t)
            for i in eachmatch(r"(?<![\w.])(?:clear|kill)\s*=\s*([a-z_]\w*)"i, o[1])]
end

"Mark the symbols an OPTION CLEAR or KILL names as DEFINED (G141)."
function gcleared!(g::GamsCompile, text::AbstractString)
    for n in gclearnames(text)
        x = gsym(g, n)                 # through an alias: its set
        x === nothing || (x.assigned = true)
    end
end

# the names a statement (or a macro body) refers to
gnoterefs!(g::GamsCompile, text::AbstractString) =
    foreach(m -> push!(g.refs, uppercase(m.match)), eachmatch(r"[A-Za-z_][A-Za-z0-9_]*", text))

# ---- the result, as the input dump holds it -----------------------------------------------------

"""
    gdx_symbols(g) -> Vector{GSym}

The symbols `execute_unload` writes, in declaration order: every set, parameter and alias, every
variable and equation with a domain, and the scalar variables and equations that compiled code
refers to. GAMS leaves out a scalar variable or equation that no compiled statement names (VAS_EXPOBJ,
named only after eqobj.mod's `\$EXIT`); a MODEL statement does not count (G57, checked with
GAMS 54.6.1 on 9 and 10 Nov 2026).
"""
gdx_symbols(g::GamsCompile) =
    sort!([s for s in values(g.syms) if !(s.kind in (:variable, :equation)) || s.dim > 0 || uppercase(s.name) in g.refs];
          by=x -> x.order)

"A compiled symbol's records in GAMS order: keys, and the values (parameters) or element text (sets)."
function grecords(g::GamsCompile, s::GSym)
    lp(k) = [labelpos(g.labels, l) for l in k]
    if s.kind === :set
        ks = sort!(collect(keys(s.members)); by=lp)
        return ks, [s.members[k] for k in ks]
    end
    # a scalar (0 dimensions) always has its record, 0 when no value was given
    s.dim == 0 && return [String[]], [get(s.vals, String[], (0.0, :none))]
    ks = sort!(collect(keys(s.vals)); by=lp)
    ks, [s.vals[k] for k in ks]
end

"""
    gdx_uels(g) -> Vector{String}

The label list of the input dump, as the harness builds it (`gams.transfer`'s `Container.getUELs()`,
reference/python/gdx2arrow.py): going through the symbols in declaration order and, in each symbol,
dimension by dimension, the labels its records hold in that dimension, in GAMS's own label order. That
is not GAMS's own label order overall (initsys.mod: GAMS has EOH before 0, the dump 0 before EOH), and
by dimension it differs from going record by record when a later dimension's labels come in another
order than the records (GR_GENMAP(R,P,ITEM) in resloadc.vda's crafted case; docs/discrepancies.md G55).
"""
function gdx_uels(g::GamsCompile)
    seen = Set{String}()
    out = String[]
    for s in sort!([s for s in values(g.syms) if s.kind in (:set, :parameter, :scalar)]; by=x -> x.order)
        ks, _ = grecords(g, s)
        isempty(ks) && continue
        for d in 1:length(first(ks))
            labs = unique(k[d] for k in ks)
            sort!(labs; by=l -> labelpos(g.labels, l))
            for l in labs
                l in seen || (push!(seen, l); push!(out, l))
            end
        end
    end
    out
end
