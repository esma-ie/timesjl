# M1.3 change 86: the vintages of EQ_OBJVAR in a stepped run (eqobjvar.mod, v4.9.8). solve.stp L115
# takes the vintages after the step out of V (`V(FORWARD) = NO;`; V is MODLYEAR, setglobs.gms L147),
# so a sum over RTP_VINTYR(R,V,T,P) or VNT(V,T) does not reach them. T, MILESTONYR, keeps every
# period: a period after the step stays in the sum with the vintages that are in V.
#
# Two sums of EQ_OBJVAR are held here, each on the first step (2005-2020) of a public fixture of
# TIMES_Demo demo12 (CC BY 4.0), by records planted for the period 2030 with the vintages 2020, in
# V, and 2030, not in V:
#   - L36-39, the dispatching costs, on demo12_step3: start-ups (L37), start-ups by type (L38) and
#     load changes (L39);
#   - L98-100 with cal_caps.mod L17-27, the costs on the flows of the capacity, on demo12_steplin:
#     with OBJ LIN a period has cost years before its own milestone year, so the period 2030 has a
#     weight in the step that ends in 2025.

using TIMES: TIMES, TimesModel, coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!,
             prepret_decl!, eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!,
             pp_clean!, stp_init!, stp_step_prep!, stp_model, eq_objvar!, tpulse, gmembers, gput!, gparam, gparam_opt
import TOML, JuMP

@testset "EQ_OBJVAR in a stepped run: no term for a vintage after the step" begin
    # the state of the first step of fixture `p`
    function step1(p)
        vx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "variant_fixtures.toml"))["variant"] if v["prefix"] == p)
        tm = TimesModel(joinpath(FIXTURES, p * "_ppm"); reduce=vx["reduce"], switches=vx["switches"])
        foreach(f -> f(tm), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                             eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!,
                             stp_init!, stp_step_prep!, pp_clean!))
        @test ("2020",) in gmembers(tm, "MODLYEAR", 1) && !(("2030",) in gmembers(tm, "MODLYEAR", 1))
        @test ("2030",) in gmembers(tm, "MILESTONYR", 1)
        return tm
    end
    add!(tm, name, N, keys...) = gput!(tm, name, union!(gmembers(tm, name, N), keys))
    function set!(tm, name, N, pairs...)
        v = copy(gparam_opt(tm.data, name, N).values)
        foreach(((k, x),) -> v[k] = x, pairs)
        gput!(tm, name, v)
    end
    # the terms of one row: column name => coefficient, those that are 0 left out
    function terms(tm, r, cur)
        st = stp_model(tm)
        eq_objvar!(st)
        f = JuMP.constraint_object(st.eqs.families["EQ_OBJVAR"].refs[(r, cur)]).func
        return Dict(JuMP.name(v) => a for (v, a) in f.terms if a != 0)
    end
    has(d, head) = count(k -> startswith(k, head), keys(d))
    cur, p = "MEuro05", "ELCTEGAS00"

    tm = step1("demo12_step3")
    for r in ("REG1", "REG2")
        add!(tm, "RTP_VINTYR", 4, (r, "2020", "2030", p), (r, "2030", "2030", p))
    end
    set!(tm, "ACT_CSTSD", 6, ("REG2", "2020", p, "HOT", "FX", cur) => 0.015, ("REG2", "2030", p, "HOT", "FX", cur) => 0.015)
    a, b = terms(tm, "REG1", cur), terms(tm, "REG2", cur)
    @testset "the dispatching costs, L37, L38 and L39" begin
        for (d, r, var, tail) in ((a, "REG1", "VAR_UPS", "SD,UP)"), (b, "REG2", "VAR_UPT", "SD,HOT)"),
                                  (a, "REG1", "VAR_UDP", "SD,LO)"), (a, "REG1", "VAR_UDP", "SD,UP)"))
            @test haskey(d, "$var($r,2020,2030,$p,$tail")           # a period after the step, a vintage in V
            @test !haskey(d, "$var($r,2030,2030,$p,$tail")          # a vintage that is not in V
        end
        @test has(a, "VAR_UPS(REG1,2030,") == has(b, "VAR_UPT(REG2,2030,") == has(a, "VAR_UDP(REG1,2030,") == 0
        # by hand, L37: ACT_CSTUP 0.02 * OBJ_PVT(REG1,2030) * RS_STGPRD(REG1,SD)
        k = 0.02 * gparam(tm, "OBJ_PVT").values[("REG1", "2030", cur)] * gparam(tm, "RS_STGPRD").values[("REG1", "SD")]
        @test a["VAR_UPS(REG1,2020,2030,$p,SD,UP)"] ≈ k rtol = 1e-12
    end

    tm = step1("demo12_steplin")
    r, p, c = first(sort!([(k[1], k[2], k[3]) for k in gmembers(tm, "RPCS_VAR", 4) if k[1] == "REG1" && k[4] == "ANNUAL"]))
    add!(tm, "RPC_CAPFLO", 4, (r, "2020", p, c), (r, "2030", p, c))
    set!(tm, "OB_FCOS", 6, ((r, p, c, "ANNUAL", cur, string(y)) => 2.0 for y in 2005:2060)...)
    w = sum(x.v for (_, x) in tpulse(stp_model(tm), r, "2030", cur))
    share = sum(gparam(tm, "RS_FR").values[(r, k[4], "ANNUAL")] for k in gmembers(tm, "RPCS_VAR", 4) if k[1:3] == (r, p, c))
    @testset "the costs on the flows of the capacity: $what" for (what, data) in (
            ("investment, cal_caps.mod L20-22", () -> set!(tm, "COEF_ICOM", 5, (r, "2020", "2030", p, c) => 0.5,
                                                                              (r, "2030", "2030", p, c) => 0.5)),
            ("over the lifetime, cal_caps.mod L24-27", () -> begin
                set!(tm, "COEF_ICOM", 5, (r, "2020", "2030", p, c) => 0.0, (r, "2030", "2030", p, c) => 0.0)
                add!(tm, "RTP_CPTYR", 4, (r, "2020", "2030", p), (r, "2030", "2030", p))
                set!(tm, "COEF_CPT", 4, (r, "2020", "2030", p) => 1.0, (r, "2030", "2030", p) => 1.0)
                set!(tm, "NCAP_COM", 5, (r, "2020", p, c, "IN") => 0.5, (r, "2030", p, c, "IN") => 0.5)
            end))
        data()
        d = terms(tm, r, cur)
        # by hand: 0.5 * G_YRFR(ANNUAL) 1 * the shares of the timeslices * the weights of 2030 * the cost 2
        @test d["VAR_NCAP($r,2020,$p)"] ≈ 0.5 * share * w * 2 rtol = 1e-12
        @test !haskey(d, "VAR_NCAP($r,2030,$p)")
    end
end
