# M1.6 change 2 (docs/m16-plan.md, "The changes", row 2; gate criteria 1 and 2): the layer 4 tool.
# src/report/rpt_state.jl (the state the reports start from), src/report/layer4.jl (the state
# after the reports against GAMS's final/), src/report/vdfiles.jl (the Veda files parsed and
# compared), scripts/layer4.jl (the command).
#
# 1. A small hand-made dump pair (postsolve/ and final/, Arrow format v1 as
#    reference/python/gdx2arrow.py writes it), in a temporary folder: the state holds the dump
#    without loss (state_roundtrip, exact, through the report functions too); the label order is
#    derived from the records' order; with no report translated the work list is every symbol
#    final/ changes, and nothing else; a symbol the report code writes is `:pass` when it equals
#    final/ and `:mismatch` when it does not, at the tolerance (1e-6 relative: a change of 1e-5 is
#    reported, one of 1e-7 is not); a value column one side lacks is a difference; the record
#    order fails only where the records of postsolve/ fix it, and is listed apart elsewhere (the
#    shape of OTCGEN's and OTNYC's OTHCOM); the harness's symbol is not compared; the model status
#    and the switches come from the reference manifest and run file.
# 2. The Veda files: a hand-written .vd (the header and record shapes gdx2veda 54.6.1 wrote for
#    TIMES_Demo demo12, CC BY 4.0, with times2veda.vdd of TIMES v4.9.8; the run name changed), .vde
#    (with the Latin-1 byte 0xA4 of demo12's) and .vds: parsed, compared with themselves (no
#    difference), and with copies holding one change each.
# 3. With ENV["TIMESJL_LAYER4_REFERENCE"] (one or more reference run folders, `;` between them,
#    e.g. the v4.9.8 demo12 runs .../TIMES_Demo-demo12/reduce_off;.../as_run): the same on GAMS's
#    own dumps and Veda files, the brief's proofs 1 and 2. Not in CI (no fixture of postsolve/ and
#    final/ is registered).

using Test, JSON
using TIMES: ReportState, postsolve_state, postsolve_run, run_reports!, RPT_STEPS, layer4, worklist, mismatches,
             worklist_table, state_roundtrip, state_roundtrip_detail, gams_label_rank, rpt_set, rpt_text, rpt_param,
             rpt_attr, rpt_level, rpt_marginal, rpt_put!, rpt_put_attr!, rpt_clear!, rpt_sort!, rpt_label!, rpt_default,
             rpt_records, GamsSet, GamsParam, parse_vd, read_vd, read_vd_rows, read_veda, compare_veda, veda_table,
             ndiffs, vd_fields, vd_text, VdError, label_relation, order_free, order_proof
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

@testset "the state: loaded without loss, read and written through the report functions" begin
    dir = l4_postsolve(mktempdir())
    st = ReportState(dir)
    @test st.order == ["S", "SS", "P", "Z0", "ZX", "V", "E", "R", "SA", "TJL_SOLVEINFO"]
    bad, zeros0, n = state_roundtrip_detail(st, dir)
    @test isempty(bad)
    @test zeros0 == ["Z0"]                                  # the plain-zero scalar, read as absent
    @test n.symbols == 10 && n.records == 13
    # GAMS's label order from the records: S lists B before A, so B ranks first; C stays after A
    @test st.rank["b"] < st.rank["a"] < st.rank["c"]
    # what the records fix: B before A (S, SS, V), A before C (S), so B before C; objval is linked
    # to no other label; a label the dump does not have is linked to none
    @test label_relation(st, "B", "a") == :before && label_relation(st, "c", "B") == :after
    @test label_relation(st, "A", "a") == :same
    @test label_relation(st, "objval", "A") == :undetermined && label_relation(st, "A", "NEW") == :undetermined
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
    # records in no single label order are refused
    bad1 = TIMES.Reference.SymbolRecords("X", :set, [("A",), ("B",), ("A",)])
    @test_throws ArgumentError gams_label_rank(["A", "B"], [bad1])
    @test isempty(RPT_STEPS)                                # no report file is translated yet (change 2)
end

