# M1.3 change 74d: the bounds of a stochastic model, the lines of bndmain.mod and its includes that
# only a run with STAGES YES has. The statements both modes share are in src/model/bndmain.jl, where
# change 73 gave them their SOW tags.
#
# GAMS (v4.9.8), for a model whose SOW tags are the stochastic ones (`tm.tags.stochastic`: %STAGES%
# is exactly YES, the case-exact `$IF %STAGES%==YES` of these lines):
# - bnd_set.mod L29-33, the uncertain bounds S_%3: `bnd_cap_stc!`. Of the four parameters
#   bndmain.mod passes (L46 NCAP_BND, L52 CAP_BND, L57 COM_BNDNET, L58 COM_BNDPRD) only S_CAP_BND is
#   declared (initmty.stc L43); for the others L30 (`$IF NOT DECLARED S_%3 $EXIT`) leaves the file.
# - bnd_cum.mod L9: %SW1% is `S_` and %SW2% is `,'1',SOW`. So every statement written with them (L12,
#   L16, L23-24, L30, L31, L38, L39-40) works on S_FLO_CUM and S_COM_CUM IN THE PLACE OF FLO_CUM and
#   COM_CUM, which keep only their 'N' statements (L13-14, L19-20, L27-28, L34-35). The deterministic
#   limits reach the bounds through stages.stc, which copies them to stage 1 of each SOW (fillsow.stc
#   L39 and L44). `bnd_cum_stc!` is the bounds, `bnd_cum_data_stc!` the data statements.
# - bnd_ucw.mod L12 and bnd_ucv.mod L29-31, L48-54: the slack variables of the user constraints, with
#   the period shifted by SUC_L and the uncertain right-hand sides S_UC_RHS*: `bnd_ucw_stc!`.
# - bnd_ucv.mod L37-43 and bnd_ucw.mod L23-25, the count of the deviation bounds of a tradeoff run
#   (CNT, SW_PHASE, SW_PARM), in a SENSIS run too (`$IFI`): `bnd_ucw_data_stc!`.
#
# Not here:
# - bnd_ucv.mod L56-75 (included from solve.stc L77 and sensis.stc L20 with %10 = I) and L77-96 (from
#   solve.stc L43 with %10 = M), the deviation bounds set between the solves of a tradeoff run, and the
#   bounds solve.stc writes itself (L45-46, L97-98): the solve loops, change 76;
# - sensis.stc L20-27, the uncertain bounds of a SENSIS run, set for each SOW before its solve (the user
#   constraints L20, S_CAP_BND L21, S_FLO_CUM and S_COM_CUM L23-27);
# - solve.stp L69 and L186-191, which change S_CAP_BND, S_FLO_CUM and S_COM_CUM in the steps of a
#   stepped run with STAGES YES (L36: %SW1% is `S_`).
#
# The data statements are called from the steps that run bndmain.mod's data statements
# (`bnd_cum_data!`, `bnd_ucw_data!`, src/model/qack_prep.jl). GAMS's pre-solve dump already holds
# their results.

"""
    bnd_cap_stc!(bt, tm) -> bt

The uncertain bounds on the installed capacity, after the deterministic ones of bnd_set.mod L23-25
(bndmain.mod L52 with %SWT% `\$SW_T(T,SOW)`, L42):

    VAS_CAP.LO(RTP(R,T,P),SOW)\$SW_T(T,SOW) \$= S_CAP_BND(R,T,P,'LO','1',SOW);      (.UP, then .FX)

`\$=` assigns where the value is nonzero or EPS, so a SOW without a record keeps the deterministic
bound. bndmain.mod L51 (LO no higher than UP) changes CAP_BND only.

GAMS: bnd_set.mod L29-33; bndmain.mod L42, L52, v4.9.8.
"""
function bnd_cap_stc!(bt, tm)
    tm.tags.stochastic || return bt
    s = gparam_opt(tm.data, "S_CAP_BND", 6)
    t_set, rtp = gset(tm, "MILESTONYR"), gset(tm, "RTP")
    for (bd, which) in BD_WHICH, k in s.keys
        (r, t, p, b, j, w) = k
        (b == bd && j == "1" && (t,) in t_set && (r, t, p) in rtp && w in tm.tags.sows && w in sw_rows(tm, t)) || continue
        setbound_if!(bt, tm, vartag(tm, "VAR_CAP"), (r, t, p, w), which, gv(s, k))
    end
    return bt
