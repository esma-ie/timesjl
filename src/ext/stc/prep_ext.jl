# M1.3 change 71: the stochastic extension's preprocessing, prep_ext.stc, $BATINCLUDEd by preppm.mod
# L216 (`$IFI %STAGES% == YES`) before the other extensions' prep_ext files (L217, `prep_ext!`):
# the uncertain attributes interpolated (prepparm.gms, fillparm.gms: `prepparm!`, `fillparm!`),
# recurrin.stc MXPAR (compile time only: recurrin.jl), the cumulative commodity limits moved from
# the BOH and EOH labels, the tradeoff objectives OBJZ and OBJ1 as user constraints, the counter
# SW_PARM, and the default upper limits of the user constraints that only a SOW bounds.
#
# GAMS: prep_ext.stc L1-56, v4.9.8 (the same as v4.9.7).
#
# Index sets: R is REG, ALL_R is ALL_REG, T is MILESTONYR, P is PRC, C is COM, S and TS are ALL_TS,
# BD is BND_TYPE (LO, FX, UP), L and LIM are LIM (with N), J the steps 1-999, WW is ALLSOW
# (initmty.stc L22), UC_N and UCN the user constraints (OBJZ and OBJ1 among them, initmty.stc L19),
# BOHYEAR the label BOH and the years, EOHYEAR those and EOH, ALLYEAR and LL the years (initsys.mod
# L40-59). `BOHYEAR+BEOH(BOHYEAR)` leads along BOHYEAR by BEOH (1 for BOH, -1 for EOH, 0 otherwise;
# initsys.mod L45). Comparisons treat EPS as 0 (G12), `$` and a loop's condition as present (G3);
# `NOT x` is false for EPS (G25); `$=` assigns where the right side is nonzero or EPS (G24); a
# statement reads the values from before it (G11). `$IF DEFINED x` is read as x having records (G35),
# as preppm.jl does for DAM_COST (U10).
#
# Compile-time only, so nothing to run: L23 (recurrin.stc MXPAR, `mxpar_stc`) and L39-40 (`PARAMETER
# DAM_COST //;` under S_DAM_COST DEFINED and the reverse: empty data statements that make the other
# symbol DEFINED for eqmain.mod L262 and the stochastic equations, change 74).
#
# Left to change 72 (they need the event tree of stages.stc): the uncertain attributes copied down the
# tree, and the multipliers the MX macros read (RTP_SAFS, RCS_SSFR, stages.stc). Read after the ppm
# checkpoint by other files: RP_FFSGG (L34) at ppm_ext.vda L76-83, still refused there
# (`ppm_ext_unported`).

