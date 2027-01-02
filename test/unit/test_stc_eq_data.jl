# M1.3 change 74b: the uncertain demand projection in the commodity balance and the peak equation,
# eqcombal.mod L109-110 and eqpeak.mod L81-82, v4.9.8 (`com_proj_stc`, src/ext/stc/eq_data.jl).
#
# In CI: the factor itself, on demo12_stc and demo12_stc3 taken from their input fixtures through
# TIMES.jl's own steps to the coef checkpoint (as test_stc_stages.jl does), with the SOW tags set by hand,
# and the branches no crafted case reaches on states set by hand. The values are the multipliers of the
# cases' DD files (reference/dd/demo12_stc/stc.dd, reference/dd/demo12_stc3/stc3.dd). And its use in the two
# builders: the right-hand sides of the ES_COMBAL and ES_PEAK rows of DTCAR in REG1 on demo12_stc, against those
# multipliers times COM_PROJ. DTCAR is made a peak commodity by hand for that: no crafted case has an
# uncertain demand on one, so the peak line has not been compared with GAMS (U34).
# Against GAMS: the right-hand sides of ESG_COMBAL in the family test of test_stc_mod_vars.jl
# (TIMESJL_STC_REFERENCE), which pass with this factor on demo12_stc, stc3, stclam and stcext.

using TIMES: TimesModel, PRESOLVE_STEPS, stages_stc!, com_proj_stc, set_sow!, gvalues, gmembers, gput!, GNum, GEPS,
             sow_tags, mod_vars_stc!, eq_combal!, eq_peak!, eqfamily
import JuMP

"demo12_<case> at the coef checkpoint by TIMES.jl's own steps, STAGES set from prep_ext on, then stages.stc."
function eqd_state(case)
    tm = TimesModel(joinpath(FIXTURES, "demo12_" * case * "_input");
                    switches=Dict("OBJ" => "MOD", "VDA" => "YES", "DSCAUTO" => "YES", "REDUCE" => "YES", "VAR_UC" => "NO", "XTQA" => "YES"))
    for (_, n, f) in PRESOLVE_STEPS
        n == "coef_cpt" && break
        n == "prep_ext" && (tm.switches["STAGES"] = "YES")
        f(tm)
    end
    stages_stc!(tm)
    return tm
end
"The factor for the row's SOW `w`, with the stochastic tags."
eqd_f(tm, w, r, t, c) = (tm.tags.stochastic = true; set_sow!(tm, w); com_proj_stc(tm)(r, t, c))

@testset "com_proj_stc: nothing without the stochastic tags" begin
    tm = TimesModel(joinpath(FIXTURES, "demo12_stc_input"); switches=Dict("OBJ" => "MOD", "VDA" => "YES"))
    @test com_proj_stc(tm) === nothing
end

@testset "com_proj_stc on demo12_stc: one uncertain stage" begin
    tm = eqd_state("stc")
    # stage 2 starts in 2020; S_COM_PROJ(REG1,2030,DTCAR,2,1) = 1.1, (..,2,3) = 0.92, interpolated over the periods
    @test eqd_f(tm, "1", "REG1", "2030", "DTCAR") == GNum(1.1)
    @test eqd_f(tm, "3", "REG1", "2030", "DTCAR") == GNum(0.92)
    @test eqd_f(tm, "2", "REG1", "2030", "DTCAR") == GNum(1.0)        # no multiplier for SOW 2: a product over nothing
    @test eqd_f(tm, "1", "REG1", "2050", "DTCAR") == GNum(1.2)
    @test eqd_f(tm, "1", "REG1", "2050", "DRSH") == GNum(1.15)
    @test eqd_f(tm, "1", "REG1", "2015", "DTCAR") == GNum(1.0)        # before stage 2: SW_MAP(2015,'1',J,WW) has stage 1 only
    @test eqd_f(tm, "1", "REG2", "2030", "DTCAR") == GNum(1.0)        # no record for REG2
    # the order of two factors and an EPS record: a multiplier at stage 1 beside the one at stage 2
    x = gvalues(tm, "S_COM_PROJ", 5)
    x[("REG1", "2030", "DTCAR", "1", "1")] = 3.0
    gput!(tm, "S_COM_PROJ", x); delete!(tm.cache, "COM_PROJ_STC")
    @test eqd_f(tm, "1", "REG1", "2030", "DTCAR") == GNum(3.0) * GNum(1.1)
    @test eqd_f(tm, "3", "REG1", "2030", "DTCAR") == GNum(3.0) * GNum(0.92)   # stage 1 is shared: SW_MAP(T,'3','1','1')
    @test eqd_f(tm, "2", "REG1", "2030", "DTCAR") == GNum(3.0)
    x[("REG1", "2030", "DTCAR", "2", "3")] = 0.0                              # an EPS record counts and makes the product EPS
    gput!(tm, "S_COM_PROJ", x); delete!(tm.cache, "COM_PROJ_STC")
    @test eqd_f(tm, "3", "REG1", "2030", "DTCAR") === GEPS
end

@testset "com_proj_stc under the deterministic tags (SENSIS): no factor, left to change 76" begin
    # GAMS has the factor in a SENSIS run too ($IFI); it then depends on the set SOW in each model of the loop
    # (solve.stc L49, L82, L99). Not translated: the builders, called one by one, give the deterministic term, and
    # a SENSIS run is refused (init_ext_vda_unported, untranslated_families)
    tm = eqd_state("stc")
    @test !tm.tags.stochastic
    @test com_proj_stc(tm) === nothing
end

