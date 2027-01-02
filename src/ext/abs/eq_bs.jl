# M1.7 change 7: the equations of the ABS extension, equ_ext.abs L35-208, in the order of the file.
#
# GAMS: equ_ext.abs L35-208 (names mod_vars.abs L17-35, mod_ext.abs L10-28), v4.9.8.
#
# Macro expansions: %R_T% 'R,T', %R_V_T% 'R,V,T' (maindrv.mod L39; SUBT(T) in a stepped run, L40:
# `eq_periods`); %R_W_T% 'BS_RVT(R,V,T)' (L45); RTS(S) S, or S+NORTS(R,T,S) with dynamic timeslices
# (`rts_off`); %PGPRIM% 'ACT'; %MX% empty. Written below with the macros of L35-41 expanded:
#
#   ON(S)      var_bson    SUM(TS_MAP(R,ALL_TS,S)$(RS_BELOW1(R,ALL_TS,S)+ANNUAL(S)),
#                            VAR_UDP(R,V,T,P,ALL_TS,'FX')+(VAR_UPS(R,V,T,P,ALL_TS,'FX')-VAR_UPS(R,V,T,P,S,'N'))$RPS_UPS(R,P,S))
#   D(typ)     var_bsd     VAR_COMLV(typ,R,T,C,S), typ PRB or DET
#   MUP(S)     var_bsmup   VAR_BSPRS(R,V,T,P,'ACT',S,'N')
#   FSP(C,S)   var_bsfsp   VAR_BSPRS(R,V,T,P,C,S,'N')$BS_RVT(R,V,T)
#   NSP(C,S)   var_bsfnsp  VAR_BSPRS(R,V,T,P,C,S,'FX')$BS_RVT(R,V,T)
#   UPR(S,BD)  var_bsupsr  VAR_BSPRS(R,V,T,P,'ACT',S,BD)$BS_RVT(R,V,T)
#   SLK        var_bslack  VAR_BSPRS(R,T,T,P,C,S,'UP')
#   OFF(S)     var_off     VAR_UPS(R,V,T,P,S,'N')
#   CAP        %TMP%       SUM(MODLYEAR(K)$(COEF_VNT(R,T,P,K)$(PRC_VINT(R,P)->DIAG(V,K))),
#                            COEF_VNT(R,T,P,K)*(VAR_NCAP(R,K,P)$T(K)+NCAP_PASTI(R,K,P)%RCAPSBM%))
#   PROV(C,S)              the reserve C a process provides at the timeslice S of the commodity (L56-57):
#                          SUM(BS_PRS(R,P,TS)$RS_FR(R,S,TS),(FSP(C,TS)+NSP(C,TS)$(BS_SUPP(R,P)$SLOW(C)))*RS_FR(R,TS,S))
#   SLOW(C)                ABS(BS_RTYPE(R,C))>2: the reserve types that off-line capacity can give too
#
# TS_MAP(R,ALL_TS,S)$(RS_BELOW1(R,ALL_TS,S)+ANNUAL(S)) is the timeslice directly above S, or ANNUAL
# itself for S = ANNUAL.
#
# Every row is written `EQ_BSnn(... %SWX%)$(%SWTX% ...)` (L51 on): the name has no SOW tag, the last index
# is `swx`, '1' in a deterministic run, and the SOWs are those of the period (`sw_rows`). The variables are
# %VAR%_X(... %SOW%) but for the new capacity, %VARM%_NCAP(R,K,P%SWS%) (`at = k`).

"What the EQ_BS equations read, gathered once: the sets and parameters, and the index maps `*_of`."
function _bs_context(tm)
    d = tm.data
    S(name, n) = gset_opt(d, name, n)
    P(name, n) = gparam_opt(d, name, n)
    bsc, stime, rtype = S("BS_BSC", 3), P("BS_STIME", 4), P("BS_RTYPE", 2)
    provs = Dict{NTuple{2,String},Vector{String}}()                        # (R,C) => P with BS_BSC(R,P,C)+YES$BS_STIME(R,P,C,'UP')
    both = Set(bsc.keys)
    foreach(k -> k[4] == "UP" && push!(both, k[1:3]), stime.keys)
    foreach(k -> pushat!(provs, (k[1], k[3]), k[2]), gams_sort!(collect(both), d))
    slow = Set(k for k in rtype.keys if abs(gv(rtype, k).v) > 2)
    return (; d, T = S("MILESTONYR", 1), modlyear = S("MODLYEAR", 1), tx = eq_periods(tm), off = rts_off(tm),
            vt_of = indexby(gset(tm, "RTP_VINTYR"), (1, 4)), vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4)),
            rvt = S("BS_RVT", 3), prs = S("BS_PRS", 3), prs_of = indexby(S("BS_PRS", 3), (1, 2)), comts = S("BS_COMTS", 3),
            bsc, bsc_of = indexby(bsc, (1, 2)), stime, rtype, provs, slow,
            abd = S("BS_ABD", 3), abd_of = indexby(S("BS_ABD", 3), (1, 3)), sbd = S("BS_SBD", 3),
            apos_of = indexby(S("BS_APOS", 2), (1,)), aneg_of = indexby(S("BS_ANEG", 2), (1,)),
            supp = S("BS_SUPP", 2), stgp = S("BS_STGP", 2), endp = S("BS_ENDP", 2), negp = S("BS_NEGP", 2),
            rp_std = S("RP_STD", 2), rp_stg = S("RP_STG", 2), rp_dp = S("RP_DP", 2), rtp = S("RTP", 3), rtc = S("RTC", 3),
            prc_ts = S("PRC_TS", 3), ts_of_rp = indexby(S("PRC_TS", 3), (1, 2)), rps_ups = S("RPS_UPS", 3),
            ups_of = indexby(S("RPS_UPS", 3), (1, 2)), prc_vint = S("PRC_VINT", 2),
            combal_of = indexby(S("RHS_COMBAL", 4), (1, 2, 3)), combal = S("RHS_COMBAL", 4), varc_of = indexby(S("RTCS_VARC", 4), (1, 2, 3)),
            tsmap = S("TS_MAP", 3), parent_of = indexby(S("RS_BELOW1", 3), (1, 3)), annual = S("ANNUAL", 1),
            finest = S("FINEST", 2), tsann_of = indexby(S("TS_ANN", 2), (1,)), group_of = indexby(S("TS_GROUP", 3), (1, 2)),
            rsup_of = indexby(S("RS_UP", 4), (1, 2)), rjsl_of = indexby(S("RJ_SL", 4), (1, 2, 3)), modus = P("RS_MODUS", 5),
            prev = (prev = Dict((k[1], k[2]) => k[3] for k in S("RS_PREV", 3)), rs_stg = P("RS_STG", 2)),
            varf_of = indexby(S("RTPCS_VARF", 5), (1, 2, 3, 4)), stgvar_of = indexby(S("RPCS_VAR", 4), (1, 2, 3)),
            stg_of = indexby(S("RPC_STG", 3), (1, 2)), top = S("TOP", 4), top_of = indexby(S("TOP", 4), (1, 2)),
            elc = Set((k[1], k[3]) for k in S("NRG_TMAP", 3).keys if uppercase(k[2]) == "ELC"),
            vnt_of = indexby(P("COEF_VNT", 4), (1, 2, 3)),
            lambda = P("BS_LAMBDA", 3), omega = P("BS_OMEGA", 4), share = P("BS_SHARE", 5), detwt = P("BS_DETWT", 3),
            delta = P("BS_DELTA", 4), sigma = P("BS_SIGMA", 5), rtk = S("BS_RTK", 3), rtk_of = indexby(S("BS_RTK", 3), (1, 2)),
            bs_top_of = indexby(S("BS_TOP", 4), (1, 2, 3)), genmap = P("GR_GENMAP", 3),
            rtcs = P("BS_RTCS", 5), bcap = P("BS_CAPACT", 1), rmax = P("BS_RMAX", 5), maint = P("BS_MAINT", 4),
            capact = P("PRC_CAPACT", 2), af = P("COEF_AF", 6), yrfr = P("G_YRFR", 2), stgprd = P("RS_STGPRD", 2), rs_fr = P("RS_FR", 3),
            rtcs_fr = P("RTCS_FR", 5), act_ups = P("ACT_UPS", 5), minld = P("ACT_MINLD", 3), act_time = P("ACT_TIME", 4),
            pasti = P("NCAP_PASTI", 3), eff = P("STG_EFF", 3), actflo = P("PRC_ACTFLO", 4), afups = P("COEF_AFUPS", 4))
