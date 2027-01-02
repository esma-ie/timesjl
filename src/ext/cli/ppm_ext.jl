# M1.7 change 8: the climate extension's switch, what of it is not translated, and its preprocessing.
#
# GAMS: initmty.mod L466, L476; init_ext.vda L129; ppm_ext.cli L10-71 (maindrv.mod L58), v4.9.8.
#
# Index sets: CM_ITEM and CG are COM_GRP, CM_VAR is CM_HISTS, LL and YEAR are ALLYEAR, T is MILESTONYR, ITEM the
# universe. `$x` is true for EPS and `NOT x` false (G3, G25), `$=` writes a nonzero or EPS value (G24, G41),
# `NOT a+b` is `NOT (a+b)` (G19), `OPTION a < b` takes the rightmost matching indices, `<=` the leftmost (G26, G45),
# `LL--ORD(LL)` is '0' (G31).

"""
    cli_yes(tm) -> Bool

`\$IFI '%CLI%' == YES`: the climate extension is loaded (initmty.mod L466 adds CLI to %EXTEND%). The test has quotes,
so YES counts in any case of letters but not with a blank or a tab beside it, nor with quotes of its own (G119).

# GAMS: initmty.mod L466, v4.9.8
"""
cli_yes(tm) = gif_equal("'" * gswitch(tm, "CLI", "%CLI%") * "'", "YES"; ci=true)

"""
    cli_exact(tm) -> Bool

`\$IF %CLI%==YES`, which tells capitals from small letters and has no quotes: init_ext.vda L129, equserco.mod L101,
eqdamage.mod L25 and L84. initmty.cli L10 sets the global CLI to YES, so only a run whose own `\$SET CLI yes` hides that
global (G62) loads the extension without these lines. With a blank beside YES the lines are compiled and the
extension is not loaded (`cli_yes`): GAMS stops there, and `init_ext_vda_unported` refuses the run.

# GAMS: initmty.cli L10; init_ext.vda L129; equserco.mod L101; eqdamage.mod L25, L84, v4.9.8
"""
cli_exact(tm) = gif_equal(gswitch(tm, "CLI", "%CLI%"), "YES")

"""
    cli_unported(tm) -> Vector{String}

What a CLI YES run meets that is not translated; empty without CLI. Each was part of the refusal of CLI YES
itself until M1.7 change 8:

- a stochastic run (STAGES, SENSIS, SPINES): coef_ext.cli L77, L87, L114-117, L184-185 and L196-202, equ_ext.cli
  under the SOW tags, sensis.stc and solve.stc;
- a stepped run (TIMESTEP): solve.stp L91 and L149, clearsol.stp L26;
- a damage quantity (DAM_BQTY, DAM_TQTY) of a climate variable (a member of CM_HISTS that is a commodity, and no
  commodity of the region), in a run with a DAM_COST: eqdamage.mod L25 puts the variable in RTC, and with a cost of its
  own L84 takes its level into EQ_DAMAGE. Without such a cost, and with DAMAGE NO, there is no term, but L25
  stands above the `\$GOTO FINISH` of L75 and asks for no cost: RTC still gets the variable, which pp_qack.mod L333
  reports with XTQA YES or DEBUG YES. With DAMAGE NO and a cost that is not zero, L30-69 write RTDAM and DAM_STEP for
  the variable, DAM_SIZE only where the quantity is not EPS, and DAM_ELAST only where the user gives one.
  `dam_prep!` has no L25, so these runs stop too. A variable already in RTC (a dump after L25) counts as one with a
  quantity: L38 may have removed the quantity itself.

A DAM_COST of a climate variable without a quantity does nothing in GAMS, and does not stop the run: L25 leaves it out
of RTC, and L30, L79 and L94 read the costs of RTC alone.

# GAMS: coef_ext.cli, equ_ext.cli, solve.stp, clearsol.stp, eqdamage.mod L25, L30, L38, L75, L79, L84, L94; pp_qack.mod
# L212-213, L333, v4.9.8
"""
function cli_unported(tm)
    out = String[]
    cli_yes(tm) || return out
    for n in ("STAGES", "SENSIS", "SPINES")
        switch_yes(tm.switches, n) && push!(out, "coef_ext.cli L77, L87, L114-117, L184-202 (CLI YES with $n YES)")
    end
    gswitch(tm, "TIMESTEP", "") == "" || push!(out, "solve.stp L91, L149, clearsol.stp L26 (CLI YES with TIMESTEP)")
    d = tm.data
    if cli_exact(tm) && (damage_on(tm) || dam_included(tm))              # $IF DEFINED DAM_COST (eqmain.mod L262)
        hists, com, rc = gset_opt(d, "CM_HISTS", 1), gset_opt(d, "COM", 1), gset_opt(d, "RC", 2)
        ks = [(k[1], k[3]) for keys_ in (gparam_opt(d, "DAM_TQTY", 3).keys, gset_opt(d, "RTC", 3).keys) for k in keys_]
        ks = unique!(sort!(append!(ks, gparam_opt(d, "DAM_BQTY", 2).keys)))
        for (r, c) in ks
            ((c,) in hists && (c,) in com && !((r, c) in rc)) &&
                push!(out, "eqdamage.mod L25, L84 (CLI YES with a damage quantity of the climate variable $c in $r)")
        end
    end
    return out
