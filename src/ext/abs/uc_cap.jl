# M1.7 change 7: the lines other GAMS files have for the ABS extension: uc_cap.mod L44-50 and the
# macro SPRSV of eqlducs.vda L60-61.

"""
    uc_cap_reserve!(expr, tm, n, r, t, s; side, k0=1) -> expr

The reserve flows in the capacity term of the RS family of user constraints, under `\$SET ABS YES`:

    +%2 SUM(BS_UCMAP(UC_N,%4,R,P,C)\$BS_COMTS(R,C,S),UC_FLO(UC_N,%4,R,%6,P,C,'ANNUAL') * PRC_CAPACT(R,P) *
          SUM((RTP_VINTYR(R,V,%3,P),BS_PRS(R,P,TS))\$RS_FR(R,S,TS),RS_FR(R,TS,S) *
            SUM(LNX(L),%VAR%_BSPRS(R,V,T,P,C,TS,L%SOW%)\$(IPS(L)+BS_SUPP(R,P)\$(ABS(BS_RTYPE(R,C))>2)))))

with %2 the sum over the (SIDE,S) pairs times UC_SIGN(SIDE) (`k0`), %4 = SIDE and %3 = %6 = T. There is no
BS_RVT here. The flow term of the same UC_FLO has no column: the reserve is not in TOP (init_ext.abs L16).

GAMS: uc_cap.mod L44-50 (with equcwrap.mod L42), v4.9.8.
"""
function uc_cap_reserve!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String;
                         side::String="LHS", k0::GNum=GNum(1.0))
    x = get!(tm.cache, "BS_UCCAP") do
        d = tm.data
        (; map_of = indexby(gset_opt(d, "BS_UCMAP", 5), (1, 2, 3)), comts = gset_opt(d, "BS_COMTS", 3), uc_flo = gparam(tm, "UC_FLO"),
         capact = gparam(tm, "PRC_CAPACT"), vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4)), modlyear = gset(tm, "MODLYEAR"),
         prs_of = indexby(gset_opt(d, "BS_PRS", 3), (1, 2)), rs_fr = gparam(tm, "RS_FR"), supp = gset_opt(d, "BS_SUPP", 2),
         rtype = gparam_opt(d, "BS_RTYPE", 2))
    end
    for (_, _, _, p, c) in _bs_at(x.map_of, (n, side, r))
        (r, c, s) in x.comts || continue
        k = k0 * gv(x.uc_flo, (n, side, r, t, p, c, "ANNUAL")) * gv(x.capact, (r, p))
        nsp = (r, p) in x.supp && abs(gv(x.rtype, (r, c)).v) > 2
        for (_, v, _, _) in _bs_at(x.vint_of, (r, t, p)), (_, _, ts) in _bs_at(x.prs_of, (r, p))
            ((v,) in x.modlyear && _bs_nz(x.rs_fr, (r, s, ts))) || continue
            f = k * gv(x.rs_fr, (r, ts, s))
            nsp && addterm!(expr, f, tm, "VAR_BSPRS", r, v, t, p, c, ts, "FX")
            addterm!(expr, f, tm, "VAR_BSPRS", r, v, t, p, c, ts, "N")
        end
    end
    return expr
end

"""
    sprsv!(expr, tm, r, v, t, p, s) -> expr

The term SPRSV of eq_sudload, the spinning reserve of a unit-commitment process, under `\$SET ABS YES`:

    -sum(bs_comts(bs_apos(r,c),s)\$bs_bsc(r,p,c),%var%_bsprs(r,v,t,p,c,s,'N'%SOW%))\$bs_supp(r,p)

GAMS: eqlducs.vda L60-61 (used at L103), v4.9.8.
"""
function sprsv!(expr::JuMP.AffExpr, tm::TimesModel, r, v, t, p, s)
    d = tm.data
    (r, p) in gset_opt(d, "BS_SUPP", 2) || return expr
    apos, comts = gset_opt(d, "BS_APOS", 2), gset_opt(d, "BS_COMTS", 3)
    bsc_of = get!(() -> indexby(gset_opt(d, "BS_BSC", 3), (1, 2)), tm.cache, "BS_BSC/rp")
    for (_, _, c) in _bs_at(bsc_of, (r, p))
        ((r, c) in apos && (r, c, s) in comts) && addterm!(expr, GNum(-1.0), tm, "VAR_BSPRS", r, v, t, p, c, s, "N")
    end
    return expr
end