@testset "com_proj_stc on demo12_stc3: three stages" begin
    tm = eqd_state("stc3")
    # S_COM_PROJ(REG1,2020,DRSH,2,2) = 1.05 (stage 2 from 2015), (REG1,2030,DTCAR,3,1) = 1.1, (..,3,2) = 0.95 (stage 3 from 2030)
    # four SOWs: the children of the second parent are copies of the first's (SW_COPY), so the stage 3 multipliers of
    # SOW 1 and 2 also apply to SOW 3 and 4; the stage 2 multiplier of original SOW 2 applies to the second parent,
    # which is SOW 3 while stage 2 lasts (2015, 2020) and SOW 3 and 4 from 2030
    @test [k[1] for k in sort!(collect(gmembers(tm, "SOW", 1)))] == ["1", "2", "3", "4"]
    @test [eqd_f(tm, w, "REG1", "2030", "DTCAR").v for w in ("1", "2", "3", "4")] == [1.1, 0.95, 1.1, 0.95]
    @test [eqd_f(tm, w, "REG1", "2020", "DRSH").v for w in ("1", "2", "3", "4")] == [1.0, 1.0, 1.05, 1.0]
    @test [eqd_f(tm, w, "REG1", "2030", "DRSH").v for w in ("1", "2", "3", "4")] == [1.0, 1.0, 1.05, 1.05]
    @test all(w -> eqd_f(tm, w, "REG1", "2010", "DRSH") == GNum(1.0), ("1", "2", "3", "4"))   # stage 1 only
end

"""
demo12_stc at the coef checkpoint with the stochastic tags and the VAS_ variables, ready for the two builders, cut
down to the commodity DTCAR of REG1: its balance rows, and one peak row per period and SOW (COM_PKTS by hand, at
ANNUAL, DTCAR's own timeslice level). RD_AGG and RD_SHAR give both right-hand sides the term
RD_SHAR(R,T,DRSH,DTCAR)*VAS_COMPRD(R,T,DRSH,'ANNUAL',SOW), which stands beside COM_PROJ in the same bracket: the
column the peak row needs to exist, and a term the multiplier must leave alone.
"""
function eqd_rows_state()
    tm = eqd_state("stc")
    tags = sow_tags(tm.data, tm.switches)                # as the constructor makes them, now that stages.stc has run
    foreach(f -> setfield!(tm.tags, f, getfield(tags, f)), fieldnames(typeof(tags)))
    mod_vars_stc!(tm)
    gput!(tm, "RCS_COMBAL", Set(k for k in gmembers(tm, "RCS_COMBAL", 5) if k[1] == "REG1" && k[3] == "DTCAR"))
    gput!(tm, "COM_PKTS", Set([("REG1", "DTCAR", "ANNUAL")]))
    gput!(tm, "RD_AGG", Set([("REG1", "DRSH")]))
    gput!(tm, "MI_DMAS", Set([("REG1", "DRSH", "DTCAR")]))
    gput!(tm, "RD_SHAR", Dict(("REG1", t, "DRSH", "DTCAR") => 0.25 for (t,) in gmembers(tm, "MILESTONYR", 1)))
    return tm
end

@testset "the factor in the rows of eq_combal! and eq_peak!: demo12_stc, DTCAR in REG1" begin
    tm = eqd_rows_state()
    @test tm.tags.stochastic
    # the (period, SOW) pairs of the tree (stc.dd: stage 2 from 2020 with three SOWs) and the multiplier of each:
    # S_COM_PROJ(REG1,2030,DTCAR,2,1) = 1.1, (..2050..,2,1) = 1.2, (..2030..,2,3) = 0.92; the first value holds before
    # 2030 and the last after it, SOW 2 has none, and before stage 2 no multiplier applies
    mult = Dict(("2005", "1") => 1.0, ("2010", "1") => 1.0, ("2015", "1") => 1.0,
                ("2020", "1") => 1.1, ("2020", "2") => 1.0, ("2020", "3") => 0.92,
                ("2030", "1") => 1.1, ("2030", "2") => 1.0, ("2030", "3") => 0.92,
                ("2050", "1") => 1.2, ("2050", "2") => 1.0, ("2050", "3") => 0.92)
    proj = gvalues(tm, "COM_PROJ", 3)
    @test all(gvalues(tm, "COM_FR", 4)[("REG1", t, "DTCAR", "ANNUAL")] == 1.0 for (t, _) in keys(mult))
    @test gvalues(tm, "RS_FR", 3)[("REG1", "ANNUAL", "ANNUAL")] == 1.0        # the other factor of the peak row's demand
    @testset "$eq" for (eq, f!) in (("ESG_COMBAL", tm -> eq_combal!(tm, "G", "LO", "BAL")), ("ES_PEAK", eq_peak!))
        @test f!(tm) == length(mult)
        fam = eqfamily(tm.eqs, eq)
        @test Set((k[2], k[end]) for k in fam.keys) == Set(keys(mult))
        for ((t, w), m) in sort!(collect(mult); by=first)
            row = fam.refs[("REG1", t, "DTCAR", "ANNUAL", t, w)]              # %SWT%: ,SW_T(T,SOW)
            @test JuMP.normalized_rhs(row) ≈ m * proj[("REG1", t, "DTCAR")] rtol = 1e-12
            # RD_SHAR's term is not multiplied
            @test JuMP.normalized_coefficient(row, TIMES.var(tm.vars, "VAS_COMPRD", "REG1", t, "DRSH", "ANNUAL", w)) == -0.25
        end
    end
end