"""
    prep_ext_stc!(st::InterpState) -> st

prep_ext.stc on the state of `st.tm` after `preppm!`, with the scratch of the interpolation macros
carried in `st` from preppm.mod to prep_ext.vda, as GAMS leaves it.

GAMS: prep_ext.stc L10-56, v4.9.8.
"""
function prep_ext_stc!(st::InterpState)
    tm = st.tm
    d = tm.data
    foreach(l -> register_uel!(d, l), ("0", "NET", "PRD", "LO", "UP", "N", "LHS", "UCN", "OBJZ", "OBJ1", "ANNUAL"))
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    tset = Set(T)
    reg = Set(k[1] for k in gset(tm, "REG").keys)
    rtp = gset(tm, "RTP").members
    one = k -> true
    ge0 = (x, k) -> x >= 0                                      # 'GE 0'
    P1, PE = GNum(1.0), GEPS                                    # %7: 1 (a bound), EPS

    # --- L9-21: interpolation of the uncertain attributes ------------------------------------------
    # L10: $BATINCLUDE fillparm S_COM_PROJ 'R' 'C,J,WW' ",'0','0','0'" MILESTONYR 1 'GE 0'
    fillparm!(st, "S_COM_PROJ", "R", "C,J,WW", pd(",'0','0','0'"), T, one, ge0)
    # L11: $BATINCLUDE fillparm S_COM_TAX 'R' 'C,S,COM_VAR,CUR,J,WW' "" MILESTONYR 1 'GE 0'
    fillparm!(st, "S_COM_TAX", "R", "C,S,COM_VAR,CUR,J,WW", pd(""), T, one, ge0)
    # L12: $BATINCLUDE fillparm S_NCAP_COST 'R' 'P,J,WW' ",'0','0','0'" MILESTONYR 1 'GE 0'
    fillparm!(st, "S_NCAP_COST", "R", "P,J,WW", pd(",'0','0','0'"), T, one, ge0)
    # L13: $BATINCLUDE prepparm S_CAP_BND 'R' 'P,BD,J,WW' ",'0'" MILESTONYR 'RTP(R,MILESTONYR,P)' 1
    prepparm!(st, "S_CAP_BND", "R", "P,BD,J,WW", pd(",'0'"), T, k -> (k[1], k[2], k[3]) in rtp, P1)
    # L14: $BATINCLUDE prepparm S_UC_RHSRT 'ALL_R,UC_N' 'L,J,WW' ",'0'" MILESTONYR 1 1
    prepparm!(st, "S_UC_RHSRT", "ALL_R,UC_N", "L,J,WW", pd(",'0'"), T, one, P1)
    # L15: $BATINCLUDE prepparm S_UC_RHSRTS 'ALL_R,UC_N' 'TS,L,J,WW' "" MILESTONYR 1 1
    prepparm!(st, "S_UC_RHSRTS", "ALL_R,UC_N", "TS,L,J,WW", pd(""), T, one, P1)
    # L16: $BATINCLUDE prepparm S_UC_RHST 'UC_N' 'L,J,WW' ",'0','0'" MILESTONYR 1 1
    prepparm!(st, "S_UC_RHST", "UC_N", "L,J,WW", pd(",'0','0'"), T, one, P1)
    # L17: $BATINCLUDE prepparm S_UC_RHSTS 'UC_N' 'TS,L,J,WW' ",'0'" MILESTONYR 1 1
    prepparm!(st, "S_UC_RHSTS", "UC_N", "TS,L,J,WW", pd(",'0'"), T, one, P1)
    # L18: $IF DEFINED S_DAM_COST $BATINCLUDE prepparm S_DAM_COST R 'C,CUR,J,WW' ",'0'" MILESTONYR 1 EPS 3
    hasdata(tm, "S_DAM_COST", 6) && prepparm!(st, "S_DAM_COST", "R", "C,CUR,J,WW", pd(",'0'"), T, one, PE; iebd=3)
    # L19: $IF DEFINED S_FLO_FUNC $BATINCLUDE fillparm S_FLO_FUNC R 'P,CG,CG2,J,WW' ",'0'" MILESTONYR 1 'GE 0'
    ffunc = hasdata(tm, "S_FLO_FUNC", 7)
    ffunc && fillparm!(st, "S_FLO_FUNC", "R", "P,CG,CG2,J,WW", pd(",'0'"), T, one, ge0)
    # L20: $IF DEFINED S_NCAP_AFS $BATINCLUDE fillparm S_NCAP_AFS R 'P,TS,J,WW' ",'0','0'" MILESTONYR 1 'GE 0'
    hasdata(tm, "S_NCAP_AFS", 6) && fillparm!(st, "S_NCAP_AFS", "R", "P,TS,J,WW", pd(",'0','0'"), T, one, ge0)
    # L21: $IF DEFINED S_COM_FR $BATINCLUDE fillparm S_COM_FR R 'C,TS,J,WW' ",'0','0'" MILESTONYR 1 'GE 0'
    hasdata(tm, "S_COM_FR", 6) && fillparm!(st, "S_COM_FR", "R", "C,TS,J,WW", pd(",'0','0'"), T, one, ge0)
    # L23: $BATINCLUDE recurrin.stc MXPAR: compile time only (`mxpar_stc`)

    # --- L25-31: commodities in cumulative constraints, the tax objective OBJ1 ---------------------
    cum_stc!(tm)
    # L31: LOOP((R,T,C,S,COM_VAR,CUR,J,WW)$S_COM_TAX(R,T,C,S,COM_VAR,CUR,J,WW),
    #        UC_COM('OBJ1',COM_VAR,'LHS',R,'0',C,ANNUAL,'UCN')=1)
    com, ts, comvar, cur = (Set(k[1] for k in gset(tm, n).keys) for n in ("COM", "ALL_TS", "COM_VAR", "CUR"))
    annual = [k[1] for k in gset(tm, "ANNUAL").keys]
    uc_com = gvalues(tm, "UC_COM", 8)
    for k in keys(gvalues(tm, "S_COM_TAX", 8))
        (k[1] in reg && k[2] in tset && k[3] in com && k[4] in ts && k[5] in comvar && k[6] in cur) || continue
        foreach(a -> (uc_com[("OBJ1", k[5], "LHS", k[1], "0", k[3], a, "UCN")] = 1.0), annual)
    end
    gput!(tm, "UC_COM", uc_com)

    # L34: $IF DEFINED S_FLO_FUNC OPTION RP_FFSGG <= S_FLO_FUNC   (the projection on R, P, CG, CG)
    if ffunc
        cg = Set(k[1] for k in gset(tm, "COM_GRP").keys)
        prc = Set(k[1] for k in gset(tm, "PRC").keys)
        ff = Set{NTuple{4,String}}((k[1], k[3], k[4], k[5]) for k in keys(gvalues(tm, "S_FLO_FUNC", 7))
                                   if k[1] in reg && k[3] in prc && k[4] in cg && k[5] in cg)
        gput!(tm, "RP_FFSGG", ff)
    end

    # L37: LOOP((R,T,P,BD,J,WW)$S_CAP_BND(R,T,P,BD,J,WW),RTP_VARP(R,T,P) = YES)
    bd = Set(k[1] for k in gset(tm, "BD").keys)
    rtp_varp = gmembers(tm, "RTP_VARP", 3)
    for k in keys(gvalues(tm, "S_CAP_BND", 6))
        (k[1] in reg && k[2] in tset && k[4] in bd) && push!(rtp_varp, (k[1], k[2], k[3]))
    end
    gput!(tm, "RTP_VARP", rtp_varp)
    # L39-40: compile time only (empty data statements of DAM_COST and S_DAM_COST)

    # --- L42-56: the tradeoff objectives as user constraints, SW_PARM, default RHS -----------------
    uc_flags_stc!(tm)
    return st
