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
# builders cannot disagree. Today `sow_tags` reads the STAGES switch as the run file wrote it,
# not as maindrv.mod L33-35 leave it: a run file with SPINES YES and no STAGES line gets the
# deterministic tags, and so the VAR_ families here, where GAMS declares VAS_. That is a fault of
# the tags, not of this file, and is put right there (asked of the managing session; SPINES is
# change 75). With STAGES YES written so in the run file, and in a SENSIS run, the two readings
# agree.
#
# Not here: the variables the extensions declare with the same tags, some with the SOW index
# not last. Of the translated extensions, each with the part of change 74 that translates its
# family: prepret.dsc L46 `%VAR%_DRCAP(R,ALLYEAR,LL,P%SWD%,J)`; mod_vars.dsc L14-15
# `%VAR%_DNCAP(R,ALLYEAR,P%SWD%,UNIT)` and `%VAR%_SNCAP(R,ALLYEAR,P%SWD%)`; powerflo.vda
# L209-211 `%VAR%_GRIDIO`, `%VAR%_XCAP` and `%VAR%_COMAUX`, and L401 `%VAR%_GRIDIO` again. The
# extensions that are not translated declare more (mod_vars.abs L11-13, mod_vars.cli L11-12,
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
are the stochastic ones (`tm.tags.stochastic`, which stands for maindrv.mod L66; see the file
header for a SPINES run, where the tags do not yet follow L35), and nothing on a second call.

As in GAMS, a declaration makes no column: `addterm!` and `setbound!` make `VAS_X(key,W)` when a
row or a bound first names it. After this call a literal `VAR_X` of these families is not
declared, as in GAMS, where such a reference would not compile; `getvar!` throws a `KeyError`
for it. The call must come before the first column: a `VAR_X` family that already has columns
is an error.

GAMS: mod_vars.mod L15-87 at maindrv.mod L77, after L66 (`\$IF %STAGES%==YES \$%SW_TAGS%`);
stages.stc L12, v4.9.8.
"""
function mod_vars_stc!(tm)
    tm.tags.stochastic || return tm
    st = tm.vars
    for (det, spec) in zip(MOD_VARS, mod_vars_stc())
        old, new = uppercase(det.name), uppercase(spec.name)
        old == new && continue                     # L67, L76, L77
        haskey(st.families, new) && continue       # declared already
        fam = get(st.families, old, nothing)
        (fam === nothing || isempty(fam.keys)) ||
            throw(ArgumentError("mod_vars_stc!: $old has $(length(fam.keys)) columns already; " *
                                "declare the stochastic variables before any row or bound is generated"))
        st.families[new] = VarFamily(spec)
        delete!(st.families, old)
        i = findfirst(==(old), st.order)
        i === nothing ? push!(st.order, new) : (st.order[i] = new)
    end
    return tm
end
