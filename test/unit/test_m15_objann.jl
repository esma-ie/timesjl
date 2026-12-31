# M1.5 change 11: the run option OBJANN YES, the annualised objective (src/model/eqobjann.jl).
# GAMS: eqobjann.tm, eqobjcst.tm (eqobj.mod L70), mod_equa.mod L31 and L49, maindrv.mod L33-36, v4.9.8.
#
# GAMS's rows are those of the crafted case demo12_objann (reference/dd/demo12_objann: the run file
# of demo12_objinv with OBJANN YES; GAMS 54.6.1, TIMES v4.9.8, as run), kept in
# demo12_objann_annrows.json (scripts/make_rows_fixture.jl): EQ_OBJ, EQ_OBJANN, EQ_ANNINV, EQ_ANNFIX
# and EQ_ANNVAR. TIMES.jl's rows come from the pre-solve fixture of demo12_objinv with the switch
# OBJANN set to YES and `eqobjann_prep!` run on it: the two runs have the same data up to eqobj.mod
# L70. The whole case and demo12_objannret (with early retirement), layers 1 to 3, are checked on the
# workstation (scripts/m13_probe.jl, scripts/m13_gate.jl --from-dd --solve).

using Test
using TIMES: TimesModel, generate!, eq_objvar!, eqobjann_prep!, eqobjann_prep_symbols, eqobjinv_prep_symbols,
             eqobsalv_prep_symbols, objann_on, objann_unported, gset, gparam, gset_opt, gparam_opt, UnportedError,
             annvar_dmas!, gput!
using TIMES.Reference: canonical_from_jump
import TOML, JSON, JuMP

