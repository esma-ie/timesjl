# M1.3 change 56: eqdamage.mod, damage costs in their linear form, included from eqmain.mod L262 as
# `eqdamage.mod` (%1 = mod, so not the LPDAM entry of L10) whenever DAM_COST is DEFINED: the preparation
# (L11-69), EQ_DAMAGE (L79-87), EQ_OBJDAM (LPDAM, L93-110) and the bounds of VAR_DAM (BOUND, L137-146),
# then FINISH (L158-161). The compile-time statements (L11, L13-18, L72) are in every dump from the
# input on (OBV holds OBJDAM). Not translated: the climate terms (%CLI%, refused for the whole model),
# and the non-linear form (%DAMAGE% NLP: NLPDAM, BDNLP), refused here.
# The lines of a stochastic run (L29, L69, L95, L107) are in src/ext/stc/eq_ext.jl (M1.3 change 74e).
# With %DAMAGE% NO (M1.5 change 9, `damage_no`): L73 and the `$GOTO FINISH` of L75. eqdamage.mod is the same
# file, line for line, in TIMES v4.9.7 and v4.9.8; the line numbers below are its own.

"""
    damage_on(tm) -> Bool

Whether DAM_COST has records as the data stand when it is called. Before `dam_prep!` that is how
TIMES.jl reads `\$IF DEFINED DAM_COST` (eqmain.mod L262, G35): eqdamage.mod is included. After
`dam_prep!` it is not that test any more: eqdamage.mod L28 removes the EPS records, so it can be
false in a run that included the file (see `dam_prep!` and `eq_damage!`). A DAM_COST that is DEFINED
with no record at all is false at both times, where GAMS includes the file (U9, U39): `dam_prep!`
is entered on this test or on `dam_included` (M1.5 change 23).
"""
damage_on(tm) = hasdata(tm, "DAM_COST", 4)

"""
    dam_included(tm) -> Bool

Whether eqdamage.mod was included (eqmain.mod L262, `\$IF DEFINED DAM_COST`), read from what the
include leaves in every state: `SET OBV / OBJDAM /` (eqdamage.mod L72), a data statement, so OBJDAM is
in OBV from GAMS's input dump on, and in TIMES.jl's state from the DD files, whose reader compiles
the file under the same test. No other file of the source adds OBJDAM to OBV. It holds for a
DAM_COST with records, with EPS records only, and for one that is DEFINED with no record at all,
which `damage_on` does not see: an empty data statement (G125; the crafted case demo12_damempty),
or an assignment that assigns nothing, as readbprice.mod L43 can be in a run that loads base prices
(U9; read, no case reaches it).

GAMS: eqmain.mod L262; eqdamage.mod L72; readbprice.mod L43, v4.9.8.
"""
dam_included(tm) = ("OBJDAM",) in gset(tm, "OBV")

"""
    damage_no(tm) -> Bool

Whether the run sets %DAMAGE% to NO: eqdamage.mod is still included when DAM_COST is DEFINED
(eqmain.mod L262) and runs its data statements (L11-69) and FINISH (L158-161), but

    \$IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;                                                    (L73)
    \$IF %DAMAGE%==NO \$GOTO FINISH                                                                (L75)

take the damage component out of the objective (eqobj.mod L86 sums over `SUM_OBJ(ITEM,OBV)`) and jump
over EQ_DAMAGE (L79-87), EQ_OBJDAM (L93-110), the DAM_NUM assignment (L140) and every bound of VAR_DAM
(L141-146); the MODEL statement leaves the two equations out:

    \$IF DEFINED DAM_COST
    \$IF NOT %DAMAGE%==NO  %EQ%_DAMAGE, %EQ%_OBJDAM                                (mod_equa.mod L209-210)

`SET OBV / OBJDAM /` (L72) is compiled before L75, so OBV holds OBJDAM as without NO. The tests are
`\$IF`, not `\$IFI`: the value is compared as written, so `No` or `no` is not NO and builds the linear
form. An unset DAMAGE leaves the text `%DAMAGE%`, which is not NO. A value set in quotes
(`\$SET DAMAGE 'NO'` or `"NO"`) is NO: the DD reader takes one pair of either kind of quote off a
`\$SET` value (`gsetvalue`, src/dd/compile.jl) and off both sides of `\$IF a==b`, and so does
`run_switches`, which compiles with it (M1.5 change 18). A matched pair is taken off here too, for a
stored value that still carries one. Quotes that do not match (`'NO"`, `"NO`) are not taken off: such a
value is not NO. That sentence describes TIMES.jl only: GAMS 54.6.1 stops with a compile error on
`\$SET DAMAGE 'NO"`, `"NO` and `''NO''` (G112), so there is no GAMS result to follow for them.
`\$SET DAMAGE NO'` stays `NO'`, not NO, in GAMS and here. `\$SET DAMAGE "'NO'"` is NO in GAMS and arrives
here as `'NO'`, which is NO too; `run_model` stops such a run before (a value that keeps quotes of its
own, `controls_unported`, src/dd/controls.jl).

The value is the one GAMS's files see where the run reaches maindrv.mod (`maindrv_switches`,
src/dd/controls.jl): a run file's own `\$SETLOCAL DAMAGE NO`, which the files maindrv.mod includes do not
see (G62), is not in the table (crafted case demo12_damloc).

GAMS: eqdamage.mod L72-75, L158; mod_equa.mod L209-210, v4.9.8.
"""
damage_no(tm) = gswitch(tm, "DAMAGE", "") in ("NO", "\"NO\"", "'NO'")

function damage_unported(tm)
    damage_on(tm) || return nothing
    sw = uppercase(strip(gswitch(tm, "DAMAGE", ""), ['\'', '"']))
    sw == "NLP" && throw(UnportedError("eqdamage.mod NLPDAM/BDNLP: damage costs under %DAMAGE% NLP (non-linear)"))
    return nothing
