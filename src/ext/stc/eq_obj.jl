# M1.3 change 74c: the objective of a stochastic model (STAGES YES): the uncertain investment cost and
# the uncertain commodity tax in the component rows, and the stochastic objective itself.
#
# GAMS, v4.9.8:
#
# - eqobjinv.mod L296-299: the uncertain part of the investment cost, OBJ_SIC, in ES_OBJINV
#   (`obj_sic_stc!`, called by `eq_objinv!`);
# - eqobjvar.mod L48: the uncertain tax S_COM_TAX in ES_OBJVAR (`com_tax_stc!`, called by
#   `eq_objvar!`). The wrap it stands in, `SUM(SW_TSW(SOW,T,WW), ...)` with %SOW% set to `,WW` (L24-25,
#   closed at L92, %SOW% set back at L111), is the `at = t` of `eq_objvar!` since change 73;
# - eqobj.mod L76-98 (ES_ROBJ) and L103-125 (EQ_EXPOBJ, EQ_UPDEV, ES_SOBJ, EQ_OBJ): `eq_obj_stc!`, called
#   by `objective_rows!`. mod_equa.mod L23-24 puts the four in the model beside EQ_OBJ.
#
# The other %STAGES%/%SOW%/%SWS%/%VART%/%VARV% places of eqobj*.mod, eqobsalv.mod and cal_caps.mod are
# tags, read by the builders since change 73. Two things are left out:
# - the shape factor of eqobjvar.mod L83 (`%SHFF%S(R,V,P,C,C%SOW%)`, RTP_FFCS with a SOW index) and of the
#   flow calculators it includes: change 74e, with the MX macros;
# - eqobj.mod L95, `$BATINCLUDE main_ext.mod obj_ext %EXTEND%`: the TIMES source has no obj_ext.* file.
#
# Tags and `$IFI`. L76 and L103 of eqobj.mod, L296 of eqobjinv.mod and L48 of eqobjvar.mod are `$IFI`, so
# GAMS compiles them in a SENSIS run too, where the SOW tags are the deterministic ones: the rows are then
# EQ_ROBJ and EQ_SOBJ, the variables VAR_, and SOW is not controlled by the row. What the set SOW holds is
# set by solve.stc before each solve. NOT TRANSLATED HERE: everything below runs only under the stochastic
# tags (`tm.tags.stochastic`), and a SENSIS run is refused (change 76, as for the uncertain demand in
# eq_data.jl). In a SPINES run eqmain.mod L30-31 write these lines through the Q_ and Z_ macros of
# recurrin.stc (ES_OBJINV for SOW '1' only, ES_OBW1, ...): change 75. Also refused.

"""
    obj_sic_stc!(lhs, tm, x, r, cur, capjd) -> lhs

The uncertain investment cost in ES_OBJINV(R,CUR,SOW), for the SOW of the row (`tm.tags.sow`):

    SUM((OBJ_SUMII(R,T,P,LIFE,K_EOH,JOT),SW_TSW(SOW,T,WW))\$OBJ_SIC(R,T,P,WW), %CAPJD%
      SUM(INVSPRED(K_EOH,JOT,Y,K), OBJ_DISC(R,K,CUR) * OBJ_ICOST(R,K,P,CUR) * (1-SALV_INV(R,T,P,Y))) *
      OBJ_SIC(R,T,P,WW) * COR_SALVI(R,T,P,CUR) / OBJ_DIVI(R,T,P) * %VAR%_NCAP(R,T,P %SWD%))

OBJ_SIC (stages.stc L235) is the multiplier S_NCAP_COST less 1, so this is added to the deterministic cost
of L287-289. Unlike that term it has no `\$OBJ_ICUR`, takes the cost OBJ_ICOST alone (no tax, no subsidy), and
carries the salvage factor (1-SALV_INV), by the year Y of the spread, because eqobsalv.mod salvages the
deterministic cost only. `%SWD%` is `,WW` (stages.stc L12): the column of the node SOW WW, whose own OBJ_SIC
is the coefficient. `x` is `objective_context(tm)`; `capjd` whether %CAPJD% is on.

GAMS: eqobjinv.mod L296-299, v4.9.8.
"""
function obj_sic_stc!(lhs::JuMP.AffExpr, tm, x, r, cur, capjd::Bool)
    sic = gparam_opt(tm.data, "OBJ_SIC", 4)
    isempty(sic.keys) && return lhs
    for (_, t, p, _, k_eoh, jot) in get(x.sumii_of_r, (r,), NO6)
        ((t,) in x.t && (k_eoh,) in x.k_eoh) || continue
        for w in sw_cols(tm, t)                                     # SW_TSW(SOW,T,WW)
            haskey(sic, (r, t, p, w)) || continue                   # $OBJ_SIC(R,T,P,WW)
            s = GZERO
            for (_, _, y, k) in get(x.invspred_of, (k_eoh, jot), NO4)
                ((y,) in x.y && (k,) in x.k) || continue
                s = s + gv(x.obj_disc, (r, k, cur)) * obmac(x.ob_icost, r, k, p, cur) * (1 - gv(x.salv_inv, (r, t, p, y)))
            end
            capjd && (s = gv(x.obj_jd, (r, cur, k_eoh, jot)) * s)
            c = s * gv(sic, (r, t, p, w)) * gv(x.cor_salvi, (r, t, p, cur)) / gv(x.obj_divi, (r, t, p))
            addterm!(lhs, c, tm, "VAS_NCAP", r, t, p, w; tagged=false)   # %VAR%_NCAP(R,T,P %SWD%)
        end
    end
    return lhs
