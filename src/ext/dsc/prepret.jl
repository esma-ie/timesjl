# M1.3 (6a): prepret.dsc PREP, the preprocessing of early retirements and
# refits, $BATINCLUDEd by preppm.mod L57 as `prepret.dsc PREP PRC_RCAP
# RCAP_BND` when %RETIRE% is set. %PGPRIM% is 'ACT' unless the run sets it,
# and then initmty.mod L454 sets %RETIRE% to YES, so the block is reached in
# every suite run.
#
# GAMS: prepret.dsc L1-41, v4.9.7.
#
# Compile-time parts, decided from the data the DD files give (G35; an empty
# data statement such as `PARAMETER x //` counts, G40):
# - L15: with PRC_REFIT data, `SET PRC_RCAP //; PARAMETER RCAP_BND //;`
#   makes both DEFINED;
# - L17: with PRC_RCAP DEFINED, RCAP_BND gets the 'N' option of the
#   processes in PRC_RCAP (and is DEFINED by that assignment);
# - L18: with %RETIRE% YES the arguments shift: %1 is PRC_RCAP, %2 RCAP_BND;
# - L20: without RCAP_BND DEFINED the file exits here;
# - L28-29: only with NCAP_OLIFE data;
# - L39-41 set %SOLMIP% and define the macro VNRET (used by prep_ext.vda L75
#   and later), no data.
# %RETIRE% values other than YES (NO, MIP) take other compile paths and are
# refused.

"%RETIRE% as initmty.mod L454 leaves it: YES with %PGPRIM% ACT, else as the run sets it."
function retire_switch(tm)
    pg = uppercase(strip(gswitch(tm, "PGPRIM", "'ACT'"), ['\'', '"']))
    return pg == "ACT" ? "YES" : uppercase(strip(gswitch(tm, "RETIRE", ""), ['\'', '"']))
end

hasdata(tm, name, N) = !isempty(gparam_opt(tm.data, name, N).keys)
hasmembers(tm, name, N) = !isempty(gset_opt(tm.data, name, N).keys)

"The prepret.dsc PREP paths this model would take that are not translated."
function prepret_unported(tm)
    r = retire_switch(tm)
    (r == "" || r == "YES") && return String[]
    return ["prepret.dsc L16-18 (RETIRE $r: only YES is translated)"]
end

"""
    prepret_prep!(st) -> st

prepret.dsc PREP (preppm.mod L57) on the state of `st.tm`: the retirement
bounds RCAP_BND (with the 'N' option for PRC_RCAP), RCAP_BLK, RCAP_OCAP and
NCAP_OLIFE interpolated, PRC_RCAP from RCAP_BND, and the refits of
PRC_REFIT (their NCAP_ILED made negative, RTP_VARP).

GAMS: prepret.dsc L13-41, v4.9.7.
"""
function prepret_prep!(st::InterpState)
    tm = st.tm
    retire_switch(tm) == "YES" || return st                       # preppm.mod L57: $IF SET RETIRE
    refit_def = hasdata(tm, "PRC_REFIT", 3)
    rcap_def = refit_def || hasmembers(tm, "PRC_RCAP", 2)          # L15
    reg = Set(k[1] for k in gset(tm, "REG").keys)
    prc = Set(k[1] for k in gset(tm, "PRC").keys)
    rcap_bnd = gvalues(tm, "RCAP_BND", 4)
    prc_rcap = gmembers(tm, "PRC_RCAP", 2)
    if rcap_def
        # L17: RCAP_BND(R,'0',P,'N')$(RCAP_BND(R,'0',P,'N')=0) $= PRC_RCAP(R,P)
        register_uel!(tm.data, "N")
        for (r, p) in prc_rcap
            (r in reg && p in prc) || continue
            k = (r, "0", p, "N")
            gv(rcap_bnd, k).v == 0 && gassign!(rcap_bnd, k, GNum(1.0))
        end
        gput!(tm, "RCAP_BND", rcap_bnd)
    end
    # L20: $IF NOT DEFINED RCAP_BND $EXIT
    (rcap_def || !isempty(rcap_bnd)) || return st
    # L19: PRC_REFIT(RP,P)$0=0 assigns nothing
    # L24: OPTION PRC_RCAP < RCAP_BND: RCAP_BND(REG,ALLYEAR,PRC,LIM) onto PRC_RCAP(REG,PRC)
    prc_rcap = project(keys(rcap_bnd), (1, 3))
    gput!(tm, "PRC_RCAP", prc_rcap)
    rtp = gmembers(tm, "RTP", 3)
    V = [k[1] for k in gset(tm, "MODLYEAR").keys]
    rtpV = k -> (k[1], k[2], k[3]) in rtp
    ge0 = (d, k) -> d >= 0
    # L25: $BATINCLUDE fillparm RCAP_BLK R 'P' ",'','','','',''" V 'RTP(R,V,P)' '>=0'
    fillparm!(st, "RCAP_BLK", "R", "P", pd(",'','','','',''"), V, rtpV, ge0)
    # L26: $BATINCLUDE fillparm RCAP_OCAP R 'P,C' ",'0','0','0','0'" V 'RTP(R,V,P)' '>=0'
    fillparm!(st, "RCAP_OCAP", "R", "P,C", pd(",'0','0','0','0'"), V, rtpV, ge0)
    # L27: $BATINCLUDE prepparm RCAP_BND R 'P,L' ",'','',''" V 'RTP(R,V,P)' 1
    prepparm!(st, "RCAP_BND", "R", "P,L", pd(",'','',''"), V, rtpV, GNum(1.0))
    if hasdata(tm, "NCAP_OLIFE", 3)
        # L28: $IF DEFINED NCAP_OLIFE $BATINCLUDE fillparm NCAP_OLIFE R P ",'','','','',''" V 'RTP(R,V,P)' '>=0'
        fillparm!(st, "NCAP_OLIFE", "R", "P", pd(",'','','','',''"), V, rtpV, ge0)
        # L29: OPTION PRC_CAP < NCAP_ELIFE; NCAP_ELIFE(R,V,P)$(NOT PRC_CAP(R,P)) $= NCAP_OLIFE(R,V,P); PRC_CAP(R,P)=0
        elife = gvalues(tm, "NCAP_ELIFE", 3)
        prc_cap = project(keys(elife), (1, 3))
        Vset = Set(V)
        for (k, x) in gvalues(tm, "NCAP_OLIFE", 3)
            (k[1] in reg && k[2] in Vset && k[3] in prc && !((k[1], k[3]) in prc_cap)) && (elife[k] = x)
        end
        gput!(tm, "NCAP_ELIFE", elife)
        gput!(tm, "PRC_CAP", Set{NTuple{2,String}}())
    end
    # L31-33: LOOP((RP(R,PRC),P)$(RP(R,P)$PRC_REFIT(RP,P)), NCAP_ILED(RTP(R,V,P)) = -ABS(NCAP_ILED(RTP));
    #           PRC_RCAP(RP)=YES; TRACKP(R,P)$(PRC_REFIT(RP,P)<0)=YES)
    rp = gset(tm, "RP").members
    iled = gvalues(tm, "NCAP_ILED", 3)
    trackp = gmembers(tm, "TRACKP", 2)
    refit = gparam_opt(tm.data, "PRC_REFIT", 3)
    byrp = Dict{NTuple{2,String},Vector{String}}()
    foreach(k -> push!(get!(byrp, (k[1], k[3]), String[]), k[2]), rtp)
    for k in refit.keys                                           # EPS counts (G3)
        r, host, p = k
        ((r, host) in rp && (r, p) in rp) || continue
        for v in get(byrp, (r, p), String[])
            kk = (r, v, p)
            gassign!(iled, kk, -abs(gv(iled, kk)))
        end
        push!(prc_rcap, (r, host))
        gv(refit, k).v < 0 && push!(trackp, (r, p))
    end
    gput!(tm, "NCAP_ILED", iled)
    # L34: RTP_VARP(RTP(R,T,P)) $= PRC_RCAP(R,P)
    tset = gset(tm, "MILESTONYR").members
    rtp_varp = gmembers(tm, "RTP_VARP", 3)
    foreach(k -> ((k[2],) in tset && (k[1], k[3]) in prc_rcap) && push!(rtp_varp, k), rtp)
    gput!(tm, "RTP_VARP", rtp_varp)
    # L35: PRC_RCAP(TRACKP)=YES; OPTION CLEAR=TRACKP
    union!(prc_rcap, trackp)
    gput!(tm, "PRC_RCAP", prc_rcap)
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())
    # L37: RCAP_OCAP(RTP(R,V,P),C)$(PRC_RCAP(R,P)->0) = 0
    ocap = gvalues(tm, "RCAP_OCAP", 4)
    filter!(((k, _),) -> !((k[1], k[2], k[3]) in rtp && !((k[1], k[3]) in prc_rcap)), ocap)
    gput!(tm, "RCAP_OCAP", ocap)
    return st
end