@testset "layer 4: the work list with no report, :pass and :mismatch at 1e-6" begin
    pdir = l4_postsolve(mktempdir())
    fdir = l4_final(mktempdir())
    st = run_reports!(ReportState(pdir))
    r = layer4(st, fdir)
    s = statuses(r)
    @test s["TJL_SOLVEINFO"] == :harness
    @test sort([x.name for x in worklist(r)]) == ["P", "R", "V"]
    @test all(s[n] == :unchanged for n in ("S", "SS", "Z0", "ZX", "E", "SA"))
    @test isempty(mismatches(r)) && !ispass(r)
    @test r.new_labels == ["modelstat"]
    wv = only(x for x in r.symbols if x.name == "V")
    @test wv.n_post == 2 && wv.n_final == 3 && wv.counts[:value] == 2          # V(B).M, V(C).L (V(A): at defaults)
    @test occursin("not yet translated: 3 symbols", worklist_table(r))
    # the same with the report code: every symbol it writes equals final/
    st2 = l4_report!(ReportState(pdir))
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
    st3 = l4_report!(ReportState(pdir))
    delete!(st3.written, "R")
    @test statuses(layer4(st3, fdir))["R"] == :unchanged
    # EPS against 0 is a difference at any tolerance; the tolerance is relative
    st4 = l4_report!(ReportState(pdir); r_ba=1234.5678)
    rpt_put!(st4, "R", GamsParam{2}("R", Tuple{String,String}[], Dict(("B", "A") => 1234.5678)))
    @test only(mismatches(layer4(st4, fdir))).counts == Dict(:missing_left => 1)     # R(A,C) EPS only in final/
    @test !ispass(layer4(l4_report!(ReportState(pdir); r_ba=1234.5678 + 1.0), fdir))           # 8.1e-4 relative
    @test ispass(layer4(l4_report!(ReportState(pdir); r_ba=1234.5678 + 1.0), fdir; atol=2.0))  # an absolute slack
    # a symbol that only the state has is a mismatch; one that only final/ has is on the work list
    L4H.write_dump(fdir * "x", [("S", :set, "", ["*"], [(("B",), "bee"), (("A",), "ay"), (("C",), "")]),
                                ("NEWP", :parameter, "", String[], [((), (1.0, 0))])])
    rx = layer4(ReportState(pdir), fdir * "x")
    @test statuses(rx)["NEWP"] == :not_translated && statuses(rx)["P"] == :mismatch
    # set element text is compared
    L4H.write_dump(fdir * "t", [("S", :set, "", ["*"], [(("B",), "bee!"), (("A",), "ay"), (("C",), "")])])
    rt = layer4(ReportState(pdir), fdir * "t")
    @test only(x for x in rt.symbols if x.name == "S").counts == Dict(:text => 1)
    # a value column one side lacks is a difference, not skipped (TIMES.Reference compares only the
    # columns both sides have): R without its `value` column, V without `marginal`
    f5 = L4H.writable_copy(fdir)
    L4H.change_arrow!(c -> (delete!(c, :value); delete!(c, :value__sv)), joinpath(f5, "R.arrow"))
    L4H.change_arrow!(c -> (delete!(c, :marginal); delete!(c, :marginal__sv)), joinpath(f5, "V.arrow"))
    r5 = layer4(l4_report!(ReportState(pdir)), f5)
    @test statuses(r5)["R"] == :mismatch && statuses(r5)["V"] == :mismatch
    s5 = Dict(x.name => x for x in r5.symbols)
    @test s5["R"].counts == Dict(:columns => 1) && occursin("[value]: only in the state", only(s5["R"].examples))
    @test s5["V"].counts == Dict(:columns => 1) && occursin("[marginal]: only in the state", only(s5["V"].examples))
    # the same the other way round: the state lacks the column
    p5 = L4H.writable_copy(pdir)
    L4H.change_arrow!(c -> (delete!(c, :value); delete!(c, :value__sv)), joinpath(p5, "P.arrow"))
    r6 = layer4(ReportState(p5), l4_postsolve(mktempdir()))
    @test isempty(mismatches(r6))
    @test only(x for x in r6.symbols if x.name == "P").counts == Dict(:columns => 1)
    @test statuses(r6)["P"] == :not_translated
end

