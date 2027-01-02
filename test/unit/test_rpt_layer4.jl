# M1.6 change 2 (docs/m16-plan.md, "The changes", row 2; gate criteria 1 and 2): the layer 4 tool.
# src/report/rpt_state.jl (the state the reports start from), src/report/layer4.jl (the state
# after the reports against GAMS's final/), src/report/vdfiles.jl (the Veda files parsed and
# compared), scripts/layer4.jl (the command).
#
# 1. A small hand-made dump pair (postsolve/ and final/, Arrow format v1 as
#    reference/python/gdx2arrow.py writes it), in a temporary folder: the state holds the dump
#    without loss (state_roundtrip, exact, through the report functions too); the label order is
#    the label table given, then the labels it lacks in the order the records first use them; with
#    no report translated the work list is every symbol final/ changes, and nothing else; a symbol
#    the report code writes is `:pass` when it equals final/ and `:mismatch` when it does not, at
#    the tolerance (1e-6 relative: a change of 1e-5 is reported, one of 1e-7 is not); a value
#    column one side, or both, lacks is a difference; records in another order than final/'s fail
#    (`:order`), and so does a pair of final/ against the label order (the shape of OTCGEN's,
#    OTNYC's and OTUS9r's OTHCOM: m16-q13 (b)); a label of final/ the label order as built lacks
#    fails the run, even at a record at its defaults, alone (no pair, nothing on the work list) or
#    added by the report code (rpt_label!) or only in postsolve/'s label list (uels.arrow, no record
#    uses it); the harness's symbol is not compared; the model
#    status, the switches and the label table come from the reference manifest, run file and
#    pre-solve GDX file; scripts/layer4.jl's `main` gives its exit status.
# 2. The Veda files: a hand-written .vd (the header and record shapes gdx2veda 54.6.1 wrote for
#    TIMES_Demo demo12, CC BY 4.0, with times2veda.vdd of TIMES v4.9.8; the run name changed), .vde
#    (with the Latin-1 byte 0xA4 of demo12's) and .vds: parsed, compared with themselves (no
#    difference), and with copies holding one change each.
# 3. With ENV["TIMESJL_LAYER4_REFERENCE"] (one or more reference run folders, `;` between them,
#    e.g. the v4.9.8 demo12 runs .../TIMES_Demo-demo12/reduce_off;.../as_run): the same on GAMS's
#    own dumps and Veda files, the brief's proofs 1 and 2, the label order of the pre-solve GDX
#    file against final/, and OTHCOM in GAMS's order and in a misordered copy of final/ (on a run
#    whose final/ has two OTHCOM members or more). Needs GAMS (its GDX library). Not in CI (no
#    fixture of postsolve/ and final/ is registered).

using Test, JSON
using TIMES: ReportState, postsolve_state, postsolve_run, run_reports!, RPT_STEPS, layer4, worklist, mismatches,
             worklist_table, state_roundtrip, state_roundtrip_detail, gams_label_rank, rpt_set, rpt_text, rpt_param,
             rpt_attr, rpt_level, rpt_marginal, rpt_put!, rpt_put_attr!, rpt_clear!, rpt_sort!, rpt_label!, rpt_default,
             rpt_records, GamsSet, GamsParam, parse_vd, read_vd, read_vd_rows, read_veda, compare_veda, veda_table,
             ndiffs, vd_fields, vd_text, VdError, order_failures, order_proof, label_key, gdx_label_table
using TIMES.Reference: ispass

module RptLayer4Helpers
import JSON, TIMES
const Arrow = TIMES.Reference.Arrow
const Tables = TIMES.Reference.Tables

"""
Write a dump folder: `syms` is a list of (name, kind, type, domain, records) where records is a
list of (labels, values) for parameters (values = (x, sv)), variables and equations (values = five
(x, sv) pairs), or (labels, text) for sets; an alias is (name, :alias, target).
"""
function write_dump(dir, syms; uels=nothing)
    mkpath(dir)
    entries = Any[]
    seen = String[]
    for s in syms
        if s[2] == :alias
            push!(entries, Dict("name" => s[1], "kind" => "alias", "type" => "", "dimension" => 1, "domain" => Any["*"],
                                "description" => "", "records" => 0, "file" => nothing, "alias_with" => s[3]))
            continue
        end
        name, kind, type, domain, recs = s
        N = length(domain)
        cols = Pair{Symbol,Any}[]
        for i in 1:N
            push!(cols, Symbol("d", i) => String[r[1][i] for r in recs])
            foreach(r -> (r[1][i] in seen || push!(seen, r[1][i])), recs)
        end
        if kind == :set
            push!(cols, :element_text => String[r[2] for r in recs])
        elseif kind == :parameter
            push!(cols, :value => Float64[r[2][1] for r in recs], :value__sv => Int8[r[2][2] for r in recs])
        else
            for (j, c) in enumerate(("level", "marginal", "lower", "upper", "scale"))
                push!(cols, Symbol(c) => Float64[r[2][j][1] for r in recs], Symbol(c, "__sv") => Int8[r[2][j][2] for r in recs])
            end
        end
        file = isempty(recs) ? nothing : name * ".arrow"
        file === nothing || Arrow.write(joinpath(dir, file), NamedTuple(cols))
        push!(entries, Dict("name" => name, "kind" => string(kind), "type" => type, "dimension" => N, "domain" => domain,
                            "description" => "the symbol $name", "records" => length(recs), "file" => file))
    end
    Arrow.write(joinpath(dir, "uels.arrow"), (uel=uels === nothing ? seen : uels,))
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, Dict("format" => "timesjl-dump", "format_version" => 1, "source" => "test", "uels" => "uels.arrow",
                            "symbols" => entries))
    end
    return dir
end

"Change the Arrow file `path` with `f(columns)` (a Dict of column vectors; a column deleted from it is dropped)."
function change_arrow!(f, path)
    t = Arrow.Table(read(path))
    names = collect(Tables.columnnames(t))
    cols = Dict{Symbol,Any}(n => collect(Tables.getcolumn(t, n)) for n in names)
    f(cols)
    keep = [n for n in names if haskey(cols, n)]
    Arrow.write(path, NamedTuple{Tuple(keep)}(Tuple(cols[n] for n in keep)))
end

"A copy of a folder whose files can be written."
function writable_copy(src)
    dst = mktempdir()
    for f in readdir(src)
        cp(joinpath(src, f), joinpath(dst, f))
        chmod(joinpath(dst, f), 0o644)
    end
    return dst
end
"A key as layer 4's examples write it: `(a,b)`."
keystr(k) = "(" * join(k, ",") * ")"

"A copy of a dump folder whose files are links to `src`'s, but `files`, which are copied and can be written."
function linked_copy(src, files)
    dst = mktempdir()
    for f in readdir(src)
        if f in files
            cp(joinpath(src, f), joinpath(dst, f))
            chmod(joinpath(dst, f), 0o644)
        else
            symlink(joinpath(src, f), joinpath(dst, f))
        end
    end
    return dst
end
end # module RptLayer4Helpers

const L4H = RptLayer4Helpers
const L4_V0 = ((0.0, 0), (0.0, 0), (0.0, 0), (Inf, 0), (1.0, 0))   # a positive variable at its defaults
l4_var(lv, mg) = ((lv, 0), (mg, 0), (0.0, 0), (Inf, 0), (1.0, 0))

# postsolve/: a 1-dim set whose order ('B' before 'A') is not the label list's, a 2-dim set, a
# parameter with EPS, a plain-zero scalar, a scalar, a positive variable (one record at its
# defaults), an equation, a report parameter still empty, an alias, the harness's symbol.
function l4_postsolve(dir)
    L4H.write_dump(dir, [
        ("S", :set, "", ["*"], [(("B",), "bee"), (("A",), "ay"), (("C",), "")]),
        ("SS", :set, "", ["S", "S"], [(("B", "A"), ""), (("A", "C"), "")]),
        ("P", :parameter, "", ["S"], [(("B",), (2.5, 0)), (("A",), (-0.0, 1))]),
        ("Z0", :parameter, "", String[], [((), (0.0, 0))]),
        ("ZX", :parameter, "", String[], [((), (7.0, 0))]),
        ("V", :variable, "positive", ["S"], [(("B",), l4_var(3.0, 0.0)), (("A",), L4_V0)]),
        ("E", :equation, "geq", ["S"], [(("B",), ((1.0, 0), (-0.0, 1), (1.0, 0), (Inf, 0), (1.0, 0)))]),
        ("R", :parameter, "", ["S", "S"], []),
        ("SA", :alias, "S"),
        ("TJL_SOLVEINFO", :parameter, "", ["*"], [(("objval",), (1.0, 0))]),
    ]; uels=["A", "B", "C", "objval"])