# M1.3 (20b-3): the VAR_RCAP and VAR_SCAP bounds of the DECL label, set in
# mod_vars.mod L94 (`$IF DECLARED VNRET $BATINCLUDE prepret.dsc DECL`),
# before bndmain.mod, which does not touch them (its compile-time
# `$CLEAR %VAR%_SCAP`, L15, leaves execution-time bounds alone: the CONVERT
# export keeps them).
#
# GAMS: prepret.dsc L68-82, v4.9.8 (the line numbers in brackets are those of v4.9.7, two less):
#   RCAP_BND(R,T,P,BDNEQ) $= RCAP_BND(R,T,P,'FX');                                         (L66)
#   PASTSUM(RVP(R,V,P))$RCAP_BND(RVP,'N') = -(B(V)+NCAP_ILED(RVP)+ABS(RCAP_BND(RVP,'N')));  (L67)
#   PASTSUM(RVP)$((RCAP_BND(RVP,'N')<0)+MAPVAL(RCAP_BLK(RVP))) = MAX(1,ABS(PASTSUM(RVP)));  (L68)
#   LOOP(TT(T--1),Z=ORD(T)-1;                                                              (L69)
#    VAR_RCAP.LO(VNRET(V,T,P))$RVP(R,V,P) = RCAP_BND(R,T,P,'LO')$(NOT MAPVAL(RCAP_BLK(R,V,P)))
#                                           +MIN(0,RTFORC(R,V,T,P)-RTFORC(R,V,TT,P)$Z);     (L70)
#    VAR_RCAP.UP(VNRET(V,T,P))$RCAP_BND(R,T,P,'UP') =
#      MIN(SMIN(PASTMILE(V),NCAP_PASTI(R,V,P)),RCAP_BND(R,T,P,'UP')+MAX(0,RTFORC(R,V,T,P)-RTFORC(R,V,TT,P)$Z)));  (L71-72)
#   VAR_SCAP.LO(VNRET(V,T,P))$RVP(R,V,P) = MAX(RCAP_BND(R,T,P,'LO'),RTFORC(R,V,T,P));     (L73)
#   VAR_SCAP.UP(RTP_CPTYR(R,PASTMILE(V),T,P))$RVP(R,V,P) = MAX(RTFORC(R,V,T,P),NCAP_PASTI(R,V,P));  (L74)
#   LOOP(RVP(R,V,P),Z=1;LOOP(VNRET(V,T,P)$Z,Z=0;
#     VAR_SCAP.UP(R,V,T,P)=MIN(VAR_RCAP.UP(R,V,T,P),VAR_SCAP.UP(R,V,T,P))));              (L75)
#   VAR_SCAP.FX(RTP_CPTYR(R,V,T,P))$(((M(T) LT ABS(PASTSUM(R,V,P)))+((M(T)-LEAD(T))/PASTSUM(R,V,P) GE 1))$PASTSUM(R,V,P))
#     = RTFORC(R,V,T,P);                                                                   (L76)
#   PRC_YMAX(PRC_RCAP(RP)) = MIN(0,SUM(P$PRC_REFIT(RP,P),MAX(EPS,3-ABS(PRC_REFIT(RP,P)))));  (L78)
#   VAR_RCAP.UP(RTP_TT(R,T(TT++1),T,P))$((RP_RTF(R,P)<3)$PRC_YMAX(R,P)) =
#     MAX(0,SUM(RTP(R,PYR_S(V),P),RTFORC(R,V,T,P)-RTFORC(R,V,TT,P))$VNT(TT,T)$(MOD(RP_RTF(R,P),2)=0));  (L80)
#   OPTION CLEAR=TRACKP,CLEAR=PASTSUM,CLEAR=RVP;                                           (L81)
#
# The state is the pre-solve dump's. RVP and PASTSUM are scratch: empty
# before DECL and cleared at L81 (both empty in the coef and pre-solve
# dumps), so RVP is rebuilt as L61 makes it, the members of RVPRL as L60
# computes it, `MAX(0,SMAX(VNRET(V,T,P),YEARVAL(T))-YEARVAL(V))` > 0 (the
# dump's RVPRL has L79's '0' records and lost L129's PYR_S ones). RCAP_BND
# is read after L66 and NCAP_ILED after L62 (+EPS), as the dump has them.
# MAPVAL(RCAP_BLK) is not 0 for an EPS block (a 0 in a DD file under $ONEPS);
# an infinite one is refused. The EPS blocks are gone from RCAP_BLK when the
# bounds are made here (v4.9.8 L122, or L120), so `_prepret_decl!` keeps them
# (`blk_mapval`). PRC_YMAX is rebuilt (L78; it is scratch later). The LOOP of L69 closes after L72: TT is the
# previous milestone, circularly, and Z = 0 in the first period. In L80 the
# domain RTP_TT(R,T(TT++1),T,P) puts T at both year positions. The bounds of
# VAR_DRCAP (v4.9.8 L122-128, label EQOBJ) follow: `drcap_bounds!`.

"""
    ret_bounds!(bt, tm) -> bt

The VAR_RCAP and VAR_SCAP bounds of early retirement (nothing unless it is
on), into the bound table before bndmain.mod's.

The SOW tags (sow_tags.jl): every statement is `%VAR%_RCAP.x(.. %SOW%)` or
`%VAR%_SCAP.x(.. %SOW%)` (L72-82), assigned for every SOW (`setbound!` with
`sw = :sow`); L77 takes the minimum of the two upper bounds SOW by SOW
(`sw_bnd`).

With retirement blocks the bounds of VAR_DRCAP (`drcap_bounds!`) come last: GAMS sets them in the
label EQOBJ (eqobj.mod L39), after this label and before bndmain.mod.

GAMS: prepret.dsc L68-82, L122-128, v4.9.8.
"""
function ret_bounds!(bt::BoundTable, tm::TimesModel)
    rcap_ctx(tm).on || return bt
    prc_rcap = rcap_ctx(tm).prc_rcap
    vntrt, vnt = gset(tm, "VNTRT"), gset(tm, "VNT")
    rtp_cptyr, rtp = gset(tm, "RTP_CPTYR"), gset(tm, "RTP")
    yearval, pB, pM, lead = gparam(tm, "YEARVAL"), gparam(tm, "B"), gparam(tm, "M"), gparam(tm, "LEAD")
    rcap_bnd, rtforc = gparam(tm, "RCAP_BND"), gparam(tm, "RTFORC")
    ncap_pasti, ncap_iled = gparam(tm, "NCAP_PASTI"), gparam(tm, "NCAP_ILED")
    pastmile, pyr_s = gset(tm, "PASTMILE"), gset(tm, "PYR_S")
    rp_rtf, prc_refit = gparam(tm, "RP_RTF"), gparam(tm, "PRC_REFIT")
    t_list = [k[1] for k in gset(tm, "MILESTONYR").keys]
    t_pos = Dict(t => i for (i, t) in enumerate(t_list))
    tt_of(t) = t_list[mod1(t_pos[t] - 1, length(t_list))]              # TT(T--1), circular
    vnret = [(r, v, t, p) for (r, v, t, p) in rtp_cptyr if (v, t) in vntrt]
    sort!(vnret; by=k -> t_pos[k[3]])                                   # LOOP order: T outermost
    rf(r, v, t, p) = gv(rtforc, (r, v, t, p))

    # L60-61: RVP = the RVPRL members of the DECL label.
    smax = Dict{NTuple{3,String},Float64}()
    for (r, v, t, p) in vnret
        y = gv(yearval, (t,)).v
        smax[(r, v, p)] = max(get(smax, (r, v, p), -Inf), y)
    end
    rvp = Set{NTuple{3,String}}()
    for (r, v, p) in rtp
        (r, p) in prc_rcap || continue
        get(smax, (r, v, p), -Inf) - gv(yearval, (v,)).v > 0 && push!(rvp, (r, v, p))
    end
    # L67-68: PASTSUM.
    mapval = blk_mapval(tm)                                             # MAPVAL(RCAP_BLK(RVP)): the EPS blocks
    pastsum = Dict{NTuple{3,String},GNum}()
    for (r, v, p) in rvp
        has_n = haskey(rcap_bnd.values, (r, v, p, "N"))
        (has_n || (r, v, p) in mapval) || continue
        n = gv(rcap_bnd, (r, v, p, "N"))
        x = has_n ? -(gv(pB, (v,)) + gv(ncap_iled, (r, v, p)) + abs(n)) : GZERO
        (n.v < 0 || (r, v, p) in mapval) && (x = gmax(GNum(1.0), abs(x)))
        iszero(x) || (pastsum[(r, v, p)] = x)
    end
    # L69-72: the VAR_RCAP bounds, T by T.
    for (r, v, t, p) in vnret
        tt = tt_of(t)
        z = t_pos[t] > 1                                                # Z = ORD(T)-1
        d = rf(r, v, t, p) - (z ? rf(r, v, tt, p) : GZERO)
        if (r, v, p) in rvp
            lo = (r, v, p) in mapval ? GZERO : gv(rcap_bnd, (r, t, p, "LO"))   # $(NOT MAPVAL(RCAP_BLK(R,V,P)))
            setbound!(bt, tm, "VAR_RCAP", (r, v, t, p), :lo, lo + gmin(GZERO, d); sw=:sow)
        end
        if haskey(rcap_bnd.values, (r, t, p, "UP"))
            cap = (v,) in pastmile ? gv(ncap_pasti, (r, v, p)) : GNum(Inf)  # SMIN(PASTMILE(V),...)
            setbound!(bt, tm, "VAR_RCAP", (r, v, t, p), :up, gmin(cap, gv(rcap_bnd, (r, t, p, "UP")) + gmax(GZERO, d)); sw=:sow)
        end
    end
    # L73-74: the VAR_SCAP bounds.
    for (r, v, t, p) in vnret
        (r, v, p) in rvp && setbound!(bt, tm, "VAR_SCAP", (r, v, t, p), :lo, gmax(gv(rcap_bnd, (r, t, p, "LO")), rf(r, v, t, p)); sw=:sow)
    end
    for (r, v, t, p) in rtp_cptyr
        ((v,) in pastmile && (r, v, p) in rvp) || continue
        setbound!(bt, tm, "VAR_SCAP", (r, v, t, p), :up, gmax(rf(r, v, t, p), gv(ncap_pasti, (r, v, p))); sw=:sow)
    end
    # L75: in the first period of VNRET, SCAP.UP = MIN(RCAP.UP, SCAP.UP).
    done = Set{NTuple{3,String}}()
    for (r, v, t, p) in vnret
        ((r, v, p) in rvp && !((r, v, p) in done)) || continue
        push!(done, (r, v, p))
        # MIN of the two upper bounds as GAMS takes it: an EPS bound stays EPS (MIN(EPS,x) = EPS for x > 0),
        # which matters under HOLDFIXED, where (EPS,EPS) is fixed and (EPS,0) is not (dynslite.vda L114;
        # found on demo12_tsoff_afc, M1.3 change 67)
        upg(name, key) = GNum(bounds(bt, tm, name, key)[2],
                              get(get(bt.eps, name, Dict{Tuple,Tuple{Bool,Bool}}()), key, (false, false))[2])
        # %VAR%_SCAP.UP(R,V,T,P%SOW%)=MIN(%VAR%_RCAP.UP(..%SOW%),%VAR%_SCAP.UP(..%SOW%)): each SOW with its own bounds
        for ((rcap, kr), (scap, ks)) in zip(sw_bnd(tm, "VAR_RCAP", (r, v, t, p), :sow), sw_bnd(tm, "VAR_SCAP", (r, v, t, p), :sow))
            setbound!(bt, tm, scap, ks, :up, gmin(upg(rcap, kr), upg(scap, ks)))
        end
    end
    # L76: VAR_SCAP fixed to RTFORC where the PASTSUM test holds.
    for (r, v, t, p) in rtp_cptyr
        ps = get(pastsum, (r, v, p), nothing)
        ps === nothing && continue
        m = gv(pM, (t,)).v
        (m < abs(ps.v) || (m - gv(lead, (t,)).v) / ps.v >= 1) || continue
        setbound!(bt, tm, "VAR_SCAP", (r, v, t, p), :fx, rf(r, v, t, p); sw=:sow)
    end
    # L78: PRC_YMAX (EPS when every refit option has |PRC_REFIT| >= 3).
    refit_of = indexby(prc_refit, (1, 2))
    ymax = Set{NTuple{2,String}}()
    for (r, p) in prc_rcap
        s = GZERO
        for k in get(refit_of, (r, p), NTuple{3,String}[])
            s = s + gmax(GEPS, GNum(3.0) - abs(gv(prc_refit, k)))
        end
        iszero(gmin(GZERO, s)) || push!(ymax, (r, p))
    end
    # L80: VAR_RCAP.UP(R,T,T,P) of the refit hosts.
    for (r, v, t, p) in gset(tm, "RTP_TT")
        v == t || continue                                              # RTP_TT(R,T(TT++1),T,P)
        ((r, p) in ymax && gv(rp_rtf, (r, p)).v < 3) || continue
        tt = tt_of(t)
        x = GZERO
        if (tt, t) in vnt && rem(gv(rp_rtf, (r, p)).v, 2) == 0
            for (y,) in pyr_s
                (r, y, p) in rtp && (x = x + (rf(r, y, t, p) - rf(r, y, tt, p)))
            end
        end
        setbound!(bt, tm, "VAR_RCAP", (r, t, t, p), :up, gmax(GZERO, x); sw=:sow)
    end
    return drcap_bounds!(bt, tm)
