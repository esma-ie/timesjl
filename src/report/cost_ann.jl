# The annual investment, decommissioning and fixed costs of the reports: CST_INVC, CST_INVX, CST_DECC,
# CST_FIXC and CST_FIXX (M1.6 change 9: docs/m16-plan.md, "The changes", row 9).
#
# GAMS: cost_ann.rpt L15-123, v4.9.8 (the statements are L15-121). The marginal costs of trade, L124-161,
# are change 10 (src/report/cost_ann_ire.jl); the annual variable costs and the rest, L163-209, are change 11.
# L65-73, the investment costs of endogenous technology learning (`$IF NOT %ETL% == YES $GOTO ETLDONE`,
# compared as written: exactly YES), are not translated: `etl=true` is refused. (`run_model` refuses ETL
# before the model is built; a report state read from a GAMS run does not pass there.)
#
# The arguments of the include: `prefix` (%1) and `index2` (the label %2 puts first), by caller, as listed at
# the head of src/report/cost_ann_ire.jl. With a deterministic run both are empty. The other compile-time
# facts are arguments too:
# - `stages`: %STAGES% is YES in any case (`$IFI`, L39-40; the `Yes` of a sensitivity run counts). Then %SIC%
#   at L44 is 1+PASTSUM(R,V,P), else 1. L38 and L40 are `$SETLOCAL` in this file, which reads them itself
#   (G119 is about the files it includes). The `$SET TMP ''` and `$SET X1 ''` of L38 are read from L165 on.
# - `sow`: the members of the set SOW when the file is included, which L39 sums over: the rule for each
#   caller is at the head of src/report/rpt_obj.jl ("The set SOW").
# - %INVLIF% (L81) is ELIFE: `$SETGLOBAL INVLIF ELIFE`, eqobjinv.mod L23. A run file that sets INVLIF is
#   refused by the reader (src/dd/controls.jl).
# %ANNCOST% is not read here: ANNCOST LEV shows as ACL not 0 and RPT_OPT('OBJ','2') of 1 (coef_obj.mod L31).
#
# The paths. CNT (L16) is 1 when RPT_OPT('OBJ','2') rounds to something other than 0, and ACL is not 0 with
# ANNCOST LEV.
# - CNT 0 (the default): L44-63 give the investment costs as annuities over the economic life, L80-85 the
#   decommissioning costs, L92-114 the fixed costs of the years in which the capacity stands.
# - CNT 1, ACL 0: L20-25 spread the discounted investment costs RTP_OBJ evenly over the discounted
#   capacity-years. L32 empties NCAP_YES, so the loops L44, L59 and L80 have no member: there is no
#   CST_DECC. L91 puts OBJ_YES back into NCAP_YES, and L93-114 give the fixed costs, with the
#   part-period correction of L96 and the mean of L98.
# - CNT 1, ACL not 0 (ANNCOST LEV): as above, and L27-30 levelize the fixed costs too, from RTP_NPV. L91 is
#   not run, NCAP_YES and FIL stay empty, and L93 and L110 have no member.
#
# What is carried from one statement to the next.
# - OBJ_YES is added to, not set (L15): it is empty on entry only where eqobjfix.mod L175 cleared it, and
#   eqobjfix.mod L169 jumps over that line when %CTST% is not empty. What it holds is in NCAP_YES after L91
#   and L121.
# - FIL. L47 gives FIL(T) for each member of OBJ_SUMII, and L49 uses what the last member left, while YKK
#   has the years of all of them. An entry of OBJ_ICUR with no member of OBJ_SUMII keeps the FIL of the entry
#   before it; its sums are 0. L54 then makes FIL the residual years PYR_S, for L59 and L110.
# - CSTVPJ (L49-51, L99-103) has no index for the currency: with costs in two currencies the later one
#   overwrites, a zero removing the entry; '2' is left alone where the taxes and subsidies of the
#   vintage year are 0. The same at L61-62, L82 and L111-113, which also overwrite what L55-56 and L106-107 gave.
# - COEF_CAP, the retired share, is set at L17, cleared at L31 only with ACL, turned into the remaining
#   share at L117. The `+EPS` there keeps a record when all is retired: CST_FIXC then becomes EPS, not 0.
# - COEF_RVPT is COEF_CPT (L42) for the residuals of L60; L92 overwrites it for the entries of NCAP_YES only,
#   so L111, for the residuals taken out at L42, still reads COEF_CPT.
# - F, Z and MY_F keep the value of the last pass of a loop.
#
# Where the state comes from. rpt_obj.rpt L1-127 (change 6) leaves NCAP_YES, RTP_CAPVL, RTP_OBJ, RTP_NPV,
# COEF_CRF, SYSINV and VAR_SCAP.L; rptlite.rpt L10-134 (change 4) leaves RPT_OPT without EPS, SYSONE and SYSINV.
# rpt_objc.rpt (change 8) runs in between, and nothing read here comes from it: it writes CNT, PAR_OBJCAP and
# PASTSUM. L16 sets CNT, and L19 clears PAR_OBJCAP before it is read (with CNT 0 it is not read at all).
# PASTSUM is read at L44 only with STAGES, for the past vintages in NCAP_YES too, while L39 clears nothing and
# gives values to the milestone vintages in NCAP_YES only. The past ones are empty at L44 because rpt_obj.rpt
# L118 clears PASTSUM, which its L87 may have filled. rpt_objc.rpt writes PASTSUM for milestone years only (L66,
# L103, L104) and clears it at L128, which no path through the file skips (L90 jumps to L127).
# CSTVPJ and CSTVNT are written in cost_ann.rpt alone and cleared at L105 and L126: they are empty on
# entry; L54-56, which read them as they are found (with CNT 1 L54 is skipped), are followed as written. The rest
# are symbols of the model.
# L126 (change 10) clears OBJ_YES and CSTVNT; L153 clears PAR_OBJCAP, RTP_OBJ, RTP_NPV, COEF_CRF and COEF_RVPT.
#
# Zeros and EPS as in src/report/rpt_obj.jl: `GNum`, an entry of 0.0 in a dictionary is EPS. `=` removes the
# entry when the right-hand side is 0; `$=` leaves it alone.
#
# Divisions (G123). L17, L46, L81 and L84 have no `$` on the divisor. GAMS evaluates each one only where its
# statement gets to it: L17 for the members that pass the `$` on the left, L46 and L81 once for each pass of
# their loop, L84 for each LL that passes the `$` of L82. There a divisor of 0 or EPS is an execution error
# (UNDF, and GAMS goes on), also with a numerator of 0. L21 and L28 have `$PAR_OBJCAP`, which leaves the EPS
# divisor. In all of them this file stops with an error that names the entry, and nowhere else. L92 and L98
# divide by at least 1. Confirmed on GAMS 54.6.1 with L15-123 taken verbatim (G129).
#
# Index names. R, REG: the regions; T: MILESTONYR; V: MODLYEAR; K: EACHYEAR; LL, YEAR: ALLYEAR; LIFE, JOT, AGE:
# one set; J, JJ: one set. Y, K_EOH, PYR_S and FIL are sets of their own. An index narrower than the position it
# is in keeps out the other members. ORD is the place in ALLYEAR or in AGE.

