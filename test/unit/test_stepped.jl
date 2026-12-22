# The preparation of a stepped (myopic) run before solve.stp (M1.3 change 30, 14 Nov 2026), on the
# crafted case demo12_step (demo12 with the control switch TIMESTEP 20; OBJ MOD, so %CTST% is '**0'):
# - coef_alt.lin L81 (`$IF SET TIMESTEP $GOTO DONE`): no RTP_CAPVL (L83-86 are skipped);
# - eqobsalv.mod L23-25: OBJ_SUMS, OBJ_SUMS3, SALV_INV and OBJSCC are cleared and the salvage
#   preparation (L26-82) is skipped: it runs inside each step (solve.stp L127).
# From GAMS's ppm dump with TIMES.jl's own state through the coefficient stage and the equation
# preparation (mod_vars.mod, eqmain.mod, equ_ext.vda); every set and parameter against the equ
# checkpoint (harness 0.3.3: after eqmain.mod and the extensions' equ_ext, maindrv.mod L79-80) at
# 1e-9. A stepped run's pre-solve dump is no reference for this state: with SOLVE_NOW=NO the run
# still goes through the loop of solve.stp, every step without a solve, so that dump holds the
# state after the last step. The stepped solve itself (solve.stp, the %R_T% restriction of
# maindrv.mod L40) is M1.5 (test_solve_stp.jl): a stepped run has no single model, `solve_stepped!`
# generates and solves the model of each step, and `generate!` on the run as a whole says so.

using TIMES: TimesModel, DumpData, layer1, coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!,
             prepret_decl!, eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!,
             generate!, untranslated_families, stepped, gset, gparam, gmembers, stp_unported
using TIMES.Reference: ispass
import TOML, JuMP, HiGHS
include(joinpath(@__DIR__, "..", "..", "scripts", "stepped_loop.jl"))   # STEPPED_LOOP_SYMBOLS, stepped_presolve_names

@testset "demo12_step: TIMESTEP 20" begin
    p = "demo12_step"
    vx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "variant_fixtures.toml"))["variant"] if v["prefix"] == p)
    @test vx["switches"]["TIMESTEP"] == "20"
    tm = TimesModel(joinpath(FIXTURES, p * "_ppm"); reduce=vx["reduce"], switches=vx["switches"])
    @test stepped(tm)
    @test !stepped(TimesModel(joinpath(FIXTURES, p * "_ppm"); switches=Dict("OBJ" => "MOD")))
    ppm_names = Set(i.name for i in values(tm.data.dump.symbols))
    coef_cpt!(tm); coef_nio!(tm); coef_ptr!(tm); coef_obj!(tm); coef_alt!(tm)
    @testset "coef_alt.lin L80-86" begin
        @test !isempty(gparam(tm, "COEF_CPT"))                       # L65-79 run (%CTST% is '**0')
        @test isempty(gparam(tm, "RTP_CAPVL"))                       # L81: L83-86 are skipped
        @test isempty(gset(tm, "YK1"))                               # L160
    end
    coef_shp!(tm); coef_ext!(tm)
    foreach(f -> f(tm), (prepret_decl!, eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!))
    @testset "eqobsalv.mod L23-25" begin
        @test all(isempty(gset(tm, n)) for n in ("OBJ_SUMS", "OBJ_SUMS3", "OBJ_SALI"))
        @test all(isempty(gparam(tm, n)) for n in ("SALV_INV", "OBJSCC", "OBJ_DCEOH", "SALV_DEC"))
    end
    @testset "ppm -> equ, every set and parameter" begin
        ref = DumpData(joinpath(FIXTURES, p * "_equ"))
        @test all(haskey(ref.dump.symbols, n) for n in ("OBJ_SUMS", "OBJ_SUMS3", "SALV_INV", "OBJSCC", "COEF_CPT"))
        # every symbol of the ppm dump, and every one TIMES.jl wrote since (GAMS declares it after ppm)
        names = sort([i.name for i in values(ref.dump.symbols) if i.kind in (:set, :parameter) && i.name != "TJL_SOLVEINFO" &&
                      (i.name in ppm_names || haskey(tm.data.sets, i.name) || haskey(tm.data.params, i.name))])
        r = layer1(tm, ref, names)
        foreach(d -> ispass(d) || println(p, " ppm -> equ: ", d, " ", d.examples), r)
        @test length(r) > 800 && all(ispass, r)        # 833, as the chain compares at equ
    end
    @testset "a stepped run has no single model (M1.5)" begin
        foreach(f -> f(tm), (bnd_data!, pp_qack_data!))                     # maindrv.mod L92-108, before solve.stp
        @test isempty(stp_unported(tm)) && isempty(untranslated_families(tm))   # nothing of this run is refused
        @test_throws ArgumentError generate!(tm)                            # solve_stepped! builds the model of each step
        # what a stepped run cannot have yet is listed for the run as a whole
        tmf = TimesModel(joinpath(FIXTURES, p * "_ppm"); reduce=vx["reduce"], switches=merge(vx["switches"], Dict("FIXBOH" => "2010")))
        u = [x for x in untranslated_families(tmf) if x.family == "(stepped run)"]
        @test length(u) == 1 && occursin("FIXBOH", u[1].why) && u[1].gams == "solve.stp L28-39, L45"
    end
    @testset "the probe and the gate leave out the symbols of solve.stp's loop at presolve (scripts/stepped_loop.jl)" begin
        # scripts/m13_probe.jl compares the coef -> presolve steps at the pre-solve dump; in a stepped run
        # that dump holds the state after the loop of solve.stp, so the symbols the loop assigns are left out
        # there, and only there (18 Dec 2026, as scripts/m13_gate.jl does)
        syms = vcat(TIMES.eqobsalv_prep_symbols(tm), TIMES.eqmain_prep_symbols(tm))
        loop = filter(n -> uppercase(n) in STEPPED_LOOP_SYMBOLS, syms)
        @test !isempty(loop)                                           # e.g. OBJ_SUMS, SALV_INV, YK1
        kept = stepped_presolve_names(syms, true, "presolve")
        @test isempty(intersect(kept, loop)) && length(kept) == length(syms) - length(loop)
        @test stepped_presolve_names(syms, true, "equ") == syms        # at equ: every symbol
        @test stepped_presolve_names(syms, false, "presolve") == syms  # a run that is not stepped: every symbol
        @test stepped_presolve_names(["obj_sums", "COEF_CPT"], true, "presolve") == ["COEF_CPT"]   # upper case match
    end