end

"""
    dam_tvoc(tm) -> Dict{NTuple{4,String},Float64}

DAM_TVOC(R,T,C,BD) as it stands at the BOUND label (L137-146), for the rows RXX(R,T,C) of RTDAM:

    DAM_TVOC(RXX(R,T,C),BD) \$= DAM_VOC(R,C,BD);                                                    (L32)
    DAM_TVOC(RXX(R,T,C),BD)\$(NOT DAM_TQTY(R,T,C)) = 0;                                             (L39)
    DAM_TVOC(RXX(R,T,C),BD)\$(NOT DAM_TVOC(R,T,C,BD)) \$= (DAM_STEP(R,C,BD)+.5)*DAM_VOC(R,C,'N')*DAM_TQTY(R,T,C);   (L50)
    DAM_TVOC(RXX(R,T,C),'LO') = MIN(DAM_TQTY(R,T,C),DAM_TVOC(R,T,C,'LO')+INF\$(NOT DAM_TVOC(R,T,C,'LO')));          (L51)
    DAM_TVOC(RXX(R,T,C),'UP')\$(NOT DAM_TVOC(R,T,C,'UP')) =
      DAM_TVOC(R,T,C,'LO')*(1+((DAM_STEP(R,C,'UP')+0.5)/(DAM_STEP(R,C,'LO')+0.5)-1)\$DAM_STEP(R,C,'LO'));             (L52-53)

FINISH (L160) clears DAM_TVOC before the pre-solve dump, but the bounds and EQ_OBJDAM (which reads
VAR_DAM.UP) need it, so it is computed again from what the dump keeps: DAM_VOC, the final DAM_TQTY
(L38 already applied), and DAM_STEP at LO and UP (L67 changes only FX, after L50).

GAMS: eqdamage.mod L32, L39, L50-53, L160, v4.9.8.
"""
function dam_tvoc(tm)
    voc, tqty, step = gparam(tm, "DAM_VOC"), gparam(tm, "DAM_TQTY"), gparam(tm, "DAM_STEP")
    out = Dict{NTuple{4,String},Float64}()
    for (r, t, c, _) in gset(tm, "RTDAM").keys
        q = gv(tqty, (r, t, c))
        tv = Dict{String,GNum}()
        for bd in ("LO", "UP", "FX")
            x = iszero(q) ? GZERO : gv(voc, (r, c, bd))
            iszero(x) && (x = (gv(step, (r, c, bd)) + 0.5) * gv(voc, (r, c, "N")) * q)
            tv[bd] = x
        end
        lo = gmin(q, tv["LO"] + (iszero(tv["LO"]) ? GNum(Inf) : GZERO))
        up = iszero(tv["UP"]) ? lo * (1 + gif((gv(step, (r, c, "UP")) + 0.5) / (gv(step, (r, c, "LO")) + 0.5) - 1,
                                              !iszero(gv(step, (r, c, "LO"))))) : tv["UP"]
        gassign!(out, (r, t, c, "LO"), lo); gassign!(out, (r, t, c, "UP"), up)
    end
    return out
end

