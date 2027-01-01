# M1.5 change 11: the run option OBJANN YES, the annualised objective.
#
# GAMS: eqobjann.tm L9-100 and eqobjcst.tm L17-63 (included from eqobj.mod L70,
# `$IFI %OBJANN%==YES $BATINCLUDE eqobjann.tm`), mod_equa.mod L31 and L49,
# maindrv.mod L33-36, v4.9.8.
#
# With OBJANN YES the investment, fixed and variable costs are written per
# period as annual costs, VAR_ANNCST(OBV,R,T,CUR), and summed over the periods
# with the present value factor OBJ_PVT:
#
# - mod_equa.mod L31 (`$IFI %OBJANN% == YES $GOTO CORE`) takes EQ_OBJFIX,
#   EQ_OBJINV, EQ_OBJSALV and EQ_OBJVAR out of the MODEL statement, and L49
#   adds EQ_OBJANN, EQ_ANNFIX, EQ_ANNINV and EQ_ANNVAR. EQ_OBJ and (under
#   %TIMESED% YES) EQ_OBJELS stay.
# - eqobjann.tm L16-17: OBVANN and SUM_OBJ('OBJSAL','OBJSAL') = 0, so EQ_OBJ
#   no longer reads VAR_OBJ(R,'OBJSAL',CUR).
# - eqobjann.tm L37-100: the annualising coefficients COEF_OBINV and
#   COEF_OBFIX (`eqobjann_prep!`).
#
# eqobj.mod L70 includes eqobjann.tm with no argument, so `%1` and `%2` are
# empty: the parameters are COEF_OBINV and COEF_OBFIX (L10-11), taxes and
# subsidies have no factor (`%2`, L54, L64, L79, L86-87), and L14 reads
# `$IF ==N $GOTO COEF`, taken as false here (the declarations and equations of
# L16-31 are compiled; mod_equa.mod L49 names the equations they declare).
# Only equ_ext.msa L11 passes arguments (`N *0`, MACRO MSA: outside Phase 1).
#
# The switch (`objann_on`): `$IFI`, so any case of YES. maindrv.mod L33-36
# comes first: %STAGES% is set to `YES` under STAGES or SPINES YES and to
# `Yes` under SENSIS YES, and L36 (`$IF %STAGES% == YES`, case-exact) then
# sets OBJANN to NO. So under STAGES or SPINES a run's OBJANN YES is off, and
# under SENSIS alone it stays on (refused, `objann_unported`).
#
# Not translated, refused with a message (`objann_unported`):
# - DAM_COST data: eqobjcst.tm L55-56 (the damage costs in EQ_ANNVAR). A
#   lasting refusal (m15-q3, James, 1 Jan 2027): GAMS 54.6.1 does not
#   compile the combination in TIMES v4.9.8 (errors at eqdamage.mod L96 and
#   L98, through eqobjcst.tm L56; G107);
# - %TIMESED% YES with a demand aggregate (MI_DMAS) that has no MI_ESUB
#   record in any period (an EPS record is one): the term of eqobjcst.tm
#   L57-61 (`annvar_dmas!`) is then empty for it. By the source GAMS
#   generates such a run, with an empty term (bnd_elas.mod L19 and L30
#   assign nothing without MI_ESUB); the refusal is a choice, for want of
#   a GAMS reference, not something the source asks for (M1.5 change 22 b:
#   the term itself is translated; its crafted case is demo12_objannagg);
# - a stepped run (TIMESTEP) with early retirements (VNRET defined): the
#   retirement terms of EQ_OBJANN (eqobjann.tm L27-28) and of EQ_ANNFIX
#   (eqobjcst.tm L39) then read data that solve.stp recomputes in each step
#   (listed at `objann_unported`); no GAMS reference of such a run.
#   A stepped run without them is translated (M1.5 change 22 c; crafted
#   case demo12_objannstp). Computed once: solve.stp has no line on OBJANN,
#   and eqobjann.tm L37-100 runs only at eqobj.mod L70, before the loop,
#   where eqobsalv.mod L23-25 has cleared SALV_INV and skipped L26-83. So
#   COEF_OBINV and COEF_OBFIX are the same in every step, and COEF_OBINV has
#   no salvage share (L53) and, COR_SALVD (assigned only at eqobsalv.mod
#   L73) being empty then, no decommissioning cost (L59-60) for any vintage
#   (G126). VAR_ANNCST is not fixed by solve.stp. The rows of EQ_ANNINV,
#   EQ_ANNFIX and EQ_ANNVAR are over R,T (eqobjcst.tm L17, L32, L49: not
#   %R_T%), so every step's model holds them for all periods; but what they
#   hold follows the step, through the symbols read at generation: V
#   (solve.stp L115 takes FORWARD out; RTP_CPTYR(R,V,T,P) in EQ_ANNINV and
#   EQ_ANNFIX), Y_EOH (solve.stp L118-119; EQ_ANNVAR through %TPULSE%,
#   eqobjvar.mod L14-17), the fixes of the earlier and the pending periods
#   (solve.stp L200-220, L268-281) and, under LINFLO (OBJ LIN, or OBJ ALT
#   without OBLONG), OBJ_PVT (coef_alt.lin L46-47, through solve.stp L124).
#   `eqobsalv_prep!`, run before `eqobjann_prep!`, gives the state before
#   the loop, and the steps of solve_stp.jl the rest; nothing here tests for
#   a step;
# - SENSIS YES (above).
# MACRO's own uses of these files (mod_equa.tm L32, mod_vars.msa L33,
# equ_ext.msa L11-12, solprep.msa L38 and L42, solve.msa L70) are outside
# Phase 1. The reports that read VAR_ANNCST (rptmain.tm L58-61, rpt_ext.mlf
# L55) are MACRO's too.