end

const _BS_ONE = GNum(1.0)
_bs_nz(p, k) = haskey(p.values, k)                                         # `$p(k)`: a record, EPS too
_bs_at(m::Dict{K,Vector{V}}, k) where {K,V} = get(m, k, V[])
_bs_sig(l) = l == "LO" ? 1.0 : l == "UP" ? -1.0 : 0.0                       # BDSIG (setglobs.gms L248)

# c*VAR_BSPRS of the macros with BS_RVT (see the file's head)
_bs_prs!(e, c, tm, x, r, v, t, p, com, s, l) = ((r, v, t) in x.rvt && addterm!(e, GNum(c), tm, "VAR_BSPRS", r, v, t, p, com, s, l); e)
_bs_comlv!(e, c, tm, typ, r, t, c1, s) = addterm!(e, GNum(c), tm, "VAR_COMLV", typ, r, t, c1, s)
_bs_ups!(e, c, tm, r, v, t, p, s, l) = addterm!(e, GNum(c), tm, "VAR_UPS", r, v, t, p, s, l)
_bs_act!(e, c, tm, r, v, t, p, s) = addterm!(e, GNum(c), tm, "VAR_ACT", r, v, t, p, s)

"c*ON(S): `var_bson` (equ_ext.abs L35), the capacity on-line in timeslice `s`, v4.9.8."
function _bs_on!(e, c::GNum, tm, x, r, v, t, p, s)
    ts = (s,) in x.annual ? [s] : [k[2] for k in _bs_at(x.parent_of, (r, s))]
    for a in ts
        (r, a, s) in x.tsmap || continue
        addterm!(e, c, tm, "VAR_UDP", r, v, t, p, a, "FX")
        if (r, p, s) in x.rps_ups
            _bs_ups!(e, c, tm, r, v, t, p, a, "FX")
            _bs_ups!(e, -c, tm, r, v, t, p, s, "N")
        end
    end
    return e
end

"c*CAP: %TMP% (equ_ext.abs L44), the capacity of vintage V, or of every vintage for a process without PRC_VINT, v4.9.8."
function _bs_cap!(e, c::GNum, tm, x, r, v, t, p; coef=k -> _BS_ONE)
    for (_, _, _, k) in _bs_at(x.vnt_of, (r, t, p))
        ((k,) in x.modlyear && (!((r, p) in x.prc_vint) || k == v)) || continue
        ck = c * gv(gparam(tm, "COEF_VNT"), (r, t, p, k)) * coef(k)
        (k,) in x.T && addterm!(e, ck, tm, "VAR_NCAP", r, k, p; at=k)
        addconst!(e, ck * gv(x.pasti, (r, k, p)))
        rcapsub!(e, ck, tm, r, k, t, p)                                    # %RCAPSBM%
    end
    return e
end

"c*PRC_CAPACT(R,P)*PROV(C,S) summed over the vintages: equ_ext.abs L56-57, L66-67, v4.9.8."
function _bs_prov!(e, c::GNum, tm, x, r, t, p, com, s)
    c = c * gv(x.capact, (r, p))
    nsp = (r, p) in x.supp && (r, com) in x.slow
    for (_, v, _, _) in _bs_at(x.vint_of, (r, t, p)), (_, _, ts) in _bs_at(x.prs_of, (r, p))
        ((v,) in x.modlyear && _bs_nz(x.rs_fr, (r, s, ts))) || continue
        k = c * gv(x.rs_fr, (r, ts, s))
        _bs_prs!(e, k, tm, x, r, v, t, p, com, ts, "N")
        nsp && _bs_prs!(e, k, tm, x, r, v, t, p, com, ts, "FX")
    end
    return e
end

"c*(VAR_ACT(S)\$RP_STD(R,P)+SUM(TOP(RPC_STG(R,P,C),'OUT'),VAR_SOUT(C,S)*STG_EFF(R,V,P))\$RP_STG(R,P)): equ_ext.abs L127, L133, v4.9.8."
function _bs_out!(e, c::GNum, tm, x, r, v, t, p, s)
    (r, p) in x.rp_std && _bs_act!(e, c, tm, r, v, t, p, s)
    if (r, p) in x.rp_stg
        for (_, _, com) in _bs_at(x.stg_of, (r, p))
            (r, p, com, "OUT") in x.top && addterm!(e, c * gv(x.eff, (r, v, p)), tm, "VAR_SOUT", r, v, t, p, com, s)
        end
    end
    return e
end

# the reserves C of `side` (x.apos_of, x.aneg_of) traded in timeslice S: BS_COMTS(BS_APOS(R,C),S)
_bs_res(x, side, r, s) = [c for (_, c) in _bs_at(side, (r,)) if (r, c, s) in x.comts]
# SUM(TS_ANN(S,TS), par(r,v,p,i,TS)) with the timeslice last
_bs_ann(x, f, s) = reduce(+, (f(ts) for (_, ts) in _bs_at(x.tsann_of, (s,))); init=GZERO)
# the cycle of S: (RS_UP(R,S,JS),RJ_SL(R,JS,SL)) with RS_MODUS(R,S,JS,SL) < h
_bs_cycle(x, r, s, h) = [k[4] for (_, _, j, s2) in _bs_at(x.rsup_of, (r, s)) for k in _bs_at(x.rjsl_of, (r, j, s2)) if gv(x.modus, (r, s, j, s2, k[4])).v < h]

"ROUND(x,1): halves away from zero on the decimal value (GAMS 54.6.1: ROUND(1.15,1) = 1.2, ROUND(-0.25,1) = -0.3)."
_bs_round1(x::GNum) = GNum(round(round(x.v * 10; sigdigits=14), RoundNearestTiesAway) / 10)

"Make the rows `keys` of `name` for each SOW of the period `k[it]`; `f(lhs, rhs, k...)` fills the two sides."
function _bs_rows!(f, tm, x, name, eqtype, keys, it)
    n = 0
    for k in gams_sort!(unique(keys), x.d), sow in sw_rows(tm, k[it])
        set_sow!(tm, sow)
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        f(lhs, rhs, k...)
        gconstraint!(tm, name, (k..., swx(tm)), eqtype, lhs, rhs) === nothing || (n += 1)
    end
    return n
end

"(R,V,T,P,S) for the processes `rps` and their timeslices: RTP_VINTYR(%R_V_T%,P) or, with `rvt`, RTP_VINTYR(%R_W_T%,P), and RTS(S)."
function _bs_vints(x, rps; rvt=false)
    out = NTuple{5,String}[]
    for (r, p, s) in rps, (_, v, t, _) in _bs_at(x.vt_of, (r, p))
        ((v,) in x.modlyear && (t,) in x.tx && !x.off(r, t, s) && (!rvt || (r, v, t) in x.rvt)) && push!(out, (r, v, t, p, s))
    end
    return out
end

"""
    eq_bs!(tm) -> Int

The rows of the ABS extension, EQ_BS00 to EQ_BS28; none without `\$SET ABS YES`. Returns their number.

GAMS: equ_ext.abs L51-208, v4.9.8.
"""
function eq_bs!(tm::TimesModel)
    abs_on(tm) || return 0
    x = _bs_context(tm)
    return eq_bs_demand!(tm, x) + eq_bs_supply!(tm, x) + eq_bs_storage!(tm, x) + eq_bs_enduse!(tm, x) + eq_bs_bound!(tm, x) + eq_bs_maint!(tm, x)
end

