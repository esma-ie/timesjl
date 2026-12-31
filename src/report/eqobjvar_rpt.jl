# eqobjvar.rpt L13-107 (TIMES v4.9.8): "the variable O&M, flow and commodity direct costs" of the
# solution, by process and by commodity, for the reports. M1.6 change 7 (docs/m16-plan.md, "The
# changes", row 7).
#
# Who includes eqobjvar.rpt (grep of the v4.9.8 source), with the arguments as written:
#   rpt_obj.rpt L128    PAR J(UNCD1), "J('2')," Y_EOH SUM
#   cost_ann.rpt L167   PAR J('1'), J('2'), T                  (unless %ANNCOST% is LEV)
#   rptmain.rpt L74     mod
# This file translates the first two forms. It is called for rpt_obj.rpt L128 only
# (`rpt_obj_var!`, src/report/rpt_obj_var.jl). The second form runs the same statements with
# other text in `%2`, `%4` and `%5`; it is here because GAMS's end-of-run state shows what the
# statements compute only through that call (below, "What a reference shows"), and it is wired
# nowhere: cost_ann.rpt is another change. The third form jumps to L108 (`$IFI '%1'==MOD $GOTO
# LEGACY`, L13): L108-182, the legacy report of rptmain.rpt, are not translated.
#
# The arguments.
# - `%1` is `PAR`: the parameters are PAR_ACTC, PAR_COMC and PAR_FLOC (rptlite.rpt L25-27:
#   PAR_ACTC(J,R,LL,T,P,C,CUR), PAR_FLOC(J,R,LL,T,P,C,CUR), PAR_COMC(J,R,T,C,CUR)).
# - `%2` is the first index of the cost statements: `J(UNCD1),` (every member of UNCD1 that is in
#   J; rpt_obj.rpt L127 leaves UNCD1 with the one label '1', or empty) or `J('1'),`.
# - `%3` is the first index of the tax and subsidy statements: `J('2'),` in both calls.
#   `J('2')` on the left-hand side controls J at the one label '2' (when it is in J), so the
#   `%1_FLOC(J,R,V,T,P,C,CUR)` on the right-hand side of L61, L71 and L94 is the entry being
#   assigned, as it was before the statement (G51).
# - `%4` and `%5`: the year of each cost. With `Y_EOH SUM`, `%5(%TPULSE% X(R,%4,...))` is
#   `SUM(%TPULSE% X(R,Y_EOH,...))`, and %TPULSE% is what rpt_obj.rpt L121-125 set (the last
#   line that applies wins):
#     L121  PERIODYR(T,Y_EOH),OBJ_DISC(R,Y_EOH,CUR)*                          `:periodyr`
#     L123  the same and then `OBJ_ALTV(R,T)*`            ($IFI %OBJ%==ALT)    `:alt`
#     L124  TPULSEYR(T,Y_EOH),TPULSE(T,Y_EOH)*OBJ_DISC(R,Y_EOH,CUR)*
#                                                         ($IFI %OBJ%==LIN)    `:lin`
#     L125  %TMP% of L122, Y_EOH$OBJ_LINT(R,T,Y_EOH,CUR),OBJ_LINT(R,T,Y_EOH,CUR)*
#                                                         ($IFI %VARCOST%==LIN) `:varcost_lin`
#   so each cost is summed over the years of the period, discounted. With `T` and no `%5`, L14
#   (`$IFI '%5'=='' $SET TPULSE '' SET TMP ''`) empties %TPULSE% and `%5(%TPULSE% X(R,%4,...))`
#   is `( X(R,T,...))`: the cost of the milestone year, undiscounted (`:none`).
#   rpt_obj.rpt L121-125 are lines of M1.6 change 6 (rpt_obj.rpt L1-127); they only set text.
#   `eqobjvar_tpulse` below reads them for this file's own use.
#
# The control variables.
# - %PGPRIM% is `'ACT'` unless the run file sets it (`sol_pgprim`, src/report/sol_flo.jl).
# - OBJ_ACOST, OBJ_FCOST, OBJ_FDELV and OBJ_FTAX are the macros of coef_obj.mod L165-168 over
#   OB_ACT, OB_FCOS, OB_FDEL and OB_FTAX, with the year moved last: OBJ_ACOST(r,y,p,cur) is
#   OB_ACT(r,p,cur,y) and OBJ_FCOST(r,y,p,c,s,cur) is OB_FCOS(r,p,c,s,cur,y) (%OBMAC% YES:
#   initmty.mod L21, any GAMS from 23.0; as in src/model/eqobj.jl).
# - L73 and L96 include cal_caps.mod (L17-28), with `T`, the cost expression, `TS` and `.L`.
#   %VARV% (cal_caps.mod L21, L26) and %VARM% (L26) are `VAR` and %SWS% (L21, L26) is empty in a
#   deterministic run (setglobs.gms L348, the text of SW_NOTAGS that maindrv.mod L67 runs).
# - What is stochastic in these lines: L15 and L39-40, compiled only when %STAGES% is YES
#   (`$IFI`), and the three tags of cal_caps.mod above, which stages.stc L12 (SW_TAGS, run at
#   maindrv.mod L66) turns into a sum of the stochastic variables. `eqobjvar_rpt!` stops on a
#   stochastic or sensitivity run (`rpt_stages`), so the tags are read in their deterministic
#   form only.
#
# What a reference shows. cost_ann.rpt L198 clears PAR_ACTC, PAR_COMC and PAR_FLOC, so GAMS's
# end-of-run state (`final/`) never holds them. What it holds of them:
# - from the call of rpt_obj.rpt L128: REG_WOBJ(R,'VARX',CUR), the sum of the '2' entries of
#   PAR_FLOC and PAR_COMC (rpt_obj.rpt L137-138), and, with RPT_OPT('OBJ','1') above 0, CST_PVP
#   and CST_PVC by process and commodity (L129-136);
# - from the call of cost_ann.rpt L167: CST_ACTC, CST_FLOC, CST_FLOX, CST_COMC and CST_COMX
#   (cost_ann.rpt L168-173), entry by entry;
# - with %ANNCOST% LEV, cost_ann.rpt L167 is skipped and L168-173 read the entries of
#   rpt_obj.rpt L128 instead (ACL is then not 0, so UNCD1 holds '1').
# G109 (docs/discrepancies.md) records what the references of demo12 and its crafted cases
# confirm of this, and U36 the statements none of them exercises.
#
# Index names. R is REG, P is PRC, C is COM, V is MODLYEAR, T is MILESTONYR, S and TS and SL are
# ALL_TS, TSL is TSLVL, L and BD their own sets, BDNEQ a subset of BD, IE is IMPEXP, IO is IN_OUT;
# J, CUR, Y_EOH, UPT, ANNUAL, BLE and OPR are sets of their own. An index narrower than the
# position's domain keeps out the other members (G8, G27), written as explicit tests below.
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G4 and
# G16 (`POWER(x,0)` is 1 for any x), G6 (EPS arithmetic, `GNum`), G8 and G27 (a subset or an
# alias of one used as an index filters), G14 and G18 (a SUM over a set whose indices the
# statement already controls is a condition on them), G24 (`$=` assigns where the right-hand
# side is nonzero or EPS; an assignment of 0 removes the record), G26 and G45 (`OPTION a < b`),
# G48 (a subset used as an index controls its own name), G51 (the right-hand side is read from
# the values before the statement), G62 (the scopes of compile-time variables).