end

"""
    prep_ext_stc_writes() -> Vector{String}

The symbols prep_ext.stc L10-56 assigns, for the layer-1 lists of the steps before it in the init -> prep
segment (`preppm_symbols`): the uncertain attributes, S_COM_CUM and its sources, UC_COM (L31), RP_FFSGG
(L34), RTP_VARP (L37), RC_CUMCOM (L30), the UC flags and limits of L43-56, and SW_PARM.

GAMS: prep_ext.stc L10-56, v4.9.8.
"""
prep_ext_stc_writes() = ["S_COM_PROJ", "S_COM_TAX", "S_NCAP_COST", "S_CAP_BND", "S_UC_RHSRT", "S_UC_RHSRTS", "S_UC_RHST",
                         "S_UC_RHSTS", "S_DAM_COST", "S_FLO_FUNC", "S_NCAP_AFS", "S_COM_FR", "S_COM_CUM", "S_COM_CUMNET",
                         "S_COM_CUMPRD", "RC_CUMCOM", "UC_COM", "RP_FFSGG", "RTP_VARP", "UC_R_SUM", "UC_R_EACH", "UC_T_SUM",
                         "UC_RHS", "SW_PARM", "UC_RHSR", "UC_RHST", "UC_RHSRT", "UC_RHSTS", "UC_RHSRTS", "UC_DYNBND"]

