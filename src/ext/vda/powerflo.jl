# M1.3 (27a): powerflo.vda, the grid extension of the VDA code (%POWERFLO% YES,
# set by init_ext.vda L134-135 when PRC_REACT is defined or GR_PTDF or GG_KGF
# has data): its PREP block (prep_ext.vda L37) and its main block
# (pp_prelv.vda L114).
#
# GAMS (v4.9.8): powerflo.vda L190-204 (PREP), L11-188 (main block).
#
# The gas grids (GG_KGF data) are in gasgrids.jl: gasgrids.vda, and `gasgrids_unported`, which names what is refused.
# Their GG_* parameters are interpolated here (PREP L198-203).
#
# M1.3 (57): the PTDF formulation (GR_PTDF data): main block L44-45, L61-64,
# L70, L85, L97-98, L172-181; DECL L228-248; EQ_GR_PTDFLO, EQ_GR_VIRTCAP,
# EQ_GR_VIRTBND (L263-288). Its discrete path (%DSC% and %SOLMIP% YES) is refused.

"The powerflo.vda paths this model would take that are not translated."
function powerflo_unported(tm)
    out = String[]
    append!(out, gasgrids_unported(tm))      # gas grids (M1.3 change 61; with pressure points M1.7 change 3)
    return out
end

"""
    powerflo_prep!(st) -> st

powerflo.vda PREP (prep_ext.vda L37): PRC_REACT, GR_PTDF, GR_DEMFR, GR_ENDFR
and GR_GENFR interpolated over the milestones by fillparm.gms (option test
`GE 0`, no condition), GR_XBND by filparam.gms from the data years. The
interpolation scratch carries on in `st` (`InterpState`).

GAMS: powerflo.vda L190-204, v4.9.8.
"""
function powerflo_prep!(st)
    tm = st.tm
    u = powerflo_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    one = k -> true
    ge0 = (x, k) -> x >= 0                                                   # 'GE 0'
    # L191: $IF NOT DEFINED PRC_REACT $CLEAR PRC_REACT   (compile time: nothing to do)
    fillparm!(st, "PRC_REACT", "R", "P", pd(",'0','0','0','0','0'"), T, one, ge0)            # L192
    fillparm!(st, "GR_PTDF", "R", "P,C,REG,COM", pd(",'0','0'"), T, one, ge0)                 # L193
    fillparm!(st, "GR_DEMFR", "R", "C,S", pd(",'0','0','0','0'"), T, one, ge0)                # L194
    fillparm!(st, "GR_ENDFR", "R", "C,COM", pd(",'0','0','0','0'"), T, one, ge0)              # L195
    fillparm!(st, "GR_GENFR", "R", "C,ITEM", pd(",'0','0','0','0'"), T, one, ge0)             # L196
    # L197: $BATINCLUDE filparam GR_XBND 'R,' '' ",'0','0','0','0','0'" DATAYEAR T
    filparam!(st, "GR_XBND", "R,", "", pd(",'0','0','0','0','0'"), [y for y in st.ax.years if y in st.datayear], T)
    # L198: $IFE CARD(GG_KGF)=0 $EXIT   (the compile-time count: none under STAGES YES, init_ext.vda L133)
    gasgrid_on(tm) || return st
    rtp = gset(tm, "RTP").members
    onrtp = k -> (k[1], k[2], k[3]) in rtp                                   # 'RTP(R,T,P)'
    fillparm!(st, "GG_GAMMA", "R", "P,C", pd(",'0','0','0','0'"), T, onrtp, ge0)              # L199
    fillparm!(st, "GG_KGF", "R", "P,C", pd(",'0','0','0','0'"), T, onrtp, ge0)                # L200
    fillparm!(st, "GG_KLP", "R", "P,C", pd(",'0','0','0','0'"), T, onrtp, ge0)                # L201
    fillparm!(st, "GG_PP", "R", "P,C,BD,J", pd(",'0','0'"), T, onrtp, ge0)                    # L202
    fillparm!(st, "GG_PRBD", "R", "C,L", pd(",'0','0','0','0'"), T, one, ge0)                 # L203
    return st
end

"""
    ptdf_mip(tm) -> Bool

Whether the PTDF formulation would take its discrete-capacity path: with
%DSC% and %SOLMIP% both YES, powerflo.vda L164-169 define GR_DUNIT and
GR_DNCAP from NCAP_DISC and PRC_DSCNCAP (a MIP), which is not translated.
"""
ptdf_mip(tm) = hasdata(tm, "GR_PTDF", 6) &&
               uppercase(gswitch(tm, "DSC", "")) == "YES" && uppercase(gswitch(tm, "SOLMIP", "")) == "YES"

"""
    powerflo_main_unported(tm) -> Vector{String}

The powerflo.vda main-block paths this model would take that are not
translated: the PTDF formulation's discrete-capacity path (`ptdf_mip`),
besides the gas grids. Total demand fractions given as data (GR_DEMFR: L41,
the levelization of L107 and L131) are translated since M1.3 change 65. The allocation of generation and
sectoral demand to grid nodes (GR_ENDFR, GR_GENFR, GR_GENMAP, GR_GENLEV:
L41-48, L109-162) is translated (M1.3 change 27a-2), and so is the PTDF
formulation (GR_PTDF: L44-45, L61-64, L70, L85, L97-98, L172-181; change 57).
"""
function powerflo_main_unported(tm)
    out = powerflo_unported(tm)
    ptdf_mip(tm) && push!(out, "powerflo.vda L164-169, L181 (GR_PTDF with %DSC% and %SOLMIP% YES: discrete candidate lines)")
    return out
end

"""
    powerflo_model_unported(tm) -> Vector{String}

The powerflo.vda paths of the model (DECL and the equations) this model would take that are not
translated: the gas grids, and the PTDF formulation's discrete-capacity path (`ptdf_mip`: the
macros GR_DUNIT, GR_DNCAP and VAR_PTDNCAP, L164-169, L228-230). The allocation of supply and demand
to grid nodes (EQ_GR_GENALL, EQ_GR_DEMALL and the IREAUX terms of the balance and peak rows) is
translated since M1.3 change 27b-2, and the PTDF formulation (the candidate lines of L232-248,
EQ_GR_PTDFLO, EQ_GR_VIRTCAP, EQ_GR_VIRTBND) since change 57. GR_DEMFR is not tested here: at
this stage it holds the fractions the main block computed from the sectoral ones (L133-162)
or levelled from input data (L107, L131), which the equations read.
"""
function powerflo_model_unported(tm)
    out = powerflo_unported(tm)
    ptdf_mip(tm) && push!(out, "powerflo.vda L228-230, L232-248, L282-288 (GR_PTDF with %DSC% and %SOLMIP% YES: discrete candidate lines)")
    foreach(w -> w in out || push!(out, w), gasgrids_model_unported(tm))   # two-way gas pipelines
    return out
end

"""
    ptdf_sync!(ptdf, r, c, reg, com, p, tset)

powerflo.vda L61-64, for a line P from node C of region R to node COM of
region REG (GR_TOP(R,C,REG,COM,P)), unless R and REG are the same and so are
C and COM (`IF(NOT SAMEAS(C,COM)\$F, ...)`: `\$` binds before NOT, G46; F is 0
for a line between regions): in each period T, where the COM end has a PTDF
for a node, the C end gets the larger of the two in absolute value, with the
sign of `GR_PTDF(C) - SIGN(GR_PTDF(COM))`; then the COM end's PTDF become
the opposite of the C end's, for every node:

    GR_PTDF(R,T,P,C,ALL_R,COM2)\$GR_PTDF(REG,T,P,COM,ALL_R,COM2) =
      MAX(ABS(GR_PTDF(R,T,P,C,ALL_R,COM2)),ABS(GR_PTDF(REG,T,P,COM,ALL_R,COM2)))*
      SIGN(2*SIGN(GR_PTDF(R,T,P,C,ALL_R,COM2)-SIGN(GR_PTDF(REG,T,P,COM,ALL_R,COM2))));
    GR_PTDF(REG,T,P,COM,ALL_R,COM2) = -GR_PTDF(R,T,P,C,ALL_R,COM2)

GAMS: powerflo.vda L61-64, v4.9.8.
"""
function ptdf_sync!(ptdf, r, c, reg, com, p, tset)
    for t in tset
        ends2 = [(k[5], k[6]) for k in keys(ptdf) if k[1] == reg && k[2] == t && k[3] == p && k[4] == com]
        for (ar, c3) in ends2                                            # L62-63 (independent entries)
            a, b = get(ptdf, (r, t, p, c, ar, c3), 0.0), ptdf[(reg, t, p, com, ar, c3)]
            x = max(abs(a), abs(b)) * sign(2 * sign(a - sign(b)))
            x == 0 ? delete!(ptdf, (r, t, p, c, ar, c3)) : (ptdf[(r, t, p, c, ar, c3)] = x)
        end
        foreach(ac -> delete!(ptdf, (reg, t, p, com, ac...)), ends2)    # L64, for every node: first clear
        for k in [k for k in keys(ptdf) if k[1] == r && k[2] == t && k[3] == p && k[4] == c]
            x = -ptdf[k]
            x == 0 || (ptdf[(reg, t, p, com, k[5], k[6])] = x)
        end
    end
    return ptdf
end

"""
    ptdf_complete!(tm, ptdf, rp_grid, rp_prc, algmap, tset) -> (trackc, dfunc)

powerflo.vda L172-181, the PTDF branch of the main block (`IF(DFUNC, ...)`,
GR_PTDF has data): GR_PTDF cleared at the importing end of lines between
regions (RP_PRC, L173), below the tolerance %PDTOL% 1E-5 (L174), and rounded
to multiples of 2^-32 in regions without GR_ALGMAP(R,'NRG','NRG') (L175);
every PTDF line of RP_GRID is a candidate line GR_CANDID in every period
(L178), and a line with past investments (NCAP_PASTI) gets NCAP_BND UP of at
most EPS (L180). Returns TRACKC (`OPTION TRACKC < GR_PTDF`, which L185 reads)
and DFUNC, set to %TMP%: 0, as %DSC%%SOLMIP% is not YESYES (refused,
`powerflo_main_unported`).

GAMS: powerflo.vda L172-181, v4.9.8.
"""
function ptdf_complete!(tm, ptdf, rp_grid, rp_prc, algmap, tset)
    # L172: OPTION GR_ARC <= GR_TOP (GR_ARC already holds GR_TOP's arcs, L66), CLEAR=GR_CANDID
    candid = Set{NTuple{3,String}}()
    # L173: GR_PTDF(R,T,P,C,ALL_R,COM)$RP_PRC(R,P)=0
    filter!(((k, _),) -> !(k[2] in tset && (k[1], k[3]) in rp_prc), ptdf)
    # L174: GR_PTDF(R,T,P,C,ALL_R,COM)$((ABS(GR_PTDF(R,T,P,C,ALL_R,COM))<%PDTOL%)$GR_PTDF(R,T,P,C,ALL_R,COM)) = 0
    filter!(((k, x),) -> !(k[2] in tset && abs(x) < 1e-5), ptdf)
    # L175: GR_PTDF(...)$((NOT GR_ALGMAP(R,'NRG','NRG'))$GR_PTDF(...)) = ROUND(GR_PTDF(...)/POWER(2,-32))*POWER(2,-32)
    for (k, x) in collect(ptdf)
        (k[2] in tset && x != 0 && !((k[1], "NRG", "NRG") in algmap)) || continue
        y = round(x / 2.0^-32, RoundNearestTiesAway) * 2.0^-32
        y == 0 ? delete!(ptdf, k) : (ptdf[k] = y)
    end
    # L176: OPTION TRACKP < GR_PTDF, PRC_YMAX < NCAP_PASTI, TRACKC < GR_PTDF (C from the right: position 6)
    trackp = Set((k[1], k[3]) for k in keys(ptdf))
    ymax = Set((k[1], k[3]) for k in keys(gvalues(tm, "NCAP_PASTI", 3)))
    trackc = Set{NTuple{2,String}}((k[1], k[6]) for k in keys(ptdf))
    # L178: GR_CANDID(R,T,P)$(RP_GRID(R,P)$TRACKP(R,P)) = YES
    foreach(((r, p),) -> (r, p) in trackp && foreach(t -> push!(candid, (r, t, p)), tset), rp_grid)
    # L180: NCAP_BND(GR_CANDID(R,T,P),'UP')$PRC_YMAX(R,P) = MAX(EPS,NCAP_BND(R,T,P,'UP'))   (a stored 0 is EPS)
    nbnd = gvalues(tm, "NCAP_BND", 4)
    for (r, t, p) in candid
        (r, p) in ymax && (nbnd[(r, t, p, "UP")] = max(0.0, get(nbnd, (r, t, p, "UP"), 0.0)))
    end
    gput!(tm, "NCAP_BND", nbnd)
    gput!(tm, "GR_CANDID", candid)
    # L181: DFUNC = %TMP% (0); OPTION CLEAR=PRC_YMAX (already empty, L148), CLEAR=TRACKP
    return trackc, 0.0
end