@testset "layer 4: record order, failed only where postsolve/ fixes it" begin
    # the shape of OTCGEN's and OTNYC's OTHCOM (v4.9.8): CUR is a label postsolve/ has (in Q), which
    # no record of postsolve/ puts before or after A or B; GAMS's final/ lists CUR first, the
    # derived order puts it last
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
    st = ReportState(pdir)
    @test st.rank["a"] < st.rank["b"] < st.rank["cur"] && label_relation(st, "CUR", "A") == :undetermined
    rpt_put!(st, "OTH", GamsSet{1}("OTH", [("CUR",), ("A",)], Set([("CUR",), ("A",)])))
    @test rpt_records(st, "OTH").keys == [("A",), ("CUR",)]          # sorted in the derived order
    r = layer4(st, fdir)
    o = only(x for x in r.symbols if x.name == "OTH")
    @test o.status == :pass && isempty(o.counts) && o.order_free == 1  # listed apart, not a failure
    @test occursin("does not fix 'CUR' against 'A'", only(o.order_examples))
    @test [x.name for x in order_free(r)] == ["OTH"] && isempty(mismatches(r))
    @test occursin("record order not fixed by postsolve/ (not a failure): 1 symbols", worklist_table(r))
    # what the derived order gives final/ (order_proof): X agrees, OTH's pair is free, Y's (A,CUR)
    # and (B,A) differ at index 1, which postsolve/ fixes (A before B)
    pr = order_proof(st, fdir)
    @test (pr.symbols, pr.pairs, pr.agree, pr.free, pr.contradicted, pr.new_label) == (3, 3, 2, 1, 0, 0)
    @test pr.symbols_free == ["OTH" => 1]
    # a symbol the report code writes out of its label order fails (it was not sorted), and so does
    # a pair postsolve/ fixes (A before B) that the state has the other way round
    st2 = ReportState(pdir)
    rpt_put!(st2, "X", GamsSet{1}("X", [("A",), ("B",)], Set([("A",), ("B",)])))
    reverse!(st2.records["X"].keys)
    o2 = only(x for x in layer4(st2, fdir).symbols if x.name == "X")
    @test o2.status == :mismatch && o2.counts == Dict(:order => 2) && o2.order_free == 0
    @test occursin("not in its label order", o2.examples[1]) && occursin("as the records of postsolve/ fix it", o2.examples[2])
    # records in the same order as final/ have no order difference, even if not in the state's order
    st6 = ReportState(pdir)
    rpt_put!(st6, "OTH", GamsSet{1}("OTH", [("CUR",), ("A",)], Set([("CUR",), ("A",)])))
    reverse!(st6.records["OTH"].keys)
    @test only(x for x in layer4(st6, fdir).symbols if x.name == "OTH").status == :pass
    # an order postsolve/ fixes is trusted: B before A in final/ where postsolve/ has A before B
    # fails, written or not
    f3 = L4H.write_dump(mktempdir(), [("X", :set, "", ["*"], [(("B",), ""), (("A",), "")])]; uels=["B", "A"])
    x3 = only(x for x in layer4(ReportState(pdir), f3).symbols if x.name == "X")
    @test x3.status == :not_translated && x3.counts == Dict(:order => 1) && x3.order_free == 0
    @test order_proof(ReportState(pdir), f3).contradicted == 1
    st4 = ReportState(pdir)
    rpt_put!(st4, "X", GamsSet{1}("X", [("B",), ("A",)], Set([("B",), ("A",)])))
    @test only(x for x in layer4(st4, f3).symbols if x.name == "X").status == :mismatch
    # a label the dump does not have: its order is not known
    st5 = ReportState(pdir)
    rpt_put!(st5, "Y", GamsSet{2}("Y", [("NEW", "A"), ("A", "A")], Set([("NEW", "A"), ("A", "A")])))
    f5 = L4H.write_dump(mktempdir(), [("Y", :set, "", ["*", "*"], [(("NEW", "A"), ""), (("A", "A"), "")])]; uels=["NEW", "A"])
    y5 = only(x for x in layer4(st5, f5).symbols if x.name == "Y")
    @test y5.status == :pass && y5.order_free == 1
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
    st = postsolve_state(ref)
    @test st.modelstat == 1.0 && st.solvestat == 1.0
    @test st.switches["VDA"] == "YES" && !haskey(st.switches, "NOT") && haskey(st.switches, "SYSPREFIX")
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