"""
    eq_bs_demand!(tm, x) -> Int

The demands for reserves. The supply of a reserve commodity C is PRC_CAPACT(R,P)*PROV(C,S) summed over
RTP_VINTYR(R,V,T,P) with BS_BSC(R,P,C) or BS_STIME(R,P,C,'UP') (written SUPPLY(C,S)):

    EQ_BS00(RTC(R,T,C),S)\$(BS_OMEGA(R,'0',C,S)\$BS_LAMBDA(RTC))..                                       (L51-57)
      SUM(RHS_COMBAL(RTC,TS)\$TS_MAP(R,TS,S),VAR_COMPRD(RTC,TS)/G_YRFR(R,TS)) =L=
      SUM((RHS_COMBAL(RTC,SL),TS_MAP(R,SL,S))\$BS_OMEGA(RTC,SL),SUPPLY(C,S));

    EQ_BS01(RHS_COMBAL(RTC(R,T,C),S),BS_K,L)\$((BS_OMEGA(RTC,S)<>2\$IPS(L))\$BS_SHARE(RTC,BS_K,L)\$BS_OMEGA(RTC,S))..   (L60-70)
      SUM(BD(LIM(BS_K)),VAR_COMNET(RTC,S)/G_YRFR(R,S) - BS_LAMBDA(RTC)*(D('PRB')\$BDUPX(BD)-D('DET')\$BDLOX(BD))\$(BS_OMEGA(RTC,S)<2) -
        ((D('PRB')-D('DET'))*BDSIG(BD))\$(BS_OMEGA(RTC,S)>2))\$IPS(L) +
      SUM(BD(L),SUPPLY(C,S) of the processes with GR_GENMAP(R,P,BS_K) - BS_SHARE(RTC,BS_K,L)*VAR_COMNET(RTC,S)/G_YRFR(R,S))*BDSIG(L) =G= 0;

    EQ_BS02(R,T,S,BS_K)\$(SUM(BS_SBD(FINEST(R,S),BD),1)\$BS_RTK(R,T,BS_K))..                              (L73-85)
      SUM(BS_TOP(RP_STD(R,P),C,IO)\$GR_GENMAP(R,P,BS_K),SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,C,TS))\$RS_FR(R,S,TS),
        [%cal_red% C COM TS P T]*RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS)))) +
      SUM(RPC_STG(R,P,C)\$GR_GENMAP(R,P,BS_K),SIGN(GR_GENMAP(R,P,BS_K))*SUM((RTP_VINTYR(R,V,T,P),RPCS_VAR(R,P,C,TS))\$RS_FR(R,S,TS),
        RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS))*SUM(BS_TOP(R,P,C,'OUT'),VAR_SOUT(R,V,T,P,C,TS)*STG_EFF(R,V,P))-SUM(BS_TOP(R,P,C,'IN'),VAR_SIN(R,V,T,P,C,TS)))) +
      SUM(RPC_IRE(R,P,C,IE)\$(NRG_TMAP(R,'ELC',C)\$GR_GENMAP(R,P,BS_K)),SIGN(GR_GENMAP(R,P,BS_K))*SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,C,TS))\$RS_FR(R,S,TS),
        (VAR_IRE(R,V,T,P,C,TS,IE)\$(NOT RPC_AIRE(R,P,C))+(VAR_ACT(R,V,T,P,TS)*PRC_ACTFLO(R,V,P,C))\$RPC_AIRE(R,P,C))*(1-2\$XPT(IE))*RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS))))
      =E= VAR_RLD(R,T,S,BS_K)*G_YRFR(R,S);

    EQ_BS03(RTC(R,T,C),S)\$(FINEST(R,S)\$BS_LAMBDA(RTC))..                                                (L88-93)
      SUM((RTCS_VARC(RTC,TS),TS_MAP(R,TS,S))\$BS_OMEGA(RTC,TS),
        (BS_LAMBDA(RTC)*D('PRB',TS))\$(BS_OMEGA(RTC,TS)<>2) +
        (VAR_COMNET(RTC,TS)/G_YRFR(R,TS)-BS_LAMBDA(RTC)*D('DET',TS)*BS_DETWT(RTC))\$(BS_OMEGA(RTC,TS)=2) -
        BS_LAMBDA(RTC)*(1-BS_DETWT(RTC)\$(BS_OMEGA(RTC,TS)=2))*BS_DELTA(RTC,TS)*3*SUM(BS_RTK(R,T,BS_K),BS_SIGMA(RTC,BS_K,S)*VAR_RLD(R,T,S,BS_K))) =G= 0;

    EQ_BS04(RHS_COMBAL(RTC(R,T,C),S),P)\$(RTP(R,T,P)\$GR_GENMAP(R,P,'SI')\$BS_OMEGA(RTC,S))..             (L96-100)
      D('DET') =G= BS_RTCS('EXOGEN',RTC,S)*BS_CAPACT(R) + PRC_CAPACT(R,P)*BS_RTCS('WMAXSI',RTC,S) *
        SUM(RTP_VINTYR(R,V,T,P),(CAP)*SUM(PRC_TS(R,P,TS)\$RS_FR(R,TS,S),SUM(BDUPX(BD),COEF_AF(R,V,T,P,TS,BD))*RS_FR(R,TS,S)));

How they are read:

- EQ_BS01: the label of BS_K is compared with the bound types in BD(LIM(BS_K)), so a row with L = 'N' has terms
  for BS_K = UP, LO or FX only; a row with L = 'FX' is multiplied by BDSIG('FX') = 0 and is not generated.
- EQ_BS02: in the storage term the factor RS_FR*(1+RTCS_FR) stands before the discharge only; the charging flow
  is subtracted with the coefficient 1 (times the sign of GR_GENMAP). As GAMS has it. A standard process is added
  whatever the sign of GR_GENMAP.

GAMS: equ_ext.abs L51-100, v4.9.8.
"""
function eq_bs_demand!(tm::TimesModel, x)
    yf(r, s) = gv(x.yrfr, (r, s))
    lam(r, t, c) = gv(x.lambda, (r, t, c))
    omg(r, t, c, s) = gv(x.omega, (r, t, c, s)).v
    hasomg(r, t, c, s) = _bs_nz(x.omega, (r, t, c, s))
    n = 0
    # EQ_BS00
    lrtc = [k for k in x.lambda.keys if k in x.rtc && (k[2],) in x.tx]
    rows = NTuple{4,String}[]
    for (r, y, c, s) in x.omega.keys, (r2, t, c2) in lrtc
        (y == "0" && r2 == r && c2 == c && !x.off(r, t, s)) && push!(rows, (r, t, c, s))
    end
    n += _bs_rows!(tm, x, "EQ_BS00", "L", rows, 2) do lhs, rhs, r, t, c, s
        for (_, _, _, ts) in _bs_at(x.combal_of, (r, t, c))
            (r, ts, s) in x.tsmap || continue
            addterm!(lhs, _BS_ONE / yf(r, ts), tm, "VAR_COMPRD", r, t, c, ts)
            hasomg(r, t, c, ts) && foreach(p -> _bs_prov!(rhs, _BS_ONE, tm, x, r, t, p, c, s), _bs_at(x.provs, (r, c)))
        end
    end
    # EQ_BS01
    bs_k = Set(k[1] for k in gset(tm, "BS_K").keys)
    rows6 = NTuple{6,String}[]
    for (r, t, c, k, l) in x.share.keys, (_, _, _, s) in _bs_at(x.combal_of, (r, t, c))
        (k in bs_k && (t,) in x.tx && (r, t, c) in x.rtc && !x.off(r, t, s) && hasomg(r, t, c, s)) || continue
        omg(r, t, c, s) != (l == "N" ? 2 : 0) && push!(rows6, (r, t, c, s, k, l))
    end
    n += _bs_rows!(tm, x, "EQ_BS01", "G", rows6, 2) do lhs, _, r, t, c, s, k, l
        if l == "N"
            k in ("LO", "FX", "UP") || return
            o, lm = omg(r, t, c, s), lam(r, t, c)
            addterm!(lhs, _BS_ONE / yf(r, s), tm, "VAR_COMNET", r, t, c, s)
            if o < 2
                k in ("UP", "FX") && _bs_comlv!(lhs, -lm, tm, "PRB", r, t, c, s)
                k in ("LO", "FX") && _bs_comlv!(lhs, lm, tm, "DET", r, t, c, s)
            elseif o > 2
                _bs_comlv!(lhs, -_bs_sig(k), tm, "PRB", r, t, c, s)
                _bs_comlv!(lhs, _bs_sig(k), tm, "DET", r, t, c, s)
            end
        else
            sig = GNum(_bs_sig(l))
            for p in _bs_at(x.provs, (r, c))
                _bs_nz(x.genmap, (r, p, k)) && _bs_prov!(lhs, sig, tm, x, r, t, p, c, s)
            end
            addterm!(lhs, -(gv(x.share, (r, t, c, k, l)) / yf(r, s) * sig), tm, "VAR_COMNET", r, t, c, s)
        end
    end
    # EQ_BS02
    maps = Dict{NTuple{2,String},Vector{String}}()                         # (R,BS_K) => P with GR_GENMAP(R,P,BS_K)
    foreach(k -> pushat!(maps, (k[1], k[3]), k[2]), x.genmap.keys)
    fine = Set((k[1], k[2]) for k in x.sbd.keys if (k[1], k[2]) in x.finest && k[3] in ("LO", "FX", "UP"))
    ire_of, aire = indexby(gset_opt(x.d, "RPC_IRE", 4), (1, 2)), gset_opt(x.d, "RPC_AIRE", 3)
    empty!(rows)
    for (r, t, k) in x.rtk.keys, (r2, s) in fine
        (r2 == r && (t,) in x.tx && !x.off(r, t, s)) && push!(rows, (r, t, s, k))
    end
    n += _bs_rows!(tm, x, "EQ_BS02", "E", rows, 2) do lhs, rhs, r, t, s, k
        fr(c, ts) = gv(x.rs_fr, (r, s, ts)) * (1 + gv(x.rtcs_fr, (r, t, c, s, ts)))
        for p in _bs_at(maps, (r, k)), (_, v, _, _) in _bs_at(x.vint_of, (r, t, p))
            (v,) in x.modlyear || continue
            g0 = gv(x.genmap, (r, p, k))
            g = GNum(sign(g0.v), g0.eps)                                       # SIGN(EPS) is EPS (G122)
            if (r, p) in x.rp_std
                for (_, _, c, io) in _bs_at(x.top_of, (r, p))
                    (r, p, c, io) in _bs_at(x.bs_top_of, (r, p, c)) || continue
                    for (_, _, _, _, ts) in _bs_at(x.varf_of, (r, t, p, c))
                        _bs_nz(x.rs_fr, (r, s, ts)) && cal_nored!(lhs, tm, fr(c, ts), r, v, t, p, c, ts)
                    end
                end
            end
            for (_, _, c) in _bs_at(x.stg_of, (r, p)), (_, _, _, ts) in _bs_at(x.stgvar_of, (r, p, c))
                _bs_nz(x.rs_fr, (r, s, ts)) || continue
                for (_, _, _, io) in _bs_at(x.bs_top_of, (r, p, c))
                    io == "OUT" && addterm!(lhs, g * fr(c, ts) * gv(x.eff, (r, v, p)), tm, "VAR_SOUT", r, v, t, p, c, ts)
                    io == "IN" && addterm!(lhs, -g, tm, "VAR_SIN", r, v, t, p, c, ts)
                end
            end
            for (_, _, c, ie) in _bs_at(ire_of, (r, p))
                (r, c) in x.elc || continue
                h = ie == "EXP" ? -g : g
                for (_, _, _, _, ts) in _bs_at(x.varf_of, (r, t, p, c))
                    _bs_nz(x.rs_fr, (r, s, ts)) || continue
                    if (r, p, c) in aire
                        _bs_act!(lhs, h * gv(x.actflo, (r, v, p, c)) * fr(c, ts), tm, r, v, t, p, ts)
                    else
                        addterm!(lhs, h * fr(c, ts), tm, "VAR_IRE", r, v, t, p, c, ts, ie)
                    end
                end
            end
        end
        addterm!(rhs, yf(r, s), tm, "VAR_RLD", r, t, s, k)
    end
    # EQ_BS03
    empty!(rows)
    for (r, t, c) in lrtc, (r2, s) in x.finest.keys
        (r2 == r && !x.off(r, t, s)) && push!(rows, (r, t, c, s))
    end
    n += _bs_rows!(tm, x, "EQ_BS03", "G", rows, 2) do lhs, _, r, t, c, s
        lm, w = lam(r, t, c), gv(x.detwt, (r, t, c))
        for (_, _, _, ts) in _bs_at(x.varc_of, (r, t, c))
            ((r, ts, s) in x.tsmap && hasomg(r, t, c, ts)) || continue
            two = omg(r, t, c, ts) == 2
            if two
                addterm!(lhs, _BS_ONE / yf(r, ts), tm, "VAR_COMNET", r, t, c, ts)
                _bs_comlv!(lhs, -(lm * w), tm, "DET", r, t, c, ts)
            else
                _bs_comlv!(lhs, lm, tm, "PRB", r, t, c, ts)
            end
            z = lm * (1 - gif(w, two)) * gv(x.delta, (r, t, c, ts)) * 3
            for (_, _, k) in _bs_at(x.rtk_of, (r, t))
                addterm!(lhs, -(z * gv(x.sigma, (r, t, c, k, s))), tm, "VAR_RLD", r, t, s, k)
            end
        end
    end
    # EQ_BS04
    rows5 = NTuple{5,String}[]
    for (r, t, c, s) in x.combal.keys
        (hasomg(r, t, c, s) && (t,) in x.tx && !x.off(r, t, s)) || continue
        foreach(p -> (r, t, p) in x.rtp && push!(rows5, (r, t, c, s, p)), _bs_at(maps, (r, "SI")))
    end
    n += _bs_rows!(tm, x, "EQ_BS04", "G", rows5, 2) do lhs, rhs, r, t, c, s, p
        _bs_comlv!(lhs, _BS_ONE, tm, "DET", r, t, c, s)
        addconst!(rhs, gv(x.rtcs, ("EXOGEN", r, t, c, s)) * gv(x.bcap, (r,)))
        w = gv(x.capact, (r, p)) * gv(x.rtcs, ("WMAXSI", r, t, c, s))
        for (_, v, _, _) in _bs_at(x.vint_of, (r, t, p))
            (v,) in x.modlyear || continue
            a = GZERO
            for (_, _, ts) in _bs_at(x.ts_of_rp, (r, p))
                _bs_nz(x.rs_fr, (r, ts, s)) || continue
                a = a + (gv(x.af, (r, v, t, p, ts, "FX")) + gv(x.af, (r, v, t, p, ts, "UP"))) * gv(x.rs_fr, (r, ts, s))
            end
            _bs_cap!(rhs, w * a, tm, x, r, v, t, p)
        end
    end
    return n
