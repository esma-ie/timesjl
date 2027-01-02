# M1.3 change 74f: the grids in a stochastic run (%STAGES% YES): powerflo.vda DECL, POWFLO and OBJBAL under the SOW
# tags (src/ext/vda/powerflo.jl, cstbal.jl), and GG_KGF, which init_ext.vda L133 clears, v4.9.8.
#
# The models are the crafted cases demo12_stcgrid and demo12_stcptdf (the PTDF form, with a candidate line), compiled
# from their DD files and taken to the coefficients by TIMES.jl's own steps (stage 1 to 2015, SOWs 1 to 3 from 2020;
# the vintages are 2000, 2005, 2010, 2015, 2020, 2030, 2050). The expected rows are worked out by hand from the GAMS
# text and the DD data. The whole LP against GAMS is in test_stc_bounds.jl.

using TIMES: TimesModel, GamsCompile, PRESOLVE_STEPS, sow_tags, mod_vars_stc!, powerflo_vars!, gvalues, gset, BoundTable, bnd_powerflo!, times_source, times_demo_dir
import JuMP

const SGR_CRAFTED = normpath(joinpath(FIXTURES, "..", "..", "reference", "dd"))
const SGR_DIRS = [joinpath(SGR_CRAFTED, "demo12_" * d) for d in ("stc", "pf", "pfa", "pfd", "pfcst", "pfx", "gg", "gg2", "ptdf", "stcgrid", "stcptdf", "ggpp")]
const SGR_LINE, SGR_TRA = "TB_ELC_REG1_REG2_01", "TU_ELC_TRA1"
sgr_run(c) = read(joinpath(SGR_CRAFTED, "demo12_" * c, "demo12_$c.run"), String)
const SGR_RUN = sgr_run("stcgrid")

"""
A run file compiled whole, as `compile_run` with `full=true` does it, but without its last step, which stops on a
statement the reader leaves open: rptmisc.rpt L176, which GAMS does not compile at rptmain.stc L24, since rptlite.rpt
L134 leaves before it (`gsubst` reads that line otherwise; to be repaired with change 74g).
"""
function sgr_compile(text)
    mktempdir() do d
        run = joinpath(d, "demo12.run"); write(run, text)
        g = GamsCompile(; dirs=[times_source(); times_demo_dir(); SGR_DIRS], full=true)
        g.globals["RUN_NAME"] = "demo12"
        TIMES.ginclude!(g, run, String[]); g.done = true
        TIMES.run_exec!(g)
        return g
    end
end
"The model of a compiled stochastic run before its equations, past the refusals of STAGES, with the SOW tags."
function sgr_state(g)
    sw = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "YES", "XTQA" => "YES")
    d = mktempdir()                       # read symbol by symbol, so it stays until the process ends
    TIMES.write_dump(g, d; source="demo12")
    tm = TimesModel(d; reduce=true, switches=sw)
    for (_, n, f) in PRESOLVE_STEPS
        n == "prep_ext" && (tm.switches["STAGES"] = "YES")
        st = n == "eqobjinv_prep" ? pop!(tm.switches, "STAGES") : nothing      # its refusal stands until change 74g
        f(tm)
        st === nothing || (tm.switches["STAGES"] = st)
        if n == "coef_cpt"                                                     # with stages.stc (maindrv.mod L65) in it
            tags = sow_tags(tm.data, tm.switches)
            foreach(x -> setfield!(tm.tags, x, getfield(tags, x)), fieldnames(typeof(tags)))
            mod_vars_stc!(tm)
        end
        n == "pp_qack_data" && break                                           # COEF_VNT (pp_qack.mod L56)
    end
    return tm
end
sgr_key(f, x...) = TIMES.Reference.canonical_key(f, x)
"The LP of a model with its coefficients by row: column => coefficient, the names as the matrix has them."
function sgr_lp(tm)
    lp = TIMES.Reference.canonical_from_jump(tm.model)
    byrow = Dict{String,Dict{String,Float64}}(r => Dict{String,Float64}() for r in keys(lp.rows))
    foreach(((rc, x),) -> byrow[rc[1]][rc[2]] = x, lp.coefs)
    return (; lp.rows, lp.cols, byrow)