end

# M1.7 (2): early retirement in blocks (RCAP_BLK), a mixed-integer model.
#
# GAMS: prepret.dsc, v4.9.8:
#   $ IF %MIP% INTEGER                                                                      (L45)
#     VARIABLE %VAR%_DRCAP(R,ALLYEAR,LL,P%SWD%,J);                                          (L46)
#     EQUATION %EQ%_DSCRET(R,ALLYEAR,ALLYEAR,P%SWTD%);                                      (L47)
#   * Allow retirements in integer multiples of a user-defined block-size or the full residual capacity
#     %EQ%_DSCRET(RTP_CPTYR(%R_V_T%,P)%SWT%)$(VNTRT(V,T)$RCAP_BLK(R,V,P))..                 (L92)
#      %VAR%_SCAP(R,V,T,P%SOW%) - RTFORC(R,V,T,P)  =E=                                      (L94)
#      RCAP_BLK(R,V,P) * %VAR%_DRCAP(R,V,T,P%SOW%,'2') +
#      (NCAP_PASTI(R,V,P)-RTFORC(R,V,T,P)) * %VAR%_DRCAP(R,V,T,P%SOW%,'1');                 (L95)
#   $IF NOT %MIP% OPTION CLEAR=RCAP_BLK;                                                    (L120)
#     IF(CARD(RCAP_BLK), RCAP_BLK(RTP)$(RCAP_BLK(RTP) LE 0) = 0;                            (L122)
#      COEF_CAP(RTP_CPTYR(R,V,T,P))$RCAP_BLK(R,V,P) = (NCAP_PASTI(R,V,P)-RTFORC(R,V,T,P))/RCAP_BLK(R,V,P);  (L124)
#      %VAR%_DRCAP.UP(RTP_CPTYR(R,V,T,P)%SOW%,'1')$PRC_RCAP(R,P) =
#        1$(ABS(COEF_CAP(R,V,T,P)-MIN(10,ROUND(COEF_CAP(R,V,T,P)))) >1E-9);                 (L125)
#      %VAR%_DRCAP.UP(RTP_CPTYR(R,V,T,P)%SOW%,'2')$RCAP_BLK(R,V,P) =
#        MIN(10,FLOOR(%VAR%_SCAP.UP(R,V,T,P%SOW%)/RCAP_BLK(R,V,P)+1E-8));                   (L127)
#     );                                                                                    (L128)
#
# So the cumulative retirement of a vintage, beyond the forced one (RTFORC), is a whole number of
# blocks (J = '2', at most 10), or the whole rest of a past vintage ('1', which is allowed only
# where that rest is not itself a number of blocks up to 10). A vintage of new capacity has
# NCAP_PASTI 0: its '1' term has a zero coefficient and makes no column (G5), and its blocks are
# bounded by 10 (VAR_SCAP.UP is +INF, and `MIN(10,FLOOR(INF/b+1E-8))` is 10: G140, by the
# GAMS matrix of demo12_rcapblk, 1 Jan 2027).
#
# Both columns are INTEGER with the bounds set here, never BINARY. An INTEGER variable's own bounds
# are 0 and +INF (GAMS 54 User's Guide, "Variables", Table 1; IntVarUp 0): '1' of a process with a
# block and without PRC_RCAP keeps them, since L125 does not reach it.
#
# In the pre-solve state RCAP_BLK holds the positive blocks of a mixed-integer run and nothing
# otherwise, so the equation and the bounds need no switch. COEF_CAP is empty before L124 (its
# users in coef_shp.mod and coef_csv.mod clear it), so it is 0 for a process without a block.

"The retirement blocks a model is generated with: RCAP_BLK after prepret.dsc L120-122 (the positive ones)."
ret_blocks(tm::TimesModel) =
    Dict{NTuple{3,String},GNum}(k => gv(p, k) for p in (gparam_opt(tm.data, "RCAP_BLK", 3),) for k in p.keys if p.values[k] > 0)

"""
    blk_mapval(tm) -> Set

The (r,v,p) whose RCAP_BLK is EPS where prepret.dsc DECL reads `MAPVAL(RCAP_BLK(R,V,P))` (L70, L72, v4.9.8),
as `_prepret_decl!` found them. A model built from a pre-solve dump has none: GAMS has removed them there
(L120, L122), and its bounds are then those without them.
"""
blk_mapval(tm::TimesModel) = get(() -> Set{NTuple{3,String}}(), tm.cache, "RCAP_BLK_MAPVAL")::Set{NTuple{3,String}}

"Declare VAR_DRCAP (prepret.dsc L45-46, v4.9.8), in a model with blocks only: elsewhere it has no column."
function drcap_var!(tm::TimesModel)
    tm.tags.stochastic && throw(UnportedError("prepret.dsc L46, L92-95 (retirement blocks, RCAP_BLK, in a stochastic run)"))
    haskey(tm.vars.families, "VAR_DRCAP") && return tm
    tm.vars.families["VAR_DRCAP"] =
        VarFamily(VariableSpec("VAR_DRCAP", ["R", "ALLYEAR", "LL", "P", "J"], true, "Retirement in blocks (prepret.dsc L45-46)", 94, :integer))
    push!(tm.vars.order, "VAR_DRCAP")
    return tm
end