end

"""
    eq_bs_supply!(tm, x) -> Int

The supply processes (BS_SUPP), each row for RTP_VINTYR(R,V,T,P):

    EQ_BS05(..,TSL,BD(L),S)\$(TS_GROUP(R,TSL,S)\$BS_UPC(R,P,TSL,L))..                                     (L103-108)
      SUM((RS_UP(R,S,JS),RJ_SL(R,JS,SL)),VAR_UPS(SL,L)\$(RS_MODUS(R,S,JS,SL)<ACT_TIME(R,T,P,L)/8760)) +
      SUM(LIM(BDNEQ)\$(BDSIG(LIM)*BDSIG(L)<0),UPR(S,LIM)\$BS_SBD(R,S,LIM) -
        (SUM(RS_UP(R,S,J,TS),VAR_UPS(TS,'FX'))\$BDUPX(BD)+OFF(S)*BDSIG(BD))\$(BS_SBD(R,S,LIM)+YES\$ACT_TIME(R,T,P,L))) =L= 0;

    EQ_BS07(..,S,BDNEQ(BD))\$(SUM(TS_ANN(S,TS)\$ACT_UPS(R,V,P,TS,BD),1)\$PRC_TS(R,P,S)\$BS_UPL(R,P,BD))..   (L111-119)
      SUM(PRC_TS(R,P,TS(S--RS_STG(R,S))),PRC_CAPACT(R,P)*SUM(TS_ANN(S,SL),ACT_UPS(R,V,P,SL,BD)) *
        (ON(S)+((OFF(S)-OFF(TS)-(UPR(S,BD)\$SUM(BS_COMTS(BS_ANEG(R,C),S),1)))\$BDLOX(BD))\$RPS_UPS(R,P,S)) +
        RS_STGPRD(R,S)*2/(G_YRFR(R,S)+G_YRFR(R,TS))/8760 * (VAR_ACT(S)/G_YRFR(R,S)-VAR_ACT(TS)/G_YRFR(R,TS) +
          ((OFF(S)-OFF(TS))*PRC_CAPACT(R,P)*ACT_MINLD(R,V,P))\$RPS_UPS(R,P,S))*BDSIG(BD) -
        PRC_CAPACT(R,P)*SUM(BS_BSC(R,P,C)\$BS_ABD(R,C,BD),FSP(C,S)\$BS_COMTS(R,C,S))) =G= 0;

    EQ_BS09(..,S,'UP')\$(BS_PRS(R,P,S)\$(NOT RP_DP(R,P))\$BS_SUPP(R,P))..                                  (L122-127)
      SUM(BS_COMTS(BS_APOS(R,C),S)\$BS_BSC(R,P,C),FSP(C,S))*PRC_CAPACT(R,P) + (PRC_CAPACT(R,P)*(COEF_AF(..,S,'UP')-ACT_MINLD(R,V,P))*VAR_UPS(S,'UP')*
        MIN(1,ACT_SDTIME(R,V,P,'HOT','UP')/8760/(G_YRFR(R,S)/RS_STGPRD(R,S))))\$RPS_UPS(R,P,S) =L=
      PRC_CAPACT(R,P)*COEF_AF(..,S,'UP')*ON(S) - (VAR_ACT(S)\$RP_STD(R,P)+SUM(TOP(RPC_STG(R,P,C),'OUT'),VAR_SOUT(C,S)*STG_EFF(R,V,P))\$RP_STG(R,P))/G_YRFR(R,S);

    EQ_BS10(..,S)\$(BS_PRS(R,P,S)\$BS_NEGP(R,P)\$BS_SUPP(R,P))..                                          (L130-134)
      SUM(BS_COMTS(BS_ANEG(R,C),S)\$BS_BSC(R,P,C),FSP(C,S)+NSP(C,S)\$RP_STD(R,P))*PRC_CAPACT(R,P) =L=
      ([the output of EQ_BS09])/G_YRFR(R,S) - PRC_CAPACT(R,P)*ACT_MINLD(R,V,P)*(ON(S)-SUM(RPS_UPS(R,P,S),UPR(S,'LO')\$SUM(BS_COMTS(BS_ANEG(R,C),S),1)));

    EQ_BS11(..,C,S,BD)\$(BS_PRS(R,P,S)\$BS_COMTS(R,C,S)\$RPC_CONLY(R,V,P,C)\$BS_ABD(R,C,BD))..   [BS_RVT]   (L137-139)
      SUM(BS_ABD(R,COM,BD)\$(ABS(BS_RTYPE(R,COM))<=ABS(BS_RTYPE(R,C))),FSP(COM,S)\$BS_BSC(R,P,COM)\$BS_COMTS(R,COM,S)) =L=
      (ON(S)-SUM(RPS_UPS(R,P,S)\$BDLOX(BD),UPR(S,BD)))*SUM(TS_ANN(S,TS),BS_RMAX(R,V,P,C,TS));

    EQ_BS18(..,S,BDNEQ(BD))\$(BS_PRS(R,P,S)\$RPS_UPS(R,P,S)\$ACT_MINLD(R,V,P)\$BS_SUPP(R,P))..   [BS_RVT]   (L142-144)
      UPR(S,BD)*ACT_MINLD(R,V,P)\$BS_SBD(R,S,BD) =L= SUM(BS_ABD(R,C,BD)\$SLOW(C),NSP(C,S)\$BS_BSC(R,P,C)\$BS_COMTS(R,C,S));

    EQ_BS19(..,C,S,BD)\$(SLOW(C)\$BS_PRS(R,P,S)\$BS_SUPP(R,P)\$BS_BSC(R,P,C)\$BS_ABD(R,C,BD))..   [BS_RVT]   (L147-149)
      SUM(BS_ABD(R,COM,BD)\$(MOD(ABS(BS_RTYPE(R,COM))-1,BS_RTYPE(R,C))>1),NSP(COM,S)\$BS_BSC(R,P,COM)\$BS_COMTS(R,COM,S)) =L=
      UPR(S,BD)\$RPS_UPS(R,P,S)*SUM(TS_ANN(S,TS),BS_RMAX(R,V,P,C,TS))\$BS_COMTS(R,C,S);

ACT_TIME and the sums are read at the period T in EQ_BS05, as in EQL_ACTUPC. MOD has the sign of its first
argument (G43), which here is never negative.

GAMS: equ_ext.abs L103-149, v4.9.8.
"""
function eq_bs_supply!(tm::TimesModel, x)
    yf(r, s) = gv(x.yrfr, (r, s))
    cap(r, p) = gv(x.capact, (r, p))
    ld(r, v, p) = gv(x.minld, (r, v, p))
    ups(r, p, s) = (r, p, s) in x.rps_ups
    avail(r, v, t, p, s) = gv(x.af, (r, v, t, p, s, "UP"))
    ty(r, c) = gv(x.rtype, (r, c)).v
    resof(r, p) = [k[3] for k in _bs_at(x.bsc_of, (r, p))]
    supp_ts = [k for k in x.prs.keys if (k[1], k[2]) in x.supp]
    n = 0
    # EQ_BS05
    rows7 = NTuple{7,String}[]
    for (r, p, tsl, l) in gset_opt(x.d, "BS_UPC", 4).keys
        l in ("LO", "UP") || continue
        for (r2, v, t, _, s) in _bs_vints(x, [(r, p, k[3]) for k in _bs_at(x.group_of, (r, tsl))])
            push!(rows7, (r2, v, t, p, tsl, l, s))
        end
    end
    n += _bs_rows!(tm, x, "EQ_BS05", "L", rows7, 3) do lhs, _, r, v, t, p, tsl, l, s
        h = gv(x.act_time, (r, t, p, l))
        foreach(sl -> _bs_ups!(lhs, _BS_ONE, tm, r, v, t, p, sl, l), _bs_cycle(x, r, s, h.v / 8760))
        other = l == "LO" ? "UP" : "LO"                                     # LIM(BDNEQ)$(BDSIG(LIM)*BDSIG(L)<0)
        sb = (r, s, other) in x.sbd
        sb && _bs_prs!(lhs, _BS_ONE, tm, x, r, v, t, p, _bs_pg(tm), s, other)
        if sb || !iszero(h)
            l == "UP" && foreach(k -> _bs_ups!(lhs, -_BS_ONE, tm, r, v, t, p, k[4], "FX"), _bs_at(x.rsup_of, (r, s)))
            _bs_ups!(lhs, -_bs_sig(l), tm, r, v, t, p, s, "N")
        end
    end
    # EQ_BS07
    rows6 = NTuple{6,String}[]
    for (r, p, bd) in gset_opt(x.d, "BS_UPL", 3).keys, (_, v, t, _, s) in _bs_vints(x, _bs_at(x.ts_of_rp, (r, p)))
        any(k -> _bs_nz(x.act_ups, (r, v, p, k[2], bd)), _bs_at(x.tsann_of, (s,))) && push!(rows6, (r, v, t, p, s, bd))
    end
    n += _bs_rows!(tm, x, "EQ_BS07", "G", rows6, 3) do lhs, _, r, v, t, p, s, bd
        ts = stg_prev(x.prev, r, s)
        (r, p, ts) in x.prc_ts || return
        a = cap(r, p) * _bs_ann(x, sl -> gv(x.act_ups, (r, v, p, sl, bd)), s)
        _bs_on!(lhs, a, tm, x, r, v, t, p, s)
        if ups(r, p, s) && bd == "LO"
            _bs_ups!(lhs, a, tm, r, v, t, p, s, "N")
            _bs_ups!(lhs, -a, tm, r, v, t, p, ts, "N")
            isempty(_bs_res(x, x.aneg_of, r, s)) || _bs_prs!(lhs, -a, tm, x, r, v, t, p, _bs_pg(tm), s, bd)
        end
        k = gv(x.stgprd, (r, s)) * 2 / (yf(r, s) + yf(r, ts)) / 8760 * _bs_sig(bd)
        _bs_act!(lhs, k / yf(r, s), tm, r, v, t, p, s)
        _bs_act!(lhs, -(k / yf(r, ts)), tm, r, v, t, p, ts)
        if ups(r, p, s)
            m = k * cap(r, p) * ld(r, v, p)
            _bs_ups!(lhs, m, tm, r, v, t, p, s, "N")
            _bs_ups!(lhs, -m, tm, r, v, t, p, ts, "N")
        end
        for c in resof(r, p)
            ((r, c, bd) in x.abd && (r, c, s) in x.comts) && _bs_prs!(lhs, -cap(r, p), tm, x, r, v, t, p, c, s, "N")
        end
    end
    # EQ_BS09
    sd = gparam_opt(x.d, "ACT_SDTIME", 5)
    rows6 = [(k..., "UP") for k in _bs_vints(x, [k for k in supp_ts if !((k[1], k[2]) in x.rp_dp)])]
    n += _bs_rows!(tm, x, "EQ_BS09", "L", rows6, 3) do lhs, rhs, r, v, t, p, s, l
        for c in _bs_res(x, x.apos_of, r, s)
            (r, p, c) in x.bsc && _bs_prs!(lhs, cap(r, p), tm, x, r, v, t, p, c, s, "N")
        end
        a = avail(r, v, t, p, s)
        if ups(r, p, s)
            m = gmin(_BS_ONE, gv(sd, (r, v, p, "HOT", l)) / 8760 / (yf(r, s) / gv(x.stgprd, (r, s))))
            _bs_ups!(lhs, cap(r, p) * (a - ld(r, v, p)) * m, tm, r, v, t, p, s, l)
        end
        _bs_on!(rhs, cap(r, p) * a, tm, x, r, v, t, p, s)
        _bs_out!(rhs, -(_BS_ONE / yf(r, s)), tm, x, r, v, t, p, s)
    end
    # EQ_BS10
    n += _bs_rows!(tm, x, "EQ_BS10", "L", _bs_vints(x, [k for k in supp_ts if (k[1], k[2]) in x.negp]), 3) do lhs, rhs, r, v, t, p, s
        neg = _bs_res(x, x.aneg_of, r, s)
        for c in neg
            (r, p, c) in x.bsc || continue
            _bs_prs!(lhs, cap(r, p), tm, x, r, v, t, p, c, s, "N")
            (r, p) in x.rp_std && _bs_prs!(lhs, cap(r, p), tm, x, r, v, t, p, c, s, "FX")
        end
        _bs_out!(rhs, _BS_ONE / yf(r, s), tm, x, r, v, t, p, s)
        m = cap(r, p) * ld(r, v, p)
        _bs_on!(rhs, -m, tm, x, r, v, t, p, s)
        (ups(r, p, s) && !isempty(neg)) && _bs_prs!(rhs, m, tm, x, r, v, t, p, _bs_pg(tm), s, "LO")
    end
    # EQ_BS11
    rows7 = NTuple{7,String}[]
    bds(r, c) = [b for b in ("LO", "FX", "UP") if (r, c, b) in x.abd]
    for (r, v, p, c) in gset_opt(x.d, "RPC_CONLY", 4).keys
        for k in _bs_vints(x, [k for k in _bs_at(x.prs_of, (r, p)) if (r, c, k[3]) in x.comts]; rvt=true), b in bds(r, c)
            k[2] == v && push!(rows7, (k[1:4]..., c, k[5], b))
        end
    end
    n += _bs_rows!(tm, x, "EQ_BS11", "L", rows7, 3) do lhs, rhs, r, v, t, p, c, s, bd
        for (_, com, _) in _bs_at(x.abd_of, (r, bd))
            (abs(ty(r, com)) <= abs(ty(r, c)) && (r, p, com) in x.bsc && (r, com, s) in x.comts) && _bs_prs!(lhs, _BS_ONE, tm, x, r, v, t, p, com, s, "N")
        end
        m = _bs_ann(x, ts -> gv(x.rmax, (r, v, p, c, ts)), s)
        _bs_on!(rhs, m, tm, x, r, v, t, p, s)
        (ups(r, p, s) && bd in ("LO", "FX")) && _bs_prs!(rhs, -m, tm, x, r, v, t, p, _bs_pg(tm), s, bd)
    end
    # EQ_BS18
    rows6 = [(k..., b) for k in _bs_vints(x, [k for k in supp_ts if k in x.rps_ups]; rvt=true) if !iszero(ld(k[1], k[2], k[4])) for b in ("LO", "UP")]
    n += _bs_rows!(tm, x, "EQ_BS18", "L", rows6, 3) do lhs, rhs, r, v, t, p, s, bd
        (r, s, bd) in x.sbd && _bs_prs!(lhs, ld(r, v, p), tm, x, r, v, t, p, _bs_pg(tm), s, bd)
        for c in resof(r, p)
            ((r, c) in x.slow && (r, c, bd) in x.abd && (r, c, s) in x.comts) && _bs_prs!(rhs, _BS_ONE, tm, x, r, v, t, p, c, s, "FX")
        end
    end
    # EQ_BS19
    rows7 = NTuple{7,String}[]
    for k in _bs_vints(x, supp_ts; rvt=true), c in resof(k[1], k[4])
        (k[1], c) in x.slow && foreach(b -> push!(rows7, (k[1:4]..., c, k[5], b)), bds(k[1], c))
    end
    n += _bs_rows!(tm, x, "EQ_BS19", "L", rows7, 3) do lhs, rhs, r, v, t, p, c, s, bd
        for com in resof(r, p)
            ((r, com, bd) in x.abd && rem(abs(ty(r, com)) - 1, ty(r, c)) > 1 && (r, com, s) in x.comts) &&
                _bs_prs!(lhs, _BS_ONE, tm, x, r, v, t, p, com, s, "FX")
        end
        if ups(r, p, s) && (r, c, s) in x.comts
            _bs_prs!(rhs, _bs_ann(x, ts -> gv(x.rmax, (r, v, p, c, ts)), s), tm, x, r, v, t, p, _bs_pg(tm), s, bd)
        end
    end
    return n