"""
    dam_prep!(tm) -> tm

The data statements of eqdamage.mod (eqmain.mod L262), in order:

    OPTION CLEAR=RXX;                                                                               (L20)
    \$BATINCLUDE filparam DAM_TQTY 'R,' C ",'0','0','0','0'" DATAYEAR T '' '' '' "YEAR,"            (L21)
    DAM_TQTY(R,T,C)\$(NOT DAM_TQTY(R,T,C)) \$= DAM_BQTY(R,C);                                        (L22)
    DAM_COST(R,T,C,CUR)\$((DAM_COST(R,T,C,CUR) EQ 0)\$DAM_COST(R,T,C,CUR)) = 0;                      (L28)
    LOOP(RDCUR(R,CUR), RXX(RTC)\$DAM_COST(RTC,CUR) = YES); LOOP(T,TRACKC(R,C)\$RXX(R,T,C) = YES);    (L30-31)
    DAM_TVOC(RXX(R,T,C),BD) \$= DAM_VOC(R,C,BD);                                                    (L32)
    RHS_COMBAL(RTCS_VARC(RXX(R,T,C),S))\$(NOT DAM_ELAST(R,C,'N')) = YES;                             (L34)
    RCS_COMBAL(RHS_COMBAL(RXX(R,T,C),S),'FX') = YES;                                               (L35)
    DAM_TQTY(RXX(R,T,C))\$(DAM_TQTY(R,T,C) LE 0) = MAX(0,DAM_TVOC(R,T,C,'LO'));                     (L38)
    DAM_TVOC(RXX(R,T,C),BD)\$(NOT DAM_TQTY(R,T,C)) = 0;                                             (L39)
    LOOP(T,DAM_ELAST(R,C,BD)\$((NOT DAM_TQTY(R,T,C))\$RXX(R,T,C)) = 0);                              (L40)
    DAM_STEP(TRACKC(R,C),'FX') = 0; Z = 100;                                                       (L41)
    DAM_STEP(TRACKC(R,C),BD)\$((NOT DAM_STEP(R,C,BD))\$DAM_ELAST(R,C,BD)) = 1;                       (L42)
    DAM_STEP(TRACKC(R,C),BD)\$DAM_STEP(R,C,BD) = MIN(Z,ABS(ROUND(DAM_STEP(R,C,BD))));                (L43)
    DAM_ELAST(TRACKC(R,C),'LO') = ABS(DAM_ELAST(R,C,'UP')\$(NOT DAM_ELAST(R,C,'LO'))+DAM_ELAST(R,C,'LO'));   (L46)
    DAM_ELAST(TRACKC(R,C),'UP') = ABS(DAM_ELAST(R,C,'LO')\$(NOT DAM_ELAST(R,C,'UP'))+DAM_ELAST(R,C,'UP'));   (L47)
    [L50-53: DAM_TVOC, `dam_tvoc`]
    LOOP(RXX(R,T,C), F = DAM_STEP(R,C,'LO'); Z = DAM_STEP(R,C,'UP');
      FIRST_VAL = DAM_TVOC(R,T,C,'LO'); LAST_VAL = DAM_TVOC(R,T,C,'UP');
      IF(F, DAM_SIZE(R,T,C,'FX') = 2*(FIRST_VAL-(FIRST_VAL*(4*Z+1)-LAST_VAL)/(1+Z*(4+1/F)));
      ELSE  DAM_SIZE(R,T,C,'FX') = FIRST_VAL+0.5*LAST_VAL/(Z+0.5)));                              (L55-59)
    DAM_SIZE(RXX(R,T,C),BDNEQ(BD))\$DAM_STEP(R,C,BD) = MAX(0,(DAM_TVOC(R,T,C,BD)-0.5*DAM_SIZE(R,T,C,'FX')))/DAM_STEP(R,C,BD);   (L60)
    DAM_SIZE(RXX(R,T,C),'UP')\$(NOT DAM_STEP(R,C,'LO')) = MAX(0,DAM_TVOC(R,T,C,'UP')/(DAM_STEP(R,C,'UP')+0.5));    (L61)
    DAM_SIZE(RXX(R,T,C),'N') = DAM_TQTY(R,T,C)-DAM_TVOC(R,T,C,'LO')+0.5*DAM_SIZE(R,T,C,'LO')\$DAM_ELAST(R,C,'N');   (L62)
    DAM_COEF(RTCS_VARC(R,T,C,S))\$((NOT DAM_COEF(R,T,C,S))\$TRACKC(R,C)) = 1;                        (L64)
    JSUBJ(JJ,J)\$((ORD(J) LE ORD(JJ))\$(ORD(JJ)<=100)) = YES;                                        (L65)
    DAM_STEP(TRACKC(R,C),'FX')\$(DAM_STEP(R,C,'N') EQ 0) = 1+1\$SUM(T\$(DAM_SIZE(R,T,C,'N') GT 0),YES);  (L67)
    IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0);                                                  (L68)
    RTDAM(RXX(R,T,C),'1') = YES;                                                                   (L69, %SWX% = ,'1')
    LOOP(SAMEAS(J,'1'),DAM_NUM(TRACKC(R,C),J+(DAM_STEP(R,C,BD)-1),BD) = YES);                       (L140)
    OPTION CLEAR=TRACKC,CLEAR=RXX,CLEAR=DAM_TVOC;                                                  (L160)
    DAM_TVOC(R,T,C,'N')\$DAM_SIZE(R,T,C,'N') = ((DAM_SIZE(R,T,C,'N')/DAM_TQTY(R,T,C))**DAM_ELAST(R,C,'LO'))\$DAM_ELAST(R,C,'N');   (L161)

BD is LO, UP and FX (BND_TYPE), BDNEQ LO and UP. The bounds of VAR_DAM (L141-146) are `bnd_dam!`.

L30 (M1.3 change 83): RTC is named as a whole tuple, so GAMS does not hold it to the R of the loop over
RDCUR(R,CUR) (G135). Every RTC with a DAM_COST in a currency that any region discounts in enters RXX,
also where its own region does not discount in that currency. Such a record runs through every statement
on RXX and TRACKC below (L31-69, L140, L161), so its commodity gets its damage data and, by L34-35
(without DAM_ELAST 'N'), a balance as an equality. It has no damage cost: EQ_DAMAGE (L79) and EQ_OBJDAM
(L93-94) name R and ask for a currency of the region's own RDCUR (`eq_damage!`), so no VAR_DAM column
exists for its bounds (L141-146).

With %DAMAGE% NO (`damage_no`; M1.5 change 9): everything above runs but the DAM_NUM line (L140),
which is behind the `\$GOTO FINISH` of L75, and before it

    \$IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;                                                    (L73)

removes the OBJDAM records of SUM_OBJ. L73 has no other condition than the file being included
(eqmain.mod L262) and is translated here alone, whatever DAM_COST holds after L28: the stored SUM_OBJ
is what layer 1 compares and what EQ_OBJ is built from (`sum_obj`, src/model/eqobj.jl, takes its OBJDAM
record from it).

L68 (M1.5 change 9, third round; it was left out of M1.3 change 56): when L28 leaves DAM_COST no
record, every record of the data being EPS, the OBJDAM records of SUM_OBJ are removed as under NO,
and EQ_OBJ has no VAR_OBJ(R,'OBJDAM',CUR). RXX is empty then (L30), so no statement from L30 to L69
writes anything the model reads, and the model has no row or column of the damage costs. L28 assigns
over R, T, C and CUR only: an EPS record outside them, at a year that is not a milestone, stays, and
CARD counts it. CARD(DAM_COST) is read
after the one statement between that can add a record,

    \$IFI %STAGES%==YES OPTION SWW<=SW_TSW; LOOP(SOW,DAM_COST(R,T,C,CUR)\$S_DAM_COST(R,T,C,CUR,'1',SOW) = DAM_COST(R,T,C,CUR)+EPS);   (L29)

so an uncertain damage cost alone keeps OBJDAM (`dam_cost_stc!`, M1.3 change 74e). RTDAM has the SOWs of the
period there (`rtdam_stc`).

"Included" is `damage_on` when this function starts (DAM_COST has records, EPS records too, before
L28 removes them: G35), or `dam_included` (OBV holds OBJDAM, L72). After L28 `damage_on` can be false
in a run that included the file, so nothing that follows this function may read it as "eqdamage.mod
was included".

A DAM_COST that is DEFINED with no record at all (an empty data statement under `\$ONEMPTY`; M1.5
change 23): GAMS includes the file (eqmain.mod L262) and runs every statement of it. OBJDAM is in OBV
(L72) and so in SUM_OBJ (eqobj.mod L26), and L68 removes it: no VAR_OBJ(R,'OBJDAM',CUR) column and no
EQ_OBJDAM row. The other data statements run too, on an empty RXX: L21-22 (DAM_TQTY from DAM_BQTY),
L65 (JSUBJ) and the rest, as for a DAM_COST of EPS records after L28. So this function runs whole
there, entered through `dam_included`; also under STAGES, where prep_ext.stc L39 makes DAM_COST
DEFINED from S_DAM_COST and L29 then gives it records (U11; M1.3 change 74e).

GAMS: eqdamage.mod L11-69, L140, L158-161; with %DAMAGE% NO L73 and L75, v4.9.8.
"""
function dam_prep!(tm)
    # eqmain.mod L262: DAM_COST DEFINED, with records or with none (`dam_included`)
    (damage_on(tm) || dam_included(tm)) || return tm
    damage_unported(tm)
    d = tm.data
    S(n) = gset(tm, n)
    tlist = [k[1] for k in S("MILESTONYR").keys]
    bds = ("LO", "UP", "FX")
    # L21: filparam DAM_TQTY over the milestone years
    st = InterpState(tm)
    filparam!(st, "DAM_TQTY", "R,", "C", pd(",'0','0','0','0'"), [y for y in st.ax.years if y in st.datayear], tlist;
              year_in_uncd7=true)
    put_interp_scratch!(st)
    tqty = gvalues(tm, "DAM_TQTY", 3)
    regs, coms = [k[1] for k in S("REG").keys], S("COM").members        # R is REG, C is COM (initsys.mod L88, L99)
    # L22
    for ((r, c), x) in gvalues(tm, "DAM_BQTY", 2)
        (r in regs && (c,) in coms) || continue
        for t in tlist
            haskey(tqty, (r, t, c)) || gassign!(tqty, (r, t, c), GNum(x, x == 0))
        end
    end
    # L28: DAM_COST(R,T,C,CUR)$((DAM_COST(R,T,C,CUR) EQ 0)$DAM_COST(R,T,C,CUR)) = 0;  the assignment is over
    # R, T (MILESTONYR), C and CUR: an EPS record outside them (a year that is not a milestone) stays, and L68 counts it
    cost = gvalues(tm, "DAM_COST", 4)
    tset, curs = Set(tlist), S("CUR").members
    filter!(((k, x),) -> !(x == 0 && k[1] in regs && k[2] in tset && (k[3],) in coms && (k[4],) in curs), cost)
    dam_cost_stc!(tm, cost)                                              # L29: $IFI %STAGES%==YES (M1.3 change 74e)
    gput!(tm, "DAM_COST", cost)
    # L30-31: RXX(RTC) names the tuple RTC, which the loop's R does not control: the currency counts when any
    #         region discounts in it, not only the record's own (G135)
    rtc = S("RTC")
    discounted = Set(k[2] for k in S("RDCUR").keys)
    rxx = Set{NTuple{3,String}}()
    for (r, t, c, cur) in keys(cost)
        (cur in discounted && (r, t, c) in rtc) && push!(rxx, (r, t, c))
    end
    trackc = Set((k[1], k[3]) for k in rxx)
    voc = gparam(tm, "DAM_VOC")
    elast = gvalues(tm, "DAM_ELAST", 3)
    # L32
    tvoc = Dict{NTuple{4,String},Float64}()
    for (r, t, c) in rxx, bd in bds
        x = gv(voc, (r, c, bd))
        iszero(x) || gassign!(tvoc, (r, t, c, bd), x)
    end
    # L34-35
    rhs_combal, rcs_combal = gmembers(tm, "RHS_COMBAL", 4), gmembers(tm, "RCS_COMBAL", 5)
    for (r, t, c, s) in S("RTCS_VARC").keys
        ((r, t, c) in rxx && !haskey(elast, (r, c, "N"))) && push!(rhs_combal, (r, t, c, s))
    end
    foreach(k -> (k[1], k[2], k[3]) in rxx && push!(rcs_combal, (k..., "FX")), rhs_combal)
    gput!(tm, "RHS_COMBAL", rhs_combal); gput!(tm, "RCS_COMBAL", rcs_combal)
    # L38-40
    for k in rxx
        gv(tqty, k).v <= 0 && gassign!(tqty, k, gmax(GZERO, gv(tvoc, (k..., "LO"))))
    end
    for k in rxx, bd in bds
        haskey(tqty, k) || delete!(tvoc, (k..., bd))
    end
    for (r, t, c) in rxx
        haskey(tqty, (r, t, c)) || foreach(bd -> delete!(elast, (r, c, bd)), bds)
    end
    gput!(tm, "DAM_TQTY", tqty)
    # L41-43
    step = gvalues(tm, "DAM_STEP", 3)
    foreach(rc -> delete!(step, (rc..., "FX")), trackc)
    for (r, c) in trackc, bd in bds
        (!haskey(step, (r, c, bd)) && haskey(elast, (r, c, bd))) && (step[(r, c, bd)] = 1.0)
    end
    for (r, c) in trackc, bd in bds
        haskey(step, (r, c, bd)) && gassign!(step, (r, c, bd), GNum(min(100.0, abs(round(step[(r, c, bd)], RoundNearestTiesAway)))))
    end
    # L46-47
    for (r, c) in trackc
        lo, up = gv(elast, (r, c, "LO")), gv(elast, (r, c, "UP"))
        gassign!(elast, (r, c, "LO"), GNum(abs((gif(up, iszero(lo)) + lo).v)))
        lo = gv(elast, (r, c, "LO"))
        gassign!(elast, (r, c, "UP"), GNum(abs((gif(lo, iszero(up)) + up).v)))
    end
    gput!(tm, "DAM_ELAST", elast); gput!(tm, "DAM_STEP", step)
    # L50-53
    stepv(r, c, bd) = gv(step, (r, c, bd))
    for (r, t, c) in rxx, bd in bds
        haskey(tvoc, (r, t, c, bd)) && continue
        x = (stepv(r, c, bd) + 0.5) * gv(voc, (r, c, "N")) * gv(tqty, (r, t, c))
        iszero(x) || gassign!(tvoc, (r, t, c, bd), x)
    end
    for (r, t, c) in rxx
        lo = gv(tvoc, (r, t, c, "LO"))
        gassign!(tvoc, (r, t, c, "LO"), gmin(gv(tqty, (r, t, c)), lo + (iszero(lo) ? GNum(Inf) : GZERO)))
        if !haskey(tvoc, (r, t, c, "UP"))
            lo = gv(tvoc, (r, t, c, "LO"))
            f = gif((stepv(r, c, "UP") + 0.5) / (stepv(r, c, "LO") + 0.5) - 1, !iszero(stepv(r, c, "LO")))
            gassign!(tvoc, (r, t, c, "UP"), lo * (1 + f))
        end
    end
    # L55-59
    size = gvalues(tm, "DAM_SIZE", 4)
    F = Z = FV = LV = GZERO
    for (r, t, c) in gams_sort!(collect(rxx), d)
        F, Z = stepv(r, c, "LO"), stepv(r, c, "UP")
        FV, LV = gv(tvoc, (r, t, c, "LO")), gv(tvoc, (r, t, c, "UP"))
        x = !iszero(F) ? 2 * (FV - (FV * (4 * Z + 1) - LV) / (1 + Z * (4 + 1 / F))) : FV + 0.5 * LV / (Z + 0.5)
        gassign!(size, (r, t, c, "FX"), x)
    end
    isempty(rxx) || (gput_scalar!(tm, "F", F); gput_scalar!(tm, "Z", Z); gput_scalar!(tm, "FIRST_VAL", FV); gput_scalar!(tm, "LAST_VAL", LV))
    isempty(rxx) && gput_scalar!(tm, "Z", 100.0)
    # L60-62
    for (r, t, c) in rxx
        for bd in ("LO", "UP")
            iszero(stepv(r, c, bd)) && continue
            gassign!(size, (r, t, c, bd), gmax(GZERO, gv(tvoc, (r, t, c, bd)) - 0.5 * gv(size, (r, t, c, "FX"))) / stepv(r, c, bd))
        end
        iszero(stepv(r, c, "LO")) &&
            gassign!(size, (r, t, c, "UP"), gmax(GZERO, gv(tvoc, (r, t, c, "UP")) / (stepv(r, c, "UP") + 0.5)))
        gassign!(size, (r, t, c, "N"), gv(tqty, (r, t, c)) - gv(tvoc, (r, t, c, "LO")) +
                                       gif(0.5 * gv(size, (r, t, c, "LO")), haskey(elast, (r, c, "N"))))
    end
    gput!(tm, "DAM_SIZE", size)
    # L64
    coef = gvalues(tm, "DAM_COEF", 4)
    for (r, t, c, s) in S("RTCS_VARC").keys
        ((r, c) in trackc && !haskey(coef, (r, t, c, s))) && (coef[(r, t, c, s)] = 1.0)
    end
    gput!(tm, "DAM_COEF", coef)
    # L65
    jl = [k[1] for k in S("J").keys]
    jsubj = Set{NTuple{2,String}}()
    for (a, jj) in enumerate(jl), (b, j) in enumerate(jl)
        (b <= a && a <= 100) && push!(jsubj, (jj, j))
    end
    gput!(tm, "JSUBJ", jsubj)
    # L67
    for (r, c) in trackc
        iszero(gv(step, (r, c, "N"))) || continue
        any(t -> gv(size, (r, t, c, "N")).v > 0, tlist) ? (step[(r, c, "FX")] = 2.0) : (step[(r, c, "FX")] = 1.0)
    end
    gput!(tm, "DAM_STEP", step)
    # L69: RTDAM(RXX(R,T,C)%SWX%)$(%SWTX%YES+WWDAM(C)) = YES;
    gput!(tm, "RTDAM", rtdam_stc(tm, rxx))
    # L68: IF(CARD(DAM_COST)=0,SUM_OBJ('OBJDAM',ITEM)=0);  DAM_COST as L28-29 left it (`cost`)
    # L73: $IF %DAMAGE%==NO SUM_OBJ('OBJDAM',ITEM)=0;  (SUM_OBJ is eqobj.mod L26-28's, `eqobjinv_prep!`).
    # The one translation of both: `sum_obj` (EQ_OBJ, eqobj.mod L86) takes the OBJDAM record from this SUM_OBJ.
    # No statement between L68 and L73 reads SUM_OBJ (L69 writes RTDAM, L72 is a declaration)
    if isempty(cost) || damage_no(tm)
        so = gvalues(tm, "SUM_OBJ", 2)
        filter!(((k, _),) -> k[1] != "OBJDAM", so)
        gput!(tm, "SUM_OBJ", so)
    end
    # L140: DAM_NUM(TRACKC(R,C),J+(DAM_STEP(R,C,BD)-1),BD); not reached with %DAMAGE% NO
    # (L75: $IF %DAMAGE%==NO $GOTO FINISH), which leaves DAM_NUM as declared (L15)
    dam_num = gmembers(tm, "DAM_NUM", 4)
    if !damage_no(tm)
        for (r, c) in trackc, bd in bds
            n = round(Int, stepv(r, c, bd).v)
            1 <= n <= length(jl) && push!(dam_num, (r, c, jl[n], bd))
        end
    end
    gput!(tm, "DAM_NUM", dam_num)
    # L160-161
    gput!(tm, "TRACKC", Set{NTuple{2,String}}()); gput!(tm, "RXX", Set{NTuple{3,String}}())
    tv = Dict{NTuple{4,String},Float64}()
    for ((r, t, c, b), x) in size
        b == "N" || continue
        haskey(elast, (r, c, "N")) || continue
        gassign!(tv, (r, t, c, "N"), gpow(GNum(x) / gv(tqty, (r, t, c)), gv(elast, (r, c, "LO"))))
    end
    gput!(tm, "DAM_TVOC", tv)
    return tm