"""
    powerflo_main!(tm) -> tm

powerflo.vda's main block (pp_prelv.vda L114), the DC power-flow grid in the
phase-angle formulation: the electricity nodes (NRGELC), the grid lines
GR_TOP among them from TOP_IRE with their default direction (GR_FLOW), the
line reactances synchronised between regions, the admittance GR_ADMIT
(1/PRC_REACT) and the susceptance matrix GR_SUS, the disjoint grids
(GR_GID, GR_GRID), the timeslice-level checks that drop nodes, RC_GRID, the
grid maps GR_GMAPC and GR_ENDC, the allocation of generation and sectoral
demand to the grid nodes (GR_ENDFR, GR_GENFR, GR_GENMAP, GR_GENLEV
normalised; GR_ALLMAP, GR_ALGMAP, GR_DEMMAP, GR_PRCMAP, GR_GENP, GR_GNALL,
GR_DEMFR from the sectoral fractions: change 27a-2; GR_DEMFR given as data,
levelled to the commodity timeslices: change 65), the reference nodes
GR_ADO, and COM_LIM FX on the grid nodes. Loops run in GAMS order; the scratch (F, Z, CNT, DFUNC,
MY_F, DONE) is left as GAMS leaves it.

With GR_PTDF data (the PTDF formulation, M1.3 change 57), RP_PRC and DFUNC
come from GR_PTDF (L44-45), the PTDF of a line within a region are made
opposite at its two ends (L61-64, `ptdf_sync!`), the lines at PTDF nodes lose
their reactance (L70), the reactance nodes are the grid nodes without PTDF
(L85), RP_GRID holds the lines of the PTDF grids (L97-98) and the PTDF branch
L172-181 runs (`ptdf_complete!`).

GAMS: powerflo.vda L11-188, v4.9.8.
"""
function powerflo_main!(tm)
    u = powerflo_main_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    d = tm.data
    S(n, k) = gset_opt(d, n, k).members
    Sk(n, k) = gset_opt(d, n, k).keys
    sorted(x) = gams_sort!(collect(x), d)
    regs = [k[1] for k in Sk("REG", 1)]
    reg = Set(regs)
    T = [k[1] for k in Sk("MILESTONYR", 1)]
    tset = Set(T)
    # L38: NRGELC(RC(R,C))$COM_TMAP(R,'NRG',C) $= NRG_TMAP(R,'ELC',C)
    nrgelc = gmembers(tm, "NRGELC", 2)
    tnrg = Set((k[1], k[3]) for k in Sk("COM_TMAP", 3) if k[2] == "NRG")
    telc = Set((k[1], k[3]) for k in Sk("NRG_TMAP", 3) if k[2] == "ELC")
    foreach(k -> (k[1] in reg && k in tnrg && k in telc) && push!(nrgelc, k), Sk("RC", 2))
    gput!(tm, "NRGELC", nrgelc)
    # L39-40: TRACKP(R,P) $= SUM(RPC_IRE(R,P,C,IE)$NRGELC(R,C),1); PRC_REACT(R,LL,P)$(NOT TRACKP(R,P)) = 0
    trackp = gmembers(tm, "TRACKP", 2)
    rpc_ire = Sk("RPC_IRE", 4)
    foreach(k -> (k[1] in reg && (k[1], k[3]) in nrgelc) && push!(trackp, (k[1], k[2])), rpc_ire)
    react = gvalues(tm, "PRC_REACT", 3)
    filter!(((k, _),) -> !(k[1] in reg && !((k[1], k[3]) in trackp)), react)
    # L41: OPTION TRACKC <= GR_DEMFR, GR_GID <= GR_ENDFR, which project GR_DEMFR(R,ALLYEAR,C,S) and
    #   GR_ENDFR(R,ALLYEAR,C,CG) on R and C (positions 1 and 3, from the left; an EPS record counts;
    #   only nonzero matters until L70 resets GR_GID)
    gid_add = Set{NTuple{2,String}}((k[1], k[3]) for k in keys(gvalues(tm, "GR_ENDFR", 4)))
    # L42: GR_GID(TRACKC)=1 (TRACKC from GR_DEMFR); OPTION TRACKC < GG_PRBD (R,YEAR,C,LIM: positions 1 and 3); GR_GID(TRACKC)=1
    foreach(k -> push!(gid_add, (k[1], k[3])), keys(gvalues(tm, "GR_DEMFR", 4)))
    foreach(k -> push!(gid_add, (k[1], k[3])), keys(gparam_opt(d, "GG_PRBD", 4).values))
    # L43: LOOP((R,LL,C,ITEM)$GR_GENFR(R,LL,C,ITEM),GR_GID(R,C)=1)
    foreach(k -> push!(gid_add, (k[1], k[3])), keys(gvalues(tm, "GR_GENFR", 4)))
    # L44-45: OPTION CLEAR=TRACKC, TRACKP < PRC_REACT, RP_PRC < GR_PTDF; DFUNC=CARD(RP_PRC); TRACKP(RP_PRC)=YES
    trackp = Set{NTuple{2,String}}((k[1], k[3]) for k in keys(react))
    ptdf = gvalues(tm, "GR_PTDF", 6)                                     # GR_PTDF(R,YEAR,P,C,ALL_R,C)
    rp_prc = Set{NTuple{2,String}}((k[1], k[3]) for k in keys(ptdf))
    dfunc = Float64(length(rp_prc))
    union!(trackp, rp_prc)
    # L46: TRACKC(R,C) $= SUM(NRG_GMAP(R,NRG_GRID,C),1)
    grids = S("NRG_GRID", 1)
    trackc = Set{NTuple{2,String}}((k[1], k[3]) for k in Sk("NRG_GMAP", 3) if k[1] in reg && (k[2],) in grids)
    # L48: LOOP(RPC_IRE(R,P,C,IE)$GR_GID(R,C),TRACKP(R,P)=YES): IRE between the add-on nodes of L41-43
    foreach(k -> (k[1] in reg && (k[1], k[3]) in gid_add) && push!(trackp, (k[1], k[2])), rpc_ire)
    # L49-50: GR_TOP from TOP_IRE between nodes of TRACKC, the line in TRACKP at the exporting or importing end
    gr_top = gmembers(tm, "GR_TOP", 5)
    for (r, c, r2, c2, p) in Sk("TOP_IRE", 5)
        ((r, c) in trackc && (r2, c2) in trackc) || continue
        ((r, p) in trackp || (r2, p) in trackp) && push!(gr_top, (r, c, r2, c2, p))
    end
    # L51: LOOP(GR_TOP(R,C,REG,COM,P),GR_FLOW(R,P,C)=GR_FLOW(R,P,C)*2+1; GR_FLOW(REG,P,COM)=GR_FLOW(REG,P,COM)*2-1)
    flow = gvalues(tm, "GR_FLOW", 3)
    setf!(k, x) = iszero(x) ? delete!(flow, k) : (flow[k] = x)
    for (r, c, r2, c2, p) in sorted(gr_top)
        setf!((r, p, c), get(flow, (r, p, c), 0.0) * 2 + 1)
        setf!((r2, p, c2), get(flow, (r2, p, c2), 0.0) * 2 - 1)
    end
    gput!(tm, "GR_FLOW", flow)
    # L52: OPTION CLEAR=TRACKP, CLEAR=RP_PRC, RP_GRID < GR_FLOW
    empty!(trackp); empty!(rp_prc)
    rp_grid = Set{NTuple{2,String}}((k[1], k[2]) for k in keys(flow))
    # L53-54: GR_TOP(R,C,REG,COM,P)$(GR_FLOW(R,P,C) < 0) = NO; GR_TOP(R,C,R,C,P) = NO
    filter!(k -> !(get(flow, (k[1], k[5], k[2]), 0.0) < 0) && !(k[1] == k[3] && k[2] == k[4]), gr_top)
    # L55: LOOP(GR_TOP(R,C,R,COM,P)$SUM(RPC_IRE(RPC_PG(R,P,C),IE),RPC_PG(R,P,COM)),PRC_MAP(R,'DISTR',P)=YES)
    rpc_pg = S("RPC_PG", 3)
    ire_rpc = Set((k[1], k[2], k[3]) for k in rpc_ire)
    prc_map = gmembers(tm, "PRC_MAP", 3)
    for (r, c, r2, c2, p) in gr_top
        (r == r2 && (r, p, c) in rpc_pg && (r, p, c) in ire_rpc && (r, p, c2) in rpc_pg) && push!(prc_map, (r, "DISTR", p))
    end
    gput!(tm, "PRC_MAP", prc_map)
    # L57-64: lines between regions: RP_PRC, RTP_VARA only where both ends have it, the larger reactance at both
    #   ends; then the PTDF of the line's two end nodes made opposite
    vara = gmembers(tm, "RTP_VARA", 3)
    rtp = S("RTP", 3)
    F = nothing
    for (r, c, r2, c2, p) in sorted(gr_top)
        F = 1.0
        if r != r2
            push!(rp_prc, (r2, p))
            F = 0.0
            for t in T
                ((r, t, p) in rtp && !((r2, t, p) in vara)) && delete!(vara, (r, t, p))
                x = max(get(react, (r, t, p), 0.0), get(react, (r2, t, p), 0.0))
                x == 0 ? delete!(react, (r, t, p)) : (react[(r, t, p)] = x)
            end
        end
        # L61: IF(NOT SAMEAS(C,COM)$F, ...): `$` binds before NOT (G46), so all but a line within a region
        #   between nodes of one commodity
        (c == c2 && F != 0) || ptdf_sync!(ptdf, r, c, r2, c2, p, tset)
    end
    gput!(tm, "RTP_VARA", vara)
    # L65: PRC_REACT(R,T,P)$((PRC_REACT(R,T,P) LE 0)$PRC_REACT(R,T,P)) = 0
    filter!(((k, x),) -> !(k[2] in tset && x <= 0), react)
    gput!(tm, "PRC_REACT", react)
    # L66-67: GR_ARC from GR_TOP; OPTION TRACKC < GR_FLOW
    gr_arc = Set{NTuple{4,String}}((k[1], k[2], k[3], k[4]) for k in gr_top)
    trackc = Set{NTuple{2,String}}((k[1], k[3]) for k in keys(flow))
    # L70: OPTION GR_GID <= GR_PTDF (R and C from the left: positions 1 and 4, the PTDF nodes);
    #   LOOP(RPC_IRE(R,P,C,IE)$GR_GID(R,C),PRC_REACT(R,T,P) = 0): no reactance on a line at a PTDF node
    ptdf_nodes = Set{NTuple{2,String}}((k[1], k[4]) for k in keys(ptdf))
    noreact = Set((k[1], k[2]) for k in rpc_ire if (k[1], k[3]) in ptdf_nodes)
    filter!(((k, _),) -> !(k[2] in tset && (k[1], k[3]) in noreact), react)
    gput!(tm, "PRC_REACT", react)
    # L71: GR_ADMIT(R,T,C,REG,COM)$GR_ARC = SUM(GR_TOP$(PRC_REACT$RTP_VARA),1/PRC_REACT)
    admit = gvalues(tm, "GR_ADMIT", 5)
    for (r, c, r2, c2) in gr_arc, t in T
        x = 0.0
        for k in gr_top
            (k[1] == r && k[2] == c && k[3] == r2 && k[4] == c2) || continue
            y = get(react, (r, t, k[5]), 0.0)
            (y != 0 && (r, t, k[5]) in vara) && (x += 1 / y)
        end
        x == 0 ? delete!(admit, (r, t, c, r2, c2)) : (admit[(r, t, c, r2, c2)] = x)
    end
    gput!(tm, "GR_ADMIT", admit)
    # L72: OPTION RREG <= GR_ARC
    rreg = Set{NTuple{2,String}}((k[1], k[3]) for k in gr_arc)
    gput!(tm, "RREG", rreg)
    # L75-81: the disjoint grids: an ID per connected set of nodes, the first EPS
    gid = Dict{NTuple{2,String},GNum}()
    gget(k) = get(gid, k, GZERO)
    cnt = GEPS
    Z, my_f, done = nothing, nothing, nothing
    for (r, c, r2, c2) in sorted(gr_arc)
        f, z = gget((r, c)), gget((r2, c2))
        F, Z = f, z
        if iszero(f + z)
            gid[(r, c)] = cnt; gid[(r2, c2)] = cnt; cnt = cnt + GNum(1.0)
        elseif iszero(f)
            gid[(r, c)] = z
        elseif iszero(z)
            gid[(r2, c2)] = f
        elseif f.v != z.v
            # L80-81: MY_F=MIN(F,Z); DONE=MAX(F,Z); IF(CNT=DONE+1,CNT=DONE); GR_GID(..)$(..=DONE) = MY_F.
            # GAMS MIN keeps EPS (G21): the first grid's ID is EPS, so a grid merged into it gets
            # EPS, not an exact 0 that a later arc would read as "no grid yet" (NOT F).
            my_f, done = gmin(f, z), gmax(f, z)
            cnt.v == done.v + 1 && (cnt = done)
            for k in trackc
                gget(k).v == done.v && (gid[k] = my_f)
            end
        end
    end
    # L83: LOOP(SAMEAS('1',J),GR_GRID(J+GR_GID(R,C),TRACKC(R,C)) = YES)
    js = [k[1] for k in Sk("J", 1)]
    gr_grid = gmembers(tm, "GR_GRID", 3)
    for (r, c) in trackc
        i = 1 + glead(gget((r, c)).v)
        1 <= i <= length(js) && push!(gr_grid, (js[i], r, c))
    end
    gput!(tm, "GR_GRID", gr_grid)
    # L85: OPTION GR_GID <= GR_PTDF; GR_GID(TRACKC) = NOT GR_GID(TRACKC): the reactance nodes of the grids, and any
    #   PTDF node outside them, are 1
    gid = Dict{NTuple{2,String},GNum}(k => GNum(1.0) for k in symdiff(ptdf_nodes, trackc))
    # L88: TRACKPC(RP_GRID(R,P),C)$GR_FLOW(R,P,C) $= GR_GID(R,C)
    trackpc = gmembers(tm, "TRACKPC", 3)
    foreach(k -> ((k[1], k[2]) in rp_grid && haskey(gid, (k[1], k[3]))) && push!(trackpc, k), keys(flow))
    # L89-94: LOOP((R,TSL('DAYNITE')), ...): nodes dropped where processes or linked regions are not at DAYNITE alike
    if ("DAYNITE",) in S("TSLVL", 1)
        ptsl, ctsl = S("PRC_TSL", 3), S("COM_TSL", 3)
        tsg = Dict{String,Set{String}}()
        foreach(k -> k[2] == "DAYNITE" && push!(get!(() -> Set{String}(), tsg, k[1]), k[3]), Sk("TS_GROUP", 3))
        drop!(rr) = filter!(k -> !(k[1] == rr && k in nrgelc && haskey(gid, k)), trackc)
        for r in regs
            # (NOT PRC_TSL(R,P,TSL)$COM_TSL(R,C,TSL)): `$` binds tighter than NOT (G46)
            z = any(k -> k[1] == r && !((r, k[2], "DAYNITE") in ptsl && (r, k[3], "DAYNITE") in ctsl), trackpc) ? 1.0 : 0.0
            for (ra, r2) in sorted(rreg)
                ra == r || continue
                isempty(symdiff(get(tsg, r, Set{String}()), get(tsg, r2, Set{String}()))) || (drop!(r2); z = 1.0)
            end
            z == 1 && drop!(r)
            Z = GNum(z)
        end
    end
    # L95: RC_GRID(RTC(R,T,C))$TRACKC(R,C) = YES
    rc_grid = gmembers(tm, "RC_GRID", 3)
    foreach(k -> (k[2] in tset && (k[1], k[3]) in trackc) && push!(rc_grid, k), Sk("RTC", 3))
    gput!(tm, "RC_GRID", rc_grid)
    # L97-98: OPTION TRACKPC <= GR_PTDF (R, P and C from the left: positions 1, 3 and 4); TRACKPC(R,P,C)$GR_GID(R,C) = NO;
    #   OPTION RP_GRID < TRACKPC, CLEAR=TRACKPC, CLEAR=TRACKP: RP_GRID holds the lines of the PTDF grids
    rp_grid = Set{NTuple{2,String}}((k[1], k[3]) for k in keys(ptdf) if !haskey(gid, (k[1], k[4])))
    empty!(trackpc); empty!(trackp)
    # L101: option gr_sus < gr_admit: the same domains twice, filled from the right (G52), so the transpose
    sus = Dict{NTuple{5,String},Float64}((k[4], k[2], k[5], k[1], k[3]) => x for (k, x) in admit)
    # L102: gr_sus(rc_grid,rc) $= gr_admit(rc_grid,rc)*(-1)   (the two index groups run independently)
    rc = Sk("RC", 2)
    rcset = Set(rc)
    for (r, t, c) in rc_grid, (r2, c2) in rc
        x = get(admit, (r, t, c, r2, c2), 0.0)
        x == 0 || (sus[(r, t, c, r2, c2)] = -x)
    end
    # L103: gr_sus(rc_grid(r,t,c),r,c) = -sum(trackc(rc),gr_sus(rc_grid,rc))
    for (r, t, c) in sorted(rc_grid)
        x = -sum((get(sus, (r, t, c, k[1], k[2]), 0.0) for k in trackc if k in rcset); init=0.0)
        x == 0 ? delete!(sus, (r, t, c, r, c)) : (sus[(r, t, c, r, c)] = x)
    end
    gput!(tm, "GR_SUS", sus)
    # L107: $BATINCLUDE pp_lvlfc.mod GR_DEMFR C COM_TS '' ",'0','0','0','0'" ALL_TS T RTC(R,T,C): the demand
    #   fractions given as data levelled to the commodity timeslices of their node, at the milestone years (%7 = T),
    #   for the RTC rows (%8); %9-%12 empty, so no weighting and no record off the targets is removed
    comts_of = indexby(gset(tm, "COM_TS"), (1, 2))
    rtc_set = gset(tm, "RTC").members
    uncd7, ts_array = pp_lvlfc!(tm, TsTree(tm), "GR_DEMFR", 4; sp=4, years=tset, keyok=k -> true,
                                targets=k -> [x[3] for x in get(comts_of, (k[1], k[3]), NTuple{3,String}[])],
                                qual=k -> (k[1], k[2], k[3]) in rtc_set)
    gput!(tm, "UNCD7", uncd7)
    ts_array === nothing || gput!(tm, "TS_ARRAY", Dict{Tuple{String},Float64}((s,) => v for (s, v) in ts_array))
    # --- L109-162: the allocation of generation and sectoral demand to the grid nodes (M1.3 change 27a-2) ------
    # A parameter value is read as GAMS does (absent 0, a stored 0 EPS) and stored back with set!.
    val(p, k) = (x = get(p, k, nothing); x === nothing ? GZERO : x == 0.0 ? GEPS : GNum(x))
    set!(p, k, x::GNum) = iszero(x) ? delete!(p, k) : (p[k] = x.v)
    comset = S("COM", 1)
    iscom(c) = (c,) in comset
    gridl = [g for (g,) in sorted(grids)]
    # L109: GR_GMAPC(NRG_GMAP(R,NRG_GRID,C)) $= TRACKC(R,C)
    gmapc = gmembers(tm, "GR_GMAPC", 3)
    foreach(k -> ((k[2],) in grids && (k[1], k[3]) in trackc) && push!(gmapc, k), Sk("NRG_GMAP", 3))
    gput!(tm, "GR_GMAPC", gmapc)
    nodes_of = Dict{NTuple{2,String},Vector{String}}()                  # (R,NRG_GRID) -> its nodes C, GAMS order
    foreach(k -> push!(get!(() -> String[], nodes_of, (k[1], k[2])), k[3]), sorted(gmapc))
    nodes(r, g) = get(nodes_of, (r, g), String[])
    # L110: GR_ENDFR(R,T,COM,C)$TRACKC(R,C) = 0
    endfr = gvalues(tm, "GR_ENDFR", 4)
    filter!(((k, _),) -> !(k[2] in tset && (k[1], k[4]) in trackc), endfr)
    # L111: GR_GENFR(R,LL--ORD(LL),C,ITEM)$GR_GENFR(R,LL,C,ITEM)=1: LL--ORD(LL) is ALLYEAR's last label, '0' (G31)
    genfr = gvalues(tm, "GR_GENFR", 4)
    lastll = Sk("ALLYEAR", 1)[end][1]
    foreach(k -> (genfr[(k[1], lastll, k[3], k[4])] = 1.0), collect(keys(genfr)))
    # L112: LOOP((RC(R,C),RP(R,P))$GR_GENFR(R,'0',C,P),TRACKP(RP)=YES)   (TRACKP empty since L98)
    rp = S("RP", 2)
    foreach(k -> (k[2] == "0" && (k[1], k[3]) in rcset && (k[1], k[4]) in rp) && push!(trackp, (k[1], k[4])), keys(genfr))
    # L113: GR_GENMAP(TRACKP(R,P),P)$(NOT SUM(PRC$GR_GENMAP(R,PRC,P),1))=YES
    genmap = gvalues(tm, "GR_GENMAP", 3)
    typed = Set((k[1], k[3]) for k in keys(genmap))
    foreach(k -> (k in typed) || (genmap[(k[1], k[2], k[2])] = 1.0), trackp)
    # L114: OPTION GR_GENP < GR_GENMAP (R,P), GR_DEMMAP < GR_ENDFR: GR_DEMMAP(R,CG,C) from GR_ENDFR(R,ALLYEAR,C,CG),
    #   matched from the right (G52): CG from position 4, C from position 3
    genp = Set{NTuple{2,String}}((k[1], k[2]) for k in keys(genmap))
    demmap = Set{NTuple{3,String}}((k[1], k[4], k[3]) for k in keys(endfr))
    # L115: LOOP((GR_DEMMAP(R,COM,C),GR_GMAPC(R,NRG_GRID,C)),GR_ENDC(R,NRG_GRID,COM)=YES)
    endc = gmembers(tm, "GR_ENDC", 3)
    for (r, com, c) in demmap, g in gridl
        (iscom(com) && (r, g, c) in gmapc) && push!(endc, (r, g, com))
    end
    # L116-117: GR_GENLEV(TRACKC) = 0; GR_GENLEV(R,C)$GR_GENLEV(R,C) = ROUND(GR_GENLEV(R,C))   (half away from zero)
    genlev = gvalues(tm, "GR_GENLEV", 2)
    filter!(((k, _),) -> !(k in trackc), genlev)
    for (k, x) in collect(genlev)
        x == 0 && continue                                               # EPS stays EPS
        y = round(x, RoundNearestTiesAway)
        y == 0 ? delete!(genlev, k) : (genlev[k] = y)
    end
    # L118: TRACKPC(RPC(GR_GENP(R,P),C))$GR_GENLEV(R,C)=YES   (TRACKPC empty since L98)
    trackpc = Set{NTuple{3,String}}(k for k in Sk("RPC", 3) if (k[1], k[2]) in genp && haskey(genlev, (k[1], k[3])))
    # L119-120: GR_PRCMAP(TRACKPC(R,P,C),ITEM)$(TOP(R,P,C,'OUT')$GR_GENMAP(R,P,ITEM))=YES, and the same for RP_IRE
    items_of = Dict{NTuple{2,String},Vector{String}}()
    foreach(k -> push!(get!(() -> String[], items_of, (k[1], k[2])), k[3]), keys(genmap))
    top_out = Set((k[1], k[2], k[3]) for k in Sk("TOP", 4) if k[4] == "OUT")
    rp_ire = S("RP_IRE", 2)
    prcmap = gmembers(tm, "GR_PRCMAP", 4)
    for (r, p, c) in trackpc
        ((r, p, c) in top_out || (r, p) in rp_ire) || continue
        foreach(it -> push!(prcmap, (r, p, c, it)), get(items_of, (r, p), String[]))
    end
    # L121: OPTION GR_CMAP < GR_PRCMAP (R,C,ITEM), CLEAR=GR_DEMMAP, CLEAR=RXX
    cmap_of = Dict{String,Set{NTuple{2,String}}}()                     # R -> (COM,ITEM) of GR_CMAP
    foreach(k -> push!(get!(() -> Set{NTuple{2,String}}(), cmap_of, k[1]), (k[3], k[4])), prcmap)
    empty!(demmap)
    rxx = Set{NTuple{3,String}}()
    # L122: LOOP((GR_GMAPC(R,NRG_GRID,C),GR_CMAP(R,COM,ITEM))$GR_GENFR(R,'0',C,ITEM),RXX(R,NRG_GRID,COM)=YES)
    for (r, g, c) in gmapc, (com, it) in get(cmap_of, r, Set{NTuple{2,String}}())
        (iscom(com) && haskey(genfr, (r, "0", c, it))) && push!(rxx, (r, g, com))
    end
    # L123: LOOP(RXX(R,NRG_GRID,COM),GR_ALLMAP(R,C,COM)$GR_GMAPC(R,NRG_GRID,C)=YES)
    allmap = gmembers(tm, "GR_ALLMAP", 3)
    foreach(((r, g, com),) -> foreach(c -> push!(allmap, (r, c, com)), nodes(r, g)), rxx)
    # L124: GR_ALLMAP(TRACKC(R,COM),C)$(PROD(COM1$GR_ALLMAP(R,COM1,C),0)$GR_GENLEV(R,C)) $= SUM(GR_ALLMAP(R,COM,COM2),1):
    #   a generation commodity C that no node maps yet goes to every node COM that maps some; one parallel assignment
    mapped = Set((k[1], k[3]) for k in allmap if iscom(k[2]))           # PROD(...) is 0
    mapping = Set((k[1], k[2]) for k in allmap if iscom(k[3]))          # SUM(...) is nonzero
    for (r, com) in trackc, (r2, c) in keys(genlev)
        (r2 == r && iscom(c) && (r, com) in mapping && !((r, c) in mapped)) && push!(allmap, (r, com, c))
    end
    # L125: LOOP(NRG_GRID,GR_ALLMAP(R,C,COM)$((NOT GR_GMAPC(R,NRG_GRID,C))$NRG_GMAP(R,NRG_GRID,COM)) = NO)
    nrg_gmap = S("NRG_GMAP", 3)
    filter!(k -> !any(g -> (k[1], g, k[3]) in nrg_gmap && !((k[1], g, k[2]) in gmapc), gridl), allmap)
    # L127-128: GR_ALGMAP(R,'NRG',C) where GR_GENLEV(R,C) = 1, GR_ALGMAP(R,C,C) where it is 2
    algmap = gmembers(tm, "GR_ALGMAP", 3)
    for (k, x) in genlev
        x == 1 && push!(algmap, (k[1], "NRG", k[2]))
        x == 2 && push!(algmap, (k[1], k[2], k[2]))
    end
    # L129: GR_ALGMAP(R,COM_TYPE(CG),CG)$(SUM(TRACKC(R,C),1)>1) $= SUM(GR_ALGMAP(R,CG,C),1)   (parallel)
    nnodes = Dict{String,Int}()
    foreach(k -> (nnodes[k[1]] = get(nnodes, k[1], 0) + 1), trackc)
    comtype = S("COM_TYPE", 1)
    add = [(r, cg, cg) for (r, cg, c) in algmap if (cg,) in comtype && iscom(c) && get(nnodes, r, 0) > 1]
    union!(algmap, add)
    # L130: GR_DEMMAP(GR_ALLMAP(R,C,COM))$(GR_GENLEV(R,COM) < 3) = YES
    foreach(k -> (iscom(k[2]) && val(genlev, (k[1], k[3])).v < 3) && push!(demmap, k), allmap)
    # L131: IF(CARD(GR_DEMFR),GR_DEMFR(RTCS_VARC(RC_GRID(R,T,C),S)) = GR_DEMFR(R,T,C,S)+EPS): every node's
    #   commodity timeslices of a model year get a record, EPS where it had none (CARD counts EPS records)
    demfr = gvalues(tm, "GR_DEMFR", 4)
    varc_of = indexby(gset(tm, "RTCS_VARC"), (1, 2, 3))
    if !isempty(demfr)
        for k3 in rc_grid, k in get(varc_of, k3, NTuple{4,String}[])
            set!(demfr, k, val(demfr, k) + GEPS)
        end
    end
    # L132: GR_ENDC(R,NRG_GRID,'DEM')$SUM(GR_ENDC(R,NRG_GRID,C),1) = YES
    foreach(k -> iscom(k[3]) && push!(endc, (k[1], k[2], "DEM")), collect(endc))
    # L134-138: LOOP((R,NRG_GRID)$GR_ENDC(R,NRG_GRID,'DEM'), ...): demand fractions from the sectoral ones
    rcg_sorted = sorted(rc_grid)
    rtc_sorted = sorted(Sk("RTC", 3))
    for r in regs, g in gridl
        (r, g, "DEM") in endc || continue
        sect = [c for (r2, g2, c) in sorted(endc) if r2 == r && g2 == g && iscom(c)]
        # L135: GR_DEMFR(RTCS_VARC(RC_GRID(R,T,COM),S)) = SUM(GR_ENDC(R,NRG_GRID,C),MIN(0.33,GR_ENDFR(R,T,COM,C)))
        for (r2, t, com) in rcg_sorted
            r2 == r || continue
            x = sum((gmin(GNum(0.33), val(endfr, (r, t, com, c))) for c in sect); init=GZERO)
            foreach(k -> set!(demfr, k, x), get(varc_of, (r, t, com), NTuple{4,String}[]))
        end
        # L136: GR_UNITS(RTC(R,T,C))$GR_ENDC(R,NRG_GRID,C) = SUM(RC_GRID(R,T,COM),GR_ENDFR(R,T,COM,C))+1-1
        units = Dict{NTuple{3,String},Float64}()
        for (r2, t, c) in rtc_sorted
            (r2 == r && (r, g, c) in endc) || continue
            x = sum((val(endfr, (r, t, com, c)) for (r3, t2, com) in rcg_sorted if r3 == r && t2 == t); init=GZERO)
            set!(units, (r, t, c), x + GNum(1.0) - GNum(1.0))
        end
        # L137: GR_ENDFR(RC_GRID(R,T,COM),C)$(GR_ENDC(R,NRG_GRID,C)$GR_UNITS(R,T,C)) = GR_ENDFR(R,T,COM,C)/GR_UNITS(R,T,C)
        for (r2, t, com) in rcg_sorted, c in sect
            (r2 == r && haskey(units, (r, t, c))) || continue
            set!(endfr, (r, t, com, c), val(endfr, (r, t, com, c)) / val(units, (r, t, c)))
        end
        # L138: OPTION CLEAR=GR_UNITS
    end
    # L139: LOOP(GR_ALLMAP(R,COM,C),GR_ENDC(R,NRG_GRID,C)$((GR_GENLEV(R,C)>2)$GR_GMAPC(R,NRG_GRID,COM)$GR_GENLEV(R,C)) = YES)
    for (r, com, c) in allmap, g in gridl
        (iscom(com) && haskey(genlev, (r, c)) && genlev[(r, c)] > 2 && (r, g, com) in gmapc) && push!(endc, (r, g, c))
    end
    # L140: GR_ENDC(R,NRG_GRID,'NRG')$(NOT GR_ENDC(R,NRG_GRID,'DEM')) = SUM(GR_GMAPC(R,NRG_GRID,C),1)
    for r in regs, g in gridl
        (r, g, "DEM") in endc && continue
        isempty(nodes(r, g)) ? delete!(endc, (r, g, "NRG")) : push!(endc, (r, g, "NRG"))
    end
    gput!(tm, "GR_ENDC", endc)
    # L142: PRC_YMAX(GR_GENP(R,P)) = SUM(ITEM$GR_GENMAP(R,P,ITEM),GR_GENMAP(R,P,ITEM))+1-1
    ymax = Dict{NTuple{2,String},GNum}()
    for k in sorted(keys(genmap))
        ymax[(k[1], k[2])] = get(ymax, (k[1], k[2]), GZERO) + val(genmap, k)
    end
    foreach(k -> (ymax[k] = ymax[k] + GNum(1.0) - GNum(1.0)), collect(keys(ymax)))
    # L143: GR_GENMAP(GR_GENP(R,P),ITEM)$(PRC_YMAX(R,P)$GR_GENMAP(R,P,ITEM)) = GR_GENMAP(R,P,ITEM)/PRC_YMAX(R,P)
    for k in collect(keys(genmap))
        y = get(ymax, (k[1], k[2]), GZERO)
        iszero(y) || set!(genmap, k, val(genmap, k) / y)
    end
    # L145: LOOP(RC_GRID(R,T,C),GR_UNITS(R,T,ITEM)$GR_GENFR(R,T,C,ITEM)=1)
    genfr_of = Dict{NTuple{3,String},Vector{String}}()                 # (R,T,C) -> ITEM of GR_GENFR
    foreach(k -> push!(get!(() -> String[], genfr_of, (k[1], k[2], k[3])), k[4]), sorted(keys(genfr)))
    units = Dict{NTuple{3,String},Float64}()
    for (r, t, c) in rc_grid, it in get(genfr_of, (r, t, c), String[])
        units[(r, t, it)] = 1.0
    end
    # L146: GR_UNITS(R,T,ITEM)$GR_UNITS(R,T,ITEM) = SUM(TRACKC(R,C),GR_GENFR(R,T,C,ITEM))+1-1
    trackc_sorted = sorted(trackc)
    for (r, t, it) in collect(keys(units))
        x = sum((val(genfr, (r, t, c, it)) for (r2, c) in trackc_sorted if r2 == r); init=GZERO)
        set!(units, (r, t, it), x + GNum(1.0) - GNum(1.0))
    end
    # L147: GR_GENFR(RC_GRID(R,T,C),ITEM)$GR_UNITS(R,T,ITEM) = GR_GENFR(R,T,C,ITEM)/GR_UNITS(R,T,ITEM)
    for (r, t, c) in rc_grid, it in get(genfr_of, (r, t, c), String[])
        haskey(units, (r, t, it)) && set!(genfr, (r, t, c, it), val(genfr, (r, t, c, it)) / val(units, (r, t, it)))
    end
    # L148: OPTION CLEAR=GR_CMAP,CLEAR=PRC_YMAX,CLEAR=GR_UNITS
    gput!(tm, "PRC_YMAX", Dict{NTuple{2,String},Float64}())
    # L150-154: per NRG_GRID, the demand fractions of its nodes normalised to 1 (EPS where a node has none)
    for g in gridl
        # L151: LOOP(RC_GRID(R,T,C)$GR_GMAPC(R,NRG_GRID,C),GR_UNITS(R,T,S)$GR_DEMFR(R,T,C,S)=1)
        units = Dict{NTuple{3,String},Float64}()
        for k in keys(demfr)
            ((k[1], k[2], k[3]) in rc_grid && (k[1], g, k[3]) in gmapc) && (units[(k[1], k[2], k[4])] = 1.0)
        end
        # L152: GR_UNITS(R,T,S)$GR_UNITS(R,T,S) = SUM(GR_GMAPC(R,NRG_GRID,C),GR_DEMFR(R,T,C,S))+1-1
        for (r, t, s) in collect(keys(units))
            x = sum((val(demfr, (r, t, c, s)) for c in nodes(r, g)); init=GZERO)
            set!(units, (r, t, s), x + GNum(1.0) - GNum(1.0))
        end
        # L153: GR_DEMFR(RC_GRID(R,T,C),S)$(GR_GMAPC(R,NRG_GRID,C)$GR_UNITS(R,T,S)) = GR_DEMFR(R,T,C,S)/GR_UNITS(R,T,S)+EPS
        s_of = Dict{NTuple{2,String},Vector{String}}()
        foreach(k -> push!(get!(() -> String[], s_of, (k[1], k[2])), k[3]), keys(units))
        for (r, t, c) in rc_grid, s in get(s_of, (r, t), String[])
            (r, g, c) in gmapc || continue
            set!(demfr, (r, t, c, s), val(demfr, (r, t, c, s)) / val(units, (r, t, s)) + GEPS)
        end
        # L154: OPTION CLEAR=GR_UNITS
    end
    # L156-161: per GR_ENDC(R,NRG_GRID,COM_TYPE(CG)) and period, the first node with the largest demand fraction
    #   into GR_ADO (LOOP ... $Z stops at the first, as Z is then 0); for 'DEM' its fractions are removed
    units = Dict{NTuple{3,String},Float64}()                            # GR_UNITS(R,T,C), left as the block leaves it
    ado = gmembers(tm, "GR_ADO", 3)
    gnall = gmembers(tm, "GR_GNALL", 3)
    comts_of = Dict{NTuple{2,String},Vector{String}}()                 # (R,C) -> S of COM_TS, GAMS order
    foreach(k -> push!(get!(() -> String[], comts_of, (k[1], k[2])), k[3]), Sk("COM_TS", 3))
    allmap_of = Dict{NTuple{2,String},Vector{String}}()                # (R,C) -> COM of GR_ALLMAP(R,C,COM)
    foreach(k -> iscom(k[2]) && push!(get!(() -> String[], allmap_of, (k[1], k[2])), k[3]), allmap)
    for (r, g, cg) in sorted(endc)
        (r in reg && (cg,) in comtype) || continue
        ns = nodes(r, g)
        # L157: GR_UNITS(RC_GRID(R,T,C))$GR_GMAPC(R,NRG_GRID,C) = SUM(COM_TS(R,C,S),GR_DEMFR(R,T,C,S))
        for (r2, t, c) in rcg_sorted
            (r2 == r && (r, g, c) in gmapc) || continue
            set!(units, (r, t, c), sum((val(demfr, (r, t, c, s)) for s in get(comts_of, (r, c), String[])); init=GZERO))
        end
        # L158-159: Z = MAX(EPS,SMAX(GR_GMAPC(R,NRG_GRID,C),GR_UNITS(R,T,C))); the first node equal to Z into GR_ADO
        for t in T
            Z = gmax(GEPS, foldl(gmax, (val(units, (r, t, c)) for c in ns); init=GNum(-Inf)))
            for c in ns
                iszero(Z) && break                                       # $Z
                val(units, (r, t, c)).v == Z.v && (push!(ado, (r, t, c)); Z = GZERO)
            end
        end
        # L160: IF(SAMEAS(CG,'DEM'),GR_DEMFR(GR_ADO(R,T,C),S)$GR_GMAPC(R,NRG_GRID,C)=0)
        cg == "DEM" && filter!(((k, _),) -> !(k[1] == r && (r, k[2], k[3]) in ado && (r, g, k[3]) in gmapc), demfr)
        # L161: GR_GNALL(RC_GRID(R,T,C))$SUM(GR_ALLMAP(R,C,COM),GR_GMAPC(R,NRG_GRID,C)) = YES: a node of this grid
        #   that some generation commodity is mapped to
        for (r2, t, c) in rc_grid
            (r2 == r && (r, g, c) in gmapc && !isempty(get(allmap_of, (r, c), String[]))) && push!(gnall, (r2, t, c))
        end
    end
    # L162: GR_ADO(RTC(RC_GRID)) = NOT GR_ADO(RTC)
    rtc = S("RTC", 3)
    for k in rc_grid
        k in rtc || continue
        k in ado ? delete!(ado, k) : push!(ado, k)
    end
    gput!(tm, "GR_ADO", ado)
    for (n, v) in (("GR_ENDFR", endfr), ("GR_GENFR", genfr), ("GR_GENMAP", genmap), ("GR_GENLEV", genlev), ("GR_DEMFR", demfr),
                   ("GR_UNITS", units), ("GR_GENP", genp), ("GR_DEMMAP", demmap), ("GR_PRCMAP", prcmap), ("GR_ALLMAP", allmap),
                   ("GR_ALGMAP", algmap), ("GR_GNALL", gnall), ("RXX", rxx))
        gput!(tm, n, v)
    end
    gput!(tm, "GR_CMAP", Set{NTuple{3,String}}())
    # L172-182: IF(DFUNC, ... (PTDF) ELSE OPTION CLEAR=RP_GRID)
    if dfunc != 0
        trackc, dfunc = ptdf_complete!(tm, ptdf, rp_grid, rp_prc, algmap, tset)
        empty!(trackp)                                                   # L181: OPTION CLEAR=TRACKP
    else
        empty!(rp_grid)
    end
    gput!(tm, "RP_GRID", rp_grid)
    gput!(tm, "GR_PTDF", ptdf)
    # L185: COM_LIM(TRACKC(RC),'FX')$((NOT SUM(COM_LIM(RC,L),1))$GR_GID(RC)) = YES
    lim = gmembers(tm, "COM_LIM", 3)
    for (r, c) in sorted(trackc)
        ((r, c) in rcset && haskey(gid, (r, c)) && !any(k -> k[1] == r && k[2] == c, lim)) && push!(lim, (r, c, "FX"))
    end
    gput!(tm, "COM_LIM", lim)
    gput!(tm, "GR_GID", Dict{NTuple{2,String},Float64}(k => (x.eps ? 0.0 : x.v) for (k, x) in gid))
    gput!(tm, "GR_TOP", gr_top)
    gput!(tm, "GR_ARC", gr_arc)
    # L186: OPTION CLEAR=TRACKC,CLEAR=RP_PRC,CLEAR=TRACKPC; L187: gasgrids.vda exits without GG_KGF
    gput!(tm, "TRACKC", Set{NTuple{2,String}}()); gput!(tm, "RP_PRC", Set{NTuple{2,String}}())
    gput!(tm, "TRACKPC", Set{NTuple{3,String}}())
    gput!(tm, "TRACKP", trackp)                      # L112's, unless the PTDF branch cleared it (L181)
    # the scratch as the block leaves it
    F === nothing || gput_scalar!(tm, "F", F isa GNum ? F : GNum(F))
    Z === nothing || gput_scalar!(tm, "Z", Z)
    gput_scalar!(tm, "CNT", cnt)
    gput_scalar!(tm, "DFUNC", dfunc)
    my_f === nothing || gput_scalar!(tm, "MY_F", my_f)
    done === nothing || gput_scalar!(tm, "DONE", done)
    gasgrids_main!(tm)                               # L187: $BATINCLUDE gasgrids.vda (with GG_KGF data)
    return tm
