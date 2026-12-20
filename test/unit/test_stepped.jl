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
             generate!, untranslated_families, stepped, gset, gparam, stp_unported
using TIMES.Reference: ispass
import TOML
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

# M1.3 change 77 (19 Dec 2026): solve.stp fixes VAR_ELAST in the periods already solved (L211) and in the
# pending ones (L276), and VAR_DAM in the periods already solved (L212, under `$IF DEFINED %VAR%_DAM`).
# Those lines are not translated, so a stepped run with elastic demand (`timesed_on`) or with damage costs
# (`damage_on`: DAM_COST data) is refused, before the first step and in `untranslated_families`.
@testset "stepped run with elastic demand or damage costs: refused (solve.stp L211-212, L276)" begin
    p = "demo12_step"
    vx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "variant_fixtures.toml"))["variant"] if v["prefix"] == p)
    dx = only(v for v in TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"] if v["prefix"] == "demo12_dam")
    cases = [("elastic demand", "solve.stp L211, L276", "VAR_ELAST",
              () -> TimesModel(joinpath(FIXTURES, p * "_ppm"); reduce=vx["reduce"], switches=merge(vx["switches"], Dict("TIMESED" => "YES")))),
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
end