"""
    objann_on(tm) -> Bool

Whether the annualised objective is on: `%OBJANN%` is YES in any case
(`\$IFI`, eqobj.mod L70, mod_equa.mod L31 and L49) after maindrv.mod L33-36:

    \$   IFI %STAGES% == YES \$SET STAGES YES
    \$   IFI %SENSIS% == YES \$SET STAGES Yes
    \$   IFI %SPINES% == YES \$SET STAGES YES
    \$   IF  %STAGES% == YES \$SET SENSIS 'NO' SET OBJANN NO

GAMS: maindrv.mod L33-36; eqobj.mod L70; mod_equa.mod L31, L49, v4.9.8.
"""
function objann_on(tm::TimesModel)
    yes(name) = uppercase(gswitch(tm, name, "")) == "YES"
    yes("OBJANN") || return false
    stages = gswitch(tm, "STAGES", "")
    yes("STAGES") && (stages = "YES")      # L33
    yes("SENSIS") && (stages = "Yes")      # L34
    yes("SPINES") && (stages = "YES")      # L35
    return stages != "YES"                 # L36
end

"""
    objann_unported(tm) -> Vector{String}

What a run with OBJANN YES would need that is not translated (the file
header lists each with its GAMS lines). Empty without OBJANN YES.

The term of eqobjcst.tm L57-61 is translated (`annvar_dmas!`). What stays
refused of it is a TIMESED YES run with an aggregate COM of MI_DMAS(R,COM,C)
that has no MI_ESUB(R,T,COM) record in any period (pp_micro.mod L39: no
COM_ELAST 'N' on the aggregate): the term is empty for it and the rest is
translated. By the source GAMS generates such a run, with an empty term
(bnd_elas.mod L19 and L30 assign nothing without MI_ESUB), so the refusal
is a choice for want of a GAMS reference, not something the source asks
for. An EPS record counts as a record, as in GAMS: `\$MI_ESUB` holds for
EPS, and ABS(EPS) is EPS (pp_micro.mod L39), so bnd_elas.mod L30 assigns
MI_AGC and eqobjcst.tm L59 generates the term; such a run is not refused.

A stepped run is refused only with early retirements (VNRET defined, read
as `rcap_ctx` does from RP_RTF in the data, or a PRC_RCAP member): the
retirement terms would read data that each step recomputes, and no GAMS
reference shows such a run; this too is a choice for want of a reference.
EQ_OBJANN's (eqobjann.tm L28) reads OBJ_SUMS, OBJSCC and OBJ_DCEOH
(solve.stp L127: eqobsalv.mod L23, L36, L52, L61) and RVPRL (solve.stp
L128). EQ_ANNFIX's (eqobjcst.tm L39: prepret.dsc OBJFIX, L134-156) reads,
of these, RVPRL only, and also Y_EOH (solve.stp L118-119) and, under LINFLO,
OBJ_DIVIV (coef_alt.lin L156, through solve.stp L124). Without early
retirements a stepped run is translated (the file header; M1.5 change 22 c).

The refusal of DAM_COST data is lasting (m15-q3, James, 1 Jan 2027): GAMS 54.6.1
stops such a run of TIMES v4.9.8 with a compilation error at eqdamage.mod L96
and L98, through eqobjcst.tm L56 (G107), so there is nothing to translate.

The test on DAM_COST reads the data as they stand when it is called.
eqdamage.mod L28 removes the EPS records of DAM_COST at eqmain.mod L262,
after eqobj.mod. So with a DAM_COST that holds only EPS records,
`eqobjann_prep!` (run from the DD files, before that line) refuses, and
`eq_objann!` on a pre-solve dump (written after it) does not.

GAMS: eqobjann.tm L27-28; eqobjcst.tm L39, L55-56, L57-61; maindrv.mod
L34, L36; solve.stp L118-119, L124, L127-128; eqobsalv.mod L23, L36, L52,
L61; prepret.dsc L134-156; coef_alt.lin L156; pp_micro.mod L39;
bnd_elas.mod L19, L30; eqdamage.mod L28 (eqmain.mod L262), L96, L98, v4.9.8.
"""
function objann_unported(tm::TimesModel)
    out = String[]
    objann_on(tm) || return out
    d = tm.data
    uppercase(gswitch(tm, "SENSIS", "")) == "YES" &&
        push!(out, "OBJANN YES with SENSIS YES (maindrv.mod L34 sets STAGES to 'Yes', which L36 does not read as YES, so OBJANN stays on in a sensitivity run: eqobj.mod L70, eqobjann.tm)")
    # early retirement on as `rcap_ctx` reads it (VNRET defined: RP_RTF in the data), or a PRC_RCAP member
    stepped(tm) && (Reference.has_symbol(d.dump, "RP_RTF") || !isempty(gset_opt(d, "PRC_RCAP", 2))) &&
        push!(out, "OBJANN YES in a stepped run with early retirements (eqobjann.tm L27-28, eqobjcst.tm L39: the retirement terms read data that solve.stp recomputes in each step: OBJ_SUMS, OBJSCC and OBJ_DCEOH, L127, and RVPRL, L128, in EQ_OBJANN; RVPRL and Y_EOH, L118-119, in EQ_ANNFIX, with OBJ_DIVIV, L124, under OBJ LIN or under OBJ ALT without OBLONG; no GAMS reference of such a run)")
    hasdata(tm, "DAM_COST", 4) &&
        push!(out, "OBJANN YES with damage costs (eqobjcst.tm L55-56: TIMES v4.9.8 does not compile with this combination. GAMS 54.6.1 stops with a compilation error at eqdamage.mod L96 and L98, through eqobjcst.tm L56. TIMES.jl refuses the run too, and the refusal is lasting)")
    if timesed_on(tm)
        esub = Set((k[1], k[3]) for k in keys(gparam_opt(d, "MI_ESUB", 3).values))   # (r,com) with an MI_ESUB(r,t,com) record, EPS included
        any(k -> !((k[1], k[2]) in esub), gset_opt(d, "MI_DMAS", 3).keys) &&
            push!(out, "OBJANN YES with an elastic demand aggregate that has no elasticity of substitution (eqobjcst.tm L57-61: MI_DMAS(R,COM,C) with no MI_ESUB(R,T,COM), pp_micro.mod L39; no GAMS reference of such a run)")
    end
    return out