end

"""
    bnd_cum_stc!(bt, tm) -> bt

The bounds of the cumulative variables from the uncertain limits, in the place of those from FLO_CUM
and COM_CUM:

    VAS_CUMFLO.LO(R,P,C,YEAR,LL,SOW)\$S_FLO_CUM(R,P,C,YEAR,LL,'LO','1',SOW) =
      S_FLO_CUM(R,P,C,YEAR,LL,'LO','1',SOW)*(1/%CUFSCAL%)*(FLO_CUM(R,P,C,YEAR,LL,'N')+1);              (.UP alike)
    VAS_CUMCOM.LO(R,C,%1,YEAR,LL,SOW)\$S_COM_CUM(R,%1,YEAR,LL,C,'LO','1',SOW) =
      S_COM_CUM(R,%1,YEAR,LL,C,'LO','1',SOW)*(1/%CUCSCAL%)*(COM_CUM(R,%1,YEAR,LL,C,'N')+1);            (.UP alike)

with the tables as stored, after bnd_cum.mod L12-38 (`bnd_cum_data_stc!`, `bnd_cum_data!`). The
modifier 'N' stays the deterministic one: it has no SOW.

GAMS: bnd_cum.mod L9, L23-24, L39-40, v4.9.8 (%1 is COM_VAR, bndmain.mod L64).
"""
function bnd_cum_stc!(bt, tm)
    tm.tags.stochastic || return bt
    allyear, sows = gset(tm, "ALLYEAR"), tm.tags.sows
    ok(b, j, w, y, ll) = b in ("LO", "UP") && j == "1" && w in sows && (y,) in allyear && (ll,) in allyear
    s, flo = gparam_opt(tm.data, "S_FLO_CUM", 8), gparam(tm, "FLO_CUM")                          # L23-24
    scal = GNum(1 / parse(Float64, gswitch(tm, "CUFSCAL", "10")))
    for k in s.keys
        (r, p, c, y, ll, b, j, w) = k
        ok(b, j, w, y, ll) || continue
        setbound!(bt, tm, vartag(tm, "VAR_CUMFLO"), (r, p, c, y, ll, w), b == "LO" ? :lo : :up,
                  gv(s, k) * scal * (gv(flo, (r, p, c, y, ll, "N")) + 1))
    end
    s, com = gparam_opt(tm.data, "S_COM_CUM", 8), gparam(tm, "COM_CUM")                          # L39-40
    scal = GNum(1 / parse(Float64, gswitch(tm, "CUCSCAL", "1000")))
    for k in s.keys
        (r, v, y, ll, c, b, j, w) = k
        (v in ("NET", "PRD") && ok(b, j, w, y, ll)) || continue
        setbound!(bt, tm, vartag(tm, "VAR_CUMCOM"), (r, c, v, y, ll, w), b == "LO" ? :lo : :up,
                  gv(s, k) * scal * (gv(com, (r, v, y, ll, c, "N")) + 1))
    end
    return bt
end

"""
    bnd_cum_flo_stc(tm) -> Dict

S_FLO_CUM after the statements bnd_cum.mod makes on it in the place of FLO_CUM, for stage '1' and the
members of SOW:

    S_FLO_CUM(R,P,C,YEAR,LL,BD,'1',SOW)\$((S_FLO_CUM(..,BD,'1',SOW) LT 0)\$S_FLO_CUM(..,BD,'1',SOW)) = 0;      (L12)
    S_FLO_CUM(R,P,C,YEAR,LL,BD,'1',SOW)\$S_FLO_CUM(..,'FX','1',SOW) = S_FLO_CUM(..,'FX','1',SOW)\$BDNEQ(BD);   (L16)

The records of the later stages stay as they are; no bound reads them.

GAMS: bnd_cum.mod L9, L12, L16, v4.9.8.
"""
function bnd_cum_flo_stc(tm)
    tab = gvalues(tm, "S_FLO_CUM", 8)
    allyear, sows = gset(tm, "ALLYEAR"), tm.tags.sows
    ctl(k) = (k[4],) in allyear && (k[5],) in allyear && k[6] in ("LO", "FX", "UP") && k[7] == "1" && k[8] in sows
    filter!(((k, x),) -> !(ctl(k) && x < 0), tab)                               # L12
    for (k, x) in [(k, gv(tab, k)) for k in keys(tab) if ctl(k) && k[6] == "FX"]   # L16
        foreach(b -> gassign!(tab, (k[1:5]..., b, k[7], k[8]), b == "FX" ? GZERO : x), ("LO", "FX", "UP"))
    end
    return tab