end

"""
    com_tax_stc!(lhs, tm, x, r, cur; period=nothing) -> lhs

The uncertain commodity tax in ES_OBJVAR(R,CUR,SOW), for the SOW of the row, inside the sum over
SW_TSW(SOW,T,WW) of L25:

    SUM((RTCS_VARC(R,T,C,S),COM_VAR,W(WW))\$S_COM_TAX(R,T,C,S,COM_VAR,CUR,'1',W),
      SUM(Y_EOH(Y)\$OBJ_LINT(R,T,Y,CUR), OBJ_LINT(R,T,Y,CUR)*S_COM_TAX(R,Y,C,S,COM_VAR,CUR,'1',W)) *
      (%VAR%_COMPRD(R,T,C,S%SOW%)\$DIAG('PRD',COM_VAR) + %VAR%_COMNET(R,T,C,S%SOW%)\$DIAG('NET',COM_VAR)))

W is the alias of SOW (initsys.mod L110), so W(WW) is the node SOW WW when it is in SOW, and with %SOW% set to
`,WW` (L24) the variable is that of WW too. Only the records of stage '1' are read: fillsow.stc (stages.stc
L190) puts the tax of every stage there, and stages.stc L211 merges them. The weights are OBJ_LINT whatever
%TPULSE% is. The commodity need not be in RHS_COMBAL or RHS_COMPRD. `x` is `objective_context(tm)`; `period`
as in `eq_objvar!`'s `body!`: the terms of that period alone.

GAMS: eqobjvar.mod L24-25, L48, L92, L111, v4.9.8.
"""
function com_tax_stc!(lhs::JuMP.AffExpr, tm, x, r, cur; period::Union{Nothing,String}=nothing)
    tax = gparam_opt(tm.data, "S_COM_TAX", 8)
    isempty(tax.keys) && return lhs
    varc, lint = gset(tm, "RTCS_VARC"), gparam(tm, "OBJ_LINT")
    lint_of = get!(() -> indexby(lint, (1, 2, 4)), tm.cache, "OBJ_LINT/rtc")
    for (rr, t, c, s, cv, m, j, w) in tax.keys
        (rr == r && m == cur && j == "1" && (r, t, c, s) in varc && (period === nothing || t == period)) || continue
        (w in tm.tags.sows && w in sw_cols(tm, t)) || continue      # W(WW), SW_TSW(SOW,T,WW)
        k = GZERO
        for (_, _, y, _) in get(lint_of, (r, t, cur), NO4)
            ((y,) in x.y_eoh && (y,) in x.y) || continue            # Y_EOH(Y)
            k = k + gv(lint, (r, t, y, cur)) * gv(tax, (r, y, c, s, cv, cur, "1", w))
        end
        var = cv == "PRD" ? "VAS_COMPRD" : cv == "NET" ? "VAS_COMNET" : continue      # DIAG(.,COM_VAR)
        addterm!(lhs, k, tm, var, r, t, c, s, w; tagged=false)      # %VAR%_..(..%SOW%) with %SOW% = ,WW
    end
    return lhs