end

# --- M1.3 (27b): DECL (mod_vars.mod L95) and POWFLO (equ_ext.vda L101) ---------------------------

"""
The variables powerflo.vda DECL declares (L208-211, v4.9.8), only under %POWERFLO% (as
`\$IF DEFINED PRC_REACT` at mod_vars.mod L95): VAR_GRIDIO and VAR_XCAP
positive, the phase angle VAR_COMAUX free.
"""
const POWERFLO_VARS = VariableSpec[
    VariableSpec("VAR_GRIDIO", ["R", "YEAR", "C", "C", "S", "IO"], true, "Flows between grid nodes and their commodity (powerflo.vda L209)", 95),
    VariableSpec("VAR_XCAP", ["R", "YEAR", "ITEM"], true, "Virtual capacity of a candidate line (powerflo.vda L210)", 95),
    VariableSpec("VAR_COMAUX", ["R", "T", "C", "S"], false, "Phase angle of a grid node (powerflo.vda L211)", 95),
]

"""
    powerflo_vars!(tm) -> tm

Declare powerflo.vda's variables in the model's variable store (once):

    POSITIVE VARIABLES
     %VAR%_GRIDIO(R,YEAR,C,C,S,IO%SWD%)
     %VAR%_XCAP(R,YEAR,ITEM%SWD%) //;
    VARIABLES %VAR%_COMAUX(R,T,C,S%SWD%);

With the SOW tags (M1.3 change 74f; stages.stc L12: %VAR% is VAS, %SWD% is `,WW`) each is
VAS_X with the SOW as its last index, and no VAR_X is declared; VAS_COMAUX is free as VAR_COMAUX is.
L401 (OBJBAL) declares %VAR%_GRIDIO again with the same text, which adds nothing.

GAMS: powerflo.vda L208-211, L401; mod_vars.mod L95; stages.stc L12, v4.9.8.
"""
function powerflo_vars!(tm)
    for det in POWERFLO_VARS
        spec = tm.tags.stochastic ? VariableSpec("VAS_" * det.name[5:end], vcat(det.domain, ["WW"]), det.positive,
                                                 det.description, det.line) : det
        n = uppercase(spec.name)
        haskey(tm.vars.families, n) && continue
        tm.vars.families[n] = VarFamily(spec)
        push!(tm.vars.order, n)
    end
    return tm