"""
    drcap_bounds!(bt, tm) -> bt

The upper bounds of VAR_DRCAP, from the bounds of VAR_SCAP as the label DECL leaves them (nothing without
retirement blocks).

GAMS: prepret.dsc L122-128, v4.9.8.
"""
function drcap_bounds!(bt::BoundTable, tm::TimesModel)
    blk = ret_blocks(tm)
    isempty(blk) && return bt
    drcap_var!(tm)
    prc_rcap = gset(tm, "PRC_RCAP")
    pasti, rtforc = gparam(tm, "NCAP_PASTI"), gparam(tm, "RTFORC")
    for (r, v, t, p) in gset(tm, "RTP_CPTYR")
        b = get(blk, (r, v, p), GZERO)
        if (r, p) in prc_rcap                                            # L124-125
            c = iszero(b) ? 0.0 : ((gv(pasti, (r, v, p)) - gv(rtforc, (r, v, t, p))) / b).v
            one = abs(c - min(10.0, round(c, RoundNearestTiesAway))) > 1e-9
            setbound!(bt, tm, "VAR_DRCAP", (r, v, t, p, "1"), :up, one ? GNum(1.0) : GZERO)
        end
        iszero(b) && continue                                            # L127
        up = bounds(bt, tm, "VAR_SCAP", (r, v, t, p))[2]
        setbound!(bt, tm, "VAR_DRCAP", (r, v, t, p, "2"), :up, GNum(min(10.0, floor(up / b.v + 1e-8))))
    end
    return bt
end

"""
    eq_dscret!(tm) -> Int

Generate every EQ_DSCRET row: the retired capacity of a vintage with a block is a whole number of blocks or
all of it. `%R_V_T%` is `R,V,T`, `R,V,SUBT(T)` in a stepped run (`eq_periods`). Returns the number of rows.

GAMS: prepret.dsc L92-95, v4.9.8 (%R_V_T%: maindrv.mod L39-40).
"""
function eq_dscret!(tm::TimesModel)
    blk = ret_blocks(tm)
    isempty(blk) && return 0
    drcap_var!(tm)
    vntrt, modlyear, tx = gset(tm, "VNTRT"), gset(tm, "MODLYEAR"), eq_periods(tm)
    pasti, rtforc = gparam(tm, "NCAP_PASTI"), gparam(tm, "RTFORC")
    n = 0
    for (r, v, t, p) in gset(tm, "RTP_CPTYR")
        ((t,) in tx && (v,) in modlyear && (v, t) in vntrt && haskey(blk, (r, v, p))) || continue
        forc = gv(rtforc, (r, v, t, p))
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        addterm!(lhs, GNum(1.0), tm, "VAR_SCAP", r, v, t, p)
        addconst!(lhs, -forc)
        addterm!(rhs, blk[(r, v, p)], tm, "VAR_DRCAP", r, v, t, p, "2")
        addterm!(rhs, gv(pasti, (r, v, p)) - forc, tm, "VAR_DRCAP", r, v, t, p, "1")
        gconstraint!(tm, "EQ_DSCRET", (r, v, t, p), "E", lhs, rhs) === nothing || (n += 1)
    end
    return n
end

# M1.3 (20b-4): the objective terms of early retirement, included at
# eqobjfix.mod L214 (`$IF DEFINED VNRET $BATINCLUDE prepret.dsc OBJFIX`) in
# EQ_OBJFIX and at eqobsalv.mod L105 (OBSALV) in EQ_OBJSALV.
#
# GAMS: prepret.dsc L134-162, v4.9.7:
#   * Credit retired capacity for the avoided fixed costs                    (L136-147)
#   SUM((OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE),VNTRT(V,T))$RVPRL(R,V,P),
#     SUM((INVSPRED(K_EOH,JOT,LL,K),KTYAGE(LL,T,Y_EOH,AGE))$OPYEAR(LIFE,AGE),
#       -OBJ_DISC(R,Y_EOH,CUR) * (1+RTP_CPX(R,V,P,T)$NCAP_CPX(R,V,P)) * %CAPWD%
#       (OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) +
#        OBJ_FTX(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'2',J,JJ),...)) -
#        OBJ_FSB(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'3',J,JJ),...)))) *
#     VAR_SCAP(R,V,T,P) / OBJ_DIVIV(R,V,P)) +
#   * RESIDS require special handling                                         (L149-156)
#   SUM(RTP_CPTYR(R,PYR_S(V(K)),T,P)$((NOT RVPRL(R,V,P))$PRC_RCAP(R,P)),
#     SUM(PERIODYR(T,Y_EOH), -OBJ_DISC(R,Y_EOH,CUR) *
#       (OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),MULTI(JJ,Y_EOH)-1)) + ... )) *
#     VAR_SCAP(R,V,T,P)) +
#   * Discredit salvage value for retired capacity                            (L160-162)
#   SUM(OBJ_SUMS(R,V,P)$((NOT NCAP_FDR(R,V,P)$RVPRL(R,'0',P))$RVPRL(R,V,P)),
#     OBJSCC(R,V,P,CUR) * OBJ_DCEOH(R,CUR) *
#     (VAR_SCAP(R,V,'0',P)-VAR_NCAP(R,V,P)$T(V)-NCAP_PASTI(R,V,P))) +
#
# OBJ_FOM/FTX/FSB are the OB_* macros (`obmac`), %CAPWD% the OBJ_WD factor of
# eq_objfix! (`wd`). Controlling sets filter as in eqobj.jl (G8): K_EOH,
# MODLYEAR (V), MILESTONYR (T), EACHYEAR (K), Y_EOH. `$` binds before NOT
# (G46): the OBSALV term is left out only where NCAP_FDR(R,V,P) and
# RVPRL(R,'0',P) both hold. RVPRL is read as the SOLVE sees it (after L79's
# '0' records and L129's clean-up), as GAMS evaluates the equations then.
# eqobsalv.mod L26 (`$IF NOT DEFINED VNRET` before the PFT line) changes
# only the salvage sets eqobsalv.mod computes before its equation, which the
# pre-solve dump holds.

"""
    objfix_ret!(lhs, tm, x, r, cur, wd, shaped) -> lhs

The early-retirement terms of EQ_OBJFIX for region `r` and currency `cur`
(nothing unless early retirement is on). `x` is `objective_context(tm)`;
`wd` and `shaped` are eq_objfix!'s %CAPWD% and RTP_SHAPE factors.

The SOW tags (sow_tags.jl): the retired capacity is `%VART%_SCAP(R,V,T,P
%SWS%)` (L145, L155; `at = t`).

`period` (M1.5 change 11) is for EQ_ANNFIX(R,T,CUR), which includes the same
lines with T controlled by the row (eqobjcst.tm L39): the terms of that
period alone. `eq_objann!` (eqobjann.jl) is the only caller that passes it;
without it every period is summed, as before.

GAMS: prepret.dsc L134-156, v4.9.7; eqobjcst.tm L39, v4.9.8.
"""
function objfix_ret!(lhs::JuMP.AffExpr, tm::TimesModel, x, r, cur, wd, shaped; period::Union{Nothing,String}=nothing)
    rc = rcap_ctx(tm)
    rc.on || return lhs
    rvprl = gparam(tm, "RVPRL")
    t_of_v = indexby(rc.vntrt, (1,))
    ktyage_of = get!(() -> indexby(gset(tm, "KTYAGE"), (1, 2)), tm.cache, "KTYAGE/llt")
    opyear = get!(() -> Set(gset(tm, "OPYEAR").keys), tm.cache, "OPYEAR/set")
    # L136-147
    for (k_eoh, _, v, p, jot, life) in get(x.sumiv_of_r, (r,), NO6)
        ((k_eoh,) in x.k_eoh && (v,) in x.v && haskey(rvprl.values, (r, v, p))) || continue
        for (_, t) in get(t_of_v, (v,), NTuple{2,String}[])
            ((t,) in x.t && (period === nothing || t == period)) || continue
            cpx = 1 + gif(gv(x.rtp_cpx, (r, v, p, t)), haskey(x.ncap_cpx, (r, v, p)))
            c = GZERO
            for (_, _, ll, k) in get(x.invspred_of, (k_eoh, jot), NO4)
                (k,) in x.k || continue
                w = wd(r, cur, k_eoh, jot, k)
                for (_, _, y, age) in get(ktyage_of, (ll, t), NO4)
                    ((y,) in x.y_eoh && (life, age) in opyear) || continue
                    c = c + (-gv(x.obj_disc, (r, y, cur))) * cpx * w *
                            (obmac(x.ob_fom, r, k, p, cur) * shaped(r, v, p, "1", age, y) +
                             obmac(x.ob_ftx, r, k, p, cur) * shaped(r, v, p, "2", age, y) -
                             obmac(x.ob_fsb, r, k, p, cur) * shaped(r, v, p, "3", age, y))
                end
            end
            addterm!(lhs, c / gv(x.obj_diviv, (r, v, p)), tm, "VAR_SCAP", r, v, t, p; at=t)   # %VART%_SCAP(R,V,T,P %SWS%) (L145)
        end
    end
    # L149-156: residual vintages without RVPRL.
    pyr_s = gset(tm, "PYR_S")
    periodyr_of_t = get!(() -> indexby(gset(tm, "PERIODYR"), (1,)), tm.cache, "PERIODYR/t")
    function multi(v, p, cls, y)
        s = GZERO
        for (_, _, _, _, _, jj) in get(x.shape_of, (r, v, p, cls), NO6)
            s = s + (gv(x.multi, (jj, y)) - 1)
        end
        return 1 + s
    end
    for (r2, v, t, p) in gset(tm, "RTP_CPTYR")
        (r2 == r && (v,) in pyr_s && (v,) in x.v && (v,) in x.k && (t,) in x.t) || continue
        (period === nothing || t == period) || continue
        ((r, p) in rc.prc_rcap && !haskey(rvprl.values, (r, v, p))) || continue
        c = GZERO
        for (_, y) in get(periodyr_of_t, (t,), NTuple{2,String}[])
            (y,) in x.y_eoh || continue
            c = c + (-gv(x.obj_disc, (r, y, cur))) *
                    (obmac(x.ob_fom, r, v, p, cur) * multi(v, p, "1", y) +
                     obmac(x.ob_ftx, r, v, p, cur) * multi(v, p, "2", y) -
                     obmac(x.ob_fsb, r, v, p, cur) * multi(v, p, "3", y))
        end
        addterm!(lhs, c, tm, "VAR_SCAP", r, v, t, p; at=t)   # %VART%_SCAP(R,V,T,P %SWS%) (L155)
    end
    return lhs