"""
    cum_stc!(tm) -> tm

prep_ext.stc L25-30: the uncertain cumulative commodity limits S_COM_CUMNET and S_COM_CUMPRD moved
from the BOH and EOH labels into S_COM_CUM, as ppmain.mod L1024-1026 does for COM_CUMNET and
COM_CUMPRD; an EPS lower limit dropped; RC_CUMCOM marked.

GAMS: prep_ext.stc L25-30, v4.9.8.
"""
function cum_stc!(tm)
    member(s) = Set(k[1] for k in gset(tm, s).keys)
    reg, com, allyear, bd = member("REG"), member("COM"), member("ALLYEAR"), member("BD")
    bohs, eohs = [k[1] for k in gset(tm, "BOHYEAR").keys], [k[1] for k in gset(tm, "EOHYEAR").keys]
    bohset, eohset = Set(bohs), Set(eohs)
    beoh = gvalues(tm, "BEOH", 1)
    bax, eax = OrdAxis(bohs), OrdAxis(eohs)
    # BOHYEAR+BEOH(BOHYEAR), EOHYEAR+BEOH(EOHYEAR): no element when the lead leaves the set
    sb(y) = lead(bax, y, glead(Float64(gv(beoh, (y,)))))
    se(y) = lead(eax, y, glead(Float64(gv(beoh, (y,)))))
    cum = gvalues(tm, "S_COM_CUM", 8)
    # L26: S_COM_CUM(R,'NET',ALLYEAR(BOHYEAR+BEOH(BOHYEAR)),LL(EOHYEAR+BEOH(EOHYEAR)),C,BD,J,WW) $= S_COM_CUMNET(R,BOHYEAR,EOHYEAR,C,BD,J,WW)
    # L27: the same for 'PRD' from S_COM_CUMPRD
    # Several source records can land on one target (BOH and the first year as a start; EOH and the last year, or
    # BOH and the first year, as an end: EOHYEAR holds BOH too, initsys.mod L44). GAMS takes the records in the order
    # of the source's domain, (R,BOHYEAR,EOHYEAR,C,BD,J,ALLSOW) (initmty.stc L44-45), and the last one that lands on
    # a target gives it its value, over a record already there as well (G118; run on GAMS for these two lines, M1.3
    # change 80). Records on one target share R, C, BD, J and WW, so the order between them is the position of the
    # start in BOHYEAR, then of the end in EOHYEAR: the moved records are sorted by these before they are written.
    # The place in the set is GAMS's record order because both sets are in label entry order: GAMS refuses the leads
    # of L26-27 with compile error 198 ("Set used in 'ord' or lag is not ordered") when BOHYEAR or EOHYEAR is not,
    # and v4.9.8 has no $OFFORDER (run on GAMS by the second reader: a label entered earlier in a dummy set).
    for (v, n) in (("NET", "S_COM_CUMNET"), ("PRD", "S_COM_CUMPRD"))
        put = Tuple{Int,Int,NTuple{8,String},Float64}[]
        for (k, x) in gvalues(tm, n, 7)
            (k[1] in reg && k[2] in bohset && k[3] in eohset && k[4] in com && k[5] in bd) || continue
            b, e = sb(k[2]), se(k[3])
            (b !== nothing && e !== nothing && b in allyear && e in allyear) || continue
            push!(put, (bax.pos[k[2]], eax.pos[k[3]], (k[1], v, b, e, k[4], k[5], k[6], k[7]), x))
        end
        sort!(put; by=q -> (q[1], q[2]))
        foreach(q -> (cum[q[3]] = q[4]), put)                         # $=: every record, EPS too (G24)
    end
    # L28: OPTION CLEAR=S_COM_CUMPRD,CLEAR=S_COM_CUMNET
    gput!(tm, "S_COM_CUMNET", Dict{NTuple{7,String},Float64}())
    gput!(tm, "S_COM_CUMPRD", Dict{NTuple{7,String},Float64}())
    # L29: S_COM_CUM(R,COM_VAR,ALLYEAR,LL,C,'LO',J,WW)$((S_COM_CUM(...,'LO',J,WW) EQ 0)$S_COM_CUM(...,'LO',J,WW)) = 0
    #      (an EPS lower limit, stored as 0.0, is removed)
    filter!(((k, x),) -> !(k[6] == "LO" && x == 0.0), cum)
    gput!(tm, "S_COM_CUM", cum)
    # L30: RC_CUMCOM(R,COM_VAR,ALLYEAR,LL,C) $= SUM((BD,J,WW)$S_COM_CUM(R,COM_VAR,ALLYEAR,LL,C,BD,J,WW),YES)
    rccum = gmembers(tm, "RC_CUMCOM", 5)
    foreach(k -> (k[1] in reg && k[6] in bd) && push!(rccum, (k[1], k[2], k[3], k[4], k[5])), keys(cum))
    gput!(tm, "RC_CUMCOM", rccum)
    return tm
end

