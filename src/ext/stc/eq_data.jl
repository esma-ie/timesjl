# M1.3 change 74: the uncertain data the equation files read in a stochastic run, one function per
# GAMS line, called by the builders of the core families where their GAMS file has the line.
#
# 74b: the uncertain demand projection S_COM_PROJ in the commodity balance and the peak equation.
#
# GAMS: eqcombal.mod L109-110 and eqpeak.mod L81-82, v4.9.8. Both files set, just before the demand
# term,
#
#     $IFI %STAGES% == YES $SETLOCAL SWS 'PROD(SW_MAP(T,SOW,J,WW)$S_COM_PROJ(R,T,C,J,WW),S_COM_PROJ(R,T,C,J,WW))*'
#
# and write the term as `(%SWS% COM_PROJ(R,T,C)$(NOT RD_NLP(R,C)) + ...) * COM_FR%MX%(R,T,C,S)`. So
# the deterministic projection COM_PROJ(R,T,C), and only it, is multiplied by the product of the
# multipliers S_COM_PROJ(R,T,C,J,WW) over the stages J and original SOWs WW that SW_MAP(T,SOW,J,WW)
# gives the row's SOW in period T (stages.stc L171). A product over nothing is 1.
#
# The test is `$IFI`, so it also holds in a SENSIS run, where %STAGES% is `Yes` (maindrv.mod L34)
# and the SOW tags are the deterministic ones (%SWT% and %SOW% are empty, maindrv.mod L67). The
# row then has no SOW index and the name SOW inside the PROD is not controlled by the row: the
# PROD controls it together with J and WW, and runs over the members the set SOW has when the
# model is generated (solve.stc L49 leaves one SOW in it for each solve of a SENSIS run).

"""
    com_proj_stc(tm) -> Union{Nothing,Function}

The factor `%SWS%` of eqcombal.mod L109 and eqpeak.mod L81 (v4.9.8) in front of COM_PROJ(R,T,C):
`nothing` when `%STAGES%` is not YES in any case (`stages_on_stc`; the two lines are `\$IFI`),
so that the builders keep their deterministic term untouched; else a function `(r, t, c) -> GNum`,

    PROD(SW_MAP(T,SOW,J,WW)\$S_COM_PROJ(R,T,C,J,WW), S_COM_PROJ(R,T,C,J,WW))

for the SOW of the row being generated (`tm.tags.sow`, set by `set_sow!`) under the stochastic
tags. Under the deterministic tags (a SENSIS run) the product also runs over the members of the
set SOW (see the file header). The factors are multiplied in the order of SW_MAP's records (SOW,
then J, then WW, each in the order of its set); a record of S_COM_PROJ with the value EPS counts
(`\$` holds for EPS) and makes the product EPS. With no factor the product is 1.

GAMS: eqcombal.mod L109-110; eqpeak.mod L81-82; stages.stc L171 (SW_MAP), v4.9.8.
"""
function com_proj_stc(tm)
    stages_on_stc(tm) || return nothing
    x = get!(tm.cache, "COM_PROJ_STC") do
        ordw = Dict(k[1] => i for (i, k) in enumerate(gset(tm, "ALLSOW").keys))
        ordj = Dict(k[1] => i for (i, k) in enumerate(gset(tm, "J").keys))
        recs = sort!(collect(gset_opt(tm.data, "SW_MAP", 4).keys); by=k -> (ordw[k[2]], ordj[k[3]], ordw[k[4]]))
        map_of = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()     # (T,SOW) => the (J,WW) of SW_MAP(T,SOW,J,WW)
        map_of_t = Dict{String,Vector{NTuple{3,String}}}()            # T => the (SOW,J,WW), for the set SOW as a whole
        sows = Set(k[1] for k in gset_opt(tm.data, "SOW", 1).keys)
        for (t, w, j, ww) in recs
            push!(get!(() -> NTuple{2,String}[], map_of, (t, w)), (j, ww))
            w in sows && push!(get!(() -> NTuple{3,String}[], map_of_t, t), (w, j, ww))
        end
        (; map_of, map_of_t, proj=gparam_opt(tm.data, "S_COM_PROJ", 5))
    end
    none2, none3 = NTuple{2,String}[], NTuple{3,String}[]
    return function (r, t, c)
        f = GNum(1.0)
        if tm.tags.stochastic                           # SOW is the row's (%SWT%: SW_T(T,SOW))
            for (j, ww) in get(x.map_of, (t, tm.tags.sow), none2)
                haskey(x.proj, (r, t, c, j, ww)) && (f *= gv(x.proj, (r, t, c, j, ww)))
            end
        else                                            # SENSIS: the PROD controls SOW as well
            for (_, j, ww) in get(x.map_of_t, t, none3)
                haskey(x.proj, (r, t, c, j, ww)) && (f *= gv(x.proj, (r, t, c, j, ww)))
            end
        end
        return f
    end
end
