# M1.7 change 7: init_ext.abs, the ABS extension's part of the init segment (maindrv.mod L55),
# after init_ext.vda (initmty.mod L469 puts ABS after VDA in %EXTEND%).
#
# GAMS: init_ext.abs L9-33, v4.9.8. R is REG, P PRC, C COM, IO IN_OUT, BD the bound types LO, FX,
# UP. The declarations (initmty.abs L8-56, init_ext.abs L9) are the DD reader's, or stand in the
# dump. `OPTION a < b` projects b onto a's index positions (G26, G31); a loop's condition on a
# scalar is tested again for each member (G30).

"""
    abs_on(tm) -> Bool

The ABS extension is loaded: `\$IFI '%ABS%' == YES` at initmty.mod L469. Every step of the
extension is behind this test, as several of its statements act without any reserve data.
"""
abs_on(tm) = switch_yes(tm.switches, "ABS")

# SMAX over the values given: -INF without any, EPS where only zeros tie with an EPS (G124)
gsmax(xs) = reduce(gmax, xs; init=GNum(-Inf))

"""
    init_ext_abs!(tm) -> tm

init_ext.abs L9-33 on the state after init_ext.vda: BS_RTYPE rounded to -5..5; the reserve
commodities taken out of TOP for the processes with BS_RMAX or BS_STIME and put in the NRG type
RATE alone; BS_ABD, BS_ANEG, BS_APOS; the data of commodities that are no reserves removed.

RP_UPR gets one 'FX' record, for the first process with BS_RMAX: it makes CARD(RP_UPR) nonzero,
which timslice.mod L110 tests before it computes RS_HR.

GAMS: init_ext.abs L9-33, v4.9.8.
"""
function init_ext_abs!(tm)
    # L11: OPTION BS_BSC<BS_RMAX, TRACKP<BS_BSC; Z=CARD(TRACKP)
    rmax = gvalues(tm, "BS_RMAX", 5)
    stime = gvalues(tm, "BS_STIME", 4)
    bsc = project(keys(rmax), (1, 3, 4))
    trackp = project(bsc, (1, 2))
    # L12: BS_RTYPE(R,C)$BS_RTYPE(R,C) = SIGN(BS_RTYPE(R,C))*ROUND(MIN(5,ABS(BS_RTYPE(R,C))))
    rtype = Dict{NTuple{2,String},Float64}()
    for (k, x) in gvalues(tm, "BS_RTYPE", 2)
        y = sign(x) * grnd(GNum(min(5.0, abs(x)))).v
        y == 0 || (rtype[k] = y)
    end
    # L14: LOOP(TRACKP(R,P)$Z,RP_UPR(R,P,'FX')=Z; Z=0)   (the first member only, G30)
    rp_upr = gmembers(tm, "RP_UPR", 3)
    for (r, p) in first(gams_sort!(collect(trackp), tm.data), 1)
        push!(rp_upr, (r, p, "FX"))
    end
    gput_scalar!(tm, "Z", 0.0)
    # L15: TRACKP(R,P)$=SUM((C,BD)$BS_STIME(R,P,C,BD),1)
    bd = Set(k[1] for k in gset(tm, "BD").keys)
    foreach(k -> k[4] in bd && push!(trackp, (k[1], k[2])), keys(stime))
    # L16: TOP(TRACKP(R,P),C,IO)$BS_RTYPE(R,C) = NO
    top = gmembers(tm, "TOP", 4)
    filter!(k -> !((k[1], k[2]) in trackp && haskey(rtype, (k[1], k[3]))), top)
    # L17: NRG_TMAP(R,NRG_TYPE,C)$BS_RTYPE(R,C) = DIAG(NRG_TYPE,'RATE')
    tmap = gmembers(tm, "NRG_TMAP", 3)
    filter!(k -> !haskey(rtype, (k[1], k[3])), tmap)
    for (r, c) in keys(rtype), (ty,) in gset(tm, "NRG_TYPE").keys
        uppercase(ty) == "RATE" && push!(tmap, (r, ty, c))
    end
    # L21-24: BS_ABD(R,C,'LO')$(BS_RTYPE(R,C)<0), BS_ABD(R,C,'UP')$(BS_RTYPE(R,C)>0); BS_ANEG, BS_APOS
    abd, aneg, apos = gmembers(tm, "BS_ABD", 3), gmembers(tm, "BS_ANEG", 2), gmembers(tm, "BS_APOS", 2)
    foreach(((k, x),) -> push!(abd, (k..., x < 0 ? "LO" : "UP")), rtype)
    for k in abd
        k[3] == "LO" && push!(aneg, k[1:2])
        k[3] == "UP" && push!(apos, k[1:2])
    end
    # L26-33: the values of commodities without BS_RTYPE removed
    for (n, N, c) in (("BS_DEMDET", 5, 4), ("BS_OMEGA", 4, 3), ("BS_DELTA", 4, 3), ("BS_LAMBDA", 3, 3), ("BS_DETWT", 3, 3),
                      ("BS_SIGMA", 5, 3), ("BS_RMAX", 5, 4), ("BS_STIME", 4, 3))
        gput!(tm, n, filter!(kv -> haskey(rtype, (kv[1][1], kv[1][c])), gvalues(tm, n, N)))
    end
    gput!(tm, "BS_BSC", bsc)
    gput!(tm, "BS_RTYPE", rtype)
    gput!(tm, "RP_UPR", rp_upr)
    gput!(tm, "TOP", top)
    gput!(tm, "NRG_TMAP", tmap)
    gput!(tm, "BS_ABD", abd)
    gput!(tm, "BS_ANEG", aneg)
    gput!(tm, "BS_APOS", apos)
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())                       # L18
    return tm
end