end

"The label of %PGPRIM%, 'ACT' (initmty.mod L138)."
_bs_pg(tm) = uppercase(strip(gswitch(tm, "PGPRIM", "'ACT'"), ['\'', '"']))

"""
    eq_bs_storage!(tm, x) -> Int

The storage processes that provide reserves (BS_STGP), for RTP_VINTYR(R,V,T,P) and the storage timeslices S with an
availability, COEF_AFUPS(R,V,P,S)\$RPS_STG(R,P,S). HOURS(C,S) is the time the reserve C can be called on,

    BS_STIME(R,P,C,'LO')/2+(BS_STIME(R,P,C,'UP')-BS_STIME(R,P,C,'LO'))*MAX(1,G_YRFR(R,S)/RS_STGPRD(R,S)*8760/(1+BS_STIME(R,P,C,'UP'))**0.5):

    EQ_BS22(..,S)..   [BS_RVT]                                                                         (L152-157)
      SUM(PRC_TS(R,P,TS)\$RS_FR(R,TS,S),VAR_ACT(R,V,T,P,TS)*RS_FR(R,TS,S)/RS_STGPRD(R,TS))\$BS_SBD(R,S,'UP') =G=
      SUM(BS_COMTS(BS_APOS(R,C),S),PRC_CAPACT(R,P)/SQRT(STG_EFF(R,V,P))/8760*FSP(C,S)*HOURS(C,S));

    EQ_BS23(..,S)..                                                                                    (L160-167)
      SUM(PRC_TS(R,P,TS)\$RS_FR(R,TS,S),VAR_ACT(R,V,T,P,TS)*RS_FR(R,TS,S)/RS_STGPRD(R,TS)) =L=
      (CAP)*COEF_AFUPS(R,V,P,S)/EXP(PRC_SC(R,P))*PRC_CAPACT(R,P) - SUM(BS_COMTS(BS_ANEG(R,C),S),PRC_CAPACT(R,P)*SQRT(STG_EFF(R,V,P))/8760*FSP(C,S)*HOURS(C,S));

GAMS: equ_ext.abs L152-167, v4.9.8.
"""
function eq_bs_storage!(tm::TimesModel, x)
    prc_sc = gparam_opt(x.d, "PRC_SC", 2)
    half = GNum(0.5)
    stored!(e, r, v, t, p, s) = for (_, _, ts) in _bs_at(x.ts_of_rp, (r, p))
        _bs_nz(x.rs_fr, (r, ts, s)) && _bs_act!(e, gv(x.rs_fr, (r, ts, s)) / gv(x.stgprd, (r, ts)), tm, r, v, t, p, ts)
    end
    function held!(e, k::GNum, side, r, v, t, p, s)
        for c in _bs_res(x, side, r, s)
            lo, up = gv(x.stime, (r, p, c, "LO")), gv(x.stime, (r, p, c, "UP"))
            m = gmax(_BS_ONE, gv(x.yrfr, (r, s)) / gv(x.stgprd, (r, s)) * 8760 / gpow(1 + up, half))
            _bs_prs!(e, k / 8760 * (lo / 2 + (up - lo) * m), tm, x, r, v, t, p, c, s, "N")
        end
    end
    slices = [k for k in gset_opt(x.d, "RPS_STG", 3).keys if (k[1], k[2]) in x.stgp]
    hasaf(k) = _bs_nz(x.afups, (k[1], k[2], k[4], k[5]))
    n = _bs_rows!(tm, x, "EQ_BS22", "G", filter(hasaf, _bs_vints(x, slices; rvt=true)), 3) do lhs, rhs, r, v, t, p, s
        (r, s, "UP") in x.sbd && stored!(lhs, r, v, t, p, s)
        held!(rhs, gv(x.capact, (r, p)) / gpow(gv(x.eff, (r, v, p)), half), x.apos_of, r, v, t, p, s)
    end
    n += _bs_rows!(tm, x, "EQ_BS23", "L", filter(hasaf, _bs_vints(x, slices)), 3) do lhs, rhs, r, v, t, p, s
        stored!(lhs, r, v, t, p, s)
        cap = gv(x.capact, (r, p))
        _bs_cap!(rhs, gv(x.afups, (r, v, p, s)) / gexp(gv(prc_sc, (r, p))) * cap, tm, x, r, v, t, p)
        held!(rhs, -(cap * gpow(gv(x.eff, (r, v, p)), half)), x.aneg_of, r, v, t, p, s)
    end
    return n