end
sgr_row(lp, name) = lp.byrow[name]
"The rows of family `f`."
sgr_rows(lp, f) = [r for r in keys(lp.rows) if TIMES.Reference.family(r) == f]
"The labels of a canonical name."
sgr_parts(name) = String.(split(name[nextind(name, findfirst('(', name)):prevind(name, lastindex(name))], ','))
"Tests of family `f`: a row for each SOW alive in its period (%SWT%), each with the variables of its own SOW."
function sgr_rows_ok(lp, f)
    rows = sgr_rows(lp, f)
    # the row's last two labels are T and SOW; up to 2015 SOW 1 alone, then the three
    byt = Dict{String,Set{String}}()
    foreach(r -> push!(get!(() -> Set{String}(), byt, sgr_parts(r)[end-1]), sgr_parts(r)[end]), rows)
    @test all(((t, w),) -> w == (t <= "2015" ? Set(["1"]) : Set(["1", "2", "3"])), byt) && "2030" in keys(byt)
    # only the capacity of ES_GR_XBND has an earlier node's SOW
    @test all(r -> all(c -> startswith(c, "VAS_NCAP(") || sgr_parts(c)[end] == sgr_parts(r)[end], keys(sgr_row(lp, r))), rows)
end
sgr_near(a, b) = keys(a) == keys(b) && all(k -> isapprox(a[k], b[k]; rtol=1e-9), keys(a))

@testset "the grids in a stochastic run" begin

g = sgr_compile(SGR_RUN)

@testset "GG_KGF is cleared under STAGES and SPINES, not in a SENSIS run (init_ext.vda L133)" begin
    n(x::GamsCompile) = length(x.syms["GG_KGF"].vals)
    n(text) = n(sgr_compile(text))
    line = r"\$ +SET STAGES +YES"
    @test occursin(line, SGR_RUN)
    @test n(g) == 0
    @test n(replace(SGR_RUN, line => "\$SET SPINES YES")) == 0
    @test n(replace(SGR_RUN, line => "\$SET SENSIS YES")) == 1
    @test n(replace(SGR_RUN, line => "")) == 1
end

@testset "a gas grid with pressure points (GG_PP) under STAGES YES is no gas grid (init_ext.vda L133)" begin
    # L133 clears GG_KGF alone. gasgrids.vda L8 then exits in all three places, before L30 (SOLMIP YES with GG_PP), and
    # powerflo.vda L198 before the interpolation of GG_PP: the points stay as ggpp.dd gives them, the count 'N' too
    text = replace(SGR_RUN, "\$BATINCLUDE stcgrid.dd" => "\$BATINCLUDE stcgrid.dd\n\$BATINCLUDE ggpp.dd")
    @test count("ggpp.dd", text) == 1
    c = sgr_compile(text)
    @test length(c.syms["GG_KGF"].vals) == 0 && length(c.syms["GG_PP"].vals) == 22
    x = sgr_state(c)
    pp = gvalues(x, "GG_PP", 6)
    @test length(pp) == 22 && pp[("REG1", "0", "TU_GAS_PIP2", "GAS", "N", "1")] == 12 && pp[("REG1", "2015", "TU_GAS_PIPE", "GAS", "UP", "2")] == 70
    @test !TIMES.gasgrid_on(x) && !haskey(x.switches, "SOLMIP") && !haskey(x.switches, TIMES.GG_KGF_CARD) && x.switches["POWERFLO"] == "YES"
    # DECL (L111-113) does not run: TU_GAS_PIP2, with linepack (GG_KLP), keeps its EQ_IRE rows
    @test any(k -> k[2] == "TU_GAS_PIP2", gset(x, "RPC_EQIRE").keys)
    @test TIMES.eq_gr_powflo!(x) > 0 && TIMES.eq_gg!(x) == 0
    @test !any(startswith("VAR_GG"), keys(x.vars.families)) && !any(startswith("EQ_GG"), keys(x.eqs.families)) && TIMES.discrete_columns(x.model) == 0
    # the switch put on a model that still has GG_KGF, as a run without STAGES keeps it: the same answer at each place
    y = TimesModel(x.data; switches=copy(x.switches), reduce=true)
    TIMES.gput!(y, "GG_KGF", Dict{NTuple{4,String},Float64}(("REG1", "2005", "TU_GAS_PIPE", "GAS") => 0.003))
    TIMES.gasgrid_switches!(y)
    TIMES.gasgrids_main!(y); TIMES.gasgrids_decl!(y)
    @test !haskey(y.switches, "SOLMIP") && length(gvalues(y, "GG_KGF", 4)) == 1 && !any(startswith("VAR_GG"), keys(y.vars.families))