end

"""
    objsalv_ret!(lhs, tm, x, r, cur, dceoh) -> lhs

The early-retirement term of EQ_OBJSALV for region `r` and currency `cur`
(nothing unless early retirement is on).

The SOW tags (sow_tags.jl): `%VAR%_SCAP(R,V,'0',P%SOW%)` is the SOW of the row
and the investment `%VARV%_NCAP(R,V,P%SWS%)` (L162, `at = v`).

GAMS: prepret.dsc L158-162, v4.9.7.
"""
function objsalv_ret!(lhs::JuMP.AffExpr, tm::TimesModel, x, r, cur, dceoh::GNum)
    rcap_ctx(tm).on || return lhs
    rvprl, ncap_fdr = gparam(tm, "RVPRL"), gparam(tm, "NCAP_FDR")
    for (_, v, p) in get(x.sums_of_r, (r,), NTuple{3,String}[])
        ((v,) in x.v && haskey(rvprl.values, (r, v, p))) || continue
        (haskey(ncap_fdr.values, (r, v, p)) && haskey(rvprl.values, (r, "0", p))) && continue
        k = gv(x.objscc, (r, v, p, cur)) * dceoh
        addterm!(lhs, k, tm, "VAR_SCAP", r, v, "0", p)
        (v,) in x.t && addterm!(lhs, -k, tm, "VAR_NCAP", r, v, p; at=v)   # %VARV%_NCAP(R,V,P%SWS%) (L162)
        addconst!(lhs, -(k * gv(x.ncap_pasti, (r, v, p))))
    end
    return lhs
end

# M1.3 (20b-2): %RCAPSUB% and %RCAPSBM%, the retired capacity taken off the
# capacity terms of the equations compiled after eqobj.mod L39 (prepret.dsc
# EQOBJ is included there, before every other equation of eqmain.mod).
#
# GAMS: prepret.dsc L87-88, v4.9.7:
#   $SETGLOBAL RCAPSUB -SUM(VNTRT(V,T),%VART%_SCAP(R,V,T,P%SWS%))$PRC_RCAP(R,P)
#   $SETGLOBAL RCAPSBM -SUM(VNTRT(MODLYEAR,T),%VART%_SCAP(R,MODLYEAR,T,P%SWS%))$PRC_RCAP(R,P)
# Without early retirement both are empty (setglobs.gms L351). Where V (or
# MODLYEAR) is already controlled the SUM is a condition on it (G18), the
# single term -VAR_SCAP(R,V,T,P) for VNTRT(V,T) (`rcapsub!`): eqcpt.mod L26,
# eqcapact.mod L37 and L45, eqpeak.mod L24, and eqcaflac.vda L32 and L57,
# whose SUM over RVP_KMAP(R,V,P,MODLYEAR(K)) controls MODLYEAR together with
# K (docs/discrepancies.md G48: checked on the crafted case
# TIMES_Demo-demo12_refit_afc, where reading MODLYEAR as free doubles the
# coefficients), and eqactups.vda L34-35 (%CAPON% and %MXTMP%, eqactups.jl).
# eqlducs.vda L63 (%CAPON%, eqlducs.jl) likewise. The other users
# (cal_cap.mod, cal_caps.mod, resloadc.vda) are refused with their files.

"Early retirement on (VNRET defined), PRC_RCAP and VNTRT, cached."
function rcap_ctx(tm::TimesModel)
    get!(tm.cache, "RCAPSUB") do
        on = Reference.has_symbol(tm.data.dump, "RP_RTF")
        (; on, prc_rcap=on ? gset(tm, "PRC_RCAP") : gset_opt(tm.data, "PRC_RCAP", 2),
           vntrt=on ? gset(tm, "VNTRT") : gset_opt(tm.data, "VNTRT", 2))
    end
end

"""
    rcapsub!(expr, c, tm, r, v, t, p) -> expr

`c * %RCAPSUB%` with V and T controlled: `-c * VAR_SCAP(r,v,t,p)` when early
retirement is on, PRC_RCAP(r,p) and VNTRT(v,t).

GAMS: prepret.dsc L87 (and L88, %RCAPSBM%, with MODLYEAR controlled), v4.9.7.
"""
function rcapsub!(expr::JuMP.AffExpr, c::GNum, tm::TimesModel, r, v, t, p)
    x = rcap_ctx(tm)
    x.on && (r, p) in x.prc_rcap && (v, t) in x.vntrt && addterm!(expr, -c, tm, "VAR_SCAP", r, v, t, p; at=t)   # %VART%
    return expr
end

# M1.3 (20b-1): the retirement and refit equations of the EQOBJ label,
# generated at the SOLVE (mod_equa.mod L212, `$IF DEFINED VNRET`) from the
# data as it stands then (the pre-solve dump: after the DECL label, L44-84,
# and the EQOBJ label's own clean-up, L121-131).
#
# GAMS: prepret.dsc L89-117, v4.9.7, included from eqobj.mod L39 as
# `$IF DECLARED VNRET $BATINCLUDE prepret.dsc EQOBJ`.
#
#   EQ_CUMRET(R,VNTRT(V,K(T-(1-1$RP_RTF(R,P)))),P)$(RTP_CPTYR(R,V,T,P)$PRC_RCAP(R,P))..
#     SUM(RTP_CPTYR(R,V,K,P), VAR_SCAP(R,V,T,P) - VAR_RCAP(R,V,T,P)) -
#     SUM(RTP_CPTYR(R,V,MODLYEAR(Y(T-1)),P)$VNTRT(V,Y), VAR_SCAP(R,V,Y,P))  =E= 0;
#
#   EQL_SCAP(RTP(R,V(LL),P),IPS)$(((OBJ_SUMS(RTP)+(NOT PRC_VINT(R,P))$T(V))$RVPRL(RTP)$L(IPS)
#                                  OR NCAP_OLIFE(RTP)$IO(IPS))$PRC_RCAP(R,P))..
#     SUM(IO(IPS), SUM((RTP_CPTYR(R,V,TT,P),PRC_TS(R,P,S)), VAR_ACT(R,V,TT,P,S)*FPD(TT))/PRC_CAPACT(R,P)/MAX(1,NCAP_OLIFE(RTP))) +
#     SUM(VNTRT(V,T(LL+RVPRL(RTP))), VAR_SCAP(R,V,T,P))$LIM(IPS)
#     =L= VAR_NCAP(R,V,P)$T(V) + NCAP_PASTI(R,V,P) - VAR_SCAP(R,V,'0',P)$RVPRL(RTP);
#
#   EQL_REFIT(RTP_TT(R,TT,T,PRC),LNX(L))$((BD(L)+VNT(T,TT)$(RP_RTF(R,PRC)=3))$RT_PP(R,T))..
#     SUM((V(TT),P)$((VNT(T,V) OR PRC_REFIT(R,PRC,P)<0)$PRC_REFIT(R,PRC,P)),
#         COEF_CPT(R,V,T,P)*(VAR_NCAP(R,V,P) - SUM(VNTRT(V,T),VAR_SCAP(R,V,T,P))$PRC_RCAP(R,P)))
#     + VAR_RCAP(R,T,TT,PRC)$(RP_RTF(R,PRC)$VNT(T,TT)$BD(L)<3)
#     =E=
#     SUM(VNRET(V,TT,PRC), COEF_CPT(R,V,T,PRC) * (VAR_RCAP(R,V,TT,PRC) -
#         SUM(MODLYEAR(K(TT-1))$VNT(V,K), MIN(INF$MOD(RP_RTF(R,PRC),2), RTFORC(R,V,TT,PRC)-RTFORC(R,V,K,PRC))))) +
#     SUM(K(TT-1)$RTP_TT(R,K,T,PRC), VAR_RCAP(R,T,K,PRC))$(RP_RTF(R,PRC)$BD(L)>0);
#
# Macro expansions: %EQ% -> EQ, %VAR%/%VARV%/%VART%/%VARTT%/%VARM% -> VAR,
# %SOW%/%SWS%/%SWT% -> '' (setglobs.gms L348); %R_V_T% -> R,V,T
# (maindrv.mod L39); %RCAPSUB% in EQL_REFIT is L87's
# `-SUM(VNTRT(V,T),VAR_SCAP(R,V,T,P))$PRC_RCAP(R,P)`; VNRET(V,T,P) is the
# L41 macro RTP_CPTYR(R,VNTRT(V,T),P). Sets: IPS = {IN, N}, LNX = {N, FX}
# (setglobs.gms L154); L is LIM = {LO, FX, UP, N} and BD is BND_TYPE =
# {LO, FX, UP} (initsys.mod L70-73), so EQL_SCAP's N rows are the LIM ones
# and its IN rows the IO ones; EQL_REFIT has FX rows wherever RT_PP holds and
# N rows only for VNT(T,TT) with RP_RTF = 3. Despite its name EQL_REFIT is
# =E=. Leads and lags on milestone aliases (T-1, TT-1) move along the
# milestones (G38); `LL+RVPRL` along ALLYEAR, by RVPRL rounded (G29, G34).
# EPS is true in a `$`-condition (G3) and 0 in a comparison (G12); `$` binds
# before the comparisons (as before `-` and `**`, G13, G38), so
# `RP_RTF$VNT$BD<3` reads `(RP_RTF$VNT$BD) < 3`. `MOD(x,2)` keeps the sign
# of x (G43), so a negative odd RP_RTF gives INF.
#
# EQL_SCAP's IN rows (M1.3 change 48) are the IO ones: with NCAP_OLIFE (the
# operating life, interpolated at L28 and cleared at L129 for the milestone
# vintages of a process that is not vintaged), the cumulative activity of the
# vintage over its operating life, in capacity units, is at most its
# capacity left after the early retirements; `SUM(IO(IPS), ...)` is the
# activity term of the IN rows, and the `$LIM(IPS)` term is the N rows'.
# VAR_ACT(R,V,TT,P,S) is referenced for every RTP_CPTYR(R,V,TT,P) and
# PRC_TS(R,P,S), and its column is created there if no other row has made it.
#
# EQ_DSCRET (L92-95, M1.7 change 2) is `eq_dscret!`, above, generated first
# (mod_equa.mod L212 names it first).

