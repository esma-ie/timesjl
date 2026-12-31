# sol_flo.red L11-43 (TIMES v4.9.8): the flow levels and marginals for the reports, with the flows
# that REDUCE substituted put back. M1.6 change 5 (docs/m16-plan.md, "The changes", row 5).
#
# Who includes sol_flo.red (grep of the v4.9.8 source), with the arguments as written:
#   rptlite.rpt L142, rptmain.rpt L61, rptmain.stc L78, rptmain.tm L24,
#   rpt_ext.mlf L22, solprep.msa L14                         PAR_FLO '' .L
#   rptlite.rpt L143, rptmain.rpt L62, rptmain.stc L79, rptmain.tm L25, rpt_ext.mlf L64
#                                                            PAR_FLO M .M
#   rptmain.stc L117                                         %V%_FLO .L .L GLOBAL ,SOW $SW_T(T,SOW)
# This file translates the first two forms (`%4`, `%5` and `%6` empty); it is called for
# rptlite.rpt L142-143 only (`rptlite_flows!`, src/report/rptlite.jl) and checked there, on
# deterministic runs. The third form (a SOW index) is not translated.
#
# The control variables, as they stand when rptlite.rpt L142-143 include the file:
# - L11 `$SET SHP1 "" SET SHP2 "" SET SHP3 "" SET TST '$PRC_VINT(R,P)' SET%4 V VAR`: with `%4`
#   empty the last part reads `SET V VAR`, so `%V%` is `VAR`: `%V%_FLO%3` is VAR_FLO.L or VAR_FLO.M.
# - L12 `$SET SHG1 ",P,%PGPRIM%,C" SET SHG ',P,CG1,C'`. %PGPRIM% is `'ACT'` unless the run file
#   sets it (initmty.mod L138: `$IF NOT SET PGPRIM $SETGLOBAL PGPRIM "'ACT'"`).
# - L13 `$IF DEFINED RTP_FFCS` stands alone on its line, so it applies to L14 only (G47). RTP_FFCS
#   is declared by stages.stc L215 alone (the stochastic and sensitivity runs). In a deterministic
#   run it is not declared, L14 is skipped, and `%SOW%` is not used.
# - L15 always runs. %SHFF% is `1+RTP_FFC` (setglobs.gms L353), so
#     %SHP1% is `*(1+RTP_FFCX(R,V,T,P,'ACT',C)$PRC_VINT(R,P))`
#     %SHP3% is `*(1+RTP_FFCX(R,V,T,P,CG1,C)$PRC_VINT(R,P))`
#   (`$` binds tighter than `+`: 1 plus the shape entry of a vintaged process).
# - `%5` and `%6` are empty.
#
# The statements, in GAMS's order (the order changes results: L21 and L22 read VAR_ACT before
# L25-28 write it, L35-36 read it after):
#   L18      target $= VAR_FLO.L                      first call only (`$IF '%2'==''`)
#   L21      the activity flows, levels               `$IF '%3'=='.L'`
#   L22      the activity flows, marginals            `$IF '%3'=='.M'`
#   L25-26   VAR_ACT.L of the NO_ACT processes        `$IF '%3'=='.L'`
#   L27-28   VAR_ACT.M of the NO_ACT processes        `$IF '%3'=='.M'`
#   L31      `$IF '%3'=='.M' $EXIT`: the second call ends here
#   L34-37   the flows substituted through FLO_FUNC (RPC_FFUNC)
#   L40-43   the emission flows (RPC_EMIS)
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G6 (EPS
# arithmetic, `GNum`), G8 and G27 (a subset or an alias of one used as an index filters), G24
# (`$=` assigns where the right-hand side is nonzero or EPS; an assignment of 0 removes the
# record), G34 (a division by zero or EPS is an execution error; a term under a false
# `$`-condition is not evaluated), G47, G51 (the right-hand side is read from the values before
# the statement).

# A value of a Dict that holds a parameter or an attribute with GamsParam's semantics (absent:
# an exact zero; present 0.0: EPS).
function _sf_gv(d::Dict{K,Float64}, k::K) where {K}
    x = get(d, k, nothing)
    x === nothing && return GZERO
    return x == 0.0 ? GEPS : GNum(x)
end

# `d(k) = x`: an exact zero removes the record (G24).
_sf_assign!(d::Dict{K,Float64}, k::K, x::GNum) where {K} = iszero(x) ? (delete!(d, k); d) : (d[k] = x.v; d)
# `d(k) $= x`: assigned where x is nonzero or EPS, left alone otherwise (G24).
_sf_dassign!(d::Dict{K,Float64}, k::K, x::GNum) where {K} = (iszero(x) || (d[k] = x.v); d)

"""
    sol_pgprim(st) -> String

The label `%PGPRIM%` stands for, as the state spells it: `ACT` unless the run file sets PGPRIM
(`\$IF NOT SET PGPRIM \$SETGLOBAL PGPRIM "'ACT'"`). The quotes of the value are not part of the
label.

# GAMS: initmty.mod L138, v4.9.8
"""
sol_pgprim(st::ReportState) = rpt_spelling(st, strip(get(st.switches, "PGPRIM", "ACT"), ['\'', '"']))

# sol_flo.red L13-14 and sol_ire.rpt L18: `$IF DEFINED RTP_FFCS`. A dump does not say whether a
# symbol is DEFINED (G35), and L14 needs `%SOW%`: a state that declares RTP_FFCS is refused.
function _sf_no_ffcs(st::ReportState, where::AbstractString)
    rpt_has(st, "RTP_FFCS") &&
        throw(ArgumentError("$where (`\$IF DEFINED RTP_FFCS`: the shape factor of the stochastic and " *
                            "sensitivity runs, stages.stc L215) is not translated"))
    return nothing
end

# RTP_VINTYR(R,V,T,P) with r in R, v in V, t in T and p in P, in the set's order.
function _sf_vintyr(st::ReportState)
    R, V, T, P = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P")
    return [k for k in rpt_set(st, "RTP_VINTYR").keys if (k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P]
end

# The vintages of RTP_VINTYR by (r,t,p), in the set's order.
function _sf_vintages(vintyr)
    vt = Dict{NTuple{3,String},Vector{String}}()
    for (r, v, t, p) in vintyr
        push!(get!(vt, (r, t, p), String[]), v)
    end
    return vt
end

# The sums of sol_flo.red L25-28 for one statement: for each (r,v,t,p) of `rvtps` and each column
# `col` of `cols(r, p)` (a commodity, or a commodity and IMP/EXP), in order, the records
# `by[(r,v,t,p,col...)]` (a list of timeslice => value) times `factor(r, v, p, c)`, summed by
# timeslice. `factor` is called once per (r,v,t,p) and column, whether or not a record is there:
# GAMS evaluates the right-hand side over the whole domain of the left-hand side, so a division
# inside `factor` fails there as it does in GAMS (G34).
function _sf_noact_sums(rvtps, cols, by, factor)
    out = Dict{NTuple{5,String},GNum}()
    for (r, v, t, p) in rvtps
        for col in cols(r, p)
            f = factor(r, v, p, col[1])
            for (s, x) in get(by, (r, v, t, p, col...), ())
                k = (r, v, t, p, s)
                out[k] = get(out, k, GZERO) + x * f
            end
        end
    end
    return out
end

"""
    sol_flo!(st, target, suffix, attr) -> st

sol_flo.red with `%1` = `target`, `%2` = `suffix`, `%3` = `attr` (`".L"` or `".M"`) and `%4` to
`%6` empty: the parameter `target * suffix` gets the flows of every process, and VAR_ACT gets the
activity of the processes that have no activity variable. The control variables are resolved in
the file header. The statements, as GAMS reads them for `PAR_FLO '' .L` and `PAR_FLO M .M`:

```
L18  PAR_FLO(R,V,T,P,C,S) \$= VAR_FLO.L(R,V,T,P,C,S);                                  (%2 empty only)
L21  PAR_FLO(RTP_VINTYR(R,V,T,P),C,S)\$PRC_TS(R,P,S) \$= SUM(RPC_ACT(RP_PGACT(R,P),C),VAR_ACT.L(R,V,T,P,S)*PRC_ACTFLO(R,V,P,C));
L22  PAR_FLOM(RTP_VINTYR(R,V,T,P),C,S)\$PRC_TS(R,P,S) \$= SUM(RPC_ACT(RP_PGACT(R,P),C),VAR_ACT.M(R,V,T,P,S)*(1/PRC_ACTFLO(R,V,P,C)));
L25  VAR_ACT.L(RTP_VINTYR(R,V,T,P),S) \$= SUM(RPC_PG(RP_FLO(NO_ACT(R,P)),C),VAR_FLO.L(R,V,T,P,C,S)*(1/PRC_ACTFLO(R,V,P,C)));
L26  VAR_ACT.L(RTP_VINTYR(R,V,T,P),S) \$= SUM(RPC_IRE(RPC_PG(NO_ACT(R,P),C),IE)\$RP_AIRE(R,P,IE),VAR_IRE.L(R,V,T,P,C,S,IE)*(1/PRC_ACTFLO(R,V,P,C)));
L27  VAR_ACT.M(R,V,T,P,S) \$= SUM(RPC_PG(RP_FLO(NO_ACT(R,P)),C),VAR_FLO.M(R,V,T,P,C,S)*PRC_ACTFLO(R,V,P,C));
L28  VAR_ACT.M(R,V,T,P,S) \$= SUM(RPC_IRE(RPC_PG(NO_ACT(R,P),C),IE)\$RP_AIRE(R,P,IE),VAR_IRE.M(R,V,T,P,C,S,IE)*PRC_ACTFLO(R,V,P,C));
L31  \$IF '%3'=='.M' \$EXIT
L34  PAR_FLO(RTP_VINTYR(R,V,T,P),C,S)\$(RTPCS_VARF(R,T,P,C,S)\$RPC_FFUNC(R,P,C)) =
L35    SUM((RPC_ACT(R,P,COM),RS_TREE(R,S,TS))\$VAR_ACT.L(R,V,T,P,TS),
L36      VAR_ACT.L(R,V,T,P,TS) * RS_FR(R,S,TS)*(1+RTCS_FR(R,T,COM,S,TS)) *
L37      ( ACT_FLO(R,V,P,C,S)*(1+RTP_FFCX(R,V,T,P,'ACT',C)\$PRC_VINT(R,P)) ));
L40  PAR_FLO(RTP_VINTYR(R,V,T,P),C,S)\$(RTPCS_VARF(R,T,P,C,S)\$RPC_EMIS(R,P,C)) =
L41     SUM((FS_EMIT(R,P,C,CG1,COM),RS_TREE(R,S,TS))\$PAR_FLO(R,V,T,P,COM,TS),
L42           PAR_FLO(R,V,T,P,COM,TS) * RS_FR(R,S,TS)*(1+RTCS_FR(R,T,COM,S,TS)) *
L43           COEF_PTRAN(R,V,P,CG1,COM,C,TS)*(1+RTP_FFCX(R,V,T,P,CG1,C)\$PRC_VINT(R,P)));
```

- The indices filter (G8, G27): r in R, v in V (MODLYEAR), t in T (MILESTONYR), p in P, c in C
  and com in COM, s and ts in ALL_TS, ie in IE, cg1 in COM_GRP.
- L18 copies every level of VAR_FLO that is nonzero or EPS (`\$=`, G24). L18 is skipped in the
  second call: PAR_FLOM gets no marginal of a flow variable, only L22.
- L21, L22: the sum has at most one term, since r, p and c are fixed by the left-hand side:
  the term is there when (r,p) is in RP_PGACT and (r,p,c) in RPC_ACT. They read VAR_ACT as it
  is before L25-28.
- L22, L25, L26: `1/PRC_ACTFLO` is evaluated for every member of the left-hand side's domain
  and of the sum, also where the level or marginal is zero: an absent or EPS PRC_ACTFLO there
  is GAMS's execution error (G34) and a `DomainError` here.
- L25 to L28 are `\$=`: VAR_ACT keeps its value where the sum is an exact zero. L25 and L26 run
  over RTP_VINTYR, L27 and L28 over every (r,v,t,p,s). The sums run in the order of RPC_PG
  (L25, L27) and RPC_IRE (L26, L28). A key without a VAR_ACT record gets one, its other
  attributes at GAMS's defaults (`rpt_put_attr!`).
- L34-37 and L40-43 are plain `=`: every entry of the left-hand side's domain is assigned, and
  one whose sum is an exact zero is removed (G24), also when L18 or L21 had filled it. The sums
  run with the first set outside (RPC_ACT, FS_EMIT) and RS_TREE inside.
  L35-36 read VAR_ACT.L after L25-26.
- L41-42 read PAR_FLO, the parameter L40 assigns: the values before the statement (G51), so
  an emission of a commodity that is itself an emission of the same process (assigned by this
  same statement) is computed from that commodity's value after L34-37, not from its new one.
- `1+RTP_FFCX(...)\$PRC_VINT(R,P)`: 1 plus the shape entry when (r,p) is in PRC_VINT, else 1.

Refused: a state that declares RTP_FFCS (L13-14), and any `attr` but `.L` and `.M`.

# GAMS: sol_flo.red L11-43, v4.9.8
"""
function sol_flo!(st::ReportState, target::AbstractString, suffix::AbstractString, attr::AbstractString)
    attr in (".L", ".M") || throw(ArgumentError("sol_flo.red: %3 is $(repr(attr)); `.L` or `.M`"))
    _sf_no_ffcs(st, "sol_flo.red L13-14")
    name = String(target) * String(suffix)                                        # %1%2
    col = attr == ".L" ? "level" : "marginal"
    R, V, T, P = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P")
    C, COM, S, IE = _rl_members(st, "C"), _rl_members(st, "COM"), _rl_members(st, "S"), _rl_members(st, "IE")
    CG1 = _rl_members(st, "CG1")
    vintyr = _sf_vintyr(st)
    actflo = rpt_param(st, "PRC_ACTFLO")
    one = GNum(1.0)
    out = copy(rpt_param(st, name).values)
    flo = rpt_attr(st, "VAR_FLO", col)
    act = copy(rpt_attr(st, "VAR_ACT", col).values)        # VAR_ACT%3, written by L25-28

    # L18: $IF '%2'=='' %1(R,V,T,P,C,S) $= VAR_FLO%3(R,V,T,P,C,S);
    if suffix == ""
        for (k, x) in flo.values
            ((k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P && (k[5],) in C && (k[6],) in S) || continue
            out[k] = x
        end
    end

    # L21, L22: the activity flows. RPC_ACT(RP_PGACT(R,P),C) by (r,p); PRC_TS(R,P,S) by (r,p)
    pgact = rpt_set(st, "RP_PGACT")
    actc = Dict{NTuple{2,String},Vector{String}}()
    for (r, p, c) in rpt_set(st, "RPC_ACT").keys
        ((r,) in R && (p,) in P && (c,) in C && (r, p) in pgact) && push!(get!(actc, (r, p), String[]), c)
    end
    if !isempty(actc)
        prcts = Dict{NTuple{2,String},Vector{String}}()
        for (r, p, s) in rpt_set(st, "PRC_TS").keys
            (s,) in S && haskey(actc, (r, p)) && push!(get!(prcts, (r, p), String[]), s)
        end
        for (r, v, t, p) in vintyr
            cs = get(actc, (r, p), nothing)
            cs === nothing && continue
            for s in get(prcts, (r, p), String[]), c in cs
                a = _sf_gv(act, (r, v, t, p, s))
                x = attr == ".L" ? a * gv(actflo, (r, v, p, c)) :                 # L21
                    a * (one / gv(actflo, (r, v, p, c)))                          # L22
                _sf_dassign!(out, (r, v, t, p, c, s), x)
            end
        end
    end

    # L25-28: "Set NO_ACT flows to activity; they were not substituted"
    no_act, rp_flo, rpc_pg, rp_aire = rpt_set(st, "NO_ACT"), rpt_set(st, "RP_FLO"), rpt_set(st, "RPC_PG"), rpt_set(st, "RP_AIRE")
    if !isempty(no_act)
        # RPC_PG(RP_FLO(NO_ACT(R,P)),C) by (r,p), and RPC_IRE(RPC_PG(NO_ACT(R,P),C),IE)$RP_AIRE(R,P,IE) by (r,p)
        pgc = Dict{NTuple{2,String},Vector{Tuple{String}}}()
        for (r, p, c) in rpc_pg.keys
            ((r,) in R && (p,) in P && (c,) in C && (r, p) in no_act && (r, p) in rp_flo) && push!(get!(pgc, (r, p), Tuple{String}[]), (c,))
        end
        irec = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()
        for (r, p, c, ie) in rpt_set(st, "RPC_IRE").keys
            ((r,) in R && (p,) in P && (c,) in C && (ie,) in IE && (r, p) in no_act && (r, p, c) in rpc_pg && (r, p, ie) in rp_aire) &&
                push!(get!(irec, (r, p), NTuple{2,String}[]), (c, ie))
        end
        # the records of VAR_FLO%3 and VAR_IRE%3 of those processes, by all indices but the timeslice
        floby = Dict{NTuple{5,String},Vector{Pair{String,GNum}}}()
        for k in flo.keys
            (haskey(flo, k) && haskey(pgc, (k[1], k[4])) && (k[6],) in S) || continue
            push!(get!(floby, (k[1], k[2], k[3], k[4], k[5]), Pair{String,GNum}[]), k[6] => gv(flo, k))
        end
        ire = rpt_attr(st, "VAR_IRE", col)
        ireby = Dict{NTuple{6,String},Vector{Pair{String,GNum}}}()
        for k in ire.keys
            (haskey(ire, k) && haskey(irec, (k[1], k[4])) && (k[6],) in S) || continue
            push!(get!(ireby, (k[1], k[2], k[3], k[4], k[5], k[7]), Pair{String,GNum}[]), k[6] => gv(ire, k))
        end
        cols_flo = (r, p) -> get(pgc, (r, p), Tuple{String}[])
        cols_ire = (r, p) -> get(irec, (r, p), NTuple{2,String}[])
        if attr == ".L"
            inv = (r, v, p, c) -> one / gv(actflo, (r, v, p, c))
            for (k, x) in _sf_noact_sums(vintyr, cols_flo, floby, inv)            # L25
                _sf_dassign!(act, k, x)
            end
            for (k, x) in _sf_noact_sums(vintyr, cols_ire, ireby, inv)            # L26
                _sf_dassign!(act, k, x)
            end
        else
            mul = (r, v, p, c) -> gv(actflo, (r, v, p, c))
            # every (r,v,t,p) with r in R, v in V, t in T, p in P that has a record: no RTP_VINTYR here
            rvtp = by -> unique!(sort!([(k[1], k[2], k[3], k[4]) for k in keys(by)
                                        if (k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P]))
            for (k, x) in _sf_noact_sums(rvtp(floby), cols_flo, floby, mul)       # L27
                _sf_dassign!(act, k, x)
            end
            for (k, x) in _sf_noact_sums(rvtp(ireby), cols_ire, ireby, mul)       # L28
                _sf_dassign!(act, k, x)
            end
        end
    end
    rpt_put_attr!(st, "VAR_ACT", col, GamsParam{5}("VAR_ACT", collect(keys(act)), act))

    # L31: $IF '%3'=='.M' $EXIT ("Marginals for substituted flows currently not supported")
    if attr == ".M"
        return rpt_put!(st, name, GamsParam{6}(name, collect(keys(out)), out))
    end

    vt = _sf_vintages(vintyr)
    varf = rpt_set(st, "RTPCS_VARF")
    tree = Dict{NTuple{2,String},Vector{String}}()                                # RS_TREE(R,S,TS) by (r,s)
    for (r, s, ts) in rpt_set(st, "RS_TREE").keys
        ((r,) in R && (s,) in S && (ts,) in S) && push!(get!(tree, (r, s), String[]), ts)
    end
    rs_fr, rtcs_fr, ffcx = rpt_param(st, "RS_FR"), rpt_param(st, "RTCS_FR"), rpt_param(st, "RTP_FFCX")
    prc_vint = rpt_set(st, "PRC_VINT")
    shape = (r, v, t, p, cg, c) -> one + gif(gv(ffcx, (r, v, t, p, cg, c)), (r, p) in prc_vint)   # %SHFF%X(...)%TST%
    varf_keys = [k for k in varf.keys if (k[1],) in R && (k[2],) in T && (k[3],) in P && (k[4],) in C && (k[5],) in S]

    # L34-37: "FFUNC substituted flows"
    ffunc = rpt_set(st, "RPC_FFUNC")
    if !isempty(ffunc)
        act_flo = rpt_param(st, "ACT_FLO")
        pg = sol_pgprim(st)
        actcom = Dict{NTuple{2,String},Vector{String}}()                          # RPC_ACT(R,P,COM) by (r,p)
        for (r, p, com) in rpt_set(st, "RPC_ACT").keys
            (com,) in COM && push!(get!(actcom, (r, p), String[]), com)
        end
        for (r, t, p, c, s) in varf_keys
            (r, p, c) in ffunc || continue
            coms, tss = get(actcom, (r, p), String[]), get(tree, (r, s), String[])
            for v in get(vt, (r, t, p), String[])
                x = GZERO
                for com in coms, ts in tss
                    haskey(act, (r, v, t, p, ts)) || continue                     # $VAR_ACT.L(R,V,T,P,TS)
                    x += _sf_gv(act, (r, v, t, p, ts)) * gv(rs_fr, (r, s, ts)) * (one + gv(rtcs_fr, (r, t, com, s, ts))) *
                         (gv(act_flo, (r, v, p, c, s)) * shape(r, v, t, p, pg, c))
                end
                _sf_assign!(out, (r, v, t, p, c, s), x)
            end
        end
    end

    # L40-43: "Emission flows"
    emis = rpt_set(st, "RPC_EMIS")
    if !isempty(emis)
        ptran = rpt_param(st, "COEF_PTRAN")
        emit = Dict{NTuple{3,String},Vector{NTuple{2,String}}}()                  # FS_EMIT(R,P,C,CG1,COM) by (r,p,c)
        for (r, p, c, cg1, com) in rpt_set(st, "FS_EMIT").keys
            ((cg1,) in CG1 && (com,) in COM) && push!(get!(emit, (r, p, c), NTuple{2,String}[]), (cg1, com))
        end
        old = copy(out)                                                           # the values before the statement (G51)
        for (r, t, p, c, s) in varf_keys
            (r, p, c) in emis || continue
            srcs, tss = get(emit, (r, p, c), NTuple{2,String}[]), get(tree, (r, s), String[])
            for v in get(vt, (r, t, p), String[])
                x = GZERO
                for (cg1, com) in srcs, ts in tss
                    haskey(old, (r, v, t, p, com, ts)) || continue                # $PAR_FLO(R,V,T,P,COM,TS)
                    x += _sf_gv(old, (r, v, t, p, com, ts)) * gv(rs_fr, (r, s, ts)) * (one + gv(rtcs_fr, (r, t, com, s, ts))) *
                         gv(ptran, (r, v, p, cg1, com, c, ts)) * shape(r, v, t, p, cg1, c)
                end
                _sf_assign!(out, (r, v, t, p, c, s), x)
            end
        end
    end
    return rpt_put!(st, name, GamsParam{6}(name, collect(keys(out)), out))
end