end

"""
    powerflo_reference_nodes(tm) -> Set{NTuple{2,String}}

powerflo.vda L223-224: in each disjoint grid J (GR_GRID with GR_GID), the
first node (GAMS order) with the most lines (GR_FLOW records) is the
reference node, whose phase angle VAR_COMAUX is fixed at 0 (EPS).
"""
function powerflo_reference_nodes(tm)
    d = tm.data
    gid = gparam_opt(d, "GR_GID", 2)
    flow = gparam_opt(d, "GR_FLOW", 3)
    nlines = Dict{NTuple{2,String},Int}()
    foreach(k -> (nlines[(k[1], k[3])] = get(nlines, (k[1], k[3]), 0) + 1), keys(flow.values))
    grid = gams_sort!(collect(gset_opt(d, "GR_GRID", 3).keys), d)
    out = Set{NTuple{2,String}}()
    for j in unique(k[1] for k in grid)
        nodes = [(k[2], k[3]) for k in grid if k[1] == j]
        any(n -> haskey(gid, n), nodes) || continue              # LOOP(J$SUM(GR_GRID(J,R,C)$GR_GID(R,C),1), ...)
        z = maximum((get(nlines, n, 0) for n in nodes); init=0)
        z == 0 && continue                                       # LOOP(GR_GRID(J,R,C)$Z, ...)
        i = findfirst(n -> get(nlines, n, 0) == z, nodes)
        push!(out, nodes[i])
    end
    return out
end

"""
    powerflo_decl!(tm) -> tm

powerflo.vda DECL (mod_vars.mod L95) on the state after the coefficient
stage: the variables (`powerflo_vars!`), the scratch Z of the reference-node
loop (L223-224; the fixed phase angles are bounds, `bnd_powerflo!`) and
GR_GRID(J,R,'ACT') for every grid with an electricity node (L225). The
candidate lines of the PTDF formulation (L232-248, `ptdf_candidates!`).

GAMS: powerflo.vda L206-250, v4.9.8.
"""
function powerflo_decl!(tm)
    u = powerflo_model_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    powerflo_vars!(tm)
    d = tm.data
    # L223-224: Z = SMAX(...) per grid, set to 0 at its reference node
    grid = gset_opt(d, "GR_GRID", 3).keys
    gid = gparam_opt(d, "GR_GID", 2)
    any(k -> haskey(gid, (k[2], k[3])), grid) && gput_scalar!(tm, "Z", 0.0)
    # L225: GR_GRID(J,R,'ACT') $= SUM(GR_GRID(J,NRGELC(R,C)),1)
    nrgelc = gset_opt(d, "NRGELC", 2).members
    g = gmembers(tm, "GR_GRID", 3)
    foreach(k -> (k[2], k[3]) in nrgelc && push!(g, (k[1], k[2], "ACT")), collect(g))
    gput!(tm, "GR_GRID", g)
    # L226: $IF DEFINED VAR_GRVIRT $EXIT (the macro is defined below, so not on this first and only pass)
    ptdf_candidates!(tm)
    gasgrids_decl!(tm)                               # L249: $BATINCLUDE gasgrids.vda DECL
    return tm
