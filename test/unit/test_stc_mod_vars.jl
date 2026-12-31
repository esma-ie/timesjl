# M1.3 change 74a: the variables of a stochastic model, mod_vars.mod L15-87 (v4.9.8) under SW_TAGS
# (stages.stc L12: `SET VAR 'VAS' SET SWD ',WW'`), src/ext/stc/mod_vars.jl.
#
# In CI: the declarations themselves, on the store of a model built from the demo12_stc input fixture.
# With TIMESJL_STC_REFERENCE set (the folder that holds the v4.9.8 references TIMES_Demo-demo12_stc*): the
# model generated from GAMS's pre-solve dump with these declarations, compared with GAMS's matrix
# (CONVERT export) family by family at 1e-9. That check covers the rows, right-hand sides and coefficients
# of the families that need the declarations and the SOW tags of change 73 and nothing else, and the names
# of their columns. It does not cover the objective, the bounds of the columns, the uncertain data, or the
# order of rows and columns: those are the later parts of change 74.

using TIMES: TimesModel, MOD_VARS, mod_vars_stc, mod_vars_stc!, getvar!, addterm!, GNum
import JuMP

const MV_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES")
mv_model(sw...) = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=merge(MV_SWITCHES, Dict(sw...)))

@testset "mod_vars.mod L15-87 under SW_TAGS: the declared list" begin
    v = mod_vars_stc()
    @test length(v) == length(MOD_VARS) == 33
    @test [s.line for s in v] == [s.line for s in MOD_VARS]                  # the order of the file
    @test [s.positive for s in v] == [s.positive for s in MOD_VARS]
    @test count(s -> startswith(s.name, "VAS_"), v) == 32 && !any(s -> startswith(s.name, "VAR_"), v)
    # `%VAR%_X(... %SWD%)`: VAS_X with WW after the indices of the deterministic line
    for (a, b) in zip(MOD_VARS, v)
        startswith(a.name, "VAR_") || continue
        @test b.name == "VAS_" * a.name[5:end] && b.domain == vcat(a.domain, ["WW"])
    end
    byname = Dict(s.name => s for s in v)
    @test byname["VAS_ACT"].domain == ["R", "ALLYEAR", "ALLYEAR", "P", "S", "WW"] && byname["VAS_ACT"].positive   # L19
    @test byname["VAS_IRE"].domain == ["R", "ALLYEAR", "ALLYEAR", "P", "C", "S", "IE", "WW"]                      # L22
    @test byname["VAS_OBJ"].domain == ["R", "OBV", "CUR", "WW"] && byname["VAS_OBJ"].positive                     # L65
    @test byname["VAS_UC"].domain == ["UC_N", "WW"] && !byname["VAS_UC"].positive                                 # L82
    @test byname["VAS_UCRTS"].domain == ["UC_N", "R", "T", "S", "WW"] && !byname["VAS_UCRTS"].positive            # L87
    # the three lines without a tag are the same in both modes (L67, L76, L77)
    @test byname["VAS_UPDEV"].domain == ["ALLSOW"] && byname["VAS_UPDEV"].positive
    @test isempty(byname["OBJZ"].domain) && !byname["OBJZ"].positive
    @test isempty(byname["VAS_EXPOBJ"].domain) && !byname["VAS_EXPOBJ"].positive
end

@testset "mod_vars_stc!: nothing without the stochastic tags" begin
    # no switch; SENSIS YES (maindrv.mod L34 gives STAGES `Yes`, and L66 is case-exact); STAGES YES beside SENSIS
    # YES (L34 comes after L33, so %STAGES% is `Yes` at L66: GAMS declares VAR_X); STAGES NO
    for sw in ((), ("SENSIS" => "YES",), ("STAGES" => "YES", "SENSIS" => "YES"), ("STAGES" => "NO",))
        tm = mv_model(sw...)
        @test !tm.tags.stochastic
        fam, order = copy(tm.vars.families), copy(tm.vars.order)
        @test mod_vars_stc!(tm) === tm
        @test tm.vars.order == order && keys(tm.vars.families) == keys(fam)
        @test all(tm.vars.families[n] === fam[n] for n in order)
        @test JuMP.name(getvar!(tm, "VAR_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL")) == "VAR_ACT(REG1,2005,2005,IMPDEMZ,ANNUAL)"
    end