end

"The variable eqobjann.tm L18 declares: `POSITIVE VARIABLES VAR_ANNCST(OBV,R,ALLYEAR,CUR)`."
const OBJANN_VARS = VariableSpec[
    VariableSpec("VAR_ANNCST", ["OBV", "R", "ALLYEAR", "CUR"], true, "Annualised costs (eqobjann.tm L18)", 18),
]

"Declare eqobjann.tm's variable in the model's variable store (once)."
function objann_vars!(tm)
    for spec in OBJANN_VARS
        n = uppercase(spec.name)
        haskey(tm.vars.families, n) && continue
        tm.vars.families[n] = VarFamily(spec)
        push!(tm.vars.order, n)
    end
    return tm
end

"OBVANN (eqobjann.tm L16): `SET OBVANN(OBV) / OBJINV, OBJFIX, OBJVAR /`."
const OBVANN = ["OBJINV", "OBJFIX", "OBJVAR"]

"""
    eqobjann_prep_symbols(tm) -> Vector{String}

The sets and parameters eqobjann.tm settles (nothing without OBJANN YES).
SUM_OBJ (L17) and OBJ_SUMSI (L37, L100) are settled by earlier steps in every
other run (`eqobjinv_prep_symbols`, `eqobsalv_prep_symbols`).
"""
eqobjann_prep_symbols(tm) = objann_on(tm) ? ["OBVANN", "SUM_OBJ", "OBJ_SUMSI", "COEF_CRF", "COEF_OBINV", "COEF_OBFIX"] : String[]