end

"""
    bnd_cum_com_stc(tm) -> Dict

S_COM_CUM after the statements bnd_cum.mod makes on it in the place of COM_CUM, for stage '1' and the
members of SOW (%1 is the set COM_VAR):

    S_COM_CUM(R,%1,YEAR,LL,C,BD,'1',SOW)\$S_COM_CUM(..,'FX','1',SOW) = S_COM_CUM(..,'FX','1',SOW)\$BDNEQ(BD);   (L30)
    S_COM_CUM(RC_CUMCOM(R,%1,LL,YEAR,C),BD,'1',SOW)\$(YEARVAL(LL)>MIYR_VL) = EPS;                              (L31)
    S_COM_CUM(RC_CUMCOM(R,%1,YEAR,LL,C),L('LO'),'1',SOW)\$(NOT S_COM_CUM(RC_CUMCOM,L,'1',SOW)) = -INF\$SUM(..);  (L38)

L31 also takes the ranges that start after the horizon out of RC_CUMCOM, before L38. It is the
one statement of the line without a tag, and `bnd_cum_com` (bndmain.jl) makes it in both modes; here
it is applied to a copy, so this function reads RC_CUMCOM as it stood before bnd_cum.mod. The SUM of
L38 has no SOW: `cum_com_neg` (bndmain.jl).

GAMS: bnd_cum.mod L9, L30-31, L38, v4.9.8.
"""
function bnd_cum_com_stc(tm)
    tab = gvalues(tm, "S_COM_CUM", 8)
    allyear, sows = gset(tm, "ALLYEAR"), tm.tags.sows
    yearval, miyr_vl = gparam(tm, "YEARVAL"), gv(gparam(tm, "MIYR_VL"), ()).v
    ctl(k) = k[2] in ("NET", "PRD") && (k[3],) in allyear && (k[4],) in allyear && k[7] == "1" && k[8] in sows
    for (k, x) in [(k, gv(tab, k)) for k in keys(tab) if ctl(k) && k[6] == "FX"]   # L30
        foreach(b -> gassign!(tab, (k[1:5]..., b, k[7], k[8]), b == "FX" ? GZERO : x), ("LO", "FX", "UP"))
    end
    for k in gset(tm, "RC_CUMCOM")
        (r, v, y, ll, c) = k
        v in ("NET", "PRD") || continue
        if gv(yearval, (y,)).v > miyr_vl                                        # L31; the range leaves RC_CUMCOM
            foreach(w -> foreach(b -> gassign!(tab, (k..., b, "1", w), GEPS), ("LO", "FX", "UP")), sows)
        elseif cum_com_neg(tm, v, r, c)                                         # L38
            foreach(w -> haskey(tab, (k..., "LO", "1", w)) || (tab[(k..., "LO", "1", w)] = -Inf), sows)
        end
    end
    return tab
end

"""
    bnd_cum_data_stc!(tm) -> tm

The data statements of bnd_cum.mod on the uncertain cumulative limits (`bnd_cum_flo_stc`,
`bnd_cum_com_stc`). To be called before `bnd_cum_data!` stores RC_CUMCOM: L31 reads it before it
changes it. Nothing without the stochastic tags. A second call changes nothing while RC_CUMCOM is the
same. Once `bnd_cum_data!` has stored RC_CUMCOM without the ranges that start after the horizon, a
second pass finds their EPS under FX and clears it (L30), as GAMS would if it included the file again.

GAMS: bnd_cum.mod L9-38, v4.9.8.
"""
function bnd_cum_data_stc!(tm)
    tm.tags.stochastic || return tm
    Reference.has_symbol(tm.data.dump, "S_FLO_CUM") && gput!(tm, "S_FLO_CUM", bnd_cum_flo_stc(tm))
    Reference.has_symbol(tm.data.dump, "S_COM_CUM") && gput!(tm, "S_COM_CUM", bnd_cum_com_stc(tm))
    return tm
