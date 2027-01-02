# The hub file of the report work (milestone M1.6: the reports and the Veda `.vd` output,
# docs/m16-plan.md, "The changes").
#
# What a hub file is. Julia loads a source file only when an `include("...")` line names it. Until
# the hub files were added, every new source file of the model needed its own line in src/TIMES.jl.
# About one commit in six edited that file, and two changes made side by side collided there. A hub
# file is a short file that holds nothing but the `include` lines of one piece of work, so that
# work no longer touches src/TIMES.jl (James, 14 Dec 2026).
#
# Who owns it. The report work (M1.6) owns this file. Nobody else edits it.
#
# The rule. Add the `include` line of each NEW report file here, in the order you need.
# Do not edit src/TIMES.jl. A path is read from this file's folder: `include("rptlite.jl")` loads
# src/report/rptlite.jl. New report files go in this folder (src/report/), each named after the
# GAMS file it translates, as elsewhere in src/. Files that exist already stay where they are and
# stay listed in src/TIMES.jl: src/model/solution.jl (change 1) and src/prep/elastic.jl (the base
# prices of change 11).
#
# No `export` line here. An `export` line makes a name usable outside the package without the
# `TIMES.` prefix; the package has one, in src/TIMES.jl (`export run_model`). A report function
# that should join it is asked of the managing session (the session that combines the day's
# changes: CLAUDE.md, "Parallel lanes"), which edits src/TIMES.jl.
#
# When the order matters. A function may call a function that a later file defines: Julia looks
# the name up when the call runs, not when the file loads. Three things must be loaded BEFORE the
# first file that uses them: a type (`struct`), a constant (`const`), and any function named in a
# list that is built while a file loads (such as `PRESOLVE_STEPS` in src/run.jl). So within this
# hub, list a file that defines a type or a constant before the files that use it.
#
# Where this hub sits in src/TIMES.jl, and why. It is included once, after every other file of
# the model but two: the stochastic hub (ext/stc/stc.jl) and run.jl follow it.
# - After everything the reports read: the data types (model/gams_data.jl), the model and its
#   variables and equations (model/mod_vars.jl, model/equations.jl), the tags of the stochastic
#   extension (model/sow_tags.jl), the coefficients (coef/), the preprocessing (prep/), model
#   generation (model/generate.jl), the stepped solve (model/solve_stp.jl, model/bnd_stp.jl),
#   the solution written by change 1 (model/solution.jl), the solver option file
#   (solver_options.jl) and the run pool's markers (pool.jl). Every type and constant of those
#   files can be used here.
# - Before the stochastic hub (ext/stc/stc.jl): GAMS's stochastic report (rptmain.stc L24-123, v4.9.8)
#   includes the same report files again, with the index of the state of the world (SOW) added,
#   so it needs them loaded first.
# - Before run.jl: `run_model` calls the reports, and a list of report steps written there, like
#   `PRESOLVE_STEPS`, needs the report functions to exist when run.jl loads.
#
# One thing this place cannot give. A file that loads before this hub (src/model/solution.jl of
# change 1, for example) can call a report function, but it cannot name a report type or constant
# while it loads (as the type of a function's argument, or the type of a field of `TimesModel`).
# A type or constant that an earlier file needs in that way belongs in an earlier file: ask the
# managing session for that file, do not move this hub.
#
# This file translates no GAMS code. The GAMS files of the report work are listed in
# docs/m16-plan.md, "The GAMS code" (rptmain.mod, solsetv.v3, rptlite.rpt and the files it
# includes, rpt_dam.mod, times2veda.vdd; TIMES v4.9.8).

# --- the report files, in the order they must load ---------------------------------------------
include("gdx_labels.jl")  # M1.6 change 2: the label table of a GDX file (GAMS's label order, G71), through GAMS's GDX library
include("rpt_state.jl")   # M1.6 change 2: ReportState, the state the reports read and write; RPT_STEPS, run_reports!
include("layer4.jl")      # M1.6 change 2: layer 4, the state after the reports against GAMS's final/
include("vdfiles.jl")     # M1.6 change 2: the .vd, .vde, .vds files parsed and compared
include("vdwrite.jl")     # M1.6 change 17: the .vd, .vde, .vds files written from the report parameters, times2veda.vdd as a table (write_veda)
include("rptlite.jl")     # M1.6 change 4: rptlite.rpt L10-134, what is held for all reports (rptlite!, RPTLITE_STEP)
include("rpt_obj.jl")     # M1.6 change 6: the objective by component, investment and fixed costs, lump-sum investments (rpt_obj.rpt L1-127)
include("cost_ann.jl")  # M1.6 change 9: cost_ann.rpt L15-123, the annual investment, decommissioning and fixed costs: CST_INVC, CST_INVX, CST_DECC, CST_FIXC, CST_FIXX (cost_ann!)
include("cost_ann_ire.jl") # M1.6 change 10: cost_ann.rpt L124-161, the marginal costs of trade: PAR_IPRIC, REG_IREC, CST_IREC (cost_ann_ire!)
include("sol_flo.jl")     # M1.6 change 5: sol_flo.red, the flow levels and marginals, substituted flows put back (sol_flo!)
include("sol_ire.jl")     # M1.6 change 5: sol_ire.rpt, the trade flows and their auxiliary flows (sol_ire!)
include("rptmisc.jl")     # M1.6 change 12: rptmisc.rpt L11-108 (rptmisc_part1!, RPTMISC_STEP_1) and L109-153, L159-162 (rptmisc_part2!, RPTMISC_STEP_2); L155-158 are not translated
include("rptmisc_uc.jl") # M1.6 change 13: rptmisc.rpt L163-192, user-constraint levels and marginals, UCMAX (rptmisc_uc!, RPTMISC_UC_STEP)
include("eqobjvar_rpt.jl") # M1.6 change 7: eqobjvar.rpt, the variable costs of the solution by process and commodity (eqobjvar_rpt!)
include("rpt_obj_var.jl") # M1.6 change 7: rpt_obj.rpt L128-147, variable and elastic demand costs of the objective by component (rpt_obj_var!)
include("rpt_dam.jl")    # M1.6 change 16: rpt_dam.mod L10-54, the damage report: CST_DAM, DAM_OBJ, the damage items of REG_ACOST, CST_PVC and REG_WOBJ (rpt_dam!)
include("rpt_objc.jl")    # M1.6 change 8: rpt_objc.rpt L1-89, L127-128, the objective coefficients of VAR_NCAP (rpt_objc!; RPT_OBJC_STEP, not registered)
include("par_uc.jl")      # M1.6 change 20: par_uc.rpt (rptlite.rpt L161-164), the user-constraint marginals of a run with VAR_UC not YES (par_uc_rptlite!; PAR_UC_STEP, not registered)
