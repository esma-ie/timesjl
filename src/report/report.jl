# The hub file of the report work (milestone M1.6: the reports and the Veda `.vd` output,
# docs/m16-plan.md, "The changes").
#
# What a hub file is. Julia loads a source file only when an `include("...")` line names it. Until
# 14 Dec 2026 every such line was in src/TIMES.jl, so almost every change edited that one file, and
# two changes made side by side collided there. A hub file is a short file that holds nothing but
# the `include` lines of one piece of work, so that work no longer touches src/TIMES.jl
# (James, 14 Dec 2026).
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
# When the order matters. A function may call a function that a later file defines: Julia looks
# the name up when the call runs, not when the file loads. Three things must be loaded BEFORE the
# first file that uses them: a type (`struct`), a constant (`const`), and any function named in a
# list that is built while a file loads (such as `PRESOLVE_STEPS` in src/run.jl). So within this
# hub, list a file that defines a type or a constant before the files that use it.
#
# Where this hub sits in src/TIMES.jl, and why. It is included once, straight after
# model/solution.jl and before ext/stc/stc.jl, solver_options.jl, pool.jl and run.jl.
# - After everything the reports read: the data types (model/gams_data.jl), the model and its
#   variables and equations (model/mod_vars.jl, model/equations.jl), the tags of the stochastic
#   extension (model/sow_tags.jl), the coefficients (coef/), the preprocessing (prep/), model
#   generation (model/generate.jl), the stepped solve (model/solve_stp.jl, model/bnd_stp.jl) and
#   the solution written by change 1 (model/solution.jl). Every type and constant of those files
#   can be used here.
# - Before the stochastic hub (ext/stc/stc.jl): GAMS's stochastic report (rptmain.stc L24-123, v4.9.8)
#   includes the same report files again, with the index of the state of the world (SOW) added,
#   so it needs them loaded first.
# - Before run.jl: `run_model` calls the reports, and a list of report steps written there, like
#   `PRESOLVE_STEPS`, needs the report functions to exist when run.jl loads.
#
# This file translates no GAMS code. The GAMS files of the report work are listed in
# docs/m16-plan.md, "The GAMS code" (rptmain.mod, solsetv.v3, rptlite.rpt and the files it
# includes, rpt_dam.mod, times2veda.vdd; TIMES v4.9.8).

# --- the report files, in the order they must load (none yet) ---------------------------------
