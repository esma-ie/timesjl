# M1.3 change 74a: the variables of a stochastic model, mod_vars.mod under the SOW tags.
#
# GAMS: mod_vars.mod L15-87, v4.9.8, included at maindrv.mod L77 after the tags are set:
#
#     $   IFI %STAGES%==YES $BATINCLUDE stages.stc      (maindrv.mod L65)
#     $   IF %STAGES%==YES $%SW_TAGS%                   (L66)
#     $   IF NOT %STAGES%==YES $%SW_NOTAGS%             (L67)
#     $   BATINCLUDE mod_vars.%SRC%                     (L77)
#
# SW_TAGS (stages.stc L12, v4.9.8) has `SET VAR 'VAS'` and `SET SWD ',WW'`. So where a
# deterministic run declares `VAR_ACT(R,ALLYEAR,ALLYEAR,P,S)` (mod_vars.mod L19 with SW_NOTAGS,
# setglobs.gms L348), a run with %STAGES% exactly YES declares
#
#     VAS_ACT(R,ALLYEAR,ALLYEAR,P,S,WW)
#
# and no VAR_ACT at all. WW is an alias of ALLSOW (initmty.stc L22). This holds for every
# `%VAR%_X(... %SWD%)` line of the file: L19-23, L28-31, L36-38, L43-44, L49-56, L65-66 and
# L82-87; in each of them `%SWD%` is the last index. Three lines carry no tag and are the same in
# both modes: `VAS_UPDEV(ALLSOW)` (L67), `OBJz` (L76) and `VAS_EXPOBJ` (L77).
#
# L66 and L67 of maindrv.mod are case-exact (`$IF`), and they read %STAGES% as L33-35 leave it:
# YES under STAGES YES or SPINES YES, `Yes` under SENSIS YES. So a SENSIS run keeps SW_NOTAGS and
# declares the VAR_ families, and a STAGES or SPINES run declares the VAS_ ones.
#
# This file does not test the switch itself. It follows the SOW tags of the model
# (`tm.tags.stochastic`, sow_tags.jl), so that the declarations and the tags of the equation
# builders cannot disagree. Since round 2 of this change `sow_tags` reads %STAGES% as maindrv.mod
# L33-35 leave it (`stages_switch`, the lines of `stages_stc`), and L66 on that value. Since
# round 3 the refusals of a stochastic run read the switches through the same function
# (`stages_yes`, `switch_yes`), so a quoted value is refused too:
#
#     run file                         %STAGES% at L66   declared here
#     STAGES YES, yes or Yes           YES (L33)         VAS_X(..,WW)
#     SPINES YES, no STAGES line       YES (L35)         VAS_X(..,WW)
#     SENSIS YES                       Yes (L34)         VAR_X
#     STAGES YES and SENSIS YES        Yes (L34 on L33)  VAR_X
#     SENSIS YES and SPINES YES        YES (L35 on L34)  VAS_X(..,WW)
#
# Where the call is, and where it is not. `mod_vars_stc!` is called once, in the constructor
# `TimesModel(data; ...)` (src/model/equations.jl), right after the tags are made. `stp_model`
# (src/model/bnd_stp.jl), the model of one step of a TIMESTEP run, builds its object with the
# inner constructor and does not call it. No run reaches that with the stochastic tags today
# (`stp_init!` refuses). When SPINES with TIMESTEP is translated (change 75), `stp_model` must
# call `mod_vars_stc!` too: without it a term written with `tagged=false` would find the VAR_
# family still declared and make a VAR_ column, with no error.
#
# The grids (M1.3 change 74f). `powerflo_vars!` (src/ext/vda/powerflo.jl) declares VAS_GRIDIO, VAS_XCAP
# and VAS_COMAUX under the tags (powerflo.vda L209-211), for the rows and bounds of powerflo.vda.
# gasgrids.vda has no tag at all: its rows name VAR_ACT and VAR_IRE (`gg_ire!`), which are not
# declared here under the tags. GAMS never compiles that text in such a run: init_ext.vda L133
# (`$ IF %STAGES%==YES $CLEAR GG_KGF`, the value L66 tests too) empties GG_KGF at compile time, and
# gasgrids.vda L8 exits without it. The input dump and the DD reader hold GG_KGF as GAMS leaves it,
# empty, and `gasgrid_on` says no under STAGES YES whatever the data hold (M1.7 change 3), so the main block and DECL
# do nothing. Only a state whose GG_RTPC a run without STAGES had filled could reach `gg_ire!`, which then stops with a
# `KeyError`.
#
# Known stop under the stochastic tags:
# - `eq_objann!` (src/model/eqobjann.jl) names VAR_NCAP, VAR_OBJ and VAR_SCAP with `tagged=false`.
#   GAMS sets OBJANN to NO under the tags (maindrv.mod L36), and `objann_on` follows that through
#   `stages_switch`, so the tags and OBJANN cannot both be on.
#
# Not here: the variables the extensions declare with the same tags, some with the SOW index
# not last. Of the translated extensions, each with the part of change 74 that translates its
# family: prepret.dsc L46 `%VAR%_DRCAP(R,ALLYEAR,LL,P%SWD%,J)`; mod_vars.dsc L14-15
# `%VAR%_DNCAP(R,ALLYEAR,P%SWD%,UNIT)` and `%VAR%_SNCAP(R,ALLYEAR,P%SWD%)`; powerflo.vda
# L209-211 `%VAR%_GRIDIO`, `%VAR%_XCAP` and `%VAR%_COMAUX`, and L401 `%VAR%_GRIDIO` again. The
# ABS extension declares mod_vars.abs L11-13 (src/ext/abs/mod_vars.jl); ABS with STAGES YES is
# refused. The extensions that are not translated declare more (mod_vars.cli L11-12,
# mod_vars.etl L13-19, equ_ext.ecb L28). L94-96 of mod_vars.mod (prepret.dsc DECL, powerflo.vda
# DECL, the parameter VAR_STS) are not variable lines of this file.

