# M1.3 change 74a: the variables of a stochastic model, mod_vars.mod L15-87 (v4.9.8) under SW_TAGS
# (stages.stc L12: `SET VAR 'VAS' SET SWD ',WW'`), src/ext/stc/mod_vars.jl.
#
# In CI: the declarations themselves, on the store of a model built from the demo12_stc input fixture.
# With TIMESJL_STC_REFERENCE set (the folder that holds the v4.9.8 references TIMES_Demo-demo12_stc*): the
# model generated from GAMS's pre-solve dump with these declarations, compared with GAMS's matrix
# (CONVERT export) family by family at 1e-9. That check covers the rows, right-hand sides and coefficients
# of every family of the four cases, with the uncertain demand of change 74b (S_COM_PROJ, eqcombal.mod L109)
# and the objective of change 74c (eqobj*.mod: OBJ_SIC, S_COM_TAX, the stochastic objective), and the names
# of all columns. It does not cover the bounds of the columns or the order of rows and columns, nor the
# uncertain data no case reaches: those are the later parts of change 74.

using TIMES: TimesModel, MOD_VARS, mod_vars_stc, mod_vars_stc!, getvar!, addterm!, GNum
import JuMP

const MV_SWITCHES = Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES")
mv_model(sw...) = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=merge(MV_SWITCHES, Dict(sw...)))

# mod_vars.mod L15-87 (v4.9.8) under SW_TAGS, taken from the text of the file and not from `MOD_VARS`:
# line, name, POSITIVE, domain (`%SWD%` is `,WW`, stages.stc L12)
const MV_GAMS = [
    (19, "VAS_ACT", true, "R,ALLYEAR,ALLYEAR,P,S,WW"),
    (20, "VAS_CAP", true, "R,ALLYEAR,P,WW"),
    (21, "VAS_FLO", true, "R,ALLYEAR,ALLYEAR,P,C,S,WW"),
    (22, "VAS_IRE", true, "R,ALLYEAR,ALLYEAR,P,C,S,IE,WW"),
    (23, "VAS_NCAP", true, "R,ALLYEAR,P,WW"),
    (28, "VAS_COMNET", true, "R,ALLYEAR,C,S,WW"),
    (29, "VAS_COMPRD", true, "R,ALLYEAR,C,S,WW"),
    (30, "VAS_ELAST", true, "R,ALLYEAR,C,S,J,BD,WW"),
    (31, "VAS_DEM", true, "R,MILESTONYR,C,WW"),
    (36, "VAS_CUMCOM", true, "R,C,COM_VAR,ALLYEAR,ALLYEAR,WW"),
    (37, "VAS_CUMFLO", true, "R,P,C,ALLYEAR,ALLYEAR,WW"),
    (38, "VAS_CUMCST", true, "R,ALLYEAR,ALLYEAR,COSTAGG,CUR,WW"),
    (43, "VAS_SIN", true, "R,ALLYEAR,ALLYEAR,P,C,S,WW"),
    (44, "VAS_SOUT", true, "R,ALLYEAR,ALLYEAR,P,C,S,WW"),
    (49, "VAS_BLND", true, "R,ALLYEAR,COM,COM,WW"),
    (50, "VAS_DAM", true, "R,T,C,BD,J,WW"),
    (51, "VAS_RCAP", true, "R,ALLYEAR,LL,P,WW"),
    (52, "VAS_SCAP", true, "R,ALLYEAR,LL,P,WW"),
    (53, "VAS_UPS", true, "R,ALLYEAR,ALLYEAR,P,S,L,WW"),
    (54, "VAS_UPT", true, "R,ALLYEAR,ALLYEAR,P,S,UPT,WW"),
    (55, "VAS_UDP", true, "R,ALLYEAR,ALLYEAR,P,S,L,WW"),
    (56, "VAS_RLD", true, "R,T,S,ITEM,WW"),
    (65, "VAS_OBJ", true, "R,OBV,CUR,WW"),
    (66, "VAS_OBJELS", true, "R,BD,CUR,WW"),
    (67, "VAS_UPDEV", true, "ALLSOW"),
    (76, "OBJZ", false, ""),
    (77, "VAS_EXPOBJ", false, ""),
    (82, "VAS_UC", false, "UC_N,WW"),
    (83, "VAS_UCR", false, "UC_N,R,WW"),
    (84, "VAS_UCT", false, "UC_N,T,WW"),
    (85, "VAS_UCRT", false, "UC_N,R,T,WW"),
    (86, "VAS_UCTS", false, "UC_N,T,S,WW"),
    (87, "VAS_UCRTS", false, "UC_N,R,T,S,WW"),
]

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
    # every line against the text of mod_vars.mod (MV_GAMS, above)
    for (s, g) in zip(v, MV_GAMS)
        @test (s.line, uppercase(s.name), s.positive, join(s.domain, ",")) == g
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

