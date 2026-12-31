# rpt_obj.rpt L128-148 (TIMES v4.9.8): the objective's variable costs by process and commodity,
# and the last items of the objective by component: variable costs and elastic demand costs.
# M1.6 change 7 (docs/m16-plan.md, "The changes", row 7).
#
# rpt_obj.rpt is included at rptlite.rpt L149 as
# `$ BATINCLUDE rpt_obj.rpt '%1' "%3" "%SOW%" %SYSPREFIX%`. For the call of rptmain.mod L26 the
# arguments of rptlite.rpt are shifted away (the head of src/report/rptlite.jl), and %SOW% is
# empty in a deterministic run (setglobs.gms L348), so here `%1`, `%2` and `%3` are empty, `%4`
# is %SYSPREFIX% and there is no `%5`: the parameters are REG_WOBJ, CST_PVP and CST_PVC with no
# SOW index, and %VAR% is `VAR`. rptmain.stc L85 passes `S SOW, ,SOW` (the stochastic and
# sensitivity runs): not translated; `rpt_obj_var!` stops on such a run (`rpt_stages`). What is
# stochastic in L128-147: `%1` and `%2` on every parameter, %VAR% and `%3` on VAR_OBJ.L and
# VAR_OBJELS.L (L141-146: `VAS_OBJ.L(R,OBV,CUR,SOW)` there), and, before these lines, L18
# (`MY_F=EPS$MY_F` under `$IFI '%STAGES%'==YES`, a line of M1.6 change 6), which makes MY_F EPS
# so that L129 (`MY_F>0`) skips L130-135 in every such run.
# With the run file's own SOLVEDA 1, rptlite.rpt L10 does not shift, and rpt_obj.rpt gets `%1` =
# `S` and `%2` = `'1',` (rptmain.mod L26): `rpt_obj_var!` has no guard for that form; it is the
# registration's concern (the wiring of M1.6 change 18).
#
# The lines:
#   L128      $ BATINCLUDE eqobjvar.rpt PAR J(UNCD1), "J('2')," Y_EOH SUM     (src/report/eqobjvar_rpt.jl)
#   L129-136  with MY_F above 0: CST_PVP of '%4ACT' and '%4FLO', CST_PVC of '%4COM'
#   L137-138  REG_WOBJ(R,'VARX',CUR)
#   L140-147  REG_WOBJ of 'INV', 'FIX', 'VAR' and 'ELS'
#   L148      `$IFI %5==0 $EXIT`: compile-time control flow. With no `%5` (rptlite.rpt L149) the
#             text is `$IFI ==0 $EXIT`, which does not hold, and rpt_obj.rpt goes on to L151 (rpt_objc.rpt,
#             another change). rptmain.tm L38, rpt_ext.mlf L27 and solprep.msa L21 pass 0 and
#             end here. Not translated: whether L151 runs is the registration of the steps.
#
# What the state must hold already: what rpt_obj.rpt L11-127 leave (M1.6 change 6). Four things of
# it are read here and are NOT set here:
# - MY_F, the scalar of L15 (`MY_F=ROUND(RPT_OPT('OBJ','1'))`), read at L129;
# - UNCD1, the set of L127 (`OPTION CLEAR=UNCD1; UNCD1('1')=MY_F+ACL;`), read at L128;
# - REG_WOBJ(R,'INVX',CUR) and REG_WOBJ(R,'FIXX',CUR) (L75, L112), read at L141-142;
# - CST_PVP as L81 and L117 left it: L131 and L133 add entries to it.
# And one thing of rptlite.rpt L126-127 (M1.6 change 4), read by eqobjvar.rpt L52-97:
# - OBJ_VFLO restricted to RDCUR (L126) and with 'TAX' having taken in 'SUB' (L127): the tax
#   statements (L80-97) test OBJ_VFLO(R,P,C,CUR,'TAX') alone, so a flow with only a subsidy has
#   its entry through L127.
# The solution dump the reports start from (`postsolve/`) holds other values of MY_F and UNCD1
# (what earlier code left in them), so this step is right only after change 6's.
# And what rptlite.rpt L141-144 leave (M1.6 change 5): PAR_FLO, PAR_IRE, F_INOUTS and VAR_ACT.L.
#
# GAMS semantics relied on (docs/discrepancies.md): G3, G6 (`x + EPS` is x, or EPS when x is an
# exact zero), G8 and G27 (an index narrower than the position filters), G12 (`EPS > 0` is false),
# G24 (`$=`; an assignment of 0 removes the record), G26, G31 and G45 (`OPTION p < q` between
# parameters of the same dimension moves each value to the permuted key), G62 (`$IF` compares the
# text as written; `$IFI` ignores case).