end

"""
    eq_obj_stc!(tm) -> Int

The stochastic objective of a model with the stochastic SOW tags; returns the number of rows.

    ES_ROBJ(REG(R),SOW) .. -VAS_UCR('OBJZ',R,SOW) + SUM(RDCUR(R,CUR), [the components of EQ_OBJ]) =E= 0;

    EQ_EXPOBJ(AUXSOW(WW))..
       (SUM(SOW, SW_PROB(SOW) * VAS_UC('OBJZ',SOW))/SW_NORM - VAS_EXPOBJ)\$(NOT SW_PHASE) +
       SUM(SOW,SUM(UC_N\$(SUM(UC_T_SUM(UC_R_SUM(R,UC_N),T),1)\$S_UCOBJ(UC_N,SOW)),
                 S_UCOBJ(UC_N,SOW)*VAS_UC(UC_N,SOW)) - VAS_UC('OBJ1',SOW))\$(SW_PHASE GT 0) +
       SUM(SOW,SUM(UC_N\$(SUM(UC_T_SUM(UC_R_SUM(R,UC_N),T),1)\$S_UCOBJ(UC_N,WW)),
                 S_UCOBJ(UC_N,WW)*VAS_UC(UC_N,SOW)) - VAS_UC('OBJ1',WW))\$(SW_PHASE LT 0)
       =E= 0;

    EQ_UPDEV(SOW)\$SW_LAMBDA..
       VAS_UC('OBJZ',SOW) - VAS_EXPOBJ\$(SW_LAMBDA GT 0) - VAS_UC('OBJ1',SOW)\$(SW_LAMBDA LT 0)
       =L= VAS_UPDEV(SOW)\$(SW_LAMBDA GT 0) + VAS_UPDEV('1')\$(SW_LAMBDA LT 0);

    ES_SOBJ('N',SOW).. -VAS_UC('OBJZ',SOW) + SUM(R,VAS_UCR('OBJZ',R,SOW)) =E= 0;

    EQ_OBJ..
       ((VAS_EXPOBJ + SW_LAMBDA * SUM(SOW, SW_PROB(SOW) * VAS_UPDEV(SOW))/SW_NORM)\$(SW_LAMBDA GE 0)
        - MIN(0,SW_LAMBDA)*VAS_UPDEV('1'))\$(NOT SW_PHASE) +
       SUM(SOW,VAS_UC('OBJ1',SOW)\$(ABS(SW_PHASE) EQ 1) + VAS_UC('OBJZ',SOW)\$(ABS(SW_PHASE) EQ 2))
       =E= objZ;

EQ_EXPOBJ, EQ_UPDEV, EQ_OBJ, VAS_EXPOBJ, VAS_UPDEV and objZ carry no tag. The branches of SW_PHASE belong to
the tradeoff runs (S_UCOBJ), whose solve loop is change 76: they are translated here as written and read
SW_PHASE, SOW, AUXSOW and SW_NORM as the data holds them. SW_LAMBDA below zero is the minimax regret set-up
(stages.stc L83). EPS in SW_PHASE or SW_LAMBDA is true for `\$` and `NOT` (G3) and 0 in a comparison (G12).

GAMS: eqobj.mod L76-98, L103-125; mod_equa.mod L21-24, v4.9.8.
"""
function eq_obj_stc!(tm)
    x = objective_context(tm)
    d = tm.data
    scalar(name) = gv(gparam_opt(d, name, 0), ())
    phase, lambda, norm = scalar("SW_PHASE"), scalar("SW_LAMBDA"), scalar("SW_NORM")
    prob, ucobj = gparam(tm, "SW_PROB"), gparam_opt(d, "S_UCOBJ", 2)
    regs, sows = [k[1] for k in gset(tm, "REG").keys], tm.tags.sows
    one = GNum(1.0)
    n = 0
    row!(name, key, type, lhs, rhs=JuMP.AffExpr(0.0)) = gconstraint!(tm, name, key, type, lhs, rhs) === nothing || (n += 1)

    # L76-98: %EQ%_ROBJ(REG(R)%SOW%), the line of EQ_OBJ for one region
    for r in regs, sow in sows
        set_sow!(tm, sow)
        lhs = JuMP.AffExpr(0.0)
        addterm!(lhs, -one, tm, "VAR_UCR", "OBJZ", r)
        for (rr, cur) in x.rdcur
            rr == r && objective_terms!(lhs, tm, x, r, cur)
        end
        row!(eqtag(tm, "EQ_ROBJ"), sowkey(tm, (r,)), "E", lhs)
    end

    # L105-112: EQ_EXPOBJ(AUXSOW(WW))
    ucs = String[]                                                  # SUM(UC_T_SUM(UC_R_SUM(R,UC_N),T),1)
    if phase.v != 0
        rsum = gset(tm, "UC_R_SUM")
        in_sum = Set(u for (r, u, t) in gset(tm, "UC_T_SUM").keys if (r, u) in rsum && (r,) in gset(tm, "REG") && (t,) in x.t)
        ucs = [u for (u,) in gset(tm, "UC_N").keys if u in in_sum]
    end
    for (ww,) in gset(tm, "AUXSOW").keys
        lhs = JuMP.AffExpr(0.0)
        for sow in sows
            set_sow!(tm, sow)
            iszero(phase) && addterm!(lhs, gv(prob, (sow,)) / norm, tm, "VAR_UC", "OBJZ")                 # L106
            phase.v == 0 && continue
            weights = phase.v > 0 ? sow : ww                        # L107-108: S_UCOBJ(UC_N,SOW); L109-110: (UC_N,WW)
            foreach(u -> addterm!(lhs, gv(ucobj, (u, weights)), tm, "VAR_UC", u), ucs)
            addterm!(lhs, -one, tm, "VAS_UC", "OBJ1", weights; tagged=false)
        end
        iszero(phase) && addterm!(lhs, -one, tm, "VAS_EXPOBJ"; tagged=false)
        row!("EQ_EXPOBJ", (ww,), "E", lhs)
    end

    # L114-116: EQ_UPDEV(SOW)$SW_LAMBDA
    for sow in (iszero(lambda) ? String[] : sows)
        set_sow!(tm, sow)
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        addterm!(lhs, one, tm, "VAR_UC", "OBJZ")
        if lambda.v > 0
            addterm!(lhs, -one, tm, "VAS_EXPOBJ"; tagged=false)
            addterm!(rhs, one, tm, "VAS_UPDEV", sow; tagged=false)
        elseif lambda.v < 0
            addterm!(lhs, -one, tm, "VAR_UC", "OBJ1")
            addterm!(rhs, one, tm, "VAS_UPDEV", "1"; tagged=false)
        end
        row!("EQ_UPDEV", (sow,), "L", lhs, rhs)
    end

    # L118: %EQ%_SOBJ('N'%SOW%)
    for sow in sows
        set_sow!(tm, sow)
        lhs = JuMP.AffExpr(0.0)
        addterm!(lhs, -one, tm, "VAR_UC", "OBJZ")
        foreach(r -> addterm!(lhs, one, tm, "VAR_UCR", "OBJZ", r), regs)
        row!(eqtag(tm, "EQ_SOBJ"), sowkey(tm, ("N",)), "E", lhs)
    end

    # L120-125: EQ_OBJ
    lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
    if iszero(phase)                                                # $(NOT SW_PHASE)
        if lambda.v >= 0
            addterm!(lhs, one, tm, "VAS_EXPOBJ"; tagged=false)
            foreach(w -> addterm!(lhs, lambda * gv(prob, (w,)) / norm, tm, "VAS_UPDEV", w; tagged=false), sows)
        end
        addterm!(lhs, -gmin(GZERO, lambda), tm, "VAS_UPDEV", "1"; tagged=false)
    end
    for sow in sows
        set_sow!(tm, sow)
        abs(phase.v) == 1 && addterm!(lhs, one, tm, "VAR_UC", "OBJ1")
        abs(phase.v) == 2 && addterm!(lhs, one, tm, "VAR_UC", "OBJZ")
    end
    addterm!(rhs, one, tm, "OBJZ"; tagged=false)
    row!("EQ_OBJ", (), "E", lhs, rhs)
    return n
end