end

# final/: R filled (the report), P cleared, V with a marginal and a new record, the harness's symbol
# changed; the rest as in postsolve/.
function l4_final(dir; r_ba=1234.5678)
    L4H.write_dump(dir, [
        ("S", :set, "", ["*"], [(("B",), "bee"), (("A",), "ay"), (("C",), "")]),
        ("SS", :set, "", ["S", "S"], [(("B", "A"), ""), (("A", "C"), "")]),
        ("P", :parameter, "", ["S"], []),
        ("Z0", :parameter, "", String[], [((), (0.0, 0))]),
        ("ZX", :parameter, "", String[], [((), (7.0, 0))]),
        ("V", :variable, "positive", ["S"], [(("B",), l4_var(3.0, 0.5)), (("A",), L4_V0), (("C",), l4_var(1.0, 0.0))]),
        ("E", :equation, "geq", ["S"], [(("B",), ((1.0, 0), (-0.0, 1), (1.0, 0), (Inf, 0), (1.0, 0)))]),
        ("R", :parameter, "", ["S", "S"], [(("B", "A"), (r_ba, 0)), (("A", "C"), (-0.0, 1))]),
        ("SA", :alias, "S"),
        ("TJL_SOLVEINFO", :parameter, "", ["*"], [(("objval",), (2.0, 0)), (("modelstat",), (1.0, 0))]),
    ]; uels=["A", "B", "C", "objval", "modelstat"])
end

# The report code of this test case, as a translated change would write it.
function l4_report!(st; r_ba=1234.5678)
    rpt_put!(st, "R", GamsParam{2}("R", Tuple{String,String}[], Dict(("B", "A") => r_ba, ("A", "C") => 0.0)))
    rpt_clear!(st, "P")
    rpt_put_attr!(st, "V", "marginal", GamsParam{1}("V", Tuple{String}[], Dict(("B",) => 0.5)))
    rpt_put_attr!(st, "V", "level", GamsParam{1}("V", Tuple{String}[], Dict(("B",) => 3.0, ("C",) => 1.0)))
    return st
end

statuses(r) = Dict(s.name => s.status for s in r.symbols)

# postsolve/ with a set and a variable W without records; final/ the same but W(NEW1) at the
# positive variable's defaults (W compares equal; NEW1 is in neither postsolve/ nor any table)
function l4_onerecord(pdir, fdir)
    L4H.write_dump(pdir, [("S", :set, "", ["*"], [(("A",), ""), (("B",), "")]),
                          ("W", :variable, "positive", ["*"], [])]; uels=["A", "B"])
    L4H.write_dump(fdir, [("S", :set, "", ["*"], [(("A",), ""), (("B",), "")]),
                          ("W", :variable, "positive", ["*"], [(("NEW1",), L4_V0)])]; uels=["A", "B", "NEW1"])
    return pdir, fdir
end
# a state of a hand-made dump: no GAMS label table unless one is given (the order is then the
# records' first use of each label)
l4_state(dir; labels=String[]) = ReportState(dir; labels)

@testset "the state: loaded without loss, read and written through the report functions" begin
    dir = l4_postsolve(mktempdir())
    st = l4_state(dir)
    @test st.order == ["S", "SS", "P", "Z0", "ZX", "V", "E", "R", "SA", "TJL_SOLVEINFO"]
    bad, zeros0, n = state_roundtrip_detail(st, dir)
    @test isempty(bad)
    @test zeros0 == ["Z0"]                                  # the plain-zero scalar, read as absent
    @test n.symbols == 10 && n.records == 13
    # no label table: the labels in the order the records first use them (S: B, A, C; then objval)
    @test st.rank["b"] < st.rank["a"] < st.rank["c"] < st.rank["objval"]
    @test st.table == 0 && st.from_records == ["B", "A", "C", "objval"]
    # with GAMS's label table: its order first, then the labels it lacks in the order of first use
    stt = l4_state(dir; labels=["objval", "b", "A"])
    @test stt.rank["objval"] < stt.rank["b"] < stt.rank["a"] < stt.rank["c"]
    @test stt.table == 3 && stt.from_records == ["C"]
    @test isempty(state_roundtrip(stt, dir))                # records in that order are written back as they are
    @test !isempty(state_roundtrip(l4_state(dir; labels=["c", "A", "b"]), dir))   # a table against the records: re-sorted
    # a label of the dump's list that no record uses (Z) ranks after the order as built and is not
    # one of from_records (sixth reading B1; until d5eb224 it was: from == ["B", "D", "Z"])
    rk, from, unused = gams_label_rank(["c", "A"], ["A", "B", "C", "Z"],
                                       [TIMES.Reference.SymbolRecords("X", :set, [("B",), ("a",), ("D",)])])
    @test rk == Dict("c" => 1, "a" => 2, "b" => 3, "d" => 4, "z" => 5) && from == ["B", "D"] && unused == ["Z"]
    # the harness's labels, when they end the table, go after the labels the table lacks (the
    # solve run compiles the report files before the harness's block)
    hl = collect(TIMES.HARNESS_LABELS)
    rk, from = gams_label_rank(vcat(["b"], uppercase.(hl)), String[],
                               [TIMES.Reference.SymbolRecords("X", :set, [("b",), ("x",)]),
                                TIMES.Reference.SymbolRecords("T", :set, [(h,) for h in hl])])
    @test rk["b"] == 1 && rk["x"] == 2 && [rk[h] for h in hl] == 3:13 && from == ["x"]
    rk, from = gams_label_rank(vcat(hl, ["b"]), String[], [TIMES.Reference.SymbolRecords("X", :set, [("x",)])])
    @test rk["modelstat"] == 1 && rk["b"] == 12 && rk["x"] == 13             # not at the end: kept in place
    @test label_key("ELC") == "elc" && label_key("\xa4") == "\xa4"   # a label that is not UTF-8 is kept as it is
    @test_throws UndefKeywordError ReportState(dir)         # GAMS's label table must be given (or String[])
    @test rpt_set(st, "S").keys == [("B",), ("A",), ("C",)] && ("A",) in rpt_set(st, "sa")   # an alias reads its target
    @test rpt_text(st, "S")[("B",)] == "bee"
    p = rpt_param(st, "p")
    @test p[("B",)] == 2.5 && haskey(p, ("A",)) && p[("A",)] == 0.0 && !haskey(p, ("C",))   # EPS: present, 0
    @test isempty(rpt_param(st, "Z0")) && rpt_param(st, "ZX")[()] == 7.0
    @test rpt_level(st, "V")[("B",)] == 3.0 && !haskey(rpt_level(st, "V"), ("A",))
    @test haskey(rpt_marginal(st, "E"), ("B",))             # an EPS marginal
    @test rpt_attr(st, "E", "upper")[("B",)] == Inf
    @test_throws ArgumentError rpt_attr(st, "V", "bogus")
    @test_throws ArgumentError rpt_param(st, "S")
    @test_throws ArgumentError rpt_put!(st, "R", GamsParam{1}("R", Tuple{String}[], Dict(("A",) => 1.0)))  # dimension
    @test isempty(st.written)
    # writing: GAMS's storage order, EPS kept, new labels last, the symbol marked written
    rpt_put!(st, "R", GamsParam{2}("R", Tuple{String,String}[], Dict(("C", "NEW") => 1.0, ("B", "A") => 0.0, ("A", "B") => 2.0)))
    r = rpt_records(st, "R")
    @test r.keys == [("B", "A"), ("A", "B"), ("C", "NEW")]
    @test r.values["value"][1] === -0.0 && r.special["value"][1] == TIMES.Reference.SV_EPS
    @test st.uels[end] == "NEW" && st.rank["new"] == 5 && "R" in st.written
    @test rpt_sort!(st, [("NEW",), ("A",), ("B",)]) == [("B",), ("A",), ("NEW",)]
    @test rpt_label!(st, "a") == st.rank["a"]               # case-insensitive, nothing added
    # a variable attribute: a new record gets the type's defaults for the other attributes
    rpt_put_attr!(st, "V", "level", GamsParam{1}("V", Tuple{String}[], Dict(("C",) => 4.0)))
    v = rpt_records(st, "V")
    @test v.keys == [("B",), ("A",), ("C",)]
    @test v.values["level"] == [0.0, 0.0, 4.0] && v.values["upper"] == [Inf, Inf, Inf] && v.values["lower"] == [0.0, 0.0, 0.0]
    @test rpt_default(st.infos["V"]) == (0.0, 0.0, 0.0, Inf, 1.0) && rpt_default(st.infos["E"]) == (0.0, 0.0, 0.0, Inf, 1.0)
    rpt_clear!(st, "SS")
    @test isempty(rpt_set(st, "SS")) && "SS" in st.written
    rpt_put!(st, "SS", GamsSet{2}("SS", [("C", "A")], Set([("C", "A")])))
    @test rpt_records(st, "SS").keys == [("C", "A")]
    @test isempty(RPT_STEPS)                                # no report file is translated yet (change 2)