end

@testset "the constructor declares VAS_X when %STAGES% is YES at maindrv.mod L66" begin
    # no explicit mod_vars_stc!: the call is in TimesModel(data; ...) (src/model/equations.jl), after the tags.
    # STAGES in any case (L33 is $IFI and writes YES); SPINES YES with no STAGES line (L35); SPINES beside SENSIS
    # (L35 after L34). In each GAMS declares VAS_X(..,WW) and no VAR_X.
    order = copy(mv_model().vars.order)
    for sw in (("STAGES" => "YES",), ("STAGES" => "yes",), ("STAGES" => "Yes",), ("STAGES" => "'YES'",),
               ("SPINES" => "YES",), ("SENSIS" => "YES", "SPINES" => "YES"))
        tm = mv_model(sw...)
        @test tm.tags.stochastic
        @test tm.vars.order == [startswith(n, "VAR_") ? "VAS_" * n[5:end] : n for n in order]
        @test !any(n -> startswith(n, "VAR_"), keys(tm.vars.families)) && all(haskey(tm.vars.families, n) for n in tm.vars.order)
        @test JuMP.name(getvar!(tm, "VAS_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL", "1")) == "VAS_ACT(REG1,2005,2005,IMPDEMZ,ANNUAL,1)"
        @test_throws KeyError getvar!(tm, "VAR_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL")
    end
end

@testset "mod_vars_stc!: a VAS_X declared by hand" begin
    # the family declared by hand is kept, and VAR_X still gives way: no VAR_X beside VAS_X
    tm = mv_model()
    spec = only(s for s in mod_vars_stc() if s.name == "VAS_ACT")
    tm.vars.families["VAS_ACT"] = TIMES.VarFamily(spec)
    push!(tm.vars.order, "VAS_ACT")
    mine = tm.vars.families["VAS_ACT"]
    tm.tags.stochastic = true
    mod_vars_stc!(tm)
    @test tm.vars.families["VAS_ACT"] === mine && !haskey(tm.vars.families, "VAR_ACT")
    @test !("VAR_ACT" in tm.vars.order) && count(==("VAS_ACT"), tm.vars.order) == 1
    @test !any(n -> startswith(n, "VAR_"), keys(tm.vars.families)) && all(haskey(tm.vars.families, n) for n in tm.vars.order)
    @test length(tm.vars.order) == length(tm.vars.families)
end

