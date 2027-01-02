# M1.7 change 7: equ_ext.abs L11-31, the final preparation of the ABS extension (maindrv.mod L80,
# after equ_ext.vda). The equations (L35-208) are in eq_bs.jl.
#
# GAMS: equ_ext.abs L11-31, v4.9.8. `NOT a+b` is NOT (a+b) (G37); `p = x` with x zero deletes.

"""
    abs_afs_off(tm) -> Function

`(r, p, s) -> Bool`: whether equ_ext.abs takes the 'UP' entry of AFS at timeslice `s` out, so that
the process gets its capacity limit from EQ_BS09 instead of EQL_CAPACT:

    OPTION TRACKP<BS_SUPP, RP_PRC<NCAP_AFX; TRACKP(BS_STGP)=YES;                                       (L22)
    RP_PRC(RP_STD(RP))\$RP_UPL(RP,'FX')=NO;                                                             (L23)
    AFS(R,T,P,S,L('UP'))\$((NOT RPS_CAFLAC(R,P,S,L)+RP_PRC(R,P))\$TRACKP(R,P)\$BS_PRS(R,P,S))=NO;         (L24)

Used by `equ_ext_abs!` and by `afs_solve` (eqcapact.jl), which makes AFS again for the SOLVE;
RP_UPL(..,'FX') is not changed in between.

GAMS: equ_ext.abs L22-24, v4.9.8.
"""
function abs_afs_off(tm)
    d = tm.data
    supp, stgp, prs = gset_opt(d, "BS_SUPP", 2), gset_opt(d, "BS_STGP", 2), gset_opt(d, "BS_PRS", 3)
    caflac, rp_std, rp, rp_upl = gset_opt(d, "RPS_CAFLAC", 4), gset_opt(d, "RP_STD", 2), gset_opt(d, "RP", 2), gset_opt(d, "RP_UPL", 3)
    afx = Set((k[1], k[3]) for k in gparam_opt(d, "NCAP_AFX", 3).keys)
    filter!(k -> !(k in rp && k in rp_std && (k..., "FX") in rp_upl), afx)
    return (r, p, s) -> ((r, p) in supp || (r, p) in stgp) && (r, p, s) in prs && !((r, p, s, "UP") in caflac) && !((r, p) in afx)
end