"""
    rpt_stages(st) -> Bool

Whether the %STAGES% that the report files see is YES for a `\$IFI` (case ignored): the run file
sets STAGES, SENSIS or SPINES to YES. maindrv.mod, which includes every report file, sets it:

```
L33  \$   IFI %STAGES% == YES \$SET STAGES YES
L34  \$   IFI %SENSIS% == YES \$SET STAGES Yes
L35  \$   IFI %SPINES% == YES \$SET STAGES YES
```

From the run file's switches, with the limits of `rpt_ctst` (src/report/rptlite.jl): a switch
set after the include of initmty.mod, or with `\$SETGLOBAL`, is read as an ordinary `\$SET`.

# GAMS: maindrv.mod L33-35, v4.9.8
"""
function rpt_stages(st::ReportState)
    return any(k -> uppercase(get(st.switches, k, "")) == "YES", ("STAGES", "SENSIS", "SPINES"))
end

"""
    eqobjvar_tpulse(st) -> Symbol

The text of %TPULSE% that rpt_obj.rpt L121-125 leave for the include of eqobjvar.rpt at L128,
from the run file's switches (the names are those of the file header; the last line that applies
wins):

```
L121  \$SET TPULSE PERIODYR(T,Y_EOH),OBJ_DISC(R,Y_EOH,CUR)*
L122  \$SET TMP Y_EOH\$OBJ_LINT(R,T,Y_EOH,CUR),OBJ_LINT(R,T,Y_EOH,CUR)*
L123  \$IFI %OBJ%==ALT     \$SET TPULSE %TPULSE% OBJ_ALTV(R,T)*
L124  \$IFI %OBJ%==LIN     \$SET TPULSE TPULSEYR(T,Y_EOH),TPULSE(T,Y_EOH)*OBJ_DISC(R,Y_EOH,CUR)*
L125  \$IFI %VARCOST%==LIN \$SET TPULSE %TMP%
```

- %OBJ% is the run file's. eqobj.mod L59 and coef_alt.lin L43 change OBJ and VARCOST with
  `\$SET`, which ends with their own file and is not seen here (G62).
- %VARCOST% is the run file's own if it sets one; otherwise the global that initmty.mod L431
  sets to LIN when `'%OBLONG%%OBJ%'` is `YESALT` (`\$IFI`). Under OBJ ALT, initmty.mod L427 does
  not apply, so that %OBLONG% is the run file's.

The limits of `rpt_ctst` (src/report/rptlite.jl) hold here too: the switches do not tell a
`\$SET` from a `\$SETGLOBAL`, nor a switch set after the include of initmty.mod from one set
before it. These five lines belong to M1.6 change 6 (rpt_obj.rpt L1-127), which names the same
four cases; they are read here so that this file does not depend on that change's code.

# GAMS: rpt_obj.rpt L121-125, initmty.mod L431, v4.9.8
"""
function eqobjvar_tpulse(st::ReportState)
    obj = uppercase(get(st.switches, "OBJ", ""))
    oblong = uppercase(get(st.switches, "OBLONG", "")) == "YES"
    varcost = haskey(st.switches, "VARCOST") ? uppercase(st.switches["VARCOST"]) :
              (oblong && obj == "ALT") ? "LIN" : ""                               # initmty.mod L431
    r = :periodyr                                                                 # L121
    obj == "ALT" && (r = :alt)                                                    # L123
    obj == "LIN" && (r = :lin)                                                    # L124
    varcost == "LIN" && (r = :varcost_lin)                                        # L125
    return r
end

const EQOBJVAR_TPULSES = (:none, :periodyr, :alt, :lin, :varcost_lin)

# `%5(%TPULSE% f(%4))` for one (r,t,cur): a function `(r, t, cur, f) -> GNum`, where `f(y)` is the
# summand with the year `%4` at y. `:none` is the form without `%5`: `( f(T))`. For the others the
# years and their factors are listed once per (r,t,cur), in the order of the set the sum runs over.
function _eov_pulse(st::ReportState, tpulse::Symbol)
    tpulse == :none && return (r, t, cur, f) -> f(t)
    Y_EOH = _rl_members(st, "Y_EOH")
    disc = rpt_param(st, "OBJ_DISC")
    years = Dict{String,Vector{String}}()                       # the years y of Y_EOH by t, in the set's order
    if tpulse == :periodyr || tpulse == :alt
        for (t, y) in rpt_set(st, "PERIODYR").keys              # PERIODYR(T,Y_EOH)
            (y,) in Y_EOH && push!(get!(years, t, String[]), y)
        end
    elseif tpulse == :lin
        for (t, y) in rpt_set(st, "TPULSEYR").keys              # TPULSEYR(T,Y_EOH)
            (y,) in Y_EOH && push!(get!(years, t, String[]), y)
        end
    end
    altv = tpulse == :alt ? rpt_param(st, "OBJ_ALTV") : nothing
    tp = tpulse == :lin ? rpt_param(st, "TPULSE") : nothing
    lint = tpulse == :varcost_lin ? rpt_param(st, "OBJ_LINT") : nothing
    eoh = tpulse == :varcost_lin ? [k[1] for k in rpt_set(st, "Y_EOH").keys] : String[]
    cache = Dict{NTuple{3,String},Vector{Tuple{String,GNum}}}()
    function weights(r, t, cur)
        return get!(cache, (r, t, cur)) do
            w = Tuple{String,GNum}[]
            if tpulse == :periodyr                              # OBJ_DISC(R,Y_EOH,CUR)*
                for y in get(years, t, String[])
                    push!(w, (y, gv(disc, (r, y, cur))))
                end
            elseif tpulse == :alt                               # OBJ_DISC(R,Y_EOH,CUR)* OBJ_ALTV(R,T)*
                for y in get(years, t, String[])
                    push!(w, (y, gv(disc, (r, y, cur)) * gv(altv, (r, t))))
                end
            elseif tpulse == :lin                               # TPULSE(T,Y_EOH)*OBJ_DISC(R,Y_EOH,CUR)*
                for y in get(years, t, String[])
                    push!(w, (y, gv(tp, (t, y)) * gv(disc, (r, y, cur))))
                end
            else                                                # Y_EOH$OBJ_LINT(R,T,Y_EOH,CUR),OBJ_LINT(R,T,Y_EOH,CUR)*
                for y in eoh
                    haskey(lint, (r, t, y, cur)) && push!(w, (y, gv(lint, (r, t, y, cur))))
                end
            end
            w
        end
    end
    return function (r, t, cur, f)
        x = GZERO
        for (y, w) in weights(r, t, cur)
            iszero(w) && continue                               # 0 times anything is 0
            x += w * f(y)
        end
        x
    end
