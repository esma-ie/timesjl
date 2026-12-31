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
# The statements, in GAMS's order, which this file keeps. L25-28 write VAR_ACT between the lines
# that read it (L21, L22 before; L35-36 and sol_ire.rpt L14-15 after). In a TIMES run no line
# reads a value L25-28 wrote (read from the v4.9.8 source; a search of every assignment of
# RPC_ACT, NO_ACT, PRC_ACT and RP_PGACT):
# - L25-28 write only for NO_ACT. pp_reduce.red L76 alone adds to NO_ACT, from PRC_ACT, after
#   L71 took RP_PGACT out of PRC_ACT; ppm_ext.vda L73-74 only remove. RP_PGACT is assigned at
#   ppmain.mod L612-613 alone, before these. So NO_ACT holds no process of RP_PGACT.
# - L21, L22 read VAR_ACT of a process in RP_PGACT; sol_ire.rpt L14-15 read it for a commodity
#   in RPC_AIRE, which pp_reduce.red L68 writes on RP_PGACT's processes only.
# - L35-36 read VAR_ACT of a process with a member in RPC_ACT. ppmain.mod L839 clears RPC_ACT
#   (`OPTION CLEAR=RPC_ACT`), after ppmain.mod L599-600 and pp_chp.mod L62 (included at
#   ppmain.mod L823) wrote it and before pp_reduce.red (included at ppmain.mod L1343). After
#   the clear only pp_reduce.red L65 and L87 write it: L65 for RP_PGACT's processes; L87 for
#   processes of PRC_ACT, after L83 took NO_ACT out of PRC_ACT. So no NO_ACT process has a
#   member in RPC_ACT.
#   L87 writes the member ACTCG, which is `%PGPRIM%` (initmty.mod L140). `%PGPRIM%` is also a
#   member of COM (initmty.mod L141), and C is an alias of COM (initsys.mod L99), so L35's
#   `RPC_ACT(R,P,COM)` does run over L87's entries (processes of RP_XRED, RP_STD and PRC_ACT).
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
# record), G34 (a division by EPS is an execution error; a term under a false `$`-condition is
# not evaluated), G47, G51 (the right-hand side is read from the values before the statement),
# G113 (where GAMS evaluates `x*(1/a)` with `a` absent: `_sf_inv_actflo`).
#
# One known difference from GAMS (docs/known-differences.md, the row of sol_flo.red L22, L25,
# L26): the stop of `_sf_inv_actflo`.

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
label. A limit, for M1.5 change 18 (the wiring of `run_switches`, src/run.jl): a run file's
`\$SET PGPRIM "'X'"` is misread by `run_switches`, so the switch does not reach this function
as written.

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

