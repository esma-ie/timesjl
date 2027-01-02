# M1.3 change 72: stages.stc, the preprocessing of a multi-stage stochastic run: the event tree, the
# uncertain attributes copied down it (fillsow.stc, fillsow.jl), and the multipliers the equations of
# the stochastic model read (OBJ_SIC, RTP_FFCS, RTP_SAFS, S_COM_FR, RCS_SSFR).
#
# GAMS: stages.stc L9-272, v4.9.8. maindrv.mod L65 `$IFI %STAGES%==YES $BATINCLUDE stages.stc` includes
# it after ppm_ext (L58) and before coefmain.mod (L72), whose L11 (`$IFI NOT %STAGES%==YES`: one SOW,
# '1') is then left out. The test is case-blind, so the file runs in a STAGES, a SPINES and a SENSIS
# run (`stages_on_stc`).
#
# Compile time, nothing to run:
# - L9: `$IF %MACRO%==YES $ABORT`; a MACRO run is refused before it gets here.
# - L10, L207-208: `$IF %1==MCA $GOTO POST`, `$IF %MCA%==YES $EXIT`. maindrv.mod L65 passes no argument
#   and MCA has no source in v4.9.8, so the file runs from L12 to L272.
# - L12-16: the SOW tags (SW_TAGS, SW_STVARS, SWD, SWX, SWTX), M1.3 change 73 (src/model/sow_tags.jl).
#   L13 and L15 test `$IF %STAGES%==YES`, case-exact: not under SENSIS, where %STAGES% is `Yes`
#   (maindrv.mod L34). L16 empties %SWD% under `$IF %SENSIS%==YES` (`sensis_stc`).
# - L17: `SET AUXSOW(ALLSOW) / 1 /`, a data statement: in every dump from the input one.
# - L20-21: `$SETGLOBAL VAR_UC YES`: the files after stages.stc read %VAR_UC% as YES (`stages_stc!` sets
#   the switch).
# - L142, L173: DISPLAY under `$IF SETLOCAL DEBUG` (L23 is a comment).
# - L192-194, L202, L214, L238, L250: `$IF DEFINED S_x`, read as S_x having records (G35, U10). For
#   S_DAM_COST (L202) also when DAM_COST has records: prep_ext.stc L40 then gives S_DAM_COST an empty
#   data statement, which defines it.
# - L215: `PARAMETER RTP_FFCS(R,ALLYEAR,P,CG,CG%SWD%)`: with the SOW index, without it under SENSIS.
#
# Index sets: J and JJ are the stages (1*999, initsys.mod L81-82); ALLSOW and WW the 96 SOW labels
# (initsys.mod L108, initmty.stc L22); SOW and W the SOWs of the tree (initsys.mod L109-110), built at
# L46; T and TT are MILESTONYR; LL and ALLYEAR the years; R is REG; S and TS are ALL_TS; BD is LO, FX,
# UP. A one-dimensional set with a lag as its index in a loop's control or on a left side
# (`JJ(J-1)`, `W(WW-1)`, `SOW(ALLSOW)`) binds both names: JJ is J-1 where that element exists and is in
# the set (G90). Leads and lags on J and ALLSOW follow their 1*n order; on T they move along the
# milestones (G38). `LL--ORD(LL)` is the last element of ALLYEAR, '0' (G31, checked there for LL);
# `T--ORD(T)` (L221) is read by the same rule as the last milestone year, without a check of its own:
# it only fills an index of UNCD7 that L222 drops.
#
# GAMS semantics used: comparisons treat EPS as 0 (G12); `$x` and a loop's condition hold for EPS (G3);
# `NOT x` is false for EPS (G25); `$=` assigns where the right side is nonzero or EPS, and an assignment
# of 0 removes the record (G24); a statement reads the values from before it (G11); a loop runs its
# statements in order, each reading what the one before left. G31 is one row that holds three of the
# facts used here: `IF(EPS, ...)` takes the true branch (L78), SMAX over nothing is -INF (L28-29, L32),
# and the circular lag above. `OPTION p < s` counts the members per projected tuple (G34, L22);
# `OPTION a <= b` matches the indexes from the left and `a < b` from the right (G26, G52: L139, L219),
# by their declared domains (G45, L271).
# Many right-side records written to one target: the last in GAMS order gives the value (G91 for the
# year flags of fillsow.stc L27 and L269 here; G92 for L181). `NOT a*b` is `NOT (a*b)` (ppmain.mod L1015, the
# same text, `ppmain_cum!`).

"""
    sensis_stc(tm) -> Bool

`\$IF %SENSIS%==YES` as stages.stc reads it (L16, L220): case-exact, and after maindrv.mod L36, which
sets SENSIS to 'NO' when %STAGES% is exactly YES (a STAGES or SPINES run, `stages_stc`). So it holds
only in a SENSIS run whose run file writes SENSIS as YES in upper case (`gif_equal`: one pair of quotes that
the value keeps does not matter, nor blanks or tabs around it; a blank or a tab inside the quotes does).

GAMS: maindrv.mod L33-36, stages.stc L16, L220, v4.9.8.
"""
sensis_stc(tm) = stages_stc(tm) != "YES" && gif_equal(gswitch(tm, "SENSIS", "%SENSIS%"), "YES")

"""
    stages_stc_writes() -> Vector{String}

The sets and parameters stages.stc and fillsow.stc assign and leave changed, for layer 1 against the
coef dump straight after `stages_stc!`. Left out:

- the scratch they clear again in every run: SUPERYR (L206), RTPW and RP_DCGG (L231), RVP (L236), RTCSW
  and RTCS_SFR (L271). RP_FFSGGM is in the list: L231 clears it, but under SENSIS YES with S_FLO_FUNC
  L220 jumps over L231 and it stays filled (L217-218).
- UNCD7, which they do leave changed (pp_lvlfc.mod L19 and L29 through L210; L221 under S_FLO_FUNC, 12
  records on demo12_stcmx): the coefficient files after stages.stc clear and fill it again
  (fillcost.gms L23 from coef_obj.mod), so the coef dump holds theirs and it cannot be compared
  here. It is compared by the check of the whole ppm -> coef segment. TS_ARRAY (pp_lvlfc.mod L33,
  when S_COM_TAX has rows to level) is in the list.
- the scratch scalars F, Z, CNT, MY_F, MY_FYEAR, LAST_VAL and FIRST_VAL, assigned again by the
  coefficient files.

GAMS: stages.stc L22-272, fillsow.stc L24-47, pp_lvlfc.mod L19-33, v4.9.8.
"""
stages_stc_writes() = ["SUC_L", "SW_SUBS", "SW_COPY", "SW_CHILD", "SOW", "SW_PHASE", "UC_TS_SUM", "UC_TS_EACH", "UC_T_SUM",
                       "SW_START", "SW_LAMBDA", "SW_PARM", "S_UCOBJ", "SW_TREE", "SW_TSTG", "SW_DESC", "SW_STAGE", "SW_SPROB",
                       "SW_CPMAP", "SW_REV", "SW_PROB", "SW_T", "SW_TSW", "SW_TPROB", "SW_MAP", "SW_UCT", "S_FLO_CUM",
                       "RPC_CUMFLO", "S_COM_PROJ", "S_COM_TAX", "S_NCAP_COST", "S_FLO_FUNC", "S_NCAP_AFS", "S_COM_FR",
                       "S_CAP_BND", "S_COM_CUM", "S_UC_RHST", "S_UC_RHSRT", "S_UC_RHSTS", "S_UC_RHSRTS", "S_DAM_COST",
                       "S_UC_RHS", "S_UC_RHSR", "RTP_FFCS", "RP_FFSGG", "RP_FFSGGM", "OBJ_SIC", "RTP_SAFS", "T0", "SW_T2W", "RCS_SSFR",
                       "TS_ARRAY"]

