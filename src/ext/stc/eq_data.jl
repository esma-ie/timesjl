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
# The test is `$IFI`, so in GAMS it also holds in a SENSIS run, where %STAGES% is `Yes`
# (maindrv.mod L34) and the SOW tags are the deterministic ones (%SWT% and %SOW% are empty,
# maindrv.mod L67). The row then has no SOW index and the name SOW inside the PROD is not
# controlled by the row. NOT TRANSLATED HERE, and a SENSIS run is refused: by `init_ext!`
# (`init_ext_vda_unported`) and by `generate!` (`untranslated_families`, as the STAGES variant).
# Only the builders called one by one give rows for such a model: under the deterministic tags
# `com_proj_stc` gives no factor, and they write the deterministic term, as before change 74b.
# The reason: the factor then depends on what the set SOW holds when each model is generated, and
# solve.stc changes SOW between its solves (L49 and L82 in its two loops, L99 for a single run in
# phase 2), which is change 76. A trial reading (the product over every member of SOW in GAMS's
# pre-solve dump) was compared with GAMS's matrix of demo12_sensis and was wrong: 6 EQG_COMBAL
# right-hand sides differ with it, 3 without any factor. U34 has the other readings tried.

"""
    com_proj_stc(tm) -> Union{Nothing,Function}

The factor `%SWS%` of eqcombal.mod L109 and eqpeak.mod L81 (v4.9.8) in front of COM_PROJ(R,T,C),
for a model with the stochastic SOW tags (`tm.tags.stochastic`: %STAGES% exactly YES at
maindrv.mod L66): a function `(r, t, c) -> GNum`,

    PROD(SW_MAP(T,SOW,J,WW)\$S_COM_PROJ(R,T,C,J,WW), S_COM_PROJ(R,T,C,J,WW))

for the SOW of the row being generated (`tm.tags.sow`, set by `set_sow!`). The factors are
multiplied in the order of SW_MAP's records (SOW, then J, then WW, each in the order of its
set); a record of S_COM_PROJ with the value EPS counts (`\$` holds for EPS) and makes the
product EPS. With no factor the product is 1.

`nothing` otherwise, so that the builders keep their deterministic term untouched. That is
GAMS when %STAGES% is not YES in any case. It is not GAMS in a SENSIS run, where the two lines
hold too (`\$IFI`) under the deterministic tags: left to change 76. Until then a SENSIS run is
refused (`init_ext_vda_unported`, `untranslated_families`), and only the builders called one by
one give the deterministic term (see the file header).

GAMS: eqcombal.mod L109-110; eqpeak.mod L81-82; stages.stc L171 (SW_MAP), v4.9.8.
"""
function com_proj_stc(tm)
    tm.tags.stochastic || return nothing            # SENSIS (`Yes` at L66, deterministic tags): change 76
    x = get!(tm.cache, "COM_PROJ_STC") do
        ordw = Dict(k[1] => i for (i, k) in enumerate(gset(tm, "ALLSOW").keys))
        ordj = Dict(k[1] => i for (i, k) in enumerate(gset(tm, "J").keys))
        recs = sort!(collect(gset_opt(tm.data, "SW_MAP", 4).keys); by=k -> (ordw[k[2]], ordj[k[3]], ordw[k[4]]))
        map_of = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()     # (T,SOW) => the (J,WW) of SW_MAP(T,SOW,J,WW)
        for (t, w, j, ww) in recs
            push!(get!(() -> NTuple{2,String}[], map_of, (t, w)), (j, ww))
        end
        (; map_of, proj=gparam_opt(tm.data, "S_COM_PROJ", 5))
    end
    none2 = NTuple{2,String}[]
    return function (r, t, c)
        f = GNum(1.0)
        for (j, ww) in get(x.map_of, (t, tm.tags.sow), none2)      # SOW is the row's (%SWT%: SW_T(T,SOW))
            haskey(x.proj, (r, t, c, j, ww)) && (f *= gv(x.proj, (r, t, c, j, ww)))
        end
        return f
    end
end