end

"""
    ptdf_candidates!(tm) -> tm

powerflo.vda DECL L232-248, `IF(CARD(GR_CANDID), ...)`: the candidate lines
of the PTDF grids (GR_CANDID, from the main block's L178).

    GR_CAPUP(GR_CANDID(R,T,P)) = SUM(PYR(V)\$COEF_CPT(R,V,T,P),NCAP_PASTI(R,V,P)*ROUND(COEF_CPT(R,V,T,P)));
    GR_CANDID(R,T,P)\$SUM(RP_GRID(REG,P)\$GR_CAPUP(REG,T,P),1) = NO;
    RVP(GR_CANDID) = YES;
    GR_CAPUP(RVP(R,T,P))\$GR_DNCAP(R,P) = ...                     (GR_DNCAP is 0: %DSC%%SOLMIP% not YESYES)
    LOOP(T,GR_CAPUP(RVP(R,TT(MIYR_1),P))\$(NOT GR_CAPUP(RVP)) = MAX(CAP_BND(R,T,P,'UP'),GR_CAPUP(R,T,P))+1-1);
    LOOP(TT(T+1),GR_CAPUP(RVP(R,TT,P))\$(NOT GR_CAPUP(RVP)) =
      GR_CAPUP(R,T,P)+(CAP_BND(RVP,'UP')-GR_CAPUP(R,T,P))\$(CAP_BND(RVP,'UP')>0));
    LOOP(GR_TOP(R,C,REG,COM,P),GR_CAPUP(R,T,P)\$GR_CAPUP(REG,T,P)=MIN(GR_CAPUP(REG,T,P),GR_CAPUP(R,T,P)+INF\$(NOT GR_CAPUP(R,T,P)));
         IF(NOT SAMEAS(R,REG),GR_CAPUP(REG,T,P) = 0));
    GR_CANDID(RVP)\$(NOT GR_CAPUP(RVP)) = NO;
    CAP_BND(GR_CANDID(R,T,P),'UP')\$((NOT CAP_BND(R,T,P,'UP'))\$(NOT GR_DNCAP(R,P))) = GR_CAPUP(R,T,P);
    RTP_VARP(GR_CANDID(R,T,P))\$(NOT GR_DNCAP(R,P)) = YES;
    %VAR%_IRE.LO(R,T,T,P,C(ACTCG),S,'EXP')\$(PRC_TS(R,P,S)\$RVP(R,T,P)) = -INF;     (`bnd_powerflo!`)
    OPTION CLEAR=RVP;

A line with past investments that last is not a candidate in those periods;
the virtual capacity GR_CAPUP of the others comes from CAP_BND UP, carried
forward over the periods, and becomes the line's CAP_BND UP where it has
none. The candidate lines get a capacity variable (RTP_VARP). The bound on
the virtual flow VAR_IRE(R,T,T,P,'ACT',S,'EXP') is set where the columns
are made, by `bnd_powerflo!`: it needs only the final GR_CANDID, as no other
RVP line has the column.

GAMS: powerflo.vda L232-248, v4.9.8.
"""
function ptdf_candidates!(tm)
    d = tm.data
    candid = gmembers(tm, "GR_CANDID", 3)
    isempty(candid) && return tm
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    pyr = Set(k[1] for k in gset(tm, "PYR").keys)
    coef_cpt = gparam(tm, "COEF_CPT")
    cpt_of = indexby(coef_cpt, (1, 3, 4))                               # (r,t,p) -> COEF_CPT(r,v,t,p)
    pasti = gparam_opt(d, "NCAP_PASTI", 3)
    capup = gvalues(tm, "GR_CAPUP", 3)
    put!(k, x) = x == 0 ? delete!(capup, k) : (capup[k] = x)
    # L234: GR_CAPUP(GR_CANDID(R,T,P)) = SUM(PYR(V)$COEF_CPT(R,V,T,P),NCAP_PASTI(R,V,P)*ROUND(COEF_CPT(R,V,T,P)))
    for (r, t, p) in gams_sort!(collect(candid), d)
        x = 0.0
        for k in get(cpt_of, (r, t, p), NTuple{4,String}[])
            k[2] in pyr || continue
            x += get(pasti.values, (r, k[2], p), 0.0) * round(coef_cpt.values[k], RoundNearestTiesAway)
        end
        put!((r, t, p), x)
    end
    # L235: GR_CANDID(R,T,P)$SUM(RP_GRID(REG,P)$GR_CAPUP(REG,T,P),1) = NO
    rp_grid = gset(tm, "RP_GRID").members
    filter!(((r, t, p),) -> !any(k -> k[3] == p && k[2] == t && (k[1], p) in rp_grid, keys(capup)), candid)
    # L236: RVP(GR_CANDID) = YES
    rvp = gmembers(tm, "RVP", 3)
    union!(rvp, candid)
    cbnd = gvalues(tm, "CAP_BND", 4)
    cup(r, t, p) = get(cbnd, (r, t, p, "UP"), 0.0)
    # L239: LOOP(T,GR_CAPUP(RVP(R,TT(MIYR_1),P))$(NOT GR_CAPUP(RVP)) = MAX(CAP_BND(R,T,P,'UP'),GR_CAPUP(R,T,P))+1-1)
    miyr1 = Set(k[1] for k in gset(tm, "MIYR_1").keys)
    first = [k for k in gams_sort!(collect(rvp), d) if k[2] in miyr1]
    for t in T, (r, tt, p) in first
        haskey(capup, (r, tt, p)) && continue
        put!((r, tt, p), max(cup(r, t, p), get(capup, (r, t, p), 0.0)) + 1 - 1)
    end
    # L240: LOOP(TT(T+1),GR_CAPUP(RVP(R,TT,P))$(NOT GR_CAPUP(RVP)) =
    #   GR_CAPUP(R,T,P)+(CAP_BND(RVP,'UP')-GR_CAPUP(R,T,P))$(CAP_BND(RVP,'UP')>0))
    rvp_of = Dict{String,Vector{NTuple{3,String}}}()
    foreach(k -> push!(get!(() -> NTuple{3,String}[], rvp_of, k[2]), k), gams_sort!(collect(rvp), d))
    for i in 1:length(T)-1
        t, tt = T[i], T[i+1]
        for (r, _, p) in get(rvp_of, tt, NTuple{3,String}[])
            haskey(capup, (r, tt, p)) && continue
            prev, cb = get(capup, (r, t, p), 0.0), cup(r, tt, p)
            put!((r, tt, p), prev + (cb > 0 ? cb - prev : 0.0))
        end
    end
    # L242-243: LOOP(GR_TOP(R,C,REG,COM,P), the importing end's GR_CAPUP caps the exporting end's, then is cleared)
    for (r, c, reg, com, p) in gams_sort!(collect(gset(tm, "GR_TOP").keys), d), t in T
        x2 = get(capup, (reg, t, p), 0.0)
        x2 == 0 || put!((r, t, p), min(x2, haskey(capup, (r, t, p)) ? capup[(r, t, p)] : Inf))
        r == reg || delete!(capup, (reg, t, p))
    end
    # L244: GR_CANDID(RVP)$(NOT GR_CAPUP(RVP)) = NO
    filter!(k -> !(k in rvp && !haskey(capup, k)), candid)
    # L245: CAP_BND(GR_CANDID(R,T,P),'UP')$(NOT CAP_BND(R,T,P,'UP')) = GR_CAPUP(R,T,P)   (a stored 0 is EPS: not NOT)
    for (r, t, p) in candid
        haskey(cbnd, (r, t, p, "UP")) || (cbnd[(r, t, p, "UP")] = capup[(r, t, p)])
    end
    # L246: RTP_VARP(GR_CANDID(R,T,P)) = YES
    varp = gmembers(tm, "RTP_VARP", 3)
    union!(varp, candid)
    gput!(tm, "GR_CAPUP", capup); gput!(tm, "GR_CANDID", candid); gput!(tm, "CAP_BND", cbnd)
    gput!(tm, "RTP_VARP", varp)
    # L248: OPTION CLEAR=RVP
    gput!(tm, "RVP", Set{NTuple{3,String}}())
    return tm
end

"""
    bnd_powerflo!(bt, tm) -> bt

powerflo.vda L224: `VAR_COMAUX.FX(R,T,C,S) = EPS` at each grid's reference
node (`powerflo_reference_nodes`), for the columns the equations created.

The SOW tags (sow_tags.jl): `%VAR%_COMAUX.FX(R,T,C,S%SOW%)` (L224) and
`%VAR%_IRE.LO(R,T,T,P,C,S,'EXP'%SOW%)` (L247) are assigned for every SOW; here
on the columns the rows created (`vartag`).

GAMS: powerflo.vda L223-224, L247, v4.9.8.
"""
function bnd_powerflo!(bt, tm)
    # %VAR%_COMAUX.FX(R,T,C,S%SOW%) (L224) and %VAR%_IRE.LO(..,'EXP'%SOW%) (L247): every SOW, on the columns made
    comaux, var_ire = vartag(tm, "VAR_COMAUX"), vartag(tm, "VAR_IRE")
    haskey(tm.vars.families, comaux) || return bt
    ref = powerflo_reference_nodes(tm)
    recs = get!(() -> Dict{Tuple,Tuple{Float64,Float64}}(), bt.recs, comaux)
    for k in tm.vars.families[comaux].keys
        (k[1], k[3]) in ref && (recs[k] = (0.0, 0.0))
    end
    # L247: %VAR%_IRE.LO(R,T,T,P,C(ACTCG),S,'EXP')$(PRC_TS(R,P,S)$RVP(R,T,P)) = -INF, the virtual flow of the
    #   candidate lines (`ptdf_candidates!`), on the columns the PTDF rows made
    candid = gset_opt(tm.data, "GR_CANDID", 3).members
    (isempty(candid) || !haskey(tm.vars.families, var_ire)) && return bt
    prc_ts = gset(tm, "PRC_TS").members
    ire = get!(() -> Dict{Tuple,Tuple{Float64,Float64}}(), bt.recs, var_ire)
    for k in tm.vars.families[var_ire].keys
        (k[5] == "ACT" && k[7] == "EXP" && k[2] == k[3] && (k[1], k[3], k[4]) in candid && (k[1], k[4], k[6]) in prc_ts) || continue
        ire[k] = (-Inf, last(get(ire, k, (0.0, Inf))))
    end
    return bt
end

"""
    eq_gr_powflo!(tm) -> Int

EQ_GR_POWFLO, the DC power flow in the phase-angle formulation (equ_ext.vda
L101): for each grid node C of region R (RC_GRID) at its commodity
timeslices S and each node COM of region REG it is linked to (GR_ADMIT),
the flow over the lines GR_TOP(R,C,REG,COM,P) with a reactance, as REG's
imports less its exports of COM, equals the admittance times the
difference of the phase angles VAR_COMAUX of the two nodes. Returns the
number of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_POWFLO(... %SWT%)` (L254); the
terms are `%VAR%_IRE(... %SOW%)` and `%VAR%_COMAUX(... %SOW%)` (L257, L259).

GAMS: powerflo.vda L252-259, v4.9.8.
"""
function eq_gr_powflo!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    uppercase(strip(gswitch(tm, "POWERFLO", ""), ['\'', '"'])) == "YES" || return 0
    powerflo_vars!(tm)
    admit = gparam(tm, "GR_ADMIT")
    isempty(admit) && return 0
    d = tm.data
    rc_grid = gset(tm, "RC_GRID").members
    varc_of = indexby(gset(tm, "RTCS_VARC"), (1, 2, 3))              # (r,t,c) -> RTCS_VARC(r,t,c,s)
    top_of = indexby(gset(tm, "GR_TOP"), (1, 2, 3, 4))                # (r,c,reg,com) -> GR_TOP(...,p)
    vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4))              # (r,t,p) -> RTP_VINTYR(r,v,t,p)
    varf = gset(tm, "RTPCS_VARF").members
    ire_of = indexby(gset(tm, "RPC_IRE"), (1, 2, 3))                  # (r,p,c) -> RPC_IRE(r,p,c,ie)
    react = gparam(tm, "PRC_REACT")
    no4, no5 = NTuple{4,String}[], NTuple{5,String}[]
    n = 0
    tx = eq_periods(tm)
    for ((r, t, c, reg, com), a) in sort(collect(admit.values); by=first)
        ((r, t, c) in rc_grid && (t,) in tx) || continue             # RC_GRID(%R_T%,C): SUBT in a stepped run (maindrv.mod L38-40)
        for (_, _, _, s) in get(varc_of, (r, t, c), no4)
            off(r, t, s) && continue                                 # RTS(S), L254 (M1.3 change 67)
            for sow in sw_rows(tm, t)   # %SWT% (L254)
                set_sow!(tm, sow)
                lhs = JuMP.AffExpr(0.0)
                for (_, _, _, _, p) in get(top_of, (r, c, reg, com), no5)
                    iszero(gv(react, (r, t, p))) && continue                 # $PRC_REACT(R,T,P)
                    (reg, t, p, com, s) in varf || continue                  # $RTPCS_VARF(REG,T,P,COM,S)
                    for (_, v, _, _) in get(vint_of, (reg, t, p), no4), (_, _, _, ie) in get(ire_of, (reg, p, com), no4)
                        addterm!(lhs, GNum(ie == "EXP" ? -1.0 : 1.0), tm, "VAR_IRE", reg, v, t, p, com, s, ie)   # (1-2*XPT(IE))
                    end
                end
                rhs = JuMP.AffExpr(0.0)
                addterm!(rhs, GNum(a), tm, "VAR_COMAUX", r, t, c, s)
                addterm!(rhs, GNum(-a), tm, "VAR_COMAUX", reg, t, com, s)
                gconstraint!(tm, eqtag(tm, "EQ_GR_POWFLO"), swt(tm, (r, t, c, s, reg, com), t), "E", lhs, rhs) === nothing || (n += 1)
            end
        end
    end
    return n
end

# --- M1.3 (57): the PTDF formulation (POWFLO L263-288) ------------------------------------------------

"VAR_GRVIRT(r,t,p,n,s), the virtual flow over a candidate line (powerflo.vda L231): VAR_IRE of the
commodity %PGPRIM% ('ACT') exported, SUM(IE(XPT),%VAR%_IRE(r,t,t,p,%PGPRIM%,s,ie))."
grvirt!(expr, k::GNum, tm, r, t, p, s) = addterm!(expr, k, tm, "VAR_IRE", r, t, t, p, "ACT", s, "EXP")