"""
    stages_stc!(tm) -> tm

stages.stc on the state of `tm` after ppm_ext (the ppm checkpoint), in a run with %STAGES% YES in any
case (`stages_on_stc`); a run without it is left as it is, for coefmain.mod L11 (`coef_cpt!`).

- L20-21: %VAR_UC% is YES from here on, or the run stops (`var_uc_stages!`).
- L22: SUC_L, the dynamic user constraints of the LHS type (`suc_l_stc!`).
- L26-173: the event tree (`sw_tree_stc!`): the children of each SOW per stage, the SOWs, the
  tradeoff set-up from S_UCOBJ, the stage of each period, the probabilities, the SOWs alive in each
  period (SW_T) and the SOW each one shares there (SW_TSW), SW_TPROB and SW_MAP.
- L177-178: SW_UCT (`sw_uct_stc!`).
- L181-187: the uncertain cumulative flow limits moved from BOH and EOH, RPC_CUMFLO, and SUPERYR.
- L189-206: each uncertain attribute copied down the tree (`fillsow_stc!`).
- L210-272: the commodity tax levelled to the commodity timeslices and given to the SOWs not alive
  in a period; RTP_FFCS from S_FLO_FUNC, OBJ_SIC from S_NCAP_COST, RTP_SAFS from S_NCAP_AFS, S_COM_FR
  and RCS_SSFR from S_COM_FR (`post_stc!`).

The scratch scalars F, Z, CNT, MY_F, MY_FYEAR, LAST_VAL and FIRST_VAL are stored as the last
statement that assigns each leaves them; the coefficient files assign all of them again.

GAMS: stages.stc L9-272, fillsow.stc L18-47, v4.9.8.
"""
function stages_stc!(tm)
    stages_on_stc(tm) || return tm
    d = tm.data
    foreach(l -> register_uel!(d, l), ("0", "1", "2", "", "OBJZ", "OBJ1", "RHS", "FX", "LO", "UP", "N", "ANNUAL", "WEEKLY", "DAYNITE"))
    var_uc_stages!(tm)                                   # L20-21: $SETGLOBAL VAR_UC YES, or the abort
    sc = Dict{String,GNum}(n => gv(gparam_opt(d, n, 0), ()) for n in ("F", "Z", "CNT", "MY_F", "MY_FYEAR", "LAST_VAL", "FIRST_VAL"))
    # $IF DEFINED S_x (L192-194, L202, L214, L238, L250), as the compile finds them: before any statement runs
    def = (ffunc=hasdata(tm, "S_FLO_FUNC", 7), afs=hasdata(tm, "S_NCAP_AFS", 6), comfr=hasdata(tm, "S_COM_FR", 6),
           dam=hasdata(tm, "S_DAM_COST", 6) || hasdata(tm, "DAM_COST", 4))
    suc_l_stc!(tm)                                       # L22
    tr = sw_tree_stc!(tm, sc)                            # L26-173
    sw_uct_stc!(tm, tr)                                  # L177-178
    tr = cumflo_stc!(tm, tr)                             # L181-187

    # --- L189-206: the uncertain attributes copied down the tree ------------------------------------
    fillsow(args...; kw...) = (sc["F"] = GNum(fillsow_stc!(tm, tr, args...; kw...)))
    # L189: $BATINCLUDE fillsow.stc COM_PROJ 'R,' C T NO
    fillsow("COM_PROJ", "R,", "C", "T", false)
    # L190: $BATINCLUDE fillsow.stc COM_TAX 'R,' 'C,S,COM_VAR,CUR' T YES 'SW_T(T,WW)' NO
    fillsow("COM_TAX", "R,", "C,S,COM_VAR,CUR", "T", true; period=:sw_t)
    # L191: $BATINCLUDE fillsow.stc NCAP_COST 'R,' P T NO
    fillsow("NCAP_COST", "R,", "P", "T", false)
    # L192: $IF DEFINED S_FLO_FUNC $BATINCLUDE fillsow.stc FLO_FUNC 'R,' 'P,CG,CG2' T NO
    def.ffunc && fillsow("FLO_FUNC", "R,", "P,CG,CG2", "T", false)
    # L193: $IF DEFINED S_NCAP_AFS $BATINCLUDE fillsow.stc NCAP_AFS 'R,' 'P,S' T NO
    def.afs && fillsow("NCAP_AFS", "R,", "P,S", "T", false)
    # L194: $IF DEFINED S_COM_FR $BATINCLUDE fillsow.stc COM_FR 'R,' 'C,S' T NO
    def.comfr && fillsow("COM_FR", "R,", "C,S", "T", false)
    # L195: $BATINCLUDE fillsow.stc CAP_BND 'R,' 'P,BD' T YES 'SW_T(T,WW)' NO
    fillsow("CAP_BND", "R,", "P,BD", "T", true; period=:sw_t)
    # L196: $BATINCLUDE fillsow.stc COM_CUM 'R,COM_VAR,ALLYEAR,' 'C,BD' LL YES 'SUPERYR(T,LL)' YES
    fillsow("COM_CUM", "R,COM_VAR,ALLYEAR,", "C,BD", "LL", true; period=:superyr, baseline=true)
    # L197: $BATINCLUDE fillsow.stc FLO_CUM 'R,P,C,ALLYEAR,' 'BD' LL YES 'SUPERYR(T,LL)' YES
    fillsow("FLO_CUM", "R,P,C,ALLYEAR,", "BD", "LL", true; period=:superyr, baseline=true)
    # L198: $BATINCLUDE fillsow.stc UC_RHST 'UC_N,' 'LIM' T YES 'SW_T(T,WW)' NO
    fillsow("UC_RHST", "UC_N,", "LIM", "T", true; period=:sw_t)
    # L199: $BATINCLUDE fillsow.stc UC_RHSRT 'R,UC_N,' 'LIM' T YES 'SW_T(T,WW)' NO
    fillsow("UC_RHSRT", "R,UC_N,", "LIM", "T", true; period=:sw_t)
    # L200: $BATINCLUDE fillsow.stc UC_RHSTS 'UC_N,' 'TS,LIM' T YES 'SW_T(T,WW)' NO
    fillsow("UC_RHSTS", "UC_N,", "TS,LIM", "T", true; period=:sw_t)
    # L201: $BATINCLUDE fillsow.stc UC_RHSRTS 'R,UC_N,' 'TS,LIM' T YES 'SW_T(T,WW)' NO
    fillsow("UC_RHSRTS", "R,UC_N,", "TS,LIM", "T", true; period=:sw_t)
    # L202: $IF DEFINED S_DAM_COST $BATINCLUDE fillsow.stc DAM_COST 'R,' 'COM,CUR' T YES 'SW_T(T,WW)' YES
    #   (S_DAM_COST is DEFINED with records of its own or, by prep_ext.stc L40, when DAM_COST has them)
    def.dam &&
        fillsow("DAM_COST", "R,", "COM,CUR", "T", true; period=:sw_t, baseline=true)
    # L204: $BATINCLUDE fillsow.stc UC_RHS 'UC_N,LIM' '' '' YES YES YES
    fillsow("UC_RHS", "UC_N,LIM", "", "", true; period=:yes, baseline=true)
    # L205: $BATINCLUDE fillsow.stc UC_RHSR 'R,UC_N,LIM' '' '' YES YES YES
    fillsow("UC_RHSR", "R,UC_N,LIM", "", "", true; period=:yes, baseline=true)
    # L206: OPTION CLEAR=SUPERYR
    gput!(tm, "SUPERYR", Set{NTuple{2,String}}())

    post_stc!(tm, tr, sc, def)                           # L210-272
    foreach(((n, x),) -> gput_scalar!(tm, n, x), sc)
    return tm
end

"""
    suc_l_stc!(tm) -> tm

stages.stc L22: SUC_L(ALL_R,UC_N) counts the periods of UC_T_SUCC per region and user constraint
(`OPTION SUC_L<UC_T_SUCC`, G34); for an active constraint (UC_ON) with a count it becomes 1 when the
constraint is not dynamic on the RHS side (UC_DYNDIR), and is removed when it is.

GAMS: stages.stc L22, v4.9.8.
"""
function suc_l_stc!(tm)
    suc = Dict{NTuple{2,String},Float64}()               # OPTION SUC_L<UC_T_SUCC: the projection replaces SUC_L
    foreach(k -> (suc[(k[1], k[2])] = get(suc, (k[1], k[2]), 0.0) + 1.0), gset_opt(tm.data, "UC_T_SUCC", 3).keys)
    dyndir = gset_opt(tm.data, "UC_DYNDIR", 3).members
    # SUC_L(UC_ON)$SUC_L(UC_ON)=(NOT UC_DYNDIR(UC_ON,'RHS'))
    for k in gset_opt(tm.data, "UC_ON", 2).keys
        haskey(suc, k) && gassign!(suc, k, (k[1], k[2], "RHS") in dyndir ? GZERO : GNum(1.0))
    end
    gput!(tm, "SUC_L", suc)
    return tm
end