end

@testset "layer 4: the work list with no report, :pass and :mismatch at 1e-6" begin
    pdir = l4_postsolve(mktempdir())
    fdir = l4_final(mktempdir())
    st = run_reports!(l4_state(pdir))
    r = layer4(st, fdir)
    s = statuses(r)
    @test s["TJL_SOLVEINFO"] == :harness
    @test sort([x.name for x in worklist(r)]) == ["P", "R", "V"]
    @test all(s[n] == :unchanged for n in ("S", "SS", "Z0", "ZX", "E", "SA"))
    @test isempty(mismatches(r)) && !ispass(r)
    @test isempty(r.new_labels)              # modelstat: only in TJL_SOLVEINFO, the harness's
    wv = only(x for x in r.symbols if x.name == "V")
    @test wv.n_post == 2 && wv.n_final == 3 && wv.counts[:value] == 2          # V(B).M, V(C).L (V(A): at defaults)
    @test occursin("not yet translated: 3 symbols", worklist_table(r))
    # the same with the report code: every symbol it writes equals final/
    st2 = l4_report!(l4_state(pdir))
    r2 = layer4(st2, fdir)
    @test ispass(r2)
    @test statuses(r2)["R"] == :pass && statuses(r2)["P"] == :pass && statuses(r2)["V"] == :pass
    # a value of final/ off by 1e-5 (relative) is reported; off by 1e-7 it is not
    for (rel, bad) in ((1e-5, true), (1e-7, false), (-1e-5, true), (-1e-7, false))
        f2 = l4_final(mktempdir(); r_ba=1234.5678 * (1 + rel))
        rr = layer4(st2, f2)
        @test (statuses(rr)["R"] == :mismatch) == bad
        bad && @test only(mismatches(rr)).counts == Dict(:value => 1)
    end
    # whether the report code wrote a symbol decides between :pass and :unchanged, :mismatch and
    # :not_translated: the same records, not marked written, are :unchanged
    st3 = l4_report!(l4_state(pdir))
    delete!(st3.written, "R")
    @test statuses(layer4(st3, fdir))["R"] == :unchanged
    # EPS against 0 is a difference at any tolerance; the tolerance is relative
    st4 = l4_report!(l4_state(pdir); r_ba=1234.5678)
    rpt_put!(st4, "R", GamsParam{2}("R", Tuple{String,String}[], Dict(("B", "A") => 1234.5678)))
    @test only(mismatches(layer4(st4, fdir))).counts == Dict(:missing_left => 1)     # R(A,C) EPS only in final/
    @test !ispass(layer4(l4_report!(l4_state(pdir); r_ba=1234.5678 + 1.0), fdir))           # 8.1e-4 relative
    @test ispass(layer4(l4_report!(l4_state(pdir); r_ba=1234.5678 + 1.0), fdir; atol=2.0))  # an absolute slack
    # a symbol that only the state has is a mismatch; one that only final/ has is on the work list
    L4H.write_dump(fdir * "x", [("S", :set, "", ["*"], [(("B",), "bee"), (("A",), "ay"), (("C",), "")]),
                                ("NEWP", :parameter, "", String[], [((), (1.0, 0))])])
    rx = layer4(l4_state(pdir), fdir * "x")
    @test statuses(rx)["NEWP"] == :not_translated && statuses(rx)["P"] == :mismatch
    # set element text is compared
    L4H.write_dump(fdir * "t", [("S", :set, "", ["*"], [(("B",), "bee!"), (("A",), "ay"), (("C",), "")])])
    rt = layer4(l4_state(pdir), fdir * "t")
    @test only(x for x in rt.symbols if x.name == "S").counts == Dict(:text => 1)
    # a value column one side lacks is a difference, not skipped: R without its `value` column
    # (TIMES.Reference's compare_symbol), V without `marginal` (_l4_columns!, the same rule)
    f5 = L4H.writable_copy(fdir)
    L4H.change_arrow!(c -> (delete!(c, :value); delete!(c, :value__sv)), joinpath(f5, "R.arrow"))
    L4H.change_arrow!(c -> (delete!(c, :marginal); delete!(c, :marginal__sv)), joinpath(f5, "V.arrow"))
    r5 = layer4(l4_report!(l4_state(pdir)), f5)
    @test statuses(r5)["R"] == :mismatch && statuses(r5)["V"] == :mismatch
    s5 = Dict(x.name => x for x in r5.symbols)
    @test s5["R"].counts == Dict(:column_missing_right => 1) && occursin("column_missing_right [value]", only(s5["R"].examples))
    @test s5["V"].counts == Dict(:column_missing_right => 1) && occursin("[marginal]: only in the state", only(s5["V"].examples))
    # the same the other way round: the state lacks the column
    p5 = L4H.writable_copy(pdir)
    L4H.change_arrow!(c -> (delete!(c, :value); delete!(c, :value__sv)), joinpath(p5, "P.arrow"))
    L4H.change_arrow!(c -> (delete!(c, :scale); delete!(c, :scale__sv)), joinpath(p5, "V.arrow"))
    r6 = layer4(l4_state(p5), l4_postsolve(mktempdir()))
    @test isempty(mismatches(r6))
    @test only(x for x in r6.symbols if x.name == "P").counts == Dict(:column_missing_left => 1)
    @test only(x for x in r6.symbols if x.name == "V").counts == Dict(:column_missing_left => 1)
    @test statuses(r6)["P"] == :not_translated && statuses(r6)["V"] == :not_translated
    # a column both sides lack, with records, is a difference too (not :unchanged)
    r7 = layer4(l4_state(p5), p5)
    @test only(x for x in r7.symbols if x.name == "P").counts == Dict(:column_missing => 1)
    @test only(x for x in r7.symbols if x.name == "V").counts == Dict(:column_missing => 1)
    @test occursin("[scale]: in neither", only(only(x for x in r7.symbols if x.name == "V").examples))
    @test statuses(r7)["S"] == :unchanged
end