end

"""
    eq_bs_enduse!(tm, x) -> Int

The end-use processes that provide reserves (BS_ENDP), for RTP_VINTYR(R,V,T,P) with BS_RVT and BS_PRS(R,P,S):

    EQ_BS24(..,S)\$(BS_PRS(R,P,S)\$AFS(R,T,P,S,'UP')\$BS_SBD(R,S,'LO')\$BS_NEGP(R,P)\$BS_ENDP(R,P))..        (L170-179)
      SUM(BS_COMTS(BS_ANEG(R,C),S)\$BS_BSC(R,P,C),FSP(C,S)) =L=
      (ON(S)*COEF_AF(R,V,T,P,S,'UP') - VAR_ACT(S)/PRC_CAPACT(R,P)/G_YRFR(R,S)) *
      SUM(TOP(R,P,C,'IN')\$NRG_TMAP(R,'ELC',C),PRC_ACTFLO(R,V,P,C)\$RPC_PG(R,P,C) +
        SUM(RTPCS_VARF(R,T,P,C,TS)\$RS_FR(R,TS,S),RS_FR(R,TS,S) *
          SUM(RPC_PG(R,P,COM),ACT_FLO(R,V,P,C,TS)\$RPC_FFUNC(R,P,C) + PRC_ACTFLO(R,V,P,COM) *
            (SUM(RPG_1ACE(R,P,CG,C)\$COEF_PTRAN(R,V,P,CG,C,COM,TS),1/COEF_PTRAN(R,V,P,CG,C,COM,TS)) +
             SUM((RPCC_FFUNC(RP_PG(R,P,CG),C),TS_MAP(R,SL,TS))\$RPS_S1(R,P,SL),(ACT_FLO(R,V,P,C,SL)**1\$RPC_AFLO(R,P,C))*COEF_PTRAN(R,V,P,CG,COM,C,S)))))\$(NOT RPC_PG(R,P,C)));

    EQ_BS25(..,S)\$(BS_PRS(R,P,S)\$BS_SBD(R,S,'UP')\$BS_ENDP(R,P))..                                     (L182-188)
      SUM(BS_COMTS(BS_APOS(R,C),S)\$BS_BSC(R,P,C),FSP(C,S))*PRC_CAPACT(R,P)*G_YRFR(R,S) =L=
      SUM(TOP(R,P,C,'IN')\$NRG_TMAP(R,'ELC',C),SUM(RTPCS_VARF(R,T,P,C,TS)\$TS_MAP(R,S,TS),[%cal_red% C COM TS P T])\$RP_STD(R,P) +
        SUM(RPCS_VAR(RPC_STG(R,P,C),TS)\$TS_MAP(R,S,TS),VAR_SIN(R,V,T,P,C,TS)\$(PRC_NSTTS(R,P,TS)+PRC_STGTSS(R,P,C))));

`x**1\$a` is x to the power 1\$a: 1 without RPC_AFLO. COEF_PTRAN is read at S, not TS, in the last term of EQ_BS24.
AFS is the set as it stands for the SOLVE (`afs_solve`).

GAMS: equ_ext.abs L170-188, v4.9.8.
"""
function eq_bs_enduse!(tm::TimesModel, x)
    d = x.d
    S(name, n) = gset_opt(d, name, n)
    ends = [k for k in x.prs.keys if (k[1], k[2]) in x.endp]
    isempty(ends) && return 0
    pg_of, rpc_pg, ffunc, aflo = indexby(S("RPC_PG", 3), (1, 2)), S("RPC_PG", 3), S("RPC_FFUNC", 3), S("RPC_AFLO", 3)
    act_flo, ptran = gparam_opt(d, "ACT_FLO", 5), gparam(tm, "COEF_PTRAN")
    ace_of, ccff, grp_of = indexby(S("RPG_1ACE", 4), (1, 2, 4)), S("RPCC_FFUNC", 4), indexby(S("RP_PG", 3), (1, 2))
    s1_of = indexby(S("RPS_S1", 3), (1, 2))
    afs = afs_solve(tm)
    inputs(r, p) = [c for (_, _, c, io) in _bs_at(x.top_of, (r, p)) if io == "IN" && (r, c) in x.elc]
    # the input of C per unit of activity at S: the SUM over TOP(R,P,C,'IN') of L175-179
    function perunit(r, v, t, p, s)
        z = GZERO
        for c in inputs(r, p)
            if (r, p, c) in rpc_pg
                z = z + gv(x.actflo, (r, v, p, c))
                continue
            end
            for (_, _, _, _, ts) in _bs_at(x.varf_of, (r, t, p, c))
                _bs_nz(x.rs_fr, (r, ts, s)) || continue
                a = GZERO
                for (_, _, com) in _bs_at(pg_of, (r, p))
                    (r, p, c) in ffunc && (a = a + gv(act_flo, (r, v, p, c, ts)))
                    b = GZERO
                    for (_, _, cg, _) in _bs_at(ace_of, (r, p, c))
                        _bs_nz(ptran, (r, v, p, cg, c, com, ts)) && (b = b + 1 / gv(ptran, (r, v, p, cg, c, com, ts)))
                    end
                    for (_, _, cg) in _bs_at(grp_of, (r, p)), (_, _, sl) in _bs_at(s1_of, (r, p))
                        ((r, p, cg, c) in ccff && (r, sl, ts) in x.tsmap) || continue
                        b = b + gpow(gv(act_flo, (r, v, p, c, sl)), gif(1.0, (r, p, c) in aflo)) * gv(ptran, (r, v, p, cg, com, c, s))
                    end
                    a = a + gv(x.actflo, (r, v, p, com)) * b
                end
                z = z + gv(x.rs_fr, (r, ts, s)) * a
            end
        end
        return z
    end
    res!(e, k, side, r, v, t, p, s) = for c in _bs_res(x, side, r, s)
        (r, p, c) in x.bsc && _bs_prs!(e, k, tm, x, r, v, t, p, c, s, "N")
    end
    rows = filter(k -> (k[1], k[3], k[4], k[5], "UP") in afs, _bs_vints(x, [k for k in ends if (k[1], k[3], "LO") in x.sbd && (k[1], k[2]) in x.negp]; rvt=true))
    n = _bs_rows!(tm, x, "EQ_BS24", "L", rows, 3) do lhs, rhs, r, v, t, p, s
        res!(lhs, _BS_ONE, x.aneg_of, r, v, t, p, s)
        z = perunit(r, v, t, p, s)
        _bs_on!(rhs, z * gv(x.af, (r, v, t, p, s, "UP")), tm, x, r, v, t, p, s)
        _bs_act!(rhs, -(z / gv(x.capact, (r, p)) / gv(x.yrfr, (r, s))), tm, r, v, t, p, s)
    end
    nst, tss = S("PRC_NSTTS", 3), S("PRC_STGTSS", 3)
    rows = _bs_vints(x, [k for k in ends if (k[1], k[3], "UP") in x.sbd]; rvt=true)
    n += _bs_rows!(tm, x, "EQ_BS25", "L", rows, 3) do lhs, rhs, r, v, t, p, s
        res!(lhs, gv(x.capact, (r, p)) * gv(x.yrfr, (r, s)), x.apos_of, r, v, t, p, s)
        for c in inputs(r, p)
            if (r, p) in x.rp_std
                for (_, _, _, _, ts) in _bs_at(x.varf_of, (r, t, p, c))
                    (r, s, ts) in x.tsmap && cal_nored!(rhs, tm, _BS_ONE, r, v, t, p, c, ts)
                end
            end
            (r, p, c) in _bs_at(x.stg_of, (r, p)) || continue
            for (_, _, _, ts) in _bs_at(x.stgvar_of, (r, p, c))
                ((r, s, ts) in x.tsmap && ((r, p, ts) in nst || (r, p, c) in tss)) && addterm!(rhs, _BS_ONE, tm, "VAR_SIN", r, v, t, p, c, ts)
            end
        end
    end
    return n