"""
    sw_tree_stc!(tm, sc) -> NamedTuple

stages.stc L26-173: the event tree from SW_SUBS (the number of children of each SOW at each stage),
SW_START (the first year of each stage), SW_SPROB (the probability of each child under its parent)
and SW_PROB, with the tradeoff set-up from S_UCOBJ (L49-85). `sc` holds the scratch scalars. Returns
what fillsow.stc and the lines after it read: the SOWs, SW_T, SW_TSW, SW_TSTG, SW_MAP, the copy map
and the reverse tree.

- L26-29: stage 1 has one SOW; its number of children, when not given, is the highest SOW with a
  probability (SW_PROB, or stage 2's SW_SPROB or SW_SUBS).
- L32-36: a SOW of a later stage with no number of children takes the first SOW's of its stage, and
  is marked for copying (SW_COPY).
- L39-46: SW_CHILD numbers the children of each stage's SOWs in order; SOW holds every child.
- L49-85: SW_PHASE; OBJZ, and with S_UCOBJ the tradeoff: SW_START('1') 9999, SW_LAMBDA 0, SW_PHASE -9,
  OBJ1 taken out of the timeslice and period sums, the S_UCOBJ('OBJ1') flags, SW_PARM. Without
  S_UCOBJ, a fixed limit on OBJ1 by SOW is the minimax regret set-up (SW_LAMBDA -1). L79-80 are
  compiled only when %STAGES% is exactly YES; L85 only when it is not (SENSIS).
- L88-92: SW_TREE(J,WW,SOW), the last-stage SOWs below each SOW of stage J.
- L95-109: SW_START on the period years; SW_TSTG, the stages valid in each period.
- L112-118: SW_DESC and SW_STAGE (the SOW label that stands for each node of a stage).
- L121-135: probabilities copied or filled where missing, the copy map SW_CPMAP, and the
  probabilities scaled to sum to 1 under each parent.
- L138-148: the last stage added to SW_TREE; SW_REV; SW_PROB of each SOW, scaled to sum to 1.
- L151-171: SW_STAGE cumulated, SW_T, SW_TSW, SW_TPROB, the SOWs without probability removed, SW_MAP.

GAMS: stages.stc L26-173, v4.9.8.
"""
function sw_tree_stc!(tm, sc)
    d = tm.data
    exact = stages_stc(tm) == "YES"                      # $IF %STAGES%==YES (L79-80, L85)
    jax, wax = OrdAxis(tm, "J"), OrdAxis(tm, "ALLSOW")
    ordj(j) = jax.pos[j]
    ordw(w) = wax.pos[w]
    jset, wset = Set(jax.labels), Set(wax.labels)
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    tax, tset = OrdAxis(T), Set(T)
    yax = YearAxis(tm)
    yv(t) = t === nothing ? 0.0 : yax.yearval[t]         # YEARVAL of a lead past the end is 0
    reg = Set(k[1] for k in gset(tm, "REG").keys)
    all_ts = Set(k[1] for k in gset(tm, "ALL_TS").keys)
    ucn = Set(k[1] for k in gset(tm, "UC_N").keys)
    bd = Set(k[1] for k in gset(tm, "BD").keys)
    num(x) = Float64(x)
    F, Z, CNT, MY_F = num(sc["F"]), num(sc["Z"]), num(sc["CNT"]), num(sc["MY_F"])
    byjw(ks) = sort!(collect(ks); by=k -> (ordj(k[1]), ordw(k[2])))

    # --- L26-29: the first stage ---------------------------------------------------------------------
    subs = gvalues(tm, "SW_SUBS", 2)
    sprob = gvalues(tm, "SW_SPROB", 2)
    prob = gvalues(tm, "SW_PROB", 1)
    # L26: SW_SUBS('1',WW)$(ORD(WW) > 1) = 0
    filter!(((k, _),) -> !(k[1] == "1" && k[2] in wset && ordw(k[2]) > 1), subs)
    # L27-29: IF(SW_SUBS('1','1') EQ 0, IF(CARD(SW_SUBS)+CARD(SW_SPROB) EQ 0, SW_SUBS('1','1') = MAX(1,SMAX(WW$SW_PROB(WW),ORD(WW)));
    #   ELSE SW_SUBS('1','1') = MAX(1,SMAX(WW$(SW_SPROB('2',WW)+SW_SUBS('2',WW)),ORD(WW)))))
    #   (SMAX over nothing is -INF, G31; the `$` of a sum holds when a term is nonzero or EPS)
    if get(subs, ("1", "1"), 0.0) == 0.0
        if length(subs) + length(sprob) == 0
            subs[("1", "1")] = max(1.0, maximum((Float64(ordw(k[1])) for k in keys(prob) if k[1] in wset); init=-Inf))
        else
            subs[("1", "1")] = max(1.0, maximum((Float64(ordw(w)) for w in wax.labels if !iszero(gv(sprob, ("2", w)) + gv(subs, ("2", w)))); init=-Inf))
        end
    end

    # --- L31-36: the number of children copied from the first parent ----------------------------------
    # L32: LAST_VAL = SMAX((J,WW)$SW_SUBS(J,WW),ORD(J))
    LAST_VAL = maximum((Float64(ordj(k[1])) for k in keys(subs) if k[1] in jset && k[2] in wset); init=-Inf)
    last_i = Int(LAST_VAL)
    copyset = gmembers(tm, "SW_COPY", 2)
    # L33-36: LOOP(JJ(J-1)$(ORD(J) LE LAST_VAL), F = MAX(1,SW_SUBS(J,'1')); Z = SUM(WW$SW_SUBS(JJ,WW),SW_SUBS(JJ,WW));
    #   LOOP(WW$(ORD(WW) LE Z), IF(NOT SW_SUBS(J,WW), SW_COPY(J,WW)$(ORD(WW) > 1) = YES; SW_SUBS(J,WW) = F;)))
    for i in 2:min(last_i, length(jax.labels))
        j, jj = jax.labels[i], jax.labels[i-1]
        F = max(1.0, get(subs, (j, "1"), 0.0))
        Z = sum((get(subs, (jj, w), 0.0) for w in wax.labels); init=0.0)
        for w in wax.labels
            ordw(w) <= Z || continue
            if !haskey(subs, (j, w))                     # NOT SW_SUBS(J,WW): an EPS record is data (G25)
                ordw(w) > 1 && push!(copyset, (j, w))
                subs[(j, w)] = F
            end
        end
    end
    gput!(tm, "SW_SUBS", subs)
    gput!(tm, "SW_COPY", copyset)

    # --- L38-46: the children, the SOWs --------------------------------------------------------------
    child = gmembers(tm, "SW_CHILD", 3)
    # L39-43: LOOP((J,ALLSOW)$SW_SUBS(J,ALLSOW), IF(ORD(ALLSOW) EQ 1, F = 0); Z = SW_SUBS(J,ALLSOW)+F;
    #   SW_CHILD(J,ALLSOW,WW)$((ORD(WW) LE Z)*(ORD(WW) > F)) = YES; F = Z;)
    for (j, a) in byjw(k for k in keys(subs) if k[1] in jset && k[2] in wset)
        ordw(a) == 1 && (F = 0.0)
        Z = subs[(j, a)] + F
        foreach(w -> (F < ordw(w) <= Z) && push!(child, (j, a, w)), wax.labels)
        F = Z
    end
    gput!(tm, "SW_CHILD", child)
    # L46: LOOP(SW_CHILD(J,ALLSOW,WW), SOW(WW) = YES)
    sowset = Set{String}(k[1] for k in gmembers(tm, "SOW", 1))
    foreach(k -> (k[1] in jset && k[2] in wset && k[3] in wset) && push!(sowset, k[3]), child)
    sow = [w for w in wax.labels if w in sowset]
    gput!(tm, "SOW", Set{Tuple{String}}((w,) for w in sow))
    kids = Dict{NTuple{2,String},Vector{String}}()      # (J,parent) => its children in SOW order
    for (j, a, w) in sort!(collect(child); by=k -> (ordj(k[1]), ordw(k[2]), ordw(k[3])))
        pushat!(kids, (j, a), w)
    end

    # --- L49-85: the tradeoff set-up -----------------------------------------------------------------
    start = gvalues(tm, "SW_START", 1)
    ucobj = gvalues(tm, "S_UCOBJ", 2)
    s_uc_rhs = gparam_opt(d, "S_UC_RHS", 4).values
    sw_parm = gv(gparam_opt(d, "SW_PARM", 0), ())
    sw_lambda = gv(gparam_opt(d, "SW_LAMBDA", 0), ())
    FIRST_VAL = sc["FIRST_VAL"]
    # L49: SW_PHASE = 0
    sw_phase = GZERO
    ts_sum, ts_each, t_sum = gmembers(tm, "UC_TS_SUM", 3), gmembers(tm, "UC_TS_EACH", 3), gmembers(tm, "UC_T_SUM", 3)
    off!(s, u, third) = filter!(k -> !(k[1] in reg && k[2] == u && k[3] in third), s)
    # L51-52: UC_TS_SUM(R,'OBJZ',S) = NO; UC_TS_EACH(R,'OBJZ',S) = NO
    off!(ts_sum, "OBJZ", all_ts)
    off!(ts_each, "OBJZ", all_ts)
    # L53: IF(SUM((UC_N,SOW)$S_UCOBJ(UC_N,SOW),1),
    if any(k -> k[1] in ucn && k[2] in sowset, keys(ucobj))
        # L54-56: SW_START('1') = 9999; SW_LAMBDA = 0; SW_PHASE = -9
        start[("1",)] = 9999.0
        sw_lambda = GZERO
        sw_phase = GNum(-9.0)
        # L58-60: UC_TS_SUM(R,'OBJ1',S) = NO; UC_TS_EACH(R,'OBJ1',S) = NO; UC_T_SUM(R,'OBJ1',T) = NO
        off!(ts_sum, "OBJ1", all_ts)
        off!(ts_each, "OBJ1", all_ts)
        off!(t_sum, "OBJ1", tset)
        # L62-68: CNT = SW_PARM; CNT$(NOT CNT) = SUM((UC_N,BD,J,W)$S_UC_RHS(UC_N,BD,J,W),1); the same for S_UC_RHSR
        #   (R,UC_N,BD,J,W), S_UC_RHST (UC_N,T,BD,J,W), S_UC_RHSRT (R,UC_N,T,BD,J,W), S_UC_RHSTS (UC_N,T,S,BD,J,W)
        #   and S_UC_RHSRTS (R,UC_N,T,S,BD,J,W)
        cnt = sw_parm
        card(n, N, ok) = GNum(count(k -> ok(k) && k[N-1] in jset && k[N] in sowset, keys(gparam_opt(d, n, N).values)))
        iszero(cnt) && (cnt = card("S_UC_RHS", 4, k -> k[1] in ucn && k[2] in bd))
        iszero(cnt) && (cnt = card("S_UC_RHSR", 5, k -> k[1] in reg && k[2] in ucn && k[3] in bd))
        iszero(cnt) && (cnt = card("S_UC_RHST", 5, k -> k[1] in ucn && k[2] in tset && k[3] in bd))
        iszero(cnt) && (cnt = card("S_UC_RHSRT", 6, k -> k[1] in reg && k[2] in ucn && k[3] in tset && k[4] in bd))
        iszero(cnt) && (cnt = card("S_UC_RHSTS", 6, k -> k[1] in ucn && k[2] in tset && k[3] in all_ts && k[4] in bd))
        iszero(cnt) && (cnt = card("S_UC_RHSRTS", 7, k -> k[1] in reg && k[2] in ucn && k[3] in tset && k[4] in all_ts && k[5] in bd))
        CNT = num(cnt)
        # L70: FIRST_VAL = S_UCOBJ('OBJ1','1')
        FIRST_VAL = gv(ucobj, ("OBJ1", "1"))
        # L71: S_UCOBJ('OBJ1',SOW) = 1+1$(S_UCOBJ('OBJ1',SOW) GE 0)
        foreach(w -> (ucobj[("OBJ1", w)] = get(ucobj, ("OBJ1", w), 0.0) >= 0 ? 2.0 : 1.0), sow)
        # L73-76: LOOP((SOW(WW),W(WW-1)), IF(SUM(UC_N$S_UCOBJ(UC_N,SOW),1) EQ 1, S_UCOBJ(UC_N,SOW) $= S_UCOBJ(UC_N,W);
        #   S_UCOBJ('OBJ1',SOW) = 4+2$CNT;))      (SOW is WW and W is WW-1, G90)
        for w in sow
            p = lead(wax, w, -1)
            (p !== nothing && p in sowset) || continue
            count(u -> haskey(ucobj, (u, w)), ucn) == 1 || continue
            foreach(u -> haskey(ucobj, (u, p)) && (ucobj[(u, w)] = ucobj[(u, p)]), collect(ucn))
            ucobj[("OBJ1", w)] = iszero(cnt) ? 4.0 : 6.0
        end
        # L78-81: IF(FIRST_VAL,
        #   [%STAGES%==YES:] IF((FIRST_VAL EQ 0)$(NOT SW_PARM), SW_PARM = 1;
        #   [%STAGES%==YES:] ELSE S_UCOBJ('OBJ1',SOW)=S_UCOBJ('OBJ1',SOW)-ABS(S_UCOBJ('OBJ1',SOW)-4); SW_PARM = -1);
        #   ELSE SW_PARM = 0);
        if !iszero(FIRST_VAL)                            # EPS takes the true branch (G31)
            if exact
                if FIRST_VAL.v == 0 && iszero(sw_parm)
                    sw_parm = GNum(1.0)
                else
                    foreach(w -> (x = get(ucobj, ("OBJ1", w), 0.0); gassign!(ucobj, ("OBJ1", w), GNum(x - abs(x - 4)))), sow)
                    sw_parm = GNum(-1.0)
                end
            end
        else
            sw_parm = GZERO
        end
        # L81: S_UCOBJ('OBJ1',SOW(WW))$(ORD(WW) EQ CARD(SOW)) = MAX(0,S_UCOBJ('OBJ1',WW))
        for w in sow
            ordw(w) == length(sow) && gassign!(ucobj, ("OBJ1", w), gmax(GZERO, gv(ucobj, ("OBJ1", w))))
        end
    # L83: ELSEIF SUM((J,SOW)$S_UC_RHS('OBJ1','FX',J,SOW),1), UC_T_SUM(R,'OBJ1',T) = NO; SW_LAMBDA = -1
    elseif any(k -> k[1] == "OBJ1" && k[2] == "FX" && k[3] in jset && k[4] in sowset, keys(s_uc_rhs))
        off!(t_sum, "OBJ1", tset)
        sw_lambda = GNum(-1.0)
    end
    # L85: $IF NOT %STAGES%==YES SW_START('1') = 9999; SW_LAMBDA = 0; SW_PARM = 0
    if !exact
        start[("1",)] = 9999.0
        sw_lambda = GZERO
        sw_parm = GZERO
    end
    gput!(tm, "UC_TS_SUM", ts_sum)
    gput!(tm, "UC_TS_EACH", ts_each)
    gput!(tm, "UC_T_SUM", t_sum)
    gput!(tm, "S_UCOBJ", ucobj)
    gput_scalar!(tm, "SW_PHASE", sw_phase)
    gput_scalar!(tm, "SW_LAMBDA", sw_lambda)
    gput_scalar!(tm, "SW_PARM", sw_parm)

    # --- L87-92: the spanning tree -------------------------------------------------------------------
    tree = gmembers(tm, "SW_TREE", 3)
    # FOR(Z = LAST_VAL-1 DOWNTO 0, LOOP((SAMEAS(J-Z,'1'),JJ(J+1)),
    #   IF(Z=LAST_VAL-1, SW_TREE(J,ALLSOW,SOW)$SW_CHILD(J,ALLSOW,SOW) = YES;
    #   ELSE LOOP(SW_CHILD(J,ALLSOW,WW),SW_TREE(J,ALLSOW,SOW)$SW_TREE(JJ,WW,SOW) = YES;));))
    #   (J is the stage Z+1 and JJ the next one)
    below = Dict{NTuple{2,String},Vector{String}}()     # (J,WW) => the SOWs of SW_TREE(J,WW,SOW)
    foreach(k -> pushat!(below, (k[1], k[2]), k[3]), tree)
    for i in last_i:-1:1
        (i <= length(jax.labels) - 1) || continue        # JJ(J+1) must exist
        j, jj = jax.labels[i], jax.labels[i+1]
        for ((j2, a), ws) in collect(kids)
            j2 == j || continue
            for w in ws
                for s in (i == last_i ? (w in sowset ? [w] : String[]) : copy(get(below, (jj, w), String[])))
                    s in sowset || continue
                    (j, a, s) in tree || (push!(tree, (j, a, s)); pushat!(below, (j, a), s))
                end
            end
        end
    end

    # --- L94-109: the stages on the period years -----------------------------------------------------
    # L95: MY_FYEAR = SW_START('1'); Z = 0; SW_START('1') = 0
    MY_FYEAR = get(start, ("1",), 0.0)
    Z = 0.0
    delete!(start, ("1",))
    # L96: SW_START(J)$(ORD(J) > LAST_VAL+1) = 0
    filter!(((k, _),) -> !(k[1] in jset && ordj(k[1]) > LAST_VAL + 1), start)
    # L97-104: LOOP(MIYR_1(TT), F = -1; LOOP(J$(ORD(J) LE LAST_VAL+1), MY_F = SW_START(J);
    #   IF(NOT MY_F, F = F+1; Z = MAX(Z+1,YEARVAL(TT+F)); SW_START(J) = Z;
    #   ELSEIF MY_F > Z, Z = MY_F; F = MAX(1,F,SUM(T$(YEARVAL(T) < MY_F),1)); SW_START(J) = MAX(YEARVAL(TT+(F-1))+1,Z);
    #   ELSE SW_START(J) = SW_START(J-1));))
    for (tt,) in gset(tm, "MIYR_1").keys
        tt in tset || continue
        F = -1.0
        for i in 1:min(last_i + 1, length(jax.labels))
            j = jax.labels[i]
            myf = gv(start, (j,))
            MY_F = myf.v
            if iszero(myf)                               # NOT MY_F: false for EPS (G25)
                F += 1
                Z = max(Z + 1, yv(lead(tax, tt, glead(F))))
                gassign!(start, (j,), GNum(Z))
            elseif MY_F > Z
                Z = MY_F
                F = max(1.0, F, Float64(count(t -> yv(t) < MY_F, T)))
                gassign!(start, (j,), GNum(max(yv(lead(tax, tt, glead(F - 1))) + 1, Z)))
            else
                gassign!(start, (j,), i == 1 ? GZERO : gv(start, (jax.labels[i-1],)))
            end
        end
    end
    # L107: LOOP(J$SW_START(J), SW_TSTG(T,J)$(SW_START(J) LE YEARVAL(T)) = YES)
    tstg = gmembers(tm, "SW_TSTG", 2)
    for j in jax.labels
        haskey(start, (j,)) || continue
        foreach(t -> start[(j,)] <= yv(t) && push!(tstg, (t, j)), T)
    end
    gput!(tm, "SW_TSTG", tstg)
    # L109: IF(MY_FYEAR GE SW_START('2'), SW_START(J)$((SW_START(J) LE MY_FYEAR)$SW_START(J)) = MIYR_V1)
    if MY_FYEAR >= get(start, ("2",), 0.0)
        v1 = gv(gparam_opt(d, "MIYR_V1", 0), ())
        for j in jax.labels
            (haskey(start, (j,)) && start[(j,)] <= MY_FYEAR) && gassign!(start, (j,), v1)
        end
    end
    gput!(tm, "SW_START", start)

    # --- L111-118: SW_DESC, SW_STAGE -------------------------------------------------------------------
    # L112: SW_DESC(J,WW) = SUM(SW_TREE(J,WW,SOW),1)
    desc = filter(((k, _),) -> !(k[1] in jset && k[2] in wset), gvalues(tm, "SW_DESC", 2))
    for (j, a, s) in tree
        (j in jset && a in wset && s in sowset) && (desc[(j, a)] = get(desc, (j, a), 0.0) + 1.0)
    end
    gput!(tm, "SW_DESC", desc)
    # L113-118: LOOP(SAMEAS(WW,'1'), F = 0; LOOP((J,SOW)$SW_SUBS(J,SOW), IF(ORD(J) NE F, Z = 0; F = ORD(J));
    #   SW_STAGE(J,WW+Z) = YES; Z = Z + SW_DESC(J,SOW);))
    stage = gmembers(tm, "SW_STAGE", 2)
    F = 0.0
    for (j, s) in byjw(k for k in keys(subs) if k[1] in jset && k[2] in sowset)
        ordj(j) != F && (Z = 0.0; F = Float64(ordj(j)))
        w = lead(wax, "1", glead(Z))
        w === nothing || push!(stage, (j, w))
        Z += get(desc, (j, s), 0.0)
    end

    # --- L120-135: the probabilities under each parent, the copy map -----------------------------------
    # L121-126: LOOP((JJ(J-1),ALLSOW)$SW_SUBS(JJ,ALLSOW), Z=0; MY_F=0;
    #   IF(ORD(ALLSOW) EQ 1, F=0; ELSE F=F+CNT); CNT=SW_SUBS(JJ,ALLSOW);
    #   LOOP(SW_CHILD(JJ,ALLSOW,WW)$SW_SPROB(J,WW), Z=Z+SW_SPROB(J,WW); MY_F=MY_F+1);
    #   IF(SW_COPY(JJ,ALLSOW)$(NOT MY_F), SW_SPROB(J,WW)$SW_CHILD(JJ,ALLSOW,WW) = SW_SPROB(J,WW-F);
    #   ELSE SW_SPROB(J,WW)$((NOT SW_SPROB(J,WW))*SW_CHILD(JJ,ALLSOW,WW)) = MAX(0,1-Z)/(CNT-MY_F));)
    for (jj, a) in byjw(k for k in keys(subs) if k[1] in jset && k[2] in wset)
        j = lead(jax, jj, 1)
        j === nothing && continue
        Z, MY_F = 0.0, 0.0
        F = ordw(a) == 1 ? 0.0 : F + CNT
        CNT = subs[(jj, a)]
        ks = get(kids, (jj, a), String[])
        for w in ks
            haskey(sprob, (j, w)) && (Z += sprob[(j, w)]; MY_F += 1)
        end
        if (jj, a) in copyset && MY_F == 0
            new = [(w, (p = lead(wax, w, -glead(F)); p === nothing ? GZERO : gv(sprob, (j, p)))) for w in ks]
            foreach(((w, x),) -> gassign!(sprob, (j, w), x), new)
        else
            for w in ks
                haskey(sprob, (j, w)) && continue        # NOT SW_SPROB(J,WW): false for EPS (G25)
                CNT - MY_F == 0 && throw(DomainError((jj, a), "stages.stc L125: division by zero (GAMS: an execution error): SW_SUBS($jj,$a) = $CNT children, $MY_F of them with a probability"))
                gassign!(sprob, (j, w), GNum(max(0.0, 1 - Z) / (CNT - MY_F)))
            end
        end
    end
    # L128: LOOP(SW_COPY(JJ(J-1),W), F=0; LOOP(SW_CHILD(JJ,W,WW), IF(F=0,F=ORD(WW)-1); SW_CPMAP(J,WW,WW-F)=YES))
    cpmap = gmembers(tm, "SW_CPMAP", 3)
    for (jj, a) in byjw(k for k in copyset if k[1] in jset && k[2] in sowset)
        j = lead(jax, jj, 1)
        j === nothing && continue
        F = 0.0
        for w in get(kids, (jj, a), String[])
            F == 0 && (F = Float64(ordw(w) - 1))
            p = lead(wax, w, -glead(F))
            p === nothing || push!(cpmap, (j, w, p))
        end
    end
    gput!(tm, "SW_CPMAP", cpmap)
    # L131: SW_SPROB('1','1') = 1
    sprob[("1", "1")] = 1.0
    # L132-135: LOOP((J,WW)$SW_SUBS(J,WW), Z = SUM(SOW$SW_CHILD(J,WW,SOW),SW_SPROB(J+1,SOW));
    #   IF(Z NE 1,SW_SPROB(J+1,SOW)$SW_CHILD(J,WW,SOW) = SW_SPROB(J+1,SOW)/Z;);)
    for (j, a) in byjw(k for k in keys(subs) if k[1] in jset && k[2] in wset)
        j1 = lead(jax, j, 1)
        ks = [w for w in get(kids, (j, a), String[]) if w in sowset]
        Z = j1 === nothing ? 0.0 : sum((get(sprob, (j1, w), 0.0) for w in ks); init=0.0)
        (Z != 1 && j1 !== nothing) || continue
        for w in ks
            Z == 0 && throw(DomainError((j, a), "stages.stc L134: division by zero (GAMS: an execution error): the children of SOW $a at stage $j have no probability"))
            haskey(sprob, (j1, w)) && gassign!(sprob, (j1, w), gv(sprob, (j1, w)) / GNum(Z))
        end
    end
    gput!(tm, "SW_SPROB", sprob)

    # --- L137-148: the last stage, the reverse tree, the probability of each SOW ------------------------
    # L138: LOOP(SAMEAS(J-LAST_VAL,'1'), SW_TREE(J,SOW,SOW) = YES)
    jlast = lead(jax, "1", last_i)
    jlast === nothing || foreach(s -> push!(tree, (jlast, s, s)), sow)
    gput!(tm, "SW_TREE", tree)
    # L139: OPTION SW_REV < SW_TREE    (SW_REV(WW,J,WW) from SW_TREE(J,WW,WW): the first WW is the tree's last, G52)
    rev = Set{NTuple{3,String}}((s, j, a) for (j, a, s) in tree)
    gput!(tm, "SW_REV", rev)
    # L141: SW_PROB(SOW)$(NOT SW_PROB(SOW)) = PROD(SW_TREE(JJ,ALLSOW,SOW),SW_SPROB(JJ,ALLSOW))
    anc = Dict{String,Vector{NTuple{2,String}}}()        # SOW => its (JJ,ALLSOW) of SW_TREE, in GAMS order
    for (j, a, s) in sort!([k for k in tree if k[1] in jset && k[2] in wset]; by=k -> (ordj(k[1]), ordw(k[2])))
        pushat!(anc, s, (j, a))
    end
    for s in sow
        haskey(prob, (s,)) && continue
        gassign!(prob, (s,), prod((gv(sprob, k) for k in get(anc, s, NTuple{2,String}[])); init=GNum(1.0)))
    end
    # L145: SW_PROB(ALLSOW)$(SW_PROB(ALLSOW) LE 0) = 0
    filter!(((k, x),) -> !(k[1] in wset && x <= 0), prob)
    # L146-148: Z = SUM(ALLSOW,SW_PROB(ALLSOW)); IF(Z EQ 0, Z = 1; SW_PROB('1') = Z); SW_PROB(SOW) = SW_PROB(SOW)/Z
    Z = sum((get(prob, (w,), 0.0) for w in wax.labels); init=0.0)
    Z == 0 && (Z = 1.0; prob[("1",)] = Z)
    foreach(s -> haskey(prob, (s,)) && (prob[(s,)] = prob[(s,)] / Z), sow)
    gput!(tm, "SW_PROB", prob)

    # --- L150-171: the SOWs of each period -------------------------------------------------------------
    # L151: LOOP(SAMEAS(J,'1'), SW_STAGE(J+LAST_VAL,SOW) = YES)
    jlast === nothing || foreach(s -> push!(stage, (jlast, s)), sow)
    # L152: LOOP(J$(ORD(J) LE LAST_VAL), SW_STAGE(J+1,SOW)$SW_STAGE(J,SOW) = YES)
    for i in 1:min(last_i, length(jax.labels) - 1)
        foreach(s -> (jax.labels[i], s) in stage && push!(stage, (jax.labels[i+1], s)), sow)
    end
    gput!(tm, "SW_STAGE", stage)
    # L155: LOOP(SW_STAGE(J,SOW), SW_T(T,SOW)$(SW_START(J) LE YEARVAL(T)) = YES)
    sw_t = gmembers(tm, "SW_T", 2)
    for (j, s) in stage
        (j in jset && s in sowset) || continue
        foreach(t -> get(start, (j,), 0.0) <= yv(t) && push!(sw_t, (t, s)), T)
    end
    # L158-163: LOOP(T, F = 0; LOOP(SW_T(T,WW), Z = ORD(WW);
    #     SW_TSW(SOW(ALLSOW),T,WW+(F-Z))$((ORD(ALLSOW) GE F)*(ORD(ALLSOW) < Z)) = YES; F = Z;);
    #   SW_TSW(SOW(ALLSOW),T,WW)$((ORD(WW) EQ F)*(ORD(ALLSOW) GE F)) = YES;)
    tsw = gmembers(tm, "SW_TSW", 3)
    for t in T
        F = 0.0
        for w in wax.labels
            (t, w) in sw_t || continue
            Z = Float64(ordw(w))
            p = lead(wax, w, glead(F - Z))
            p === nothing || foreach(a -> (F <= ordw(a) < Z) && push!(tsw, (a, t, p)), sow)
            F = Z
        end
        1 <= F <= length(wax.labels) && foreach(a -> ordw(a) >= F && push!(tsw, (a, t, wax.labels[Int(F)])), sow)
    end
    # L166: SW_TPROB(T,W) = SUM(SW_TSW(SOW,T,W),SW_PROB(SOW))
    tprob = filter(((k, _),) -> !(k[1] in tset && k[2] in sowset), gvalues(tm, "SW_TPROB", 2))
    for a in sow, t in T, w in sow                       # the sum in SOW order
        (a, t, w) in tsw && haskey(prob, (a,)) && (tprob[(t, w)] = get(tprob, (t, w), 0.0) + prob[(a,)])
    end
    filter!(((_, x),) -> x != 0, tprob)
    gput!(tm, "SW_TPROB", tprob)
    # L167: SW_T(T,ALLSOW)$(SW_TPROB(T,ALLSOW) EQ 0) = NO
    filter!(k -> !(k[1] in tset && k[2] in wset && get(tprob, k, 0.0) == 0), sw_t)
    gput!(tm, "SW_T", sw_t)
    # L168: SW_TSW(SOW,T,WW)$(NOT SW_T(T,WW)) = NO
    filter!(k -> !(k[1] in sowset && k[2] in tset && k[3] in wset && !((k[2], k[3]) in sw_t)), tsw)
    gput!(tm, "SW_TSW", tsw)
    # L171: SW_MAP(SW_T(T,WW),J,SOW)$(SW_TSTG(T,J)*SW_TREE(J,SOW,WW)) = YES
    sw_map = gmembers(tm, "SW_MAP", 4)
    for (j, s, w) in tree
        (j in jset && s in sowset && w in wset) || continue
        foreach(t -> ((t, w) in sw_t && (t, j) in tstg) && push!(sw_map, (t, w, j, s)), T)
    end
    gput!(tm, "SW_MAP", sw_map)

    sc["F"], sc["Z"], sc["CNT"], sc["MY_F"] = GNum(F), GNum(Z), GNum(CNT), GNum(MY_F)
    sc["MY_FYEAR"], sc["LAST_VAL"], sc["FIRST_VAL"] = GNum(MY_FYEAR), GNum(LAST_VAL), FIRST_VAL

    # what fillsow.stc and stages.stc L177-272 read
    cp_to = Dict{NTuple{2,String},Vector{String}}()      # (J,SOW) => the WW of SW_CPMAP(J,WW,SOW)
    foreach(k -> (k[1] in jset && k[2] in wset && k[3] in sowset) && pushat!(cp_to, (k[1], k[3]), k[2]), cpmap)
    rev_to = Dict{NTuple{2,String},Vector{String}}()     # (J,SOW) => the WW of SW_REV(WW,J,SOW)
    foreach(k -> (k[1] in wset && k[2] in jset && k[3] in sowset) && pushat!(rev_to, (k[2], k[3]), k[1]), rev)
    map_of = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()    # (T,W) => the (J,WW) of SW_MAP(T,W,J,WW), in GAMS order
    map_to = Dict{NTuple{3,String},Vector{String}}()     # (T,J,WW) => the W of SW_MAP(T,W,J,WW)
    for (t, w, j, s) in sort!([k for k in sw_map if k[1] in tset && k[2] in wset && k[3] in jset && k[4] in wset];
                              by=k -> (ordw(k[2]), ordj(k[3]), ordw(k[4])))
        pushat!(map_of, (t, w), (j, s))
        pushat!(map_to, (t, j, s), w)
    end
    return (; T, tset, tax, jax, wax, jset, wset, sow, sowset, yax, year0=last(yax.years), allyear=Set(yax.years),
            yearpos=yax.pos, sw_t, sw_tsw=tsw, sw_tstg=tstg, sw_map, map_of, map_to, cp_to, rev_to,
            jstart=[j for j in jax.labels if haskey(start, (j,))],
            tstg_order=[(t, j) for t in T for j in jax.labels if (t, j) in tstg], superyr=Set{NTuple{2,String}}())