"""
    eqobjann_prep!(tm) -> tm

The data statements of eqobjann.tm, in a run with OBJANN YES (nothing
otherwise):

    SET OBVANN(OBV) / OBJINV, OBJFIX, OBJVAR /;                                                    (L16)
    SUM_OBJ(OBV('OBJSAL'),OBV) = 0;                                                                (L17)
    OPTION CLEAR=OBJ_SUMSI;                                                                        (L37)
    FIL2(V) = B(V)-YEARVAL(V);                                                                     (L38)
    OBJ_SUMSI(RTP(R,V(LL),P),LL+(FIL2(V)+NCAP_ILED(R,V,P))) = YES;                                 (L39)
    COEF_CRF(OBJ_ICUR(R,V,P,CUR)) =                                                                (L42-44)
      SUM(RTP_CPTYR(R,TT(V),T,P),COEF_CPT(R,V,T,P)*OBJ_PVT(R,T,CUR)) +
      SUM(OBJ_SUMSI(R,PASTMILE(V),P,K),OBJ_DISC(R,K,CUR)*(1-(1+G_DRATE(R,V,CUR))**(-NCAP_TLIFE(R,V,P)))/(1-(1/(1+G_DRATE(R,V,CUR)))));
    COEF_OBINV(OBJ_ICUR(R,V,P,CUR)) = (1/COEF_CRF(R,V,P,CUR))\$COEF_CRF(R,V,P,CUR) * (                (L48-61)
      SUM(OBJ_SUMII(R,V,P,LIFE,K_EOH,JOT), %CAPJD%
        SUM(INVSPRED(K_EOH,JOT,LL,K), OBJ_DISC(R,K,CUR) * (1-SALV_INV(R,V,P,LL)\$T(V)) *
          (OBJ_ICOST(R,K,P,CUR) + (OBJ_ITAX(R,K,P,CUR) - OBJ_ISUB(R,K,P,CUR)))) *
        COR_SALVI(R,V,P,CUR) / OBJ_DIVI(R,V,P)) +
      SUM(OBJ_SUMIII(R,V,P,LL,K,Y)\$OBJ_DCOST(R,V,P,CUR),
        OBJ_DISC(R,Y,CUR) * COR_SALVD(R,V,P,CUR) * OBJ_DCOST(R,K,P,CUR) / OBJ_DIVIII(R,V,P)));
    COEF_OBINV(OBJ_ICUR(R,PASTMILE(V),P,CUR))\$PRC_RESID(R,'0',P) =                                 (L63-64)
      OBJ_CRF(R,V,P,CUR)*(OBJ_ICOST(R,V,P,CUR)+(OBJ_ITAX(R,V,P,CUR)-OBJ_ISUB(R,V,P,CUR)));
    COEF_CRF(OBJ_FCUR(R,V,P,CUR)) = SUM(RTP_CPTYR(R,V,T,P),COEF_CPT(R,V,T,P)*OBJ_PVT(R,T,CUR));    (L68)
    \$IFI NOT %ANNCOST%==LEV COEF_CRF(OBJ_FCUR(R,PASTMILE(V),P,CUR)) =                              (L69)
      SUM(OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE),OBJ_LIFE(K_EOH,R,JOT,LIFE,CUR));
    COEF_OBFIX(OBJ_FCUR(R,V,P,CUR)) = (1/COEF_CRF(R,V,P,CUR))\$COEF_CRF(R,V,P,CUR) * (                (L73-94)
      SUM(OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE)\$(NOT RTP_ISHPR(R,V,P)),
        SUM(INVSPRED(K_EOH,JOT,LL,K), OBJ_LIFE(LL,R,JOT,LIFE,CUR) * %CAPWD%
          (OBJ_FOM(R,K,P,CUR)+(OBJ_FTX(R,K,P,CUR)-OBJ_FSB(R,K,P,CUR)))) / OBJ_DIVIV(R,V,P)) +
      SUM(OBJ_SUMIV(K_EOH,RTP_ISHPR(R,V,P),JOT,LIFE),
        SUM((INVSPRED(K_EOH,JOT,LL,K),OPYEAR(LIFE,AGE),Y_EOH(LL+(ORD(AGE)-1))),
          OBJ_DISC(R,Y_EOH,CUR) * (1+SUM(PERIODYR(T,Y_EOH),RTP_CPX(R,V,P,T))\$NCAP_CPX(R,V,P)) * %CAPWD%
          (OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) +
           OBJ_FTX(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'2',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) -
           OBJ_FSB(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'3',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)))
        ) / OBJ_DIVIV(R,V,P)) +
      SUM(OBJ_SUMIVS(R,V,P,K,Y), OBJ_DISC(R,Y,CUR) * OBJ_DLAGC(R,K,P,CUR)));
    COEF_OBFIX(OBJ_FCUR(R,PASTMILE(V),P,CUR))\$PRC_RESID(R,'0',P) =                                 (L96-98)
      COEF_OBFIX(R,V,P,CUR) * COEF_CRF(R,V,P,CUR) /
      SUM(VNT(V,T)\$PRC_RESID(R,T,P),PRC_RESID(R,T,P)/NCAP_PASTI(R,V,P)*OBJ_PVT(R,T,CUR));
    OPTION CLEAR=OBJ_SUMSI,CLEAR=COEF_CRF;                                                         (L100)

Index sets (the header of eqobj.jl; G8): V is MODLYEAR, T and TT are
MILESTONYR, K is EACHYEAR; K_EOH, Y and Y_EOH are sets of their own; LL is
ALLYEAR. `%1` and `%2` are empty (the file header). %CAPJD% and %CAPWD% are
`OBJ_JD(R,CUR,K_EOH,JOT)*` and `OBJ_WD(R,CUR,K_EOH,JOT,K)*` under a non-empty
%CTST%, empty otherwise (coef_alt.lin L91, L107). The lead of L39 is by a
real amount, rounded half away from zero (G29). `x**y` is `gpow`. A division
by zero stops the run, as in GAMS. In L17 OBV controls both positions, so
only SUM_OBJ('OBJSAL','OBJSAL') is zeroed (its record leaves the parameter).
FIL2 keeps the values of L38 (a scratch parameter; later statements assign
it again before they read it).

In a stepped run (TIMESTEP) SALV_INV and COR_SALVD are empty here
(eqobsalv.mod L23-25, L73), so COEF_OBINV has no salvage share (L53) and no
decommissioning cost (L59-60) for any vintage, as in GAMS (G126).

GAMS: eqobjann.tm L16-17, L37-100, v4.9.8.
"""
function eqobjann_prep!(tm::TimesModel)
    objann_on(tm) || return tm
    u = objann_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    d = tm.data
    yax = YearAxis(tm)
    S(name, n) = gset_opt(d, name, n)
    P(name, n) = gparam_opt(d, name, n)
    one = GNum(1.0)
    nz(x::GNum) = x.v != 0 || x.eps
    V, T, K = S("MODLYEAR", 1), S("MILESTONYR", 1), S("EACHYEAR", 1)
    k_eoh, yset, y_eoh = S("K_EOH", 1), S("Y", 1), S("Y_EOH", 1)
    pastmile = S("PASTMILE", 1)
    capx = !isempty(ctst(tm))                                           # %CAPJD%, %CAPWD%

    # L16-17
    gput!(tm, "OBVANN", Set((o,) for o in OBVANN))
    sum_obj = gvalues(tm, "SUM_OBJ", 2)
    delete!(sum_obj, ("OBJSAL", "OBJSAL"))
    gput!(tm, "SUM_OBJ", sum_obj)

    # L37-39
    B, iled = P("B", 1), P("NCAP_ILED", 3)
    fil2 = gvalues(tm, "FIL2", 1)
    for (v,) in V
        gassign!(fil2, (v,), gv(B, (v,)).v - yax.yearval[v])
    end
    gput!(tm, "FIL2", fil2)
    rtp = gset(tm, "RTP")
    sumsi_of = Dict{NTuple{3,String},Vector{String}}()                  # (r,v,p) -> the years of OBJ_SUMSI(r,v,p,·)
    for (r, v, p) in rtp
        (v,) in V || continue
        y = lead(yax, v, glead(gv(fil2, (v,)).v + gv(iled, (r, v, p)).v))
        y === nothing || push!(get!(() -> String[], sumsi_of, (r, v, p)), y)
    end

    # L42-44: COEF_CRF over OBJ_ICUR
    obj_icur, obj_fcur = S("OBJ_ICUR", 4), S("OBJ_FCUR", 4)
    cptyr_of_rvp = indexby(S("RTP_CPTYR", 4), (1, 2, 4))                # (r,v,p) -> RTP_CPTYR(r,v,t,p)
    coef_cpt, obj_pvt, obj_disc = P("COEF_CPT", 4), P("OBJ_PVT", 3), P("OBJ_DISC", 3)
    g_drate, tlife = P("G_DRATE", 3), P("NCAP_TLIFE", 3)
    # SUM(RTP_CPTYR(R,V,T,P),COEF_CPT(R,V,T,P)*OBJ_PVT(R,T,CUR)), T in MILESTONYR
    function cpt_pvt(r, v, p, cur)
        s = GZERO
        for (_, _, t, _) in get(cptyr_of_rvp, (r, v, p), NO4)
            (t,) in T && (s = s + gv(coef_cpt, (r, v, t, p)) * gv(obj_pvt, (r, t, cur)))
        end
        return s
    end
    coef_crf = Dict{NTuple{4,String},Float64}()
    icur_sorted = collect(obj_icur.keys); gams_sort!(icur_sorted, d)
    for (r, v, p, cur) in icur_sorted
        (v,) in V || continue
        s = (v,) in T ? cpt_pvt(r, v, p, cur) : GZERO                  # RTP_CPTYR(R,TT(V),T,P)
        if (v,) in pastmile
            for k in get(sumsi_of, (r, v, p), String[])
                (k,) in K || continue
                gd = gv(g_drate, (r, v, cur))
                s = s + gv(obj_disc, (r, k, cur)) * (one - gpow(one + gd, -gv(tlife, (r, v, p)))) / (one - (one / (one + gd)))
            end
        end
        gassign!(coef_crf, (r, v, p, cur), s)
    end

    # L48-61: COEF_OBINV
    ob_icost, ob_itax, ob_isub, ob_dcc = P("OB_ICOST", 4), P("OB_ITAX", 4), P("OB_ISUB", 4), P("OB_DCC", 4)
    sumii_of = indexby(S("OBJ_SUMII", 6), (1, 2, 3))                    # (r,v,p) -> OBJ_SUMII(r,v,p,life,k_eoh,jot)
    sumiii_of = indexby(S("OBJ_SUMIII", 6), (1, 2, 3))                  # (r,v,p) -> OBJ_SUMIII(r,v,p,ll,k,y)
    invspred_of = indexby(S("INVSPRED", 4), (1, 2))                     # (k_eoh,jot) -> INVSPRED(k_eoh,jot,ll,k)
    salv_inv, cor_salvi, cor_salvd = P("SALV_INV", 4), P("COR_SALVI", 4), P("COR_SALVD", 4)
    obj_divi, obj_diviii, obj_jd = P("OBJ_DIVI", 3), P("OBJ_DIVIII", 3), P("OBJ_JD", 4)
    coef_obinv = Dict{NTuple{4,String},Float64}()
    for (r, v, p, cur) in icur_sorted
        (v,) in V || continue
        inner = GZERO
        for (_, _, _, _, ke, jot) in get(sumii_of, (r, v, p), NO6)
            (ke,) in k_eoh || continue
            s = GZERO
            for (_, _, ll, k) in get(invspred_of, (ke, jot), NO4)
                (k,) in K || continue
                s = s + gv(obj_disc, (r, k, cur)) * (one - gif(gv(salv_inv, (r, v, p, ll)), (v,) in T)) *
                        (obmac(ob_icost, r, k, p, cur) + (obmac(ob_itax, r, k, p, cur) - obmac(ob_isub, r, k, p, cur)))
            end
            capx && (s = gv(obj_jd, (r, cur, ke, jot)) * s)
            inner = inner + s * gv(cor_salvi, (r, v, p, cur)) / gv(obj_divi, (r, v, p))
        end
        if nz(obmac(ob_dcc, r, v, p, cur))                              # $OBJ_DCOST(R,V,P,CUR)
            for (_, _, _, _, k, y) in get(sumiii_of, (r, v, p), NO6)
                ((k,) in K && (y,) in yset) || continue
                inner = inner + gv(obj_disc, (r, y, cur)) * gv(cor_salvd, (r, v, p, cur)) * obmac(ob_dcc, r, k, p, cur) /
                                gv(obj_diviii, (r, v, p))
            end
        end
        crf = gv(coef_crf, (r, v, p, cur))
        gassign!(coef_obinv, (r, v, p, cur), nz(crf) ? (one / crf) * inner : GZERO)
    end
    # L63-64
    resid, obj_crf = P("PRC_RESID", 3), P("OBJ_CRF", 4)
    for (r, v, p, cur) in icur_sorted
        ((v,) in V && (v,) in pastmile && haskey(resid, (r, "0", p))) || continue
        gassign!(coef_obinv, (r, v, p, cur), gv(obj_crf, (r, v, p, cur)) *
                 (obmac(ob_icost, r, v, p, cur) + (obmac(ob_itax, r, v, p, cur) - obmac(ob_isub, r, v, p, cur))))
    end
    gput!(tm, "COEF_OBINV", coef_obinv)

    # L68-69: COEF_CRF over OBJ_FCUR
    fcur_sorted = collect(obj_fcur.keys); gams_sort!(fcur_sorted, d)
    sumiv_of = indexby(S("OBJ_SUMIV", 6), (2, 3, 4))                    # (r,v,p) -> OBJ_SUMIV(k_eoh,r,v,p,jot,life)
    obj_life = P("OBJ_LIFE", 5)
    lev = uppercase(gswitch(tm, "ANNCOST", "")) == "LEV"
    for (r, v, p, cur) in fcur_sorted
        (v,) in V || continue
        gassign!(coef_crf, (r, v, p, cur), cpt_pvt(r, v, p, cur))       # L68
        if !lev && (v,) in pastmile                                     # L69
            s = GZERO
            for (ke, _, _, _, jot, life) in get(sumiv_of, (r, v, p), NO6)
                (ke,) in k_eoh && (s = s + gv(obj_life, (ke, r, jot, life, cur)))
            end
            gassign!(coef_crf, (r, v, p, cur), s)
        end
    end

    # L73-94: COEF_OBFIX
    c = objann_fix_ctx(tm)
    sumivs_of = indexby(S("OBJ_SUMIVS", 5), (1, 2, 3))                  # (r,v,p) -> OBJ_SUMIVS(r,v,p,k,y)
    rtp_ishpr, obj_diviv, ob_dlc = S("RTP_ISHPR", 3), P("OBJ_DIVIV", 3), P("OB_DLC", 4)
    ob_fom, ob_ftx, ob_fsb = P("OB_FOM", 4), P("OB_FTX", 4), P("OB_FSB", 4)
    opyear_of_life = indexby(S("OPYEAR", 2), (1,))
    periodyr_of_y = indexby(S("PERIODYR", 2), (2,))
    rtp_cpx, ncap_cpx = P("RTP_CPX", 4), P("NCAP_CPX", 3)
    ageax = OrdAxis(tm, "AGE")
    coef_obfix = Dict{NTuple{4,String},Float64}()
    for (r, v, p, cur) in fcur_sorted
        (v,) in V || continue
        inner = GZERO
        shpr = (r, v, p) in rtp_ishpr
        for (ke, _, _, _, jot, life) in get(sumiv_of, (r, v, p), NO6)
            (ke,) in k_eoh || continue
            s = GZERO
            for (_, _, ll, k) in get(invspred_of, (ke, jot), NO4)
                (k,) in K || continue
                w = c.wd(r, cur, ke, jot, k)
                if !shpr
                    s = s + gv(obj_life, (ll, r, jot, life, cur)) * w *
                            (obmac(ob_fom, r, k, p, cur) + (obmac(ob_ftx, r, k, p, cur) - obmac(ob_fsb, r, k, p, cur)))
                    continue
                end
                for (_, age) in get(opyear_of_life, (life,), NTuple{2,String}[])
                    y = lead(yax, ll, ageax.pos[age] - 1)
                    (y === nothing || !((y,) in y_eoh)) && continue
                    cpx = GZERO
                    for (t, _) in get(periodyr_of_y, (y,), NTuple{2,String}[])
                        (t,) in T && (cpx = cpx + gv(rtp_cpx, (r, v, p, t)))
                    end
                    s = s + gv(obj_disc, (r, y, cur)) * (1 + gif(cpx, haskey(ncap_cpx, (r, v, p)))) * w *
                            (obmac(ob_fom, r, k, p, cur) * c.shaped(r, v, p, "1", age, y) +
                             obmac(ob_ftx, r, k, p, cur) * c.shaped(r, v, p, "2", age, y) -
                             obmac(ob_fsb, r, k, p, cur) * c.shaped(r, v, p, "3", age, y))
                end
            end
            inner = inner + s / gv(obj_diviv, (r, v, p))
        end
        for (_, _, _, k, y) in get(sumivs_of, (r, v, p), NO5)
            ((k,) in K && (y,) in yset) || continue
            inner = inner + gv(obj_disc, (r, y, cur)) * obmac(ob_dlc, r, k, p, cur)
        end
        crf = gv(coef_crf, (r, v, p, cur))
        gassign!(coef_obfix, (r, v, p, cur), nz(crf) ? (one / crf) * inner : GZERO)
    end
    # L96-98
    vnt_of_v = indexby(S("VNT", 2), (1,))
    ncap_pasti = P("NCAP_PASTI", 3)
    for (r, v, p, cur) in fcur_sorted
        ((v,) in V && (v,) in pastmile && haskey(resid, (r, "0", p))) || continue
        den = GZERO
        for (_, t) in get(vnt_of_v, (v,), NTuple{2,String}[])
            ((t,) in T && haskey(resid, (r, t, p))) || continue
            den = den + gv(resid, (r, t, p)) / gv(ncap_pasti, (r, v, p)) * gv(obj_pvt, (r, t, cur))
        end
        gassign!(coef_obfix, (r, v, p, cur), gv(coef_obfix, (r, v, p, cur)) * gv(coef_crf, (r, v, p, cur)) / den)
    end
    gput!(tm, "COEF_OBFIX", coef_obfix)

    # L100
    gput!(tm, "OBJ_SUMSI", Set{NTuple{4,String}}())
    gput!(tm, "COEF_CRF", Dict{NTuple{4,String},Float64}())
    return tm