end

"""
    dam_ub(tm) -> Dict{NTuple{5,String},Float64}

The upper bounds of VAR_DAM(R,T,C,BD,J) that the BOUND label sets (L141-146), %SWX% = ,'1':

    VAR_DAM.UP(R,T,C,BD,J) = INF;
    VAR_DAM.UP(RTC(R,T,C),'LO',J)\$((ORD(J) LE DAM_STEP(R,C,'LO'))\$RTDAM(RTC,'1')) = DAM_SIZE(RTC,'LO');
    VAR_DAM.UP(RTC(R,T,C),'LO','1')\$(DAM_ELAST(R,C,'N')\$RTDAM(RTC,'1')) = DAM_SIZE(RTC,'LO')+DAM_TQTY(RTC)-DAM_TVOC(RTC,'LO');
    VAR_DAM.UP(RTC(R,T,C),'UP',J)\$((ORD(J) LT DAM_STEP(R,C,'UP'))\$RTDAM(RTC,'1')) = DAM_SIZE(RTC,'UP');
    VAR_DAM.UP(RTC(R,T,C),'FX','1')\$(DAM_TVOC(RTC,'UP')\$RTDAM(RTC,'1')) = DAM_SIZE(RTC,'FX');
    VAR_DAM.UP(RTC(R,T,C),'FX','2')\$RTDAM(RTC,'1') = DAM_SIZE(RTC,'N')\$(NOT DAM_ELAST(R,C,'N'));

DAM_TVOC as it stands there (`dam_tvoc`). Keys not listed are INF.

GAMS: eqdamage.mod L141-146, v4.9.8.
"""
function dam_ub(tm)
    get!(tm.cache, "DAM_UB") do
        out = Dict{NTuple{5,String},Float64}()
        size, step, elast, tqty = gparam(tm, "DAM_SIZE"), gparam(tm, "DAM_STEP"), gparam(tm, "DAM_ELAST"), gparam(tm, "DAM_TQTY")
        tvoc = dam_tvoc(tm)
        jl = [k[1] for k in gset(tm, "J").keys]
        rtc = gset(tm, "RTC")
        for (r, t, c, _) in gset(tm, "RTDAM").keys
            (r, t, c) in rtc || continue
            nlo, nup = gv(step, (r, c, "LO")).v, gv(step, (r, c, "UP")).v
            for (o, j) in enumerate(jl)
                o <= nlo && (out[(r, t, c, "LO", j)] = gv(size, (r, t, c, "LO")).v)
                o < nup && (out[(r, t, c, "UP", j)] = gv(size, (r, t, c, "UP")).v)
                (o > nlo && o >= nup) && break
            end
            haskey(elast.values, (r, c, "N")) &&
                (out[(r, t, c, "LO", "1")] = (gv(size, (r, t, c, "LO")) + gv(tqty, (r, t, c)) - GNum(get(tvoc, (r, t, c, "LO"), 0.0))).v)
            iszero(get(tvoc, (r, t, c, "UP"), 0.0)) || (out[(r, t, c, "FX", "1")] = gv(size, (r, t, c, "FX")).v)
            out[(r, t, c, "FX", "2")] = haskey(elast.values, (r, c, "N")) ? 0.0 : gv(size, (r, t, c, "N")).v
        end
        out
    end::Dict{NTuple{5,String},Float64}