end

"""
    sw_uct_stc!(tm, tr) -> tm

stages.stc L177-178: SW_UCT(UC_N,T,SOW), the periods and SOWs of the dynamic user constraints: for a
constraint that is dynamic on the RHS side (UC_DYNDIR), every period of UC_T_SUCC and SOW alive in
it; for the others, those whose next period has the SOW alive too.

GAMS: stages.stc L177-178, v4.9.8.
"""
function sw_uct_stc!(tm, tr)
    succ = gset_opt(tm.data, "UC_T_SUCC", 3).members
    dyndir = gset_opt(tm.data, "UC_DYNDIR", 3).members
    ucn = [k[1] for k in gset(tm, "UC_N").keys]
    uct = gmembers(tm, "SW_UCT", 3)
    # LOOP(R, SW_UCT(UC_N,SW_T(T,SOW))$(UC_T_SUCC(R,UC_N,T)$UC_DYNDIR(R,UC_N,'RHS')) = YES;
    #   LOOP(SW_T(T+1,SOW),SW_UCT(UC_N,T,SOW)$(UC_T_SUCC(R,UC_N,T)*(NOT UC_DYNDIR(R,UC_N,'RHS'))) = YES;))
    for (r,) in gset(tm, "REG").keys, t in tr.T, s in tr.sow, u in ucn
        (r, u, t) in succ || continue
        if (r, u, "RHS") in dyndir
            (t, s) in tr.sw_t && push!(uct, (u, t, s))
        else
            t1 = lead(tr.tax, t, 1)
            (t1 !== nothing && (t1, s) in tr.sw_t) && push!(uct, (u, t, s))
        end
    end
    gput!(tm, "SW_UCT", uct)
    return tm