"""
    eq_gr_ptdflo!(tm) -> Int

EQ_GR_PTDFLO, the DC power flow in the PTDF formulation: for each line P of
a PTDF grid (RP_GRID) at its exporting node C (GR_FLOW > 0) and process
timeslices S (RPS_S1), the net export over the line, plus the virtual flow
VAR_GRVIRT if the line is a candidate (GR_CANDID) and C a grid node, equals
the PTDF-weighted sum of VAR_COMAUX at the grid nodes:

    EQ_GR_PTDFLO(R,T,P,C,RTS(S))\$(RPS_S1(R,P,S)\$(GR_FLOW(R,P,C)>0)\$RP_GRID(R,P))..
      SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,C,TS))\$RS_FR(R,S,TS),
          RS_FR(R,S,TS)*SUM(RPC_IRE(R,P,C,IE),VAR_IRE(R,V,T,P,C,S,IE)*(2*XPT(IE)-1))) +
      SUM(RC_GRID(R,T,C),VAR_GRVIRT(R,T,P,C,S))\$GR_CANDID(R,T,P)
      =E= SUM(RC_GRID(REG,T,COM)\$(COM_TS(REG,COM,S)\$GR_PTDF(R,T,P,C,REG,COM)),GR_PTDF(R,T,P,C,REG,COM)*VAR_COMAUX(REG,T,COM,S));

VAR_IRE is taken at S, as written, for every flow timeslice TS that RS_FR
links to S. Returns the number of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_PTDFLO(... %SWT%)` (L264); the
terms are `%VAR%_IRE(... %SOW%)`, `%VAR%_COMAUX(... %SOW%)` and the macro
VAR_GRVIRT, `%VAR%_IRE(r,t,t,p,%PGPRIM%,s,ie%sow%)` (L231, L266-271).

GAMS: powerflo.vda L263-275, v4.9.8.
"""
function eq_gr_ptdflo!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    powerflo_on(tm) || return 0
    rp_grid = gset(tm, "RP_GRID")
    isempty(rp_grid) && return 0
    powerflo_vars!(tm)
    d = tm.data
    flow = gparam(tm, "GR_FLOW")
    c_of = Dict{NTuple{2,String},Vector{String}}()                    # (r,p) -> C with GR_FLOW(r,p,c) > 0
    foreach(((k, x),) -> x > 0 && push!(get!(() -> String[], c_of, (k[1], k[2])), k[3]), flow.values)
    s1_of = indexby(gset(tm, "RPS_S1"), (1, 2))                       # (r,p) -> RPS_S1(r,p,s)
    vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4))              # (r,t,p) -> RTP_VINTYR(r,v,t,p)
    varf_of = indexby(gset(tm, "RTPCS_VARF"), (1, 2, 3, 4))           # (r,t,p,c) -> RTPCS_VARF(r,t,p,c,ts)
    ire_of = indexby(gset(tm, "RPC_IRE"), (1, 2, 3))                  # (r,p,c) -> RPC_IRE(r,p,c,ie)
    rs_fr = gparam(tm, "RS_FR")
    rc_grid = gset(tm, "RC_GRID").members
    comts = gset(tm, "COM_TS").members
    candid = gset_opt(d, "GR_CANDID", 3).members
    ptdf = gparam(tm, "GR_PTDF")
    ptdf_of = indexby(ptdf, (1, 2, 3, 4))                             # (r,t,p,c) -> GR_PTDF(r,t,p,c,reg,com)
    nok = NTuple{4,String}[]
    n = 0
    tx = eq_periods(tm)
    for (r, p) in gams_sort!(collect(rp_grid.keys), d), t in (k[1] for k in gset(tm, "MILESTONYR").keys)
        (t,) in tx || continue
        for (c,) in gams_sort!([(c,) for c in get(c_of, (r, p), String[])], d), (_, _, s) in get(s1_of, (r, p), NTuple{3,String}[])
            off(r, t, s) && continue                                 # RTS(S), L264 (M1.3 change 67)
            for sow in sw_rows(tm, t)   # %SWT% (L264)
                set_sow!(tm, sow)
                lhs = JuMP.AffExpr(0.0)
                for (_, v, _, _) in get(vint_of, (r, t, p), nok), (_, _, _, _, ts) in get(varf_of, (r, t, p, c), NTuple{5,String}[])
                    fr = gv(rs_fr, (r, s, ts))
                    iszero(fr) && continue
                    for (_, _, _, ie) in get(ire_of, (r, p, c), nok)
                        addterm!(lhs, fr * GNum(ie == "EXP" ? 1.0 : -1.0), tm, "VAR_IRE", r, v, t, p, c, s, ie)
                    end
                end
                ((r, t, p) in candid && (r, t, c) in rc_grid) && grvirt!(lhs, GNum(1.0), tm, r, t, p, s)
                rhs = JuMP.AffExpr(0.0)
                for k in get(ptdf_of, (r, t, p, c), NTuple{6,String}[])
                    ((k[5], t, k[6]) in rc_grid && (k[5], k[6], s) in comts) || continue
                    addterm!(rhs, gv(ptdf, k), tm, "VAR_COMAUX", k[5], t, k[6], s)
                end
                gconstraint!(tm, eqtag(tm, "EQ_GR_PTDFLO"), swt(tm, (r, t, p, c, s), t), "E", lhs, rhs) === nothing || (n += 1)
            end
        end
    end
    return n
end

"""
    eq_gr_virtcap!(tm) -> Int

EQ_GR_VIRTCAP, the virtual capacity of a candidate line: for each candidate
line (GR_CANDID) at its exporting node C and process timeslices S, the
virtual flow, once per line of GR_TOP(R,C,*,*,P), lies within plus and
minus the line's virtual capacity VAR_XCAP:

    EQ_GR_VIRTCAP(GR_CANDID(R,T,P),C,RTS(S),BDNEQ(BD))\$((GR_FLOW(R,P,C)>0)\$RPS_S1(R,P,S))..
      SUM(GR_TOP(R,C,RC,P),VAR_GRVIRT(R,T,P,C,S))*BDSIG(BD) =L= VAR_XCAP(R,T,P)*PRC_CAPACT(R,P)*G_YRFR(R,S);

Returns the number of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_VIRTCAP(... %SWT%)` (L278);
the terms are VAR_GRVIRT (L231) and `%VAR%_XCAP(R,T,P%SOW%)` (L279).

GAMS: powerflo.vda L277-280, v4.9.8.
"""
function eq_gr_virtcap!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    powerflo_on(tm) || return 0
    d = tm.data
    candid = gset_opt(d, "GR_CANDID", 3)
    isempty(candid) && return 0
    powerflo_vars!(tm)
    flow = gparam(tm, "GR_FLOW")
    s1_of = indexby(gset(tm, "RPS_S1"), (1, 2))
    ntop = Dict{NTuple{3,String},Int}()                                # (r,c,p) -> lines of GR_TOP(r,c,*,*,p)
    foreach(k -> (ntop[(k[1], k[2], k[5])] = get(ntop, (k[1], k[2], k[5]), 0) + 1), gset(tm, "GR_TOP").keys)
    capact, yrfr = gparam(tm, "PRC_CAPACT"), gparam(tm, "G_YRFR")
    cs_of = Dict{NTuple{2,String},Vector{String}}()
    foreach(((k, x),) -> x > 0 && push!(get!(() -> String[], cs_of, (k[1], k[2])), k[3]), flow.values)
    n = 0
    tx = eq_periods(tm)
    for (r, t, p) in gams_sort!(collect(candid.keys), d)
        (t,) in tx || continue
        for (c,) in gams_sort!([(c,) for c in get(cs_of, (r, p), String[])], d), (_, _, s) in get(s1_of, (r, p), NTuple{3,String}[]),
                (bd, sig) in (("LO", 1.0), ("UP", -1.0))                     # BDSIG: LO 1, UP -1 (setglobs.gms L248)
            off(r, t, s) && continue                                 # RTS(S), L278 (M1.3 change 67)
            for sow in sw_rows(tm, t)   # %SWT% (L278)
                set_sow!(tm, sow)
                lhs = JuMP.AffExpr(0.0)
                m = get(ntop, (r, c, p), 0)
                m == 0 || grvirt!(lhs, GNum(Float64(m)) * GNum(sig), tm, r, t, p, s)
                rhs = JuMP.AffExpr(0.0)
                addterm!(rhs, gv(capact, (r, p)) * gv(yrfr, (r, s)), tm, "VAR_XCAP", r, t, p)
                gconstraint!(tm, eqtag(tm, "EQ_GR_VIRTCAP"), swt(tm, (r, t, p, c, s, bd), t), "L", lhs, rhs) === nothing || (n += 1)
            end
        end
    end
    return n
end

"""
    eq_gr_virtbnd!(tm) -> Int

EQ_GR_VIRTBND, the bound on the virtual capacity of a candidate line: zero
once the line is built to its virtual capacity GR_CAPUP, which it is at most
(BIGM 10; GR_DNCAP is 0, as %DSC%%SOLMIP% is not YESYES):

    EQ_GR_VIRTBND(GR_CANDID(R,T,P)).. VAR_XCAP(R,T,P) =E= %BIGM%*GR_CAPUP(R,T,P) *
      (1 - (VAR_PTDNCAP(r,t,p)\$GR_DNCAP(R,P) + (1-(1-SUM(RTP(R,T,P),VAR_CAP(R,T,P))/GR_CAPUP(R,T,P))/%BIGM%)\$(NOT GR_DNCAP(R,P))));

The constant and the coefficient of VAR_CAP are evaluated in GAMS's order,
from the innermost bracket out. Returns the number of rows.

The SOW tags (sow_tags.jl): the row is
`%EQ%_GR_VIRTBND(GR_CANDID(%R_T%,P)%SWT%)` (L283); the terms are
`%VAR%_XCAP(R,T,P%SOW%)` and `%VAR%_CAP(R,T,P%SOW%)` (L285-287).

GAMS: powerflo.vda L282-288, v4.9.8.
"""
function eq_gr_virtbnd!(tm)
    powerflo_on(tm) || return 0
    d = tm.data
    candid = gset_opt(d, "GR_CANDID", 3)
    isempty(candid) && return 0
    powerflo_vars!(tm)
    capup = gparam(tm, "GR_CAPUP")
    rtp = gset(tm, "RTP").members
    bigm = 10.0
    n = 0
    tx = eq_periods(tm)
    for (r, t, p) in gams_sort!(collect(candid.keys), d)
        (t,) in tx || continue
        g = nonzero(capup, (r, t, p))
        # (1 - SUM/G): 1, -1/G; /BIGM; 1 - (...); 1 - (...); times BIGM*G
        c0, c1 = 1.0, -(1.0 / g)
        c0, c1 = c0 / bigm, c1 / bigm
        c0, c1 = 1.0 - c0, -c1
        c0, c1 = 1.0 - c0, -c1
        m = bigm * g
        c0, c1 = m * c0, m * c1
        for sow in sw_rows(tm, t)   # %SWT% (L283)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            addterm!(lhs, GNum(1.0), tm, "VAR_XCAP", r, t, p)
            rhs = JuMP.AffExpr(c0)
            (r, t, p) in rtp && addterm!(rhs, GNum(c1), tm, "VAR_CAP", r, t, p)
            gconstraint!(tm, eqtag(tm, "EQ_GR_VIRTBND"), swt(tm, (r, t, p), t), "E", lhs, rhs) === nothing || (n += 1)
        end
    end
    return n
end

# --- M1.3 (27b-2): allocation of supply and demand to the grid nodes (POWFLO L290-340, IREAUX L363-370) --

"Whether %POWERFLO% is YES: powerflo.vda DECL ran (mod_vars.mod L95, `prepret_decl!`), which sets %IREAUXBAL% (L221)."
powerflo_on(tm) = uppercase(strip(gswitch(tm, "POWERFLO", ""), ['\'', '"'])) == "YES"

"""
    gralloc_context(tm) -> NamedTuple

The node-allocation sets and parameters of powerflo.vda's main block (change 27a-2) that
EQ_GR_GENALL, EQ_GR_DEMALL and the IREAUX terms read, with their incidence maps, built once per model.
"""
function gralloc_context(tm)
    get!(tm.cache, "GR_ALLOC") do
        d = tm.data
        S(n, N) = gset_opt(d, n, N)
        P(n, N) = gparam_opt(d, n, N)
        demmap, algmap, gmapc, endc = S("GR_DEMMAP", 3), S("GR_ALGMAP", 3), S("GR_GMAPC", 3), S("GR_ENDC", 3)
        cg_of_r = Dict{String,Vector{String}}()                       # R -> CG with GR_ALGMAP(R,CG,CG)
        foreach(k -> k[2] == k[3] && push!(get!(cg_of_r, k[1], String[]), k[2]), algmap.keys)
        (gnall=S("GR_GNALL", 3), rc_grid=S("RC_GRID", 3), ado=S("GR_ADO", 3).members, genp=S("GR_GENP", 2).members,
         algmap=algmap.members, allmap=S("GR_ALLMAP", 3).members, demmap=demmap.members, cg_of_r=cg_of_r,
         alg_by_12=indexby(algmap, (1, 2)),                           # (r,cg) -> GR_ALGMAP(r,cg,com)
         dem_by_12=indexby(demmap, (1, 2)),                           # (r,c) -> GR_DEMMAP(r,c,com)
         dem_by_13=indexby(demmap, (1, 3)),                           # (r,c) -> GR_DEMMAP(r,com,c)
         gmapc_by_12=indexby(gmapc, (1, 2)),                          # (r,nrg_grid) -> GR_GMAPC(r,nrg_grid,c)
         gmapc_by_13=indexby(gmapc, (1, 3)),                          # (r,c) -> GR_GMAPC(r,nrg_grid,c)
         endc=endc.members, endc_by_12=indexby(endc, (1, 2)),         # (r,nrg_grid) -> GR_ENDC(r,nrg_grid,com)
         prcmap=S("GR_PRCMAP", 4),
         prcmap_of_r=indexby(S("GR_PRCMAP", 4), (1,)),                # r -> GR_PRCMAP(r,p,com,item)
         genmap=P("GR_GENMAP", 3), genfr=P("GR_GENFR", 4), endfr=P("GR_ENDFR", 4), demfr=P("GR_DEMFR", 4))
    end
end