end

# M1.3 change 77 (19 Dec 2026; step 2 split into 77b and 77c, stp-q1, 22 Dec 2026): solve.stp fixes VAR_ELAST
# in the periods already solved (L211) and in the pending ones (L276), and VAR_DAM in the periods already solved
# (L212, under `$IF DEFINED %VAR%_DAM`). 77b translates L211 and L276, and bndmain.mod L20-21, which solve.stp
# L319 runs again after each step (VAR_ELAST.UP = INF, then bnd_elas.mod). Still refused, before the first step
# and in `untranslated_families`: a stepped run with a demand aggregate (MI_DMAS: bnd_elas.mod L14-19, L30 and
# L37-38 are not idempotent when they run again, and each needs MI_DMAS) and one with damage costs (`damage_on`:
# DAM_COST data; 77c). RD_AGG without MI_DMAS is not refused: L37-38 then do the same in every run.
@testset "stepped run with a demand aggregate or damage costs: refused (solve.stp L212, L319)" begin
    fx(prefix) = only(v for v in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == prefix)
    ax, dx = fx("demo12_edagg"), fx("demo12_dam")
    cases = [("a demand aggregate", "solve.stp L319 (bnd_elas.mod L14-19, L30, L37-38)", "MI_DMAS",
              () -> TimesModel(joinpath(FIXTURES, "demo12_edagg_ppm"); reduce=ax["reduce"], switches=merge(ax["switches"], Dict("TIMESTEP" => "20")))),
             ("damage costs", "solve.stp L212", "VAR_DAM",
              () -> TimesModel(joinpath(FIXTURES, "demo12_dam_presolve"); reduce=dx["reduce"], switches=merge(dx["switches"], Dict("TIMESTEP" => "20"))))]
    for (what, gams, var, mk) in cases
        @testset "$what" begin
            tm = mk()
            @test stepped(tm)
            u = stp_unported(tm)
            @test length(u) == 1 && u[1][1] == gams && occursin(var, u[1][2])
            f = [x for x in untranslated_families(tm) if x.family == "(stepped run)"]
            @test length(f) == 1 && f[1].gams == gams
            @test_throws TIMES.UnportedError TIMES.stp_init!(tm)
        end
    end
    # the same data in an ordinary run is not refused by this
    tm = TimesModel(joinpath(FIXTURES, "demo12_dam_presolve"); reduce=dx["reduce"], switches=dx["switches"])
    @test !stepped(tm) && TIMES.damage_on(tm)
    @test isempty([x for x in untranslated_families(tm) if x.family == "(stepped run)"])
    tm = TimesModel(joinpath(FIXTURES, "demo12_edagg_ppm"); reduce=ax["reduce"], switches=ax["switches"])
    @test !stepped(tm) && TIMES.timesed_on(tm) && !isempty(gset(tm, "MI_DMAS"))
    @test isempty([x for x in untranslated_families(tm) if x.family == "(stepped run)"])
    # RD_AGG without MI_DMAS (pp_micro.mod L37 makes RD_AGG MI_DMAS's projection, so it is put in by hand): accepted
    ex = fx("demo12_ed")
    tm = TimesModel(joinpath(FIXTURES, "demo12_ed_ppm"); reduce=ex["reduce"], switches=merge(ex["switches"], Dict("TIMESTEP" => "20")))
    @test isempty(stp_unported(tm)) && isempty(gset(tm, "MI_DMAS"))
    TIMES.gput!(tm, "RD_AGG", Set([("REG1", "DTCAR")]))
    @test !isempty(gset(tm, "RD_AGG")) && isempty(stp_unported(tm))