"""
    rpt_timesed(st) -> Bool

Whether rpt_obj.rpt L146 (`\$IF %TIMESED% == YES`) is compiled: %TIMESED% is exactly `YES` where
maindrv.mod includes the report files.

```
maindrv.mod L25  \$   IFI %MICRO%%TIMESED%==YES0 \$SET TIMESED YES
maindrv.mod L26  \$   IFI %MACRO%==YES \$SET MACRO 'YES' SET TIMESED 0
maindrv.mod L28  \$   IFI NOT %TIMESED%==NO
maindrv.mod L29  \$   IF NOT %TIMESED%==0 \$BATINCLUDE readbprice.mod
maindrv.mod L30  \$   %MX% SETGLOBAL MX
readbprice.mod L23  \$SETGLOBAL MX %MX% SET TIMESED 'YES'
```

- The run file's TIMESED, or 0 (setglobs.gms L339); YES under MICRO YES with TIMESED 0 (L25);
  0 under MACRO YES (L26). `timesed` in src/prep/elastic.jl reads the same lines for the model.
- With a value that is neither NO (any case) nor 0, readbprice.mod is included. When it has
  loaded the base prices (L21 `\$LOAD sol_bprice` without error) its L23 puts ` SET TIMESED 'YES'`
  in the global MX, and maindrv.mod L30 then runs that text: %TIMESED% is YES from there on,
  whatever name the run file gave. When no price file is found, L19 or L22 jump over L23 and
  %TIMESED% keeps its value (a base run under a name).
  The run file's switches do not say whether the prices were loaded; the state does, but not
  always: SOL_BPRICE (declared at readbprice.mod L8, filled only by that `\$LOAD` before the
  reports run) has records.
- **Wrong in one case.** A price file that loads with no record of sol_bprice: GAMS 54.6.1 sets
  %TIMESED% to YES with CARD(SOL_BPRICE) 0 (readbprice.mod L18-23 replayed under `\$ONMULTI`,
  31 Dec 2026), so rpt_obj.rpt L146 is compiled; this function returns false there. The state
  cannot tell that run from one whose price file was not found. The %TIMESED% the compile ends
  with is for the wiring of the reports (M1.6 change 18) to supply, through the `timesed`
  argument of `rpt_obj_var!`.
- A run file's `\$SETGLOBAL TIMESED YES` is overwritten by setglobs.gms L339
  (`\$SETGLOBAL TIMESED 0`), while a `\$SET` is not: the switches do not tell the two apart (the
  limits of `rpt_ctst`, src/report/rptlite.jl), and a TIMESED found there is read as a `\$SET`.

# GAMS: maindrv.mod L25-30, readbprice.mod L13-23, v4.9.8
"""
function rpt_timesed(st::ReportState)
    t = strip(get(st.switches, "TIMESED", "0"))                                   # setglobs.gms L339
    uppercase(strip(get(st.switches, "MICRO", "")) * t) == "YES0" && (t = "YES")  # maindrv.mod L25
    uppercase(strip(get(st.switches, "MACRO", ""))) == "YES" && (t = "0")         # L26
    t == "YES" && return true
    (uppercase(t) == "NO" || t == "0") && return false                            # L28-29: readbprice.mod not included
    return rpt_has(st, "SOL_BPRICE") && !isempty(rpt_records(st, "SOL_BPRICE").keys)   # readbprice.mod L21-23, maindrv.mod L30
end