end

tm = sgr_state(g)

@testset "powerflo.vda L208-211: the variables have the SOW last, and no VAR_ name" begin
    f = tm.vars.families
    dom(n) = (f[n].spec.domain, f[n].spec.positive)
    @test dom("VAS_GRIDIO") == (["R", "YEAR", "C", "C", "S", "IO", "WW"], true)
    @test dom("VAS_XCAP") == (["R", "YEAR", "ITEM", "WW"], true)
    @test dom("VAS_COMAUX") == (["R", "T", "C", "S", "WW"], false)
    @test !any(n -> haskey(f, n), ("VAR_GRIDIO", "VAR_XCAP", "VAR_COMAUX"))
    @test TIMES.default_bounds(tm, "VAS_COMAUX") == (-Inf, Inf) && TIMES.default_bounds(tm, "VAS_GRIDIO") == (0.0, Inf)
    ord = copy(tm.vars.order); powerflo_vars!(tm)
    @test tm.vars.order == ord
    # a deterministic run: the three names as before
    det = TimesModel(joinpath(FIXTURES, "demo12_pf_presolve"); switches=Dict("VDA" => "YES"))
    powerflo_vars!(det)
    @test [n for n in det.vars.order if occursin(r"GRIDIO|XCAP|COMAUX", n)] == ["VAR_GRIDIO", "VAR_XCAP", "VAR_COMAUX"]
    @test det.vars.families["VAR_COMAUX"].spec.domain == ["R", "T", "C", "S"]
end

TIMES.eq_combal!(tm)
nrow = Dict(f => getfield(TIMES, f)(tm) for f in (:eq_gr_powflo!, :eq_gr_genall!, :eq_gr_demall!, :eq_gr_xbnd!, :eq_objbal!, :eq_gg!))
lp = sgr_lp(tm)

@testset "one row per SOW alive in the period, and its own variables" begin
    @test nrow[:eq_gg!] == 0 && all(f -> nrow[f] > 0, (:eq_gr_powflo!, :eq_gr_genall!, :eq_gr_demall!, :eq_gr_xbnd!, :eq_objbal!))
    @test !any(c -> startswith(c, "VAR_"), keys(lp.cols)) && !any(r -> occursin("GG_", r), keys(lp.rows))
    foreach(f -> sgr_rows_ok(lp, f), ("ES_GR_POWFLO", "ES_GR_GENALL", "ES_GR_DEMALL", "ES_GR_XBND"))
end

@testset "L363-370: the grid flows in the balance of a grid node, at the row's SOW" begin
    row = sgr_row(lp, only(r for r in keys(lp.rows) if startswith(r, "ES") && occursin("_COMBAL(", r) &&
                                                      sgr_parts(r) == ["REG1", "2030", "ELC", "WD", "2030", "2"]))
    gio = [c for c in keys(row) if startswith(c, "VAS_GRIDIO(")]
    @test !isempty(gio) && all(c -> sgr_parts(c)[2] == "2030" && sgr_parts(c)[end] == "2", gio)
end

@testset "ES_GR_POWFLO (L254-259): 1/0.05 times the difference of the phase angles" begin
    r = sgr_row(lp, sgr_key("ES_GR_POWFLO", "REG1", "2030", "ELC", "WD", "REG2", "ELC", "2030", "2"))
    aux = Dict(c => x for (c, x) in r if startswith(c, "VAS_COMAUX("))
    a = aux[sgr_key("VAS_COMAUX", "REG1", "2030", "ELC", "WD", "2")]
    @test abs(a) ≈ 20.0
    @test sgr_near(aux, Dict(sgr_key("VAS_COMAUX", "REG1", "2030", "ELC", "WD", "2") => a,
                             sgr_key("VAS_COMAUX", "REG2", "2030", "ELC", "WD", "2") => -a))
    # REG2's imports less its exports over the line, on the other side: imports have the sign of REG2's angle
    ire = Dict(c => x for (c, x) in r if startswith(c, "VAS_IRE("))
    @test length(ire) + 2 == length(r) && !isempty(ire)
    @test all(((c, x),) -> occursin("REG2", c) && occursin(SGR_LINE, c) && x ≈ (occursin("IMP", c) ? 1.0 : -1.0) * -sign(a), ire)