end

# M1.3 change 77b (22 Dec 2026): elastic demand in a stepped run, demo12_ed (elastic DTCAR and DRSH, no demand
# aggregate) with TIMESTEP 20 (the crafted case demo12_steped; its GAMS reference is the per-step gate's). Steps:
# 2005-2020, 2020-2030, 2050. From demo12_ed's ppm dump (TIMESTEP changes nothing before the ppm checkpoint here:
# initmty.mod L446-447 set VAR_UC YES, which demo12_ed has) with TIMES.jl's own state, solved with HiGHS, step by
# step as `solve_stepped!` does. Checked on the run's bound table:
# - before a step: VAR_ELAST of the pending periods fixed at 0 (L276); of the periods already solved fixed at their
#   levels in the point store (L211; some of them nonzero, so the check is not empty);
# - after the step (`stp_next!`, L319 with bndmain.mod L20-21): every upper bound is bnd_elas.mod's again
#   (a pending period's step comes back), and the lower bound a fix of L211 set stays. demo12_ed has RCJ for LO and
#   UP only, where bnd_elas.mod L23 sets every UP again and L20 shows nothing; so RCJ gets a record with BD FX for
#   each LO one, as ppmain.mod L755-756 make from COM_ELAST and COM_STEP 'FX'. L211 and L276 fix those records,
#   L23 does not touch them (BDNEQ), and only L20 frees them: their UP is INF after each step. They are no
#   column (the rows take RCJ with BDNEQ), so each step's objective is the one of the run without them;
# - in each step's model: the columns of VAR_ELAST carry the table's bounds.
@testset "stepped run with elastic demand (solve.stp L211, L276; bndmain.mod L20-21 after each step)" begin
    fx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_ed")
    sw = merge(fx["switches"], Dict("TIMESTEP" => "20"))
    tm = TimesModel(joinpath(FIXTURES, "demo12_ed_ppm"); reduce=fx["reduce"], switches=sw)
    foreach(f -> f(tm), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                         eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!))
    @test stepped(tm) && TIMES.timesed_on(tm) && isempty(gset(tm, "MI_DMAS")) && isempty(gset(tm, "RD_AGG"))
    @test isempty(stp_unported(tm)) && isempty(untranslated_families(tm))
    # bnd_elas.mod L21-26's upper bounds, as an ordinary run's table holds them
    up0 = TIMES.bnd_elas!(TIMES.BoundTable(), tm).recs["VAR_ELAST"]
    @test !isempty(up0) && all(x -> x[1] == 0.0, values(up0))
    years(name) = Set(k[1] for k in gmembers(tm, name, 1))
    rcj4 = gmembers(tm, "RCJ", 4)
    fxrcj = Set((r, c, j, "FX") for (r, c, j, b) in rcj4 if b == "LO")
    @test !isempty(fxrcj) && isempty(intersect(fxrcj, rcj4))
    TIMES.gput!(tm, "RCJ", union(rcj4, fxrcj))
    isfx(key) = key[6] == "FX"
    rcj = Set((k[1], k[2]) for k in gset(tm, "RCJ").keys)
    elast_keys() = collect(keys(TIMES.stp_bounds(tm).recs["VAR_ELAST"]))
    TIMES.stp_init!(tm)
    @test TIMES.stp_bounds(tm).recs["VAR_ELAST"] == up0                          # maindrv.mod L92: bndmain.mod with 0
    expect = [(["2005", "2010", "2015", "2020"], String[], ["2030", "2050"]),
              (["2020", "2030"], ["2005", "2010", "2015"], ["2050"]),
              (["2050"], ["2005", "2010", "2015", "2020", "2030"], String[])]
    nfixed = 0
    nfx = 0
    objs = Float64[]
    for (k, (subt, back, fwd)) in enumerate(expect)
        @testset "step $k" begin
            TIMES.stp_step_prep!(tm)
            TIMES.pp_clean!(tm)
            @test sort!(collect(years("SUBT"))) == subt && sort!(collect(years("BACKWARD"))) == back &&
                  sort!(collect(years("FORWARD"))) == fwd
            bt = TIMES.stp_bounds(tm)
            lev = TIMES.stp_level(tm, "VAR_ELAST", 6)
            rec = bt.recs["VAR_ELAST"]
            # L276: the pending periods at 0, over RTCS_VARC x RCJ
            pend = [key for key in keys(up0) if key[2] in fwd]
            @test isempty(fwd) || !isempty(pend)
            @test all(key -> rec[key] == (0.0, 0.0), pend)
            pendfx = [key for key in keys(rec) if isfx(key) && key[2] in fwd]       # L276 on RCJ's FX records
            @test isempty(fwd) || !isempty(pendfx)
            @test all(key -> rec[key] == (0.0, 0.0), pendfx)
            @test all(key -> !isfx(key) || key[2] in fwd || key[2] in back || rec[key][2] == Inf, keys(rec))
            # L211: the periods already solved at their levels, over RTC x COM_TS x RCJ
            done = [key for key in keys(rec) if key[2] in back]
            @test all(key -> rec[key] == (get(lev, key, 0.0), get(lev, key, 0.0)), done)
            @test all(key -> (key[1], key[3]) in rcj, done)
            @test isempty(back) || count(key -> get(lev, key, 0.0) != 0, done) > 0
            nfixed += count(key -> get(lev, key, 0.0) != 0, done)
            # the periods of the step: bnd_elas.mod's bounds (again, after the fix at 0 of an earlier step)
            @test all(key -> rec[key] == (0.0, up0[key][2]), [key for key in keys(up0) if key[2] in subt && !(key[2] in back)])
            # the step's model: its VAR_ELAST columns carry these bounds
            st = TIMES.stp_model(tm)
            generate!(st)
            fam = st.vars.families["VAR_ELAST"]
            @test !isempty(fam.keys)
            @test all(key -> (JuMP.lower_bound(fam.refs[key]), JuMP.has_upper_bound(fam.refs[key]) ?
                              JuMP.upper_bound(fam.refs[key]) : Inf) == get(rec, key, (0.0, Inf)), fam.keys)
            JuMP.set_optimizer(st.model, HiGHS.Optimizer); JuMP.set_silent(st.model)
            JuMP.optimize!(st.model)
            @test JuMP.termination_status(st.model) == JuMP.OPTIMAL
            @test !any(isfx, fam.keys)
            push!(objs, JuMP.objective_value(st.model))
            TIMES.stp_merge_point!(tm, st)
            TIMES.stp_next!(tm)
            # bndmain.mod L20-21: every upper bound is bnd_elas.mod's again; L211's lower bounds stay
            rec = TIMES.stp_bounds(tm).recs["VAR_ELAST"]
            @test all(key -> rec[key][2] == get(up0, key, (0.0, Inf))[2], keys(rec))
            @test all(key -> rec[key][1] == get(lev, key, 0.0), done)
            @test all(key -> rec[key] == up0[key], pend)
            # L20 alone frees the FX records that L211 and L276 fixed: UP INF, LO kept
            fxfixed = [key for key in keys(rec) if isfx(key) && (key[2] in fwd || key[2] in back)]
            @test !isempty(fxfixed) && all(key -> rec[key] == (0.0, Inf), fxfixed)
            nfx += length(fxfixed)
        end
    end
    @test nfixed > 0 && isempty(gmembers(tm, "SUBT", 1))
    # the same run through solve_stepped!: three steps, each optimal
    tm2 = TimesModel(joinpath(FIXTURES, "demo12_ed_ppm"); reduce=fx["reduce"], switches=sw)
    foreach(f -> f(tm2), (coef_cpt!, coef_nio!, coef_ptr!, coef_obj!, coef_alt!, coef_shp!, coef_ext!, prepret_decl!,
                          eqobjinv_prep!, eqobjfix_prep!, eqobsalv_prep!, eqmain_prep!, bnd_data!, pp_qack_data!))
    steps = TIMES.solve_stepped!(tm2, HiGHS.Optimizer)
    @test length(steps) == 3 && all(s -> s.status == "OPTIMAL", steps)
    @test nfx > 0 && all(isapprox(a.objective, b; rtol=1e-9) for (a, b) in zip(steps, objs))   # the FX records change no LP
    @test !isempty(TIMES.stp_level(tm2, "VAR_ELAST", 6))
    @test "VAR_ELAST" in TIMES.STP_POINT_VARS
end