# %STAGES% at maindrv.mod L66 for (STAGES, SPINES) => SENSIS in the order of MV_VALUES, from a compile-only
# GAMS 54.6.1 run of each of the 125 cases: initmty.mod L435-437 with initmty.stc L10, then maindrv.mod L33-36
# and L65-67 with stages.stc L12-16 and setglobs.gms L348 (v4.9.8). `S`: YES, %VAR% is VAS; `y`: Yes, %VAR% is
# VAR (a SENSIS run); `-`: not YES in any case, %VAR% is VAR. "'YES'" is a value that keeps its quotes in GAMS
# (`$SET STAGES "'YES'"`); `$SET STAGES 'YES'` gives YES there.
const MV_VALUES = [nothing, "YES", "yes", "'YES'", "NO"]
const MV_STAGES = [
    (nothing, nothing) => "-yyy-",
    (nothing, "YES") => "SSSSS",
    (nothing, "yes") => "SSSSS",
    (nothing, "'YES'") => "SSSSS",
    (nothing, "NO") => "-yyy-",
    ("YES", nothing) => "SyyyS",
    ("YES", "YES") => "SSSSS",
    ("YES", "yes") => "SSSSS",
    ("YES", "'YES'") => "SSSSS",
    ("YES", "NO") => "SyyyS",
    ("yes", nothing) => "SyyyS",
    ("yes", "YES") => "SSSSS",
    ("yes", "yes") => "SSSSS",
    ("yes", "'YES'") => "SSSSS",
    ("yes", "NO") => "SyyyS",
    ("'YES'", nothing) => "SyyyS",
    ("'YES'", "YES") => "SSSSS",
    ("'YES'", "yes") => "SSSSS",
    ("'YES'", "'YES'") => "SSSSS",
    ("'YES'", "NO") => "SyyyS",
    ("NO", nothing) => "-yyy-",
    ("NO", "YES") => "SSSSS",
    ("NO", "yes") => "SSSSS",
    ("NO", "'YES'") => "SSSSS",
    ("NO", "NO") => "-yyy-",
]
mv_sw(st, sp, se) = Dict{String,String}(n => v for (n, v) in ("STAGES" => st, "SPINES" => sp, "SENSIS" => se) if v !== nothing)
# the text of what `f(tm)` refuses, "" when it refuses nothing
mv_refusal(f, tm) = try (f(tm); "") catch e; e isa TIMES.UnportedError ? sprint(showerror, e) : rethrow() end

@testset "a stochastic run is tagged and refused on the same switches (125 GAMS cases)" begin
    @test length(MV_STAGES) == 25 && allunique(first.(MV_STAGES))
    data = TIMES.DumpData(joinpath(FIXTURES, "demo12_stc_input"))
    on(v) = v in ("YES", "yes", "'YES'")
    for ((st, sp), row) in MV_STAGES, (se, g) in zip(MV_VALUES, row)
        sw = mv_sw(st, sp, se)
        tm = TimesModel(data; switches=merge(MV_SWITCHES, sw))
        @testset "STAGES $st, SPINES $sp, SENSIS $se" begin
            # the tags and %STAGES% are GAMS's
            @test tm.tags.stochastic == (g == 'S')
            @test TIMES.stages_switch(sw) == Dict('S' => "YES", 'y' => "Yes", '-' => "")[g]
            @test haskey(tm.vars.families, "VAS_ACT") == (g == 'S') && haskey(tm.vars.families, "VAR_ACT") == (g != 'S')
            # the four refusals: whenever %STAGES% is YES in any case, so always under the tags, and only then
            fams = [(x.family, x.why) for x in TIMES.untranslated_families(tm) if startswith(x.family, "(variant S")]
            @test fams == vcat(g == '-' ? [] : [("(variant STAGES)", "switch STAGES = YES")],
                               on(sp) ? [("(variant SPINES)", "switch SPINES = YES")] : [])
            @test occursin("stochastic objective (STAGES)", mv_refusal(TIMES.objective_unported, tm)) == (g != '-')
            @test occursin("stochastic bounds (STAGES)", mv_refusal(TIMES.bounds_unported, tm)) == (g != '-')
            @test TIMES.init_ext_vda_unported(tm) ==
                  vcat(on(st) ? ["init_ext.vda L133 (STAGES YES)"] : String[],
                       ["maindrv.mod L33-36 ($n YES: the stochastic extension)" for (n, v) in (("SPINES", sp), ("SENSIS", se)) if on(v)])
            # the other readers of maindrv.mod L33-35, on every value: `stages_stc`, and `objann_on` (L36)
            @test TIMES.stages_stc(tm) == Dict('S' => "YES", 'y' => "Yes", '-' => "")[g]
            tm.switches["OBJANN"] = "YES"
            @test TIMES.objann_on(tm) == (g != 'S')
        end
    end