end

"""
    eq_bs_bound!(tm, x) -> Int

The reserve a process provides, bounded through the slack SLK (`bnd_abs!`):

    EQ_BS26(RTP(R,T,P),C,S)\$(BS_COMTS(R,C,S)\$(BS_BSC(R,P,C)+YES\$BS_STIME(R,P,C,'UP'))\$BS_BNDPRS(RTP,C,S,'N'))..   (L191-194)
      SUM((RTP_VINTYR(R,V,T,P),BS_PRS(R,P,TS))\$RS_FR(R,TS,S),(FSP(C,TS)+NSP(C,TS)\$SLOW(C)\$BS_SUPP(R,P))*RS_FR(R,TS,S)) =E= SLK;

There is no PRC_CAPACT here: the bound is on the capacity reserved, in the unit of the process capacity.

GAMS: equ_ext.abs L191-194, v4.9.8.
"""
function eq_bs_bound!(tm::TimesModel, x)
    rows = [k[1:5] for k in gparam_opt(x.d, "BS_BNDPRS", 6).keys
            if k[6] == "N" && (k[2],) in x.tx && k[1:3] in x.rtp && (k[1], k[4], k[5]) in x.comts && !x.off(k[1], k[2], k[5]) &&
               ((k[1], k[3], k[4]) in x.bsc || _bs_nz(x.stime, (k[1], k[3], k[4], "UP")))]
    return _bs_rows!(tm, x, "EQ_BS26", "E", rows, 2) do lhs, rhs, r, t, p, c, s
        for (_, v, _, _) in _bs_at(x.vint_of, (r, t, p)), (_, _, ts) in _bs_at(x.prs_of, (r, p))
            ((v,) in x.modlyear && _bs_nz(x.rs_fr, (r, ts, s))) || continue
            f = gv(x.rs_fr, (r, ts, s))
            _bs_prs!(lhs, f, tm, x, r, v, t, p, c, ts, "N")
            ((r, c) in x.slow && (r, p) in x.supp) && _bs_prs!(lhs, f, tm, x, r, v, t, p, c, ts, "FX")
        end
        addterm!(rhs, _BS_ONE, tm, "VAR_BSPRS", r, t, t, p, c, s, "UP")
    end