@testset "layer 4: record order (m16-q13 (b)): GAMS's label table, every other order a failure" begin
    # the shape of OTCGEN's, OTNYC's and OTUS9r's OTHCOM (v4.9.8): CUR is a label postsolve/ has (in
    # Q), which no record of postsolve/ puts before or after A or B; GAMS's label table has it first
    # and final/ lists it first; the order of first use in postsolve/'s records puts it last
    pdir = L4H.write_dump(mktempdir(), [
        ("X", :set, "", ["*"], [(("A",), ""), (("B",), "")]),
        ("Q", :parameter, "", ["*"], [(("CUR",), (1.0, 0))]),
        ("OTH", :set, "", ["*"], []),
        ("Y", :set, "", ["*", "*"], [])]; uels=["A", "B", "CUR"])
    fdir = L4H.write_dump(mktempdir(), [
        ("X", :set, "", ["*"], [(("A",), ""), (("B",), "")]),
        ("Q", :parameter, "", ["*"], [(("CUR",), (1.0, 0))]),
        ("OTH", :set, "", ["*"], [(("CUR",), ""), (("A",), "")]),
        ("Y", :set, "", ["*", "*"], [(("A", "CUR"), ""), (("B", "A"), "")])]; uels=["A", "B", "CUR"])
    table = ["CUR", "A", "B"]
    oth!(st) = rpt_put!(st, "OTH", GamsSet{1}("OTH", [("A",), ("CUR",)], Set([("CUR",), ("A",)])))
    # GAMS's order: OTH written as final/ has it passes, order included
    st = l4_state(pdir; labels=table)
    @test st.rank["cur"] < st.rank["a"] < st.rank["b"] && st.table == 3 && isempty(st.from_records)
    oth!(st)
    @test rpt_records(st, "OTH").keys == [("CUR",), ("A",)]          # sorted in GAMS's order
    r = layer4(st, fdir)
    o = only(x for x in r.symbols if x.name == "OTH")
    @test o.status == :pass && isempty(o.counts) && isempty(order_failures(r))
    @test (r.rank_pairs, r.rank_against, r.rank_unranked) == (3, 0, 0) && r.table == 3
    @test occursin("label order: 0 of 3 pairs", worklist_table(r))
    # a misordered copy of final/ (OTH: A before CUR): OTH fails with :order, and the pair is
    # against the label order, so the run fails even with nothing else on the lists
    fbad = L4H.write_dump(mktempdir(), [
        ("X", :set, "", ["*"], [(("A",), ""), (("B",), "")]),
        ("Q", :parameter, "", ["*"], [(("CUR",), (1.0, 0))]),
        ("OTH", :set, "", ["*"], [(("A",), ""), (("CUR",), "")]),
        ("Y", :set, "", ["*", "*"], [])]; uels=["A", "B", "CUR"])
    rb = layer4(st, fbad)
    ob = only(x for x in rb.symbols if x.name == "OTH")
    @test ob.status == :mismatch && ob.counts == Dict(:order => 1)
    @test occursin("final/ has (A) before (CUR); the state has them the other way round", only(ob.examples))
    @test rb.rank_against == 1 && occursin("the state's label order has 'CUR' before 'A'", only(rb.rank_examples))
    @test [x.name for x in order_failures(rb)] == ["OTH"] && !ispass(rb)
    stp = l4_state(pdir; labels=table)                               # postsolve/ against itself passes
    @test ispass(layer4(stp, pdir)) && !ispass(layer4(stp, fbad))
    # without GAMS's table (first use: A, B, CUR) the report code writes OTH in another order than
    # GAMS's: a failure, not a listing apart
    st0 = l4_state(pdir)
    oth!(st0)
    @test rpt_records(st0, "OTH").keys == [("A",), ("CUR",)]
    r0 = layer4(st0, fdir)
    o0 = only(x for x in r0.symbols if x.name == "OTH")
    @test o0.status == :mismatch && o0.counts == Dict(:order => 1) && r0.rank_against == 1   # OTH's pair
    # what each order gives final/ (order_proof)
    pr = order_proof(l4_state(pdir; labels=table), fdir)
    @test (pr.symbols, pr.pairs, pr.against, pr.unranked, pr.sorted, pr.unsorted) == (3, 3, 0, 0, 3, String[])
    @test (pr.table, pr.from_records, pr.late_pairs, pr.late_against) == (3, 0, 0, 0)
    pr0 = order_proof(l4_state(pdir), fdir)
    @test (pr0.against, pr0.sorted, pr0.unsorted, pr0.late_pairs, pr0.late_against) == (1, 2, ["OTH"], 3, 1)
    # a symbol the report code writes out of its label order fails (it was not sorted), and so does
    # each pair of final/ the state has the other way round
    st2 = l4_state(pdir; labels=table)
    rpt_put!(st2, "X", GamsSet{1}("X", [("A",), ("B",)], Set([("A",), ("B",)])))
    reverse!(st2.records["X"].keys)
    o2 = only(x for x in layer4(st2, fdir).symbols if x.name == "X")
    @test o2.status == :mismatch && o2.counts == Dict(:order => 2)
    @test occursin("not in its label order", o2.examples[1]) && occursin("the state has them the other way round", o2.examples[2])
    # records in the same order as final/ have no order difference
    st6 = l4_state(pdir; labels=table)
    oth!(st6)
    @test only(x for x in layer4(st6, fdir).symbols if x.name == "OTH").status == :pass
    # final/ in another order than postsolve/, the symbol not written: on the work list, with :order
    f3 = L4H.write_dump(mktempdir(), [("X", :set, "", ["*"], [(("B",), ""), (("A",), "")])]; uels=["B", "A"])
    r3 = layer4(l4_state(pdir; labels=table), f3)
    x3 = only(x for x in r3.symbols if x.name == "X")
    @test x3.status == :not_translated && x3.counts == Dict(:order => 1) && r3.rank_against == 1
    @test order_proof(l4_state(pdir; labels=table), f3).against == 1
    # a label the report code makes (in neither the table nor postsolve/) goes last, in the order
    # of first use; a final/ that has it first fails, as the symbol's order and as a label the order
    # as built lacks (its pair is unranked, not against: GAMS's place for it is not known)
    st5 = l4_state(pdir; labels=table)
    rpt_put!(st5, "Y", GamsSet{2}("Y", [("NEW", "A"), ("A", "A")], Set([("NEW", "A"), ("A", "A")])))
    @test rpt_records(st5, "Y").keys == [("A", "A"), ("NEW", "A")] && st5.rank["new"] == 4
    f5 = L4H.write_dump(mktempdir(), [("Y", :set, "", ["*", "*"], [(("NEW", "A"), ""), (("A", "A"), "")])]; uels=["NEW", "A"])
    r5 = layer4(st5, f5)
    @test only(x for x in r5.symbols if x.name == "Y").counts == Dict(:order => 1)
    @test (r5.rank_against, r5.rank_unranked, r5.new_labels) == (0, 1, ["NEW"]) && !ispass(r5)
    # a label of final/ the state lacks (in neither the table nor postsolve/): GAMS's place for it
    # is not known, so the run fails (m16-q13 (b): nothing kept apart), whatever the symbol's status
    r8 = layer4(l4_state(pdir; labels=table), f5)
    @test (r8.rank_against, r8.rank_unranked, r8.new_labels) == (0, 1, ["NEW"])
    @test statuses(r8)["Y"] == :not_translated && !TIMES.label_order_ok(r8) && !ispass(r8)
    @test order_proof(l4_state(pdir; labels=table), f5).new_labels == ["NEW"]
end