"""
    uc_flags_stc!(tm) -> tm

prep_ext.stc L42-56: the tradeoff objectives OBJZ and OBJ1 summed over the regions (UC_R_SUM; OBJZ
also by region, UC_R_EACH) and the periods (UC_T_SUM: OBJZ in every period, OBJ1 in the first); the
'N' limit -1 of a user constraint that S_UCOBJ weights and that has none; SW_PARM, the number of
uncertain records of the attributes that make the model stochastic; an upper limit of INF for a
user constraint whose deterministic UP limit is absent while some SOW limits it; and OBJ1 a dynamic
bound (UC_DYNBND 'N').

GAMS: prep_ext.stc L42-56, v4.9.8.
"""
function uc_flags_stc!(tm)
    reg = [k[1] for k in gset(tm, "REG").keys]
    rset = Set(reg)
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    tset = Set(T)
    miyr_1 = [k[1] for k in gset(tm, "MIYR_1").keys]
    ucn = Set(k[1] for k in gset(tm, "UC_N").keys)
    lim = Set(k[1] for k in gset(tm, "LIM").keys)
    ts = Set(k[1] for k in gset(tm, "ALL_TS").keys)
    addm!(n, f) = (s = gmembers(tm, n, length(first(f))); foreach(k -> push!(s, k), f); gput!(tm, n, s))
    # L43: UC_R_SUM(R,'OBJZ') = YES; UC_R_EACH(R,'OBJZ') = YES; UC_R_SUM(R,'OBJ1') = YES
    addm!("UC_R_SUM", [(r, u) for r in reg for u in ("OBJZ", "OBJ1")])
    addm!("UC_R_EACH", [(r, "OBJZ") for r in reg])
    # L44: UC_T_SUM(R,'OBJZ',T) = YES; UC_T_SUM(R,'OBJ1',MIYR_1) = YES
    addm!("UC_T_SUM", vcat([(r, "OBJZ", t) for r in reg for t in T], [(r, "OBJ1", t) for r in reg for t in miyr_1]))
    # L45: LOOP((UC_N,WW)$S_UCOBJ(UC_N,WW),UC_RHS(UC_N,'N')$(NOT UC_RHS(UC_N,'N')) = -1)
    uc_rhs = gvalues(tm, "UC_RHS", 2)
    for k in keys(gvalues(tm, "S_UCOBJ", 2))
        k[1] in ucn || continue
        haskey(uc_rhs, (k[1], "N")) || (uc_rhs[(k[1], "N")] = -1.0)   # NOT EPS is false (G25)
    end
    # L47: SW_PARM = CARD(S_COM_PROJ) + CARD(S_CAP_BND) + CARD(S_COM_CUMPRD) + CARD(S_COM_CUMNET)
    #      (S_COM_CUMPRD and S_COM_CUMNET are empty since L28)
    # L48: SW_PARM = SW_PARM + CARD(S_CM_CONST) + CARD(S_CM_MAXC)
    #      (CARD counts every record, EPS too; the dimensions are initmty.stc L42-45, L58-59)
    card((n, N)) = length(gparam_opt(tm.data, n, N).keys)
    sw_parm = sum(card, (("S_COM_PROJ", 5), ("S_CAP_BND", 6), ("S_COM_CUMPRD", 7), ("S_COM_CUMNET", 7), ("S_CM_CONST", 3), ("S_CM_MAXC", 4)))
    gput!(tm, "SW_PARM", sw_parm == 0 ? Dict{Tuple{},Float64}() : Dict{Tuple{},Float64}(() => Float64(sw_parm)))
    # L50-55: X(...,'UP')$((NOT X(...,'UP'))$SUM((LIM,J,WW)$S_X(...,LIM,J,WW),1)) = INF
    #   (NOT EPS is false, G25: an EPS UP limit stays; the SUM reads S_X after its interpolation at L14-17)
    function inf_up!(name, sname, N, ok)
        x = name == "UC_RHS" ? uc_rhs : gvalues(tm, name, N)
        for k in keys(gvalues(tm, sname, N + 2))
            (ok(k) && k[N] in lim) || continue
            u = (k[1:N-1]..., "UP")
            haskey(x, u) || (x[u] = Inf)
        end
        gput!(tm, name, x)
    end
    inf_up!("UC_RHS", "S_UC_RHS", 2, k -> k[1] in ucn)                                                  # L50
    inf_up!("UC_RHSR", "S_UC_RHSR", 3, k -> k[1] in rset && k[2] in ucn)                                # L51
    inf_up!("UC_RHST", "S_UC_RHST", 3, k -> k[1] in ucn && k[2] in tset)                                # L52
    inf_up!("UC_RHSRT", "S_UC_RHSRT", 4, k -> k[1] in rset && k[2] in ucn && k[3] in tset)              # L53
    inf_up!("UC_RHSTS", "S_UC_RHSTS", 4, k -> k[1] in ucn && k[2] in tset && k[3] in ts)                # L54
    inf_up!("UC_RHSRTS", "S_UC_RHSRTS", 5, k -> k[1] in rset && k[2] in ucn && k[3] in tset && k[4] in ts)   # L55
    # L56: UC_DYNBND('OBJ1','N')=YES
    addm!("UC_DYNBND", [("OBJ1", "N")])
    return tm
end