"""
    equ_ext_abs!(tm) -> tm

The statements of equ_ext.abs before its equations:

    BS_UPL(RP_UPL(BS_SUPP,BDNEQ))=YES;                                                                 (L11)
    BS_UPC(PRC_TSL(BS_SUPP(R,P),TSL),BDNEQ)\$SUM(BS_BSC(R,P,C)\$(ABS(BS_RTYPE(R,C))>2),1)\$=RP_UPS(R,P,TSL,'UP');   (L12)
    RP_UPL(BS_UPL)=NO; RP_UPC(BS_UPC)=NO;                                                              (L13-14)
    OPTION TRACKP<BS_BSC; RP_UPL(TRACKP,'N')=YES;                                                      (L16)
    RP_UPS(TRACKP(R,P),TSL,'FX')\$SUM(RP_UPS(PRC_TSL(R,P,TSLVL),L),RLUP(R,TSLVL,TSL))=YES;              (L17)
    RP_UPS(TRACKP(R,P),TSL,'LO')\$SUM(PRC_TSL(R,P,TSLVL)\$RLUP(R,TSLVL,TSL),NOT RP_UPS(R,P,TSL,'FX'))=YES;   (L18)
    RP_UPS(PRC_TSL(TRACKP,TSL(S)),'LO')=YES;                                                           (L19)
    OPTION TRACKP<AFUPS; BS_MAINT(R,V,P,S)\$(NOT TRACKP(R,P)+RP_DP(R,P))=0;                             (L21)
    [L22-24: AFS, `abs_afs_off`]
    AFUPS(R,T,P,S)\$BS_SUPP(R,P)=NO;                                                                    (L25)
    NCAP_AFC(R,V,P,%PGPRIM%,STL(S))\$(BS_PRS(R,P,S)\$BS_STGP(R,P))=0;                                    (L26)
    OPTION CLEAR=UNCD7,CLEAR=TRACKP,CLEAR=RP_PRC;                                                      (L27)
    LOOP((RTP(R,V,P),RPS_PRCTS(R,P,S))\$((NOT PRC_TS(R,P,S))\$BS_MAINT(RTP,S)),Z=BS_MAINT(RTP,S);        (L28)
      F=ABS(Z); IF((F>=TS_CYCLE(R,S)*24\$(F>1))\$(RPS_UPS(R,P,S) OR (STOAL(R,S)*SIGN(Z)<2)),UNCD7(RTP,S,RTP)=YES));   (L29)
    LOOP(UNCD7(RTP,S,R,T,P),RPS_UPS(R,P,TS)\$(STOAL(R,TS)=1)=YES;                                       (L30)
      BS_MAINT(RTP,TS)\$RS_TREE(R,S,TS)=EPS\$(BS_MAINT(RTP,TS)>=0)\$BS_MAINT(RTP,TS));
    BS_RVT(R,VNT(V,T)) \$= SUM(RC(R,C)\$BS_LAMBDA(R,T,C),1);                                            (L31)

The ramping and cycling limits of the supply processes leave the equations of eqactups.vda for
EQ_BS05 and EQ_BS07. TSL(S) is the one level that is a timeslice, ANNUAL. L30 binds T to the last
year index of UNCD7, so it acts on the vintages that are milestone years only; BS_MAINT at the
timeslices of S becomes EPS, which EQ_BS27 reads as `maintained while off-line`, and a value below
zero goes. UNCD7 stays filled, and Z and F keep the values of the last pass.

GAMS: equ_ext.abs L11-31, v4.9.8.
"""
function equ_ext_abs!(tm)
    d = tm.data
    S(name, n) = gset_opt(d, name, n)
    supp, stgp, bsc, prs = S("BS_SUPP", 2), S("BS_STGP", 2), S("BS_BSC", 3), S("BS_PRS", 3)
    rtype = gparam(tm, "BS_RTYPE")
    prc_ts, prc_tsl, rlup = S("PRC_TS", 3), S("PRC_TSL", 3), S("RLUP", 3)
    rp_upl, rp_upc, rp_ups = gmembers(tm, "RP_UPL", 3), gmembers(tm, "RP_UPC", 4), gmembers(tm, "RP_UPS", 4)
    # L11-14
    upl, upc = gmembers(tm, "BS_UPL", 3), gmembers(tm, "BS_UPC", 4)
    union!(upl, filter(k -> (k[1], k[2]) in supp && k[3] in ("LO", "UP"), rp_upl))
    slow = Set((r, p) for (r, p, c) in bsc.keys if abs(gv(rtype, (r, c)).v) > 2)
    for (r, p, tsl, l) in rp_ups
        (l == "UP" && (r, p) in supp && (r, p) in slow && (r, p, tsl) in prc_tsl) || continue
        foreach(b -> push!(upc, (r, p, tsl, b)), ("LO", "UP"))
    end
    setdiff!(rp_upl, upl); setdiff!(rp_upc, upc)
    # L16-19
    trackp = Set((k[1], k[2]) for k in bsc.keys)
    foreach(k -> push!(rp_upl, (k..., "N")), trackp)
    lvl_with = Set((k[1], k[2], k[3]) for k in rp_ups)                     # (R,P,TSLVL) with an RP_UPS record
    above = [(r, p, lv, tsl) for (r, p, lv) in prc_tsl.keys if (r, p) in trackp for (rr, l2, tsl) in rlup.keys if rr == r && l2 == lv]
    for (r, p, lv, tsl) in above
        (r, p, lv) in lvl_with && push!(rp_ups, (r, p, tsl, "FX"))
    end
    for (r, p, _, tsl) in above
        (r, p, tsl, "FX") in rp_ups || push!(rp_ups, (r, p, tsl, "LO"))
    end
    all_ts = S("ALL_TS", 1)
    for (r, p, lv) in prc_tsl.keys
        ((r, p) in trackp && (lv,) in all_ts) && push!(rp_ups, (r, p, lv, "LO"))
    end
    # L21
    afups = gmembers(tm, "AFUPS", 4)
    vset = S("MODLYEAR", 1)
    keep = Set((k[1], k[3]) for k in afups)
    union!(keep, S("RP_DP", 2).keys)
    maint = filter!(((k, _),) -> !((k[2],) in vset) || (k[1], k[3]) in keep, gvalues(tm, "BS_MAINT", 4))
    # L22-26
    gput!(tm, "RP_UPL", rp_upl)
    isoff = abs_afs_off(tm)
    gput!(tm, "AFS", filter!(k -> !(k[5] == "UP" && isoff(k[1], k[3], k[4])), gmembers(tm, "AFS", 5)))
    filter!(k -> !((k[1], k[3]) in supp), afups)
    pg = uppercase(strip(gswitch(tm, "PGPRIM", "'ACT'"), ['\'', '"']))
    gput!(tm, "NCAP_AFC", filter!(gvalues(tm, "NCAP_AFC", 5)) do ((r, v, p, cg, s), _)
        !(uppercase(cg) == pg && (v,) in vset && (r, p) in stgp && (r, p, s) in prs)
    end)
    # L27-30
    tr = TsTree(tm)
    cycle, stoal = gparam_opt(d, "TS_CYCLE", 2), gparam(tm, "STOAL")
    rps_ups, rtp, prcts = gmembers(tm, "RPS_UPS", 3), S("RTP", 3), S("RPS_PRCTS", 3)
    uncd7 = Set{NTuple{7,String}}()
    for (r, v, p, s) in gams_sort!(collect(keys(maint)), d)
        ((r, v, p) in rtp && (r, p, s) in prcts && !((r, p, s) in prc_ts)) || continue
        z = gv(maint, (r, v, p, s))
        f = abs(z)
        gput_scalar!(tm, "Z", z); gput_scalar!(tm, "F", f)
        f.v >= gv(cycle, (r, s)).v * (f.v > 1 ? 24 : 0) || continue
        ((r, p, s) in rps_ups || gv(stoal, (r, s)).v * sign(z.v) < 2) && push!(uncd7, (r, v, p, s, r, v, p))
    end
    T = S("MILESTONYR", 1)
    for (r, v, p, s, _, t, _) in gams_sort!(collect(uncd7), d)
        (t,) in T || continue
        for ts in tr.all_ts
            gv(stoal, (r, ts)).v == 1 && push!(rps_ups, (r, p, ts))
            (r, s, ts) in tr.rs_tree || continue
            x = gv(maint, (r, v, p, ts))
            gassign!(maint, (r, v, p, ts), gif(GEPS, x.v >= 0 && !iszero(x)))
        end
    end
    # L31
    rvt, rc = gmembers(tm, "BS_RVT", 3), S("RC", 2)
    on = Set((r, t) for (r, t, c) in gparam(tm, "BS_LAMBDA").keys if (r, c) in rc)
    for (v, t) in S("VNT", 2).keys, r in tr.reg
        ((v,) in vset && (t,) in T && (r, t) in on) && push!(rvt, (r, v, t))
    end
    for (n, x) in (("BS_UPL", upl), ("BS_UPC", upc), ("RP_UPC", rp_upc), ("RP_UPS", rp_ups), ("AFUPS", afups), ("BS_MAINT", maint),
                   ("RPS_UPS", rps_ups), ("UNCD7", uncd7), ("BS_RVT", rvt), ("TRACKP", Set{NTuple{2,String}}()),
                   ("RP_PRC", Set{NTuple{2,String}}()))
        gput!(tm, n, x)
    end
    return tm
end

"The sets and parameters `mod_vars_abs!` and `equ_ext_abs!` settle beside those of `eqmain_prep_symbols`."
abs_symbols(tm) = abs_on(tm) ? ["BS_CAPACT", "BS_BNDPRS", "RPT_OPT", "BS_UPL", "BS_UPC", "RP_UPL", "BS_MAINT", "NCAP_AFC", "UNCD7", "BS_RVT"] : String[]