"""
    ireaux!(expr, tm, mult, r, t, c, s) -> expr

The IREAUX terms of the grid nodes' balances. powerflo.vda DECL sets %IREAUXBAL% to
`\$BATINCLUDE powerflo.vda IREAUX` (L221), which cal_ire.mod L30 includes with its %2 and %5,
and L11 jumps to the label `IREAUX%2%5`. Only two calls reach terms:

- EQ_COMBAL's consumption (eqcombal.mod L84, `EXP IN`, %5 = ''): label IREAUXIN (L363-364),
  %MX% = `COM_IE(R,T,C,S)*`;
- EQ_PEAK's net imports (eqpeak.mod L31, `IMP OUT`, %5 = '-'): label IREAUXOUT- (L365), %MX% = `-`.

IREAUXOUT (eqcombal.mod L39) and IREAUXIN- (eqpeak.mod L32, L68) are labels at the end of the
file (L461-462), so those calls add nothing. The terms (L366-369):

    SUM(GR_DEMMAP(R,COM,C),%MX%(VAR_GRIDIO(R,T,C,COM,S,'OUT') - VAR_GRIDIO(R,T,C,COM,S,'IN')\$GR_ALGMAP(R,'NRG',C))) +
    SUM(GR_DEMMAP(R,C,COM),%MX%(VAR_GRIDIO(R,T,COM,C,S,'IN')\$GR_ALGMAP(R,'NRG',COM) - VAR_GRIDIO(R,T,COM,C,S,'OUT'))) +

`mult` is %MX% times the caller's factor on cal_ire's terms. Nothing unless %POWERFLO% is YES.

The SOW tags (sow_tags.jl): the terms are `%VAR%_GRIDIO(... %SOW%)` (L367,
L369), the SOW of the row that includes them.

GAMS: powerflo.vda L11, L221, L363-370, L461-462; cal_ire.mod L30, v4.9.8.
"""
function ireaux!(expr::JuMP.AffExpr, tm, mult::GNum, r::String, t::String, c::String, s::String)
    powerflo_on(tm) || return expr
    x = gralloc_context(tm)
    isempty(x.demmap) && return expr
    powerflo_vars!(tm)
    no3 = NTuple{3,String}[]
    nrg_c = (r, "NRG", c) in x.algmap
    for (_, com, _) in get(x.dem_by_13, (r, c), no3)                 # GR_DEMMAP(R,COM,C)
        addterm!(expr, mult, tm, "VAR_GRIDIO", r, t, c, com, s, "OUT")
        nrg_c && addterm!(expr, -mult, tm, "VAR_GRIDIO", r, t, c, com, s, "IN")
    end
    for (_, _, com) in get(x.dem_by_12, (r, c), no3)                 # GR_DEMMAP(R,C,COM)
        (r, "NRG", com) in x.algmap && addterm!(expr, mult, tm, "VAR_GRIDIO", r, t, com, c, s, "IN")
        addterm!(expr, -mult, tm, "VAR_GRIDIO", r, t, com, c, s, "OUT")
    end
    return expr
end

"""
    gr_trade!(expr, tm, k, r, v, t, p, c, ts, ie) -> expr

`VAR_IRE(R,V,T,P,C,TS,IE)\$(NOT RPC_AIRE(R,P,C)) + (VAR_ACT(R,V,T,P,TS)*PRC_ACTFLO(R,V,P,C))\$RPC_AIRE(R,P,C)`
times `k` (powerflo.vda L302-303, L330-331).

The SOW tags (sow_tags.jl): both are `%VAR%_X(... %SOW%)`. `at` is for
EQ_OBJBAL (L430), where L407-408 set %SOW% to `,WW` inside a sum over
SW_TSW(SOW,T,WW) (`at = t`, `eq_objbal!`).

GAMS: powerflo.vda L302-303, L330-331, L430, v4.9.8.
"""
function gr_trade!(expr, tm, k::GNum, r, v, t, p, c, ts, ie; at::Union{Nothing,AbstractString}=nothing)
    if (r, p, c) in gset(tm, "RPC_AIRE")
        addterm!(expr, k * gv(gparam(tm, "PRC_ACTFLO"), (r, v, p, c)), tm, "VAR_ACT", r, v, t, p, ts; at)
    else
        addterm!(expr, k, tm, "VAR_IRE", r, v, t, p, c, ts, ie; at)
    end
    return expr
end

"""
    eq_gr_genall!(tm) -> Int

EQ_GR_GENALL, the generation allocated to the grid nodes (equ_ext.vda L101), one row for each
grid node C with allocated generation (GR_GNALL) at its commodity timeslices S and each group
CG with GR_ALGMAP(R,CG,CG):

    EQ_GR_GENALL(RTCS_VARC(GR_GNALL(R,T,C),RTS(S)),CG)\$GR_ALGMAP(R,CG,CG)..
      SUM((GR_PRCMAP(RP_STD(R,P),COM,ITEM),GR_ALGMAP(R,CG,COM)), GR_GENMAP(R,P,ITEM)*GR_GENFR(R,T,C,ITEM) *
        SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,COM,TS))\$RS_FR(R,S,TS),
          [cal_red COM COM1 TS P T] * RS_FR(R,S,TS)*(1+RTCS_FR(R,T,COM,S,TS)))\$GR_ALLMAP(R,C,COM)) +
      SUM((GR_PRCMAP(RP_IRE(R,P),COM,ITEM),RPC_IRE(R,P,COM,IE('IMP')))\$GR_ALGMAP(R,CG,COM), GR_GENMAP(R,P,ITEM)*GR_GENFR(R,T,C,ITEM) *
        SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,COM,TS))\$RS_FR(R,S,TS),
          (1+IRE_FLOSUM(R,T,P,COM,TS,IE,COM,'OUT')) * [VAR_IRE, or VAR_ACT*PRC_ACTFLO under RPC_AIRE] * RS_FR(R,S,TS))) +
      SUM((GR_PRCMAP(RPC_STG(R,P,COM),ITEM),GR_ALGMAP(R,CG,COM)), GR_GENMAP(R,P,ITEM)*GR_GENFR(R,T,C,ITEM) *
        SUM((RTP_VINTYR(R,V,T,P),RPCS_VAR(R,P,COM,TS)),(VAR_SOUT(R,V,T,P,COM,TS)-VAR_SIN(R,V,T,P,COM,TS)\$TOP(R,P,COM,'IN'))*RS_FR(R,S,TS)))
      +SUM(GR_ALLMAP(R,CG,C),VAR_GRIDIO(R,T,C,C,S,'OUT') - VAR_GRIDIO(R,T,C,C,S,'IN') -
        SUM(GR_DEMMAP(R,C,COM),VAR_GRIDIO(R,T,COM,C,S,'OUT') - VAR_GRIDIO(R,T,COM,C,S,'IN')\$GR_ALGMAP(R,'NRG',COM)))
      =E=
      SUM((GR_ALGMAP(R,CG,COM),GR_ALLMAP(R,C,COM))\$RTC(R,T,COM),VAR_GRIDIO(R,T,COM,C,S,'OUT') + VAR_GRIDIO(R,T,COM,C,S,'IN')\$GR_ALGMAP(R,COM,COM));

The imports are not conditioned on GR_ALLMAP(R,C,COM) and carry no RTCS_FR factor, unlike the
standard processes; the storage terms have no RS_FR condition (a zero weight makes no entry,
G5). %cal_red% is cal_nored.red, or cal_red.red under REDUCE (`cal_nored!`). Returns the number
of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_GENALL(... %SWT%)` (L291);
every term is `%VAR%_X(... %SOW%)` (L302-313, and %cal_red%).

GAMS: powerflo.vda L290-313, v4.9.8.
"""
function eq_gr_genall!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    powerflo_on(tm) || return 0
    x = gralloc_context(tm)
    isempty(x.gnall) && return 0
    powerflo_vars!(tm)
    varc_of = indexby(gset(tm, "RTCS_VARC"), (1, 2, 3))              # (r,t,c) -> RTCS_VARC(r,t,c,s)
    vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4))             # (r,t,p) -> RTP_VINTYR(r,v,t,p)
    varf_of = indexby(gset(tm, "RTPCS_VARF"), (1, 2, 3, 4))          # (r,t,p,c) -> RTPCS_VARF(r,t,p,c,ts)
    rpcs_var_of = indexby(gset(tm, "RPCS_VAR"), (1, 2, 3))           # (r,p,c) -> RPCS_VAR(r,p,c,ts)
    rs_fr, rtcs_fr, ire_flosum = gparam(tm, "RS_FR"), gparam(tm, "RTCS_FR"), gparam(tm, "IRE_FLOSUM")
    rp_std, rp_ire, rpc_ire = gset(tm, "RP_STD"), gset(tm, "RP_IRE"), gset(tm, "RPC_IRE")
    rpc_stg, top, rtc = gset(tm, "RPC_STG"), gset(tm, "TOP"), gset(tm, "RTC")
    no3, no4, no5 = NTuple{3,String}[], NTuple{4,String}[], NTuple{5,String}[]
    n = 0
    tx = eq_periods(tm)
    for (r, t, c) in x.gnall, (_, _, _, s) in get(varc_of, (r, t, c), no4), cg in get(x.cg_of_r, r, String[])
        (t,) in tx || continue                                       # GR_GNALL(%R_T%,C): SUBT in a stepped run (maindrv.mod L38-40)
        off(r, t, s) && continue                                     # RTS(S), L291 (M1.3 change 67)
        for sow in sw_rows(tm, t)   # %SWT% (L291)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            for (_, p, com, item) in get(x.prcmap_of_r, (r,), no4)
                (r, cg, com) in x.algmap || continue                     # GR_ALGMAP(R,CG,COM), all three parts
                k0 = gv(x.genmap, (r, p, item)) * gv(x.genfr, (r, t, c, item))
                vints = get(vint_of, (r, t, p), no4)
                # Normal processes (L293-297)
                if (r, p) in rp_std && (r, c, com) in x.allmap
                    for (_, v, _, _) in vints, (_, _, _, _, ts) in get(varf_of, (r, t, p, com), no5)
                        haskey(rs_fr, (r, s, ts)) || continue
                        cal_nored!(lhs, tm, k0 * (gv(rs_fr, (r, s, ts)) * (1 + gv(rtcs_fr, (r, t, com, s, ts)))), r, v, t, p, com, ts)
                    end
                end
                # Imports (L298-303)
                if (r, p) in rp_ire && (r, p, com, "IMP") in rpc_ire
                    for (_, v, _, _) in vints, (_, _, _, _, ts) in get(varf_of, (r, t, p, com), no5)
                        haskey(rs_fr, (r, s, ts)) || continue
                        f = (1 + gv(ire_flosum, (r, t, p, com, ts, "IMP", com, "OUT"))) * gv(rs_fr, (r, s, ts))
                        gr_trade!(lhs, tm, k0 * f, r, v, t, p, com, ts, "IMP")
                    end
                end
                # Net storage output (L304-306)
                if (r, p, com) in rpc_stg
                    sin = (r, p, com, "IN") in top
                    for (_, v, _, _) in vints, (_, _, _, ts) in get(rpcs_var_of, (r, p, com), no4)
                        w = k0 * gv(rs_fr, (r, s, ts))
                        addterm!(lhs, w, tm, "VAR_SOUT", r, v, t, p, com, ts)
                        sin && addterm!(lhs, -w, tm, "VAR_SIN", r, v, t, p, com, ts)
                    end
                end
            end
            # Net balance (L308-310)
            if (r, cg, c) in x.allmap
                addterm!(lhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, c, c, s, "OUT")
                addterm!(lhs, GNum(-1.0), tm, "VAR_GRIDIO", r, t, c, c, s, "IN")
                for (_, _, com) in get(x.dem_by_12, (r, c), no3)
                    addterm!(lhs, GNum(-1.0), tm, "VAR_GRIDIO", r, t, com, c, s, "OUT")
                    (r, "NRG", com) in x.algmap && addterm!(lhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, com, c, s, "IN")
                end
            end
            rhs = JuMP.AffExpr(0.0)                                      # L313
            for (_, _, com) in get(x.alg_by_12, (r, cg), no3)
                ((r, c, com) in x.allmap && (r, t, com) in rtc) || continue
                addterm!(rhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, com, c, s, "OUT")
                (r, com, com) in x.algmap && addterm!(rhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, com, c, s, "IN")
            end
            gconstraint!(tm, eqtag(tm, "EQ_GR_GENALL"), swt(tm, (r, t, c, s, cg), t), "E", lhs, rhs) === nothing || (n += 1)
        end
    end
    return n
end

