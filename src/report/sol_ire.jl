# sol_ire.rpt L8-20 (TIMES v4.9.8): the levels and marginals of the trade flows, and the auxiliary
# flows of trade processes. M1.6 change 5 (docs/m16-plan.md, "The changes", row 5).
#
# Who includes sol_ire.rpt (grep of the v4.9.8 source), with the arguments as written:
#   rptlite.rpt L144, rptmain.rpt L66, rptmain.stc L80, rptmain.tm L26,
#   rpt_ext.mlf L23, solprep.msa L15                         no argument
#   rptmain.stc L118                                         GLOBAL ,SOW SUM(SW_T(T,SOW),SW_TPROB(T,SOW)* )
# This file translates the first form; it is called for rptlite.rpt L144 only (`rptlite_flows!`,
# src/report/rptlite.jl) and checked there, on deterministic runs. The second form (a SOW index;
# its fourth argument `)` switches L11 on) is not translated.
#
# The control variables, with no argument:
# - L8 `$SET SRC 'PAR_IRE(R,V,T,P,C,S,IE)' SET%1 V VAR`: `%V%` is `VAR`; `%SRC%` is PAR_IRE.
# - L9, L10: `%SWS%` and `%SWD%`, the right-hand sides of L14 and L15, with `%2` empty.
# - L11 `$IF '%4'==) ...` does not apply (`%4` is empty).
# - L18 `$IF DEFINED RTP_FFCS $SET MX ...` does not apply in a deterministic run (RTP_FFCS is
#   declared by stages.stc L215 alone), so the `%MX%` of L19 is the one that is visible there.
#   No file on the include path (maindrv.mod, rptmain.mod, rptlite.rpt, sol_ire.rpt) has a
#   `$SET MX`, and a `$SET` of another file is not seen here (G62), so it is the global one:
#   setglobs.gms L356 sets it to `%X1%`, empty on the second pass (L374 `$SETLOCAL X1 ''
#   GOTO RESET`), and maindrv.mod L30 (`$ %MX% SETGLOBAL MX`) sets it empty again after
#   readbprice.mod L23. recurrin.stc L38 gives it a value in a stochastic run only. So `%MX%` is
#   empty, and so are `%3` and `%4`.
#
# GAMS semantics relied on (docs/discrepancies.md): G3, G6 (EPS), G8 and G27 (index filters), G24
# (an assignment of 0 removes the record), G34 (a term under a false `$`-condition is not
# evaluated; a division by EPS is an execution error), G113 (L15's division by an absent
# PRC_ACTFLO is an execution error for every member), G62.