@testset "layer 4: a label final/ has and the label order lacks fails, even at its defaults" begin
    # the second reader's case (27 Dec 2026): final/ = postsolve/ but for V(NEW), a record at the
    # positive variable's defaults between V(B) and V(A), NEW in neither the table nor postsolve/.
    # V compares equal (a record at its defaults is no record, G70), so only the label order
    # can fail the run, and it does
    pdir = l4_postsolve(mktempdir())
    fnew = L4H.writable_copy(pdir)
    L4H.change_arrow!(joinpath(fnew, "V.arrow")) do c
        c[:d1] = ["B", "NEW", "A"]
        for (col, x) in (("level", 0.0), ("marginal", 0.0), ("lower", 0.0), ("upper", Inf), ("scale", 1.0))
            c[Symbol(col)] = [c[Symbol(col)][1], x, c[Symbol(col)][2]]
            c[Symbol(col, "__sv")] = Int8[c[Symbol(col, "__sv")][1], 0, c[Symbol(col, "__sv")][2]]
        end
    end
    r = layer4(l4_state(pdir), fnew)
    @test statuses(r)["V"] == :unchanged && isempty(worklist(r)) && isempty(mismatches(r))
    @test (r.rank_against, r.rank_unranked, r.new_labels) == (0, 2, ["NEW"])
    @test !ispass(r) && !TIMES.label_order_ok(r)
    pr = order_proof(l4_state(pdir), fnew)
    @test (pr.against, pr.unranked, pr.new_labels) == (0, 2, ["NEW"])
    @test ispass(layer4(l4_state(pdir), pdir))                       # without V(NEW) it passes
    # a new label in the harness's symbol is not counted
    fh = L4H.writable_copy(pdir)
    L4H.change_arrow!(c -> (c[:d1] = ["NEW1"]), joinpath(fh, "TJL_SOLVEINFO.arrow"))
    @test ispass(layer4(l4_state(pdir), fh))
    # new_labels alone fails the run: W(NEW1), the only record of a variable postsolve/ has empty,
    # at its defaults; no pair of records (rank_unranked 0), nothing on the work list, no mismatch
    pw, fw = l4_onerecord(mktempdir(), mktempdir())
    r1 = layer4(l4_state(pw), fw)
    @test statuses(r1)["W"] == :unchanged && isempty(worklist(r1)) && isempty(mismatches(r1))
    @test (r1.rank_against, r1.rank_unranked, r1.new_labels) == (0, 0, ["NEW1"])
    @test !ispass(r1) && ispass(layer4(l4_state(pw), pw))
    p1 = order_proof(l4_state(pw), fw)
    @test (p1.against, p1.unranked, p1.unsorted, p1.new_labels) == (0, 0, String[], ["NEW1"])
    # a label the report code adds (rpt_label!) is not GAMS's order either: the reader's probe of
    # 27 Dec 2026, V(NEW) at its defaults with NEW ranked by rpt_label! before layer 4, fails
    stl = l4_state(pdir)
    rpt_label!(stl, "NEW")
    @test haskey(stl.rank, "new") && stl.rank["new"] > stl.table + length(stl.from_records)   # past the order as built
    rl = layer4(stl, fnew)
    @test statuses(rl)["V"] == :unchanged && (rl.rank_against, rl.rank_unranked, rl.new_labels) == (0, 2, ["NEW"])
    @test !ispass(rl)
    pl = order_proof(stl, fnew)
    @test (pl.unranked, pl.new_labels, pl.late_against) == (2, ["NEW"], 0)   # a pair with NEW is unranked, not against
    # with V(NEW) last, after V(A), no pair is against even the rank after rpt_label!: the order as
    # built alone fails it (the reader's probe passed here)
    flast = L4H.writable_copy(fnew)
    L4H.change_arrow!(joinpath(flast, "V.arrow")) do c
        for k in collect(keys(c))                                     # B, NEW, A -> B, A, NEW
            c[k] = c[k][[1, 3, 2]]
        end
    end
    rz = layer4(stl, flast)
    @test statuses(rz)["V"] == :unchanged && isempty(worklist(rz)) && isempty(mismatches(rz))
    @test (rz.rank_against, rz.rank_unranked, rz.new_labels) == (0, 1, ["NEW"]) && !ispass(rz)
end

@testset "layer 4: a label of uels.arrow that no record of postsolve/ uses is not GAMS's order" begin
    # the fifth reader's probe (27 Dec 2026; sixth reading B1): postsolve/'s label list has NEW,
    # which no record of postsolve/ uses and no table has; final/ = postsolve/ but V(NEW), a record
    # at the positive variable's defaults, last (after V(B), V(A)), so no pair is against any rank.
    # Until d5eb224 gams_label_rank's step 4 put NEW inside the order as built and the run passed.
    pdir = l4_postsolve(mktempdir())
    L4H.change_arrow!(c -> (c[:uel] = vcat(c[:uel], ["NEW"])), joinpath(pdir, "uels.arrow"))
    fz = L4H.writable_copy(pdir)
    L4H.change_arrow!(joinpath(fz, "V.arrow")) do c
        c[:d1] = ["B", "A", "NEW"]
        for (col, x) in (("level", 0.0), ("marginal", 0.0), ("lower", 0.0), ("upper", Inf), ("scale", 1.0))
            c[Symbol(col)] = vcat(c[Symbol(col)], [x])
            c[Symbol(col, "__sv")] = vcat(Int8.(c[Symbol(col, "__sv")]), Int8[0])
        end
    end
    # no table; a table that lacks NEW; and one that ends with the harness's 11 labels, as every
    # reference's does (NEW then ranks after the harness's labels, past the order as built)
    for labels in (String[], ["b", "a", "c", "objval"], vcat(["b", "a", "c"], collect(TIMES.HARNESS_LABELS)))
        st = l4_state(pdir; labels)
        @test st.uels[end] == "NEW" && st.from_records == (isempty(labels) ? ["B", "A", "C", "objval"] : String[])
        nb = st.table + length(st.from_records)
        @test nb == length(st.rank) - 1 && st.rank["new"] == length(st.rank)   # past the order as built
        @test nb == (length(labels) == 14 ? 14 : 4) && all(h -> st.rank[h] <= nb, ("objval", "b"))
        @test isempty(state_roundtrip(st, pdir))             # the state still loads without loss
        r = layer4(st, fz)
        @test statuses(r)["V"] == :unchanged && isempty(worklist(r)) && isempty(mismatches(r))
        @test (r.rank_against, r.rank_unranked, r.new_labels) == (0, 1, ["NEW"])
        @test !TIMES.label_order_ok(r) && !ispass(r)
        pr = order_proof(l4_state(pdir; labels), fz)
        @test (pr.against, pr.unranked, pr.late_against, pr.new_labels) == (0, 1, 0, ["NEW"])
        @test ispass(layer4(l4_state(pdir; labels), pdir))   # without V(NEW) it passes
        # the report code writing NEW finds it ranked (no second copy in st.uels), still past the
        # order as built
        stw = l4_state(pdir; labels)
        @test rpt_label!(stw, "new") == nb + 1 && count(==("NEW"), stw.uels) == 1
    end
    # the one-record shape: W(NEW1), the only record of a variable postsolve/ has empty, NEW1 in
    # postsolve/'s label list only; no pair, nothing on the work list: new_labels alone fails it
    pw, fw = l4_onerecord(mktempdir(), mktempdir())
    L4H.change_arrow!(c -> (c[:uel] = vcat(c[:uel], ["NEW1"])), joinpath(pw, "uels.arrow"))
    st1 = l4_state(pw)
    @test st1.from_records == ["A", "B"] && st1.rank["new1"] == 3
    r1 = layer4(st1, fw)
    @test statuses(r1)["W"] == :unchanged && isempty(worklist(r1)) && isempty(mismatches(r1))
    @test (r1.rank_against, r1.rank_unranked, r1.new_labels) == (0, 0, ["NEW1"]) && !ispass(r1)
    @test order_proof(l4_state(pw), fw).new_labels == ["NEW1"]
end