"""
    eq_gr_demall!(tm) -> Int

EQ_GR_DEMALL, the demand allocated to the grid nodes (equ_ext.vda L101), one row for each grid
node C (RC_GRID) at its commodity timeslices S with a demand fraction GR_DEMFR(R,T,C,S), and each
grid NRG_GRID the node belongs to (GR_GMAPC):

    EQ_GR_DEMALL(RTCS_VARC(RC_GRID(R,T,C),RTS(S)),NRG_GRID)\$(GR_GMAPC(R,NRG_GRID,C)\$GR_DEMFR(R,T,C,S))..
    * Net injection
      SUM(GR_ENDC(R,NRG_GRID,COM)\$GR_ADO(R,T,C),
        SUM(TOP(RP_STD(R,P),COM,'OUT')\$(NOT GR_GENP(R,P)*GR_DEMMAP(R,C,COM)),
          SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,COM,TS))\$RS_FR(R,S,TS),
            [cal_red COM COM1 TS P T] * RS_FR(R,S,TS)*(1+RTCS_FR(R,T,COM,S,TS))) *
          (SUM(GR_PRCMAP(R,P,COM,ITEM),GR_GENMAP(R,P,ITEM)*GR_GENFR(R,T,C,ITEM))-GR_ENDFR(R,T,C,COM)*(1+GR_ENDFR(R,T,COM,COM))
           -GR_DEMFR(R,T,C,S)\$GR_GENP(R,P)\$GR_ENDC(R,NRG_GRID,'NRG')))) +
    * Exports
      SUM((GR_PRCMAP(RP_IRE(R,P),COM,ITEM),RPC_IRE(R,P,COM,IE('EXP')))\$GR_ALGMAP(R,'NRG',COM), GR_GENMAP(R,P,ITEM) *
        (GR_ENDFR(R,T,C,COM) + GR_DEMFR(R,T,C,S)\$GR_ENDC(R,NRG_GRID,'NRG') - GR_GENFR(R,T,C,ITEM))\$GR_ADO(R,T,C) *
        SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,COM,TS))\$RS_FR(R,S,TS),
          (1+IRE_FLOSUM(R,T,P,COM,TS,IE,COM,'IN')) * [VAR_IRE, or VAR_ACT*PRC_ACTFLO under RPC_AIRE] * RS_FR(R,S,TS))\$GR_ALLMAP(R,C,COM)) +
    * Net demand shares
      (SUM(GR_DEMMAP(R,C,COM)\$RTC(R,T,COM), VAR_GRIDIO(R,T,COM,C,S,'IN') -
         GR_ENDFR(R,T,C,COM) * SUM(RTC(R,T,COM2)\$GR_DEMMAP(R,COM2,COM),VAR_GRIDIO(R,T,COM,COM2,S,'IN'))) -
       (GR_DEMFR(R,T,C,S)*SUM(GR_GMAPC(R,NRG_GRID,COM)\$(NOT GR_ADO(R,T,COM)),VAR_GRIDIO(R,T,'ACT',COM,S,'IN')))\$GR_ENDC(R,NRG_GRID,'NRG'))\$GR_ADO(R,T,C) +
    * Aggregate for withdrawals
      (VAR_GRIDIO(R,T,'ACT',C,S,'IN') -
       SUM(GR_DEMMAP(R,C,COM)\$RTC(R,T,COM),SUM(GR_GMAPC(R,NRG_GRID,COM2)\$RTC(R,T,COM2),VAR_GRIDIO(R,T,COM,COM2,S,'IN'))))\$(NOT GR_ADO(R,T,C))
      =E= 0;

`NOT GR_GENP(R,P)*GR_DEMMAP(R,C,COM)` is `NOT (GR_GENP(R,P)*GR_DEMMAP(R,C,COM))`: GAMS's NOT binds
less tightly than `*` (GAMS operator precedence: `**`, `* /`, `+ -`, relations, NOT, AND, OR).
Returns the number of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_DEMALL(... %SWT%)` (L316);
every term is `%VAR%_X(... %SOW%)` (L330-338, and %cal_red%).

GAMS: powerflo.vda L315-340, v4.9.8.
"""
function eq_gr_demall!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    powerflo_on(tm) || return 0
    x = gralloc_context(tm)
    isempty(x.demfr) && return 0
    powerflo_vars!(tm)
    varc_of = indexby(gset(tm, "RTCS_VARC"), (1, 2, 3))              # (r,t,c) -> RTCS_VARC(r,t,c,s)
    vint_of = indexby(gset(tm, "RTP_VINTYR"), (1, 3, 4))             # (r,t,p) -> RTP_VINTYR(r,v,t,p)
    varf_of = indexby(gset(tm, "RTPCS_VARF"), (1, 2, 3, 4))          # (r,t,p,c) -> RTPCS_VARF(r,t,p,c,ts)
    top_of = indexby(gset(tm, "TOP"), (1, 3, 4))                     # (r,c,io) -> TOP(r,p,c,io)
    prcmap_of = indexby(x.prcmap, (1, 2, 3))                         # (r,p,com) -> GR_PRCMAP(r,p,com,item)
    rs_fr, rtcs_fr, ire_flosum = gparam(tm, "RS_FR"), gparam(tm, "RTCS_FR"), gparam(tm, "IRE_FLOSUM")
    rp_std, rp_ire, rpc_ire, rtc = gset(tm, "RP_STD"), gset(tm, "RP_IRE"), gset(tm, "RPC_IRE"), gset(tm, "RTC")
    no3, no4, no5 = NTuple{3,String}[], NTuple{4,String}[], NTuple{5,String}[]
    n = 0
    tx = eq_periods(tm)
    for (r, t, c) in x.rc_grid, (_, _, _, s) in get(varc_of, (r, t, c), no4)
        ((t,) in tx && haskey(x.demfr, (r, t, c, s))) || continue    # RC_GRID(%R_T%,C), $GR_DEMFR(R,T,C,S) (EPS is true, G3)
        off(r, t, s) && continue                                     # RTS(S), L316 (M1.3 change 67)
        demfr = gv(x.demfr, (r, t, c, s))
        ado = (r, t, c) in x.ado
        for (_, g, _) in get(x.gmapc_by_13, (r, c), no3)             # GR_GMAPC(R,NRG_GRID,C)
            endc_nrg = (r, g, "NRG") in x.endc
            for sow in sw_rows(tm, t)   # %SWT% (L316)
                set_sow!(tm, sow)
                lhs = JuMP.AffExpr(0.0)
                if ado
                    # Net injection (L318-324)
                    for (_, _, com) in get(x.endc_by_12, (r, g), no3), (_, p, _, _) in get(top_of, (r, com, "OUT"), no4)
                        (r, p) in rp_std || continue
                        genp = (r, p) in x.genp
                        (genp && (r, c, com) in x.demmap) && continue    # $(NOT GR_GENP(R,P)*GR_DEMMAP(R,C,COM))
                        fac = GZERO
                        for (_, _, _, item) in get(prcmap_of, (r, p, com), no4)
                            fac = fac + gv(x.genmap, (r, p, item)) * gv(x.genfr, (r, t, c, item))
                        end
                        fac = fac - gv(x.endfr, (r, t, c, com)) * (1 + gv(x.endfr, (r, t, com, com))) - gif(demfr, genp && endc_nrg)
                        for (_, v, _, _) in get(vint_of, (r, t, p), no4), (_, _, _, _, ts) in get(varf_of, (r, t, p, com), no5)
                            haskey(rs_fr, (r, s, ts)) || continue
                            cal_nored!(lhs, tm, gv(rs_fr, (r, s, ts)) * (1 + gv(rtcs_fr, (r, t, com, s, ts))) * fac, r, v, t, p, com, ts)
                        end
                    end
                    # Exports (L325-331)
                    for (_, p, com, item) in get(x.prcmap_of_r, (r,), no4)
                        ((r, p) in rp_ire && (r, p, com, "EXP") in rpc_ire && (r, "NRG", com) in x.algmap &&
                         (r, c, com) in x.allmap) || continue
                        fac = gv(x.genmap, (r, p, item)) *
                              (gv(x.endfr, (r, t, c, com)) + gif(demfr, endc_nrg) - gv(x.genfr, (r, t, c, item)))
                        for (_, v, _, _) in get(vint_of, (r, t, p), no4), (_, _, _, _, ts) in get(varf_of, (r, t, p, com), no5)
                            haskey(rs_fr, (r, s, ts)) || continue
                            f = (1 + gv(ire_flosum, (r, t, p, com, ts, "EXP", com, "IN"))) * gv(rs_fr, (r, s, ts))
                            gr_trade!(lhs, tm, fac * f, r, v, t, p, com, ts, "EXP")
                        end
                    end
                    # Net demand shares (L332-335)
                    for (_, _, com) in get(x.dem_by_12, (r, c), no3)
                        (r, t, com) in rtc || continue
                        addterm!(lhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, com, c, s, "IN")
                        e = gv(x.endfr, (r, t, c, com))
                        for (_, com2, _) in get(x.dem_by_13, (r, com), no3)
                            (r, t, com2) in rtc && addterm!(lhs, -e, tm, "VAR_GRIDIO", r, t, com, com2, s, "IN")
                        end
                    end
                    if endc_nrg
                        for (_, _, com) in get(x.gmapc_by_12, (r, g), no3)
                            (r, t, com) in x.ado || addterm!(lhs, -demfr, tm, "VAR_GRIDIO", r, t, "ACT", com, s, "IN")
                        end
                    end
                else
                    # Aggregate for withdrawals (L336-338)
                    addterm!(lhs, GNum(1.0), tm, "VAR_GRIDIO", r, t, "ACT", c, s, "IN")
                    for (_, _, com) in get(x.dem_by_12, (r, c), no3)
                        (r, t, com) in rtc || continue
                        for (_, _, com2) in get(x.gmapc_by_12, (r, g), no3)
                            (r, t, com2) in rtc && addterm!(lhs, GNum(-1.0), tm, "VAR_GRIDIO", r, t, com, com2, s, "IN")
                        end
                    end
                end
                gconstraint!(tm, eqtag(tm, "EQ_GR_DEMALL"), swt(tm, (r, t, c, s, g), t), "E", lhs, JuMP.AffExpr(0.0)) === nothing || (n += 1)
            end
        end
    end
    return n
end

"""
    eq_gr_xbnd!(tm) -> Int

EQ_GR_XBND, the bound on the net imports into or exports from grid J (equ_ext.vda L101), one row
for each region R and period T with GR_XBND(R,T), each grid J with an electricity node in R
(GR_GRID(J,R,'ACT'), powerflo.vda L225), each direction IE and each of R's finest timeslices S:

    EQ_GR_XBND(R,T,J,IE,RTS(S))\$(FINEST(R,S)\$GR_GRID(J,R,'ACT')\$GR_XBND(R,T))..
      SUM((GR_GRID(J,R,C),GR_DEMMAP(R,C,COM))\$(RTC(R,T,COM)\$RC_GRID(R,T,C)), PROD(XPT(IE),-1) *
        (VAR_GRIDIO(R,T,COM,C,S,'IN')\$GR_ALGMAP(R,'NRG',COM) - VAR_GRIDIO(R,T,COM,C,S,'OUT')))
      =L=
      SUM((GR_GRID(J,R,C),TOP_IRE(R,C,ALL_R,COM,P))\$((NOT SAMEAS(R,ALL_R))\$RC_GRID(R,T,C)),
        SUM(V\$COEF_VNT(R,T,P,V), COEF_VNT(R,T,P,V) * PRC_CAPACT(R,P) * GR_XBND(R,T) * G_YRFR(R,S) *
          (VAR_NCAP(R,V,P)\$TT(V)+NCAP_PASTI(R,V,P)\$PASTYEAR(V)))\$PRC_CAP(R,P) +
        SUM((REG(ALL_R),V)\$COEF_VNT(REG,T,P,V), COEF_VNT(REG,T,P,V) * PRC_CAPACT(REG,P) * GR_XBND(R,T) * G_YRFR(R,S) *
          (VAR_NCAP(REG,V,P)\$TT(V)+NCAP_PASTI(REG,V,P)\$PASTYEAR(V))\$PRC_CAP(REG,P))\$(NOT PRC_CAP(R,P)))\$XPT(IE) +
      SUM((TOP_IRE(ALL_R,COM,R,C,P),GR_GRID(J,R,C))\$((NOT SAMEAS(R,ALL_R))\$RC_GRID(R,T,C)),
        [the same two capacity terms])\$IMP(IE);

The right-hand side is a share GR_XBND of the capacity of the lines that leave (exports) or enter
(imports) R's grid nodes from another region: the line's capacity in R if it has one there
(PRC_CAP(R,P)), else its capacity in the other region if that is an internal region (REG). TT is
an alias of MILESTONYR (initmty.mod L94); a past investment (PASTYEAR) is a constant. RTS(S) is S
(timslice.mod L31-40 without DYNTS). The capacity sums run once per TOP_IRE record, as GAMS sums
them. In a stepped run %R_T% is `R,SUBT(T)` (`eq_periods`). The grid note's formulation (TIMES-Grid-Features
§2.4) has only the line's capacity in R: docs/discrepancies.md D44. Returns the number of rows.

The SOW tags (sow_tags.jl): the row is `%EQ%_GR_XBND(... %SWT%)` (L343); the
grid flows are `%VAR%_GRIDIO(... %SOW%)` (L346) and the capacity
`%VARV%_NCAP(R,V,P %SWS%)` (L351-358, `at = v`).

GAMS: powerflo.vda L342-359, v4.9.8.
"""
function eq_gr_xbnd!(tm)
    off = rts_off(tm)                    # RTS(S): S+NORTS(R,T,S) with dynamic timeslices (M1.3 change 67)
    powerflo_on(tm) || return 0
    d = tm.data
    xbnd = gparam_opt(d, "GR_XBND", 2)
    isempty(xbnd) && return 0
    powerflo_vars!(tm)
    x = gralloc_context(tm)
    grid_of_r = indexby(gset_opt(d, "GR_GRID", 3), (2,))            # (r,) -> GR_GRID(j,r,c)
    finest_of_r = indexby(gset(tm, "FINEST"), (1,))                  # (r,) -> FINEST(r,s)
    exp_of = indexby(gset(tm, "TOP_IRE"), (1, 2))                    # (r,c) -> TOP_IRE(r,c,all_r,com,p)
    imp_of = indexby(gset(tm, "TOP_IRE"), (3, 4))                    # (r,c) -> TOP_IRE(all_r,com,r,c,p)
    vnt_of = indexby(gparam(tm, "COEF_VNT"), (1, 2, 3))              # (r,t,p) -> COEF_VNT(r,t,p,v)
    coef_vnt, capact, yrfr, pasti = gparam(tm, "COEF_VNT"), gparam(tm, "PRC_CAPACT"), gparam(tm, "G_YRFR"), gparam(tm, "NCAP_PASTI")
    prc_cap, reg, rtc = gset(tm, "PRC_CAP"), gset(tm, "REG"), gset(tm, "RTC")
    milestonyr, pastyear, xpt, imp = gset(tm, "MILESTONYR"), gset(tm, "PASTYEAR"), gset(tm, "XPT"), gset(tm, "IMP")
    ie_set = gset(tm, "IE").members
    no2, no3, no4, no5 = NTuple{2,String}[], NTuple{3,String}[], NTuple{4,String}[], NTuple{5,String}[]
    # SUM(V$COEF_VNT(Q,T,P,V), COEF_VNT(Q,T,P,V) * PRC_CAPACT(Q,P) * GR_XBND(R,T) * G_YRFR(R,S) *
    #   (VAR_NCAP(Q,V,P)$TT(V)+NCAP_PASTI(Q,V,P)$PASTYEAR(V))), with Q = R or REG
    function capacity!(rhs, q, t, p, k)
        for (_, _, _, v) in get(vnt_of, (q, t, p), no4)
            c = gv(coef_vnt, (q, t, p, v)) * gv(capact, (q, p)) * k
            (v,) in milestonyr && addterm!(rhs, c, tm, "VAR_NCAP", q, v, p; at=v)   # %VARV%_NCAP(R,V,P %SWS%) (L351-358)
            (v,) in pastyear && addconst!(rhs, c * gv(pasti, (q, v, p)))
        end
        return rhs
    end
    # the two capacity terms of one line P between R and ALL_R
    function line!(rhs, r, allr, t, p, k)
        if (r, p) in prc_cap
            capacity!(rhs, r, t, p, k)
        elseif (allr,) in reg && (allr, p) in prc_cap
            capacity!(rhs, allr, t, p, k)
        end
        return rhs
    end
    n = 0
    tx = eq_periods(tm)
    for ((r, t), _) in sort(collect(xbnd.values); by=first)        # $GR_XBND(R,T)
        (t,) in tx || continue                                       # %R_T%: SUBT in a stepped run (maindrv.mod L38-40)
        for (j, _, a) in get(grid_of_r, (r,), no3)
            a == "ACT" || continue                                    # $GR_GRID(J,R,'ACT')
            nodes = [c for (jj, _, c) in get(grid_of_r, (r,), no3) if jj == j && (r, t, c) in x.rc_grid]
            for (ie,) in ie_set, (_, s) in get(finest_of_r, (r,), no2)
                off(r, t, s) && continue                             # RTS(S), L343 (M1.3 change 67)
                sgn = (ie,) in xpt ? GNum(-1.0) : GNum(1.0)            # PROD(XPT(IE),-1)
                k = gv(xbnd, (r, t)) * gv(yrfr, (r, s))
                for sow in sw_rows(tm, t)   # %SWT% (L343)
                    set_sow!(tm, sow)
                    lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
                    for c in nodes, (_, _, com) in get(x.dem_by_12, (r, c), no3)
                        (r, t, com) in rtc || continue
                        (r, "NRG", com) in x.algmap && addterm!(lhs, sgn, tm, "VAR_GRIDIO", r, t, com, c, s, "IN")
                        addterm!(lhs, -sgn, tm, "VAR_GRIDIO", r, t, com, c, s, "OUT")
                    end
                    for c in nodes
                        if (ie,) in xpt                                   # TOP_IRE(R,C,ALL_R,COM,P), exports
                            for (_, _, allr, _, p) in get(exp_of, (r, c), no5)
                                allr == r || line!(rhs, r, allr, t, p, k)
                            end
                        end
                        if (ie,) in imp                                   # TOP_IRE(ALL_R,COM,R,C,P), imports
                            for (allr, _, _, _, p) in get(imp_of, (r, c), no5)
                                allr == r || line!(rhs, r, allr, t, p, k)
                            end
                        end
                    end
                    gconstraint!(tm, eqtag(tm, "EQ_GR_XBND"), swt(tm, (r, t, j, ie, s), t), "L", lhs, rhs) === nothing || (n += 1)
                end
            end
        end
    end
    return n
end