"""
    eq_ret!(tm::TimesModel) -> Int

Generate every EQ_DSCRET, EQ_CUMRET, EQL_SCAP and EQL_REFIT row (mod_equa.mod L212)
from `tm.data`: nothing unless early retirement is on (RP_RTF declared, the
test `untranslated_families` uses for `\$IF DEFINED VNRET`). Returns the
number of rows generated.

The SOW tags (sow_tags.jl): `%EQ%_CUMRET(R,VNTRT(V,K(T-..)),P%SWT%)` (L98) is
made for the SOWs of period T, the period of the retirement, and reads
`%VAR%_SCAP` and `%VAR%_RCAP(R,V,T,P%SOW%)` with `%VARM%_SCAP(R,V,Y,P%SWS%)`
of the period before (L100-101, `at = y`). `%EQ%L_SCAP(RTP(R,V,P),IPS%SOW%)`
(L105) has one row per SOW, with `%VARTT%_ACT(R,V,TT,P,S%SWS%)`,
`%VART%_SCAP(R,V,T,P%SWS%)`, `%VARV%_NCAP(R,V,P%SWS%)` (`at` their period) and
`%VAR%_SCAP(R,V,'0',P%SOW%)` (L107-110).
`%EQ%L_REFIT(RTP_TT(R,TT,T,PRC),LNX(L)%SWT%)` (L113) reads
`%VARV%_NCAP(R,V,P%SWS%)` with V(TT), %RCAPSUB%,
`%VARTT%_RCAP(R,V,TT,PRC%SWS%)` and `%VAR%_RCAP(.. %SOW%)` (L114-117).
`%EQ%_DSCRET` (L92, `eq_dscret!`) is refused under the stochastic tags: there
`%VAR%_DRCAP(R,V,T,P%SOW%,J)` carries the SOW before its last index.

GAMS: prepret.dsc L89-117, v4.9.8 (L107: the divisor MAX(1,NCAP_OLIFE); v4.9.7 divided by NCAP_OLIFE).
"""
function eq_ret!(tm::TimesModel)
    d = tm.data
    Reference.has_symbol(d.dump, "RP_RTF") || return 0
    u = rcap_blk_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    prc_rcap, rp_rtf = gset(tm, "PRC_RCAP"), gparam(tm, "RP_RTF")
    one = GNum(1.0)
    t_set = gset(tm, "MILESTONYR")
    t_list = [k[1] for k in t_set.keys]
    t_prev = Dict(t_list[i] => t_list[i-1] for i in 2:length(t_list))   # T-1 on the milestones (G38)
    allyear = [k[1] for k in gset(tm, "ALLYEAR").keys]
    ord = Dict(y => i for (i, y) in enumerate(allyear))
    rtp_cptyr, vntrt, vnt = gset(tm, "RTP_CPTYR"), gset(tm, "VNTRT"), gset(tm, "VNT")
    modlyear = gset(tm, "MODLYEAR")
    n = eq_dscret!(tm)                                                  # EQ_DSCRET (L92-95)

    # EQ_CUMRET (L98-102)
    for (r, v, t, p) in rtp_cptyr
        ((r, p) in prc_rcap && (t,) in t_set && (v,) in modlyear) || continue   # V: without the pending periods in a step (solve.stp L115)
        k = haskey(rp_rtf.values, (r, p)) ? t : get(t_prev, t, nothing)  # K(T-(1-1$RP_RTF))
        (k !== nothing && (v, k) in vntrt) || continue
        for sow in sw_rows(tm, t)   # %SWT% (L98): SW_T(T,SOW), T the period of K(T-..)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            if (r, v, k, p) in rtp_cptyr
                addterm!(lhs, one, tm, "VAR_SCAP", r, v, t, p)
                addterm!(lhs, -one, tm, "VAR_RCAP", r, v, t, p)
            end
            y = get(t_prev, t, nothing)                                     # Y(T-1)
            y !== nothing && (y,) in modlyear && (r, v, y, p) in rtp_cptyr && (v, y) in vntrt &&
                addterm!(lhs, -one, tm, "VAR_SCAP", r, v, y, p; at=y)   # %VARM%_SCAP(R,V,Y,P%SWS%), MODLYEAR(Y(T-1)) (L101)
            gconstraint!(tm, eqtag(tm, "EQ_CUMRET"), swt(tm, (r, v, k, p), t), "E", lhs, JuMP.AffExpr(0.0)) === nothing || (n += 1)
        end
    end

    # EQL_SCAP (L105-111): per RTP, the IN row (IO) then the N row (LIM), IPS = {IN, N}
    rvprl, obj_sums, prc_vint = gparam(tm, "RVPRL"), gset(tm, "OBJ_SUMS"), gset(tm, "PRC_VINT")
    ncap_pasti = gparam(tm, "NCAP_PASTI")
    ncap_olife = gparam(tm, "NCAP_OLIFE")                               # after L28 and L129
    fpd, prc_capact = gparam(tm, "FPD"), gparam(tm, "PRC_CAPACT")
    ts_of_rp = indexby(gset(tm, "PRC_TS"), (1, 2))
    cpt_of_rvp = indexby(rtp_cptyr, (1, 2, 4))                          # (r,v,p) -> RTP_CPTYR(r,v,TT,p)
    for (r, v, p) in gset(tm, "RTP")
        ((r, p) in prc_rcap && (v,) in modlyear) || continue            # RTP(R,V(LL),P): V as solve.stp L115 leaves it
        if haskey(ncap_olife.values, (r, v, p))                          # NCAP_OLIFE(RTP)$IO(IPS): the IN row
            for sow in sow_rows(tm)   # %SOW% (L105)
                set_sow!(tm, sow)
                lhs = JuMP.AffExpr(0.0)
                div = gv(prc_capact, (r, p)) * gmax(GNum(1.0), gv(ncap_olife, (r, v, p)))   # v4.9.8: /MAX(1,NCAP_OLIFE(RTP))
                for (_, _, tt, _) in get(cpt_of_rvp, (r, v, p), NTuple{4,String}[]), (_, _, s) in get(ts_of_rp, (r, p), NTuple{3,String}[])
                    addterm!(lhs, gv(fpd, (tt,)) / div, tm, "VAR_ACT", r, v, tt, p, s; at=tt)   # %VARTT%_ACT(R,V,TT,P,S%SWS%)*FPD(TT)/PRC_CAPACT/MAX(1,NCAP_OLIFE) (L107)
                end
                rhs = JuMP.AffExpr(0.0)
                (v,) in t_set && addterm!(rhs, one, tm, "VAR_NCAP", r, v, p; at=v)   # %VARV%_NCAP(R,V,P%SWS%) (L110)
                addconst!(rhs, gv(ncap_pasti, (r, v, p)))
                haskey(rvprl.values, (r, v, p)) && addterm!(rhs, -one, tm, "VAR_SCAP", r, v, "0", p)
                gconstraint!(tm, eqtag(tm, "EQL_SCAP"), sowkey(tm, (r, v, p, "IN")), "L", lhs, rhs) === nothing || (n += 1)
            end
        end
        haskey(rvprl.values, (r, v, p)) || continue                      # $RVPRL(RTP)$L(IPS): the N row
        ((r, v, p) in obj_sums || (!((r, p) in prc_vint) && (v,) in t_set)) || continue
        for sow in sow_rows(tm)   # %SOW% (L105)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            i = ord[v] + glead(gv(rvprl, (r, v, p)).v)                     # T(LL+RVPRL(RTP))
            if 1 <= i <= length(allyear)
                tl = allyear[i]
                (tl,) in t_set && (v, tl) in vntrt && addterm!(lhs, one, tm, "VAR_SCAP", r, v, tl, p; at=tl)   # %VART%_SCAP(R,V,T,P%SWS%) (L108)
            end
            rhs = JuMP.AffExpr(0.0)
            (v,) in t_set && addterm!(rhs, one, tm, "VAR_NCAP", r, v, p; at=v)   # %VARV%_NCAP(R,V,P%SWS%) (L110)
            addconst!(rhs, gv(ncap_pasti, (r, v, p)))
            addterm!(rhs, -one, tm, "VAR_SCAP", r, v, "0", p)
            gconstraint!(tm, eqtag(tm, "EQL_SCAP"), sowkey(tm, (r, v, p, "N")), "L", lhs, rhs) === nothing || (n += 1)
        end
    end

    # EQL_REFIT (L113-117)
    rt_pp, coef_cpt, rtforc = gset(tm, "RT_PP"), gparam(tm, "COEF_CPT"), gparam(tm, "RTFORC")
    rtp_tt, prc_refit = gset(tm, "RTP_TT"), gparam(tm, "PRC_REFIT")
    refit_of = indexby(prc_refit, (1, 2))                               # (r,prc) -> PRC_REFIT(r,prc,p)
    vret_of = Dict{NTuple{3,String},Vector{String}}()                   # (r,tt,prc) -> V with VNRET(V,TT,PRC)
    for (r, v, t, p) in rtp_cptyr
        (v, t) in vntrt && push!(get!(vret_of, (r, t, p), String[]), v)
    end
    for (r, tt, t, prc) in rtp_tt, l in ("N", "FX")                    # RTP_TT(R,TT,T,PRC), LNX(L)
        (r, t) in rt_pp || continue
        rtf = gv(rp_rtf, (r, prc))
        bdl = l == "FX"                                                 # BD(L)
        vtt = (t, tt) in vnt                                            # VNT(T,TT)
        (bdl || (vtt && rtf.v == 3)) || continue
        for sow in sw_rows(tm, t)   # %SWT% (L113)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            for (_, _, p) in get(refit_of, (r, prc), NTuple{3,String}[])
                (tt,) in modlyear || break                                  # SUM((V(TT),P)...): V as solve.stp L115 leaves it
                (vtt || gv(prc_refit, (r, prc, p)).v < 0) || continue
                c = gv(coef_cpt, (r, tt, t, p))
                addterm!(lhs, c, tm, "VAR_NCAP", r, tt, p; at=tt)   # %VARV%_NCAP(R,V,P%SWS%), V(TT) (L114)
                (r, p) in prc_rcap && (tt, t) in vntrt && addterm!(lhs, -c, tm, "VAR_SCAP", r, tt, t, p; at=t)   # %RCAPSUB%: %VART%_SCAP(R,V,T,P%SWS%)
            end
            ((vtt && bdl) ? rtf.v : 0.0) < 3 && addterm!(lhs, one, tm, "VAR_RCAP", r, t, tt, prc)
            rhs = JuMP.AffExpr(0.0)
            k = get(t_prev, tt, nothing)                                    # K(TT-1)
            odd = rtf.v != 0 && rem(rtf.v, 2) != 0                          # MOD(RP_RTF,2) (G43)
            for v in get(vret_of, (r, tt, prc), String[])
                (v,) in modlyear || continue                                # SUM(VNRET(V,TT,PRC),...): V as solve.stp L115 leaves it
                c = gv(coef_cpt, (r, v, t, prc))
                addterm!(rhs, c, tm, "VAR_RCAP", r, v, tt, prc; at=tt)   # %VARTT%_RCAP(R,V,TT,PRC%SWS%) (L116)
                if k !== nothing && (k,) in modlyear && (v, k) in vnt
                    m = gmin(odd ? GNum(Inf) : GZERO, gv(rtforc, (r, v, tt, prc)) - gv(rtforc, (r, v, k, prc)))
                    addconst!(rhs, -(c * m))
                end
            end
            if (bdl ? rtf.v : 0.0) > 0 && k !== nothing && (r, k, t, prc) in rtp_tt
                addterm!(rhs, one, tm, "VAR_RCAP", r, t, k, prc)
            end
            gconstraint!(tm, eqtag(tm, "EQL_REFIT"), swt(tm, (r, tt, t, prc, l), t), "E", lhs, rhs) === nothing || (n += 1)
        end
    end
    return n
