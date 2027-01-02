using Test
using TIMES

const FIXTURES = joinpath(@__DIR__, "fixtures")

# Only openly licensed test models (CLAUDE.md "Test-model licences",
# docs/test-models.md). The per-family tests on the DemoS models were removed
# on 27 Oct 2026; whole-model parity now runs in test_public_parity.jl on the
# fixtures listed in test/fixtures/public_fixtures.toml.
@testset "TIMES.jl" begin
    @test TIMES.TIMES_GAMS_VERSION == v"4.9.8"   # since 28 Nov 2026 (the v4.9.8 diff translated)
    @test TIMES.TIMES_GAMS_COMMIT == "7064680"
    @testset "Reference: dump reader" begin
        include("unit/test_dump.jl")
    end
    @testset "M1.4: DD and run-file parser" begin
        include("unit/test_ddparse.jl")
    end
    @testset "M1.4: GAMS compile phase to maindrv.mod" begin
        include("unit/test_ddcompile.jl")
    end
    @testset "M1.4: TIMES source download; demo12 from its DD files" begin
        include("unit/test_ddsource.jl")
    end
    @testset "M1.5 change 8: the run options the DD reader refuses (#223 d1 to d4)" begin
        include("unit/test_m15_controls.jl")
        include("unit/test_m15_switches.jl")
    end
    @testset "M1.5 change 26: the globals with which the TIMES source says an extension is loaded are in the table of controls" begin
        include("unit/test_m15_source_globals.jl")
    end
    @testset "M1.5 change 9: the run option DAMAGE NO on demo12_dam and demo12_damno (#223 d1)" begin
        include("unit/test_m15_damage_no.jl")
    end
    @testset "run_model: demo12 from its DD files to the optimum (README Quick start)" begin
        include("unit/test_run_model.jl")
    end
    @testset "M1.5 change 10: SOLVE_NOW NO, a run with no solve and no reports (#223 d1)" begin
        include("unit/test_m15_solvenow.jl")
    end
    @testset "M1.5 change 24: SOLVE_NOW NO in a SENSIS run, or a SPINES run with TIMESTEP, is refused, as GAMS does not compile it" begin
        include("unit/test_m15_solvenow_stc.jl")
    end
    @testset "M1.5 change 27: BENCOST, DUMPSOL and SOLANS YES, and SOLVEDA YES without VDA, are refused before the solve" begin
        include("unit/test_m15_report_options.jl")
    end
    @testset "M1.5 change 21: OBLONG under OBJ MOD when the run file sets OBLONG itself" begin
        include("unit/test_m15_oblong.jl")
    end
    @testset "M1.5 change 12: VINTOPT 1, the weighted attributes of vintaged processes, on hand-made data and demo12_vintopt1" begin
        include("unit/test_m15_vintopt.jl")
    end
    @testset "M1.5 change 17: run options no reference had set (RUNTIMES, SHARELAX, MAXSOW, EOTIME, GDXPATH), on the crafted cases" begin
        include("unit/test_m15_options.jl")
    end
    @testset "M1.5 change 13: WAVER YES, residual capacities and demands averaged over the periods, on hand-made data and demo12_waver" begin
        include("unit/test_m15_waver.jl")
    end
    @testset "M1.7 change 8: CLI YES, the climate extension's data (ppm_ext.cli, coef_ext.cli) on hand-made data" begin
        include("unit/test_m17_cli_data.jl")
    end
    @testset "M1.7 change 8: CLI YES, the climate extension's rows by hand, and demo12_cli, demo12_clifor, demo12_cliuc to the optimum" begin
        include("unit/test_m17_cli_model.jl")
    end
    @testset "run_model: the solver option file (highs.opt), as GAMS reads <solver>.opt" begin
        include("unit/test_solver_options.jl")
    end
    @testset "The option file of the GAMS reference solve, for TIMES.jl's solve (scripts/ref_optfile.jl)" begin
        include("unit/test_ref_optfile.jl")
    end
    @testset "The run pool's phase markers (src/pool.jl; reference/python/pool_run.py)" begin
        include("unit/test_pool.jl")
    end
    @testset "GAMS's raw status codes next to the gate's solve verdict (scripts/gams_status.jl)" begin
        include("unit/test_gams_status.jl")
    end
    @testset "The gate's HiGHS settings for a stepped run's steps: a time limit, no infeasibility certificate (scripts/gate_highs.jl)" begin
        include("unit/test_gate_highs.jl")
    end
    @testset "The exit code of the gate and probe scripts (scripts/gate_exit.jl)" begin
        include("unit/test_gate_exit.jl")
    end
    @testset "Reference: layer 1 comparison" begin
        include("unit/test_compare.jl")
    end
    @testset "Reference: a value column that cannot be compared is a difference" begin
        include("unit/test_compare_columns.jl")
    end
    @testset "Reference: layer 2-3 canonical LP" begin
        include("unit/test_lp.jl")
    end
    @testset "Reference: two GAMS reference folders compared with each other (scripts/compare_references.jl)" begin
        include("unit/test_compare_references.jl")
    end
    @testset "Model: mod_vars (M1.1)" begin
        include("unit/test_mod_vars.jl")
    end
    @testset "Model: the SOW tags of the stochastic extension (M1.3 change 73)" begin
        include("unit/test_sow_tags.jl")
    end
    @testset "Model: GAMS EPS arithmetic" begin
        include("unit/test_gnum.jl")
    end
    @testset "Model: run switches (OBJ, OBLONG, CTST)" begin
        include("unit/test_switches.jl")
    end
    @testset "Coefficients: GAMS assignment semantics (M1.2)" begin
        include("unit/test_coef_state.jl")
    end
    @testset "Parity on openly licensed models (layers 1-3)" begin
        include("unit/test_public_parity.jl")
    end
    @testset "M1.6 (#97): the solution as a TIMES.jl dump" begin
        include("unit/test_solution.jl")
    end
    @testset "M1.6 change 1: the Arrow v1 solution read back, single solve and every step of a stepped run" begin
        include("unit/test_rpt_solution.jl")
    end
    @testset "M1.6 change 2: layer 4, the reports' state from postsolve/ against final/; the Veda files parsed and compared" begin
        include("unit/test_rpt_layer4.jl")
    end
    @testset "M1.6 change 4: rptlite.rpt L10-134, the declarations and what is held for all reports" begin
        include("unit/test_rpt_rptlite.jl")
    end
    @testset "M1.6 change 6: rpt_obj.rpt L1-127, the objective by component for investment and fixed costs" begin
        include("unit/test_rpt_obj.jl")
    end
    @testset "M1.6 change 9: cost_ann.rpt L15-123, the annual investment, decommissioning and fixed costs" begin
        include("unit/test_rpt_cost_ann.jl")
    end
    @testset "M1.6 change 10: cost_ann.rpt L124-161, the marginal costs of trade (PAR_IPRIC, REG_IREC, CST_IREC)" begin
        include("unit/test_rpt_cost_ann_ire.jl")
    end
    @testset "M1.6 change 5: sol_flo.red and sol_ire.rpt (rptlite.rpt L141-144), flow and trade levels and marginals" begin
        include("unit/test_rpt_solflo.jl")
    end
    @testset "M1.6 change 12, part 1: rptmisc.rpt L11-108, activities, capacities, commodities, process flows" begin
        include("unit/test_rpt_rptmisc.jl")
    end
    @testset "M1.6 change 12, part 2: rptmisc.rpt L109-153 and L159-162, flows by timeslice, commodity totals, cumulative flows" begin
        include("unit/test_rpt_rptmisc2.jl")
    end
    @testset "M1.6 change 13: rptmisc.rpt L163-192, user-constraint levels and marginals, UCMAX" begin
        include("unit/test_rpt_rptmisc_uc.jl")
    end
    @testset "M1.6 change 7: eqobjvar.rpt and rpt_obj.rpt L128-147, the objective's variable costs and elastic demand costs" begin
        include("unit/test_rpt_eqobjvar.jl")
    end
    @testset "M1.6 change 16: rpt_dam.mod, the damage report" begin
        include("unit/test_rpt_dam.jl")
    end
    @testset "M1.6 change 8: rpt_objc.rpt L1-89, the objective coefficients of VAR_NCAP (COEF_OBJINV, COEF_RTP, PAR_OBJSAL)" begin
        include("unit/test_rpt_objc.jl")
    end
    @testset "M1.6 change 17: times2veda.vdd, the Veda files written (.vd, .vde, .vds)" begin
        include("unit/test_rpt_vdwrite.jl")
    end
    @testset "M1.6 change 20: par_uc.rpt (rptlite.rpt L161-164), user-constraint marginals with VAR_UC not YES" begin
        include("unit/test_rpt_par_uc.jl")
    end
    @testset "M1.6 change 24: the reports of a mixed-integer run, NA marginals" begin
        include("unit/test_rpt_na.jl")
    end
    @testset "#221 d4: the equation store after holdfixed! (dynslite.vda L114) lists the rows of the model" begin
        include("unit/test_holdfixed_store.jl")
    end
    @testset "M1.3 change 81: a row whose variables are all fixed and that cannot hold stops (dynslite.vda L114, HOLDFIXED)" begin
        include("unit/test_holdfixed_rhs.jl")
    end
    @testset "Coefficients: coef_ptr.mod (M1.2)" begin
        include("unit/test_coef_ptr.jl")
    end
    @testset "Coefficients: coef_obj.mod (M1.2)" begin
        include("unit/test_coef_obj.jl")
    end
    @testset "Coefficients: coef_alt.lin (M1.2)" begin
        include("unit/test_coef_alt.jl")
    end
    @testset "Coefficients: coef_shp.mod (M1.2)" begin
        include("unit/test_coef_shp.jl")
    end
    @testset "Coefficients: coef_ext.vda (M1.2)" begin
        include("unit/test_coef_ext.jl")
    end
    @testset "Coefficients: coef_ext.vda L75, %SENSIS% after maindrv.mod L33-36 (M1.3 change 79)" begin
        include("unit/test_m13_coef_ext_sensis.jl")
    end
    @testset "Stochastic: prep_ext.stc L26-27, BOH/EOH records on one target, GAMS order (M1.3 change 80)" begin
        include("unit/test_m13_prep_ext_cum_order.jl")
    end
    @testset "Preprocessing: checkpoint fixtures (M1.3)" begin
        include("unit/test_m13_checkpoints.jl")
    end
    @testset "Preprocessing: init_ext (M1.3)" begin
        include("unit/test_m13_init_ext.jl")
    end
    @testset "Preprocessing: ppmain.mod L1-137 (M1.3)" begin
        include("unit/test_m13_ppmain_head.jl")
    end
    @testset "Preprocessing: ppmain.mod L138-191 (M1.3)" begin
        include("unit/test_m13_ppmain_years.jl")
    end
    @testset "Preprocessing: timslice.mod with pp_off.mod (M1.3)" begin
        include("unit/test_m13_timslice.jl")
    end
    @testset "Preprocessing: ppmain.mod L199-247, RTP_OFF and RTP (M1.3)" begin
        include("unit/test_m13_ppmain_rtp.jl")
    end
    @testset "Preprocessing: preppm.mod L1-212, the interpolation (M1.3)" begin
        include("unit/test_m13_preppm.jl")
    end
    @testset "Preprocessing: preppm.mod L213-217, prep_ext.vda (M1.3)" begin
        include("unit/test_m13_prep_ext.jl")
        include("unit/test_stc_prep_ext.jl")
    end
    @testset "Stochastic: stages.stc, fillsow.stc, the event tree (M1.3 change 72)" begin
        include("unit/test_stc_stages.jl")
    end
    @testset "Stochastic: mod_vars.mod under the SOW tags, the VAS_ variables (M1.3 change 74a)" begin
        include("unit/test_stc_mod_vars.jl")
    end
    @testset "Stochastic: the uncertain demand in the balance and the peak (M1.3 change 74b)" begin
        include("unit/test_stc_eq_data.jl")
    end
    @testset "Stochastic: the objective (M1.3 change 74c)" begin
        include("unit/test_stc_eq_obj.jl")
    end
    @testset "Stochastic: the bounds, bndmain.mod and its includes under STAGES (M1.3 change 74d)" begin
        include("unit/test_stc_bounds.jl")
    end
    @testset "Stochastic: the uncertain data of the equation files and eqdamage.mod (M1.3 change 74e)" begin
        include("unit/test_stc_eq_ext.jl")
    end
    @testset "Stochastic: the power-flow grid and the gas grid (M1.3 change 74f)" begin
        include("unit/test_stc_grid.jl")
    end
    @testset "Preprocessing: preppm.mod L218-252, ppmain.mod L249-328 (M1.3)" begin
        include("unit/test_m13_ppmain_topo.jl")
    end
    @testset "Preprocessing: ppmain.mod L329-460, the timeslice levels (M1.3)" begin
        include("unit/test_m13_ppmain_tslvl.jl")
    end
    @testset "Preprocessing: ppmain.mod L461-611, lifetimes and availability (M1.3)" begin
        include("unit/test_m13_ppmain_life.jl")
    end
    @testset "Preprocessing: ppmain.mod L615, pp_prelv.vda (M1.3)" begin
        include("unit/test_m13_pp_prelv.jl")
    end
    @testset "Preprocessing: ppmain.mod L616-682, pp_qafs.mod (M1.3)" begin
        include("unit/test_m13_ppmain_dflt.jl")
    end
    @testset "Preprocessing: ppmain.mod L683-797, pp_lvlfc/br/pk.mod (M1.3)" begin
        include("unit/test_m13_ppmain_tsattr.jl")
    end
    @testset "Preprocessing: ppmain.mod L800-821, pp_chp.mod (M1.3)" begin
        include("unit/test_m13_ppmain_flo.jl")
    end
    @testset "Preprocessing: ppmain.mod L823-843, pp_lvlff/fs.mod, eqflomrk.mod (M1.3)" begin
        include("unit/test_m13_ppmain_flofs.jl")
    end
    @testset "Preprocessing: ppmain.mod L846-933, pp_lvlif.mod (M1.3)" begin
        include("unit/test_m13_ppmain_ire.jl")
    end
    @testset "Preprocessing: ppmain.mod L936-1001, pp_lvlbd.mod (M1.3)" begin
        include("unit/test_m13_ppmain_bnd.jl")
    end
    @testset "Preprocessing: ppmain.mod L1003-1056, cumulative bounds and RHS (M1.3)" begin
        include("unit/test_m13_ppmain_cum.jl")
    end
    @testset "Preprocessing: ppmain.mod BOH/EOH records on one target, GAMS order (M1.3 change 78)" begin
        include("unit/test_m13_ppmain_cum_order.jl")
    end
    @testset "Preprocessing: ppmain.mod L1058-1099, storage (M1.3)" begin
        include("unit/test_m13_ppmain_stg.jl")
    end
    @testset "Preprocessing: ppmain.mod L1101-1179, user constraints (M1.3)" begin
        include("unit/test_m13_ppmain_uc.jl")
    end
    @testset "Preprocessing: ppmain.mod L1181-1226, UC maps and pp_lvlus (M1.3)" begin
        include("unit/test_m13_ppmain_ucmap.jl")
    end
    @testset "Preprocessing: ppmain.mod L1228-1333, blending (M1.3)" begin
        include("unit/test_m13_ppmain_blend.jl")
    end
    @testset "Preprocessing: ppmain.mod L1336-1357, pp_reduce.red (M1.3)" begin
        include("unit/test_m13_ppmain_reduce.jl")
    end
    @testset "Preprocessing: ppm_ext.vda L11-58, pp_actef.vda (M1.3)" begin
        include("unit/test_m13_ppm_ext.jl")
    end
    @testset "Preprocessing: ppm_ext.vda L59-169, the prelv -> ppm segment (M1.3)" begin
        include("unit/test_m13_ppm_ext_end.jl")
    end
    @testset "User constraints: the dynamic RHS direction, equserco.mod L80-106 (M1.3)" begin
        include("unit/test_equserco_dyn.jl")
    end
    @testset "User constraints: the attribute factors of uc_*.mod (M1.3)" begin
        include("unit/test_equserco_attr.jl")
    end
    @testset "Market shares: EQ(l)_FLOMRK, eqflomrk.mod L56-105 (M1.3)" begin
        include("unit/test_eqflomrk.jl")
    end
    @testset "Load shifting: EQ_SLSIFT, eqactups.vda L127-158 (M1.3)" begin
        include("unit/test_eqslsift.jl")
    end
    @testset "The coef -> pre-solve step: eqobj and eqobjinv data (M1.3 change 25)" begin
        include("unit/test_m13_coef_presolve.jl")
    end
    @testset "Early retirement in blocks, a mixed-integer model: RCAP_BLK (M1.7 change 2)" begin
        include("unit/test_rcap_blk.jl")
    end
    @testset "M1.7 change 3: gas grids with pressure points (GG_PP, a mixed-integer model), against GAMS on random grids" begin
        include("unit/test_gasgrids_mip.jl")
    end
    @testset "M1.7 change 3: gas grids with pressure points, the crafted case demo12_ggpp" begin
        include("unit/test_gg_pp.jl")
    end
    @testset "Cumulative bounds: bnd_cum.mod L12-40 on demo12_cumc (M1.3)" begin
        include("unit/test_bnd_cum.jl")
    end
    @testset "Flow shares against other groups: eqashar.vda on demo12_ashar (M1.3)" begin
        include("unit/test_ashar.jl")
    end
    @testset "ANNCOST LEV: coef_obj.mod L31-32 on demo12_lev and demo12_levstd (M1.3)" begin
        include("unit/test_anncost.jl")
    end
    @testset "The timeslices turned off in the reduced sets: dynslite.vda L80-89 on demo12_tsoff (M1.3 change 85)" begin
        include("unit/test_dynslite_reduce.jl")
    end
    @testset "Stepped runs before solve.stp: coef_alt.lin L81, eqobsalv.mod L23-25 on demo12_step (M1.3)" begin
        include("unit/test_stepped.jl")
    end
    @testset "The stepped solve: the partition, the preparation, the LP of each step and the run to its end, solve.stp on demo12_step (M1.5)" begin
        include("unit/test_solve_stp.jl")
    end
    @testset "The stepped solve on a second case: a given overlap, CAP_BND, cumulative and dynamic user constraints, cumulative bounds, solve.stp on demo12_step2 (M1.5)" begin
        include("unit/test_solve_stp2.jl")
    end
    @testset "The stepped solve with OBJ LIN: the divisors of each step, coef_alt.lin L137-157 on demo12_steplin; OBJ ALT stops where GAMS divides by zero (M1.5)" begin
        include("unit/test_solve_stplin.jl")
    end
    @testset "The stepped solve on a third case: dispatching, unit commitment, blending, storage and retirement between the steps, solve.stp L128, L203-207, L220, L232-233, L281 on demo12_step3 (M1.5)" begin
        include("unit/test_solve_stp3.jl")
    end
    @testset "EQ_OBJVAR in a stepped run: the vintages after the step, eqobjvar.mod L36-39 and cal_caps.mod on demo12_step3 and demo12_steplin (M1.3 change 86)" begin
        include("unit/test_objvar_stepped.jl")
    end
    @testset "The cumulative equations under OBJ LIN: eqcumflo.mod L21, L24, L35 and eqcumcom.mod L20, L23 against GAMS's rows of demo12_cumlin (M1.5)" begin
        include("unit/test_cum_lin.jl")
    end
    @testset "OBJANN YES, the annualised objective: eqobjann.tm and eqobjcst.tm against GAMS's rows of demo12_objann (M1.5 change 11)" begin
        include("unit/test_m15_objann.jl")
    end
    @testset "Commodity bounds above the tracked level: eqbndcom.mod on demo12_bndc (M1.3)" begin
        include("unit/test_eqbndcom.jl")
    end
    @testset "EQ_STSBAL at ANNUAL, PRC_STGIPS charging (constructed state, M1.3)" begin
        include("unit/test_eqstgtss_ips.jl")
    end
    @testset "Flow bounds as equations: eqflobnd.mod on demo12_flobnd (M1.3)" begin
        include("unit/test_eqflobnd.jl")
    end
    @testset "No shape factor on an emission flow with REDUCE off: cal_nored.red L15-19 (M1.3 change 88)" begin
        include("unit/test_cal_nored_shp3.jl")
    end
    @testset "Flow fractions: eqflofr.mod on demo12_flofr (M1.3)" begin
        include("unit/test_eqflofr.jl")
    end
    @testset "Trade bounds: eqirebnd.mod on demo12_irebnd (M1.3)" begin
        include("unit/test_eqirebnd.jl")
    end
    @testset "Total exchange bounds: eqxbnd.mod on demo12_xbnd (M1.3)" begin
        include("unit/test_eqxbnd.jl")
    end
    @testset "Dispatching: eqactups.vda on demo12_disp (M1.3)" begin
        include("unit/test_eqactups.jl")
    end
    @testset "Blending: eqblnd.mod on demo12_blnd (M1.3)" begin
        include("unit/test_eqblnd.jl")
    end
    @testset "Simulated vintages: coef_csv.mod, eqcapvac.mod on demo12_capvac (M1.3)" begin
        include("unit/test_eqcapvac.jl")
    end
    @testset "Cost bounds: eqbndcst.mod on demo12_bndcst (M1.3)" begin
        include("unit/test_eqbndcst.jl")
    end
    @testset "Unit commitment: eqlducs.vda on demo12_uc and demo12_ucv (M1.3)" begin
        include("unit/test_eqlducs.jl")
    end
    @testset "Damage costs from a base run: wrtbprice.mod L21-25, readbprice.mod L37-45 on demo12_dambase and demo12_damed (M1.3 change 69b)" begin
        include("unit/test_elastic_dam.jl")
    end
    @testset "Damage costs in a currency that only another region discounts in: eqdamage.mod L30 on demo12_dam and demo12_damcur (M1.3 change 83)" begin
        include("unit/test_eqdamage_damcur.jl")
    end
    @testset "demo12 variants: advanced features (docs/demo12-variants.md)" begin
        include("unit/test_variants.jl")
    end
    @testset "M1.5 change 25: user constraints with VAR_UC not YES (eqmain.mod L197-232, equcwrap.mod L13)" begin
        include("unit/test_m15_var_uc.jl")
    end
    @testset "M1.7 change 7: the ABS extension, the data (init_ext, prep_ext, coef_ext, mod_vars, equ_ext .abs)" begin
        include("unit/test_abs_prep.jl")
    end
    @testset "M1.7 change 7: the ABS extension, the rows and the crafted cases (equ_ext.abs, uc_cap.mod, eqlducs.vda)" begin
        include("unit/test_abs_rows.jl")
    end
    @testset "M1.3 gate: the chain from the input dump through the coefficients" begin
        include("unit/test_m13_chain.jl")
    end
    @testset "M1.3 (25b): the QA log" begin
        include("unit/test_qalog.jl")
    end
    @testset "Phase 2, change 0: the identity gate of the generated LP and its state (scripts/p2_identity.jl)" begin
        include("unit/test_p2_identity.jl")
    end
    @testset "The order check: one LP fingerprint per public fixture (scripts/order_fingerprints.jl)" begin
        include("unit/test_order_fingerprints.jl")
    end
    @testset "The release notes: the refusal list generated from the code (scripts/release_refusals.jl)" begin
        include("unit/test_release_refusals.jl")
    end
end