@testset "postsolve_state: model status and switches of the run that wrote postsolve/" begin
    ref = mktempdir()
    l4_postsolve(joinpath(ref, "postsolve"))
    mkpath(joinpath(ref, "raw"))
    write(joinpath(ref, "raw", "tjl_solve_cplex.run"), "\$SET VDA YES\n* \$SET NOT THIS\n\$ SETGLOBAL SYSPREFIX ''\n")
    man = Dict("runs" => Dict(
        "solve_highs" => Dict("command" => ["gams", "--TJL_NODUMP=1"], "solveinfo" => Dict("modelstat" => 8.0)),
        "solve_cplex" => Dict("command" => ["gams", "--TJL_POSTSOLVE=1"], "solveinfo" => Dict("modelstat" => 1.0, "solvestat" => 1.0))))
    write(joinpath(ref, "manifest.json"), JSON.json(man))
    @test first(postsolve_run(ref)) == "solve_cplex"
    # without raw/tjl_presolve.gdx GAMS's label order is not known: refused, unless a table is given
    err0 = try postsolve_state(ref); nothing catch e; e end
    @test err0 isa ArgumentError && occursin("raw/tjl_presolve.gdx", err0.msg)
    st = postsolve_state(ref; labels=["B", "A", "C"])
    @test st.modelstat == 1.0 && st.solvestat == 1.0 && st.table == 3 && st.from_records == ["objval"]
    @test st.switches["VDA"] == "YES" && !haskey(st.switches, "NOT") && haskey(st.switches, "SYSPREFIX")
    # with GAMS (its GDX library): the label table of a GDX file, as gdxdump lists it; and
    # postsolve_state reads raw/tjl_presolve.gdx (here a GDX file of the repository: demo12's
    # com_bprice.gdx, CC BY 4.0, whose labels the hand-made dump does not use)
    sys = TIMES.gams_sysdir()
    gdx = joinpath(pkgdir(TIMES), "reference", "dd", "demo12_ed", "com_bprice.gdx")
    if sys !== nothing && isfile(joinpath(sys, "gdxdump"))
        want = String[]
        intable = false
        for l in eachline(`$(joinpath(sys, "gdxdump")) $gdx UelTable=TJLU`)
            startswith(l, "Set TJLU") && (intable = true; continue)
            intable || continue
            m = match(r"^\s*'(.*)'\s*(,|/;)\s*$", l)
            m === nothing && break
            push!(want, m.captures[1])
            m.captures[2] == "/;" && break
        end
        tab = gdx_label_table(gdx)
        @test length(tab) == 20 && tab == want && tab[1] == "ANNUAL"
        cp(gdx, joinpath(ref, "raw", "tjl_presolve.gdx"))
        stg = postsolve_state(ref)
        @test stg.table == 20 && stg.label_source == joinpath(ref, "raw", "tjl_presolve.gdx")
        @test stg.rank["annual"] == 1 && stg.from_records == ["B", "A", "C", "objval"]
    else
        @info "postsolve_state: no GAMS on this machine; the GDX label table is not tested"
    end
    ref2 = mktempdir()
    write(joinpath(ref2, "manifest.json"), JSON.json(Dict("postsolve_skipped" => "stepped", "runs" => Dict())))
    err = try postsolve_state(ref2); nothing catch e; e end
    @test err isa ArgumentError && occursin("stepped", err.msg)
end

const L4_VD = """\
*  GDX2VEDAversion- 2005-10-07\r
*         ImportID- Scenario:sample\r
*       VEDAFlavor- TIMES\r
*       Dimensions- Attribute;Commodity;Process;Period;Region;Vintage;TimeSlice;UserConstraint;PV\r
* ParentDimensions- Commodity: Region; Process: Region; UserConstraint: Region\r
*      SetsAllowed- Commodity;Process;UserConstraint\r
*        FieldSize- Attribute:63;Commodity:63;Process:63;Period:63;Region:63;Vintage:63;TimeSlice:63;UserConstraint:63;PV:20\r
*       NotIndexed- PV\r
*         ValueDim- PV\r
*  DefaultValueDim- PV\r
*   FieldSeparator- ,\r
*        TextDelim- "\r
\r
"VAR_Act","-","AOTETOT","2005","REG1","2005","ANNUAL","-",564.8409\r
"VAR_Act","-","COTEBIO","2005","REG1","2005","ANNUAL","-",3.939\r
"VAR_NcapM","-","CSHNCOA1","2015","REG2","-","-","-",4.19918093197414E-14\r
"VAR_FOut","AGRCO2","AOTETOT","2005","REG1","2005","SD","-",4313.99647248288\r
"EQ_CombalM","GAS","-","2005","REG1","-","ANNUAL","-",4.5\r
"Cap_New","-","AOTETOT","2005","REG1","2005","-","INSTCAP",982.93885661392\r
"User_con","-","-","NONE","NONE","-","NONE","SOLVE_STATUS",1\r
"""
const L4_VDE = Vector{UInt8}("\"Attribute\",\"-\",\"VAR_act\",\"Process Activity\"\r\n\"Vintage\",\"-\",\"\xa4\",\"\xa4\"\r\n")
const L4_VDS = "\"Commodity\",\"REG1\",\"ELC+\",\"ELC\"\r\n\"Commodity\",\"REG2\",\"ELC+\",\"AGRELC\"\r\n"

function l4_veda(dir; vd=L4_VD, vde=L4_VDE, vds=L4_VDS)
    mkpath(dir)
    write(joinpath(dir, "run.vd"), vd)
    write(joinpath(dir, "run.vde"), vde)
    write(joinpath(dir, "run.vds"), vds)
    return dir
end

@testset "the Veda files: parsed, compared at 1e-6" begin
    v = parse_vd(L4_VD)
    @test v.header["ImportID"] == "Scenario:sample" && v.header["TextDelim"] == "\"" && v.value_dim == "PV"
    @test v.index_dims == ["Commodity", "Process", "Period", "Region", "Vintage", "TimeSlice", "UserConstraint"]
    @test length(v) == 7 && v.attrs[1] == "VAR_Act" && v.index[1] == ["-", "AOTETOT", "2005", "REG1", "2005", "ANNUAL", "-"]
    @test v.values[1] == 564.8409 && v.values[3] == 4.19918093197414e-14 && v.values[7] == 1.0
    @test vd_fields("\"a,b\",\"c\"\"d\",e", ',', '"') == ["a,b", "c\"d", "e"]
    @test vd_text(UInt8[0x22, 0xa4, 0x22]) == "\"¤\"" && vd_text(Vector{UInt8}("\"¤\"")) == "\"¤\""   # Latin-1, or UTF-8
    # separator and delimiter from the header
    other = replace(L4_VD, "FieldSeparator- ," => "FieldSeparator- ;", "TextDelim- \"" => "TextDelim- '")
    head, body = split(other, "\r\n\r\n"; limit=2)
    w = parse_vd(head * "\r\n\r\n" * replace(body, "\"" => "'", "," => ";"))
    @test w.attrs == v.attrs && w.index == v.index && w.values == v.values
    @test_throws VdError parse_vd("\"VAR_Act\",\"-\",1\n")                              # no header
    @test_throws VdError parse_vd(L4_VD * "\"VAR_Act\",\"-\",\"X\",1\r\n")             # too few fields
    @test_throws VdError parse_vd(L4_VD * replace(split(L4_VD, "\r\n")[14], "564.8409" => "abc") * "\r\n")
    a = l4_veda(mktempdir())
    g = read_veda(a)
    @test length(g.vd) == 7 && length(g.vde) == 2 && length(g.vds) == 2
    @test g.vde[2] == ["Vintage", "-", "¤", "¤"]
    c = compare_veda(g, g)
    @test ispass(c) && ndiffs(c) == 0 && c.compared == Dict(:vd => 7, :vde => 2, :vds => 2)
    # one value off by 1e-5 (relative) is reported, by 1e-7 it is not
    for (x, bad) in (("4313.99647248288", false), ("4314.0396124", true), ("4313.9969038", false))
        rel = abs(parse(Float64, x) / 4313.99647248288 - 1)
        b = read_veda(l4_veda(mktempdir(); vd=replace(L4_VD, "4313.99647248288" => x)))
        cb = compare_veda(b, g)
        @test ispass(cb) == !bad
        bad && @test cb.counts[:vd] == Dict(:value => 1) && rel > 1e-6
        !bad && rel > 0 && @test rel < 1e-6
    end
    # a record on one side only, whatever its value; a description; a set membership; the header
    b = read_veda(l4_veda(mktempdir(); vd=replace(L4_VD, "\"Cap_New\"" => "\"Cap_Old\""),
                          vde=replace(String(copy(L4_VDE)), "Process Activity" => "Process activity"),
                          vds=L4_VDS * "\"Commodity\",\"REG1\",\"ELC+\",\"NEW\"\r\n"))
    cb = compare_veda(b, g)
    @test cb.counts[:vd] == Dict(:missing_left => 1, :missing_right => 1)
    @test cb.counts[:vde] == Dict(:text => 1) && cb.counts[:vds] == Dict(:missing_right => 1)
    @test ndiffs(cb) == 4 && occursin("DIFFERENT", veda_table(cb))
    h = read_veda(l4_veda(mktempdir(); vd=replace(L4_VD, "Scenario:sample" => "Scenario:other", "FieldSize- Attribute:63" => "FieldSize- Attribute:64")))
    @test compare_veda(h, g).counts[:vd] == Dict(:header => 1)                          # ImportID not compared
    d = read_veda(l4_veda(mktempdir(); vd=L4_VD * split(L4_VD, "\r\n")[14] * "\r\n", vds=L4_VDS * split(L4_VDS, "\r\n")[1] * "\r\n"))
    cd = compare_veda(d, g)
    @test cd.counts[:vd] == Dict(:duplicate => 1) && cd.counts[:vds] == Dict(:duplicate => 1)