end

"""
    dam_up(tm, ub, k, ww) -> Float64

`%VAR%_DAM.UP(k %SWD%)` after L141-146: the value of `dam_ub` for k = (R,T,C,BD,J), and under the stochastic tags
only for a SOW `ww` with RTDAM(R,T,C,WW), since L142-146 test `\$RTDAM(RTC%SWX%)`; INF otherwise (L141). `ww` is
`""` in a deterministic run.

GAMS: eqdamage.mod L97, L141-146, v4.9.8.
"""
dam_up(tm, ub, k::NTuple{5,String}, ww::String) =
    isempty(ww) || (k[1], k[2], k[3], ww) in gset(tm, "RTDAM") ? get(ub, k, Inf) : Inf

"""
    bnd_dam!(bt, tm) -> bt

The VAR_DAM upper bounds of eqdamage.mod L141-146 (`dam_ub`), for the columns the equations
created. None with %DAMAGE% NO (`damage_no`): the `\$GOTO FINISH` of L75 jumps over the BOUND label
(L137) and its statements (L140-146).

GAMS: eqdamage.mod L75, L141-146, v4.9.8.
"""
function bnd_dam!(bt, tm)
    # %VAR%_DAM.UP(RTC(R,T,C),BD,J %SOW%)$(..$RTDAM(RTC%SWX%)) (eqdamage.mod L141-146): VAS_DAM(..,SOW) in a
    # stochastic run, the bound of (R,T,C,BD,J) for each SOW with RTDAM(R,T,C,SOW) (`dam_up`)
    var = vartag(tm, "VAR_DAM")
    (damage_on(tm) && haskey(tm.vars.families, var)) || return bt
    damage_no(tm) && return bt                                   # L75: $IF %DAMAGE%==NO $GOTO FINISH
    ub = dam_ub(tm)
    recs = get!(() -> Dict{Tuple,Tuple{Float64,Float64}}(), bt.recs, var)
    for k in tm.vars.families[var].keys
        recs[k] = (0.0, tm.tags.stochastic ? dam_up(tm, ub, k[1:5], k[6]) : dam_up(tm, ub, k, ""))
    end
    return bt