"""
    sol_ire!(st) -> st

sol_ire.rpt with no argument:

```
L13  OPTION CLEAR=PAR_IRE,CLEAR=PAR_IREM;
L14  PAR_IRE(RTP_VINTYR(R,V,T,P),C,S,IE)\$(RTPCS_VARF(R,T,P,C,S)\$RPC_IRE(R,P,C,IE)) =
       VAR_IRE.L(R,V,T,P,C,S,IE)\$(NOT RPC_AIRE(R,P,C))+(VAR_ACT.L(R,V,T,P,S)*PRC_ACTFLO(R,V,P,C))\$RPC_AIRE(R,P,C);
L15  PAR_IREM(RTP_VINTYR(R,V,T,P),C,S,IE)\$(RTPCS_VARF(R,T,P,C,S)\$RPC_IRE(R,P,C,IE)) =
       VAR_IRE.M(R,V,T,P,C,S,IE)\$(NOT RPC_AIRE(R,P,C))+(VAR_ACT.M(R,V,T,P,S)/PRC_ACTFLO(R,V,P,C))\$RPC_AIRE(R,P,C);
L19  F_INOUTS(F_IOSET(R,V,T,P,COM,S,IO)) =
L20    SUM(RPC_IRE(R,P,C,IE),IRE_FLOSUM(R,T,P,C,S,IE,COM,IO)*(PAR_IRE(R,V,T,P,C,S,IE)));
```

- L13: PAR_IRE and PAR_IREM start empty, whatever the state held.
- L14, L15: for every (r,v,t,p) of RTP_VINTYR, c, s and ie with (r,t,p,c,s) in RTPCS_VARF and
  (r,p,c,ie) in RPC_IRE. Where (r,p,c) is not in RPC_AIRE the value is the trade variable's;
  where it is (REDUCE substituted the trade flow by the activity), it is VAR_ACT.L times
  PRC_ACTFLO, or VAR_ACT.M divided by it. The term under the false condition is not evaluated,
  so the division of L15 runs only under RPC_AIRE, and there for every member of the domain: an
  absent (G113) or EPS (G34) PRC_ACTFLO is GAMS's execution error, a `DomainError` here. A value of
  exact zero leaves no record (G24); EPS stays.
  The division of L15 has no multiplication around it (`x/a`, not `x*(1/a)`). Run in GAMS
  54.6.1 with sol_ire.rpt itself on a small solved model (G113): an execution error for every
  member under RPC_AIRE where PRC_ACTFLO is absent or EPS, also where VAR_ACT has no column;
  as here. This is GAMS's own outcome, not the known difference K5 of sol_flo.red L22, L25
  and L26 (`_sf_inv_actflo`, src/report/sol_flo.jl). The message is the general one of a
  division (`/` of `GNum`, src/model/gams_data.jl: "division by EPS (GAMS: division by zero)",
  or "by 0.0" for an absent entry); unlike K5's it names neither the line nor the entry.
  VAR_ACT is read as it stands after rptlite.rpt L142-143 (GAMS's order). Those lines write
  VAR_ACT only for NO_ACT, which holds no process with a commodity in RPC_AIRE (the header
  of src/report/sol_flo.jl), so in a TIMES run L14-15 read the solver's VAR_ACT.
- L19-20: "emissions & auxiliary flows from IRE". For every member of F_IOSET (rptlite.rpt
  L130), the sum over the (c,ie) of RPC_IRE(r,p,.,.), in the set's order, of IRE_FLOSUM times
  the PAR_IRE of L14. A plain `=`: a member whose sum is an exact zero keeps no record. An
  entry of F_INOUTS outside F_IOSET is left alone.
- The indices filter (G8, G27): r in R, v in V, t in T, p in P, c in C, com in COM, s in
  ALL_TS, ie in IE, io in IO.

Refused: a state that declares RTP_FFCS (L18).

# GAMS: sol_ire.rpt L8-20, v4.9.8
"""
function sol_ire!(st::ReportState)
    _sf_no_ffcs(st, "sol_ire.rpt L18")
    R, V, T, P = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P")
    C, COM, S, IE, IO = _rl_members(st, "C"), _rl_members(st, "COM"), _rl_members(st, "S"), _rl_members(st, "IE"), _rl_members(st, "IO")
    vt = _sf_vintages(_sf_vintyr(st))
    actflo = rpt_param(st, "PRC_ACTFLO")
    aire = rpt_set(st, "RPC_AIRE")
    actL, actM = rpt_level(st, "VAR_ACT"), rpt_marginal(st, "VAR_ACT")
    ireL, ireM = rpt_level(st, "VAR_IRE"), rpt_marginal(st, "VAR_IRE")
    # RPC_IRE(R,P,C,IE) by (r,p) and by (r,p,c), in the set's order
    rpcire = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()
    ies = Dict{NTuple{3,String},Vector{String}}()
    for (r, p, c, ie) in rpt_set(st, "RPC_IRE").keys
        ((r,) in R && (p,) in P && (c,) in C && (ie,) in IE) || continue
        push!(get!(rpcire, (r, p), NTuple{2,String}[]), (c, ie))
        push!(get!(ies, (r, p, c), String[]), ie)
    end
    # L13: OPTION CLEAR=PAR_IRE,CLEAR=PAR_IREM;
    par_ire = Dict{NTuple{7,String},Float64}()
    par_irem = Dict{NTuple{7,String},Float64}()
    # L14, L15
    for (r, t, p, c, s) in rpt_set(st, "RTPCS_VARF").keys
        ((r,) in R && (t,) in T && (p,) in P && (c,) in C && (s,) in S) || continue
        cie = get(ies, (r, p, c), nothing)
        cie === nothing && continue
        sub = (r, p, c) in aire
        for v in get(vt, (r, t, p), String[]), ie in cie
            k = (r, v, t, p, c, s, ie)
            if sub
                f = gv(actflo, (r, v, p, c))
                _sf_assign!(par_ire, k, gv(actL, (r, v, t, p, s)) * f)            # L14, %SWS%
                _sf_assign!(par_irem, k, gv(actM, (r, v, t, p, s)) / f)           # L15, %SWD%
            else
                _sf_assign!(par_ire, k, gv(ireL, k))
                _sf_assign!(par_irem, k, gv(ireM, k))
            end
        end
    end
    rpt_put!(st, "PAR_IRE", GamsParam{7}("PAR_IRE", collect(keys(par_ire)), par_ire))
    rpt_put!(st, "PAR_IREM", GamsParam{7}("PAR_IREM", collect(keys(par_irem)), par_irem))
    # L19-20
    flosum = rpt_param(st, "IRE_FLOSUM")
    inouts = copy(rpt_param(st, "F_INOUTS").values)
    for k in rpt_set(st, "F_IOSET").keys
        r, v, t, p, com, s, io = k
        ((r,) in R && (v,) in V && (t,) in T && (p,) in P && (com,) in COM && (s,) in S && (io,) in IO) || continue
        x = GZERO
        for (c, ie) in get(rpcire, (r, p), NTuple{2,String}[])
            x += gv(flosum, (r, t, p, c, s, ie, com, io)) * _sf_gv(par_ire, (r, v, t, p, c, s, ie))
        end
        _sf_assign!(inouts, k, x)
    end
    return rpt_put!(st, "F_INOUTS", GamsParam{7}("F_INOUTS", collect(keys(inouts)), inouts))
end
