# M1.7 change 7: mod_vars.abs, the ABS extension's variables and bounds (maindrv.mod L78, after
# mod_vars.mod with prepret.dsc and powerflo.vda).
#
# GAMS: mod_vars.abs L10-49, v4.9.8. VAR_RLD (L13) is declared by mod_vars.mod L56 too; the
# equations are declared where eq_bs.jl makes them; L51-54, compiled as %OBMAC% is YES, are macro names for the spines (SPINES is refused).

"The variables of mod_vars.abs L11-12, both positive (VAR_RLD, L13, is in MOD_VARS)."
const ABS_VARS = VariableSpec[
    VariableSpec("VAR_COMLV", ["CLVT", "R", "YEAR", "C", "S"], true, "Commodity levels (mod_vars.abs L11)", 11),
    VariableSpec("VAR_BSPRS", ["R", "YEAR", "T", "P", "C", "S", "L"], true, "Balancing services (mod_vars.abs L12)", 12),
]

"Declare the variables of the ABS extension in the model's variable store (once)."
function abs_vars!(tm)
    for spec in ABS_VARS
        haskey(tm.vars.families, spec.name) && continue
        tm.vars.families[spec.name] = VarFamily(spec)
        push!(tm.vars.order, spec.name)
    end
    return tm
end

"""
    mod_vars_abs!(tm) -> tm

The data statements of mod_vars.abs:

    BS_CAPACT(R)\$(NOT BS_CAPACT(R)) = MAX(0,SMAX(RP_STD(R,P)\$GR_GENMAP(R,P,'SI'),PRC_CAPACT(R,P)));      (L39)
    BS_CAPACT(R)\$(NOT BS_CAPACT(R)) = MAX(0,SMAX(BS_SUPP(RP_STD(R,P)),PRC_CAPACT(R,P)));                 (L40)
    RPT_OPT('RATE','1')\$(RPT_OPT('RATE','1')<=0)=SMAX(R,BS_CAPACT(R))\$(RPT_OPT('RATE','1')=0);          (L42)
    BS_BNDPRS(RTP,C,S,BDNEQ)\$=BS_BNDPRS(RTP,C,S,'FX');                                                  (L45)
    BS_BNDPRS(RTP,C,S,'N')\$SUM(BDNEQ\$BS_BNDPRS(RTP,C,S,BDNEQ),1) = 1;                                   (L46)

The bounds (L41, L47-49) are `bnd_abs!`.

GAMS: mod_vars.abs L39-46, v4.9.8.
"""
function mod_vars_abs!(tm)
    rp_std, supp = gset(tm, "RP_STD").keys, gset(tm, "BS_SUPP").members
    genmap, unit = gparam(tm, "GR_GENMAP").values, gparam(tm, "PRC_CAPACT")
    regs = [k[1] for k in gset(tm, "REG").keys]
    capact = gvalues(tm, "BS_CAPACT", 1)
    for member in (k -> haskey(genmap, (k..., "SI")), k -> k in supp), r in regs       # L39, L40
        haskey(capact, (r,)) && continue
        gassign!(capact, (r,), gmax(GZERO, gsmax([gv(unit, k) for k in rp_std if k[1] == r && member(k)])))
    end
    gput!(tm, "BS_CAPACT", capact)
    rpt = gvalues(tm, "RPT_OPT", 2)                                                    # L42
    x = gv(rpt, ("RATE", "1")).v
    x <= 0 && gassign!(rpt, ("RATE", "1"), gif(gsmax([gv(capact, (r,)) for r in regs]), x == 0))
    gput!(tm, "RPT_OPT", rpt)
    bnd, rtp = gvalues(tm, "BS_BNDPRS", 6), gset(tm, "RTP").members                    # L45, L46
    for (k, y) in collect(bnd)
        (k[6] == "FX" && (k[1], k[2], k[3]) in rtp) && foreach(b -> bnd[(k[1:5]..., b)] = y, ("LO", "UP"))
    end
    for k in collect(keys(bnd))
        (k[6] in ("LO", "UP") && (k[1], k[2], k[3]) in rtp) && (bnd[(k[1:5]..., "N")] = 1.0)
    end
    gput!(tm, "BS_BNDPRS", bnd)
    return tm
end

"""
    bnd_abs!(bt, tm) -> bt

The bounds of mod_vars.abs:

    %VAR%_COMLV.LO('DET',RTCS_VARC(R,T,C,S)%SOW%) \$= BS_RTCS('EXOGEN',R,T,C,S)*BS_CAPACT(R);              (L41)
    LOOP((L(BDUPX),BD)\$(BDSIG(L)*BDSIG(BD)<0),                                                          (L47)
      %var%_bsprs.LO(r,t,t,p,c,s,l%SOW%)\$(RTP(R,T,P)\$BS_COMTS(R,C,S)) \$= BS_BNDPRS(R,T,P,C,S,BD);        (L48)
      %var%_bsprs.UP(r,t,t,p,c,s,l%SOW%)\$(RTP(R,T,P)\$BS_COMTS(R,C,S)) \$= BS_BNDPRS(R,T,P,C,S,L));        (L49)

The loop has one pass, L = 'UP' and BD = 'LO' (BDSIG(FX) = 0): the bounds are on the slack
VAR_BSPRS(..,'UP') of EQ_BS26. Nothing between mod_vars.abs and the SOLVE changes the data they are
read from, so they are made with the other bounds.

GAMS: mod_vars.abs L41, L47-49, v4.9.8.
"""
function bnd_abs!(bt::BoundTable, tm::TimesModel)
    abs_on(tm) || return bt
    abs_vars!(tm)
    varc, capact = gset(tm, "RTCS_VARC").members, gparam(tm, "BS_CAPACT")
    rtcs = gparam(tm, "BS_RTCS")
    for (x, r, t, c, s) in rtcs.keys
        (x == "EXOGEN" && (r, t, c, s) in varc) || continue
        setbound_if!(bt, tm, "VAR_COMLV", ("DET", r, t, c, s), :lo, gv(rtcs, (x, r, t, c, s)) * gv(capact, (r,)); sw=:sow)
    end
    T, rtp, comts = gset(tm, "MILESTONYR"), gset(tm, "RTP"), gset(tm, "BS_COMTS")
    bnd = gparam(tm, "BS_BNDPRS")
    for (r, t, p, c, s, b) in bnd.keys
        (b in ("LO", "UP") && (t,) in T && (r, t, p) in rtp && (r, c, s) in comts) || continue
        setbound_if!(bt, tm, "VAR_BSPRS", (r, t, t, p, c, s, "UP"), b == "LO" ? :lo : :up, gv(bnd, (r, t, p, c, s, b)); sw=:sow)
    end
    return bt
end