end

"""
    cumflo_stc!(tm, tr) -> tr

stages.stc L181-187: the uncertain cumulative flow limits S_FLO_CUM moved from the BOH and EOH labels
to the first and last years (as ppmain.mod L1014-1015 does for FLO_CUM, `ppmain_cum!`; where two
records land on one target the later one in the order of BOHYEAR, then EOHYEAR, gives the value, G92),
those left at a label removed, and RPC_CUMFLO marked; then SUPERYR(T,LL), the years of each period with the years
after the last period (MIYR_VL) added to the last one, which fillsow.stc reads for the cumulative
limits and L206 clears. Returns `tr` with SUPERYR.

GAMS: stages.stc L181-187, v4.9.8.
"""
function cumflo_stc!(tm, tr)
    member(s) = Set(k[1] for k in gset(tm, s).keys)
    reg, prc, com, bd = member("REG"), member("PRC"), member("COM"), member("BD")
    bohs, eohs = [k[1] for k in gset(tm, "BOHYEAR").keys], [k[1] for k in gset(tm, "EOHYEAR").keys]
    bohset, eohset = Set(bohs), Set(eohs)
    beoh = gvalues(tm, "BEOH", 1)
    bax, eax = OrdAxis(bohs), OrdAxis(eohs)
    sb(y) = lead(bax, y, glead(Float64(gv(beoh, (y,)))))
    se(y) = lead(eax, y, glead(Float64(gv(beoh, (y,)))))
    x = gvalues(tm, "S_FLO_CUM", 8)
    ok(k) = k[1] in reg && k[2] in prc && k[3] in com && k[4] in bohset && k[5] in eohset && k[6] in bd &&
            k[7] in tr.jset && k[8] in tr.sowset
    # L181: S_FLO_CUM(R,P,C,BOHYEAR+BEOH(BOHYEAR),EOHYEAR+BEOH(EOHYEAR),BD,J,SOW) $= S_FLO_CUM(R,P,C,BOHYEAR,EOHYEAR,BD,J,SOW)
    #   Two records can land on one target (a limit at BOH and one at the first year): the records of the right side
    #   are taken in GAMS order, the position in BOHYEAR and then in EOHYEAR (BOH is the first start, EOH the last
    #   end), and the last one gives the target its value (G92). The values are those from before the statement (G11).
    put = Tuple{Int,Int,NTuple{8,String},Float64}[]
    for (k, v) in x
        ok(k) || continue
        b, e = sb(k[4]), se(k[5])
        (b === nothing || e === nothing) || push!(put, (bax.pos[k[4]], eax.pos[k[5]], (k[1], k[2], k[3], b, e, k[6], k[7], k[8]), v))
    end
    sort!(put; by=q -> (q[1], q[2]))
    foreach(q -> (x[q[3]] = q[4]), put)
    # L182: S_FLO_CUM(R,P,C,BOHYEAR,EOHYEAR,BD,J,SOW)$(NOT LL(BOHYEAR)*LL(EOHYEAR)) = 0
    filter!(((k, _),) -> !(ok(k) && !(k[4] in tr.allyear && k[5] in tr.allyear)), x)
    gput!(tm, "S_FLO_CUM", x)
    # L183: RPC_CUMFLO(RP(R,P),C,ALLYEAR,LL) $= SUM((BD,J,SOW)$S_FLO_CUM(R,P,C,ALLYEAR,LL,BD,J,SOW),YES)
    rp = gset(tm, "RP").members
    cumflo = gmembers(tm, "RPC_CUMFLO", 5)
    for k in keys(x)
        ((k[1], k[2]) in rp && k[3] in com && k[4] in tr.allyear && k[5] in tr.allyear && k[6] in bd && k[7] in tr.jset &&
         k[8] in tr.sowset) && push!(cumflo, k[1:5])
    end
    gput!(tm, "RPC_CUMFLO", cumflo)
    # L186: SUPERYR(PERIODYR(T,LL)) = YES
    superyr = gmembers(tm, "SUPERYR", 2)
    foreach(k -> (k[1] in tr.tset && k[2] in tr.allyear) && push!(superyr, k), gset(tm, "PERIODYR").keys)
    # L187: LOOP(MIYR_1(T),SUPERYR(T--1,LL)$(YEARVAL(LL) > MIYR_VL) = YES)   (T--1 of the first period: the last one)
    vl = Float64(gv(gparam_opt(tm.data, "MIYR_VL", 0), ()))
    for (t,) in gset(tm, "MIYR_1").keys
        t in tr.tset || continue
        tl = circlead(tr.tax, t, -1)
        foreach(y -> tr.yax.yearval[y] > vl && push!(superyr, (tl, y)), tr.yax.years)
    end
    return merge(tr, (; superyr))