end

"""
The six includes of bnd_ucv.mod (bnd_ucw.mod L15-20): the variable, its right-hand side parameter, the
number of indexes of the parameter, and for a parameter's index (without the bound type) the variable's
index, the region (`nothing`: `LOOP(R, ...)`), the constraint and the period (`nothing`: none).
"""
const UCV_STC = (("VAR_UC", "UC_RHS", 2, k -> ((k[1],), nothing, k[1], nothing)),
                 ("VAR_UCR", "UC_RHSR", 3, k -> ((k[2], k[1]), k[1], k[2], nothing)),
                 ("VAR_UCT", "UC_RHST", 3, k -> ((k[1], k[2]), nothing, k[1], k[2])),
                 ("VAR_UCRT", "UC_RHSRT", 4, k -> ((k[2], k[1], k[3]), k[1], k[2], k[3])),
                 ("VAR_UCTS", "UC_RHSTS", 4, k -> ((k[1], k[2], k[3]), nothing, k[1], k[2])),
                 ("VAR_UCRTS", "UC_RHSRTS", 5, k -> ((k[2], k[1], k[3], k[4]), k[1], k[2], k[3])))

"""
    bnd_ucw_stc!(bt, tm) -> bt

The bounds of the user-constraint slack variables in a stochastic run, in the place of the
deterministic statements of `bnd_ucw!`. For each of the six families, with
`VAS_UCRT` as the example:

    VAS_UCRT.LO(UC_N,R,TT(T-SUC_L(R,UC_N)),SOW)\$(UC_ON(R,UC_N)*UC_T_EACH(R,UC_N,TT)\$SW_T(T,SOW)) \$=
      UC_RHSRT(R,UC_N,TT,'LO');                                        (then .UP, .FX; bnd_ucv.mod L29-31)
    IF(SW_PHASE NE -2, VAS_UCRT.LO(.. as above ..) \$= S_UC_RHSRT(R,UC_N,TT,'LO','1',SOW); );     (L48-54)

- The families with a period have `TT(T-SUC_L(R,UC_N))` at the period's place (%13, bnd_ucw.mod L12):
  TT is the period of the variable and of the right-hand side, T the milestone SUC_L after it (G90).
  SUC_L is 1 for a dynamic constraint of the LHS type and 0 otherwise (stages.stc L22). So the SOWs
  are those alive in the period after TT for such a constraint, and there is no bound in the last
  period. VAS_UC and VAS_UCR take every member of SOW.
- The families without a region are inside `LOOP(R, ...)`: a SOW gets the bound when any region with
  the constraint on gives it. The value has no region, so the order of the regions does not matter.
- UC_T_EACH holds UC_T_SUCC here (bnd_ucw.mod L14).
- The uncertain values come second and overwrite the deterministic ones, SOW by SOW.

GAMS: bnd_ucw.mod L12-20, bnd_ucv.mod L27-32, L45-54; bndmain.mod L42, L69, v4.9.8.
"""
function bnd_ucw_stc!(bt, tm)
    tm.tags.stochastic || return bt
    regs = [k[1] for k in gset(tm, "REG").keys]
    uc_on = gset(tm, "UC_ON")
    t_each = union(Set(gset(tm, "UC_T_EACH").keys), Set(gset(tm, "UC_T_SUCC").keys))   # bnd_ucw.mod L14
    ts = [k[1] for k in gset(tm, "MILESTONYR").keys]
    pos = Dict(t => i for (i, t) in enumerate(ts))
    suc_l = gparam_opt(tm.data, "SUC_L", 2)
    "The SOWs of the statement's condition for constraint n, region r (`nothing`: any) and period tt (`nothing`: none)."
    function sows(r, n, tt)
        out = Set{String}()
        for rr in (r === nothing ? regs : (r,))
            (rr in regs && (rr, n) in uc_on) || continue
            tt === nothing && return Set(tm.tags.sows)                          # $UC_ON(R,UC_N): every SOW
            (haskey(pos, tt) && (rr, n, tt) in t_each) || continue
            i = pos[tt] + glead(gv(suc_l, (rr, n)).v)                           # TT(T-SUC_L(R,UC_N)): T is SUC_L after TT
            i <= length(ts) && union!(out, sw_rows(tm, ts[i]))                  # $SW_T(T,SOW)
        end
        return intersect!(out, tm.tags.sows)
    end
    uncertain = gscalar(tm, "SW_PHASE") != -2                                   # L48
    for (var, par, n, split) in UCV_STC
        vas = vartag(tm, var)
        p, s = gparam(tm, par), gparam_opt(tm.data, "S_" * par, n + 2)
        for (bd, which) in BD_WHICH, k in p.keys                                # L29-31
            k[n] == bd || continue
            key, r, u, tt = split(k)
            foreach(w -> setbound_if!(bt, tm, vas, (key..., w), which, gv(p, k)), sort!(collect(sows(r, u, tt))))
        end
        uncertain || continue
        for (bd, which) in BD_WHICH, k in s.keys                                # L50-52
            (k[n] == bd && k[n+1] == "1") || continue
            key, r, u, tt = split(k)
            k[n+2] in sows(r, u, tt) && setbound_if!(bt, tm, vas, (key..., k[n+2]), which, gv(s, k))
        end
    end
    return bt