end

"""
    uc_cli_attr!(tm) -> tm

init_ext.vda L129: a user constraint with a climate term is a dynamic one of the kind 'CLI', for the regions of its
data. CM_VAR holds only the names initmty.cli gives CM_HISTS here (ppm_ext.cli L18 adds the user's own later).
The mark turns the constraint to the RHS direction (ppmain.mod L1167-1168), the only one with a climate term
(equserco.mod L101). GAMS leaves the term out, without a message, in five forms (D90):

1. UC_T_SUCC of the user (L1168 takes the mark away), unless a GROWTH on the RHS side (L1160), an attribute of UC_DYNT
   on either side (L1169) or ANNUL of NCAP (L1163) sets the direction, each for any kind of term;
2. a GROWTH on the LHS side, for any kind of term, with UC_T_EACH or UC_T_SUCC, also beside a GROWTH on the RHS side:
   L1160 sets the LHS direction and L1172 removes the RHS one;
3. a constraint summed over the periods (UC_T_SUM, or by default with a UC_RHSR or UC_RHS, L1147-1148): equserco.mod
   L27-50 has no climate term (equcwrap.mod L22, L24). A UC_T_EACH beside it has rows of its own, with the term;
4. a constraint with a timeslice level (UC_TSL): L1173 clears the direction (equcwrap.mod L42). With UC_T_SUCC the level
   is dropped (L1110), and 1 and 2 decide;
5. UC_T_EACH and UC_CLI only for gases of the user's own, which are not in CM_HISTS yet, so that there is no mark;
   an attribute on the RHS side, or a predefined name in the same constraint, brings the term back.

In a constraint summed over regions, one region with the RHS direction is enough for all.

    \$IF %CLI%==YES LOOP((UC_N,SIDE,R,LL,CM_VAR)\$UC_CLI(UC_N,SIDE,R,LL,CM_VAR),UC_ATTR(R,UC_N,'RHS','CLI','YES')=YES);

# GAMS: init_ext.vda L129; ppmain.mod L1110, L1147-1149, L1160-1173; equcwrap.mod L22-42; equserco.mod L27-50,
# L101, v4.9.8
"""
function uc_cli_attr!(tm)
    (cli_exact(tm) && !isempty(gparam_opt(tm.data, "UC_CLI", 5))) || return tm
    reg, side, hists = gset(tm, "REG"), gset(tm, "SIDE"), gset(tm, "CM_HISTS")
    attr = gmembers(tm, "UC_ATTR", 5)
    foreach(l -> register_uel!(tm.data, l), ("RHS", "CLI", "YES"))
    for k in keys(gparam(tm, "UC_CLI").values)
        ((k[2],) in side && (k[3],) in reg && (k[5],) in hists) && push!(attr, (k[3], k[1], "RHS", "CLI", "YES"))
    end
    gput!(tm, "UC_ATTR", attr)
    return tm