# The members of a one-dimensional set of the state.
_ca_first(s) = Set{String}(k[1] for k in s.keys)

"""
    cost_ann!(st; stages, etl, prefix="", index2=nothing, sow=nothing, counts=nothing) -> st

The annual costs by vintage V and period T: investment costs, investment taxes less subsidies,
decommissioning costs, fixed costs, and fixed taxes less subsidies.

GAMS: cost_ann.rpt L15-123, v4.9.8. `prefix` is %1 and `index2` the label %2 puts first (both or neither);
`stages` is %STAGES% YES in any case, with `sow` the members of the set SOW (L39); `etl=true` (%ETL% YES,
L65-73) is refused. The file header says who passes what, and which state is needed.

What it writes:
- CST_INVC, CST_INVX(R,V,T,P,SYSUC) (L22-25; L44-63): the annual investment costs, and taxes less subsidies,
  split over SYSINV: 'INV', and 'INV+' for the part a hurdle rate adds (COEF_CRF);
- CST_DECC(R,V,T,P) (L78-85): decommissioning and surveillance costs, spread over the life; only with CNT 0;
- CST_FIXC, CST_FIXX(R,V,T,P) (L29-30; L93-119): the annual fixed costs, and taxes less subsidies;
- NCAP_YES, with OBJ_YES added (L121), and the work symbols as L121 leaves them: OBJ_YES, COEF_CAP, CNT,
  PAR_OBJCAP, RTP_OBJ, RTP_NPV, PASTSUM, FIL, COEF_RVPT, YKK, SYSPLIT, CSTVPJ, CSTVNT, OBJ_SUMSI, FIL2,
  MY_FIL2, YKAGE, F, Z, MY_F.

`counts`, when given a dictionary, gets the number of entries each statement was evaluated for, by the line
it starts at ("L17", "L20", "L22", ...); it changes nothing.

It stops with an error where GAMS logs a division by zero (L17, L21, L28, L46, L81, L84; the file header).
The function is not a step of `RPT_STEPS` yet.
"""
function cost_ann!(st::ReportState; stages::Bool, etl::Bool, prefix::AbstractString="",
                   index2::Union{Nothing,AbstractString}=nothing,
                   sow::Union{Nothing,AbstractVector{<:AbstractString},AbstractSet{<:AbstractString}}=nothing,
                   counts::Union{Nothing,AbstractDict}=nothing)
    (prefix == "") == (index2 === nothing) ||
        throw(ArgumentError("cost_ann.rpt is included with both arguments or with neither: prefix=$(repr(prefix)), index2=$(repr(index2))"))
    etl && throw(ArgumentError("cost_ann.rpt L65-73 (`\$IF NOT %ETL% == YES \$GOTO ETLDONE`: the annual investment " *
                               "costs of endogenous technology learning, VAR_IC) are not translated"))
    stages && sow === nothing && throw(ArgumentError("cost_ann.rpt L39 (%STAGES% is YES) sums over the set SOW: give its members as `sow`"))
    sw = index2 === nothing ? () : (String(index2),)             # %2, the first index
    labels = _ro_labels(st)
    lab(s) = get(labels, label_key(s), String(s))
    S(name) = rpt_set(st, name)
    D(name) = _ro_dict(st, name)
    hit!(line, n=1) = (counts === nothing || (counts[line] = get(counts, line, 0) + n); nothing)
    NO1, NO2, NO3 = NTuple{1,String}[], NTuple{2,String}[], NTuple{3,String}[]

    # ---- sets and their order
    T, V, K, Y = _ca_first(S("T")), _ca_first(S("V")), _ca_first(S("K")), _ca_first(S("Y"))
    Ts = [k[1] for k in S("T").keys]                              # the milestone years in order
    K_EOH, PYR_S = _ca_first(S("K_EOH")), _ca_first(S("PYR_S"))
    ORDY = Dict(k[1] => i for (i, k) in enumerate(S("ALLYEAR").keys))    # ORD of a year in ALLYEAR
    AGES = [k[1] for k in S("AGE").keys]
    ORDA = Dict(a => i for (i, a) in enumerate(AGES))             # ORD of an age: LIFE, JOT and AGE are one set
    j1, j2, j3, zero_, FIX = lab("1"), lab("2"), lab("3"), lab("0"), lab("FIX")
    RTP, RTP_CPTYR = S("RTP"), S("RTP_CPTYR")
    cptyr = [k for k in RTP_CPTYR.keys if k[2] in V && k[3] in T]        # RTP_CPTYR(R,V,T,P)
    t_of = _ro_group(cptyr, (1, 2, 4), (3,))                             # (r,v,p) => (t)
    vnt_of = _ro_group((k for k in S("VNT").keys if k[1] in V && k[2] in T), (1,), (2,))    # VNT(V,T): v => (t)
    PRC_RCAP, YK, OPYEAR = S("PRC_RCAP"), S("YK"), S("OPYEAR")
    OBJ_ICUR, OBJ_FCUR = S("OBJ_ICUR").keys, S("OBJ_FCUR").keys
    cur_of = _ro_group(S("RDCUR").keys, (1,), (2,))
    sysinv = [k[1] for k in S("SYSINV").keys]
    # ---- data
    capvl, coef_cpt, obj_crf = D("RTP_CAPVL"), D("COEF_CPT"), D("OBJ_CRF")
    sysone, coef_crf, prc_resid = D("SYSONE"), D("COEF_CRF"), D("PRC_RESID")
    ncap_pasti, m_, yearval = D("NCAP_PASTI"), D("M"), D("YEARVAL")
    obj_disc = D("OBJ_DISC")
    ob_icost, ob_itax, ob_isub = D("OB_ICOST"), D("OB_ITAX"), D("OB_ISUB")
    ob_fom, ob_ftx, ob_fsb = D("OB_FOM"), D("OB_FTX"), D("OB_FSB")
    icost(r, k, p, cur) = _ro_g(ob_icost, (r, p, cur, k))        # the macro OBJ_ICOST(r,y,p,m), coef_obj.mod L157
    itax(r, k, p, cur) = _ro_g(ob_itax, (r, p, cur, k))
    isub(r, k, p, cur) = _ro_g(ob_isub, (r, p, cur, k))
    fom(r, k, p, cur) = _ro_g(ob_fom, (r, p, cur, k))
    ftx(r, k, p, cur) = _ro_g(ob_ftx, (r, p, cur, k))
    fsb(r, k, p, cur) = _ro_g(ob_fsb, (r, p, cur, k))
    resid(r, p) = haskey(prc_resid, (r, zero_, p))               # `$PRC_RESID(R,'0',P)`
    share(u, k) = abs(_ro_g(sysone, (u,)) - _ro_g(coef_crf, k))  # ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR))
    # ---- what the lines write, as the state has it
    N5, N4 = length(sw) + 5, length(sw) + 4
    cst_invc = copy(D(prefix * "CST_INVC"))::Dict{NTuple{N5,String},Float64}
    cst_invx = copy(D(prefix * "CST_INVX"))::Dict{NTuple{N5,String},Float64}
    cst_decc = copy(D(prefix * "CST_DECC"))::Dict{NTuple{N4,String},Float64}
    cst_fixc = copy(D(prefix * "CST_FIXC"))::Dict{NTuple{N4,String},Float64}
    cst_fixx = copy(D(prefix * "CST_FIXX"))::Dict{NTuple{N4,String},Float64}
    ncap_yes = Set{NTuple{3,String}}(S("NCAP_YES").keys)
    par_objcap, pastsum = copy(D("PAR_OBJCAP")), copy(D("PASTSUM"))
    rtp_obj, rtp_npv = copy(D("RTP_OBJ")), copy(D("RTP_NPV"))
    sysplit, fil2, my_fil2 = copy(D("SYSPLIT")), copy(D("FIL2")), copy(D("MY_FIL2"))
    cstvpj, cstvnt = copy(D("CSTVPJ")), copy(D("CSTVNT"))
    ykk = Set{NTuple{3,String}}(S("YKK").keys)
    ykage = Set{NTuple{3,String}}(S("YKAGE").keys)
    f, z, my_f = _ro_scalar(st, "F"), _ro_scalar(st, "Z"), _ro_scalar(st, "MY_F")

    # ---- L15: OBJ_YES(NCAP_YES)=YES;
    obj_yes = Set{NTuple{3,String}}(S("OBJ_YES").keys)
    union!(obj_yes, ncap_yes)
    # ---- L16: OPTION CLEAR=COEF_CAP; CNT=1$ROUND(RPT_OPT('OBJ','2'));
    coef_cap = Dict{NTuple{4,String},Float64}()
    cnt = round(_ro_g(D("RPT_OPT"), (lab("OBJ"), j2)).v, RoundNearestTiesAway) != 0.0
    acl = !iszero(_ro_scalar(st, "ACL"))
    # ---- L17: COEF_CAP(RTP_CPTYR(R,V,T,P))$(NCAP_YES(R,V,P)$PRC_RCAP(R,P)) = VAR_SCAP.L(R,V,T,P)/RTP_CAPVL(R,V,P);
    if !isempty(PRC_RCAP.members)
        scap = rpt_level(st, "VAR_SCAP").values
        for k in cptyr
            (r, v, t, p) = k
            ((r, v, p) in ncap_yes && (r, p) in PRC_RCAP) || continue
            _ro_assign!(coef_cap, k, _ro_div(_ro_g(scap, k), _ro_g(capvl, (r, v, p)), () -> "COEF_CAP$(k): RTP_CAPVL (cost_ann.rpt L17)"))
            hit!("L17")
        end
    end
    keep(k) = 1 - _ro_g(coef_cap, k)                             # 1-COEF_CAP(R,V,T,P)

    # ---- L19-33: levelized annual investment and fixed costs: IF(CNT, ...
    if cnt
        obj_pvt = D("OBJ_PVT")
        empty!(par_objcap)                                       # L19: OPTION CLEAR=PAR_OBJCAP;
        # L20: PAR_OBJCAP(OBJ_ICUR(NCAP_YES(R,V,P),CUR)) = SUM(RTP_CPTYR(R,V,T,P),COEF_CPT(R,V,T,P)*OBJ_PVT(R,T,CUR));
        for k in OBJ_ICUR
            (r, v, p, cur) = k
            (v in V && (r, v, p) in ncap_yes) || continue
            _ro_assign!(par_objcap, k, sum((_ro_g(coef_cpt, (r, v, t, p)) * _ro_g(obj_pvt, (r, t, cur)) for (t,) in get(t_of, (r, v, p), NO1)); init=GZERO))
            hit!("L20")
        end
        # L21: RTP_OBJ(J,R,V,P,CUR)$RTP_OBJ(J,R,V,P,CUR) = (RTP_OBJ(J,R,V,P,CUR)/PAR_OBJCAP(R,V,P,CUR))$PAR_OBJCAP(R,V,P,CUR);
        # L28: the same for RTP_NPV
        function annuity!(x)
            for k in collect(keys(x))
                k[3] in V || continue
                c = _ro_g(par_objcap, (k[2], k[3], k[4], k[5]))
                iszero(c) ? delete!(x, k) :
                    _ro_assign!(x, k, _ro_div(_ro_g(x, k), c, () -> "PAR_OBJCAP$((k[2], k[3], k[4], k[5])) is EPS (cost_ann.rpt L21, L28)"))
            end
        end
        annuity!(rtp_obj)
        # L22-23: %1CST_INVC(%2RTP_CPTYR(R,V,T,P),SYSINV)$NCAP_YES(R,V,P) =
        #    SUM(RDCUR(R,CUR),RTP_OBJ('1',R,V,P,CUR)*COEF_CPT(R,V,T,P)*ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR)));
        # L24-25: %1CST_INVX, the same with RTP_OBJ('2',R,V,P,CUR)
        for (x, j) in ((cst_invc, j1), (cst_invx, j2)), (r, v, t, p) in cptyr
            (r, v, p) in ncap_yes || continue
            for u in sysinv
                _ro_assign!(x, (sw..., r, v, t, p, u), sum((_ro_g(rtp_obj, (j, r, v, p, cur)) * _ro_g(coef_cpt, (r, v, t, p)) * share(u, (r, v, p, cur))
                                                            for (cur,) in get(cur_of, (r,), NO1)); init=GZERO))
            end
            hit!(j == j1 ? "L22" : "L24")
        end
        # L26: IF(ACL,
        if acl
            # L27: PAR_OBJCAP(OBJ_FCUR(NCAP_YES(R,V,P),CUR)) = SUM(RTP_CPTYR(R,V,T,P),COEF_CPT(R,V,T,P)*(1-COEF_CAP(R,V,T,P))*OBJ_PVT(R,T,CUR));
            for k in OBJ_FCUR
                (r, v, p, cur) = k
                (v in V && (r, v, p) in ncap_yes) || continue
                _ro_assign!(par_objcap, k, sum((_ro_g(coef_cpt, (r, v, t, p)) * keep((r, v, t, p)) * _ro_g(obj_pvt, (r, t, cur))
                                                for (t,) in get(t_of, (r, v, p), NO1)); init=GZERO))
                hit!("L27")
            end
            annuity!(rtp_npv)                                    # L28
            # L29: %1CST_FIXC(%2RTP_CPTYR(R,V,T,P))$NCAP_YES(R,V,P) = SUM(RDCUR(R,CUR),RTP_NPV('1',R,V,P,CUR)*COEF_CPT(R,V,T,P)*(1-COEF_CAP(R,V,T,P)));
            # L30: %1CST_FIXX, the same with RTP_NPV('2',R,V,P,CUR)
            for (x, j) in ((cst_fixc, j1), (cst_fixx, j2)), (r, v, t, p) in cptyr
                (r, v, p) in ncap_yes || continue
                _ro_assign!(x, (sw..., r, v, t, p), sum((_ro_g(rtp_npv, (j, r, v, p, cur)) * _ro_g(coef_cpt, (r, v, t, p)) * keep((r, v, t, p))
                                                         for (cur,) in get(cur_of, (r,), NO1)); init=GZERO))
                hit!(j == j1 ? "L29" : "L30")
            end
            empty!(coef_cap)                                     # L31: OPTION CLEAR=COEF_CAP);
        end
        empty!(ncap_yes)                                         # L32: OPTION CLEAR=NCAP_YES;
    end

    # ---- L38-40: $SET TMP '' SET X1 '' SETLOCAL SIC 1; with %STAGES% YES (`$IFI`), SIC is 1+PASTSUM(R,V,P) and
    #   L39: PASTSUM(NCAP_YES(R,T,P)) = SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW));
    if stages
        obj_sic, in_sow = D("OBJ_SIC"), Set{String}(sow)
        ww_of = _ro_group((k for k in S("SW_TSW").keys if k[1] in in_sow), (2,), (3,))
        for (r, t, p) in ncap_yes
            t in T || continue
            _ro_assign!(pastsum, (r, t, p), sum((_ro_g(obj_sic, (r, t, p, ww)) for (ww,) in get(ww_of, (t,), NO1)); init=GZERO))
            hit!("L39")
        end
    end

    # ---- L42: OPTION CLEAR=FIL,COEF_RVPT<=COEF_CPT; IF(NOT CNT,NCAP_YES(R,PYR_S,P)$PRC_RESID(R,'0',P)=NO);
    fil = Set{String}()
    coef_rvpt = Dict{NTuple{4,String},Float64}((r, v, p, t) => x for ((r, v, t, p), x) in coef_cpt)
    no_residuals!() = filter!(k -> !(k[2] in PYR_S && resid(k[1], k[3])), ncap_yes)
    cnt || no_residuals!()

    # ---- L44-52: LOOP(OBJ_ICUR(NCAP_YES(R,V,P),CUR), OPTION CLEAR=YKK; MY_F=%SIC%;
    sumii_of = _ro_group((k for k in S("OBJ_SUMII").keys if k[5] in K_EOH), (1, 2, 3), (4, 5, 6))  # (r,v,p) => (life, k_eoh, jot)
    invspred_of = _ro_group((k for k in S("INVSPRED").keys if k[4] in K), (1, 2), (3, 4))           # (k_eoh, jot) => (ll, k)
    obj_divi = D("OBJ_DIVI")
    for key in OBJ_ICUR
        (r, v, p, cur) = key
        (v in V && (r, v, p) in ncap_yes) || continue
        hit!("L44")
        empty!(ykk)
        my_f = stages ? 1 + _ro_g(pastsum, (r, v, p)) : GNum(1.0)
        # L45: SYSPLIT(SYSINV)=ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR));
        for u in sysinv
            _ro_assign!(sysplit, (u,), share(u, key))
        end
        # L46: F = RTP_CAPVL(R,V,P)*OBJ_CRF(R,V,P,CUR)/OBJ_DIVI(R,V,P);
        f = _ro_div(_ro_g(capvl, (r, v, p)) * _ro_g(obj_crf, key), _ro_g(obj_divi, (r, v, p)), () -> "F at $(key): OBJ_DIVI (cost_ann.rpt L46)")
        # L47: LOOP(OBJ_SUMII(R,V,P,LIFE,K_EOH,JOT), Z=ORD(LIFE); FIL(T)=VNT(V,T)$(M(T)<YEARVAL(K_EOH)+ORD(JOT)+Z);
        # L48:   YKK(YK(FIL(YEAR),LL),K)$((ORD(YEAR) < ORD(LL)+Z)$INVSPRED(K_EOH,JOT,LL,K)) = YES);
        for (life, k_eoh, jot) in get(sumii_of, (r, v, p), NO3)
            zi = ORDA[life]
            z = GNum(zi)
            setdiff!(fil, T)
            lim = _ro_g(yearval, (k_eoh,)).v + ORDA[jot] + zi
            for (t,) in get(vnt_of, (v,), NO1)
                _ro_g(m_, (t,)).v < lim && push!(fil, t)
            end
            hit!("L47")
            for (ll, k) in get(invspred_of, (k_eoh, jot), NO2), y in fil
                (y, ll) in YK && ORDY[y] < ORDY[ll] + zi && push!(ykk, (y, ll, k))
            end
        end
        # L49: CSTVPJ(R,V,P,'1',SYSINV,T(FIL)) = SUM(YKK(T,LL,K), F * MY_F * OBJ_ICOST(R,K,P,CUR))*SYSPLIT(SYSINV);
        # L50: CSTVPJ(R,V,P,'2',SYSINV,T(FIL))$(OBJ_ITAX(R,V,P,CUR)+OBJ_ISUB(R,V,P,CUR)) =
        # L51:    SUM(YKK(T,LL,K), F * (OBJ_ITAX(R,K,P,CUR)-OBJ_ISUB(R,K,P,CUR)))*SYSPLIT(SYSINV);
        taxed = !iszero(itax(r, v, p, cur) + isub(r, v, p, cur))
        ks = _ro_group(rpt_sort!(st, collect(ykk)), (1,), (3,))
        for t in Ts
            t in fil || continue
            c = sum((f * my_f * icost(r, k, p, cur) for (k,) in get(ks, (t,), NO1)); init=GZERO)
            x = taxed ? sum((f * (itax(r, k, p, cur) - isub(r, k, p, cur)) for (k,) in get(ks, (t,), NO1)); init=GZERO) : GZERO
            for u in sysinv
                _ro_assign!(cstvpj, (r, v, p, j1, u, t), c * _ro_g(sysplit, (u,)))
                taxed && _ro_assign!(cstvpj, (r, v, p, j2, u, t), x * _ro_g(sysplit, (u,)))
            end
            hit!("L49")
            taxed && hit!("L50")
        end
    end

    # OPTION CSTVNT < CSTVPJ, CLEAR=CSTVPJ (L54, L105): every entry of CSTVPJ(R,LL,P,J,SYSUC,YEAR) moved to CSTVNT(J,R,LL,YEAR,P,SYSUC)
    function vpj_to_vnt!()
        empty!(cstvnt)
        for ((r, ll, p, j, u, y), x) in cstvpj
            cstvnt[(j, r, ll, y, p, u)] = x
        end
        empty!(cstvpj)
    end
    # ---- L54: IF(NOT CNT, FIL(V)=PYR_S(V); OPTION CSTVNT < CSTVPJ, CLEAR=CSTVPJ);
    if !cnt
        setdiff!(fil, V)
        union!(fil, intersect(PYR_S, V))
        vpj_to_vnt!()
    end
    # ---- L55: %1CST_INVC(%2R,V,T,P,SYSINV) $= CSTVNT('1',R,V,T,P,SYSINV);
    # ---- L56: %1CST_INVX(%2R,V,T,P,SYSINV) $= CSTVNT('2',R,V,T,P,SYSINV);
    for ((j, r, v, t, p, u), x) in cstvnt
        (v in V && t in T && u in sysinv) || continue
        j == j1 && (cst_invc[(sw..., r, v, t, p, u)] = x; hit!("L55"))
        j == j2 && (cst_invx[(sw..., r, v, t, p, u)] = x; hit!("L56"))
    end

    # ---- L58-63: approximate costs for RESID according to available capacity
    #   LOOP(OBJ_ICUR(R,FIL(V),P,CUR)$PRC_RESID(R,'0',P),
    rtforc = D("RTFORC")
    for key in OBJ_ICUR
        (r, v, p, cur) = key
        (v in V && v in fil && resid(r, p)) || continue
        # L60: FIL2(T)=(NCAP_PASTI(R,V,P)*COEF_RVPT(R,V,P,T)-RTFORC(R,V,T,P))*OBJ_CRF(R,V,P,CUR);
        for t in Ts
            _ro_assign!(fil2, (t,), (_ro_g(ncap_pasti, (r, v, p)) * _ro_g(coef_rvpt, (r, v, p, t)) - _ro_g(rtforc, (r, v, t, p))) * _ro_g(obj_crf, key))
        end
        # L61: %1CST_INVC(%2RTP_CPTYR(R,V,T,P),SYSINV) = ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR)) * FIL2(T) * OBJ_ICOST(R,V,P,CUR);
        # L62: %1CST_INVX(%2RTP_CPTYR(R,V,T,P),SYSINV) = ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR)) * FIL2(T) * (OBJ_ITAX(R,V,P,CUR)-OBJ_ISUB(R,V,P,CUR));
        for (t,) in get(t_of, (r, v, p), NO1), u in sysinv
            _ro_assign!(cst_invc, (sw..., r, v, t, p, u), share(u, key) * _ro_g(fil2, (t,)) * icost(r, v, p, cur))
            _ro_assign!(cst_invx, (sw..., r, v, t, p, u), share(u, key) * _ro_g(fil2, (t,)) * (itax(r, v, p, cur) - isub(r, v, p, cur)))
            hit!("L61")
        end
    end
    # ---- L65-73: `$IF NOT %ETL% == YES $GOTO ETLDONE`: refused above

    # ---- L78: OPTION OBJ_SUMSI <= OBJ_SUMIII;
    SUMIII = S("OBJ_SUMIII").keys
    obj_sumsi = Set{NTuple{4,String}}((r, v, p, ll) for (r, v, p, ll, _, _) in SUMIII)
    # ---- L80-85: LOOP(OBJ_ICUR(NCAP_YES(R,V,P),CUR)$OBJ_DCOST(R,V,P,CUR), F = RTP_CAPVL(R,V,P);
    ob_dcc, ob_dlc, elife = D("OB_DCC"), D("OB_DLC"), D("NCAP_ELIFE")
    obj_diviii, cor_salvd = D("OBJ_DIVIII"), D("COR_SALVD")
    sumsi_of = _ro_group(rpt_sort!(st, collect(obj_sumsi)), (1, 2, 3), (4,))                               # (r,v,p) => (ll)
    sumiii_of = _ro_group((k for k in SUMIII if k[5] in K && k[6] in Y), (1, 2, 3, 4), (5, 6))             # (r,v,p,ll) => (k, y)
    sumivs_of = _ro_group((k for k in S("OBJ_SUMIVS").keys if k[4] in K && k[5] in Y), (1, 2, 3, 4), (5,)) # (r,v,p,k) => (y)
    for key in OBJ_ICUR
        (r, v, p, cur) = key
        (v in V && (r, v, p) in ncap_yes && haskey(ob_dcc, (r, p, cur, v))) || continue
        hit!("L80")
        # L81: F = F*OBJ_CRF(R,V,P,CUR)/OBJ_DIVIII(R,V,P); Z = ROUND(NCAP_%INVLIF%(R,V,P));      (%INVLIF% is ELIFE)
        f = _ro_div(_ro_g(capvl, (r, v, p)) * _ro_g(obj_crf, key), _ro_g(obj_diviii, (r, v, p)), () -> "F at $(key): OBJ_DIVIII (cost_ann.rpt L81)")
        z = GNum(round(_ro_g(elife, (r, v, p)).v, RoundNearestTiesAway))
        # L82: %1CST_DECC(%2R,VNT(V,T),P) = SUM(OBJ_SUMSI(R,V,P,LL)$((YEARVAL(T) < YEARVAL(LL)+Z)$YK(T,LL)),
        # L83:     (SUM(OBJ_SUMIII(R,V,P,LL,K,Y),OBJ_DISC(R,Y,CUR)*OBJ_DCOST(R,K,P,CUR))*COR_SALVD(R,V,P,CUR) +
        # L84:      SUM(OBJ_SUMIVS(R,V,P,K(LL),Y),OBJ_DISC(R,Y,CUR))*OBJ_DLAGC(R,LL,P,CUR))*F/OBJ_DISC(R,LL,CUR));
        for (t,) in get(vnt_of, (v,), NO1)
            x = GZERO
            for (ll,) in get(sumsi_of, (r, v, p), NO1)
                (_ro_g(yearval, (t,)).v < _ro_g(yearval, (ll,)).v + z.v && (t, ll) in YK) || continue
                a = sum((_ro_g(obj_disc, (r, y, cur)) * _ro_g(ob_dcc, (r, p, cur, k)) for (k, y) in get(sumiii_of, (r, v, p, ll), NO2)); init=GZERO)
                b = sum((_ro_g(obj_disc, (r, y, cur)) for (y,) in get(sumivs_of, (r, v, p, ll), NO1)); init=GZERO)
                x += _ro_div((a * _ro_g(cor_salvd, key) + b * _ro_g(ob_dlc, (r, p, cur, ll))) * f, _ro_g(obj_disc, (r, ll, cur)),
                             () -> "CST_DECC$((r, v, t, p)): OBJ_DISC$((r, ll, cur)) (cost_ann.rpt L84)")
            end
            _ro_assign!(cst_decc, (sw..., r, v, t, p), x)
            hit!("L82")
        end
    end

    # ---- L90-92: IF(NOT ACL,OPTION CLEAR=FIL2,CLEAR=MY_FIL2;
    if !acl
        empty!(fil2)
        empty!(my_fil2)
        if cnt
            # L91: IF(CNT,NCAP_YES(OBJ_YES)=YES; NCAP_YES(R,PYR_S,P)$PRC_RESID(R,'0',P)=NO; FIL(PYR_S)=1;
            union!(ncap_yes, obj_yes)
            no_residuals!()
            union!(fil, PYR_S)
            hit!("L91")
        else
            # L92: ELSE COEF_RVPT(NCAP_YES(RTP),T)$COEF_RVPT(RTP,T) = (1+RTP_CPX(RTP,T)$NCAP_CPX(RTP))/MAX(1,OBJ_DIVIV(RTP))));
            rtp_cpx, ncap_cpx, obj_diviv = D("RTP_CPX"), D("NCAP_CPX"), D("OBJ_DIVIV")
            for k in collect(keys(coef_rvpt))
                (r, v, p, t) = k
                rtp = (r, v, p)
                (rtp in ncap_yes && rtp in RTP && t in T) || continue
                _ro_assign!(coef_rvpt, k, (1 + gif(_ro_g(rtp_cpx, (r, v, p, t)), haskey(ncap_cpx, rtp))) / gmax(GNum(1.0), _ro_g(obj_diviv, rtp)))
                hit!("L92")
            end
        end
    end
    # ---- L93-104: LOOP(OBJ_FCUR(NCAP_YES(R,V,P),CUR), F = RTP_CAPVL(R,V,P);
    b_, ncap_iled, shape, multi = D("B"), D("NCAP_ILED"), D("SHAPE"), D("MULTI")
    sumiv_of = _ro_group((k for k in S("OBJ_SUMIV").keys if k[1] in K_EOH), (2, 3, 4), (1, 5, 6))         # (r,v,p) => (k_eoh, jot, life)
    invstep_of = _ro_group((k for k in S("INVSTEP").keys if k[2] == k[4]), (1, 2), (3,))                  # (k_eoh, jot) => (ll), for INVSTEP(K_EOH,JOT,LL,JOT)
    shape_of = _ro_group(S("RTP_SHAPE").keys, (1, 2, 3, 4), (5, 6))                                       # (r,v,p,j) => (j, jj)
    SHP = Dict{NTuple{2,String},GNum}((k[1], k[2]) => _ro_g(shape, k) for k in keys(shape))
    # 1+SUM(RTP_SHAPE(R,V,P,'n',J,JJ),SHAPE(J,AGE)*MULTI(JJ,T)-1)
    shaped(r, v, p, n, age, t) = 1 + sum((get(SHP, (j, age), GZERO) * _ro_g(multi, (jj, t)) - 1 for (j, jj) in get(shape_of, (r, v, p, n), NO2)); init=GZERO)
    for key in OBJ_FCUR
        (r, v, p, cur) = key
        (v in V && (r, v, p) in ncap_yes) || continue
        hit!("L93")
        f = _ro_g(capvl, (r, v, p))
        # L94: OPTION CLEAR=YKAGE; MY_FIL2(T)=COEF_RVPT(R,V,P,T); MY_F = B(V)+NCAP_ILED(R,V,P);
        empty!(ykage)
        for t in Ts
            _ro_assign!(my_fil2, (t,), _ro_g(coef_rvpt, (r, v, p, t)))
        end
        my_f = _ro_g(b_, (v,)) + _ro_g(ncap_iled, (r, v, p))
        # L95: LOOP(OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE), Z=ORD(LIFE)-1;
        for (k_eoh, jot, life) in get(sumiv_of, (r, v, p), NO3)
            ol = ORDA[life]
            z = GNum(ol - 1)
            for t in Ts
                # L96: FIL2(T(YEAR))=ORD(YEAR)+(MAX(0,MY_F-M(T))-MAX(0,M(T)-MY_F-Z))$CNT;
                x = GNum(ORDY[t])
                if cnt
                    mt = _ro_g(m_, (t,))
                    x += gmax(GZERO, my_f - mt) - gmax(GZERO, mt - my_f - z)
                end
                _ro_assign!(fil2, (t,), x)
                # L97: YKAGE(T,LL,AGE(LIFE+(FIL2(T)-ORD(LL)-Z)))$(INVSTEP(K_EOH,JOT,LL,JOT)$OPYEAR(LIFE,AGE)$MY_FIL2(T)) = YES);
                haskey(my_fil2, (t,)) || continue
                for (ll,) in get(invstep_of, (k_eoh, jot), NO1)
                    a = ol + glead(x.v - ORDY[ll] - z.v)
                    (1 <= a <= length(AGES) && (life, AGES[a]) in OPYEAR) && push!(ykage, (t, ll, AGES[a]))
                end
            end
            hit!("L95")
        end
        ages = _ro_group(rpt_sort!(st, collect(ykage)), (1,), (2, 3))
        taxed = !iszero(ftx(r, v, p, cur) + fsb(r, v, p, cur))
        for t in Ts
            at = get(ages, (t,), NO2)
            # L98: FIL2(T)=F*MY_FIL2(T)/MAX(1,SUM(YKAGE(T,LL,AGE),1)$CNT);
            w = f * _ro_g(my_fil2, (t,)) / gmax(GNum(1.0), GNum(cnt ? length(at) : 0))
            _ro_assign!(fil2, (t,), w)
            # L99: CSTVPJ(R,V,P,'1','FIX',T) = FIL2(T) *
            # L100:  SUM(YKAGE(T,K,AGE), OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),SHAPE(J,AGE)*MULTI(JJ,T)-1)));
            c = sum((fom(r, k, p, cur) * shaped(r, v, p, j1, age, t) for (k, age) in at if k in K); init=GZERO)
            _ro_assign!(cstvpj, (r, v, p, j1, FIX, t), w * c)
            isempty(at) || hit!("L99")
            # L101: CSTVPJ(R,V,P,'2','FIX',T)$(OBJ_FTX(R,V,P,CUR)+OBJ_FSB(R,V,P,CUR)) = FIL2(T) *
            # L102:  SUM(YKAGE(T,K,AGE), (OBJ_FTX(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'2',J,JJ),SHAPE(J,AGE)*MULTI(JJ,T)-1)) -
            # L103:                       OBJ_FSB(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'3',J,JJ),SHAPE(J,AGE)*MULTI(JJ,T)-1))));
            taxed || continue
            x = sum((ftx(r, k, p, cur) * shaped(r, v, p, j2, age, t) - fsb(r, k, p, cur) * shaped(r, v, p, j3, age, t) for (k, age) in at if k in K); init=GZERO)
            _ro_assign!(cstvpj, (r, v, p, j2, FIX, t), w * x)
            isempty(at) || hit!("L101")
        end
    end
    # ---- L105: OPTION CSTVNT < CSTVPJ, CLEAR=CSTVPJ;
    vpj_to_vnt!()
    # ---- L106: %1CST_FIXC(%2R,V,T,P) $= CSTVNT('1',R,V,T,P,'FIX');
    # ---- L107: %1CST_FIXX(%2R,V,T,P) $= CSTVNT('2',R,V,T,P,'FIX');
    for ((j, r, v, t, p, u), x) in cstvnt
        (v in V && t in T && u == FIX) || continue
        j == j1 && (cst_fixc[(sw..., r, v, t, p)] = x; hit!("L106"))
        j == j2 && (cst_fixx[(sw..., r, v, t, p)] = x; hit!("L107"))
    end

    # ---- L109-114: approximate costs for RESID according to available capacity
    #   LOOP(OBJ_FCUR(R,FIL(V),P,CUR)$PRC_RESID(R,'0',P),
    # 1+SUM(RTP_SHAPE(R,V,P,'n',J,JJ),MULTI(JJ,T)-1)
    multied(r, v, p, n, t) = 1 + sum((_ro_g(multi, (jj, t)) - 1 for (_, jj) in get(shape_of, (r, v, p, n), NO2)); init=GZERO)
    for key in OBJ_FCUR
        (r, v, p, cur) = key
        (v in V && v in fil && resid(r, p)) || continue
        for (t,) in get(t_of, (r, v, p), NO1)
            c = _ro_g(ncap_pasti, (r, v, p)) * _ro_g(coef_rvpt, (r, v, p, t))
            # L111: %1CST_FIXC(%2RTP_CPTYR(R,V,T,P)) = NCAP_PASTI(R,V,P)*COEF_RVPT(R,V,P,T) * OBJ_FOM(R,V,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),MULTI(JJ,T)-1));
            _ro_assign!(cst_fixc, (sw..., r, v, t, p), c * fom(r, v, p, cur) * multied(r, v, p, j1, t))
            # L112: %1CST_FIXX(%2RTP_CPTYR(R,V,T,P)) = NCAP_PASTI(R,V,P)*COEF_RVPT(R,V,P,T) *(OBJ_FTX(R,V,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'2',J,JJ),MULTI(JJ,T)-1)) -
            # L113:                                                                           OBJ_FSB(R,V,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'3',J,JJ),MULTI(JJ,T)-1)));
            _ro_assign!(cst_fixx, (sw..., r, v, t, p), c * (ftx(r, v, p, cur) * multied(r, v, p, j2, t) - fsb(r, v, p, cur) * multied(r, v, p, j3, t)))
            hit!("L111")
        end
    end

    # ---- L116-120: IF(CARD(PRC_RCAP),
    if !isempty(PRC_RCAP.members)
        # L117: COEF_CAP(RTP_CPTYR(R,V,T,P))$COEF_CAP(R,V,T,P) = 1-COEF_CAP(R,V,T,P)+EPS;
        # L118: %1CST_FIXC(%2RTP_CPTYR(R,V,T,P)) $= COEF_CAP(R,V,T,P)*%1CST_FIXC(%2R,V,T,P);
        # L119: %1CST_FIXX(%2RTP_CPTYR(R,V,T,P)) $= COEF_CAP(R,V,T,P)*%1CST_FIXX(%2R,V,T,P);
        for k in cptyr
            haskey(coef_cap, k) || continue
            c = 1 - _ro_g(coef_cap, k) + GEPS
            _ro_assign!(coef_cap, k, c)
            hit!("L117")
            for x in (cst_fixc, cst_fixx)
                g = c * _ro_g(x, (sw..., k...))
                iszero(g) || (x[(sw..., k...)] = g.v; hit!("L118"))
            end
        end
    end
    # ---- L121: NCAP_YES(OBJ_YES)=YES;
    union!(ncap_yes, obj_yes)

    # ---- the state as L121 leaves it
    _ro_put_set!(st, "OBJ_YES", obj_yes)
    _ro_put_set!(st, "NCAP_YES", ncap_yes)
    _ro_put_set!(st, "OBJ_SUMSI", obj_sumsi)
    _ro_put_set!(st, "FIL", Set{NTuple{1,String}}((y,) for y in fil))
    _ro_put_set!(st, "YKK", ykk)
    _ro_put_set!(st, "YKAGE", ykage)
    for (name, x) in (("COEF_CAP", coef_cap), ("PAR_OBJCAP", par_objcap), ("RTP_OBJ", rtp_obj), ("RTP_NPV", rtp_npv), ("PASTSUM", pastsum),
                      ("COEF_RVPT", coef_rvpt), ("SYSPLIT", sysplit), ("CSTVPJ", cstvpj), ("CSTVNT", cstvnt), ("FIL2", fil2), ("MY_FIL2", my_fil2),
                      (prefix * "CST_INVC", cst_invc), (prefix * "CST_INVX", cst_invx), (prefix * "CST_DECC", cst_decc),
                      (prefix * "CST_FIXC", cst_fixc), (prefix * "CST_FIXX", cst_fixx))
        _ro_put!(st, name, x)
    end
    _ro_put_scalar!(st, "CNT", cnt ? 1.0 : 0.0)
    _ro_put_scalar!(st, "F", f)
    _ro_put_scalar!(st, "Z", z)
    _ro_put_scalar!(st, "MY_F", my_f)
    return st
end

"The step of this file for `run_reports!`, not yet in `RPT_STEPS` (the file header)."
const COST_ANN_STEP = ("cost_ann", "cost_ann.rpt L15-123", st -> cost_ann!(st; stages=false, etl=false))