end

"""
    bnd_ucw_data_stc!(tm) -> tm

Whether a tradeoff run (S_UCOBJ; SW_PHASE -9 from stages.stc L56) has a deviation bound: CNT counts
the 'N' right-hand sides that are not negative, deterministic and uncertain, over the six families
(bnd_ucv.mod L40-43), and sets the phase:

    IF(SW_PHASE EQ -9,
      CNT\$((SW_PARM GT 0)\$CNT) = EPS;                            (bnd_ucw.mod L24, `\$IF %STAGES%==YES`)
      SW_PHASE=-1; SW_PARM = (-2+4\$(CNT GT 0))\$CNT;);            (L23, L25, `\$IFI`)

So with no deviation bound SW_PARM becomes 0; with one it becomes 2, or -2 in a STAGES run whose
SW_PARM was above 0 (the EPS counts as true in `\$CNT` but is not above 0). L23 and L25 and the
count are also in a SENSIS run (`stages_yes`). Nothing when SW_PHASE is not -9. To be called after
`bnd_ucw_data!`, which sets CNT to 0 (L13).

GAMS: bnd_ucv.mod L37-43, bnd_ucw.mod L23-25, v4.9.8.
"""
function bnd_ucw_data_stc!(tm)
    (stages_yes(tm) && var_uc(tm) && gscalar(tm, "SW_PHASE") == -9) || return tm
    reg, t_set, sow = gset(tm, "REG"), gset(tm, "MILESTONYR"), gset_opt(tm.data, "SOW", 1)
    cnt = gv(gparam_opt(tm.data, "CNT", 0), ())
    for (_, par, n, split) in UCV_STC
        function counts(p, k)                                                   # `(x GE 0)$x`: EPS counts
            _, r, _, tt = split(k)
            return k[n] == "N" && (r === nothing || (r,) in reg) && (tt === nothing || (tt,) in t_set) && gv(p, k).v >= 0
        end
        p, s = gparam(tm, par), gparam_opt(tm.data, "S_" * par, n + 2)
        cnt += count(k -> counts(p, k), p.keys)                                 # L41
        cnt += count(k -> counts(s, k) && k[n+1] == "1" && (k[n+2],) in sow, s.keys)   # L42: W is SOW (initsys.mod L110)
    end
    (tm.tags.stochastic && gscalar(tm, "SW_PARM") > 0 && !iszero(cnt)) && (cnt = GEPS)   # bnd_ucw.mod L24
    gput_scalar!(tm, "CNT", cnt)
    gput_scalar!(tm, "SW_PHASE", -1.0)                                          # L25
    gput_scalar!(tm, "SW_PARM", iszero(cnt) ? 0.0 : cnt.v > 0 ? 2.0 : -2.0)
    return tm
end