end

"The members of a one-index set in GAMS order, as labels."
cli_labels(tm, name) = String[k[1] for k in gset(tm, name).keys]

"""
    ppm_ext_cli!(tm) -> tm

ppm_ext.cli, after ppmain.mod and before ppm_ext.dsc and ppm_ext.vda (the order of %EXTEND%): the user's own gases,
the coupled concentrations CM_COUPLE, the life times, the missing forcing functions, and the calibration values and
constants the user did not give.

- L15-19: a commodity conversion CM_GHGMAP (or IRE_CCVT, where CM_GHGMAP has none) to a group that has a CM_PPM makes it
  an emission of the climate module (CM_EMIS, CM_HISTS). CM_USUBS is assigned over every CM_ITEM with such a conversion.
- L21-37: CM_COUPLE(CG,LL,CM_ITEM,'N') is the input; 'ATM' is made from it, for the gas itself or, when CG is a commodity,
  for the gases its CM_GHGMAP names. Pairs without 'ATM' lose their records.
- L22: UNCD7 is not cleared before, so the LOOP of L23 also runs over what the preprocessing left there, where that
  has the same shape; what it left is in the state.
- L40: fillparm.gms over the periods.
- L48-55: a gas with CM_LINFOR data and no CM_FORCMAP gets a forcing function of its own.
- L58-65: CM_CONST of a predefined variable is only a mark here (EPS: the user gave a history). With CALIBSET > 0 the
  defaults are those at %EOTIME%, put at the first milestone year; else those at '0', and the historical years.
  `LL(YEAR-2)` leaves out the last two elements of ALLYEAR, %EOTIME% and '0'.
- L67-70: GAMMA, CS and LAMBDA; LAMBDA is always GAMMA/CS in the end.

# GAMS: ppm_ext.cli L10-71, v4.9.8
"""
function ppm_ext_cli!(tm)
    u = cli_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    d = tm.data
    register_uel!(d, "")
    eotime = gswitch(tm, "EOTIME", "2200")
    allyear, T = cli_labels(tm, "ALLYEAR"), cli_labels(tm, "MILESTONYR")
    cgs = gset(tm, "COM_GRP")
    com, reg, rc = gset(tm, "COM"), gset(tm, "REG"), gset(tm, "RC")
    lim, box = gset(tm, "LIM"), gset(tm, "CM_BOX")
    hists, emis = gmembers(tm, "CM_HISTS", 1), gmembers(tm, "CM_EMIS", 1)
    ppm, stat0, decay = gvalues(tm, "CM_PPM", 1), gvalues(tm, "CM_STAT0", 2), gvalues(tm, "CM_DECAY", 2)
    gput!(tm, "CM_REBOX", Set([("CM-ATM", "ATM"), ("CM-UP", "UP"), ("CM-LO", "LO")]))          # L12

    # --- user-defined emissions (L15-19) ------------------------------------------------------------
    # L15: CM_GHGMAP(R,COM,C)$(NOT CM_GHGMAP(R,COM,C)) $= IRE_CCVT(R,COM,R,C)
    ghg = gvalues(tm, "CM_GHGMAP", 3)
    for ((r1, c1, r2, c2), x) in gparam_opt(d, "IRE_CCVT", 4).values
        (r1 == r2 && (r1,) in reg && !haskey(ghg, (r1, c1, c2))) && (ghg[(r1, c1, c2)] = x)
    end
    gput!(tm, "CM_GHGMAP", ghg)
    # L16: CM_USUBS(CM_ITEM)$SUM(RC(R,COM)$CM_GHGMAP(R,COM,CM_ITEM),1) = CM_PPM(CM_ITEM)
    usubs = Set{Tuple{String}}((i,) for (r, c, i) in keys(ghg) if (r, c) in rc && haskey(ppm, (i,)))
    # L17: OPTION CLEAR=UNCD1; UNCD1(CM_USUBS) = CM_HISTS(CM_USUBS)
    uncd1 = intersect(usubs, hists)
    union!(hists, usubs)                                                # L18
    union!(emis, usubs)                                                 # L19
    gput!(tm, "CM_HISTS", hists)

    # --- coupled agents (L21-37) --------------------------------------------------------------------
    couple = gvalues(tm, "CM_COUPLE", 4)
    filter!(kv -> kv[1][4] != "ATM", couple)                            # L21
    # L22: UNCD7(CG,LL--ORD(LL),CM_ITEM,LIM(CM_Q),'','','')$CM_COUPLE(CG,LL,CM_ITEM,CM_Q) = YES
    uncd7 = gmembers(tm, "UNCD7", 7)
    for k in keys(couple)
        (k[4],) in lim && push!(uncd7, (k[1], "0", k[3], k[4], "", "", ""))
    end
    gput!(tm, "UNCD7", uncd7)
    # L23-27: LOOP(UNCD7(CG,LL,CM_ITEM,L('N'),'','',''), IF(CM_EMIS(CG), ...; ELSE LOOP((RC(R,C(CG)),CM_VAR)$(...), ...)))
    histl = cli_sorted(tm, hists)
    copyq!(to, from, item, q1, q2) = for y in allyear
        x = gv(couple, (from, y, item, q2))
        iszero(x) || gassign!(couple, (to, y, item, q1), x)
    end
    cmq = cli_labels(tm, "CM_Q")
    for (cg, ll, item, l, a, b, c) in gset(tm, "UNCD7").keys
        (l == "N" && a == b == c == "" && (cg,) in cgs && (item,) in cgs && ll in allyear) || continue
        if (cg,) in emis
            copyq!(cg, cg, item, "ATM", "N")
        elseif (cg,) in com
            for (r, c1) in rc.keys, v in histl
                (c1 == cg && haskey(ghg, (r, cg, v)) && (v,) in emis) || continue
                copyq!(v, cg, item, "ATM", "N")
                foreach(q -> copyq!(v, cg, item, q, q), cmq)
            end
        end
    end
    coupmap = project(keys(couple), (1, 3, 4))                          # L28: OPTION CM_COUPMAP <= CM_COUPLE
    filter!(kv -> kv[1][4] != "N" && (kv[1][1], kv[1][3], "ATM") in coupmap, couple)          # L29-30
    gput!(tm, "CM_COUPMAP", coupmap)
    usubs = project(coupmap, (2,))                                      # L31: OPTION CM_USUBS < CM_COUPMAP
    for (i,) in usubs                                                   # L32-37
        haskey(ppm, (i,)) || (ppm[(i,)] = 1.0)
        haskey(stat0, (i, "LIFE")) || (stat0[(i, "LIFE")] = 1.0)
        if !((i,) in uncd1 || haskey(decay, (i, "ATM")))
            decay[(i, "ATM")] = 1.0
            for v in histl, t in T
                (v, i, "ATM") in coupmap && (couple[(v, t, i, "FX")] = 1.0)
            end
        end
        push!(emis, (i,))
    end
    gput!(tm, "CM_EMIS", emis)
    gput!(tm, "CM_PPM", ppm)
    gput!(tm, "CM_DECAY", decay)
    gput!(tm, "CM_COUPLE", couple)
    # L39-40: $SET RESET 0; fillparm CM_COUPLE CG1 'CG,CM_Q' ",'0','0','0','0'" T YES '>=0'
    st = InterpState(tm)
    fillparm!(st, "CM_COUPLE", "CG1", "CG,CM_Q", ["0", "0", "0", "0"], T, k -> true, (f, k) -> f >= 0)
    put_interp_scratch!(st)

    # --- statistics (L43-45) ------------------------------------------------------------------------
    stats = gvalues(tm, "CM_STATS", 3)
    for (k, x) in collect(stats)
        ((k[1],) in hists && k[3] == "N") && (stats[(k[1], k[2], "ATM")] = x)                  # L43
    end
    for (k, x) in collect(stats)
        (uppercase(k[1]) == "DELTA" && (k[3],) in box) && (stats[("FORCING", k[2], k[3])] = x)  # L44
    end
    gput!(tm, "CM_STATS", stats)
    for (v,) in hists                                                   # L45
        x = gv(decay, (v, "UP"))
        x.v > 0 && gassign!(stat0, (v, "LIFE"), GNum(1) / x)
    end
    gput!(tm, "CM_STAT0", stat0)

    # --- missing forcing functions (L48-55) ---------------------------------------------------------
    uncd1 = project(keys(gvalues(tm, "CM_LINFOR", 3)), (2,))             # L48-49
    forcmap = gmembers(tm, "CM_FORCMAP", 2)
    usubs = project(forcmap, (2,))                                      # L50
    for e in emis                                                       # L51: CM_USUBS(CM_EMIS) = NOT CM_USUBS(CM_EMIS)
        e in usubs ? delete!(usubs, e) : push!(usubs, e)
    end
    intersect!(usubs, uncd1)                                            # L52: CM_USUBS(CM_USUBS) = UNCD1(CM_USUBS)
    delete!(usubs, ("CO2-GTC",))                                        # L53
    foreach(((i,),) -> push!(forcmap, (i, i)), usubs)                   # L54
    gput!(tm, "CM_FORCMAP", forcmap)
    gput!(tm, "CM_OFOR", union!(gmembers(tm, "CM_OFOR", 1), usubs))     # L55
    gput!(tm, "CM_USUBS", usubs)
    gput!(tm, "UNCD1", uncd1)

    # --- calibration values and constants (L58-71) ----------------------------------------------------
    const_ = gvalues(tm, "CM_CONST", 1)
    predef = gset(tm, "CM_PREDEF")
    hist = gvalues(tm, "CM_HISTORY", 2)
    filter!(kv -> !(kv[1] in predef), const_)                           # L58
    for (y, v) in keys(hist)                                            # L59
        (v,) in hists && (const_[(v,)] = 0.0)
    end
    cst(n) = gv(const_, (n,))
    dflt = gparam(tm, "CM_DEFAULT")
    at = cst("CALIBSET").v > 0 ? eotime : "0"
    given = Set(keys(const_))
    for ((y, i), x) in dflt.values                                      # L61, L64
        (y == at && !((i,) in given) && !((i,) in predef)) && (const_[(i,)] = x)
    end
    if at == "0"                                                        # L65: CM_HISTORY(LL(YEAR-2),...) $= CM_DEFAULT(LL,CM_HISTS)
        years = Set(allyear[1:max(end-2, 0)])
        for ((y, i), x) in dflt.values
            (y in years && (i,) in predef && (i,) in hists && !haskey(const_, (i,))) && (hist[(y, i)] = x)
        end
    else                                                                # L62: CM_HISTORY(LL(MIYR_1),...) $= CM_DEFAULT(YEAR,CM_HISTS)
        for ((y, i), x) in dflt.values, m in cli_labels(tm, "MIYR_1")
            (y == at && (i,) in predef && (i,) in hists && !haskey(const_, (i,))) && (hist[(m, i)] = x)
        end
    end
    gput!(tm, "CM_HISTORY", hist)
    three = GNum(3)
    cst("GAMMA").v == 0 && gassign!(const_, ("GAMMA",), 5.5 * log(2))   # L67
    if cst("CS").v == 0                                                 # L68-69
        cst("LAMBDA").v == 0 && gassign!(const_, ("LAMBDA",), cst("GAMMA") / three)
        gassign!(const_, ("CS",), cst("GAMMA") / cst("LAMBDA"))
    end
    gassign!(const_, ("LAMBDA",), cst("GAMMA") / cst("CS"))             # L70
    # L71: E('0')=0; IF(CM_CONST('EXT-EOH') EQ 0, CM_CONST('EXT-EOH')=SMAX(LL$E(LL),E(LL)))
    E = gvalues(tm, "E", 1)
    delete!(E, ("0",))
    gput!(tm, "E", E)
    cst("EXT-EOH").v == 0 && gassign!(const_, ("EXT-EOH",), maximum(values(E)))
    gput!(tm, "CM_CONST", const_)
    return tm
end

"The labels of a set of one-label tuples in GAMS order."
cli_sorted(tm, s) = String[k[1] for k in gams_sort!(collect(s), tm.data)]