end

@testset "ES_GR_XBND (L343-358): the capacity of a vintage at the SOW alive in it" begin
    # REG2, GR_XBND 0.4 from 2020, the line's capacity of REG2; G_YRFR(REG2,WD) from the data
    yrfr = gvalues(tm, "G_YRFR", 2)[("REG2", "WD")]
    vnt = Dict(k[4] => x for (k, x) in gvalues(tm, "COEF_VNT", 4) if k[1:3] == ("REG2", "2030", SGR_LINE))
    @test "2020" in keys(vnt) && "2015" in keys(vnt)
    row = only(r for r in sgr_rows(lp, "ES_GR_XBND") if occursin("REG2", r) && occursin("IMP", r) && occursin("WD", r) &&
                                                        endswith(r, sgr_key("X", "2030", "3")[3:end]) &&
                                                        any(c -> occursin("ELC", c), keys(sgr_row(lp, r))))
    cap = Dict(c => x for (c, x) in sgr_row(lp, row) if startswith(c, "VAS_NCAP("))
    want = Dict(sgr_key("VAS_NCAP", "REG2", v, SGR_LINE, v <= "2015" ? "1" : "3") => -0.4 * yrfr * x
                for (v, x) in vnt if v != "2000")
    @test sgr_near(cap, want)
end

@testset "EQ_OBJBAL (L403-433): a row per SOW, each period's costs at the SOW alive in it" begin
    @test Set(sgr_rows(lp, "EQ_OBJBAL")) == Set(sgr_key("EQ_OBJBAL", r, "MEURO05", w) for r in ("REG1", "REG2"), w in ("1", "2", "3"))
    for w in ("1", "2", "3")
        row = sgr_row(lp, sgr_key("EQ_OBJBAL", "REG1", "MEURO05", w))
        @test [c for c in keys(row) if startswith(c, "VAS_OBJ(")] == [sgr_key("VAS_OBJ", "REG1", "OBJBAL", "MEURO05", w)]
        gio(t) = Set(last(split(c[1:prevind(c, lastindex(c))], ',')) for c in keys(row) if startswith(c, "VAS_GRIDIO(") && occursin(t, c))
        @test gio("2015") == Set(["1"]) && gio("2030") == Set([w])
        # the SOWs of family f in period t (the third label), for the processes that `of` takes
        sows(f, t, of=p -> true) = Set(sgr_parts(c)[end] for c in keys(row) if startswith(c, f * "(") && sgr_parts(c)[3] == t && of(sgr_parts(c)[4]))
        own(f, of...) = sows(f, "2015", of...) == Set(["1"]) && sows(f, "2030", of...) == Set([w])
        @test own("VAS_IRE")                                                     # L430: the trade between the regions
        # VAS_ACT stands for the trade of IMPELC1 and EXPELC1 (L430, RPC_AIRE), and for the flow of FTE-* (L413-416)
        @test own("VAS_ACT", in(("IMPELC1", "EXPELC1"))) && own("VAS_ACT", startswith("FTE-"))
    end
end

@testset "L224: the phase angle of the reference node is fixed for every SOW" begin
    bt = bnd_powerflo!(BoundTable(), tm)
    rec = filter(((k, _),) -> k[2] == "2030", bt.recs["VAS_COMAUX"])
    node = unique((k[1], k[3]) for (k, v) in rec if v == (0.0, 0.0) && k[3] != "GAS")
    @test length(node) == 1
    @test Set(k[end] for k in keys(rec) if (k[1], k[3]) == node[1]) == Set(["1", "2", "3"])
    @test !haskey(bt.recs, "VAR_COMAUX")
end