end

"""
    prepret_decl!(tm) -> tm

The data statements of prepret.dsc DECL (mod_vars.mod L94), the start of the
coef -> pre-solve step when early retirement is on (VNRET declared): the
refit maps and types, the forced 2a/2b objective type of retiring vintages
and the synchronised refits:

    PRC_RCAP(PRC_RCAP(RP)) = PRC_CAP(RP);                                                  (L48)
    LOOP(PRC_RCAP(R,PRC), F=0; MY_F=0; CNT=EPS;                                            (L49-55)
     LOOP(P\$PRC_REFIT(R,PRC,P),Z=PRC_REFIT(R,PRC,P); CNT\$CNT=CNT+1;
      IF(ABS(Z)>2, F=F+1); IF(MOD(Z,2)=0,MY_F\$(ABS(Z)-4)=3);
      IF(Z<0,RTP_TT(R,T,TT,PRC)\$COEF_CPT(R,T,TT,P)=YES; ELSE RTP_TT(R,T,T,PRC)\$RTP(R,T,P)=YES; CNT=0;));
     IF(CNT,Z=(-1+2\$(F=CNT))*MAX(1,MY_F); ELSE Z=-2);
     IF(NOT MAPVAL(CNT),RP_RTF(R,PRC) = Z);
     IF(F,RCAP_BND(RTP(R,T,PRC),'UP')\$(NOT SUM(P\$PRC_REFIT(R,PRC,P),RTP(R,T,P)\$(ABS(PRC_REFIT(R,PRC,P))>2)))=EPS));
    VNTRT(VNT(V,T))\$(NOT SAMEAS(V,T)) = YES;                                              (L59)
    RVPRL(RTP(R,V,P))\$PRC_RCAP(R,P)=MAX(0,SMAX(VNRET(V,T,P),YEARVAL(T))-YEARVAL(V));      (L60)
    RVP(RTP) \$= RVPRL(RTP);                                                               (L61)
    NCAP_ILED(RVP) = NCAP_ILED(RVP)+EPS;                                                   (L62)
    OPTION TRACKP < RCAP_OCAP; RP_RTF(TRACKP)\$(NOT RP_RTF(TRACKP)) = EPS;                 (L64-65)
    VN2T(VNTRT(LL,T(YEAR))) = ORD(YEAR)-ORD(LL);                                           (L66)
    RCAP_BND(R,T,P,BDNEQ) \$= RCAP_BND(R,T,P,'FX');                                        (L67)
    PRC_YMAX(PRC_RCAP(RP)) = MIN(0,SUM(P\$PRC_REFIT(RP,P),MAX(EPS,3-ABS(PRC_REFIT(RP,P))))); (L78)
    RVPRL(R,'0',P) \$= PRC_YMAX(R,P);                                                       (L79)
    OPTION CLEAR=TRACKP,CLEAR=PASTSUM,CLEAR=RVP;                                            (L81)

VNRET(V,T,P) is RTP_CPTYR(R,VNTRT(V,T),P) (the macro of L41). CNT starts at
EPS, which counts as true in `\$CNT` and `IF(CNT, ...)` and as 0 in `F=CNT`;
MAPVAL(CNT) is nonzero only for EPS, so a process without refits keeps its
RP_RTF. MOD takes the sign of its first argument (G43). The bounds of the
label (L68-77, L80) are `ret_bounds!`.

With %POWERFLO% YES, mod_vars.mod L95 follows: powerflo.vda DECL
(`powerflo_decl!`, M1.3 change 27b).

GAMS: prepret.dsc L44-81 (mod_vars.mod L94), powerflo.vda L194-226 (L95), v4.9.7.
"""
function prepret_decl!(tm::TimesModel)
    _prepret_decl!(tm)                                                              # mod_vars.mod L94
    uppercase(strip(gswitch(tm, "POWERFLO", ""), ['\'', '"'])) == "YES" && powerflo_decl!(tm)   # L95
    abs_on(tm) && mod_vars_abs!(tm)                                                 # maindrv.mod L78: mod_vars.abs (src/ext/abs, M1.7 change 7)
    return tm
end