"""
    _sf_inv_actflo(actflo, k, line) -> GNum

`1/PRC_ACTFLO(k)` of `x*(1/PRC_ACTFLO(k))` in sol_flo.red L22, L25 or L26 (`line`), for one
member of the statement's domain. A PRC_ACTFLO that is absent or EPS there stops the report
with a `DomainError` whose message names the line and the entry, whether or not the variable
`x` has a record, a level or a marginal. `sol_flo!` calls it for every member of the domain:

- L22: (r,v,t,p) in RTP_VINTYR, s in PRC_TS(r,p), (r,p) in RP_PGACT, c in RPC_ACT(r,p);
- L25: (r,v,t,p) in RTP_VINTYR, (r,p) in NO_ACT and RP_FLO, c in RPC_PG(r,p);
- L26: (r,v,t,p) in RTP_VINTYR, (r,p) in NO_ACT, c in RPC_PG(r,p), (r,p,c,ie) in RPC_IRE with
  (r,p,ie) in RP_AIRE;

each with the index filters of `sol_flo!` (r in R, v in V, t in T, p in P, c in C, s in ALL_TS,
ie in IE).

This is a known difference from GAMS (docs/known-differences.md, the row of sol_flo.red L22,
L25, L26). What GAMS 54.6.1 does, run on 31 Dec 2026 with sol_flo.red itself (v4.9.8) included
after the solve of a small model made for it, the same for each of the three lines (G113):

| PRC_ACTFLO(k) | the variable at that member | GAMS |
| --- | --- | --- |
| a number | any | the value |
| EPS | any, also no column | execution error (division by zero), the target is UNDF |
| absent | a column of the solved model, also one with every attribute at its default | the same execution error |
| absent | no column, and PRC_ACTFLO has no EPS entry anywhere | no error, nothing assigned |
| absent | no column, and PRC_ACTFLO has an EPS entry somewhere, also outside the domain | the same execution error |

The report state cannot tell the last three rows apart: a column with every attribute at its
default has no record in a dump. So TIMES.jl stops in every row but the first. It is never
laxer than GAMS; it is stricter in the fourth row only. ppmain.mod L608-610 give PRC_ACTFLO a
value (1 by default) wherever it is absent for a commodity of the primary group (RTP x RPC_PG).
Whether a later line can still leave an entry of these domains absent or zero was not traced
in full (pp_chp.mod L39-42 recompute it for CHP processes).

# GAMS: sol_flo.red L22, L25, L26, v4.9.8
"""
function _sf_inv_actflo(actflo, k::NTuple{4,String}, line::AbstractString)
    a = gv(actflo, k)
    a.v == 0 && throw(DomainError(k, "sol_flo.red $line (TIMES v4.9.8) divides by PRC_ACTFLO(" * join(k, ",") * "), which is " *
                                     (a.eps ? "EPS" : "absent") * ". GAMS has an execution error (division by zero) there, or " *
                                     "skips the term, by what its memory holds; TIMES.jl stops whenever PRC_ACTFLO is absent or " *
                                     "EPS for a member of the statement's domain (docs/known-differences.md)"))
    return GNum(1.0) / a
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
# timeslice. `factor` is called once per (r,v,t,p) and column, also where the variable has no
# record: every member of the statement's domain (`_sf_inv_actflo`).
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
  the term is there when (r,p) is in RP_PGACT and (r,p,c) in RPC_ACT.
- L22, L25, L26 divide by PRC_ACTFLO. A PRC_ACTFLO that is absent or EPS for any member of the
  statement's domain stops the report with a `DomainError` naming the line and the entry, also
  where the variable has no record. A known difference from GAMS, which has an execution error
  there or skips the term, by what its memory holds: `_sf_inv_actflo` (G113;
  docs/known-differences.md). L21, L27 and L28 multiply: an absent PRC_ACTFLO gives no term.
- L25 to L28 are `\$=`: VAR_ACT keeps its value where the sum is an exact zero. L25 and L26 run
  over RTP_VINTYR, L27 and L28 over every (r,v,t,p,s). The sums run in the order of RPC_PG
  (L25, L27) and RPC_IRE (L26, L28). A key without a VAR_ACT record gets one, its other
  attributes at GAMS's defaults (`rpt_put_attr!`).
- L34-37 and L40-43 are plain `=`: every entry of the left-hand side's domain is assigned, and
  one whose sum is an exact zero is removed (G24), also when L18 or L21 had filled it. The sums
  run with the first set outside (RPC_ACT, FS_EMIT) and RS_TREE inside.
  L35-36 read VAR_ACT.L as L25-26 left it (GAMS's order; see the file header).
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
                    a * _sf_inv_actflo(actflo, (r, v, p, c), "L22")               # L22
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
        # VAR_FLO%3 and VAR_IRE%3 of those processes, by all indices but the timeslice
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
            inv = line -> ((r, v, p, c) -> _sf_inv_actflo(actflo, (r, v, p, c), line))
            for (k, x) in _sf_noact_sums(vintyr, cols_flo, floby, inv("L25"))     # L25
                _sf_dassign!(act, k, x)
            end
            for (k, x) in _sf_noact_sums(vintyr, cols_ire, ireby, inv("L26"))     # L26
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