@testset "mod_vars_stc!: VAS_X(..., WW) in the place of VAR_X under STAGES YES" begin
    tm = mv_model("STAGES" => "YES")
    @test tm.tags.stochastic
    order = copy(mv_model().vars.order)                                                     # the deterministic declarations
    @test mod_vars_stc!(tm) === tm
    @test tm.vars.order == [startswith(n, "VAR_") ? "VAS_" * n[5:end] : n for n in order]   # same place in the order
    @test length(tm.vars.families) == length(order) && !any(n -> startswith(n, "VAR_"), keys(tm.vars.families))
    @test all(haskey(tm.vars.families, n) for n in tm.vars.order)
    # a declaration makes no column
    @test all(isempty(f.keys) for f in values(tm.vars.families)) && JuMP.num_variables(tm.model) == 0
    x = getvar!(tm, "VAS_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL", "2")
    @test JuMP.name(x) == "VAS_ACT(REG1,2005,2005,IMPDEMZ,ANNUAL,2)" && JuMP.lower_bound(x) == 0.0 && !JuMP.has_upper_bound(x)
    u = getvar!(tm, "VAS_UC", "OBJZ", "3")
    @test JuMP.name(u) == "VAS_UC(OBJZ,3)" && !JuMP.has_lower_bound(u) && !JuMP.has_upper_bound(u)
    @test_throws ArgumentError getvar!(tm, "VAS_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL")   # the SOW is an index
    @test_throws KeyError getvar!(tm, "VAR_ACT", "REG1", "2005", "2005", "IMPDEMZ", "ANNUAL")        # not declared, as in GAMS
    @test JuMP.name(getvar!(tm, "OBJZ")) == "OBJZ" && JuMP.name(getvar!(tm, "VAS_EXPOBJ")) == "VAS_EXPOBJ"
    @test JuMP.name(getvar!(tm, "VAS_UPDEV", "1")) == "VAS_UPDEV(1)"
    # a second call changes nothing
    fam, order2 = copy(tm.vars.families), copy(tm.vars.order)
    mod_vars_stc!(tm)
    @test tm.vars.order == order2 && all(tm.vars.families[n] === fam[n] for n in order2)
    # the tagged terms of the builders find their columns (sow_tags.jl): the row's own SOW for `%VAR%_X(.. %SOW%)`,
    # the node SOW of SW_TSW(SOW,T,W) for `%VART%_X(.. %SWS%)`
    tm.tags.sw_tsw[("2", "2010")] = ["1"]
    TIMES.set_sow!(tm, "2")
    e = JuMP.AffExpr(0.0)
    addterm!(e, GNum(2.0), tm, "VAR_NCAP", "REG1", "2020", "ELCNNNUC01")
    addterm!(e, GNum(3.0), tm, "VAR_NCAP", "REG1", "2010", "ELCNNNUC01"; at="2010")
    @test Dict(JuMP.name(k) => c for (k, c) in e.terms) ==
          Dict("VAS_NCAP(REG1,2020,ELCNNNUC01,2)" => 2.0, "VAS_NCAP(REG1,2010,ELCNNNUC01,1)" => 3.0)
    # the call comes before the first column: a deterministic store with a VAR_ column, its tags then set stochastic by hand
    tm2 = mv_model()
    getvar!(tm2, "VAR_CAP", "REG1", "2005", "ELCNNNUC01")
    tm2.tags.stochastic = true
    @test_throws ArgumentError mod_vars_stc!(tm2)
end