@testset "the PTDF rows (L264-288)" begin
    pt = sgr_state(sgr_compile(sgr_run("stcptdf")))
    # the limit of SOW 3 on the candidate line is a bound of VAS_CAP (bnd_set.mod L31-33) and no part of GR_CAPUP
    # (L234-245), so the virtual capacity of SOW 3 below is that of the others
    @test gvalues(pt, "S_CAP_BND", 6)[("REG1", "2030", SGR_LINE, "UP", "1", "3")] == 1.0
    @test gvalues(pt, "GR_CAPUP", 3)[("REG1", "2030", SGR_LINE)] == 8.0
    @test TIMES.eq_gr_ptdflo!(pt) > 0 && TIMES.eq_gr_virtcap!(pt) > 0 && TIMES.eq_gr_virtbnd!(pt) > 0
    pl = sgr_lp(pt)
    foreach(f -> sgr_rows_ok(pl, f), ("ES_GR_PTDFLO", "ES_GR_VIRTCAP", "ES_GR_VIRTBND"))
    # L283-287 with %BIGM% 10 and no GR_DNCAP: XCAP = 10*U*(1-(1-(1-CAP/U)/10)) = U - CAP; U is CAP_BND UP: 5 from 2010, 8 from 2030
    for (t, w, u) in (("2010", "1", 5.0), ("2020", "2", 5.0), ("2030", "1", 8.0), ("2030", "3", 8.0))
        name = sgr_key("ES_GR_VIRTBND", "REG1", t, SGR_LINE, t, w)
        row = sgr_row(pl, name)
        x = row[sgr_key("VAS_XCAP", "REG1", t, SGR_LINE, w)]
        @test sgr_near(row, Dict(sgr_key("VAS_XCAP", "REG1", t, SGR_LINE, w) => x, sgr_key("VAS_CAP", "REG1", t, SGR_LINE, w) => x))
        @test pl.rows[name].lo / x ≈ u && pl.rows[name].hi / x ≈ u
    end
    @test !haskey(pl.rows, sgr_key("ES_GR_VIRTBND", "REG1", "2010", SGR_LINE, "2010", "2"))
    # L278-279: plus and minus the virtual flow of SOW 2 within its virtual capacity
    yrfr = gvalues(pt, "G_YRFR", 2)[("REG1", "WD")]
    virt = sgr_key("VAS_IRE", "REG1", "2030", "2030", SGR_LINE, "ACT", "WD", "EXP", "2")
    for (bd, sig) in (("LO", 1.0), ("UP", -1.0))
        row = sgr_row(pl, sgr_key("ES_GR_VIRTCAP", "REG1", "2030", SGR_LINE, "ELC", "WD", bd, "2030", "2"))
        @test sgr_near(row, Dict(virt => sig, sgr_key("VAS_XCAP", "REG1", "2030", SGR_LINE, "2") => -yrfr))
    end
    # L264-271 in 2005. The data are 0.3 and -0.7 at the nodes of REG1 and REG2 (and 0.5 for REG1's from REG2's end);
    # L62-63 take the larger size with the sign of 0.3-SIGN(0.5), so -0.5, and -0.7 stays
    row = sgr_row(pl, sgr_key("ES_GR_PTDFLO", "REG1", "2005", SGR_LINE, "ELC", "WD", "2005", "1"))
    s = -sign(row[sgr_key("VAS_IRE", "REG1", "2005", "2005", SGR_LINE, "ACT", "WD", "EXP", "1")])
    aux = Dict(c => s * x for (c, x) in row if startswith(c, "VAS_COMAUX("))
    near(a, b) = isapprox(a, b; atol=1e-9)        # L175 rounds the factors to 2^-32
    @test Set(keys(aux)) == Set(sgr_key("VAS_COMAUX", r, "2005", "ELC", "WD", "1") for r in ("REG1", "REG2"))
    @test near(aux[sgr_key("VAS_COMAUX", "REG1", "2005", "ELC", "WD", "1")], -0.5) && near(aux[sgr_key("VAS_COMAUX", "REG2", "2005", "ELC", "WD", "1")], -0.7)
    # L265-268: the virtual flow and the exports of ELC with one sign, the imports with the other
    ire = Dict(c => -s * x for (c, x) in row if startswith(c, "VAS_IRE(") && occursin(",ELC,", c))
    @test any(c -> occursin(",IMP,", c), keys(ire)) && any(c -> occursin(",EXP,", c), keys(ire))
    @test all(((c, x),) -> x ≈ (occursin(",IMP,", c) ? -1.0 : 1.0), ire)
    # L247: the virtual flow is free below
    bt = bnd_powerflo!(BoundTable(), pt)
    lo(t) = Set(k[end] for (k, v) in bt.recs["VAS_IRE"] if k[1:7] == ("REG1", t, t, SGR_LINE, "ACT", "WD", "EXP") && v == (-Inf, Inf))
    @test lo("2030") == Set(["1", "2", "3"]) && lo("2010") == Set(["1"])      # on the columns made: in stage 1 those of SOW 1
end
end