end

# A value that keeps its quotes, or has blanks, as GAMS holds it after the `$SET`: does `$IFI %X% == YES` (maindrv.mod
# L33-35) take it as YES, and does the case-exact `$IF %X% == YES`? From a compile-only GAMS 54.6.1 run of each, for
# each of STAGES, SPINES and SENSIS. A value that starts with a quote without its partner (`'YES`) does not compile.
# The two rows with two pairs are not from a `$SET`: GAMS could not be made to hold either value with one (return code
# 2), nor `'"YES"'` through a `--STAGES=` argument. For them the text was written literally into the `$IFI` and `$IF`
# lines, which gives false for both.
const MV_QUOTED = [
    "' YES'" => (false, false), "'YES '" => (false, false), "\" YES\"" => (false, false),      # a blank inside
    "\"YES \"" => (false, false), "' YES '" => (false, false), " ' YES' " => (false, false),
    "'\"YES\"'" => (false, false), "\"'YES'\"" => (false, false),                           # two pairs
    "YES'" => (false, false), "YES\"" => (false, false),                                      # no partner
    "''" => (false, false), " " => (false, false), "" => (false, false),
    "'YES'" => (true, true), "\"YES\"" => (true, true), "'yes'" => (true, false),
    " 'YES'" => (true, true), "'YES' " => (true, true), " \"YES\" " => (true, true),           # blanks outside
    " YES" => (true, true), "YES " => (true, true), " yes " => (true, false),
    # a tab: GAMS has blanks for it where it reads the line of the run file (2 Jan 2027)
    "YES\t" => (true, true), "yes\t" => (true, false), "\tYES" => (true, true), "\tYES\t" => (true, true),
    "YES \t" => (true, true), "YES\t " => (true, true), "\t YES" => (true, true), " \tYES" => (true, true),
    "'YES'\t" => (true, true), "\t'YES'" => (true, true), "\"YES\"\t" => (true, true), "\t\"YES\"" => (true, true),
    "'YES\t'" => (false, false), "'\tYES'" => (false, false), "\"YES\t\"" => (false, false), "\"\tYES\"" => (false, false),
    "NO\t" => (false, false), "\t" => (false, false),
    # a no-break space is no blank: not YES, and GAMS goes on
    "YES\u00a0" => (false, false), "\u00a0YES" => (false, false),
]

@testset "one of STAGES, SPINES, SENSIS with its quotes kept" begin
    data = TIMES.DumpData(joinpath(FIXTURES, "demo12_stc_input"))
    for n in ("STAGES", "SPINES", "SENSIS"), (v, (ifi, exact)) in MV_QUOTED
        @testset "$n = [$v]" begin
            sw = Dict(n => v)
            tm = TimesModel(data; switches=merge(MV_SWITCHES, sw))
            stages = !ifi ? "" : n == "SENSIS" ? "Yes" : "YES"                                # L33-35
            @test TIMES.switch_yes(sw, n) == TIMES.yes_ifi(sw, n) == ifi
            @test TIMES.gif_equal(v, "YES") == exact
            @test TIMES.stages_switch(sw) == stages
            @test TIMES.stages_stc(tm) == stages
            @test TIMES.sensis_stc(tm) == (n == "SENSIS" && exact)                            # stages.stc L16, L220: $IF
            @test TIMES.mxpar_stc(tm).prc_dynucmx == (n == "SPINES" && ifi)                   # recurrin.stc L21-25
            @test tm.tags.stochastic == (stages == "YES")
            @test haskey(tm.vars.families, "VAS_ACT") == (stages == "YES")
            # the four refusals
            fams = [x.family for x in TIMES.untranslated_families(tm) if startswith(x.family, "(variant S")]
            @test fams == (!ifi ? String[] : n == "SPINES" ? ["(variant STAGES)", "(variant SPINES)"] : ["(variant STAGES)"])
            @test occursin("stochastic objective (STAGES)", mv_refusal(TIMES.objective_unported, tm)) == ifi
            @test occursin("stochastic bounds (STAGES)", mv_refusal(TIMES.bounds_unported, tm)) == ifi
            @test TIMES.init_ext_vda_unported(tm) == (!ifi ? String[] : n == "STAGES" ? ["init_ext.vda L133 (STAGES YES)"] :
                                                      ["maindrv.mod L33-36 ($n YES: the stochastic extension)"])
        end
    end
end