# Layer 2 by family against GAMS's matrix, from GAMS's pre-solve dump (local: TIMESJL_STC_REFERENCE).
if haskey(ENV, "TIMESJL_STC_REFERENCE")
    # generate!'s builders in its order (src/model/generate.jl), without the objective (eq_obj!, eqobj.mod: a
    # later part of change 74) and without the bounds (apply_bounds!, also later)
    mv_builders() = (TIMES.eq_actflo!, TIMES.eq_actbnd!, TIMES.eq_bndcom!, TIMES.eq_capact!, TIMES.eq_capvac!, TIMES.eq_cpt!,
                     TIMES.eq_cumcom!, TIMES.eq_cumflo!, TIMES.eq_combal!, TIMES.eq_flobnd!, TIMES.eq_flofr!, TIMES.eq_floshr!,
                     TIMES.eq_flomrk!, TIMES.eq_ire!, TIMES.eq_irebnd!, TIMES.eq_peak!, TIMES.eq_ptrans!, TIMES.eq_stgips!,
                     TIMES.eq_stgaux!, TIMES.eq_stgtss!, TIMES.eq_stgflo!, TIMES.eq_bndcst!, TIMES.eq_uc!, TIMES.eq_xbnd!,
                     TIMES.eq_blnd!, TIMES.eq_acteff!, TIMES.eq_caflac!, TIMES.eq_actups!, TIMES.eql_stgccl!, TIMES.eq_slsift!,
                     TIMES.eq_lducs!, TIMES.eq_damage!, TIMES.eq_ashar!, TIMES.eq_ucbet!, TIMES.eq_objbal!, TIMES.eq_rl!,
                     TIMES.eq_ucrtp!, TIMES.eq_ret!)
    # the families of eqobj.mod (the components L41-65, the objective L75-125), not generated here
    mv_objective = Set(["ES_OBJINV", "ES_OBJFIX", "ES_OBJSALV", "ES_OBJVAR", "ES_OBJELS", "ES_ROBJ", "ES_SOBJ", "EQ_EXPOBJ",
                        "EQ_UPDEV", "EQ_OBJ"])
    mv_fam = TIMES.Reference.family
    mv_eq(x, y) = x == y || isapprox(x, y; rtol=1e-9, atol=0.0)

    @testset "layer 2 by family, $c/$var" for c in ("stc", "stc3", "stclam", "stcext"), var in ("reduce_off", "as_run")
        dir = joinpath(ENV["TIMESJL_STC_REFERENCE"], "TIMES_Demo-demo12_" * c, var)
        sw = TIMES.run_switches(joinpath(dir, "raw", "tjl_convert.run"))
        tm = TimesModel(joinpath(dir, "presolve"); reduce=strip(get(sw, "REDUCE", "")) == "YES", switches=sw)
        @test tm.tags.stochastic
        mod_vars_stc!(tm)
        foreach(f -> f(tm), mv_builders())
        mine = TIMES.Reference.canonical_from_jump(tm.model)
        ref = TIMES.Reference.canonical_from_dump(joinpath(dir, "matrix"), joinpath(dir, "matrix_dictmap"))
        rows(lp) = (d = Dict{String,Set{String}}(); foreach(k -> push!(get!(() -> Set{String}(), d, mv_fam(k)), k), keys(lp.rows)); d)
        mr, gr = rows(mine), rows(ref)
        # every family of GAMS's matrix but the objective's is generated, and no other
        @test issubset(keys(mr), keys(gr)) && issubset(setdiff(keys(gr), keys(mr)), mv_objective)
        @test length(mr) >= 17
        # the same rows in each family
        badrows = [f for f in keys(mr) if mr[f] != gr[f]]
        @test isempty(badrows)
        # the same right-hand sides. One family is left out: ESG_COMBAL, whose right-hand side takes the uncertain
        # demand S_COM_PROJ (eqcombal.mod L109), a later part of change 74; its rows and coefficients are checked
        rhs = Dict{String,Int}()
        for (k, r) in mine.rows
            s = get(ref.rows, k, nothing)
            s === nothing && continue
            (mv_eq(r.lo, s.lo) && mv_eq(r.hi, s.hi)) || (rhs[mv_fam(k)] = get(rhs, mv_fam(k), 0) + 1)
        end
        @test isempty(setdiff(keys(rhs), ["ESG_COMBAL"]))
        @test_broken !haskey(rhs, "ESG_COMBAL")
        # the same coefficients, both ways, on the rows generated
        nbad = 0
        for (rc, v) in mine.coefs
            w = get(ref.coefs, rc, nothing)
            (w !== nothing && mv_eq(v, w)) || (nbad += 1; nbad <= 5 && println(c, "/", var, ": coefficient ", rc, " ", v, " vs ", w))
        end
        for (rc, w) in ref.coefs
            (haskey(mine.rows, rc[1]) && !haskey(mine.coefs, rc)) && (nbad += 1; nbad <= 5 && println(c, "/", var, ": only in GAMS ", rc, " ", w))
        end
        @test nbad == 0
        # every column made is one of GAMS's, all are VAS_ columns, and each family made has GAMS's number of columns
        cols(lp) = (d = Dict{String,Int}(); foreach(k -> d[mv_fam(k)] = get(d, mv_fam(k), 0) + 1, keys(lp.cols)); d)
        mc, gc = cols(mine), cols(ref)
        @test all(k -> haskey(ref.cols, k), keys(mine.cols)) && all(f -> startswith(f, "VAS_"), keys(mc))
        @test all(f -> mc[f] == gc[f], keys(mc))
        println("   ", c, "/", var, ": ", length(mr), " row families (", length(mine.rows), " rows, ", length(mine.coefs),
                " coefficients) and ", length(mc), " column families (", length(mine.cols), " columns) as in GAMS; ",
                "right-hand sides differ on ", get(rhs, "ESG_COMBAL", 0), " ESG_COMBAL rows (S_COM_PROJ, later); families: ",
                join(sort!(collect(keys(mr))), " "))
    end
end