end

# scripts/layer4.jl, loaded as a module: its `main` returns the exit status (its last lines call
# `exit(main(ARGS))` only when it is the program run)
module L4Script
include(joinpath(pkgdir(Main.TIMES), "scripts", "layer4.jl"))
end

"Run scripts/layer4.jl's main with `args`; its exit status and what it printed."
function l4_main(args)
    out = mktemp()[1]
    code = open(out, "w") do io
        redirect_stdout(() -> L4Script.main(args), io)
    end
    return code, read(out, String)
end

@testset "scripts/layer4.jl: main and its exit status" begin
    # --veda-compare: two folders of Veda files, the same (0) or one value different (1)
    va = l4_veda(mktempdir())
    vb = l4_veda(mktempdir(); vd=replace(L4_VD, "564.8409" => "564.9"))
    @test first(l4_main(["--veda-compare", va, va])) == 0
    code, txt = l4_main(["--veda-compare", va, vb])
    @test code == 1 && occursin(va, txt)
    @test_throws ErrorException L4Script.main(["--bogus"])
    @test_throws ErrorException L4Script.main(String[])                 # no run given
    @test_throws ErrorException L4Script.main(["--veda", va, "a", "b"])  # --veda takes one run
    # a reference run folder (needs GAMS's GDX library for raw/tjl_presolve.gdx)
    sys = TIMES.gams_sysdir()
    gdx = joinpath(pkgdir(TIMES), "reference", "dd", "demo12_ed", "com_bprice.gdx")
    if sys === nothing || !isfile(joinpath(sys, "libgdxcclib64.so"))
        @info "scripts/layer4.jl: no GAMS on this machine; main on a run folder is not tested"
    else
        mkref(final!, post! = l4_postsolve) = begin
            ref = joinpath(mktempdir(), "M", "v")
            post!(joinpath(ref, "postsolve"))
            final!(joinpath(ref, "final"))
            mkpath(joinpath(ref, "raw"))
            cp(gdx, joinpath(ref, "raw", "tjl_presolve.gdx"))
            write(joinpath(ref, "manifest.json"), JSON.json(Dict("runs" => Dict(
                "solve_cplex" => Dict("command" => ["gams", "--TJL_POSTSOLVE=1"], "solveinfo" => Dict("modelstat" => 1.0))))))
            ref
        end
        same = mkref(l4_postsolve)                                      # final/ = postsolve/: nothing to do
        code, txt = l4_main([same, "--check-load", "--order-proof", "--gate"])
        @test code == 0 && occursin("load without loss: PASS", txt) && occursin("0 against it", txt)
        @test occursin("20 labels from the label table", txt) && occursin("no vd/ in this reference", txt)
        @test occursin("0 of postsolve/'s label list that no record uses", txt)
        @test occursin("OK", txt)
        code, txt = l4_main([same, "--veda", va])                       # --veda with no vd/ to compare with
        @test code == 1 && occursin("--veda: no vd/ in this reference to compare with: FAIL", txt)
        work = mkref(l4_final)                                          # final/ changed by the reports
        @test first(l4_main([work])) == 0                               # a work list, no mismatch
        wl = tempname()
        code, txt = l4_main([work, "--gate", "--worklist", wl])
        @test code == 1 && occursin("not yet translated: 3 symbols", txt)
        @test length(readlines(wl)) == 4                                # the header and P, R, V
        # final/ with S's records in another order: S on the work list with :order, the pair
        # against the label order (B before A in postsolve/'s first use): exit 1 without --gate
        bad = mkref(d -> (l4_postsolve(d);
                          L4H.change_arrow!(c -> (c[:d1] = ["A", "B", "C"]; c[:element_text] = ["ay", "bee", ""]),
                                            joinpath(d, "S.arrow"))))
        code, txt = l4_main([bad])
        @test code == 1 && occursin("label order: 1 of", txt) && occursin("mismatch: 0 symbols", txt)
        @test occursin(r"S +set .*order=1", txt)
        code, txt = l4_main([bad, "--order-proof"])
        @test code == 1 && occursin("1 against it", txt) && occursin("not in final/'s order after rpt_sort!: S", txt)
        # a label final/ has and the label order lacks (the second reader's V(NEW)): exit 1
        vnew = mkref(d -> (l4_postsolve(d);
                           L4H.change_arrow!(joinpath(d, "V.arrow")) do c
                               c[:d1] = ["B", "NEW", "A"]
                               for col in (:level, :marginal, :lower, :upper, :scale)
                                   x = col == :upper ? Inf : col == :scale ? 1.0 : 0.0
                                   c[col] = [c[col][1], x, c[col][2]]
                                   sv = Symbol(col, "__sv")
                                   c[sv] = Int8[c[sv][1], 0, c[sv][2]]
                               end
                           end))
        code, txt = l4_main([vnew])
        @test code == 1 && occursin("mismatch: 0 symbols", txt) && occursin("2 with a label it lacks", txt)
        code, txt = l4_main([vnew, "--order-proof"])
        @test code == 1 && occursin("labels of final/ the label order lacks: NEW", txt)
        # new_labels alone (no pair with the label, nothing on the work list, no mismatch): exit 1,
        # and --order-proof reports the label with 0 pairs against it or unranked
        wref = mkref(d -> l4_onerecord(mktempdir(), d), d -> l4_onerecord(d, mktempdir()))
        code, txt = l4_main([wref])
        @test code == 1 && occursin("not yet translated: 0 symbols", txt) && occursin("mismatch: 0 symbols", txt)
        @test occursin("0 with a label it lacks", txt) && occursin("labels of final/ not in the state's label order: NEW1", txt)
        code, txt = l4_main([wref, "--order-proof"])
        @test code == 1 && occursin("0 against it, 0 with a label it lacks", txt)
        @test occursin("labels of final/ the label order lacks: NEW1", txt)
        # a label of postsolve/'s uels.arrow that no record uses, carried by V(NEW) last in final/
        # (sixth reading B1): exit 1, with and without --order-proof
        zpost(d) = (l4_postsolve(d); L4H.change_arrow!(c -> (c[:uel] = vcat(c[:uel], ["NEW"])), joinpath(d, "uels.arrow")))
        zref = mkref(d -> (zpost(d);
                           L4H.change_arrow!(joinpath(d, "V.arrow")) do c
                               c[:d1] = ["B", "A", "NEW"]
                               for col in (:level, :marginal, :lower, :upper, :scale)
                                   x = col == :upper ? Inf : col == :scale ? 1.0 : 0.0
                                   c[col] = vcat(c[col], [x])
                                   sv = Symbol(col, "__sv")
                                   c[sv] = vcat(Int8.(c[sv]), Int8[0])
                               end
                           end), zpost)
        code, txt = l4_main([zref])
        @test code == 1 && occursin("mismatch: 0 symbols", txt) && occursin("1 with a label it lacks", txt)
        @test occursin("1 of postsolve/'s label list that no record uses", txt)
        code, txt = l4_main([zref, "--order-proof"])
        @test code == 1 && occursin("labels of final/ the label order lacks: NEW", txt)
    end
