# The hub file of the stochastic extension's new files (M1.3 changes 71, 72 and 74 to 76, and the
# stochastic report; docs/m13-plan.md, "Plan: the stochastic extension").
#
# What a hub file is. Julia loads a source file only when an `include("...")` line names it. Until
# the hub files were added, every new source file of the model needed its own line in src/TIMES.jl.
# About one commit in six edited that file, and two changes made side by side collided there. A hub
# file is a short file that holds nothing but the `include` lines of one piece of work, so that
# work no longer touches src/TIMES.jl (James, 14 Dec 2026).
#
# Who owns it. The stochastic work owns this file. Nobody else edits it.
#
# The rule. Add the `include` line of each NEW stochastic file here, in the order you need.
# Do not edit src/TIMES.jl. A path is read from this file's folder: `include("stages.jl")` loads
# src/ext/stc/stages.jl. Files that exist already stay where they are and stay listed in
# src/TIMES.jl: the tags of change 73 (src/model/sow_tags.jl), the reader of initmty.stc of
# change 70 (src/dd/compile.jl), and every equation, bound and preprocessing file that change 74
# edits in place.
#
# No `export` line here. An `export` line makes a name usable outside the package without the
# `TIMES.` prefix; the package has one, in src/TIMES.jl (`export run_model`). A stochastic function
# that should join it is asked of the managing session (the session that combines the day's
# changes: CLAUDE.md, "Parallel lanes"), which edits src/TIMES.jl.
#
# Why this folder. src/ext/<x>/ holds the translations of the GAMS files named `*.<x>`, most of
# them under the GAMS file's name: init_ext.vda is src/ext/vda/init_ext.jl, prepret.dsc is
# src/ext/dsc/prepret.jl. GAMS's stochastic files are named `*.stc` (prep_ext.stc, recurrin.stc,
# stages.stc, fillsow.stc, solve.stc, sensis.stc, clearsol.stc, rptmain.stc, pextlevs.stc), so
# their translations go in src/ext/stc/: stages.stc becomes src/ext/stc/stages.jl.
#
# Function names: end them with `stc`. Two files in different folders may share a file name
# (src/ext/vda/prep_ext.jl and src/ext/stc/prep_ext.jl), but two functions may not share a name
# and arguments. The plain names are taken: `init_ext!`, `prep_ext!` and `ppm_ext!` exist in
# src/ext/vda/ and are steps of `PRESOLVE_STEPS`. `prep_ext!` is the function that runs each
# extension's prep_ext file in turn, as GAMS's main_ext.mod does. A second `prep_ext!(tm)` would
# stop the package from loading: Julia refuses to define the same function twice while it
# prepares a package. So the translation of prep_ext.stc is `prep_ext_stc!`, as prep_ext.vda is
# `prep_ext_vda!` and init_ext.dsc is `init_ext_dsc!`, and it is called from `prep_ext!` in
# src/ext/vda/prep_ext.jl. That is a file that exists already: agree the edit with the managing
# session first.
#
# When the order matters. A function may call a function that a later file defines: Julia looks
# the name up when the call runs, not when the file loads. Three things must be loaded BEFORE the
# first file that uses them: a type (`struct`), a constant (`const`), and any function named in a
# list that is built while a file loads (such as `PRESOLVE_STEPS` in src/run.jl). So within this
# hub, list a file that defines a type or a constant before the files that use it.
#
# Where this hub sits in src/TIMES.jl, and why. It is included once, straight after the report hub
# (report/report.jl) and straight before run.jl, the last file. The stochastic files reach from
# preprocessing to the report, and one place late in the list serves all of them:
# - After the preprocessing (prep/, ext/vda/prep_ext.jl), for prep_ext.stc and the `MX` macros of
#   recurrin.stc (change 71).
# - After the coefficients (coef/) and the tags (model/sow_tags.jl), for the event tree of
#   stages.stc and fillsow.stc (change 72).
# - After the equation and bound files and model generation (model/generate.jl), for SPINES
#   (change 75).
# - After the stepped solve and the solution (model/solve_stp.jl, model/bnd_stp.jl,
#   model/solution.jl), and after the solver option file and the run pool's markers
#   (solver_options.jl, pool.jl), for the solve loops of solve.stc, sensis.stc and clearsol.stc
#   (change 76).
# - After the report hub, because rptmain.stc (L24-123, v4.9.8) includes the report files again, with
#   the index of the state of the world (SOW) added.
# - Before run.jl, because a stochastic step added to its list `PRESOLVE_STEPS` must exist when
#   run.jl loads.
#
# One thing this place cannot give. A file that loads before this hub can call a stochastic
# function, but it cannot name a stochastic type or constant while it loads (as the type of a
# function's argument, or the type of a field of `TimesModel`). A type or constant that an earlier
# file needs in that way belongs in an earlier file, as `SowTags` is in model/sow_tags.jl: ask the
# managing session for that file, do not move this hub.
#
# This file translates no GAMS code.

# --- the stochastic files, in the order they must load --------------------------------------------
include("recurrin.jl")     # M1.3 change 71: %STAGES% as maindrv.mod sets it, recurrin.stc MXPAR (the MX macros)
include("prep_ext.jl")     # M1.3 change 71: prep_ext.stc (preppm.mod L216)
include("fillsow.jl")      # M1.3 change 72: fillsow.stc (stages.stc L189-205)
include("stages.jl")       # M1.3 change 72: stages.stc (maindrv.mod L65), the event tree
include("mod_vars.jl")     # M1.3 change 74a: mod_vars.mod L15-87 under SW_TAGS, the VAS_ variable families (maindrv.mod L77)
include("eq_data.jl")      # M1.3 change 74b: the uncertain data in the equations (eqcombal.mod L109, eqpeak.mod L81: S_COM_PROJ)
include("eq_ext.jl")       # M1.3 change 74e: the MX macros of recurrin.stc L46-49 and the shape factor RTP_FFCS in the equations
include("eq_obj.jl")       # M1.3 change 74c: the objective (eqobjinv.mod L296-299, eqobjvar.mod L48, eqobj.mod L76-98 and L103-125)
include("bounds.jl")       # M1.3 change 74d: bndmain.mod and its includes under STAGES (S_CAP_BND, S_FLO_CUM, S_COM_CUM, S_UC_RHS*, SUC_L)