end

"""
%CAPWD% and the RTP_SHAPE factor of the fixed costs, as closures over the
model's data: `wd(r, cur, k_eoh, jot, k)` is OBJ_WD under a non-empty %CTST%
and 1 otherwise (coef_alt.lin L107); `shaped(r, v, p, cls, age, y)` is
`1+SUM(RTP_SHAPE(R,V,P,cls,J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)`
(eqobjann.tm L85-87; the same factors as in `eq_objfix!`).

GAMS: eqobjann.tm L78, L83, L85-87; coef_alt.lin L107, v4.9.8.
"""
function objann_fix_ctx(tm::TimesModel)
    d = tm.data
    capwd = !isempty(ctst(tm))
    obj_wd = gparam_opt(d, "OBJ_WD", 5)
    shape_of = indexby(gset_opt(d, "RTP_SHAPE", 6), (1, 2, 3, 4))
    shape, multi = gparam_opt(d, "SHAPE", 2), gparam_opt(d, "MULTI", 2)
    wd(r, cur, k_eoh, jot, k) = capwd ? gv(obj_wd, (r, cur, k_eoh, jot, k)) : GNum(1.0)
    function shaped(r, v, p, cls, age, y)
        s = GZERO
        for (_, _, _, _, j, jj) in get(shape_of, (r, v, p, cls), NO6)
            s = s + (gv(shape, (j, age)) * gv(multi, (jj, y)) - 1)
        end
        return 1 + s
    end
    return (; wd, shaped)