if haskey(ENV, "TIMESJL_LAYER4_REFERENCE")
    for ref in filter(!isempty, split(ENV["TIMESJL_LAYER4_REFERENCE"], ';'))
        @testset "layer 4 on a GAMS reference: $ref" begin
            st = postsolve_state(ref)
            bad, zeros0, n = state_roundtrip_detail(st, joinpath(ref, "postsolve"))
            @test isempty(bad)                                       # proof 1: postsolve/ without loss, exact
            @test n.symbols == length(st.order) && st.modelstat == 1.0
            # the label order of postsolve/ against GAMS's record order of final/, which it is not
            # derived from (G68): no pair postsolve/ fixes is the other way round in final/; the
            # pairs it leaves free that the derived order has the other way round are counted (0 on
            # demo12; OTHCOM's on OTCGEN and OTNYC), and layer 4 lists them without failing
            pr = order_proof(st, joinpath(ref, "final"))
            @test pr.contradicted == 0 && pr.pairs > 0
            @info "order_proof $ref" pr.pairs pr.agree pr.free pr.contradicted pr.new_label pr.symbols_free
            run_reports!(st)
            r = layer4(st, joinpath(ref, "final"))
            wl = Set(x.name for x in worklist(r))
            @test isempty(mismatches(r)) && !isempty(wl)             # with no report: every change is on the work list
            @test wl == Set(x.name for x in worklist(layer4(st, joinpath(ref, "final"); rtol=0.0)))
            @test all(x -> x.status != :harness || startswith(x.name, "TJL_"), r.symbols)
            # proof 2: a copy of final/ with one value changed. An unchanged parameter (a value of
            # magnitude above 2) joins the work list at 1e-5, not at 1e-7; a report parameter written
            # as final/ has it is :pass, and :mismatch at 1e-5 only.
            fin = TIMES.Reference.load_dump(joinpath(ref, "final"))
            un = [x.name for x in r.symbols if x.status == :unchanged && x.kind == :parameter && x.n_final > 0]
            pname = first(n for n in un if any(y -> abs(y) > 2, TIMES.Reference.read_symbol(fin, n).values["value"]))
            rname = first(x.name for x in worklist(r) if x.kind == :parameter && x.n_post == 0 && x.n_final > 10)
            frec = TIMES.Reference.read_symbol(fin, rname)
            vals = Dict(k => (frec.special["value"][i] == TIMES.Reference.SV_EPS ? 0.0 : frec.values["value"][i])
                        for (i, k) in enumerate(frec.keys)
                        if !(frec.values["value"][i] == 0.0 && frec.special["value"][i] == TIMES.Reference.SV_NONE))
            rpt_put!(st, rname, GamsParam{length(first(frec.keys))}(rname, copy(frec.keys), vals))
            @test statuses(layer4(st, joinpath(ref, "final"); rtol=0.0))[rname] == :pass       # exact
            for (rel, bad) in ((1e-5, true), (1e-7, false))
                f2 = L4H.writable_copy(joinpath(ref, "final"))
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
            vd2 = L4H.writable_copy(joinpath(ref, "vd"))
            vdf = only(f for f in readdir(vd2) if endswith(f, ".vd"))
            lines = split(String(read(joinpath(vd2, vdf))), "\r\n")
            i = findfirst(l -> !startswith(l, "*") && !isempty(l) && abs(parse(Float64, split(l, ',')[end])) > 2, lines)
            x = parse(Float64, split(lines[i], ',')[end])
            for (rel, bad) in ((1e-5, true), (1e-7, false))
                l2 = copy(lines)
                l2[i] = join(vcat(split(lines[i], ',')[1:end-1], repr(x * (1 + rel))), ',')
                write(joinpath(vd2, vdf), join(l2, "\r\n"))
                c = compare_veda(read_veda(vd2), g)
                @test ndiffs(c) == (bad ? 1 : 0)
                bad && @test c.counts[:vd] == Dict(:value => 1)
            end
        end
    end
end