end

"""
    ground8_stc(x)

GAMS's `ROUND(x,8)`: to 8 decimals, halves taken away from zero (read, not run on a tie: U25).

GAMS: stages.stc L246, v4.9.8.
"""
ground8_stc(x::Float64) = round(x * 1e8, RoundNearestTiesAway) / 1e8

"""
    post_stc!(tm, tr, sc, def) -> tm

stages.stc L210-272, after the attributes are on the tree:

- L210-211: S_COM_TAX at stage 1 levelled to the commodity timeslices (pp_lvlfc.mod, `pp_lvlfc!`),
  then given to the SOWs that are not alive in a period, from the SOW they share there (SW_TSW).
- L214-232 (S_FLO_FUNC with records): RP_FFSGG, the groups of the uncertain transformations with
  the activity side moved to the primary group; RTP_FFCS(R,T,P,CG,CG,SOW), the product of the
  multipliers along the SOW's path less 1; the factors of reduced flows moved to the flow that
  stands for them (RPCG_PTRAN, RP_DCGG). Under `sensis_stc` only RTP_FFCS cleared (no SOW index),
  RP_FFSGG and TRACKP (L220).
- L234-236: OBJ_SIC(R,T,P,SOW) from S_NCAP_COST, the same product less 1; S_NCAP_COST cleared.
- L238-248 (S_NCAP_AFS with records): RTP_SAFS(R,T,P,S,SOW), the uncertain availability of the last
  stage that gives one, over the deterministic NCAP_AF, NCAP_AFS or NCAP_AFA, less 1, rounded to 8
  decimals; S_NCAP_AFS cleared.
- L250-271 (S_COM_FR with records; `\$IF NOT DEFINED S_COM_FR \$GOTO DIDCOMFR` is read as S_COM_FR having
  no record, G35, U10 and U26: with an empty data statement and no record GAMS would still write T0
  and SW_T2W at L251, TIMES.jl does not; the same reading decides L214 and L238): T0 and SW_T2W; the fraction multipliers filled down and summed
  up the timeslice tree; S_COM_FR(R,T,C,S,'1',SOW), each timeslice's multiplier over ANNUAL's less
  1; RCS_SSFR(R,C,S,TS,SOW,LL), the change of RTCS_FRMX it gives, at year '0' the value of the last
  period of stage 2 and in those periods the difference from it.

GAMS: stages.stc L210-272, pp_lvlfc.mod L19-42, v4.9.8.
"""
function post_stc!(tm, tr, sc, def)
    d = tm.data
    member(s) = Set(k[1] for k in gset(tm, s).keys)
    reg, prc, com, all_ts, cg = member("REG"), member("PRC"), member("COM"), member("ALL_TS"), member("COM_GRP")
    T, tset, sow, sowset, jset, wset = tr.T, tr.tset, tr.sow, tr.sowset, tr.jset, tr.wset
    ordj(j) = tr.jax.pos[j]
    gn(v::Float64) = v == 0.0 ? GEPS : GNum(v)

    # --- L210: $BATINCLUDE pp_lvlfc.mod S_COM_TAX C COM_TS ',COM_VAR,CUR,J,WW' "" ALL_TS T RC(R,C)$(ORD(J)=1) -------
    comvar, cur = member("COM_VAR"), member("CUR")
    com_ts = Dict{NTuple{2,String},Vector{String}}()
    foreach(k -> pushat!(com_ts, (k[1], k[2]), k[3]), gset(tm, "COM_TS").keys)
    rc = gset(tm, "RC").members
    none = String[]
    uncd7, ts_array = pp_lvlfc!(tm, TsTree(tm), "S_COM_TAX", 8; sp=4, years=tset,
                                keyok=k -> k[3] in com && k[5] in comvar && k[6] in cur && k[7] in jset && k[8] in wset,
                                targets=k -> get(com_ts, (k[1], k[3]), none), qual=k -> (k[1], k[3]) in rc && k[7] == "1")
    gput!(tm, "UNCD7", uncd7)
    ts_array === nothing || gput!(tm, "TS_ARRAY", Dict{Tuple{String},Float64}((s,) => v for (s, v) in ts_array))
    # L211: S_COM_TAX(RTC(R,T,C),S,COM_VAR,CUR,'1',W)$(NOT SW_T(T,W)) $= SUM(SW_TSW(W,T,WW),S_COM_TAX(RTC,S,COM_VAR,CUR,'1',WW))
    tax = gvalues(tm, "S_COM_TAX", 8)
    rtc = gset(tm, "RTC").members
    shares = Dict{NTuple{2,String},Vector{String}}()    # (T,WW) => the W of SW_TSW(W,T,WW)
    foreach(k -> (k[1] in sowset && k[2] in tset && k[3] in wset) && pushat!(shares, (k[2], k[3]), k[1]), tr.sw_tsw)
    acc = Dict{NTuple{8,String},GNum}()
    for (k, v) in tax
        (k[7] == "1" && k[2] in tset && (k[1], k[2], k[3]) in rtc && k[4] in all_ts && k[5] in comvar && k[6] in cur) || continue
        for w in get(shares, (k[2], k[8]), none)
            (k[2], w) in tr.sw_t && continue
            kk = (k[1], k[2], k[3], k[4], k[5], k[6], "1", w)
            acc[kk] = get(acc, kk, GZERO) + gn(v)
        end
    end
    foreach(((k, s),) -> iszero(s) || (tax[k] = s.eps ? 0.0 : s.v), acc)
    gput!(tm, "S_COM_TAX", tax)

    # --- L213-232: the uncertain transformation multipliers -----------------------------------------------
    trackp = gmembers(tm, "TRACKP", 2)
    if def.ffunc                                         # L214: $IF NOT DEFINED S_FLO_FUNC $GOTO DIDFUNC
        sensis = sensis_stc(tm)
        # L215: PARAMETER RTP_FFCS(R,ALLYEAR,P,CG,CG%SWD%); OPTION CLEAR=RTP_FFCS
        ffcs = Dict{NTuple{6,String},Float64}()
        rp = gset(tm, "RP").members
        actcg = member("ACTCG")
        ffsgg = gmembers(tm, "RP_FFSGG", 4)
        # L216: RP_FFSGG(R,P,ACTCG(CG),CG) = NO
        filter!(k -> !(k[1] in reg && k[2] in prc && k[3] in actcg && k[3] == k[4]), ffsgg)
        ffsggm = gmembers(tm, "RP_FFSGGM", 6)
        # L217: RP_FFSGGM(RP_PG(RP,CG1),CG,ACTCG,CG)$RP_FFSGG(RP,ACTCG,CG) = YES
        pg_of = Dict{NTuple{2,String},Vector{String}}()
        foreach(k -> ((k[1], k[2]) in rp && k[3] in cg) && pushat!(pg_of, (k[1], k[2]), k[3]), gset(tm, "RP_PG").keys)
        for (r, p, a, g) in ffsgg
            (a in actcg && g in cg) || continue
            foreach(pg -> push!(ffsggm, (r, p, pg, g, a, g)), get(pg_of, (r, p), none))
        end
        # L218: RP_FFSGGM(RP_FFSGG(RP,CG,CG2),CG,CG2)$(NOT ACTCG(CG)) = YES
        for (r, p, g, g2) in ffsgg
            ((r, p) in rp && g in cg && g2 in cg && !(g in actcg)) && push!(ffsggm, (r, p, g, g2, g, g2))
        end
        # L219: OPTION RP_FFSGG <= RP_FFSGGM, TRACKP < RP_FFSGG   (the first four indexes, G26; the projections replace both sets)
        ffsgg = Set{NTuple{4,String}}(k[1:4] for k in ffsggm)
        trackp = Set{NTuple{2,String}}((k[1], k[2]) for k in ffsgg)
        if sensis                                        # L220: $IF %SENSIS%==YES $GOTO DIDFUNC
            gput!(tm, "RTP_FFCS", Dict{NTuple{5,String},Float64}())
            gput!(tm, "RP_FFSGG", ffsgg)
            gput!(tm, "RP_FFSGGM", ffsggm)
        else
            sff = gvalues(tm, "S_FLO_FUNC", 7)
            # L221: OPTION CLEAR=UNCD7; UNCD7(R,TT,T--ORD(T),P,SOW,'','')$TRACKP(R,P) $= RTP_VINTYR(R,TT,T,P)$SW_T(T,SOW)
            tl = last(T)
            uncd7 = Set{NTuple{7,String}}()
            for (r, v, t, p) in gset(tm, "RTP_VINTYR").keys
                (r in reg && v in tset && t in tset && (r, p) in trackp) || continue
                foreach(s -> (t, s) in tr.sw_t && push!(uncd7, (r, v, tl, p, s, "", "")), sow)
            end
            # L222: LOOP(UNCD7(R,T,TT,P,SOW,'',''),RTPW(R,T,P,SOW)=YES)
            rtpw = gmembers(tm, "RTPW", 4)
            foreach(k -> push!(rtpw, (k[1], k[2], k[4], k[5])), uncd7)
            # L223-225: RTP_FFCS(R,T,P,CG,COM_GRP,SOW)$(RTPW(R,T,P,SOW)*RP_FFSGG(R,P,CG,COM_GRP)) =
            #   SUM((RP_FFSGGM(R,P,CG,COM_GRP,CG1,CG2),SW_TSW(SOW,T,W)),
            #     PROD(SW_MAP(T,W,J,WW)$S_FLO_FUNC(R,T,P,CG1,CG2,J,WW),S_FLO_FUNC(R,T,P,CG1,CG2,J,WW))-1)
            #   The terms of the sum are added in GAMS order: the records of RP_FFSGGM by the position of their labels
            #   (the UEL order of the dump), then W in the order of ALLSOW; the factors of the product follow SW_MAP's.
            upos(l) = get(d.uelorder, lowercase(l), typemax(Int))
            grp = Dict{NTuple{2,String},Vector{NTuple{4,String}}}()      # (R,P) => (CG,COM_GRP,CG1,CG2) of RP_FFSGGM
            foreach(k -> pushat!(grp, (k[1], k[2]), (k[3], k[4], k[5], k[6])), sort!(collect(ffsggm); by=k -> upos.(k)))
            alive = Dict{NTuple{2,String},Vector{String}}()             # (SOW,T) => the W of SW_TSW(SOW,T,W)
            foreach(k -> (k[1] in sowset && k[2] in tset && k[3] in sowset) && pushat!(alive, (k[1], k[2]), k[3]), tr.sw_tsw)
            foreach(v -> sort!(v; by=w -> tr.wax.pos[w]), values(alive))
            for (r, t, p, s) in rtpw
                (r in reg && t in tset && p in prc && s in sowset) || continue
                val = Dict{NTuple{2,String},GNum}()
                for (g, g2, g1, gg2) in get(grp, (r, p), NTuple{4,String}[]), w in get(alive, (s, t), none)
                    x = GNum(1.0)
                    for (j, ww) in get(tr.map_of, (t, w), NTuple{2,String}[])
                        haskey(sff, (r, t, p, g1, gg2, j, ww)) && (x *= gn(sff[(r, t, p, g1, gg2, j, ww)]))
                    end
                    val[(g, g2)] = get(val, (g, g2), GZERO) + (x - GNum(1.0))
                end
                foreach(((gg, x),) -> gassign!(ffcs, (r, t, p, gg[1], gg[2], s), x), val)
            end
            # L227: LOOP(RPCG_PTRAN(RP,C,COM,CG,CG2)$RP_FFSGG(RP,CG,CG2),
            #   IF(RPC_FFUNC(RP,C),RP_DCGG(RP,C,CG,CG2,'UP')=YES; ELSE RP_DCGG(RP,COM,CG,CG2,'LO')=YES))
            dcgg = gmembers(tm, "RP_DCGG", 6)
            ffunc = gset_opt(d, "RPC_FFUNC", 3).members
            for (r, p, c, c2, g, g2) in gset_opt(d, "RPCG_PTRAN", 6).keys
                ((r, p) in rp && c in com && c2 in com && g in cg && g2 in cg && (r, p, g, g2) in ffsgg) || continue
                push!(dcgg, (r, p, c) in ffunc ? (r, p, c, g, g2, "UP") : (r, p, c2, g, g2, "LO"))
            end
            # L228: RP_DCGG(RPC_FFUNC(RP,COM),CG,C,'UP')$(RPG_1ACE(RP,CG,COM)$RPC_ACT(RP,C)) $= RP_FFSGG(RP,CG,C)
            ace, rpc_act = gset_opt(d, "RPG_1ACE", 4).members, gset_opt(d, "RPC_ACT", 3).members
            ff_of = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()
            foreach(k -> pushat!(ff_of, (k[1], k[2]), (k[3], k[4])), ffsgg)
            for (r, p, c2) in ffunc
                ((r, p) in rp && c2 in com) || continue
                for (g, c) in get(ff_of, (r, p), NTuple{2,String}[])
                    (g in cg && c in com && (r, p, g, c2) in ace && (r, p, c) in rpc_act) && push!(dcgg, (r, p, c2, g, c, "UP"))
                end
            end
            # L229: RTP_FFCS(RTP(R,T,P),ACTCG,C,W)$RPC_FFUNC(R,P,C) $=
            #   SUM(RP_DCGG(R,P,C,CG,CG2,L),(POWER(RTP_FFCS(RTP,CG,CG2,W)+1,BDSIG(L))-1)$(RTP_FFCS(RTP,CG,CG2,W)+1))
            bdsig = gvalues(tm, "BDSIG", 1)
            rtp = gset(tm, "RTP").members
            #   The terms of the sum are added in GAMS order: the records of RP_DCGG by the position of their labels.
            dc_of = Dict{NTuple{3,String},Vector{NTuple{3,String}}}()   # (R,P,C) => (CG,CG2,L) of RP_DCGG
            for k in sort!(collect(dcgg); by=k -> upos.(k))
                (k[1] in reg && k[2] in prc && k[3] in com && k[4] in cg && k[5] in cg && haskey(bdsig, (k[6],))) &&
                    pushat!(dc_of, (k[1], k[2], k[3]), (k[4], k[5], k[6]))
            end
            put = Pair{NTuple{6,String},GNum}[]
            for ((r, p, c), maps) in dc_of, t in T, w in sow
                ((r, t, p) in rtp && (r, p, c) in ffunc) || continue
                x = GZERO
                for (g, g2, l) in maps
                    b = gv(ffcs, (r, t, p, g, g2, w)) + GNum(1.0)
                    iszero(b) || (x += gpower(b, glead(bdsig[(l,)])) - GNum(1.0))
                end
                iszero(x) || foreach(a -> push!(put, (r, t, p, a, c, w) => x), actcg)
            end
            foreach(((k, x),) -> gassign!(ffcs, k, x), put)
            # L230: LOOP(RP_DCGG(R,P,C,CG,CG2,L),RTP_FFCS(R,T,P,CG,CG2,W) = 0)
            gone = Set{NTuple{4,String}}((k[1], k[2], k[4], k[5]) for k in dcgg if k[3] in com && k[4] in cg && k[5] in cg)
            filter!(((k, _),) -> !(k[2] in tset && k[6] in sowset && (k[1], k[3], k[4], k[5]) in gone), ffcs)
            gput!(tm, "RTP_FFCS", ffcs)
            gput!(tm, "UNCD7", uncd7)
            # L231: OPTION CLEAR=S_FLO_FUNC,CLEAR=RTPW,CLEAR=RP_DCGG,CLEAR=RP_FFSGG,CLEAR=RP_FFSGGM
            gput!(tm, "S_FLO_FUNC", Dict{NTuple{7,String},Float64}())
            gput!(tm, "RTPW", Set{NTuple{4,String}}())
            gput!(tm, "RP_DCGG", Set{NTuple{6,String}}())
            gput!(tm, "RP_FFSGG", Set{NTuple{4,String}}())
            gput!(tm, "RP_FFSGGM", Set{NTuple{6,String}}())
        end
    end

    # --- L233-236: the uncertain investment cost ----------------------------------------------------------
    snc = gvalues(tm, "S_NCAP_COST", 5)
    # L234: OPTION RVP < S_NCAP_COST
    rvp = Set{NTuple{3,String}}((k[1], k[2], k[3]) for k in keys(snc))
    # L235: OBJ_SIC(RVP(R,T,P),SOW)$SW_T(T,SOW) = PROD(SW_MAP(T,SOW,J,WW)$S_NCAP_COST(R,T,P,J,WW),S_NCAP_COST(R,T,P,J,WW))-1
    sic = gvalues(tm, "OBJ_SIC", 4)
    for (r, t, p) in rvp, s in sow
        (r in reg && t in tset && p in prc && (t, s) in tr.sw_t) || continue
        x = GNum(1.0)
        for (j, ww) in get(tr.map_of, (t, s), NTuple{2,String}[])
            haskey(snc, (r, t, p, j, ww)) && (x *= gn(snc[(r, t, p, j, ww)]))
        end
        gassign!(sic, (r, t, p, s), x - GNum(1.0))
    end
    gput!(tm, "OBJ_SIC", sic)
    # L236: OPTION CLEAR=RVP,CLEAR=TRACKP,CLEAR=S_NCAP_COST
    gput!(tm, "RVP", Set{NTuple{3,String}}())
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())
    gput!(tm, "S_NCAP_COST", Dict{NTuple{5,String},Float64}())

    # stage!(x, src, key): LOOP(J, X(..,W..) $= SUM(SW_MAP(T,W,J,WW),S(R,T,..,J,WW))): one statement per stage, in order
    function stage!(x, src, key)
        for j in sort!(unique!([k[5] for k in keys(src) if k[5] in jset]); by=ordj)
            acc = Dict{keytype(x),GNum}()
            for (k, v) in src
                (k[5] == j && k[1] in reg && k[2] in tset && k[3] in key && k[4] in all_ts) || continue
                for w in get(tr.map_to, (k[2], j, k[6]), none)
                    w in sowset || continue
                    kk = keytype(x) <: NTuple{5,String} ? (k[1], k[2], k[3], k[4], w) : (k[1], k[2], k[3], k[4], w, k[4])
                    acc[kk] = get(acc, kk, GZERO) + gn(v)
                end
            end
            foreach(((k, s),) -> iszero(s) || (x[k] = s.eps ? 0.0 : s.v), acc)
        end
        return x
    end

    # --- L237-248: the uncertain availability factors ------------------------------------------------------
    if def.afs                                           # L238: $IF NOT DEFINED S_NCAP_AFS $GOTO DIDAFS
        # L239: LOOP(J, RTP_SAFS(R,T,P,S,W) $= SUM(SW_MAP(T,W,J,WW),S_NCAP_AFS(R,T,P,S,J,WW)))
        safs = stage!(gvalues(tm, "RTP_SAFS", 5), gvalues(tm, "S_NCAP_AFS", 6), prc)
        # L240: OPTION CLEAR=S_NCAP_AFS
        afs = Dict{NTuple{6,String},Float64}()
        ncap_af, ncap_afs, ncap_afa = gvalues(tm, "NCAP_AF", 5), gvalues(tm, "NCAP_AFS", 5), gvalues(tm, "NCAP_AFA", 4)
        annual = member("ANNUAL")
        ok5(k) = k[1] in reg && k[2] in tset && k[3] in prc && k[4] in all_ts && k[5] in sowset
        # L241-244: LOOP(BDUPX(BD),
        #   S_NCAP_AFS(R,T,P,S,'1',W)$((NCAP_AF(R,T,P,S,BD) > 0)$RTP_SAFS(R,T,P,S,W)) = RTP_SAFS(R,T,P,S,W)/NCAP_AF(R,T,P,S,BD);
        #   S_NCAP_AFS(R,T,P,S,'1',W)$((NCAP_AFS(R,T,P,S,BD) > 0)$RTP_SAFS(R,T,P,S,W)) = RTP_SAFS(R,T,P,S,W)/NCAP_AFS(R,T,P,S,BD);
        #   S_NCAP_AFS(R,T,P,ANNUAL(S),'1',W)$((NCAP_AFA(R,T,P,BD) > 0)$RTP_SAFS(R,T,P,S,W)) = RTP_SAFS(R,T,P,S,W)/NCAP_AFA(R,T,P,BD))
        for (b,) in gset(tm, "BDUPX").keys
            for (k, v) in safs
                ok5(k) || continue
                a = get(ncap_af, (k[1], k[2], k[3], k[4], b), 0.0)
                a > 0 && gassign!(afs, (k[1], k[2], k[3], k[4], "1", k[5]), gn(v) / GNum(a))
            end
            for (k, v) in safs
                ok5(k) || continue
                a = get(ncap_afs, (k[1], k[2], k[3], k[4], b), 0.0)
                a > 0 && gassign!(afs, (k[1], k[2], k[3], k[4], "1", k[5]), gn(v) / GNum(a))
            end
            for (k, v) in safs
                (ok5(k) && k[4] in annual) || continue
                a = get(ncap_afa, (k[1], k[2], k[3], b), 0.0)
                a > 0 && gassign!(afs, (k[1], k[2], k[3], k[4], "1", k[5]), gn(v) / GNum(a))
            end
        end
        # L245-246: OPTION CLEAR=RTP_SAFS; RTP_SAFS(R,T,P,S,W)$S_NCAP_AFS(R,T,P,S,'1',W) = ROUND(S_NCAP_AFS(R,T,P,S,'1',W)-1,8)
        safs = Dict{NTuple{5,String},Float64}()
        foreach(((k, v),) -> gassign!(safs, (k[1], k[2], k[3], k[4], k[6]), GNum(ground8_stc(v - 1))), afs)
        gput!(tm, "RTP_SAFS", safs)
        # L247: OPTION CLEAR=S_NCAP_AFS
        gput!(tm, "S_NCAP_AFS", Dict{NTuple{6,String},Float64}())
    end

    # --- L249-271: the uncertain commodity fractions ---------------------------------------------------------
    if def.comfr                                         # L250: $IF NOT DEFINED S_COM_FR $GOTO DIDCOMFR
        tsx = TsTree(tm)
        # L251: T0(T)=YES; T0('0')=YES; SW_T2W(SW_TSW(SOW,T,WW),T)=YES; SW_T2W(SW_TSW(SOW,T,WW),'0')$SW_TSTG(T,'2')=YES
        t0 = gmembers(tm, "T0", 1)
        foreach(t -> push!(t0, (t,)), T)
        push!(t0, ("0",))
        gput!(tm, "T0", t0)
        t2w = gmembers(tm, "SW_T2W", 4)
        for (s, t, w) in tr.sw_tsw
            (s in sowset && t in tset && w in wset) || continue
            push!(t2w, (s, t, w, t))
            (t, "2") in tr.sw_tstg && push!(t2w, (s, t, w, "0"))
        end
        gput!(tm, "SW_T2W", t2w)
        # L252: LOOP(J, RTCS_SFR(R,T,C,S,W,S) $= SUM(SW_MAP(T,W,J,WW),S_COM_FR(R,T,C,S,J,WW)))
        sfr = stage!(gvalues(tm, "RTCS_SFR", 6), gvalues(tm, "S_COM_FR", 6), com)
        ok6(k) = k[1] in reg && k[2] in tset && k[3] in com && k[4] in all_ts && k[5] in sowset
        diag(r, t, c, s, w) = gv(sfr, (r, t, c, s, w, s))
        # L253: RTCS_SFR(R,T,C,S,W,S)$RTCS_SFR(R,T,C,S,W,S) = RTCS_SFR(R,T,C,S,W,S)-1
        for (k, v) in collect(sfr)
            (ok6(k) && k[4] == k[6]) && gassign!(sfr, k, gn(v) - GNum(1.0))
        end
        # L254: OPTION CLEAR=S_COM_FR
        cfr = Dict{NTuple{6,String},Float64}()
        # L256: RTCSW(R,T,C,S+STOA(S),W)$RTCS_SFR(R,T,C,S,W,S) = YES
        rtcsw = gmembers(tm, "RTCSW", 5)
        stoa = gvalues(tm, "STOA", 1)
        sax = OrdAxis(tsx.all_ts)
        for k in keys(sfr)
            (ok6(k) && k[4] == k[6]) || continue
            s = lead(sax, k[4], glead(Float64(gv(stoa, (k[4],)))))
            s === nothing || push!(rtcsw, (k[1], k[2], k[3], s, k[5]))
        end
        # L257: RTCSW(R,T,C,S,W)$((COM_FR(R,T,C,S) > 0)$RTCSW(R,T,C,'ANNUAL',W)) = YES
        com_fr = gvalues(tm, "COM_FR", 4)
        for k in [k for k in rtcsw if k[4] == "ANNUAL" && k[1] in reg && k[2] in tset && k[3] in com && k[5] in sowset]
            foreach(s -> get(com_fr, (k[1], k[2], k[3], s), 0.0) > 0 && push!(rtcsw, (k[1], k[2], k[3], s, k[5])), tsx.all_ts)
        end
        marked = [k for k in rtcsw if ok6((k[1], k[2], k[3], k[4], k[5]))]
        ingroup(r, lvl, s) = s in get(tsx.group, (r, lvl), none)
        # L258-259: RTCS_SFR(RTCSW(R,T,C,S,W),S)$((NOT RTCS_SFR(RTCSW,S))$TS_GROUP(R,'WEEKLY'|'DAYNITE',S)) =
        #   SUM(RS_BELOW1(R,TS,S),RTCS_SFR(R,T,C,TS,W,TS))
        for lvl in ("WEEKLY", "DAYNITE")
            put = Pair{NTuple{6,String},GNum}[]
            for (r, t, c, s, w) in marked
                (!haskey(sfr, (r, t, c, s, w, s)) && ingroup(r, lvl, s)) || continue
                push!(put, (r, t, c, s, w, s) => reduce(+, (diag(r, t, c, a, w) for a in get(tsx.above1, (r, s), none)); init=GZERO))
            end
            foreach(((k, x),) -> gassign!(sfr, k, x), put)
        end
        # L261-264: FOR(Z=3 DOWNTO 1,LOOP(TSLVL$(ORD(TSLVL)=Z), RTCS_SFR(RTCSW(R,T,C,S,W),S)$TS_GROUP(R,TSLVL,S) =
        #   SUM(RS_BELOW1(R,S,TS),(1+RTCS_SFR(R,T,C,TS,W,TS))*COM_FR(R,T,C,TS))/COM_FR(R,T,C,S)-1;))
        tslvl = [k[1] for k in gset(tm, "TSLVL").keys]
        for z in 3:-1:1
            z <= length(tslvl) || continue
            put = Pair{NTuple{6,String},GNum}[]
            for (r, t, c, s, w) in marked
                ingroup(r, tslvl[z], s) || continue
                x = reduce(+, ((GNum(1.0) + diag(r, t, c, a, w)) * gv(com_fr, (r, t, c, a)) for a in get(tsx.below1, (r, s), none)); init=GZERO)
                push!(put, (r, t, c, s, w, s) => x / gv(com_fr, (r, t, c, s)) - GNum(1.0))
            end
            foreach(((k, x),) -> gassign!(sfr, k, x), put)
        end
        sc["Z"] = GZERO                                  # the FOR variable after its last pass (Z=1), taken as one step on, 0:
                                                         #   read, not confirmed from a GAMS run (U25); the files after assign Z first
        # L265: S_COM_FR(R,T,C,S,'1',W)$RTCSW(R,T,C,S,W) = (1+RTCS_SFR(R,T,C,S,W,S))/(1+RTCS_SFR(R,T,C,'ANNUAL',W,'ANNUAL'))-1
        for (r, t, c, s, w) in marked
            gassign!(cfr, (r, t, c, s, "1", w), (GNum(1.0) + diag(r, t, c, s, w)) / (GNum(1.0) + diag(r, t, c, "ANNUAL", w)) - GNum(1.0))
        end
        gput!(tm, "S_COM_FR", cfr)
        # L266: OPTION CLEAR=RTCS_SFR
        sfr = Dict{NTuple{6,String},Float64}()
        # L267: RTCS_SFR(RTCSW(R,T,C,S,W),TS)$RS_BELOW(R,TS,S) =
        #   (1+RTCS_FRMX(R,T,C,S,TS))*(((1+S_COM_FR(R,T,C,S,'1',W))/MAX(1E-9,1+S_COM_FR(R,T,C,TS,'1',W)))-1)
        frmx = gvalues(tm, "RTCS_FRMX", 5)
        for (r, t, c, s, w) in marked, a in get(tsx.above, (r, s), none)
            x = (GNum(1.0) + gv(frmx, (r, t, c, s, a))) *
                ((GNum(1.0) + gv(cfr, (r, t, c, s, "1", w))) / gmax(GNum(1e-9), GNum(1.0) + gv(cfr, (r, t, c, a, "1", w))) - GNum(1.0))
            # L268: RTCS_SFR(RTCSW(R,T,C,S,W),TS)$(ABS(RTCS_SFR(R,T,C,S,W,TS)) < 1E-9) = 0
            abs(x.v) < 1e-9 || gassign!(sfr, (r, t, c, s, w, a), x)
        end
        # L269: RTCS_SFR(R,LL--ORD(LL),C,S,W,TS)$SW_TSTG(LL,'2') $= RTCS_SFR(R,LL,C,S,W,TS)
        #   (every LL writes the one record at '0': the last LL in GAMS order with a record gives its value)
        best = Dict{NTuple{6,String},Tuple{Int,Float64}}()
        for (k, v) in sfr
            (k[1] in reg && (k[2], "2") in tr.sw_tstg && k[3] in com && k[5] in sowset) || continue
            f, p = (k[1], tr.year0, k[3], k[4], k[5], k[6]), tr.yearpos[k[2]]
            (!haskey(best, f) || p > best[f][1]) && (best[f] = (p, v))
        end
        foreach(((f, pv),) -> (sfr[f] = pv[2]), best)
        # L270: RTCS_SFR(R,T,C,S,W,TS)$(SW_TSTG(T,'2')$RTCS_SFR(R,'0',C,S,W,TS)) = RTCS_SFR(R,T,C,S,W,TS)-RTCS_SFR(R,'0',C,S,W,TS)
        for (k, v0) in [(k, v) for (k, v) in sfr if k[2] == tr.year0 && k[1] in reg && k[3] in com && k[5] in sowset]
            for t in T
                (t, "2") in tr.sw_tstg || continue
                kt = (k[1], t, k[3], k[4], k[5], k[6])
                gassign!(sfr, kt, gv(sfr, kt) - gn(v0))
            end
        end
        # L271: OPTION RCS_SSFR <= RTCS_SFR; OPTION CLEAR=RTCSW,CLEAR=RTCS_SFR
        #   (RCS_SSFR(R,C,S,TS,WW,LL) from RTCS_SFR(R,LL,C,S,WW,TS): the indexes by their declared names, G45)
        gput!(tm, "RCS_SSFR", Dict{NTuple{6,String},Float64}((k[1], k[3], k[4], k[6], k[5], k[2]) => v for (k, v) in sfr))
        gput!(tm, "RTCSW", Set{NTuple{5,String}}())
        gput!(tm, "RTCS_SFR", Dict{NTuple{6,String},Float64}())
    end
    return tm
end