end

"""
    annvar_dmas!(tm) -> (rhs, r, t, cur) -> rhs

The term of the demand aggregates in EQ_ANNVAR(R,T,CUR), subtracted from
the side of VAR_ANNCST; a function that does nothing unless %TIMESED% is
YES (eqobjcst.tm L57, a case-exact `\$IF`: `timesed_on`).

    - SUM((MI_DMAS(R,COM,C),BDNEQ(BD))\$MI_ESUB(R,T,COM), BDSIG(BD) *
        SUM(RTCS_VARC(R,T,C,S)\$COM_STEP(R,C,BD), COEF_PVT(R,T) * COM_BPRICE(R,T,C,S,CUR) *
          SUM(RCJ(R,C,J,BD),%VART%_ELAST(R,T,C,S,J,BD %SWS%) * MI_AGC(R,T,COM,C,J,BD))))

MI_DMAS(R,COM,C) maps the aggregate COM to its component C (pp_micro.mod
L18, L39: MI_ESUB is on the aggregate). The sums run in the order written:
MI_DMAS, BDNEQ, RTCS_VARC of the row's period, RCJ. A step whose MI_AGC has
no record (every step of the first period, bnd_elas.mod L30) gives no
term; L31-34 then give the CES components (MI_DOPE) their value. %VART% and %SWS% are plain here: STAGES and SPINES set OBJANN to NO
(maindrv.mod L36).

GAMS: eqobjcst.tm L57-61; bnd_elas.mod L30-34; pp_micro.mod L18, L39, v4.9.8.
"""
function annvar_dmas!(tm::TimesModel)
    timesed_on(tm) || return (rhs, r, t, cur) -> rhs                    # L57
    d = tm.data
    dmas = gset_opt(d, "MI_DMAS", 3)
    isempty(dmas.keys) && return (rhs, r, t, cur) -> rhs
    esub, agc = gparam_opt(d, "MI_ESUB", 3), gparam_opt(d, "MI_AGC", 6)
    step, pvt, bprice = gparam_opt(d, "COM_STEP", 3), gparam(tm, "COEF_PVT"), gparam_opt(d, "COM_BPRICE", 5)
    bdneq = [k[1] for k in gset(tm, "BDNEQ").keys]
    dmas_of = indexby(dmas, (1,))                                       # (r,) -> MI_DMAS(r,com,c)
    varc_of = indexby(gset(tm, "RTCS_VARC"), (1, 2, 3))                 # (r,t,c) -> RTCS_VARC(r,t,c,s)
    rcj_of = indexby(gset_opt(d, "RCJ", 4), (1, 2, 4))                  # (r,c,bd) -> RCJ(r,c,j,bd)
    return function (rhs, r, t, cur)
        for (_, com, c) in get(dmas_of, (r,), NTuple{3,String}[]), b in bdneq
            iszero(gv(esub, (r, t, com))) && continue                   # $MI_ESUB(R,T,COM)
            iszero(gv(step, (r, c, b))) && continue                     # $COM_STEP(R,C,BD)
            for (_, _, _, s) in get(varc_of, (r, t, c), NTuple{4,String}[])
                k0 = GNum(bdsig(b)) * gv(pvt, (r, t)) * gv(bprice, (r, t, c, s, cur))
                for (_, _, j, _) in get(rcj_of, (r, c, b), NTuple{4,String}[])
                    haskey(agc.values, (r, t, com, c, j, b)) || continue   # no MI_AGC record: no term
                    addterm!(rhs, -(k0 * gv(agc, (r, t, com, c, j, b))), tm, "VAR_ELAST", r, t, c, s, j, b; tagged=false)
                end
            end
        end
        return rhs
    end