end

# The members of a set grouped by some of their positions, each group in the set's order.
function _eov_group(keys, by::NTuple{M,Int}, rest::NTuple{L,Int}, keep=k -> true) where {M,L}
    g = Dict{NTuple{M,String},Vector{NTuple{L,String}}}()
    for k in keys
        keep(k) || continue
        push!(get!(() -> NTuple{L,String}[], g, ntuple(i -> k[by[i]], Val(M))), ntuple(i -> k[rest[i]], Val(L)))
    end
    return g
end

"""
    eqobjvar_rpt!(st, first, tpulse) -> st

eqobjvar.rpt L13-107 with `%1` = `PAR`, `%3` = `J('2'),` and

- `first = :uncd1`: `%2` = `J(UNCD1),`, or `first = :one`: `%2` = `J('1'),`;
- `tpulse`: `:periodyr`, `:alt`, `:lin` or `:varcost_lin` for `%4 %5` = `Y_EOH SUM` with that
  text in %TPULSE%, or `:none` for `%4` = `T` and no `%5` (the file header).

So `(:uncd1, eqobjvar_tpulse(st))` is the include of rpt_obj.rpt L128 and `(:one, :none)` that of
cost_ann.rpt L167. PAR_ACTC, PAR_COMC and PAR_FLOC are written; TRACKPC is left empty (L98).
Below `<j1>` stands for `%2`, `Σy[X(y)]` for `%5(%TPULSE% X(R,%4,...))` and `'ACT'` for %PGPRIM%:

```
L17      OPTION CLEAR=PAR_ACTC,CLEAR=PAR_COMC,CLEAR=PAR_FLOC;
L22-24   PAR_ACTC(<j1>RTP_VINTYR(R,V,T,P),'ACT',CUR)\$(RDCUR(R,CUR)\$OBJ_ACOST(R,T,P,CUR)) =
           Σy[OBJ_ACOST(R,y,P,CUR)] * SUM(PRC_TS(R,P,S), VAR_ACT.L(R,V,T,P,S) * POWER(RS_STGAV(R,S),1\$RP_STG(R,P)));
L25-28   PAR_ACTC(J('2'),RTP_VINTYR(R,V,T,P),C('ACT'),CUR)\$RPC_CUR(R,P,C,CUR) =
           SUM(RP_UPS(R,P,TSL,L('UP')),Σy[ACT_CSTUP(R,V,P,TSL,CUR)]*SUM(TS_GROUP(R,TSL,S),RS_STGPRD(R,S)*VAR_UPS.L(R,V,T,P,S,L))) +
           SUM(RP_UPT(R,P,UPT,'UP'),Σy[ACT_CSTSD(R,V,P,UPT,'FX',CUR)*SUM(TS_GROUP(R,TSL,S)\$RP_DPL(R,P,TSL),RS_STGPRD(R,S)*VAR_UPT.L(R,V,T,P,S,UPT))]) +
           SUM(RP_UPR(R,P,BDNEQ(BD)),Σy[ACT_CSTRMP(R,V,P,BD,CUR)]*SUM(PRC_TS(R,P,S),RS_STGPRD(R,S)*VAR_UDP.L(R,V,T,P,S,BD)));
L33-35   PAR_COMC(<j1>R,T,C,CUR)\$RDCUR(R,CUR) \$=
           SUM(RHS_COMBAL(R,T,C,S), VAR_COMNET.L(R,T,C,S) * Σy[OBJ_COMNT(R,y,C,S,'COST',CUR)]) +
           SUM(RHS_COMPRD(R,T,C,S), VAR_COMPRD.L(R,T,C,S) * Σy[OBJ_COMPD(R,y,C,S,'COST',CUR)]);
L36-38   PAR_COMC(J('2'),R,T,C,CUR)\$RDCUR(R,CUR) \$= the same with ('TAX' entry + 'SUB' entry) for the 'COST' entry;
L45-46   PAR_FLOC(<j1>RTP_VINTYR(R,V,T,P),C,CUR)\$(RDCUR(R,CUR)\$RPC(R,P,C)\$RP_IRE(R,P)) \$=
           SUM((RTPCS_VARF(R,T,P,C,S),RPC_IREIO(R,P,C,IE,'OUT')), Σy[OBJ_IPRIC(R,y,P,C,S,IE,CUR)] * PAR_IRE(R,V,T,P,C,S,IE));
L51      OPTION TRACKPC < PAR_FLO;
L52-54   PAR_FLOC(<j1>RTP_VINTYR(R,V,T,P),C,CUR)\$(OBJ_VFLO(R,P,C,CUR,'COST')\$TRACKPC(R,P,C)) =
           SUM(RTPCS_VARF(R,T,P,C,S), SUM(TS_ANN(S,TS),Σy[OBJ_FCOST(R,y,P,C,TS,CUR)+OBJ_FDELV(R,y,P,C,TS,CUR)]) * PAR_FLO(R,V,T,P,C,S));
L56-58   PAR_FLOC(<j1>RTP_VINTYR(R,V,T,P),C,CUR)\$(OBJ_VFLO(R,P,C,CUR,'COST')\$RPC_STG(R,P,C)) =
           SUM(RPCS_VAR(R,P,C,S), SUM(TS_ANN(S,TS),Σy[VAR_SIN.L(R,V,T,P,C,S)*OBJ_FCOST(R,y,P,C,TS,CUR)+VAR_SOUT.L(R,V,T,P,C,S)*STG_EFF(R,V,P)*OBJ_FDELV(R,y,P,C,TS,CUR)]));
L60-67   PAR_FLOC(<j1>RTP_VINTYR(R,V,T,P),C,CUR)\$(OBJ_VFLO(R,P,C,CUR,'COST')\$RP_IRE(R,P)) =
           PAR_FLOC(J,R,V,T,P,C,CUR) +
           SUM(RTPCS_VARF(R,T,P,C,S), SUM(TS_ANN(S,TS),Σy[OBJ_FCOST(R,y,P,C,TS,CUR)+OBJ_FDELV(R,y,P,C,TS,CUR)]) *
             (SUM(RPC_IRE(R,P,C,IE), PAR_IRE(R,V,T,P,C,S,IE)) + SUM(IO\$F_INOUTS(R,V,T,P,C,S,IO),F_INOUTS(R,V,T,P,C,S,IO))));
L70-74   PAR_FLOC(<j1>R,V,T,P,C,CUR)\$(VNT(V,T)\$OBJ_VFLO(R,P,C,CUR,'COST')\$RPC_CAPFLO(R,V,P,C)) =
           PAR_FLOC(J,R,V,T,P,C,CUR) + SUM(ANNUAL(S), <cal_caps.mod with SUM(TS_ANN(TS,SL),Σy[OBJ_FCOST(R,y,P,C,SL,CUR)+OBJ_FDELV(R,y,P,C,SL,CUR)])>);
L80-82   PAR_FLOC(J('2'),RTP_VINTYR(R,V,T,P),C,CUR)\$(OBJ_VFLO(R,P,C,CUR,'TAX')\$TRACKPC(R,P,C)) =
           SUM(RTPCS_VARF(R,T,P,C,S), SUM(TS_ANN(S,TS),Σy[OBJ_FTAX(R,y,P,C,TS,CUR)]) * PAR_FLO(R,V,T,P,C,S));
L84-90   PAR_FLOC(J('2'),RTP_VINTYR(R,V,T,P),C,CUR)\$(OBJ_VFLO(R,P,C,CUR,'TAX')\$RP_IRE(R,P)) =
           SUM(RTPCS_VARF(R,T,P,C,S), SUM(TS_ANN(S,TS),Σy[OBJ_FTAX(R,y,P,C,TS,CUR)]) * (the trade and auxiliary flows of L65-66));
L93-97   PAR_FLOC(J('2'),R,V,T,P,C,CUR)\$(VNT(V,T)\$OBJ_VFLO(R,P,C,CUR,'TAX')\$RPC_CAPFLO(R,V,P,C)) =
           PAR_FLOC(J,R,V,T,P,C,CUR) + SUM(ANNUAL(S), <cal_caps.mod with SUM(TS_ANN(TS,SL),Σy[OBJ_FTAX(R,y,P,C,SL,CUR)])>);
L98      OPTION CLEAR=TRACKPC;
L103-104 PAR_COMC(<j1>R,T,BLE,CUR)\$RDCUR(R,CUR) = PAR_COMC(J,R,T,BLE,CUR) +
           SUM(BLE_OPR(R,BLE,OPR), Σy[OBJ_BLNDV(R,y,BLE,OPR,CUR)] * VAR_BLND.L(R,T,BLE,OPR));
```

How GAMS reads them:

- `<j1>` with `J(UNCD1),`: one entry per member of UNCD1 that is in J; with UNCD1 empty the
  cost statements (L22-24, L33-35, L45-74, L103-104) assign nothing.
- L22-24: the entry is there only where the cost of the milestone year itself, OBJ_ACOST(R,T,P,CUR),
  is nonzero or EPS, whatever the other years of the period hold. `POWER(x,1\$RP_STG(R,P))` is x
  for a storage process and 1 for any other (G4, G16). VAR_ACT.L is read as sol_flo.red L25-26
  left it (M1.6 change 5).
- L25-28: `C('ACT')` needs the label of %PGPRIM% to be a member of C; RPC_CUR is what
  eqactups.vda L18 set (coef_obj.mod L154 cleared it before). The start-up costs are indexed by
  the vintage V, not by `%4`: `Σy` then multiplies a constant. At L27 `Σy` encloses the inner
  sum over the timeslices; at L26 and L28 it does not.
- L33-38 and L45-46 are `\$=`: an entry is written where the sum is nonzero or EPS.
- L51: TRACKPC is every (r,p,c) with a record of PAR_FLO, as sol_flo.red left PAR_FLO (rptmisc.rpt
  L84 adds the storage output flows later).
- L52-54, L56-58, L60-67, L80-82 and L84-90 are plain `=` over their own domain: an entry of the
  domain whose sum is an exact zero is removed, also when an earlier statement wrote it (G24).
  So L56-58 replace what L52-54 gave a storage flow, and L84-90 replace what L80-82 gave a trade
  process: L84-90 do not add to the entry, L60-67 do.
- Conditions that make each other redundant in a state GAMS can reach. (a) L80-82: before L80 no
  '2' entry of PAR_FLOC exists unless UNCD1 holds '2' (rpt_obj.rpt L127 gives it '1' or
  nothing; cost_ann.rpt L167 passes `J('1'),`). Without TRACKPC the sum of a flow with no
  PAR_FLO record is an exact zero, which writes nothing; so `\$TRACKPC(R,P,C)` and the plain
  `=` of L80 show only on an entry a cost statement wrote under '2'. (b) At L52 TRACKPC shows
  only where L45-46 wrote the entry (a trade process). (c) cal_caps.mod L26,
  `VNTRT(V,MODLYEAR(T))`: T is a milestone year and every milestone year is a model year, so
  `MODLYEAR(T)` never excludes. The unit tests reach (a) and (c) through a state GAMS cannot
  produce, and say so.
- L70-74 and L93-97 run over every (r,v,t,p,c) with VNT(v,t) and RPC_CAPFLO(r,v,p,c), in or out
  of RTP_VINTYR, and add to the entry. cal_caps.mod L17 sums over `(VNT(V,T),RPC_CAPFLO(R,V,P,C))`,
  which the statement already controls: a condition that the left-hand side has met (G14, G18).
  Its text, with `%1` = `T`, `%3` = `TS`, `%4` = `.L` and E(TS) the cost expression `%2`:

  ```
  ((COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)) * G_YRFR(R,S) *
     (VAR_NCAP.L(R,V,P)\$MILESTONYR(V) + NCAP_PASTI(R,V,P)) *
     SUM(RPCS_VAR(R,P,C,TS), RS_FR(R,TS,S) * E(TS)))\$(COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)) +
  SUM((RTP_CPTYR(R,V,T,P),IO)\$NCAP_COM(R,V,P,C,IO),
     COEF_CPT(R,V,T,P) * NCAP_COM(R,V,P,C,IO) * G_YRFR(R,S) *
     (VAR_NCAP.L(R,V,P)\$T(V) + NCAP_PASTI(R,V,P) - SUM(VNTRT(V,MODLYEAR(T)),VAR_SCAP.L(R,V,T,P))\$PRC_RCAP(R,P)) *
     SUM(RPCS_VAR(R,P,C,TS), RS_FR(R,TS,S) * E(TS)) * (1+COEF_CIO(R,V,T,P,C,IO)))
  ```

  `SUM(VNTRT(V,MODLYEAR(T)),...)` is one term, there when (v,t) is in VNTRT and t in MODLYEAR.
- L103-104 is a plain `=` over every blending commodity: the entry plus the blending cost. An
  entry without a blending cost keeps its value, so only the commodities of BLE_OPR are visited.

Refused: a run whose %STAGES% is YES for the report files (`rpt_stages`). Its form of these
lines is not translated: L15 and L39-40 (`\$IFI %STAGES%==YES`), and cal_caps.mod's %VARV%,
%VARM% and %SWS% (L21, L26), which are then `SUM(SW_TSW(SOW,V,W),VAS` and the like and `,W)`
(stages.stc L12) and not `VAR` and nothing.

# GAMS: eqobjvar.rpt L13-107, cal_caps.mod L17-28, v4.9.8
"""
function eqobjvar_rpt!(st::ReportState, first::Symbol, tpulse::Symbol)
    first in (:uncd1, :one) || throw(ArgumentError("eqobjvar.rpt: %2 is $(repr(first)); `:uncd1` (J(UNCD1),) or `:one` (J('1'),)"))
    tpulse in EQOBJVAR_TPULSES || throw(ArgumentError("eqobjvar.rpt: %TPULSE% is $(repr(tpulse)); one of $(EQOBJVAR_TPULSES)"))
    rpt_stages(st) &&
        throw(ArgumentError("eqobjvar.rpt L15, L39-40 (`\$IFI %STAGES%==YES`: the commodity taxes of the " *
                            "stochastic and sensitivity runs) are not translated"))
    lab(s) = rpt_spelling(st, s)
    D(name) = rpt_param(st, name).values
    R, V, T, P, C = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P"), _rl_members(st, "C")
    S, CUR, J = _rl_members(st, "S"), _rl_members(st, "CUR"), _rl_members(st, "J")
    IE, IO = _rl_members(st, "IE"), _rl_members(st, "IO")
    inR(r) = (r,) in R
    inP(p) = (p,) in P
    inC(c) = (c,) in C
    inS(s) = (s,) in S
    inT(t) = (t,) in T
    inV(v) = (v,) in V
    pulse = _eov_pulse(st, tpulse)
    g(d, k) = _sf_gv(d, k)

    # %2: J(UNCD1), or J('1'),   %3: J('2'),
    j1s = first == :one ? [j for j in (lab("1"),) if (j,) in J] : [k[1] for k in rpt_set(st, "UNCD1").keys if k in J]
    j2s = [j for j in (lab("2"),) if (j,) in J]
    cost_l, tax_l, sub_l, out_l, up_l, fx_l = lab("COST"), lab("TAX"), lab("SUB"), lab("OUT"), lab("UP"), lab("FX")
    pg = sol_pgprim(st)

    vintyr = _sf_vintyr(st)                                                       # RTP_VINTYR(R,V,T,P)
    vt_of = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()                     # (v,t) by (r,p)
    for (r, v, t, p) in vintyr
        push!(get!(vt_of, (r, p), NTuple{2,String}[]), (v, t))
    end
    rdcur = Dict{String,Vector{String}}()                                         # RDCUR(R,CUR) by r
    for (r, cur) in rpt_set(st, "RDCUR").keys
        (inR(r) && (cur,) in CUR) && push!(get!(rdcur, r, String[]), cur)
    end
    prc_ts = _eov_group(rpt_set(st, "PRC_TS").keys, (1, 2), (3,), k -> inS(k[3]))  # PRC_TS(R,P,S) by (r,p)
    ts_ann = _eov_group(rpt_set(st, "TS_ANN").keys, (1,), (2,), k -> inS(k[1]) && inS(k[2]))   # TS_ANN(S,TS) by s
    varf = _eov_group(rpt_set(st, "RTPCS_VARF").keys, (1, 2, 3, 4), (5,),         # RTPCS_VARF(R,T,P,C,S) by (r,t,p,c)
                      k -> inR(k[1]) && inT(k[2]) && inP(k[3]) && inC(k[4]) && inS(k[5]))
    rpcs_var = _eov_group(rpt_set(st, "RPCS_VAR").keys, (1, 2, 3), (4,), k -> inS(k[4]))       # RPCS_VAR(R,P,C,S) by (r,p,c)
    rp_ire, rp_stg = rpt_set(st, "RP_IRE"), rpt_set(st, "RP_STG")
    par_flo, par_ire, inouts = D("PAR_FLO"), D("PAR_IRE"), D("F_INOUTS")

    # ---- L17: OPTION CLEAR=%1_ACTC,CLEAR=%1_COMC,CLEAR=%1_FLOC;
    actc = Dict{NTuple{7,String},Float64}()
    comc = Dict{NTuple{5,String},Float64}()
    floc = Dict{NTuple{7,String},Float64}()

    # ---- L22-24: costs based on the overall activity of a process
    ob_act = D("OB_ACT")                                                          # OBJ_ACOST(r,y,p,cur) is OB_ACT(r,p,cur,y)
    if !isempty(j1s) && !isempty(ob_act)
        act_l, stgav = rpt_level(st, "VAR_ACT").values, D("RS_STGAV")
        for (r, v, t, p) in vintyr, cur in get(rdcur, r, String[])
            haskey(ob_act, (r, p, cur, t)) || continue                            # $OBJ_ACOST(R,T,P,CUR)
            a = pulse(r, t, cur, y -> g(ob_act, (r, p, cur, y)))
            stg = (r, p) in rp_stg
            b = GZERO
            for (s,) in get(prc_ts, (r, p), ())
                b += g(act_l, (r, v, t, p, s)) * (stg ? g(stgav, (r, s)) : GNum(1.0))   # POWER(RS_STGAV(R,S),1$RP_STG(R,P))
            end
            x = a * b
            for j in j1s
                _sf_assign!(actc, (j, r, v, t, p, pg, cur), x)
            end
        end
    end

    # ---- L25-28: the start-up, shut-down and ramping costs
    rpc_cur = rpt_set(st, "RPC_CUR")
    if !isempty(j2s) && inC(pg) && !isempty(rpc_cur)
        L, TSL, UPT, BDNEQ = _rl_members(st, "L"), _rl_members(st, "TSL"), _rl_members(st, "UPT"), _rl_members(st, "BDNEQ")
        cstup, cstsd, cstrmp = D("ACT_CSTUP"), D("ACT_CSTSD"), D("ACT_CSTRMP")
        ups_l, upt_l, udp_l = rpt_level(st, "VAR_UPS").values, rpt_level(st, "VAR_UPT").values, rpt_level(st, "VAR_UDP").values
        stgprd = D("RS_STGPRD")
        rp_dpl = rpt_set(st, "RP_DPL")
        # RP_UPS(R,P,TSL,L('UP')), RP_UPT(R,P,UPT,'UP') and RP_UPR(R,P,BDNEQ(BD)) by (r,p)
        ups = _eov_group(rpt_set(st, "RP_UPS").keys, (1, 2), (3,), k -> (k[3],) in TSL && k[4] == up_l && (k[4],) in L)
        upt = _eov_group(rpt_set(st, "RP_UPT").keys, (1, 2), (3,), k -> (k[3],) in UPT && k[4] == up_l)
        upr = _eov_group(rpt_set(st, "RP_UPR").keys, (1, 2), (3,), k -> (k[3],) in BDNEQ)
        # TS_GROUP(R,TSL,S) by (r,tsl), and by r as (tsl,s)
        tsg = _eov_group(rpt_set(st, "TS_GROUP").keys, (1, 2), (3,), k -> (k[2],) in TSL && inS(k[3]))
        tsg_r = _eov_group(rpt_set(st, "TS_GROUP").keys, (1,), (2, 3), k -> (k[2],) in TSL && inS(k[3]))
        for (r, p, c, cur) in rpc_cur.keys
            (inR(r) && inP(p) && c == pg && (cur,) in CUR) || continue
            for (v, t) in get(vt_of, (r, p), ())
                x = GZERO
                for (tsl,) in get(ups, (r, p), ())                                # L26
                    q = GZERO
                    for (s,) in get(tsg, (r, tsl), ())
                        q += g(stgprd, (r, s)) * g(ups_l, (r, v, t, p, s, up_l))
                    end
                    x += pulse(r, t, cur, y -> g(cstup, (r, v, p, tsl, cur))) * q
                end
                for (u,) in get(upt, (r, p), ())                                  # L27
                    q = GZERO
                    for (tsl, s) in get(tsg_r, (r,), ())
                        (r, p, tsl) in rp_dpl || continue
                        q += g(stgprd, (r, s)) * g(upt_l, (r, v, t, p, s, u))
                    end
                    sd = g(cstsd, (r, v, p, u, fx_l, cur)) * q
                    x += pulse(r, t, cur, y -> sd)
                end
                for (bd,) in get(upr, (r, p), ())                                 # L28
                    q = GZERO
                    for (s,) in get(prc_ts, (r, p), ())
                        q += g(stgprd, (r, s)) * g(udp_l, (r, v, t, p, s, bd))
                    end
                    x += pulse(r, t, cur, y -> g(cstrmp, (r, v, p, bd, cur))) * q
                end
                for j in j2s
                    _sf_assign!(actc, (j, r, v, t, p, pg, cur), x)
                end
            end
        end
    end

    # ---- L33-38: commodity added costs and sub/tax
    comnt, compd = D("OBJ_COMNT"), D("OBJ_COMPD")
    if !isempty(comnt) || !isempty(compd)
        net_l, prd_l = rpt_level(st, "VAR_COMNET").values, rpt_level(st, "VAR_COMPRD").values
        keep = k -> inR(k[1]) && inT(k[2]) && inC(k[3]) && inS(k[4])
        bal = _eov_group(rpt_set(st, "RHS_COMBAL").keys, (1, 2, 3), (4,), keep)   # RHS_COMBAL(R,T,C,S) by (r,t,c)
        prd = _eov_group(rpt_set(st, "RHS_COMPRD").keys, (1, 2, 3), (4,), keep)   # RHS_COMPRD(R,T,C,S) by (r,t,c)
        rtc = collect(keys(bal))
        append!(rtc, (k for k in keys(prd) if !haskey(bal, k)))
        # the two sums of L34-35 (types: 'COST') or L37-38 (types: 'TAX' and 'SUB', added)
        function com_sum(r, t, c, cur, types)
            x = GZERO
            for (s,) in get(bal, (r, t, c), ())
                lv = g(net_l, (r, t, c, s))
                iszero(lv) && continue
                x += lv * pulse(r, t, cur, y -> sum(ty -> g(comnt, (r, y, c, s, ty, cur)), types; init=GZERO))
            end
            for (s,) in get(prd, (r, t, c), ())
                lv = g(prd_l, (r, t, c, s))
                iszero(lv) && continue
                x += lv * pulse(r, t, cur, y -> sum(ty -> g(compd, (r, y, c, s, ty, cur)), types; init=GZERO))
            end
            return x
        end
        for (r, t, c) in rtc, cur in get(rdcur, r, String[])
            if !isempty(j1s)                                                      # L33-35
                x = com_sum(r, t, c, cur, (cost_l,))
                for j in j1s
                    _sf_dassign!(comc, (j, r, t, c, cur), x)
                end
            end
            if !isempty(j2s)                                                      # L36-38
                x = com_sum(r, t, c, cur, (tax_l, sub_l))
                for j in j2s
                    _sf_dassign!(comc, (j, r, t, c, cur), x)
                end
            end
        end
    end

    # ---- L45-46: commodity costs associated with imports/exports from outside the study area
    ipric = D("OBJ_IPRIC")
    if !isempty(j1s) && !isempty(ipric)
        rpc = rpt_set(st, "RPC")
        # RPC_IREIO(R,P,C,IE,'OUT') by (r,p,c), and the commodities by (r,p), in the set's order
        keep = k -> k[5] == out_l && inC(k[3]) && (k[4],) in IE && (k[1], k[2], k[3]) in rpc
        ireout = _eov_group(rpt_set(st, "RPC_IREIO").keys, (1, 2, 3), (4,), keep)
        ire_c = Dict{NTuple{2,String},Vector{String}}()
        for k in rpt_set(st, "RPC_IREIO").keys
            keep(k) || continue
            cs = get!(ire_c, (k[1], k[2]), String[])
            k[3] in cs || push!(cs, k[3])
        end
        for (r, v, t, p) in vintyr
            (r, p) in rp_ire || continue
            for c in get(ire_c, (r, p), String[]), cur in get(rdcur, r, String[])
                x = GZERO
                for (s,) in get(varf, (r, t, p, c), ()), (ie,) in ireout[(r, p, c)]
                    fl = g(par_ire, (r, v, t, p, c, s, ie))
                    iszero(fl) && continue
                    x += pulse(r, t, cur, y -> g(ipric, (r, y, p, c, s, ie, cur))) * fl
                end
                for j in j1s
                    _sf_dassign!(floc, (j, r, v, t, p, c, cur), x)
                end
            end
        end
    end

    # ---- L51: OPTION TRACKPC < PAR_FLO;
    trackpc = Set{NTuple{3,String}}((k[1], k[4], k[5]) for k in keys(par_flo))

    # OBJ_VFLO(R,P,C,CUR,'COST') and OBJ_VFLO(R,P,C,CUR,'TAX'), in the set's order
    vflo = rpt_set(st, "OBJ_VFLO")
    vflo_of(ty) = [(k[1], k[2], k[3], k[4]) for k in vflo.keys if k[5] == ty && inR(k[1]) && inP(k[2]) && inC(k[3]) && (k[4],) in CUR]
    vflo_cost = isempty(j1s) ? NTuple{4,String}[] : vflo_of(cost_l)
    vflo_tax = isempty(j2s) ? NTuple{4,String}[] : vflo_of(tax_l)
    if !isempty(vflo_cost) || !isempty(vflo_tax)
        fcos, fdel, ftax = D("OB_FCOS"), D("OB_FDEL"), D("OB_FTAX")               # OBJ_FCOST(r,y,p,c,s,cur) is OB_FCOS(r,p,c,s,cur,y)
        # SUM(TS_ANN(S,TS),Σy[the costs `ds` at (R,y,P,C,TS,CUR), added])
        function ann(r, t, p, c, s, cur, ds)
            x = GZERO
            for (ts,) in get(ts_ann, (s,), ())
                x += pulse(r, t, cur, y -> sum(d -> g(d, (r, p, c, ts, cur, y)), ds; init=GZERO))
            end
            return x
        end
        # SUM(RPC_IRE(R,P,C,IE), PAR_IRE(R,V,T,P,C,S,IE)) + SUM(IO$F_INOUTS(R,V,T,P,C,S,IO),F_INOUTS(R,V,T,P,C,S,IO))
        rpc_ire = _eov_group(rpt_set(st, "RPC_IRE").keys, (1, 2, 3), (4,), k -> (k[4],) in IE)
        ios = [k[1] for k in rpt_set(st, "IO").keys]
        function trade(r, v, t, p, c, s)
            x = GZERO
            for (ie,) in get(rpc_ire, (r, p, c), ())
                x += g(par_ire, (r, v, t, p, c, s, ie))
            end
            for io in ios
                x += g(inouts, (r, v, t, p, c, s, io))
            end
            return x
        end
        # cal_caps.mod L17-28 for one (r,v,t,p,c,cur), summed over ANNUAL(S)
        icom, ocom, cpt, cio = D("COEF_ICOM"), D("COEF_OCOM"), D("COEF_CPT"), D("COEF_CIO")
        ncap_com, pasti, yrfr, rs_fr = D("NCAP_COM"), D("NCAP_PASTI"), D("G_YRFR"), D("RS_FR")
        ncap_l, scap_l = rpt_level(st, "VAR_NCAP").values, rpt_level(st, "VAR_SCAP").values
        cptyr, vntrt, prc_rcap = rpt_set(st, "RTP_CPTYR"), rpt_set(st, "VNTRT"), rpt_set(st, "PRC_RCAP")
        MILESTONYR, MODLYEAR = _rl_members(st, "MILESTONYR"), _rl_members(st, "MODLYEAR")
        annual = [k[1] for k in rpt_set(st, "ANNUAL").keys if inS(k[1])]
        function cal_caps(r, v, t, p, c, cur, ds)
            x = GZERO
            for s in annual
                w = GZERO                                                         # SUM(RPCS_VAR(R,P,C,TS), RS_FR(R,TS,S) * %2)
                for (ts,) in get(rpcs_var, (r, p, c), ())
                    fr = g(rs_fr, (r, ts, s))
                    iszero(fr) && continue
                    e = GZERO                                                     # SUM(TS_ANN(TS,SL),Σy[...(R,y,P,C,SL,CUR)])
                    for (sl,) in get(ts_ann, (ts,), ())
                        e += pulse(r, t, cur, y -> sum(d -> g(d, (r, p, c, sl, cur, y)), ds; init=GZERO))
                    end
                    w += fr * e
                end
                a = g(icom, (r, v, t, p, c)) + g(ocom, (r, v, t, p, c))
                if !iszero(a)                                                     # L20-22
                    x += a * g(yrfr, (r, s)) * (gif(g(ncap_l, (r, v, p)), (v,) in MILESTONYR) + g(pasti, (r, v, p))) * w
                end
                if (r, v, t, p) in cptyr                                          # L24-27
                    for io in ios
                        haskey(ncap_com, (r, v, p, c, io)) || continue
                        ret = gif(gif(g(scap_l, (r, v, t, p)), (v, t) in vntrt && (t,) in MODLYEAR), (r, p) in prc_rcap)
                        x += g(cpt, (r, v, t, p)) * g(ncap_com, (r, v, p, c, io)) * g(yrfr, (r, s)) *
                             (gif(g(ncap_l, (r, v, p)), inT(v)) + g(pasti, (r, v, p)) - ret) * w * (GNum(1.0) + g(cio, (r, v, t, p, c, io)))
                    end
                end
            end
            return x
        end
        # VNT(V,T) by v; RPC_CAPFLO(R,V,P,C) by (r,p,c), as v
        vnt = _eov_group(rpt_set(st, "VNT").keys, (1,), (2,), k -> inV(k[1]) && inT(k[2]))
        capflo = _eov_group(rpt_set(st, "RPC_CAPFLO").keys, (1, 3, 4), (2,), k -> inR(k[1]) && inV(k[2]) && inP(k[3]) && inC(k[4]))
        rpc_stg = rpt_set(st, "RPC_STG")
        sin_l, sout_l, stg_eff = rpt_level(st, "VAR_SIN").values, rpt_level(st, "VAR_SOUT").values, D("STG_EFF")

        # ---- L52-54: flow level costs
        for (r, p, c, cur) in vflo_cost
            (r, p, c) in trackpc || continue
            for (v, t) in get(vt_of, (r, p), ())
                x = GZERO
                for (s,) in get(varf, (r, t, p, c), ())
                    fl = g(par_flo, (r, v, t, p, c, s))
                    iszero(fl) && continue
                    x += ann(r, t, p, c, s, cur, (fcos, fdel)) * fl
                end
                for j in j1s
                    _sf_assign!(floc, (j, r, v, t, p, c, cur), x)
                end
            end
        end
        # ---- L56-58: the flows of a storage process
        for (r, p, c, cur) in vflo_cost
            (r, p, c) in rpc_stg || continue
            for (v, t) in get(vt_of, (r, p), ())
                x = GZERO
                eff = g(stg_eff, (r, v, p))
                for (s,) in get(rpcs_var, (r, p, c), ())
                    si, so = g(sin_l, (r, v, t, p, c, s)), g(sout_l, (r, v, t, p, c, s))
                    (iszero(si) && iszero(so)) && continue
                    for (ts,) in get(ts_ann, (s,), ())
                        x += pulse(r, t, cur, y -> si * g(fcos, (r, p, c, ts, cur, y)) + so * eff * g(fdel, (r, p, c, ts, cur, y)))
                    end
                end
                for j in j1s
                    _sf_assign!(floc, (j, r, v, t, p, c, cur), x)
                end
            end
        end
        # ---- L60-67: the flows of a trade process, added to L45-46
        for (r, p, c, cur) in vflo_cost
            (r, p) in rp_ire || continue
            for (v, t) in get(vt_of, (r, p), ())
                y0 = GZERO
                for (s,) in get(varf, (r, t, p, c), ())
                    fl = trade(r, v, t, p, c, s)
                    iszero(fl) && continue
                    y0 += ann(r, t, p, c, s, cur, (fcos, fdel)) * fl
                end
                for j in j1s
                    k = (j, r, v, t, p, c, cur)
                    _sf_assign!(floc, k, g(floc, k) + y0)
                end
            end
        end
        # ---- L70-74: "handle the fact that commodity costs may be associated with capacity"
        for (r, p, c, cur) in vflo_cost, (v,) in get(capflo, (r, p, c), ()), (t,) in get(vnt, (v,), ())
            y0 = cal_caps(r, v, t, p, c, cur, (fcos, fdel))
            for j in j1s
                k = (j, r, v, t, p, c, cur)
                _sf_assign!(floc, k, g(floc, k) + y0)
            end
        end
        # ---- L80-82: flow level tax/sub
        for (r, p, c, cur) in vflo_tax
            (r, p, c) in trackpc || continue
            for (v, t) in get(vt_of, (r, p), ())
                x = GZERO
                for (s,) in get(varf, (r, t, p, c), ())
                    fl = g(par_flo, (r, v, t, p, c, s))
                    iszero(fl) && continue
                    x += ann(r, t, p, c, s, cur, (ftax,)) * fl
                end
                for j in j2s
                    _sf_assign!(floc, (j, r, v, t, p, c, cur), x)
                end
            end
        end
        # ---- L84-90: the flows of a trade process (not added to the entry)
        for (r, p, c, cur) in vflo_tax
            (r, p) in rp_ire || continue
            for (v, t) in get(vt_of, (r, p), ())
                x = GZERO
                for (s,) in get(varf, (r, t, p, c), ())
                    fl = trade(r, v, t, p, c, s)
                    iszero(fl) && continue
                    x += ann(r, t, p, c, s, cur, (ftax,)) * fl
                end
                for j in j2s
                    _sf_assign!(floc, (j, r, v, t, p, c, cur), x)
                end
            end
        end
        # ---- L93-97: "handle the fact that commodity costs may be associated with capacity"
        for (r, p, c, cur) in vflo_tax, (v,) in get(capflo, (r, p, c), ()), (t,) in get(vnt, (v,), ())
            y0 = cal_caps(r, v, t, p, c, cur, (ftax,))
            for j in j2s
                k = (j, r, v, t, p, c, cur)
                _sf_assign!(floc, k, g(floc, k) + y0)
            end
        end
    end
    # ---- L98: OPTION CLEAR=TRACKPC;
    rpt_clear!(st, "TRACKPC")

    # ---- L103-104: commodity blending costs
    ble_opr = rpt_set(st, "BLE_OPR")
    if !isempty(j1s) && !isempty(ble_opr)
        BLE, OPR = _rl_members(st, "BLE"), _rl_members(st, "OPR")
        blndv, blnd_l = D("OBJ_BLNDV"), rpt_level(st, "VAR_BLND").values
        oprs = _eov_group(ble_opr.keys, (1, 2), (3,), k -> inR(k[1]) && (k[2],) in BLE && (k[3],) in OPR && inC(k[2]))
        for ((r, ble), os) in oprs, (t,) in rpt_set(st, "T").keys, cur in get(rdcur, r, String[])
            y0 = GZERO
            for (opr,) in os
                lv = g(blnd_l, (r, t, ble, opr))
                iszero(lv) && continue
                y0 += pulse(r, t, cur, y -> g(blndv, (r, y, ble, opr, cur))) * lv
            end
            for j in j1s
                k = (j, r, t, ble, cur)
                _sf_assign!(comc, k, g(comc, k) + y0)
            end
        end
    end

    rpt_put!(st, "PAR_ACTC", GamsParam{7}("PAR_ACTC", collect(keys(actc)), actc))
    rpt_put!(st, "PAR_COMC", GamsParam{5}("PAR_COMC", collect(keys(comc)), comc))
    return rpt_put!(st, "PAR_FLOC", GamsParam{7}("PAR_FLOC", collect(keys(floc)), floc))
end