let fx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_objinv"),
    variants = merge(Dict(v["prefix"] => v for v in TOML.parsefile(joinpath(FIXTURES, "variant_fixtures.toml"))["variant"]),
                     Dict(v["prefix"] => v for v in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]))

    model(prefix, f, sw=Dict{String,String}()) =
        TimesModel(joinpath(FIXTURES, prefix * "_presolve"); reduce=f["reduce"], switches=merge(f["switches"], sw))
    objinv(sw=Dict{String,String}()) = model("demo12_objinv", fx, sw)
    fam(r) = first(split(r, "("))
    # OBJ_PVT(R,T,CUR) of the row EQ_ANNVAR(R,T,CUR): the coefficient of VAR_ANNCST on its side of the row
    function pvt_anncst(tm, row)
        r, t, cur = split(row[length("EQ_ANNVAR(")+1:end-1], ",")
        only(Float64(v isa Number ? v : v.v) for (k, v) in gparam(tm, "OBJ_PVT").values if k[1] == r && k[2] == t && uppercase(k[3]) == cur)
    end

    @testset "the switch: \$IFI YES, and maindrv.mod L33-36" begin
        on(sw) = objann_on(objinv(sw))
        @test !on(Dict{String,String}())
        @test on(Dict("OBJANN" => "YES")) && on(Dict("OBJANN" => "yes")) && on(Dict("OBJANN" => "Yes"))
        @test !on(Dict("OBJANN" => "NO")) && !on(Dict("OBJANN" => "Y"))
        # L33, L35: STAGES or SPINES YES (any case) make %STAGES% 'YES', and L36 sets OBJANN to NO
        @test !on(Dict("OBJANN" => "YES", "STAGES" => "YES")) && !on(Dict("OBJANN" => "YES", "STAGES" => "yes"))
        @test !on(Dict("OBJANN" => "YES", "SPINES" => "YES"))
        # L34: SENSIS YES makes it 'Yes', which the case-exact L36 does not read; SPINES after it does
        @test on(Dict("OBJANN" => "YES", "SENSIS" => "YES"))
        @test !on(Dict("OBJANN" => "YES", "SENSIS" => "YES", "SPINES" => "YES"))
        # a run file's own STAGES value that is not YES in any case is left as it is
        @test on(Dict("OBJANN" => "YES", "STAGES" => "NO"))
    end

    @testset "without OBJANN YES nothing changes" begin
        tm = objinv()
        @test eqobjann_prep_symbols(tm) == String[]
        @test "SUM_OBJ" in eqobjinv_prep_symbols(tm) && "OBJ_SUMSI" in eqobsalv_prep_symbols(tm)
        so, si = gparam(tm, "SUM_OBJ"), gset(tm, "OBJ_SUMSI")
        @test eqobjann_prep!(tm) === tm
        @test gparam(tm, "SUM_OBJ") === so && gset(tm, "OBJ_SUMSI") === si
        @test isempty(gparam_opt(tm.data, "COEF_OBINV", 4).keys) && isempty(gset_opt(tm.data, "OBVANN", 1).keys)
        @test isempty(objann_unported(tm))
        generate!(tm)
        @test !haskey(tm.vars.families, "VAR_ANNCST")
        @test all(f -> haskey(tm.eqs.families, f), ("EQ_OBJINV", "EQ_OBJFIX", "EQ_OBJVAR", "EQ_OBJSALV"))
        @test !any(f -> haskey(tm.eqs.families, f), ("EQ_OBJANN", "EQ_ANNINV", "EQ_ANNFIX", "EQ_ANNVAR"))
        lp = canonical_from_jump(tm.model)
        @test (length(lp.rows), length(lp.cols), length(lp.coefs)) == (fx["rows"], fx["cols"], fx["nonzeros"])
    end

    @testset "the symbol lists under OBJANN YES (eqobjann.tm L17, L37, L100)" begin
        tm = objinv(Dict("OBJANN" => "YES"))
        @test !("SUM_OBJ" in eqobjinv_prep_symbols(tm)) && !("OBJ_SUMSI" in eqobsalv_prep_symbols(tm))
        @test issubset(["SUM_OBJ", "OBJ_SUMSI", "OBVANN", "COEF_OBINV", "COEF_OBFIX", "COEF_CRF"], eqobjann_prep_symbols(tm))
        off = objinv()
        @test setdiff(eqobjinv_prep_symbols(off), eqobjinv_prep_symbols(tm)) == ["SUM_OBJ"]
        @test setdiff(eqobsalv_prep_symbols(off), eqobsalv_prep_symbols(tm)) == ["OBJ_SUMSI"]
    end

    @testset "OBJANN YES on demo12_objinv: the data and the rows equal GAMS's of demo12_objann" begin
        doc = JSON.parsefile(joinpath(FIXTURES, "demo12_objann_annrows.json"))
        fams = ("EQ_OBJ", "EQ_OBJANN", "EQ_ANNINV", "EQ_ANNFIX", "EQ_ANNVAR")
        grows = Dict(String(r[1]) => (Float64(r[2]), Float64(r[3])) for r in doc["rows"])
        gcoefs = Dict((String(c[1]), String(c[2])) => Float64(c[3]) for c in doc["coefs"])
        @test length(grows) == 43 && length(gcoefs) == 2787
        @test [count(r -> fam(r) == f, keys(grows)) for f in fams] == [1, 6, 12, 12, 12]

        tm = objinv(Dict("OBJANN" => "YES"))
        eqobjann_prep!(tm)
        # L16-17, L100, and the record counts of GAMS's pre-solve dump of demo12_objann
        @test sort([k[1] for k in gset(tm, "OBVANN").keys]) == ["OBJFIX", "OBJINV", "OBJVAR"]
        @test sort(collect(keys(gparam(tm, "SUM_OBJ").values))) == [("OBJFIX", "OBJFIX"), ("OBJINV", "OBJINV"), ("OBJVAR", "OBJVAR")]
        @test isempty(gset(tm, "OBJ_SUMSI").keys) && isempty(gparam(tm, "COEF_CRF").keys)
        @test length(gparam(tm, "COEF_OBINV").keys) == 448 && length(gparam(tm, "COEF_OBFIX").keys) == 346
        generate!(tm)
        # mod_equa.mod L31 and L49
        @test !any(f -> haskey(tm.eqs.families, f), ("EQ_OBJINV", "EQ_OBJFIX", "EQ_OBJVAR", "EQ_OBJSALV"))
        lp = canonical_from_jump(tm.model)
        # GAMS's LP of demo12_objann, as run: 3,267 rows, 4,519 columns, 19,278 nonzeros
        @test (length(lp.rows), length(lp.cols), length(lp.coefs)) == (3267, 4519, 19278)
        @test !any(c -> occursin("OBJSAL", c), keys(lp.cols))
        @test count(c -> fam(c) == "VAR_ANNCST", keys(lp.cols)) == 36
        @test all(c -> lp.cols[c].lb == 0 && lp.cols[c].ub == Inf, [c for c in keys(lp.cols) if fam(c) == "VAR_ANNCST"])
        mrows = Dict(r => (x.lo, x.hi) for (r, x) in lp.rows if fam(r) in fams)
        mine = Dict(k => x for (k, x) in lp.coefs if fam(k[1]) in fams)
        @test keys(mrows) == keys(grows)
        @test all(r -> isapprox(mrows[r][1], grows[r][1]; rtol=1e-9, atol=1e-9) && isapprox(mrows[r][2], grows[r][2]; rtol=1e-9, atol=1e-9), keys(grows))
        @test keys(mine) == keys(gcoefs)
        @test all(k -> isapprox(mine[k], gcoefs[k]; rtol=1e-9), keys(gcoefs))
    end

    @testset "EQ_ANNVAR: the periods' bodies of eqobjvar.mod sum to EQ_OBJVAR's" begin
        # eqobjcst.tm L51 includes eqobjvar.mod with T controlled by the row: summed over the periods, the
        # left-hand sides are EQ_OBJVAR's. On fixtures whose variable costs reach more terms of the body than
        # demo12_objann does (dispatching, capacity-related flows, blending, storage, retirement).
        function whole(tm)
            eq_objvar!(tm)
            out = Dict{Tuple{NTuple{2,String},String},Float64}()
            for (k, con) in tm.eqs.families["EQ_OBJVAR"].refs
                f = JuMP.constraint_object(con).func
                for (v, c) in f.terms
                    startswith(JuMP.name(v), "VAR_OBJ(") || (out[(k, JuMP.name(v))] = c)
                end
                out[(k, "")] = -JuMP.normalized_rhs(con)
            end
            return out
        end
        function byperiod(tm)
            out = Dict{Tuple{NTuple{2,String},String},Float64}()
            n = eq_objvar!(tm; rows = function (body!)
                for (r, cur) in gset(tm, "RDCUR"), (t,) in gset(tm, "MILESTONYR")
                    lhs = JuMP.AffExpr(0.0)
                    body!(lhs, r, cur, t)
                    for (v, c) in lhs.terms
                        out[((r, cur), JuMP.name(v))] = get(out, ((r, cur), JuMP.name(v)), 0.0) + c
                    end
                    out[((r, cur), "")] = get(out, ((r, cur), ""), 0.0) + lhs.constant
                end
                7
            end)
            @test n == 7                                         # the result of `rows` is returned
            @test !haskey(tm.eqs.families, "EQ_OBJVAR")           # and no EQ_OBJVAR row is made
            return out
        end
        nterms = 0
        for prefix in ("demo12_objinv", "demo12_uc", "demo12_disp", "demo12_capflo", "demo12_capcom", "demo12_blnd",
                       "demo12_ips", "demo12_ls", "demo12_refit", "demo12_lev", "demo12_ipslin")
            f = prefix == "demo12_objinv" ? fx : variants[prefix]
            a, b = whole(model(prefix, f)), byperiod(model(prefix, f))
            filter!(p -> p.second != 0, a); filter!(p -> p.second != 0, b)
            @test keys(a) == keys(b)
            @test all(k -> isapprox(a[k], b[k]; rtol=1e-11), keys(a))
            nterms += length(a)
        end
        @test nterms > 5000
    end

    @testset "EQ_ANNVAR: the term of the demand aggregates (eqobjcst.tm L57-61)" begin
        yes = Dict("OBJANN" => "YES")
        ed = model("demo12_edagg", variants["demo12_edagg"], yes)
        # the expected coefficients, from MI_AGC's records (not from MI_DMAS, as `annvar_dmas!` loops)
        val(x) = x isa Number ? Float64(x) : Float64(x.v)
        P(n) = Dict(k => val(v) for (k, v) in gparam(ed, n).values)
        agc, esub, step, pvt, bprice = P("MI_AGC"), P("MI_ESUB"), P("COM_STEP"), P("COEF_PVT"), P("COM_BPRICE")
        dmas, varc, rcj = Set(gset(ed, "MI_DMAS").keys), gset(ed, "RTCS_VARC").keys, Set(gset(ed, "RCJ").keys)
        sig = Dict("LO" => 1.0, "UP" => -1.0)                                 # BDSIG (setglobs.gms L248; coef_obj.mod L186-189: L189 `1-2$BDUPX`)
        t1 = first(gset(ed, "MILESTONYR").keys)[1]
        @test !isempty(agc) && !any(k -> k[2] == t1, keys(agc))               # bnd_elas.mod L30: T(TT+1)
        expect = Dict{Tuple{String,String},Float64}()
        for ((r, t, com, c, j, b), a) in agc, (r2, t2, c2, s) in varc, (r3, cur) in gset(ed, "RDCUR").keys
            (r2 == r && t2 == t && c2 == c && r3 == r) || continue
            ((r, com, c) in dmas && haskey(sig, b) && get(esub, (r, t, com), 0.0) != 0 &&
             get(step, (r, c, b), 0.0) != 0 && (r, c, j, b) in rcj) || continue
            k = -sig[b] * pvt[(r, t)] * get(bprice, (r, t, c, s, cur), 0.0) * a
            k == 0 || (expect[("EQ_ANNVAR($r,$t,$(uppercase(cur)))", "VAR_ELAST($r,$t,$c,$s,$j,$b)")] = k)
        end
        @test length(expect) == 60 && !any(k -> occursin(",$t1,", k[1]), keys(expect))
        # the function alone: one period's terms, none in the first period, none without TIMESED YES
        f = annvar_dmas!(ed)
        r, cur = first(k for k in gset(ed, "RDCUR").keys if k[1] == "REG1")
        @test isempty(f(JuMP.AffExpr(0.0), r, t1, cur).terms)
        t2 = gset(ed, "MILESTONYR").keys[2][1]
        e2 = f(JuMP.AffExpr(0.0), r, t2, cur)
        @test length(e2.terms) == count(k -> occursin(",$t2,", k[1]), keys(expect)) > 0 && e2.constant == 0
        # the two conditions of L59-60, each on changed data
        nterms(tm, t) = length(annvar_dmas!(tm)(JuMP.AffExpr(0.0), r, t, cur).terms)
        @test nterms(ed, t2) == 12
        a = model("demo12_edagg", variants["demo12_edagg"], yes)             # $MI_ESUB(R,T,COM): no record in one period, MI_AGC kept
        gput!(a, "MI_ESUB", Dict(k => v for (k, v) in gparam(a, "MI_ESUB").values if k[2] != t2))
        @test nterms(a, t2) == 0 && nterms(a, gset(a, "MILESTONYR").keys[3][1]) == 12
        b = model("demo12_edagg", variants["demo12_edagg"], yes)             # $COM_STEP(R,C,BD): one component's LO steps
        gput!(b, "COM_STEP", Dict(k => v for (k, v) in gparam(b, "COM_STEP").values if k != ("REG1", "DRAP", "LO")))
        @test nterms(b, t2) == 9
        off = annvar_dmas!(model("demo12_edagg", variants["demo12_edagg"], merge(yes, Dict("TIMESED" => "NO"))))
        @test all(t -> isempty(off(JuMP.AffExpr(0.0), r, t[1], cur).terms), gset(ed, "MILESTONYR").keys)
        # in the generated model: on the side of VAR_ANNCST with the minus, so with the plus sign once
        # the row is written body - OBJ_PVT*VAR_ANNCST + term = 0 (canonical form: left minus right)
        ed = model("demo12_edagg", variants["demo12_edagg"], yes)
        eqobjann_prep!(ed)
        generate!(ed)
        lp = canonical_from_jump(ed.model)
        mine = Dict(k => x for (k, x) in lp.coefs if fam(k[1]) == "EQ_ANNVAR" && fam(k[2]) == "VAR_ELAST")
        @test keys(mine) == keys(expect)
        anncst(row) = lp.coefs[(row, replace(row, "EQ_ANNVAR(" => "VAR_ANNCST(OBJVAR,"))]
        # the sign is that of -OBJ_PVT*VAR_ANNCST's side reversed: term and VAR_ANNCST stand on the same side
        @test all(k -> isapprox(mine[k] / anncst(k[1]), expect[k] / pvt_anncst(ed, k[1]); rtol=1e-12), keys(expect))
        # EQ_OBJELS stays in the model (mod_equa.mod L30), with its own MI_AGC term (eqobjels.mod L28): D73
        @test any(k -> fam(k[1]) == "EQ_OBJELS" && fam(k[2]) == "VAR_ELAST", keys(lp.coefs))
    end

    @testset "what stays refused, each with its GAMS lines" begin
        msg(tm) = join(objann_unported(tm), "; ")
        yes = Dict("OBJANN" => "YES")
        @test isempty(objann_unported(objinv(yes)))
        @test occursin("maindrv.mod L34", msg(objinv(merge(yes, Dict("SENSIS" => "YES")))))
        @test occursin("stepped run", msg(objinv(merge(yes, Dict("TIMESTEP" => "20")))))
        dam = model("demo12_dam", variants["demo12_dam"], yes)
        @test occursin("eqobjcst.tm L55-56", msg(dam))
        @test_throws UnportedError eqobjann_prep!(dam)
        @test_throws UnportedError generate!(dam)
        # M1.5 change 22 b: a demand aggregate with MI_ESUB is translated (`annvar_dmas!`); one without stays refused
        ed = model("demo12_edagg", variants["demo12_edagg"], yes)
        @test isempty(objann_unported(ed))
        gput!(ed, "MI_ESUB", empty(gparam(ed, "MI_ESUB").values))
        @test occursin("eqobjcst.tm L57-61", msg(ed)) && occursin("no MI_ESUB", msg(ed))
        @test_throws UnportedError eqobjann_prep!(ed)
        ed = model("demo12_edagg", variants["demo12_edagg"], yes)
        # an EPS record is an MI_ESUB record, as in GAMS (`$MI_ESUB` holds for EPS; ABS(EPS) is EPS, pp_micro.mod L39):
        # not refused, and the term is generated
        gput!(ed, "MI_ESUB", Dict(k => 0.0 for k in keys(gparam(ed, "MI_ESUB").values)))
        @test isempty(objann_unported(ed))
        let f = annvar_dmas!(ed), (r, cur) = first(k for k in gset(ed, "RDCUR").keys if k[1] == "REG1")
            @test sum(length(f(JuMP.AffExpr(0.0), r, t[1], cur).terms) for t in gset(ed, "MILESTONYR").keys) == 60
        end
        # elastic demands without a demand aggregate are not refused (EQ_OBJELS stays in the model, mod_equa.mod L30)
        @test isempty(objann_unported(model("demo12_ed", variants["demo12_ed"], yes)))
        # under STAGES or SPINES OBJANN is NO (maindrv.mod L36): nothing of this file is asked for
        @test isempty(objann_unported(objinv(merge(yes, Dict("SPINES" => "YES", "TIMESTEP" => "20")))))
    end
end