end

"""
    eq_objann!(tm) -> Int

Generate EQ_OBJANN, EQ_ANNINV, EQ_ANNFIX and EQ_ANNVAR, the rows that take
the place of EQ_OBJINV, EQ_OBJFIX, EQ_OBJSALV and EQ_OBJVAR under OBJANN YES
(mod_equa.mod L31, L49); returns the number of rows.

    EQ_OBJANN(OBVANN,RDCUR(R,CUR))..                                                    (eqobjann.tm L25-29)
      VAR_OBJ(R,OBVANN,CUR) =E= SUM(T, OBJ_PVT(R,T,CUR) * VAR_ANNCST(OBVANN,R,T,CUR))
      \$IF DEFINED VNRET
      + SUM(OBJ_SUMS(R,V,P)\$RVPRL(R,V,P),OBJSCC(R,V,P,CUR)*OBJ_DCEOH(R,CUR)*
            (VAR_NCAP(R,V,P)\$T(V)+NCAP_PASTI(R,V,P)-VAR_SCAP(R,V,'0',P)))\$DIAG(OBVANN,'OBJINV');

    EQ_ANNINV(R,T,CUR)\$RDCUR(R,CUR)..                                                   (eqobjcst.tm L17-26)
      VAR_ANNCST('OBJINV',R,T,CUR) =E=
      SUM(RTP_CPTYR(R,V,T,P)\$OBJ_ICUR(R,V,P,CUR), COEF_CPT(R,V,T,P) *
          COEF_OBINV(R,V,P,CUR) * (VAR_NCAP(R,V,P)\$TT(V)+NCAP_PASTI(R,V,P)));

    EQ_ANNFIX(R,T,CUR)\$RDCUR(R,CUR)..                                                   (eqobjcst.tm L32-43)
      VAR_ANNCST('OBJFIX',R,T,CUR)*OBJ_PVT(R,T,CUR) =E=
      \$IF DEFINED VNRET \$BATINCLUDE prepret.dsc OBJFIX
      SUM(RTP_CPTYR(R,V,T,P)\$COEF_OBFIX(R,V,P,CUR), COEF_CPT(R,V,T,P) * OBJ_PVT(R,T,CUR) *
          COEF_OBFIX(R,V,P,CUR) * (VAR_NCAP(R,V,P)\$TT(V)+NCAP_PASTI(R,V,P)));

    EQ_ANNVAR(R,T,CUR)\$RDCUR(R,CUR)..                                                   (eqobjcst.tm L49-63)
      \$BATINCLUDE eqobjvar.mod mod *
      OBJ_PVT(R,T,CUR) * VAR_ANNCST('OBJVAR',R,T,CUR)
      \$IF NOT %TIMESED%==YES \$GOTO DONELS                                              (L57)
      - SUM((MI_DMAS(R,COM,C),BDNEQ(BD))\$MI_ESUB(R,T,COM), BDSIG(BD) *                  (L58-61)
          SUM(RTCS_VARC(R,T,C,S)\$COM_STEP(R,C,BD), COEF_PVT(R,T) * COM_BPRICE(R,T,C,S,CUR) *
            SUM(RCJ(R,C,J,BD),VAR_ELAST(R,T,C,S,J,BD) * MI_AGC(R,T,COM,C,J,BD))))
      ;

In EQ_ANNVAR the second argument `*` comments out L22 and L113 of
eqobjvar.mod (its row header and its right-hand side), so the left-hand side
is the body of EQ_OBJVAR (eqobjvar.mod L25-107) with T controlled by the row:
every sum of that body over T has the row's period only. `eq_objvar!` builds
it, with its `rows` argument. The same holds for prepret.dsc OBJFIX
(L134-156) in EQ_ANNFIX (`objfix_ret!` with its `period` argument).

The term of the demand aggregates (eqobjcst.tm L57-61, under %TIMESED% YES)
stands after the `=E=` of eqobjvar.mod L109, so on the side of VAR_ANNCST,
with its minus (`annvar_dmas!`). It is not the MI_AGC term of EQ_OBJELS
(eqobjels.mod L28): its condition is MI_ESUB(R,T,COM) on the aggregate COM,
not MI_DOPE(R,T,C) on the component; it has no test on COM_ELAST; MI_AGC
has no record in the first period (bnd_elas.mod L30: `T(TT+1)`). EQ_OBJELS
stays in the model under OBJANN (mod_equa.mod L30 is before L31), so where
both conditions hold the same product is in EQ_OBJ through VAR_OBJELS and
through VAR_OBJ(R,'OBJVAR',CUR): translated as written (D73, a candidate).
The damage term (eqobjcst.tm L55-56) is refused for good (`objann_unported`): GAMS does not compile it (G107).

NCAP_PASTI has no PASTYEAR test in these rows. V is MODLYEAR, T and TT are
MILESTONYR (G8). "DEFINED VNRET" is early retirement on (`rcap_ctx`). The
rows carry no %SOW% or %VAR% tag in the source (STAGES and SPINES set OBJANN
to NO, maindrv.mod L36).

GAMS: eqobjann.tm L18-31; eqobjcst.tm L17-63; mod_equa.mod L30-31, L49;
eqobjvar.mod L109; bnd_elas.mod L30-34, v4.9.8.
"""
function eq_objann!(tm::TimesModel)
    u = objann_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    objann_vars!(tm)
    x = objective_context(tm)
    obj_pvt = gparam(tm, "OBJ_PVT")
    coef_cpt = gparam(tm, "COEF_CPT")
    coef_obinv, coef_obfix = gparam(tm, "COEF_OBINV"), gparam(tm, "COEF_OBFIX")
    cptyr_of_rt = indexby(gset(tm, "RTP_CPTYR"), (1, 3))                # (r,t) -> RTP_CPTYR(r,v,t,p)
    regs = unique!([r for (r, _) in x.rdcur.keys])
    curs_of_r = Dict(r => [c for (rr, c) in x.rdcur.keys if rr == r] for r in regs)
    ncap_pasti = x.ncap_pasti
    # (VAR_NCAP(R,V,P)$TT(V)+NCAP_PASTI(R,V,P)) times k
    function ncap_pasti!(expr, k::GNum, r, v, p)
        (v,) in x.t && addterm!(expr, k, tm, "VAR_NCAP", r, v, p; tagged=false)
        addconst!(expr, k * gv(ncap_pasti, (r, v, p)))
    end
    n = 0

    # EQ_OBJANN (eqobjann.tm L25-29)
    rc = rcap_ctx(tm)
    rvprl = rc.on ? gparam(tm, "RVPRL") : nothing
    for (obvann,) in gset(tm, "OBVANN"), (r, cur) in x.rdcur             # OBVANN in GAMS's order of its labels
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        addterm!(lhs, GNum(1.0), tm, "VAR_OBJ", r, obvann, cur; tagged=false)
        for (t,) in x.t
            addterm!(rhs, gv(obj_pvt, (r, t, cur)), tm, "VAR_ANNCST", obvann, r, t, cur; tagged=false)
        end
        if rc.on && obvann == "OBJINV"                                  # L27-28
            dceoh = gv(x.obj_dceoh, (r, cur))
            for (_, v, p) in get(x.sums_of_r, (r,), NTuple{3,String}[])
                ((v,) in x.v && haskey(rvprl.values, (r, v, p))) || continue
                k = gv(x.objscc, (r, v, p, cur)) * dceoh
                (v,) in x.t && addterm!(rhs, k, tm, "VAR_NCAP", r, v, p; tagged=false)
                addconst!(rhs, k * gv(ncap_pasti, (r, v, p)))
                addterm!(rhs, -k, tm, "VAR_SCAP", r, v, "0", p; tagged=false)
            end
        end
        gconstraint!(tm, "EQ_OBJANN", (obvann, r, cur), "E", lhs, rhs) === nothing || (n += 1)
    end

    # EQ_ANNINV (eqobjcst.tm L17-26)
    for r in regs, (t,) in x.t, cur in curs_of_r[r]
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        addterm!(lhs, GNum(1.0), tm, "VAR_ANNCST", "OBJINV", r, t, cur; tagged=false)
        for (_, v, _, p) in get(cptyr_of_rt, (r, t), NO4)
            ((v,) in x.v && (r, v, p, cur) in x.obj_icur) || continue
            ncap_pasti!(rhs, gv(coef_cpt, (r, v, t, p)) * gv(coef_obinv, (r, v, p, cur)), r, v, p)
        end
        gconstraint!(tm, "EQ_ANNINV", (r, t, cur), "E", lhs, rhs) === nothing || (n += 1)
    end

    # EQ_ANNFIX (eqobjcst.tm L32-43)
    c = objann_fix_ctx(tm)
    for r in regs, (t,) in x.t, cur in curs_of_r[r]
        lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
        pvt = gv(obj_pvt, (r, t, cur))
        addterm!(lhs, pvt, tm, "VAR_ANNCST", "OBJFIX", r, t, cur; tagged=false)
        objfix_ret!(rhs, tm, x, r, cur, c.wd, c.shaped; period=t)       # L39: prepret.dsc OBJFIX, T controlled
        for (_, v, _, p) in get(cptyr_of_rt, (r, t), NO4)
            ((v,) in x.v && haskey(coef_obfix, (r, v, p, cur))) || continue
            ncap_pasti!(rhs, gv(coef_cpt, (r, v, t, p)) * pvt * gv(coef_obfix, (r, v, p, cur)), r, v, p)
        end
        gconstraint!(tm, "EQ_ANNFIX", (r, t, cur), "E", lhs, rhs) === nothing || (n += 1)
    end

    # EQ_ANNVAR (eqobjcst.tm L49-63): the body of eqobjvar.mod with T controlled by the row
    dmas! = annvar_dmas!(tm)
    n += eq_objvar!(tm; rows = function (body!)
        m = 0
        for r in regs, (t,) in x.t, cur in curs_of_r[r]
            lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
            body!(lhs, r, cur, t)
            addterm!(rhs, gv(obj_pvt, (r, t, cur)), tm, "VAR_ANNCST", "OBJVAR", r, t, cur; tagged=false)
            dmas!(rhs, r, t, cur)                                       # L57-61
            gconstraint!(tm, "EQ_ANNVAR", (r, t, cur), "E", lhs, rhs) === nothing || (m += 1)
        end
        m
    end)
    return n
end