end

"""
    eq_damage!(tm) -> Int

EQ_DAMAGE and EQ_OBJDAM (eqmain.mod L262; mod_equa.mod L210 with %DAMAGE% not NO):

    EQ_DAMAGE(RTC(R,T,C))\$(SUM(RDCUR(R,CUR)\$DAM_COST(R,T,C,CUR),1)\$RTDAM(RTC,'1'))..             (L79-87)
      SUM(DAM_NUM(R,C,JJ,BD),SUM(JSUBJ(JJ,J),VAR_DAM(R,T,C,BD,J))) =E=
      (SUM(COM_TS(RC(R,C),S),DAM_COEF(R,T,C,S)*VAR_COMNET(R,T,C,S)\$(NOT DAM_ELAST(R,C,'N')) +
                             DAM_COEF(R,T,C,S)*VAR_COMPRD(R,T,C,S)\$DAM_ELAST(R,C,'N')))\$DAM_STEP(R,C,'FX');
    EQ_OBJDAM(RDCUR(R,CUR))..                                                                       (L93-110)
      SUM(RTC(R,T,C)\$(DAM_STEP(R,C,'FX')\$DAM_COST(R,T,C,CUR)),
        (SUM((DAM_NUM(R,C,JJ,'LO'),JSUBJ(JJ,J)),
           (VAR_DAM(R,T,C,'LO',J) + DAM_ELAST(R,C,'N')*VAR_DAM.UP(R,T,C,'LO',J)) *
           ((DAM_TQTY(R,T,C)-DAM_SIZE(R,T,C,'FX')/2-DAM_SIZE(R,T,C,'LO')*(ORD(JJ)-ORD(J)+.5))**DAM_ELAST(R,C,'LO') /
            DAM_TQTY(R,T,C)**DAM_ELAST(R,C,'LO') + DAM_ELAST(R,C,'N')))\$DAM_TQTY(R,T,C) +
         VAR_DAM(R,T,C,'FX','1') * (1 + DAM_ELAST(R,C,'N')) +
         SUM((DAM_NUM(R,C,JJ,'UP'),JSUBJ(JJ,J)), VAR_DAM(R,T,C,'UP',J) *
           ((DAM_TQTY(R,T,C)+DAM_SIZE(R,T,C,'FX')/2+DAM_SIZE(R,T,C,'UP')*(ORD(J)-.5))**DAM_ELAST(R,C,'UP') /
            DAM_TQTY(R,T,C)**DAM_ELAST(R,C,'UP') + DAM_ELAST(R,C,'N')))\$DAM_TQTY(R,T,C)
        ) * OBJ_PVT(R,T,CUR) * DAM_COST(R,T,C,CUR))
      =E= SUM(OBV,SUM_OBJ('OBJDAM',OBV)*VAR_OBJ(R,OBV,CUR));

`VAR_DAM.UP` in EQ_OBJDAM is the bound's value, a constant (`dam_ub`; INF where no bound is set, which
GAMS would refuse, so it raises). ORD is the position in J. Returns the number of rows.

The SOW tags (sow_tags.jl): the rows are `%EQ%_DAMAGE(RTC(%R_T%,C) %SOW%)`
where RTDAM(RTC%SWX%) holds (L79; RTDAM is set at L69 for `%SWX%` with
`%SWTX%YES+WWDAM(C)`) and `%EQ%_OBJDAM(RDCUR(R,CUR)%SOW%)` (L93), one per SOW.
EQ_DAMAGE reads `%VAR%_DAM`, `%VAR%_COMNET` and `%VAR%_COMPRD(... %SOW%)`
(L81-86). In EQ_OBJDAM the damage variables are `%VAR%_DAM(... %SWD%)`:
nothing in a deterministic run, and under STAGES `,WW` inside the sum of L95,
where S_DAM_COST(R,T,C,CUR,'1',WW) takes the place of DAM_COST (L106-107) and
VAR_DAM.UP is that of WW (`dam_nodes_stc`, `dam_up`; M1.3 change 74e). In a SENSIS
run L95 and L107 hold as well (`\$IFI`), under the deterministic tags: refused,
change 76.

With %DAMAGE% NO (`damage_no`; M1.5 change 9) there is no row: L75 jumps over both
definitions and mod_equa.mod L209-210 keeps both equations out of the model. The columns of VAR_DAM
are created by these rows alone, so there is none either.

RTDAM can hold an (R,T,C) whose DAM_COST is only in currencies that other regions discount in (L30,
G135). R is controlled by RTC(R,T,C) in L79 and by RDCUR(R,CUR) in L93, so it has no EQ_DAMAGE row and
no term in EQ_OBJDAM.

The first test, `damage_on`, reads DAM_COST as `dam_prep!` left it (after L28), so it is not "the
file was included" here: it is false too when the file was included and L28 removed every record.
The result is then the one GAMS has without NO, where both equations are in the model: EQ_DAMAGE
has no instance (L79 asks for a DAM_COST record), and EQ_OBJDAM has no term on either side (L94
sums over DAM_COST records; L110 over SUM_OBJ('OBJDAM',OBV), which L68 emptied), and an instance
with no variable term is not generated (G22).

GAMS: eqdamage.mod L79-110; with %DAMAGE% NO L75 and mod_equa.mod L209-210, v4.9.8.
"""
function eq_damage!(tm::TimesModel)
    damage_on(tm) || return 0
    damage_no(tm) && return 0        # eqdamage.mod L75 ($GOTO FINISH); mod_equa.mod L209-210, v4.9.8
    S(n) = gset(tm, n)
    P(n) = gparam(tm, n)
    cost, rtdam, rdcur, rtc = P("DAM_COST"), S("RTDAM"), S("RDCUR"), S("RTC")
    elast, step, size, tqty, coef = P("DAM_ELAST"), P("DAM_STEP"), P("DAM_SIZE"), P("DAM_TQTY"), P("DAM_COEF")
    dam_num = S("DAM_NUM")
    jl = [k[1] for k in S("J").keys]
    ordj = Dict(j => i for (i, j) in enumerate(jl))
    num_of = indexby(dam_num, (1, 2, 4))                                  # (r,c,bd) -> DAM_NUM(r,c,jj,bd)
    comts_of = indexby(S("COM_TS"), (1, 2))
    rc = S("RC")
    obj_pvt = P("OBJ_PVT")
    ub = dam_ub(tm)
    tx = eq_periods(tm)
    n = 0
    # EQ_DAMAGE
    for (r, t, c) in rtc.keys
        (t,) in tx || continue
        any(k -> k[1] == r && haskey(cost.values, (r, t, c, k[2])), rdcur.keys) || continue
        for sow in sow_rows(tm)   # %SOW% (L79)
            set_sow!(tm, sow)
            (r, t, c, swx(tm)) in rtdam || continue                          # RTDAM(RTC%SWX%) (L79)
            lhs, rhs = JuMP.AffExpr(0.0), JuMP.AffExpr(0.0)
            for bd in ("LO", "UP", "FX"), (_, _, jj, _) in get(num_of, (r, c, bd), NTuple{4,String}[])
                for j in jl
                    ordj[j] <= ordj[jj] <= 100 || continue                   # JSUBJ(JJ,J)
                    addterm!(lhs, GNum(1.0), tm, "VAR_DAM", r, t, c, bd, j)
                end
            end
            if !iszero(gv(step, (r, c, "FX"))) && (r, c) in rc
                en = haskey(elast.values, (r, c, "N"))
                for (_, _, s) in get(comts_of, (r, c), NTuple{3,String}[])
                    addterm!(rhs, gv(coef, (r, t, c, s)), tm, en ? "VAR_COMPRD" : "VAR_COMNET", r, t, c, s)
                end
            end
            gconstraint!(tm, eqtag(tm, "EQ_DAMAGE"), sowkey(tm, (r, t, c)), "E", lhs, rhs) === nothing || (n += 1)
        end
    end
    # EQ_OBJDAM
    for (r, cur) in rdcur.keys
        for sow in sow_rows(tm)   # %SOW% (L93)
            set_sow!(tm, sow)
            lhs = JuMP.AffExpr(0.0)
            for (rr, t, c) in rtc.keys
                rr == r || continue
                (!iszero(gv(step, (r, c, "FX"))) && haskey(cost.values, (r, t, c, cur))) || continue
                # L95, L106-107: the nodes WW with S_DAM_COST under STAGES; one pass with DAM_COST in a deterministic run
                nodes = tm.tags.stochastic ? dam_nodes_stc(tm, r, t, c, cur) : Tuple{String,GNum}[("", gv(cost, (r, t, c, cur)))]
                for (ww, dcost) in nodes
                    w = gv(obj_pvt, (r, t, cur)) * dcost
                    en = gv(elast, (r, c, "N"))
                    q = gv(tqty, (r, t, c))
                    if !iszero(q)
                        el = gv(elast, (r, c, "LO"))
                        for (_, _, jj, _) in get(num_of, (r, c, "LO"), NTuple{4,String}[]), j in jl
                            ordj[j] <= ordj[jj] <= 100 || continue
                            base = q - gv(size, (r, t, c, "FX")) / 2 - gv(size, (r, t, c, "LO")) * (ordj[jj] - ordj[j] + 0.5)
                            k = gpow(base, el) / gpow(q, el) + en
                            addterm_ww_stc!(lhs, k * w, tm, "VAR_DAM", (r, t, c, "LO", j), ww)
                            if !iszero(en)
                                u = dam_up(tm, ub, (r, t, c, "LO", j), ww)
                                isfinite(u) || throw(DomainError((r, t, c, "LO", j), "eqdamage.mod L97: VAR_DAM.UP is INF in EQ_OBJDAM"))
                                addconst!(lhs, en * GNum(u) * k * w)
                            end
                        end
                    end
                    addterm_ww_stc!(lhs, (1 + en) * w, tm, "VAR_DAM", (r, t, c, "FX", "1"), ww)
                    if !iszero(q)
                        eu = gv(elast, (r, c, "UP"))
                        for (_, _, jj, _) in get(num_of, (r, c, "UP"), NTuple{4,String}[]), j in jl
                            ordj[j] <= ordj[jj] <= 100 || continue
                            base = q + gv(size, (r, t, c, "FX")) / 2 + gv(size, (r, t, c, "UP")) * (ordj[j] - 0.5)
                            addterm_ww_stc!(lhs, (gpow(base, eu) / gpow(q, eu) + en) * w, tm, "VAR_DAM", (r, t, c, "UP", j), ww)
                        end
                    end
                end
            end
            rhs = obj_component_rhs(tm, objective_context(tm), r, cur, "OBJDAM")
            gconstraint!(tm, eqtag(tm, "EQ_OBJDAM"), sowkey(tm, (r, cur)), "E", lhs, rhs) === nothing || (n += 1)
        end
    end
    return n
end
