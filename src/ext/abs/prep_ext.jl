# M1.7 change 7: prep_ext.abs, the ABS extension's part of preppm.mod L217, after prep_ext.vda.
#
# GAMS: prep_ext.abs L10-35 with fillparm.gms and prepparm.gms (src/prep/interp.jl), v4.9.8.
# T is MILESTONYR, V MODLYEAR, LL ALLYEAR; `LL--ORD(LL)` is the year '0' (G31), `S+STOA(S)` is
# ANNUAL. `OPTION a < b` between two parameters of the same dimension moves the values (G31).

"""
    prep_ext_abs!(st::InterpState) -> st

prep_ext.abs L10-35: the reserve commodities into RC, the groups BS_K, the work parameter BS_RTCS
(BS_DEMDET, BS_OMEGA and BS_DELTA by kind RSP), the inter- and extrapolation of the ABS
parameters, and the clean-up: BS_OMEGA rounded, BS_SIGMA and BS_BNDPRS only where BS_LAMBDA is
not zero, BS_RMAX only for the (process, reserve) pairs with a positive value in some year, which
get the mark BS_RMAX(R,'0',P,C,'ANNUAL') = 1.

GAMS: prep_ext.abs L10-35, v4.9.8.
"""
function prep_ext_abs!(st::InterpState)
    tm = st.tm
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    V = [k[1] for k in gset(tm, "MODLYEAR").keys]
    tset = Set(T)
    bd = Set(k[1] for k in gset(tm, "BD").keys)
    rtp = gset(tm, "RTP").members
    # L10: RC(R,C) $= BS_RTYPE(R,C)
    gput!(tm, "RC", union!(gmembers(tm, "RC", 2), keys(gvalues(tm, "BS_RTYPE", 2))))
    # L11: LOOP((RP,ITEM)$GR_GENMAP(RP,ITEM),BS_K(ITEM)=YES)
    bs_k = gmembers(tm, "BS_K", 1)
    rp = gset(tm, "RP").members
    foreach(k -> (k[1], k[2]) in rp && push!(bs_k, (k[3],)), keys(gvalues(tm, "GR_GENMAP", 3)))
    # L12: LOOP((R,T,C,P,BD)$BS_SHARE(R,T,C,P,BD),BS_K(P)=YES)   (P a process label)
    prc = gset(tm, "PRC").members
    foreach(k -> (k[2] in tset && (k[4],) in prc && k[5] in bd) && push!(bs_k, (k[4],)), keys(gvalues(tm, "BS_SHARE", 5)))
    gput!(tm, "BS_K", bs_k)
    # L15: OPTION BS_RTCS < BS_DEMDET   (BS_DEMDET(R,YEAR,RSP,C,S) -> BS_RTCS(RSP,R,YEAR,C,S))
    rtcs = Dict{NTuple{5,String},Float64}((k[3], k[1], k[2], k[4], k[5]) => x for (k, x) in gvalues(tm, "BS_DEMDET", 5))
    # L16-17: BS_RTCS('OMEGA',R,YEAR,C,S) $= BS_OMEGA(R,YEAR,C,S); BS_RTCS('DELTA',R,YEAR,C,S) $= BS_DELTA(R,YEAR,C,S)
    foreach(((k, x),) -> rtcs[("OMEGA", k...)] = x, gvalues(tm, "BS_OMEGA", 4))
    foreach(((k, x),) -> rtcs[("DELTA", k...)] = x, gvalues(tm, "BS_DELTA", 4))
    gput!(tm, "BS_RTCS", rtcs)

    # --- L20-27: interpolation and extrapolation -----------------------------------------------------------
    yes = k -> true
    rtpk = k -> (k[1], k[2], k[3]) in rtp                               # 'RTP(R,V,P)', 'RTP(R,T,P)'
    ge0 = (x, k) -> x >= 0
    fillparm!(st, "BS_LAMBDA", "R", "C", pd(",'0','0','0','0','0'"), T, yes, ge0)
    fillparm!(st, "BS_DETWT", "R", "C", pd(",'0','0','0','0','0'"), T, yes, ge0)
    fillparm!(st, "BS_SIGMA", "R", "C,BS_K,S", pd(",'0','0','0'"), T, yes, ge0)
    fillparm!(st, "BS_SHARE", "R", "C,BS_K,BD", pd(",'0','0','0'"), T, yes, ge0)
    fillparm!(st, "BS_RTCS", "RSP,R", "C,S", pd(",'0','0','0'"), T, yes, ge0)
    fillparm!(st, "BS_MAINT", "R", "P,S", pd(",'0','0','0','0'"), V, rtpk, ge0)
    fillparm!(st, "BS_RMAX", "R", "P,C,S", pd(",'0','0','0'"), V, rtpk, ge0)
    prepparm!(st, "BS_BNDPRS", "R", "P,C,S,BD", pd(",'0'"), T, rtpk, GNum(1.0))

    # --- L30-35: clean-up ------------------------------------------------------------------------------------
    lambda0 = let l = gvalues(tm, "BS_LAMBDA", 3)
        (r, t, c) -> gv(l, (r, t, c)).v == 0                            # BS_LAMBDA(R,T,C)=0, EPS too (G12)
    end
    # L30: BS_RTCS(RSP('OMEGA'),R,T,C,S)$BS_RTCS(RSP,R,T,C,S) = ROUND(BS_RTCS(RSP,R,T,C,S))
    rtcs = gvalues(tm, "BS_RTCS", 5)
    for (k, x) in collect(rtcs)
        (k[1] == "OMEGA" && k[3] in tset) && gassign!(rtcs, k, grnd(GNum(x)))
    end
    gput!(tm, "BS_RTCS", rtcs)
    # L31: BS_SIGMA(R,T,C,BS_K,S)$(BS_LAMBDA(R,T,C)=0)=0
    gput!(tm, "BS_SIGMA", filter!(((k, _),) -> !(k[2] in tset && (k[4],) in bs_k && lambda0(k[1], k[2], k[3])), gvalues(tm, "BS_SIGMA", 5)))
    # L32: BS_RMAX(R,LL--ORD(LL),P,C,S+STOA(S)) $= (BS_RMAX(R,LL,P,C,S)>0)
    rmax = gvalues(tm, "BS_RMAX", 5)
    annual = gset(tm, "ANNUAL").keys[1][1]
    pos = project((k for (k, x) in rmax if x > 0), (1, 3, 4))
    foreach(k -> rmax[(k[1], "0", k[2], k[3], annual)] = 1.0, pos)
    # L33: BS_RMAX(R,LL,P,C,S)$(NOT BS_RMAX(R,'0',P,C,'ANNUAL'))=0
    marked = Set((k[1], k[3], k[4]) for k in keys(rmax) if k[2] == "0" && k[5] == annual)
    filter!(((k, _),) -> (k[1], k[3], k[4]) in marked, rmax)
    gput!(tm, "BS_RMAX", rmax)
    # L34: BS_BNDPRS(R,T,P,C,S,BD)$((BS_LAMBDA(R,T,C)=0)$BS_BNDPRS(R,T,P,C,S,BD))=0
    gput!(tm, "BS_BNDPRS", filter!(((k, _),) -> !(k[2] in tset && k[6] in bd && lambda0(k[1], k[2], k[4])), gvalues(tm, "BS_BNDPRS", 6)))
    # L35: OPTION BS_BSC < BS_RMAX, CLEAR=BS_OMEGA
    gput!(tm, "BS_BSC", marked)
    gput!(tm, "BS_OMEGA", Dict{NTuple{4,String},Float64}())
    return st
end
