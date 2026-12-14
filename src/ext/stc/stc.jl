# The hub file of the stochastic extension's new files (M1.3 changes 71, 72 and 74 to 76, and the
# stochastic report; docs/m13-plan.md, "Plan: the stochastic extension").
#
# What a hub file is. Julia loads a source file only when an `include("...")` line names it. Until
# 14 Dec 2026 every such line was in src/TIMES.jl, so almost every change edited that one file, and
# two changes made side by side collided there. A hub file is a short file that holds nothing but
# the `include` lines of one piece of work, so that work no longer touches src/TIMES.jl
# (James, 14 Dec 2026).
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
# Why this folder. src/ext/<x>/ holds the translations of the GAMS files named `*.<x>`, each under
# its GAMS file's name: init_ext.vda is src/ext/vda/init_ext.jl, prepret.dsc is
# src/ext/dsc/prepret.jl. GAMS's stochastic files are named `*.stc` (prep_ext.stc, recurrin.stc,
# stages.stc, fillsow.stc, solve.stc, sensis.stc, clearsol.stc, rptmain.stc, pextlevs.stc), so
# their translations go in src/ext/stc/: stages.stc becomes src/ext/stc/stages.jl. Two files in
# different folders may share a name (src/ext/vda/prep_ext.jl and src/ext/stc/prep_ext.jl), but
# not a function name: the existing files end theirs with the extension (`init_ext_vda!`,
# `init_ext_dsc!`), and the stochastic ones do the same with `stc`.
#
# When the order matters. A function may call a function that a later file defines: Julia looks
# the name up when the call runs, not when the file loads. Three things must be loaded BEFORE the
# first file that uses them: a type (`struct`), a constant (`const`), and any function named in a
# list that is built while a file loads (such as `PRESOLVE_STEPS` in src/run.jl). So within this
# hub, list a file that defines a type or a constant before the files that use it.
#
# Where this hub sits in src/TIMES.jl, and why. It is included once, straight after the report hub
# (report/report.jl) and before solver_options.jl, pool.jl and run.jl. The stochastic files reach
# from preprocessing to the report, and one place late in the list serves all of them:
# - After the preprocessing (prep/, ext/vda/prep_ext.jl), for prep_ext.stc and the `MX` macros of
#   recurrin.stc (change 71).
# - After the coefficients (coef/) and the tags (model/sow_tags.jl), for the event tree of
#   stages.stc and fillsow.stc (change 72).
# - After the equation and bound files and model generation (model/generate.jl), for SPINES
#   (change 75).
# - After the stepped solve and the solution (model/solve_stp.jl, model/bnd_stp.jl,
#   model/solution.jl), for the solve loops of solve.stc, sensis.stc and clearsol.stc (change 76).
# - After the report hub, because rptmain.stc (L24-123, v4.9.8) includes the report files again, with
#   the index of the state of the world (SOW) added.
# - Before run.jl, because a stochastic step added to its list `PRESOLVE_STEPS` must exist when
#   run.jl loads.
#
# One thing this place cannot give. A file that loads before this hub can call a stochastic
# function, but it cannot name a stochastic type or constant while it loads (as the type of a
# function's argument, or the type of a field of `TimesModel`). A type or constant that an earlier
# file needs in that way belongs in an earlier file, as `SowTags` is in model/sow_tags.jl: ask for
# that file, do not move this hub.
#
# This file translates no GAMS code.

# --- the stochastic files, in the order they must load (none yet) -----------------------------