"""
    rpt_obj_var!(st; tpulse=eqobjvar_tpulse(st), timesed=rpt_timesed(st), sysprefix="") -> st

rpt_obj.rpt L128-147 on the state `st`, with `%1`, `%2` and `%3` empty (the file header). The
state must be the one rpt_obj.rpt L11-127 leave (MY_F, UNCD1, REG_WOBJ's 'INVX' and 'FIXX',
CST_PVP: the file header).

`tpulse` is the text of %TPULSE% (rpt_obj.rpt L121-125, `eqobjvar_tpulse`), `timesed` whether
L146 is compiled (`rpt_timesed`), `sysprefix` is %SYSPREFIX% (`%4`; initmty.mod L417 sets it empty).

```
L128  \$ BATINCLUDE eqobjvar.rpt PAR J(UNCD1), "J('2')," Y_EOH SUM
L129  IF(MY_F>0,
L130    OPTION PAR_RPMX < PAR_ACTC;
L131    CST_PVP('%4ACT',RP) \$= SUM((J,V,T,C,CUR)\$PAR_RPMX(RP,J,V,T,C,CUR),PAR_RPMX(RP,J,V,T,C,CUR));
L132    OPTION PAR_RPMX < PAR_FLOC;
L133    CST_PVP('%4FLO',RP) \$= SUM((J,V,T,C,CUR)\$PAR_RPMX(RP,J,V,T,C,CUR),PAR_RPMX(RP,J,V,T,C,CUR));
L134    OPTION PAR_RCMX < PAR_COMC;
L135    CST_PVC('%4COM',RC) \$= SUM((J,T,CUR)\$PAR_RCMX(RC,J,T,CUR),PAR_RCMX(RC,J,T,CUR));
L136  );
L137  REG_WOBJ(R,'VARX',CUR) = SUM((V,T,P,C)\$PAR_FLOC('2',R,V,T,P,C,CUR),PAR_FLOC('2',R,V,T,P,C,CUR)) +
L138                           SUM((T,C)\$PAR_COMC('2',R,T,C,CUR),PAR_COMC('2',R,T,C,CUR));
L140  LOOP(RDCUR(R,CUR),
L141   REG_WOBJ(R,'INV',CUR) = SUM(OBV,SUM_OBJ('OBJINV',OBV)*VAR_OBJ.L(R,OBV,CUR))-VAR_OBJ.L(R,'OBJSAL',CUR)-REG_WOBJ(R,'INVX',CUR)+EPS;
L142   REG_WOBJ(R,'FIX',CUR) = SUM(OBV,SUM_OBJ('OBJFIX',OBV)*VAR_OBJ.L(R,OBV,CUR))-REG_WOBJ(R,'FIXX',CUR)+EPS;
L143   REG_WOBJ(R,'VAR',CUR) = SUM(OBV,SUM_OBJ('OBJVAR',OBV)*VAR_OBJ.L(R,OBV,CUR))-REG_WOBJ(R,'VARX',CUR)+EPS;
L145   REG_WOBJ(R,'ELS',CUR) = EPS
L146  \$IF %TIMESED% == YES  +SUM(BD,VAR_OBJELS.L(R,BD,CUR)*(BDSIG(BD)-1\$LNX(BD)))
L147  );
```

- L129: `MY_F>0` is false for 0 and for EPS (G12; `IF(MYF>0` with MYF EPS checked on GAMS 54.6.1,
  31 Dec 2026: G109).
- L130, L132, L134: PAR_RPMX(R,P,J,LL,T,C,CUR) and PAR_RCMX(R,C,J,T,CUR) have the dimension of
  PAR_ACTC and PAR_FLOC (J,R,LL,T,P,C,CUR) and of PAR_COMC (J,R,T,C,CUR), and each domain stands
  once: the projection moves every value to the permuted key (G31), an EPS record included,
  the LL and T positions kept in their order (GAMS 54.6.1, 31 Dec 2026: G109). PAR_RPMX keeps
  what L132 gave it, PAR_RCMX what L134 gave it.
- L131, L133, L135 are `\$=`: an entry is written where the sum is nonzero or EPS, and CST_PVP
  and CST_PVC keep their other entries. RP and RC as indices keep the (r,p) of RP and the (r,c)
  of RC; J, V, T, C and CUR filter the entries summed (V the LL position). '%4ACT' is the
  system label, the same text as %PGPRIM%'s `ACT` when %SYSPREFIX% is empty.
  An EPS-only group gives EPS (`PVP(R,P) \$= SUM(...)`, GAMS 54.6.1, 31 Dec 2026: G109).
  The filters J, V, T, C and CUR of L131 and L133 (J, T and CUR of L135; V, T, P and C of
  L137-138) are redundant with eqobjvar.rpt's own: every entry of PAR_ACTC, PAR_FLOC and PAR_COMC
  was written a few lines above under indices of the same names (RTP_VINTYR(R,V,T,P), or V and T
  with VNT, and C, CUR as indices), so none lies outside them, and no test row can tell these
  filters from their absence. RP and RC do exclude: they are sets of their own.
- L137-138: a plain `=` over every r of R and every currency: 'VARX' is removed where both sums
  are an exact zero. The start-up costs (the '2' entries of PAR_ACTC) are not in it.
- L141-145: `+EPS` leaves a record in every case: EPS where the rest is an exact zero (G6). The
  loop runs over RDCUR, so these four items exist only for a region's own currencies.
- L146: BD runs over BD; `BDSIG(BD)-1\$LNX(BD)` is BDSIG less 1 where the bound label is in LNX
  (`\$` binds before `-`).

L148 is not translated (the file header). Refused: a run whose %STAGES% is YES for the report
files. Its form of these lines is not translated: `%1` and `%2` on every parameter, %VAR% and
`%3` on the variables of L141-146 (`VAS_OBJ.L(R,OBV,CUR,SOW)`), eqobjvar.rpt L15 and L39-40 and
cal_caps.mod's %VARV%, %VARM% and %SWS%; rpt_obj.rpt L18 (`MY_F=EPS\$MY_F`) makes L129 false
there. The form of a run file's own SOLVEDA 1 (`%1` = `S`, `%2` = `'1',`; the file header) is
not guarded here.

# GAMS: rpt_obj.rpt L128-147, v4.9.8
"""
function rpt_obj_var!(st::ReportState; tpulse::Symbol=eqobjvar_tpulse(st), timesed::Bool=rpt_timesed(st),
                      sysprefix::AbstractString="")
    rpt_stages(st) &&
        throw(ArgumentError("rpt_obj.rpt L128-147 with a SOW index (rptmain.stc L85, %STAGES% YES: the " *
                            "stochastic and sensitivity runs) is not translated"))
    tpulse == :none && throw(ArgumentError("rpt_obj.rpt L128 passes `Y_EOH SUM`: %TPULSE% is not empty"))
    lab(s) = rpt_spelling(st, s)
    D(name) = rpt_param(st, name).values
    g(d, k) = _sf_gv(d, k)
    R, V, T, P, C = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P"), _rl_members(st, "C")
    CUR, J = _rl_members(st, "CUR"), _rl_members(st, "J")

    # ---- L128
    eqobjvar_rpt!(st, :uncd1, tpulse)
    actc, floc, comc = D("PAR_ACTC"), D("PAR_FLOC"), D("PAR_COMC")

    # ---- L129-136
    if g(D("MY_F"), ()).v > 0
        RP, RC = rpt_set(st, "RP"), rpt_set(st, "RC")
        # OPTION PAR_RPMX < q: (j,r,ll,t,p,c,cur) -> (r,p,j,ll,t,c,cur); and the sums of L131, L133 by (r,p)
        function rpmx!(q, label)
            rpmx = Dict{NTuple{7,String},Float64}((k[2], k[5], k[1], k[3], k[4], k[6], k[7]) => x for (k, x) in q)
            rpt_put!(st, "PAR_RPMX", GamsParam{7}("PAR_RPMX", collect(keys(rpmx)), rpmx))
            tot = Dict{NTuple{2,String},GNum}()
            for k in rpt_records(st, "PAR_RPMX").keys                             # in GAMS's storage order
                ((k[1], k[2]) in RP && (k[3],) in J && (k[4],) in V && (k[5],) in T && (k[6],) in C && (k[7],) in CUR) || continue
                tot[(k[1], k[2])] = get(tot, (k[1], k[2]), GZERO) + g(rpmx, k)
            end
            pvp = copy(D("CST_PVP"))
            for ((r, p), x) in tot
                _sf_dassign!(pvp, (label, r, p), x)
            end
            return rpt_put!(st, "CST_PVP", GamsParam{3}("CST_PVP", collect(keys(pvp)), pvp))
        end
        rpmx!(actc, lab(sysprefix * "ACT"))                                       # L130-131
        rpmx!(floc, lab(sysprefix * "FLO"))                                       # L132-133
        # L134: OPTION PAR_RCMX < PAR_COMC: (j,r,t,c,cur) -> (r,c,j,t,cur)
        rcmx = Dict{NTuple{5,String},Float64}((k[2], k[4], k[1], k[3], k[5]) => x for (k, x) in comc)
        rpt_put!(st, "PAR_RCMX", GamsParam{5}("PAR_RCMX", collect(keys(rcmx)), rcmx))
        sums = Dict{NTuple{2,String},GNum}()
        for k in rpt_records(st, "PAR_RCMX").keys
            ((k[1], k[2]) in RC && (k[3],) in J && (k[4],) in T && (k[5],) in CUR) || continue
            sums[(k[1], k[2])] = get(sums, (k[1], k[2]), GZERO) + g(rcmx, k)
        end
        pvc = copy(D("CST_PVC"))
        com = lab(sysprefix * "COM")
        for ((r, c), x) in sums                                                   # L135
            _sf_dassign!(pvc, (com, r, c), x)
        end
        rpt_put!(st, "CST_PVC", GamsParam{3}("CST_PVC", collect(keys(pvc)), pvc))
    end

    # ---- L137-138
    wobj = copy(D("REG_WOBJ"))
    j2, varx = lab("2"), lab("VARX")
    for k in collect(keys(wobj))                                                  # a plain `=` over (R, CUR): zero removes
        ((k[1],) in R && k[2] == varx && (k[3],) in CUR) && delete!(wobj, k)
    end
    sums = Dict{NTuple{2,String},GNum}()
    for k in rpt_records(st, "PAR_FLOC").keys                                     # SUM((V,T,P,C)$PAR_FLOC('2',R,V,T,P,C,CUR),...)
        (k[1] == j2 && (k[2],) in R && (k[3],) in V && (k[4],) in T && (k[5],) in P && (k[6],) in C && (k[7],) in CUR) || continue
        sums[(k[2], k[7])] = get(sums, (k[2], k[7]), GZERO) + g(floc, k)
    end
    csums = Dict{NTuple{2,String},GNum}()
    for k in rpt_records(st, "PAR_COMC").keys                                     # SUM((T,C)$PAR_COMC('2',R,T,C,CUR),...)
        (k[1] == j2 && (k[2],) in R && (k[3],) in T && (k[4],) in C && (k[5],) in CUR) || continue
        csums[(k[2], k[5])] = get(csums, (k[2], k[5]), GZERO) + g(comc, k)
    end
    for rc in union(keys(sums), keys(csums))
        _sf_assign!(wobj, (rc[1], varx, rc[2]), get(sums, rc, GZERO) + get(csums, rc, GZERO))
    end

    # ---- L140-147
    sum_obj, obj_l = D("SUM_OBJ"), rpt_level(st, "VAR_OBJ").values
    obvs = [k[1] for k in rpt_set(st, "OBV").keys]
    part(item, r, cur) = sum(obv -> g(sum_obj, (item, obv)) * g(obj_l, (r, obv, cur)), obvs; init=GZERO)
    objinv, objfix, objvar, objsal = lab("OBJINV"), lab("OBJFIX"), lab("OBJVAR"), lab("OBJSAL")
    inv_l, invx, fix, fixx, var_l, els = lab("INV"), lab("INVX"), lab("FIX"), lab("FIXX"), lab("VAR"), lab("ELS")
    if timesed
        els_l, bdsig, LNX = rpt_level(st, "VAR_OBJELS").values, D("BDSIG"), _rl_members(st, "LNX")
        bds = [k[1] for k in rpt_set(st, "BD").keys]
    end
    for (r, cur) in rpt_set(st, "RDCUR").keys
        ((r,) in R && (cur,) in CUR) || continue
        _sf_assign!(wobj, (r, inv_l, cur), part(objinv, r, cur) - g(obj_l, (r, objsal, cur)) - g(wobj, (r, invx, cur)) + GEPS)   # L141
        _sf_assign!(wobj, (r, fix, cur), part(objfix, r, cur) - g(wobj, (r, fixx, cur)) + GEPS)                               # L142
        _sf_assign!(wobj, (r, var_l, cur), part(objvar, r, cur) - g(wobj, (r, varx, cur)) + GEPS)                               # L143
        x = GEPS                                                                                                              # L145
        if timesed                                                                                                            # L146
            x += sum(bd -> g(els_l, (r, bd, cur)) * (g(bdsig, (bd,)) - gif(1.0, (bd,) in LNX)), bds; init=GZERO)
        end
        _sf_assign!(wobj, (r, els, cur), x)
    end
    return rpt_put!(st, "REG_WOBJ", GamsParam{3}("REG_WOBJ", collect(keys(wobj)), wobj))
end

"""
    RPT_OBJ_VAR_STEP

The entry of `rpt_obj_var!` for `RPT_STEPS` (src/report/rpt_state.jl), right after the step of
rpt_obj.rpt L11-127 (M1.6 change 6), with the controls read from the run file's switches. Not
pushed there by this file: the managing session lists the steps, in GAMS's order.

# GAMS: rpt_obj.rpt L128-147, eqobjvar.rpt L13-107, v4.9.8
"""
const RPT_OBJ_VAR_STEP = ("rpt_obj_var", "rpt_obj.rpt L128-147; eqobjvar.rpt L13-107", st -> rpt_obj_var!(st))
