# The hub file of the climate extension (run option CLI YES; M1.7 change 8): the GAMS files *.cli but the reports
# (rpt_ext.cli, rpt_par.cli: M1.6). Like src/ext/stc/stc.jl it only lists its files and is included once by
# src/TIMES.jl, before model/generate.jl.
#
# GAMS file             v4.9.8    here
# initmty.cli           L10-133   the declarations and defaults: compiled by the DD reader (src/dd/compile.jl;
#                                 its two TABLE statements: `ddtable!`, src/dd/ddparse.jl)
# ppm_ext.cli           L10-71    `ppm_ext_cli!`, ppm_ext.jl
# coef_ext.cli          L15-219   `coef_ext_cli!`, coef_ext.jl
# mod_vars.cli, equ_ext.cli, mod_ext.cli; uc_cli.mod: the second part of the change (generate.jl refuses CLI YES until then)
# forcupd.cli                     not reached: only preppm.msa L62 includes it (MACRO MSA, refused)
# hooks: init_ext.vda L129 (`uc_cli_attr!`, ppm_ext.jl)

include("ppm_ext.jl")
include("coef_ext.jl")