function _prepret_decl!(tm::TimesModel)
    Reference.has_symbol(tm.data.dump, "RP_RTF") || return tm                      # $IF DECLARED VNRET
    d = tm.data
    yax = YearAxis(tm)
    T = gset(tm, "MILESTONYR")
    rtp = gset(tm, "RTP")
    prc_cap, rp = gset(tm, "PRC_CAP"), gset(tm, "RP")
    # L49: PRC_RCAP(PRC_RCAP(RP)) = PRC_CAP(RP): the statement's domain is PRC_RCAP within RP, so a record
    #   outside RP (a process not in the region) keeps its PRC_RCAP
    prc_rcap = filter(k -> !(k in rp) || k in prc_cap, gmembers(tm, "PRC_RCAP", 2))
    gput!(tm, "PRC_RCAP", prc_rcap)
    refit = gparam_opt(d, "PRC_REFIT", 3)
    refit_of = indexby(refit, (1, 2))                                              # (r,prc) -> PRC_REFIT(r,prc,p)
    coef_cpt = gparam(tm, "COEF_CPT")
    cpt_of_rp = indexby(coef_cpt, (1, 4))                                          # (r,p) -> COEF_CPT(r,v,t,p)
    rtp_tt = gmembers(tm, "RTP_TT", 4)
    rp_rtf = gvalues(tm, "RP_RTF", 2)
    rcap_bnd = gvalues(tm, "RCAP_BND", 4)
    rtp_of_rp = indexby(rtp, (1, 3))                                               # (r,p) -> RTP(r,t,p)
    no3, no4 = NTuple{3,String}[], NTuple{4,String}[]
    istrue(x::GNum) = x.v != 0 || x.eps
    prc_rcap_sorted = collect(prc_rcap); gams_sort!(prc_rcap_sorted, d)
    for (r, prc) in prc_rcap_sorted                                                # L49-55
        f, my_f, cnt = 0.0, 0.0, GEPS
        for (_, _, p) in get(refit_of, (r, prc), no3)
            z = gv(refit, (r, prc, p)).v
            istrue(cnt) && (cnt = cnt + GNum(1.0))
            abs(z) > 2 && (f += 1)
            (rem(z, 2) == 0 && abs(z) - 4 != 0) && (my_f = 3.0)
            if z < 0
                for (_, t, tt, _) in get(cpt_of_rp, (r, p), no4)
                    ((t,) in T && (tt,) in T) && push!(rtp_tt, (r, t, tt, prc))
                end
            else
                for (_, t, _) in get(rtp_of_rp, (r, p), no3)
                    (t,) in T && push!(rtp_tt, (r, t, t, prc))
                end
                cnt = GZERO
            end
        end
        z = istrue(cnt) ? (-1 + (f == cnt.v ? 2 : 0)) * max(1.0, my_f) : -2.0
        cnt.eps || gassign!(rp_rtf, (r, prc), GNum(z))
        if f != 0
            for (_, t, _) in get(rtp_of_rp, (r, prc), no3)
                (t,) in T || continue
                any(k -> (r, t, k[3]) in rtp && abs(gv(refit, k).v) > 2, get(refit_of, (r, prc), no3)) && continue
                gassign!(rcap_bnd, (r, t, prc, "UP"), GEPS)
            end
        end
    end
    gput!(tm, "RTP_TT", rtp_tt)
    blk = gparam_opt(d, "RCAP_BLK", 3)                                              # MAPVAL(RCAP_BLK) of L70 and L72 (`ret_bounds!`)
    tm.cache["RCAP_BLK_MAPVAL"] = Set{NTuple{3,String}}(k for k in blk.keys if gv(blk, k).eps)
    vntrt = gmembers(tm, "VNTRT", 2)                                               # L59
    foreach(k -> k[1] != k[2] && push!(vntrt, k), gset(tm, "VNT"))
    gput!(tm, "VNTRT", vntrt)
    rvprl = gvalues(tm, "RVPRL", 3)                                                # L60
    smax = Dict{NTuple{3,String},Float64}()
    for (r, v, t, p) in gset(tm, "RTP_CPTYR")
        (v, t) in vntrt || continue
        smax[(r, v, p)] = max(get(smax, (r, v, p), -Inf), yax.yearval[t])
    end
    for (r, v, p) in rtp
        (r, p) in prc_rcap || continue
        gassign!(rvprl, (r, v, p), GNum(max(0.0, get(smax, (r, v, p), -Inf) - yax.yearval[v])))
    end
    rvp = [k for k in keys(rvprl) if k in rtp]                                     # L61: RVP(RTP) $= RVPRL(RTP)
    iled = gvalues(tm, "NCAP_ILED", 3)                                             # L62
    foreach(k -> gassign!(iled, k, gv(iled, k) + GEPS), rvp)
    gput!(tm, "NCAP_ILED", iled)
    for k in unique((k[1], k[3]) for k in gparam_opt(d, "RCAP_OCAP", 4).keys)      # L64-65: TRACKP(R,P) < RCAP_OCAP(R,V,P,C)
        haskey(rp_rtf, k) || gassign!(rp_rtf, k, GEPS)
    end
    gput!(tm, "RP_RTF", rp_rtf)
    vn2t = gvalues(tm, "VN2T", 2)                                                  # L66
    for (ll, t) in vntrt
        (t,) in T && gassign!(vn2t, (ll, t), GNum(Float64(yax.pos[t] - yax.pos[ll])))
    end
    gput!(tm, "VN2T", vn2t)
    for k in [k for k in keys(rcap_bnd) if k[4] == "FX"]                           # L67
        x = gv(rcap_bnd, k)
        for bd in ("LO", "UP")
            gassign!(rcap_bnd, (k[1], k[2], k[3], bd), x)
        end
    end
    gput!(tm, "RCAP_BND", rcap_bnd)
    ymax = gvalues(tm, "PRC_YMAX", 2)                                              # L78
    for (r, p) in prc_rcap
        s = GZERO
        for k in get(refit_of, (r, p), no3)
            s = s + gmax(GEPS, GNum(3 - abs(gv(refit, k).v)))
        end
        gassign!(ymax, (r, p), gmin(GZERO, s))
    end
    gput!(tm, "PRC_YMAX", ymax)
    for (r, p) in collect(keys(ymax))                                              # L79: RVPRL(R,'0',P) $= PRC_YMAX(R,P)
        gassign!(rvprl, (r, "0", p), gv(ymax, (r, p)))
    end
    gput!(tm, "RVPRL", rvprl)
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())                                   # L81
    gput!(tm, "PASTSUM", Dict{NTuple{3,String},Float64}())
    gput!(tm, "RVP", Set{NTuple{3,String}}())
    delete!(tm.cache, "RCAPSUB")
    return tm
end

"""
    prepret_decl_symbols(tm) -> Vector{String}

The sets and parameters prepret_decl! settles (prepret.dsc L44-81) that nothing later in the
coef -> pre-solve step changes. RVPRL, NCAP_OLIFE, RCAP_OCAP, RCAP_BLK and COEF_CAP are not among
them: prepret.dsc EQOBJ (L120-131, `prepret_eqobj!`) changes them in the next step, so the probe
checks them after `eqobjinv_prep!` (`prepret_eqobj_symbols`). RVPRL loses its PYR_S records of
processes with PRC_RESID(R,'0',P) there (L129), which the DECL step still has.
"""
prepret_decl_symbols(tm) = Reference.has_symbol(tm.data.dump, "RP_RTF") ?
    ["PRC_RCAP", "RTP_TT", "RP_RTF", "RCAP_BND", "VNTRT", "NCAP_ILED", "VN2T", "TRACKP", "RVP", "PASTSUM"] : String[]

"The sets and parameters prepret.dsc EQOBJ settles (L120-131, `prepret_eqobj!`, in `eqobjinv_prep!`)."
prepret_eqobj_symbols(tm) = Reference.has_symbol(tm.data.dump, "RP_RTF") ?
    ["RVPRL", "RCAP_BLK", "NCAP_OLIFE", "RCAP_OCAP", "COEF_CAP"] : String[]

"""
    prepret_eqobj!(tm) -> tm

The data statements of prepret.dsc EQOBJ (eqobj.mod L39, before
eqobjinv.mod), when early retirement is on:

    OPTION CLEAR=RCAP_BLK;                                    (L120, unless %MIP%: `solmip`)
    RCAP_BLK(RTP)\$(RCAP_BLK(RTP) LE 0) = 0;                  (L122)
    RVPRL(R,PYR_S,P)\$PRC_RESID(R,'0',P)=NO; NCAP_OLIFE(R,T,P)\$(NOT PRC_VINT(R,P))=NO;   (L129)
    RCAP_OCAP(RTP,C)\$(NOT RVPRL(RTP)) = 0;                   (L130)
    OPTION CLEAR=COEF_CAP;                                    (L131)

The rest of the integer-retirement block (L124-127) fills COEF_CAP, cleared again at L131, and sets
the bounds of VAR_DRCAP (`drcap_bounds!`).

GAMS: prepret.dsc L119-131, v4.9.8.
"""
function prepret_eqobj!(tm::TimesModel)
    Reference.has_symbol(tm.data.dump, "RP_RTF") || return tm
    d = tm.data
    rtp = gset(tm, "RTP")
    blk = solmip(tm) ? gvalues(tm, "RCAP_BLK", 3) : Dict{NTuple{3,String},Float64}()   # L120
    filter!(((k, x),) -> !(k in rtp && GNum(x).v <= 0), blk)                               # L122
    gput!(tm, "RCAP_BLK", blk)
    pyr_s, resid = gset(tm, "PYR_S"), gparam_opt(d, "PRC_RESID", 3)
    rvprl = gvalues(tm, "RVPRL", 3)
    filter!(((k, _),) -> !((k[2],) in pyr_s && haskey(resid, (k[1], "0", k[3]))), rvprl)
    gput!(tm, "RVPRL", rvprl)
    vint, T = gset(tm, "PRC_VINT"), gset(tm, "MILESTONYR")
    olife = gvalues(tm, "NCAP_OLIFE", 3)
    filter!(((k, _),) -> !((k[2],) in T && !((k[1], k[3]) in vint)), olife)
    gput!(tm, "NCAP_OLIFE", olife)
    ocap = gvalues(tm, "RCAP_OCAP", 4)
    filter!(((k, _),) -> !((k[1], k[2], k[3]) in rtp && !haskey(rvprl, (k[1], k[2], k[3]))), ocap)
    gput!(tm, "RCAP_OCAP", ocap)
    gput!(tm, "COEF_CAP", Dict{NTuple{4,String},Float64}())
    return tm
end
