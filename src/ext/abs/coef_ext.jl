# M1.7 change 7: coef_ext.abs, the ABS extension's part of maindrv.mod L73, after coef_ext.vda.
#
# GAMS: coef_ext.abs L10-114, v4.9.8. T is MILESTONYR, V MODLYEAR, LL ALLYEAR, S TS SL ALL_TS,
# C COM COM, RP and RC the sets of that name, RTC and RTP too, BD the labels LO, FX, UP.
# `x$c<y` and `x$c=0` test the value `x$c` (`$` binds first, G46); a plain `=` with a `$` on the
# right also deletes; PROD over no member is 1; `NOT a+b` is `NOT (a+b)` (G37); SMAX over no
# member is -INF and an EPS counts as 0 that wins a tie (G124).

"""
    coef_ext_abs!(tm) -> tm

coef_ext.abs L10-114 on the state after coef_ext.vda:

- L10-35: the processes that provide reserves, classed: BS_STGP (storage), BS_SUPP (supply),
  BS_ENDP (end use), BS_NEGP (with negative provision);
- L38-61: BS_PRS and the levels of BS_RTCS, BS_OMEGA, BS_DELTA, BS_MAINT, BS_RMAX, BS_SIGMA; the
  limit of maintenance in ACT_UPS(..,'N');
- L64-70: defaults from BS_LAMBDA and between opposite reserves;
- L73-92: the imbalance topology BS_TOP, the timeslices BS_COMTS, and the reserve commodities' own
  place in the commodity balance;
- L95-109: BS_RMAX made monotone over the reserve types (a QA log line where a value is reset),
  RPC_CONLY the (vintage, reserve) pairs with a limit equation, BS_SBD;
- L112-114: BS_UCMAP, and COEF_AF for the periods in which a process has no capacity of its own.

GAMS: coef_ext.abs L10-114, v4.9.8.
"""
function coef_ext_abs!(tm)
    S2 = Dict{NTuple{2,String},Vector{String}}
    mem(n) = gset(tm, n).members
    lab(n) = [k[1] for k in gset(tm, n).keys]
    sorted(s) = gams_sort!(collect(s), tm.data)
    byrp(ks, j) = (d = S2(); foreach(k -> pushat!(d, (k[1], k[2]), k[j]), ks); d)
    at(d, r, p) = get(d, (r, p), String[])
    T, all_ts = lab("MILESTONYR"), lab("ALL_TS")
    tset, vset, bds = Set(T), Set(lab("MODLYEAR")), lab("BD")
    annual = lab("ANNUAL")[1]
    rp, rp_std, rp_stg, rp_flo = mem("RP"), mem("RP_STD"), mem("RP_STG"), mem("RP_FLO")
    prc_cap, top = mem("PRC_CAP"), mem("TOP")
    rtype, aneg, abd = gvalues(tm, "BS_RTYPE", 2), mem("BS_ANEG"), gset(tm, "BS_ABD")
    nrg_elc(r, c) = (r, "ELC", c) in mem("NRG_TMAP")
    stg_of = byrp(gset(tm, "RPC_STG").keys, 3)
    res_of = Dict{String,Vector{String}}()                                # R => C with BS_RTYPE, GAMS order
    foreach(k -> pushat!(res_of, k[1], k[2]), sorted(keys(rtype)))
    res(r) = get(res_of, r, String[])

    # --- L10-22: storage --------------------------------------------------------------------------------------
    # L10: BS_BSC(RP,C)$(NOT PRC_CAP(RP))=NO
    bsc = filter!(k -> !((k[1], k[2]) in rp && !((k[1], k[2]) in prc_cap)), gmembers(tm, "BS_BSC", 3))
    # L11: OPTION TRACKP < BS_STIME, RP_PRC < COEF_AFUPS
    stime = gvalues(tm, "BS_STIME", 4)
    trackp = project(keys(stime), (1, 2))
    rp_prc = project(keys(gvalues(tm, "COEF_AFUPS", 4)), (1, 3))
    # L12: RP_PRC(RP_PRC)=TRACKP(RP_PRC); OPTION TRACKP < BS_BSC
    intersect!(rp_prc, trackp)
    trackp = project(bsc, (1, 2))
    # L13: TRACKPC(RPC(R,P,C)) $= NRG_TMAP(R,'ELC',C)   (added to what TRACKPC holds)
    trackpc = gmembers(tm, "TRACKPC", 3)
    foreach(k -> nrg_elc(k[1], k[3]) && push!(trackpc, k), mem("RPC"))
    elc(k, c) = (k..., c) in trackpc
    # L15: BS_ENDP(RP_STG(RP))$SUM(TOP(TRACKPC(RPC_STG(RP,C)),'IN'),1)=YES
    endp = gmembers(tm, "BS_ENDP", 2)
    foreach(k -> any(c -> elc(k, c) && (k..., c, "IN") in top, at(stg_of, k...)) && push!(endp, k), rp_stg)
    # L17: BS_STGP(RP_PRC(RP))$SUM(TOP(RPC_STG(TRACKPC(RP,C)),'OUT'),1)=YES
    # L18: BS_STGP(RP_PRC(RP))$SUM(TOP(RPC_STG(RP,C),'OUT'),NOT TRACKPC(RP,C))=NO
    # L19: BS_STGP(RP_PRC(RP))$(((NOT BS_ENDP(RP))+TRACKP(RP))$PRC_SC(RP))=NO
    stgp = gmembers(tm, "BS_STGP", 2)
    prc_sc = gparam_opt(tm.data, "PRC_SC", 2)
    for k in rp_prc
        k in rp || continue
        outs = [c for c in at(stg_of, k...) if (k..., c, "OUT") in top]
        any(c -> elc(k, c), outs) && push!(stgp, k)
        any(c -> !elc(k, c), outs) && delete!(stgp, k)
        (!(k in endp) || k in trackp) && haskey(prc_sc.values, k) && delete!(stgp, k)
    end
    # L20: BS_STIME(BS_STGP(R,P),C,'UP')$BS_RTYPE(R,C)=SMAX(BD,BS_STIME(R,P,C,BD))
    for (r, p) in stgp, c in res(r)
        gassign!(stime, (r, p, c, "UP"), gsmax([gv(stime, (r, p, c, b)) for b in bds]))
    end
    # L21: BS_STIME(RP,C,BD)$((NOT BS_STGP(RP))$BS_STIME(RP,C,BD))=NO
    filter!(((k, _),) -> !((k[1], k[2]) in rp && !((k[1], k[2]) in stgp) && k[4] in bds), stime)
    # L22: BS_BSC(BS_STGP,C)=NO
    filter!(k -> !((k[1], k[2]) in stgp), bsc)

    # --- L24-35: supply, end use, negative provision ---------------------------------------------------------------
    # L24: OPTION RP_GRP<NCAP_AFCS   (NCAP_AFCS(REG,ALLYEAR,PRC,CG,TS))
    rp_grp = project(keys(gvalues(tm, "NCAP_AFCS", 5)), (1, 3, 4))
    supp = gmembers(tm, "BS_SUPP", 2)
    pg_of, grp_of, spg_of = byrp(mem("RPC_PG"), 3), byrp(rp_grp, 3), byrp(mem("RPC_SPG"), 3)
    elcout(k, cs) = any(c -> elc(k, c) && (k..., c, "OUT") in top, cs)
    # L25: BS_SUPP(TRACKP(RP_STD(RP)))$SUM(TOP(RPC_PG(TRACKPC(RP,C)),'OUT'),1)=YES
    # L26: BS_SUPP(TRACKP(RP_STG(RP)))$SUM(TOP(TRACKPC(RP_GRP(RP,C)),'OUT'),1)=YES
    for k in trackp
        k in rp_std && elcout(k, at(pg_of, k...)) && push!(supp, k)
        k in rp_stg && elcout(k, at(grp_of, k...)) && push!(supp, k)
    end
    # L27: BS_SUPP(BS_ENDP(RP))$SUM(TOP(RPC_STG(RP,C),'OUT'),NOT TRACKPC(RP,C))=NO
    foreach(k -> any(c -> !elc(k, c) && (k..., c, "OUT") in top, at(stg_of, k...)) && delete!(supp, k), endp)
    # L28: BS_SUPP(BS_SUPP(RP_STD(RP)))$PROD(RPC_SPG(RP,C),TRACKPC(RP,C))=NO   (1 without any RPC_SPG)
    filter!(k -> !(k in rp_std && all(c -> elc(k, c), at(spg_of, k...))), supp)
    # L29: BS_SUPP(BS_STGP)=NO
    setdiff!(supp, stgp)
    # L31: TRACKP(RP_STG)=YES
    union!(trackp, rp_stg)
    # L32: BS_ENDP(TRACKP(RP_FLO(RP)))=(NOT BS_SUPP(RP)+BS_STGP(RP))
    for k in trackp
        k in rp_flo || continue
        (k in supp || k in stgp) ? delete!(endp, k) : push!(endp, k)
    end
    # L33: BS_BSC(BS_ENDP(R,P),C)$((NOT RP_PGACT(R,P))$BS_ANEG(R,C))=NO
    pgact = mem("RP_PGACT")
    filter!(k -> !((k[1], k[2]) in endp && !((k[1], k[2]) in pgact) && (k[1], k[3]) in aneg), bsc)
    bsc_of = byrp(sorted(bsc), 3)
    # L34: BS_NEGP(TRACKP(R,P))=SUM(BS_BSC(R,P,C)$BS_ANEG(R,C),1)
    negp = gmembers(tm, "BS_NEGP", 2)
    foreach(k -> any(c -> (k[1], c) in aneg, at(bsc_of, k...)) ? push!(negp, k) : delete!(negp, k), trackp)
    # L35: BS_NEGP(BS_SUPP(RP))$RP_UPL(RP,'FX')=YES
    rp_upl = gmembers(tm, "RP_UPL", 3)
    foreach(k -> (k..., "FX") in rp_upl && push!(negp, k), supp)

    # --- L38-61: levels ---------------------------------------------------------------------------------------------
    # L38: BS_PRS(PRC_TS(TRACKP(RP),S))$(RP_STD(RP)+RPS_STG(RP,S))=YES
    prs = gmembers(tm, "BS_PRS", 3)
    rps_stg = mem("RPS_STG")
    foreach(k -> ((k[1], k[2]) in trackp && ((k[1], k[2]) in rp_std || k in rps_stg)) && push!(prs, k), mem("PRC_TS"))
    # L40: VDA_FLOP(R,LL--ORD(LL),P,C,S+STOA(S))$STOA(S) $=BS_RMAX(R,LL,P,C,S)
    # L41: OPTION PRC_YMAX<VDA_FLOP,CLEAR=VDA_FLOP; PRC_YMAX(RP)$BS_PRS(RP,'ANNUAL')=NO
    # PRC_YMAX only counts here (it is cleared at L110): `ymax` holds the processes where it is not zero
    rmax = gvalues(tm, "BS_RMAX", 5)
    stoa = gparam_opt(tm.data, "STOA", 1)
    ymax = Set((k[1], k[3]) for k in keys(gvalues(tm, "VDA_FLOP", 5)))
    foreach(k -> haskey(stoa.values, (k[5],)) && push!(ymax, (k[1], k[3])), keys(rmax))
    filter!(k -> !(k in rp && (k..., annual) in prs), ymax)

    tr = TsTree(tm)
    rjlvl = gset(tm, "RJLVL").keys                                        # (J,R,TSL), the finest level first
    ordl = Dict(l => i for (i, l) in enumerate(lab("TSLVL")))
    stoal = gvalues(tm, "STOAL", 2)
    below(r, ts) = get(tr.below, (r, ts), String[])
    group(r, l) = get(tr.group, (r, l), String[])
    rtcs = gvalues(tm, "BS_RTCS", 5)
    rsp = lab("RSP")
    # L44-46: LOOP(COM_TSL(R,C,TSLVL)$BS_RTYPE(R,C),F=ORD(TSLVL)-1; LOOP(RJLVL(J,R,TSL)$(F>=ORD(TSL)), LOOP(TS_GROUP(R,TSL,TS),
    #   BS_RTCS(RSP,R,T,C,S)$(NOT BS_RTCS(RSP,R,T,C,S)) $= BS_RTCS(RSP,R,T,C,TS)$(STOAL(R,S)=F)$RS_BELOW(R,TS,S))))
    for (r, c, tslvl) in gset(tm, "COM_TSL").keys
        haskey(rtype, (r, c)) || continue
        f = ordl[tslvl] - 1
        gput_scalar!(tm, "F", f)
        for (_, rr, tsl) in rjlvl
            (rr == r && f >= ordl[tsl]) || continue
            for ts in group(r, tsl), s in below(r, ts)
                gv(stoal, (r, s)).v == f || continue
                for x in rsp, t in T
                    y = get(rtcs, (x, r, t, c, ts), nothing)
                    y === nothing || get!(rtcs, (x, r, t, c, s), y)
                end
            end
        end
    end
    # L48-49: BS_OMEGA(RTC,S)$= BS_RTCS('OMEGA',RTC,S); BS_DELTA(RTC,S)$= BS_RTCS('DELTA',RTC,S)
    rtc = mem("RTC")
    omega, delta = gvalues(tm, "BS_OMEGA", 4), gvalues(tm, "BS_DELTA", 4)
    for ((x, r, t, c, s), y) in rtcs
        (r, t, c) in rtc || continue
        x == "OMEGA" && (omega[(r, t, c, s)] = y)
        x == "DELTA" && (delta[(r, t, c, s)] = y)
    end
    # L51: OPTION RP_PRC<BS_MAINT; RP_PRC(RP_PRC(RP))=PRC_CAP(RP)$RP_STD(RP)+SUM(RPS_CAFLAC(PRC_TS(RP_STG(RP),S),BD),YES)
    maint = gvalues(tm, "BS_MAINT", 4)
    prc_ts = mem("PRC_TS")
    afc = Set((k[1], k[2]) for k in mem("RPS_CAFLAC") if (k[1], k[2], k[3]) in prc_ts && k[4] in bds)
    rp_prc = filter!(k -> !(k in rp) || (k in prc_cap && k in rp_std) || (k in rp_stg && k in afc), project(keys(maint), (1, 3)))
    # L52: BS_MAINT(R,V,P,S)$(NOT RP_PRC(R,P))=0; RP_UPL(RP_PRC,'FX')=YES
    filter!(((k, _),) -> !(k[2] in vset) || (k[1], k[3]) in rp_prc, maint)
    foreach(k -> push!(rp_upl, (k..., "FX")), rp_prc)
    # L53: ACT_UPS(RTP(R,T,P),S,'N')$BS_MAINT(RTP,S)=BS_MAINT(RTP,S)*MAX(1$(BS_MAINT(RTP,S)<=1),
    #        (1/G_YRFR(R,S)/8760)$(NOT COEF_AF(R,T,T,P,S,'UP')))$TS_CYCLE(R,S)
    rtp = mem("RTP")
    ups = gvalues(tm, "ACT_UPS", 5)
    coef_af = gvalues(tm, "COEF_AF", 6)
    yrfr, cycle = gparam(tm, "G_YRFR"), gparam_opt(tm.data, "TS_CYCLE", 2)
    for (r, t, p, s) in keys(maint)
        (t in tset && (r, t, p) in rtp) || continue
        x = gv(maint, (r, t, p, s))
        y = GZERO
        if haskey(cycle.values, (r, s))
            y = gif(1.0, x.v <= 1)
            haskey(coef_af, (r, t, t, p, s, "UP")) || (y = gmax(y, GNum(1.0) / gv(yrfr, (r, s)) / GNum(8760.0)))
        end
        gassign!(ups, (r, t, p, s, "N"), x * y)
    end
    # L54: LOOP((RLUP(R,TSLVL,TSL),TS_GROUP(R,TSL,TS)),BS_MAINT(RTP(R,V,P),TS)$((NOT BS_MAINT(RTP,TS))$PRC_TSL(R,P,TSLVL)$RP_PRC(R,P))
    #        =-MAX(0,SMAX(RS_BELOW1(R,TS,S),BS_MAINT(RTP,S))))
    rlup = gset(tm, "RLUP").keys                                          # (R,TSLVL,TSL): TSL the level above TSLVL
    prc_tsl = mem("PRC_TSL")
    vs_of = Dict{NTuple{2,String},Vector{String}}()                       # (R,P) => V of RTP(R,V,P), for BS_MAINT
    foreach(k -> (k[1], k[3]) in rp_prc && pushat!(vs_of, (k[1], k[3]), k[2]), gset(tm, "RTP").keys)
    for (r, tslvl, tsl) in rlup, ts in group(r, tsl), ((rr, p), vs) in vs_of
        (rr == r && (r, p, tslvl) in prc_tsl) || continue
        for v in vs
            haskey(maint, (r, v, p, ts)) && continue
            x = gsmax([gv(maint, (r, v, p, s)) for s in get(tr.below1, (r, ts), String[])])
            gassign!(maint, (r, v, p, ts), -gmax(GZERO, x))
        end
    end
    # L55-58: LOOP((RJLVL(J,R,TSL),RLUP(R,TSLVL,TSL)), LOOP(TS_GROUP(R,TSL,TS),
    #   BS_MAINT(RTP(R,V,P),S)$((NOT BS_MAINT(RTP,S))$BS_MAINT(RTP,TS)) = -ABS(BS_MAINT(RTP,TS))$RS_BELOW(R,TS,S);
    #   BS_RMAX(RTP(R,V,P),C,S)$((NOT BS_RMAX(RTP,C,S))$BS_PRS(R,P,S)$PRC_YMAX(R,P)) $= BS_RMAX(RTP,C,TS)$RS_BELOW(R,TS,S)))
    hasfiner = Set((k[1], k[3]) for k in rlup)
    rm_of = Dict{NTuple{2,String},Vector{NTuple{5,String}}}()             # (R,TS) => the BS_RMAX records above a finer level
    foreach(k -> (k[2] in vset && (k[1], k[2], k[3]) in rtp && (k[1], k[3]) in ymax) && pushat!(rm_of, (k[1], k[5]), k), keys(rmax))
    for (_, r, tsl) in rjlvl
        (r, tsl) in hasfiner || continue
        for ts in group(r, tsl)
            for ((rr, p), vs) in vs_of
                rr == r || continue
                for v in vs
                    x = get(maint, (r, v, p, ts), nothing)
                    x === nothing || foreach(s -> get!(maint, (r, v, p, s), -abs(x)), below(r, ts))
                end
            end
            for k in get(rm_of, (r, ts), NTuple{5,String}[]), s in below(r, ts)
                (r, k[3], s) in prs || continue
                k2 = (r, k[2], k[3], k[4], s)
                haskey(rmax, k2) && continue
                rmax[k2] = rmax[k]
                pushat!(rm_of, (r, s), k2)
            end
        end
    end
    # L60-61: LOOP(RJLVL(J,R,TSL)$(ORD(TSL)<4), LOOP(TS_GROUP(R,TSL,TS),
    #   BS_SIGMA(R,T,C,BS_K,S)$((NOT BS_SIGMA(R,T,C,BS_K,S))$FINEST(R,S)) $= BS_SIGMA(R,T,C,BS_K,TS)$RS_BELOW(R,TS,S)))
    sigma = gvalues(tm, "BS_SIGMA", 5)
    bs_k = lab("BS_K")
    finest = mem("FINEST")
    sk = Dict{NTuple{2,String},Vector{NTuple{3,String}}}()                # (R,TS) => (T,C,K)
    foreach(k -> (k[2] in tset && k[4] in bs_k) && pushat!(sk, (k[1], k[5]), (k[2], k[3], k[4])), keys(sigma))
    for (_, r, tsl) in rjlvl
        ordl[tsl] < 4 || continue
        for ts in group(r, tsl), (t, c, kk) in get(sk, (r, ts), NTuple{3,String}[]), s in below(r, ts)
            (r, s) in finest && get!(sigma, (r, t, c, kk, s), sigma[(r, t, c, kk, ts)])
        end
    end

    # --- L64-70: defaults --------------------------------------------------------------------------------------------
    # L64: BS_SHARE(RTC,BDNEQ,'N') $= BS_LAMBDA(RTC)
    share, lambda = gvalues(tm, "BS_SHARE", 5), gvalues(tm, "BS_LAMBDA", 3)
    for (k, x) in lambda, b in lab("BDNEQ")
        k in rtc && (share[(k..., b, "N")] = x)
    end
    # L65: RXX(BS_APOS(R,C),COM)$((BS_RTYPE(R,C)+BS_RTYPE(R,COM)=0)$BS_ANEG(R,COM)) = YES; L66: LOOP(RXX(R,C,COM), ...)
    for (r, c) in gset(tm, "BS_APOS").keys, c2 in res(r)
        ((r, c2) in aneg && rtype[(r, c)] + rtype[(r, c2)] == 0) || continue
        # L67-70: BS_SIGMA and BS_DELTA of each from the other, where it has none
        for (to, from) in ((c, c2), (c2, c))
            for (k, x) in collect(sigma)
                (k[1] == r && k[3] == from && k[2] in tset && k[4] in bs_k) && get!(sigma, (r, k[2], to, k[4], k[5]), x)
            end
            for (k, x) in collect(delta)
                (k[1] == r && k[3] == from && k[2] in tset) && get!(delta, (r, k[2], to, k[4]), x)
            end
        end
    end

    # --- L73-92: imbalance topology, timeslices, balance ------------------------------------------------------------
    # L73-75: LOOP((TRACKPC(RP_FLO(R,P),C),BS_K)$GR_GENMAP(R,P,BS_K),
    #   IF(GR_GENMAP(R,P,BS_K)>0,BS_TOP(TOP(R,P,C,IO))$TOP(R,P,C,'OUT')=YES;
    #   ELSE BS_TOP(TOP(R,P,C,IO))$(IPS(IO)+PRC_MAP(R,'STG',P))=YES))
    genmap = gvalues(tm, "GR_GENMAP", 3)
    bs_top = gmembers(tm, "BS_TOP", 4)
    ips, prc_map, iolab = Set(lab("IPS")), mem("PRC_MAP"), lab("IN_OUT")
    for (r, p, c) in trackpc, k in bs_k
        ((r, p) in rp_flo && haskey(genmap, (r, p, k))) || continue
        pos = genmap[(r, p, k)] > 0
        pos && !((r, p, c, "OUT") in top) && continue
        for io in iolab
            (r, p, c, io) in top || continue
            (pos || io in ips || (r, "STG", p) in prc_map) && push!(bs_top, (r, p, c, io))
        end
    end
    # L76: GR_GENMAP(R,P(BS_K),P)$PROD(PRC$GR_GENMAP(R,PRC,P),0)=1   (1 where no process maps to the group P)
    prc = mem("PRC")
    hasmap = Set((k[1], k[3]) for k in keys(genmap) if (k[2],) in prc)
    for r in lab("REG"), k in bs_k
        ((k,) in prc && !((r, k) in hasmap)) && (genmap[(r, k, k)] = 1.0)
    end
    # L80: OPTION RCS < BS_OMEGA; L81: LOOP(COM_TS(RCS(R,C,S)),BS_COMTS(R,C,TS)$RS_TREE(R,S,TS)=YES)
    comts = gmembers(tm, "BS_COMTS", 3)
    com_ts = mem("COM_TS")
    for (r, c, s) in project(keys(omega), (1, 3, 4))
        (r, c, s) in com_ts || continue
        foreach(ts -> (r, s, ts) in tr.rs_tree && push!(comts, (r, c, ts)), all_ts)
    end
    # L82: BS_DELTA(RTCS_VARC(RTC,S))$((NOT BS_DELTA(RTC,S))$BS_OMEGA(RTC,S)) = 1
    varc = mem("RTCS_VARC")
    foreach(k -> k in varc && get!(delta, k, 1.0), keys(omega))
    # L83: BS_SIGMA(RTC(R,T,C),BS_K,S)$((BS_LAMBDA(RTC)$BS_COMTS(R,C,S)=0)$BS_SIGMA(RTC,BS_K,S))=0
    filter!(((k, _),) -> !((k[1], k[2], k[3]) in rtc && k[4] in bs_k) ||
                         ((k[1], k[3], k[5]) in comts && gv(lambda, (k[1], k[2], k[3])).v != 0), sigma)
    # L84: LOOP((R,T,C,BS_K,S)$BS_SIGMA(R,T,C,BS_K,S),BS_RTK(R,T,BS_K)=YES)
    rtk = gmembers(tm, "BS_RTK", 3)
    foreach(k -> (k[2] in tset && k[4] in bs_k) && push!(rtk, (k[1], k[2], k[4])), keys(sigma))
    # L85: LOOP(COM_LIM(R,C,L)$BS_RTYPE(R,C),BS_OMEGA(R,'0',C,S)$BS_COMTS(R,C,S)=FINEST(R,S)$IPS(L)+COM_TS(R,C,S)$BD(L))
    for (r, c, l) in gset(tm, "COM_LIM").keys
        haskey(rtype, (r, c)) || continue
        for s in all_ts
            (r, c, s) in comts || continue
            x = (l in ips && (r, s) in finest) + (l in bds && (r, c, s) in com_ts)
            gassign!(omega, (r, "0", c, s), GNum(x))
        end
    end
    # L87-90: RHS_COMBAL(RTCS_VARC(R,T,C,S))$BS_RTYPE(R,C)=BS_COMTS(R,C,S); RCS_COMBAL(RTCS_VARC(R,T,C,S),'FX') $= BS_RTYPE(R,C);
    #   RHS_COMPRD(RTCS_VARC(R,T,C,S))$BS_RTYPE(R,C) = NO; RCS_COMPRD(RTCS_VARC(R,T,C,S),'FX')$BS_RTYPE(R,C) = NO
    # L91: COM_BNDPRD(RTCS_VARC(R,T,C,S),'UP')$((NOT BS_COMTS(R,C,S)$BS_LAMBDA(R,T,C))$BS_RTYPE(R,C)) = EPS
    combal, prd = gmembers(tm, "RHS_COMBAL", 4), gmembers(tm, "RHS_COMPRD", 4)
    rcombal, rprd = gmembers(tm, "RCS_COMBAL", 5), gmembers(tm, "RCS_COMPRD", 5)
    bndprd = gvalues(tm, "COM_BNDPRD", 5)
    for k in varc
        (r, t, c, s) = k
        haskey(rtype, (r, c)) || continue
        (r, c, s) in comts ? push!(combal, k) : delete!(combal, k)
        push!(rcombal, (k..., "FX"))
        delete!(prd, k)
        delete!(rprd, (k..., "FX"))
        ((r, c, s) in comts && haskey(lambda, (r, t, c))) || (bndprd[(k..., "UP")] = 0.0)
    end
    # L92: COM_AGG(R,T,C,C)$BS_RTYPE(R,C)=1; L93: RC_AGP(RC,'FX')$=BS_RTYPE(RC)
    agg, agp, rc = gvalues(tm, "COM_AGG", 4), gmembers(tm, "RC_AGP", 3), mem("RC")
    for (r, c) in keys(rtype)
        foreach(t -> agg[(r, t, c, c)] = 1.0, T)
        (r, c) in rc && push!(agp, (r, c, "FX"))
    end

    # --- L95-109: BS_RMAX over the reserve types --------------------------------------------------------------------
    # L95: BS_RMAX(R,V,P,C,S)$(BS_SUPP(R,P)$RP_STD(R,P)$RPS_CAFLAC(R,P,S,'UP'))=0
    caflac = mem("RPS_CAFLAC")
    filter!(((k, _),) -> !(k[2] in vset && (k[1], k[3]) in supp && (k[1], k[3]) in rp_std && (k[1], k[3], k[5], "UP") in caflac), rmax)
    # L96-98: LOOP((RC(R,C),BD)$BS_ABD(RC,BD),
    #   VDA_FLOP(RTP(R,V,P),C,S)$((BS_PRS(R,P,S)$PRC_YMAX(R,P)+ANNUAL(S))$BS_BSC(R,P,C)) =
    #     SMAX(BS_ABD(R,COM,BD)$((BS_RTYPE(RC)-BS_RTYPE(R,COM))*BDSIG(BD)<=0),BS_RMAX(RTP,COM,S)))
    # (BDSIG 1 for LO, -1 for UP: the largest BS_RMAX of C's own type and the faster ones of its direction)
    bdsig(b) = uppercase(b) == "LO" ? 1.0 : uppercase(b) == "UP" ? -1.0 : 0.0
    abd_of = S2()                                                         # (R,BD) => C of BS_ABD
    foreach(k -> pushat!(abd_of, (k[1], k[3]), k[2]), abd.keys)
    prs_of = byrp(prs, 3)
    flop = Dict{NTuple{5,String},Float64}()
    rtp_of = S2()                                                         # (R,P) => V of RTP, the processes with BS_BSC
    foreach(k -> haskey(bsc_of, (k[1], k[3])) && pushat!(rtp_of, (k[1], k[3]), k[2]), gset(tm, "RTP").keys)
    for ((r, p), cs) in bsc_of, c in cs, b in bds
        ((r, c) in rc && (r, c, b) in abd.members) || continue
        others = [c2 for c2 in at(abd_of, r, b) if (rtype[(r, c)] - rtype[(r, c2)]) * bdsig(b) <= 0]
        ss = (r, p) in ymax ? union(at(prs_of, r, p), [annual]) : [annual]
        for v in at(rtp_of, r, p), s in ss
            gassign!(flop, (r, v, p, c, s), gsmax([gv(rmax, (r, v, p, c2, s)) for c2 in others]))
        end
    end
    # L99: VDA_FLOP(RTP,C,S)$((BS_RMAX(RTP,C,S)=VDA_FLOP(RTP,C,S))$BS_RMAX(RTP,C,S))=0
    filter!(((k, x),) -> !(haskey(rmax, k) && rmax[k] == x), flop)
    # L100: BS_RMAX(RTP,C,S) $= VDA_FLOP(RTP,C,S); OPTION NCAP_AFAC < VDA_FLOP
    merge!(rmax, flop)
    # L101-103: LOOP((RTP(R,V,P),C)$NCAP_AFAC(RTP,C), pp_qaput.mod 01 and the line below)
    for (r, v, p, c) in sorted(project(keys(flop), (1, 2, 3, 4)))
        pp_qaput!(tm, 1, "BS_RMAX decreasing at slower reserve types - reset")
        qput!(qalog(tm), " WARNING       - Kept at preceding value,  R=" * qlab12(r) * " P=" * qlab12(p) * " V=" * v * " C=" * c)
    end
    # L104: BS_RMAX(RTP(R,V,P),C,ANNUAL(S))$BS_BSC(R,P,C) = BS_RMAX(RTP,C,S)$(NOT PRC_YMAX(R,P))
    filter!(((k, _),) -> !(k[5] == annual && (k[1], k[3]) in ymax && (k[1], k[2], k[3]) in rtp && (k[1], k[3], k[4]) in bsc), rmax)
    # L106: RPC_CONLY(RTP(R,V,P),C)$((BS_RMAX(RTP,C,'ANNUAL')$BS_SUPP(R,P)<1-ACT_MINLD(RTP)$BS_ABD(R,C,'UP'))$BS_BSC(R,P,C))=YES
    conly = gmembers(tm, "RPC_CONLY", 4)
    minld = gparam(tm, "ACT_MINLD")
    for ((r, p), cs) in bsc_of, c in cs, v in at(rtp_of, r, p)
        x = (r, p) in supp ? gv(rmax, (r, v, p, c, annual)).v : 0.0
        y = (r, c, "UP") in abd.members ? 1 - gv(minld, (r, v, p)).v : 1.0
        x < y && push!(conly, (r, v, p, c))
    end
    # L107-108: LOOP((BS_ABD(RC(R,COM),BD),C,ANNUAL(S))$BS_ABD(R,C,BD),
    #   IF((BS_RTYPE(RC)-BS_RTYPE(R,C))*BDSIG(BD)<0,
    #     RPC_CONLY(RTP(R,V,P),C)$((BS_RMAX(RTP,C,S)>=BS_RMAX(RTP,COM,S))$BS_RMAX(RTP,COM,S))=NO))
    drop = S2()                                                           # (R,C) => COM of the loop
    for (r, c2, b) in abd.keys, c in at(abd_of, r, b)
        ((r, c2) in rc && b in bds && (rtype[(r, c2)] - rtype[(r, c)]) * bdsig(b) < 0) && pushat!(drop, (r, c), c2)
    end
    filter!(conly) do (r, v, p, c)
        (r, v, p) in rtp || return true
        !any(c2 -> haskey(rmax, (r, v, p, c2, annual)) && gv(rmax, (r, v, p, c, annual)).v >= rmax[(r, v, p, c2, annual)], at(drop, r, c))
    end
    # L109: LOOP((BS_COMTS(R,C,S),BS_ABD(R,C,L)),BS_SBD(R,S,L)=YES)
    sbd = gmembers(tm, "BS_SBD", 3)
    for (r, c, s) in comts, l in ("LO", "UP")
        (r, c, l) in abd.members && push!(sbd, (r, s, l))
    end
    # L112: BS_UCMAP(UC_MAP_FLO(UC_N,SIDE,R,P,C))$(BS_BSC(R,P,C)+BS_STGP(R,P)$BS_STIME(R,P,C,'UP'))$=BS_RTYPE(R,C)
    ucmap = gmembers(tm, "BS_UCMAP", 5)
    for k in mem("UC_MAP_FLO")
        (_, _, r, p, c) = k
        (((r, p, c) in bsc || ((r, p) in stgp && haskey(stime, (r, p, c, "UP")))) && haskey(rtype, (r, c))) && push!(ucmap, k)
    end
    # L114: COEF_AF(RTP_VINTYR(R,T,T,P),S,'UP')$(NOT RTP_CPTYR(R,T,T,P)) $= NCAP_AF(R,T,P,S,'UP')$BS_PRS(R,P,S)
    af, cptyr = gparam(tm, "NCAP_AF"), mem("RTP_CPTYR")
    for (r, v, t, p) in gset(tm, "RTP_VINTYR").keys
        (v == t && !((r, t, t, p) in cptyr)) || continue
        for s in at(prs_of, r, p)
            x = gv(af, (r, t, p, s, "UP"))
            iszero(x) || gassign!(coef_af, (r, t, t, p, s, "UP"), x)
        end
    end

    for (n, x) in (("BS_BSC", bsc), ("BS_STGP", stgp), ("BS_SUPP", supp), ("BS_ENDP", endp), ("BS_NEGP", negp), ("BS_PRS", prs),
                   ("BS_TOP", bs_top), ("BS_COMTS", comts), ("BS_RTK", rtk), ("BS_SBD", sbd), ("BS_UCMAP", ucmap), ("RP_UPL", rp_upl),
                   ("RHS_COMBAL", combal), ("RHS_COMPRD", prd), ("RCS_COMBAL", rcombal), ("RCS_COMPRD", rprd), ("RC_AGP", agp),
                   ("RPC_CONLY", conly), ("BS_STIME", stime), ("BS_RTCS", rtcs), ("BS_OMEGA", omega), ("BS_DELTA", delta),
                   ("BS_MAINT", maint), ("BS_RMAX", rmax), ("BS_SIGMA", sigma), ("BS_SHARE", share), ("GR_GENMAP", genmap),
                   ("ACT_UPS", ups), ("COEF_AF", coef_af), ("COM_BNDPRD", bndprd), ("COM_AGG", agg),
                   # L77, L110: the work symbols left empty
                   ("RXX", Set{NTuple{3,String}}()), ("TRACKP", Set{NTuple{2,String}}()), ("RP_PRC", Set{NTuple{2,String}}()),
                   ("RP_GRP", Set{NTuple{3,String}}()), ("TRACKPC", Set{NTuple{3,String}}()), ("RCS", Set{NTuple{3,String}}()),
                   ("PRC_YMAX", Dict{NTuple{2,String},Float64}()), ("VDA_FLOP", Dict{NTuple{5,String},Float64}()),
                   ("NCAP_AFAC", Dict{NTuple{4,String},Float64}()))
        gput!(tm, n, x)
    end
    return tm
end