@testset "generate! refuses a quoted STAGES or SPINES" begin
    # "\"YES\"": what `run_switches` reads from `$SET STAGES "YES"`, which is YES in GAMS
    for sw in (("STAGES" => "'YES'",), ("STAGES" => "\"YES\"",), ("SPINES" => "'YES'",), ("SPINES" => "\"YES\"",),
               ("STAGES" => " YES",), ("STAGES" => "'YES'", "OBJANN" => "YES"), ("STAGES" => "NO", "SPINES" => "'yes'"))
        tm = mv_model(sw...)
        @test tm.tags.stochastic
        @test occursin("(variant S", mv_refusal(TIMES.generate!, tm))
        @test isempty(tm.eqs.order)                      # refused before the first row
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
    # generate!'s builders in its order (src/model/generate.jl), the objective by `objective_rows!` (`eq_obj!`
    # without its refusal of STAGES), and without the bounds (apply_bounds!, a later part of change 74)
    mv_builders() = (TIMES.objective_rows!, TIMES.eq_actflo!, TIMES.eq_actbnd!, TIMES.eq_bndcom!, TIMES.eq_capact!, TIMES.eq_capvac!, TIMES.eq_cpt!,
                     TIMES.eq_cumcom!, TIMES.eq_cumflo!, TIMES.eq_combal!, TIMES.eq_flobnd!, TIMES.eq_flofr!, TIMES.eq_floshr!,
                     TIMES.eq_flomrk!, TIMES.eq_ire!, TIMES.eq_irebnd!, TIMES.eq_peak!, TIMES.eq_ptrans!, TIMES.eq_stgips!,
                     TIMES.eq_stgaux!, TIMES.eq_stgtss!, TIMES.eq_stgflo!, TIMES.eq_bndcst!, TIMES.eq_uc!, TIMES.eq_xbnd!,
                     TIMES.eq_blnd!, TIMES.eq_acteff!, TIMES.eq_caflac!, TIMES.eq_actups!, TIMES.eql_stgccl!, TIMES.eq_slsift!,
                     TIMES.eq_lducs!, TIMES.eq_damage!, TIMES.eq_ashar!, TIMES.eq_ucbet!, TIMES.eq_objbal!, TIMES.eq_rl!,
                     TIMES.eq_ucrtp!, TIMES.eq_ret!)
    # the rows of eqobj.mod in every case (the components L41-65, the objective L75-125); EQ_UPDEV with SW_LAMBDA only
    mv_objective = ["ES_OBJINV", "ES_OBJFIX", "ES_OBJSALV", "ES_OBJVAR", "ES_ROBJ", "ES_SOBJ", "EQ_EXPOBJ", "EQ_OBJ"]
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
        # every family of GAMS's matrix is generated, and no other
        @test keys(mr) == keys(gr) && issubset(mv_objective, keys(mr)) && haskey(mr, "EQ_UPDEV") == (c == "stclam")
        @test length(mr) >= 25
        # the same rows in each family
        badrows = [f for f in keys(mr) if mr[f] != gr[f]]
        @test isempty(badrows)
        # the same right-hand sides; ESG_COMBAL's holds the uncertain demand S_COM_PROJ (eqcombal.mod L109-110,
        # `com_proj_stc`: M1.3 change 74b)
        rhs = Dict{String,Int}()
        for (k, r) in mine.rows
            s = get(ref.rows, k, nothing)
            s === nothing && continue
            (mv_eq(r.lo, s.lo) && mv_eq(r.hi, s.hi)) || (rhs[mv_fam(k)] = get(rhs, mv_fam(k), 0) + 1)
        end
        isempty(rhs) || println(c, "/", var, ": right-hand sides differ in ", rhs)
        @test isempty(rhs)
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
        # the columns are GAMS's, by name, both ways: all VAS_ but OBJZ
        cols(lp) = (d = Dict{String,Int}(); foreach(k -> d[mv_fam(k)] = get(d, mv_fam(k), 0) + 1, keys(lp.cols)); d)
        mc = cols(mine)
        @test isempty(setdiff(keys(mine.cols), keys(ref.cols))) && isempty(setdiff(keys(ref.cols), keys(mine.cols)))
        @test all(f -> startswith(f, "VAS_") || f == "OBJZ", keys(mc))
        @test issubset(("VAS_OBJ", "VAS_UC", "VAS_UCR", "VAS_EXPOBJ", "OBJZ"), keys(mc)) && haskey(mc, "VAS_UPDEV") == (c == "stclam")
        println("   ", c, "/", var, ": ", length(mr), " row families (", length(mine.rows), " rows, ", length(mine.coefs),
                " coefficients) and ", length(mc), " column families (", length(mine.cols), " columns) as in GAMS; ",
                "families: ",
                join(sort!(collect(keys(mr))), " "))
    end
end