"""
    mod_vars_stc() -> Vector{VariableSpec}

The variable families mod_vars.mod L15-87 declares under SW_TAGS, in the order of the file:
every `%VAR%_X(... %SWD%)` line as `VAS_X(..., WW)`, and the three lines without a tag
(`VAS_UPDEV(ALLSOW)`, `OBJz`, `VAS_EXPOBJ`) as they are. Built from `MOD_VARS`, the same lines
under SW_NOTAGS.

GAMS: mod_vars.mod L15-87; stages.stc L12 (`SET VAR 'VAS' SET SWD ',WW'`), v4.9.8.
"""
function mod_vars_stc()
    out = VariableSpec[]
    for spec in MOD_VARS
        if startswith(spec.name, "VAR_")          # a `%VAR%_X(... %SWD%)` line
            push!(out, VariableSpec("VAS_" * spec.name[5:end], vcat(spec.domain, ["WW"]), spec.positive,
                                    spec.description, spec.line))
        else                                      # L67, L76, L77: no tag in the source
            push!(out, spec)
        end
    end
    return out
end

"""
    mod_vars_stc!(tm) -> tm

Declare the variables of a stochastic model in `tm`'s variable store: each `VAR_X` family of
mod_vars.mod gives way to `VAS_X` with the SOW as its last index, at the same place in the
declaration order. `VAS_UPDEV`, `OBJZ` and `VAS_EXPOBJ` stay. Nothing is done unless the SOW tags
are the stochastic ones (`tm.tags.stochastic`: maindrv.mod L66 on %STAGES% as L33-35 leave it;
the table in the file header), and nothing on a second call. A `VAS_X` family declared by hand
before the call is kept, and the `VAR_X` family still gives way.

As in GAMS, a declaration makes no column: `addterm!` and `setbound!` make `VAS_X(key,W)` when a
row or a bound first names it. After this call a literal `VAR_X` of these families is not
declared; `getvar!` throws a `KeyError` for it. That is GAMS's state while the equations
(maindrv.mod L79) and the bounds (L92) are compiled, where such a reference would be an error. It
is not GAMS's state after that. maindrv.mod L104 includes spoint.mod with `1`, before the solve
at L113, and spoint.mod L22 (`\$IF %STAGES%==YES`) includes clearsol.stc ALL, whose L9-12 set
SW_NOTAGS and include mod_vars.mod and eqdeclr.mod again: from there the VAR_ families (and the
EQ_ rows) are declared beside the VAS_ ones. rptmain.stc L13 does it once more (clearsol.stc DEF)
for the report. The start point and the reports of a stochastic run are not translated here.
The call must come before the first column: a `VAR_X` family that already has columns is an error.

GAMS: mod_vars.mod L15-87 at maindrv.mod L77, after L33-35 and L66 (`\$IF %STAGES%==YES \$%SW_TAGS%`);
stages.stc L12; maindrv.mod L79, L92, L104, L113, spoint.mod L22, rptmain.stc L13 and clearsol.stc
L9-12 (the later declarations), v4.9.8.
"""
function mod_vars_stc!(tm)
    tm.tags.stochastic || return tm
    st = tm.vars
    for (det, spec) in zip(MOD_VARS, mod_vars_stc())
        old, new = uppercase(det.name), uppercase(spec.name)
        old == new && continue                     # L67, L76, L77
        fam = get(st.families, old, nothing)
        (fam === nothing || isempty(fam.keys)) ||
            throw(ArgumentError("mod_vars_stc!: $old has $(length(fam.keys)) columns already; " *
                                "declare the stochastic variables before any row or bound is generated"))
        delete!(st.families, old)                  # no VAR_X beside VAS_X, also when VAS_X was declared by hand
        i = findfirst(==(old), st.order)
        if haskey(st.families, new)                # declared already: it keeps its place; VAR_X leaves the order
            i === nothing || deleteat!(st.order, i)
            continue
        end
        st.families[new] = VarFamily(spec)
        i === nothing ? push!(st.order, new) : (st.order[i] = new)
    end
    return tm
end