end

"""
    eq_bs_maint!(tm, x) -> Int

Maintenance (BS_MAINT), for RTP_VINTYR(R,V,T,P):

    EQ_BS27(..,S)\$((BS_MAINT(R,V,P,S)>=0)\$BS_MAINT(R,V,P,S))..                                          (L197-203)
      SUM(TS_MAP(R,S,TS)\$RPS_UPS(R,P,TS),
        (MUP(TS)*MIN(1,ROUND(BS_MAINT(R,V,P,S),1)/8760*RS_STGPRD(R,TS)/G_YRFR(R,S)))\$PRC_TS(R,P,TS) +
        (OFF(TS)*RS_FR(R,TS,S)\$(BS_MAINT(R,V,P,S)=0))\$TS_CYCLE(R,TS)) =G=
      SUM(MODLYEAR(K)\$[as in CAP],COEF_VNT(R,T,P,K)*(VAR_NCAP(R,K,P)\$T(K)+NCAP_PASTI(R,K,P)%RCAPSBM%)*
        ((1-COEF_AF(R,K,T,P,S,'UP'))\$(ACT_UPS(R,T,P,S,'N')=0)+ACT_UPS(R,T,P,S,'N')));

    EQ_BS28(..,S)\$(PRC_TS(R,P,S)\$BS_MAINT(R,V,P,S))..                                                  (L206-208)
      SUM((RS_UP(R,S,JS),RJ_SL(R,JS,SL)),MUP(SL)\$(RS_MODUS(R,S,JS,SL)<ABS(BS_MAINT(R,V,P,S))/8760)) =L=
      CAP*(1-COEF_AF(R,V,T,P,S,'UP'))-(%UPSCAPS%*COEF_AF(R,V,T,P,S,'UP'));

%UPSCAPS% (coef_ext.vda L30) is -SUM(TS_MAP(R,ALL_TS,S)\$RPS_UPS(R,P,ALL_TS),OFF(ALL_TS)), so the off-line capacity is
added. MUP has no BS_RVT: maintenance does not ask for a reserve commodity.

GAMS: equ_ext.abs L197-208 with coef_ext.vda L30, v4.9.8.
"""
function eq_bs_maint!(tm::TimesModel, x)
    isempty(x.maint) && return 0
    cycle = gparam_opt(x.d, "TS_CYCLE", 2)
    pg = _bs_pg(tm)
    mup!(e, c, r, v, t, p, s) = addterm!(e, GNum(c), tm, "VAR_BSPRS", r, v, t, p, pg, s, "N")
    slices = unique((k[1], k[3], k[4]) for k in x.maint.keys)
    mt(k) = gv(x.maint, (k[1], k[2], k[4], k[5]))
    all_rows = filter(k -> !iszero(mt(k)), _bs_vints(x, slices))
    n = _bs_rows!(tm, x, "EQ_BS27", "G", filter(k -> mt(k).v >= 0, all_rows), 3) do lhs, rhs, r, v, t, p, s
        m = gv(x.maint, (r, v, p, s))
        for (_, _, ts) in _bs_at(x.ups_of, (r, p))
            (r, s, ts) in x.tsmap || continue
            if (r, p, ts) in x.prc_ts
                mup!(lhs, gmin(_BS_ONE, _bs_round1(m) / 8760 * gv(x.stgprd, (r, ts)) / gv(x.yrfr, (r, s))), r, v, t, p, ts)
            end
            (_bs_nz(cycle, (r, ts)) && m.v == 0) && _bs_ups!(lhs, gv(x.rs_fr, (r, ts, s)), tm, r, v, t, p, ts, "N")
        end
        u = gv(x.act_ups, (r, t, p, s, "N"))
        _bs_cap!(rhs, _BS_ONE, tm, x, r, v, t, p; coef=k -> gif(1 - gv(x.af, (r, k, t, p, s, "UP")), u.v == 0) + u)
    end
    n += _bs_rows!(tm, x, "EQ_BS28", "L", filter(k -> (k[1], k[4], k[5]) in x.prc_ts, all_rows), 3) do lhs, rhs, r, v, t, p, s
        h = abs(gv(x.maint, (r, v, p, s)).v) / 8760
        foreach(sl -> mup!(lhs, 1.0, r, v, t, p, sl), _bs_cycle(x, r, s, h))
        a = gv(x.af, (r, v, t, p, s, "UP"))
        _bs_cap!(rhs, 1 - a, tm, x, r, v, t, p)
        for (_, _, ts) in _bs_at(x.ups_of, (r, p))
            (r, ts, s) in x.tsmap && _bs_ups!(rhs, a, tm, r, v, t, p, ts, "N")
        end
    end
    return n
end