end

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "layer 4 on a GAMS reference: $ref" begin
            st = postsolve_state(ref)
            bad, zeros0, n = state_roundtrip_detail(st, joinpath(ref, "postsolve"))
            @test isempty(bad)                                       # proof 1: postsolve/ without loss, exact
            @test n.symbols == length(st.order) && st.modelstat == 1.0
            # GAMS's label order (the pre-solve GDX file's table, then the labels it lacks in the
            # order of first use in postsolve/; G71) against the records of final/, which it is not
            # taken from: no pair against it, and rpt_sort! leaves every symbol in final/'s order
            @test st.table > 0 && endswith(st.label_source, "tjl_presolve.gdx")
            pr = order_proof(st, joinpath(ref, "final"))
            @test pr.pairs > 0 && pr.against == 0 && pr.unranked == 0 && isempty(pr.unsorted) && pr.late_against == 0
            @info "order_proof $ref" pr.symbols pr.sorted pr.pairs pr.against pr.unranked pr.table pr.from_records pr.late_pairs
            run_reports!(st)
            r = layer4(st, joinpath(ref, "final"))
            wl = Set(x.name for x in worklist(r))
            @test isempty(mismatches(r)) && !isempty(wl)             # with no report: every change is on the work list
            @test wl == Set(x.name for x in worklist(layer4(st, joinpath(ref, "final"); rtol=0.0)))
            @test [x.name for x in r.symbols if x.status == :harness] == ["TJL_SOLVEINFO"]
            @test r.rank_against == 0 && isempty(order_failures(r))
            fin = TIMES.Reference.load_dump(joinpath(ref, "final"))
            # OTHCOM (rptmisc.rpt; m16-q13 (b)) written as a translated report would write it, from
            # final/'s members: in GAMS's order it passes; against a copy of final/ with its records
            # in reverse order it fails, every pair of records as :order and as a pair against the
            # label order (OTCGEN: CUR before CELC; OTNYC: CUR before ELC; OTUS9r: ELC, USD05, RNWELC,
            # RNWELC2, the pair USD05, RNWELC one no record of postsolve/ fixes)
            if haskey(fin.symbols, "OTHCOM") && fin.symbols["OTHCOM"].records >= 2
                oth = TIMES.Reference.read_symbol(fin, "OTHCOM")
                n = length(oth.keys)
                sto = st                                            # written here; proof 2 checks two other symbols
                rpt_put!(sto, "OTHCOM", GamsSet{length(first(oth.keys))}("OTHCOM", copy(oth.keys), Set(oth.keys)))
                @test rpt_records(sto, "OTHCOM").keys == oth.keys
                ro = layer4(sto, joinpath(ref, "final"))
                @test statuses(ro)["OTHCOM"] == :pass && ro.rank_against == 0
                fm = L4H.linked_copy(joinpath(ref, "final"), [fin.symbols["OTHCOM"].file])
                L4H.change_arrow!(c -> foreach(reverse!, values(c)), joinpath(fm, fin.symbols["OTHCOM"].file))
                rmo = layer4(sto, fm; max_examples=n)
                om = only(x for x in rmo.symbols if x.name == "OTHCOM")
                @test om.status == :mismatch && om.counts == Dict(:order => n - 1) && rmo.rank_against == n - 1
                @test !ispass(rmo) && [x.name for x in order_failures(rmo)] == ["OTHCOM"]
                for i in 1:n-1                                      # each pair of final/, reversed, is named
                    @test any(occursin("final/ has $(L4H.keystr(oth.keys[i+1])) before $(L4H.keystr(oth.keys[i]))", e)
                              for e in om.examples)
                end
                @info "OTHCOM $ref" oth.keys om.examples rmo.rank_examples
            end
            # proof 2: a copy of final/ with one value changed. An unchanged parameter (a value of
            # magnitude above 2) joins the work list at 1e-5, not at 1e-7; a report parameter written
            # as final/ has it is :pass, and :mismatch at 1e-5 only.
            un = [x.name for x in r.symbols if x.status == :unchanged && x.kind == :parameter && x.n_final > 0]
            pname = first(n for n in un if any(y -> abs(y) > 2, TIMES.Reference.read_symbol(fin, n).values["value"]))
            # (one without NA, which a report of a mixed-integer run may hold: `vals` below takes EPS alone as special)
            rname = first(x.name for x in worklist(r) if x.kind == :parameter && x.n_post == 0 && x.n_final > 10 &&
                          !any(==(TIMES.Reference.SV_NA), TIMES.Reference.read_symbol(fin, x.name).special["value"]))
            frec = TIMES.Reference.read_symbol(fin, rname)
            vals = Dict(k => (frec.special["value"][i] == TIMES.Reference.SV_EPS ? 0.0 : frec.values["value"][i])
                        for (i, k) in enumerate(frec.keys)
                        if !(frec.values["value"][i] == 0.0 && frec.special["value"][i] == TIMES.Reference.SV_NONE))
            rpt_put!(st, rname, GamsParam{length(first(frec.keys))}(rname, copy(frec.keys), vals))
            @test statuses(layer4(st, joinpath(ref, "final"); rtol=0.0))[rname] == :pass       # exact
            for (rel, bad) in ((1e-5, true), (1e-7, false))
                f2 = L4H.linked_copy(joinpath(ref, "final"), [fin.symbols[n].file for n in (pname, rname)])
                for nm in (pname, rname)
                    L4H.change_arrow!(joinpath(f2, fin.symbols[nm].file)) do cols
                        i = findfirst(j -> abs(cols[:value][j]) > 2 && cols[:value__sv][j] == 0, eachindex(cols[:value]))
                        cols[:value][i] *= 1 + rel
                    end
                end
                s2 = statuses(layer4(st, f2))
                @test s2[pname] == (bad ? :not_translated : :unchanged)
                @test s2[rname] == (bad ? :mismatch : :pass)
            end
            # the Veda files: GAMS's own read and compared with themselves; one value changed in a copy
            g = read_veda(joinpath(ref, "vd"))
            @test length(g.vd) > 0 && ispass(compare_veda(g, g))
            # the same records as reference/python/vdparse.py reads (the harness's parser; Python's
            # float and Julia's parse give the same Float64). Python reads the files as UTF-8 with
            # errors replaced, Julia as UTF-8, else Latin-1: the one byte that is not UTF-8 in these
            # files, 0xA4 (the report label of rptlite.rpt L53; demo12's .vde, OTUS9r's .vd), is
            # U+FFFD in Python's text and '¤' in Julia's, so Python's U+FFFD is read as '¤'
            py = something(Sys.which("python3"), Sys.which("python"), "")
            if isempty(py)
                @info "no Python: the cross-check with vdparse.py is skipped"
            else
                vdf0 = only(f for f in readdir(joinpath(ref, "vd")) if endswith(f, ".vd"))
                stem = joinpath(ref, "vd", vdf0[1:end-3])
                code = """
                import json, sys
                sys.path.insert(0, sys.argv[1])
                import vdparse
                vd = vdparse.read_vd(sys.argv[2] + ".vd")
                print(json.dumps({"vd": [[a, list(i), repr(v)] for a, i, v in vd.records],
                                  "vde": [list(r) for r in vdparse.read_rows(sys.argv[2] + ".vde")],
                                  "vds": [list(r) for r in vdparse.read_rows(sys.argv[2] + ".vds")]}))
                """
                pyout = JSON.parse(read(`$py -c $code $(joinpath(pkgdir(TIMES), "reference", "python")) $stem`, String))
                @test length(pyout["vd"]) == length(g.vd.values)
                a4(x) = replace(x, '\ufffd' => '¤')
                @test all(i -> a4(pyout["vd"][i][1]) == g.vd.attrs[i] && a4.(pyout["vd"][i][2]) == g.vd.index[i] &&
                               parse(Float64, pyout["vd"][i][3]) === g.vd.values[i], eachindex(g.vd.values))
                for (k, rows) in (("vde", g.vde), ("vds", g.vds))
                    @test length(pyout[k]) == length(rows)
                    @test all(i -> a4.(pyout[k][i]) == rows[i], eachindex(rows))
                end
            end
            vd2 = L4H.writable_copy(joinpath(ref, "vd"))
            vdf = only(f for f in readdir(vd2) if endswith(f, ".vd"))
            txt = String(read(joinpath(vd2, vdf)))
            nl = occursin("\r\n", txt) ? "\r\n" : "\n"              # a reference made on Windows, or on Linux
            lines = split(txt, nl)
            i = findfirst(l -> !startswith(l, "*") && !isempty(l) && abs(parse(Float64, split(l, ',')[end])) > 2, lines)
            x = parse(Float64, split(lines[i], ',')[end])
            for (rel, bad) in ((1e-5, true), (1e-7, false))
                l2 = copy(lines)
                l2[i] = join(vcat(split(lines[i], ',')[1:end-1], repr(x * (1 + rel))), ',')
                write(joinpath(vd2, vdf), join(l2, nl))
                c = compare_veda(read_veda(vd2), g)
                @test ndiffs(c) == (bad ? 1 : 0)
                bad && @test c.counts[:vd] == Dict(:value => 1)
            end
        end
    end
end
