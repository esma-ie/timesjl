# rptlite.rpt L10-134 (TIMES v4.9.8): the head of the light-weight report writer. M1.6 change 4
# (docs/m16-plan.md, "The changes", row 4): the declarations, and what is held for all reports
# (costs, auxiliary flows, past investments), with RPT_OPT and RPT_FLOTS read.
#
# Who includes rptlite.rpt (grep of the v4.9.8 source), with the arguments as written:
#   rptmain.mod L26          S WW, "'1',"       when %SOLVEDA% is 1 (L17 sets it under VDA YES)
#   rptmain.stc L24, L115    S WW,
#   rptmain.stc L123         S WW, "'1'," NO
#   solve.stc L14            S WW,              unless %STAGES% is YES; ahead of its solves (L52, L84)
#   solve.stc L56, L86, L125 S WW, ALLSOW, NO
#   solve.msa L168, rpt_ext.ecb L69   '' '' '' NO
#   rptmain.tm L18, rpt_ext.msa L17, rpt_ext.mlf L10   no argument
# This change is checked on the first only (a deterministic run with VDA YES). L10-11 decide from
# %SOLVEDA% and the fourth argument whether L12-134 are read at all (`$GOTO REPORT`); that was
# not traced for the other callers.
#
# What is compile time and what is execution time. GAMS compiles the whole run before it runs any
# statement, so everything L10-134 declare, and the data their data statements hold, is in GAMS's
# memory before the solve: the reference's `postsolve/` (dumped at solve.mod L44) already has
# - L12-13, solsysd.v3 L6-11: SYSUC (27 labels, each with its own name as element text) and
#   SYSUCMAP. The first call (end-of-line comment `!`) fills both for its 16 labels; the second
#   (end-of-line comment `,%`) fills SYSUC only for its 11 labels: on solsysd.v3 L9 the text after
#   `/,%` is then a comment (G63; on TIMES_Demo demo12, SYSUCMAP has 16 members and SYSUC 27);
# - L15 the alias WW; L16 the data of `$SET RPT_OPT` in RPT_OPT (initmty.mod L353 declares it);
# - L22-59 and L62-120 the declarations (`//` is an empty data statement, G35, G40) and the data
#   of PASTCV, RPM, SUCMAP, RNGMAP, OBJVAL_1, OBJVAL_2 and SYSONE.
# TIMES.jl's compile phase (`compile_run`, src/dd/compile.jl; M1.4, and M1.3 change 70 for
# solsysd.v3) reads these lines as GAMS does when a compile reaches them; this file adds nothing
# to it. test/unit/test_rpt_rptlite.jl compiles the lines and compares the symbols with
# `postsolve/`. `run_model` compiles with SOLVE_NOW NO (src/run.jl), which skips the report files
# (maindrv.mod L114): giving its compile these lines is change 18's.
#
# The statements that run, in GAMS's order, are translated here, one function each:
#   L17-19     rptlite_opt!      RPT_OPT: RPT_FLOTS COM, the EPS entries squeezed out, FLO.3 => FLO.1
#   L57        rptlite_rnglim!   RNGLIM, the projection of RNGMAP
#   L124       rptlite_salv!     SALV_INV of the past investments
#   L126-127   rptlite_vflo!     OBJ_VFLO: costs held ("Hold on to costs")
#   L128       rptlite_sysinv!   SYSINV
#   L130       rptlite_ioset!    F_IOSET: the auxiliary flows of trade processes
#   L132       OPTION CLEAR=COEF_RTP
# None of them reads `%1`, `%2` or `%3` (the SOW arguments L10 shifts away unless the run file
# sets SOLVEDA to 1), so they are the same for a deterministic and a SOW-indexed report.
# L131 (`$IFI %SENSIS%==YES $BATINCLUDE solsetv.v3`) is not translated here: solsetv.v3 is M1.6
# change 3, and a SENSIS run has no `postsolve/` (the reference's `postsolve_skipped`: "STAGES,
# SENSIS or SPINES"); `rptlite!` stops on SENSIS YES.
# L10-11 and L134 are compile-time control flow (`$SHIFT`, `$GOTO REPORT`, `$EXIT`).
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G6 (EPS
# arithmetic), G8 and G27 (a subset or an alias of one used as an index filters), G13 and G23
# (`0**0 = 0**EPS = 1`), G24 (`$=`; an assignment of 0 removes the record), G26 and G45
# (`OPTION a < b`), G34 (a division by EPS is an execution error), G41 (a set assigned `$=` from a
# parameter), G44 (a set assigned a zero loses the member; L130 assigns the membership of another
# set, `= RC(R,C)`), G47 (an unset control variable is left as its own text), G51 (the
# right-hand side is read before the statement assigns).

# The members of a one-dimensional set of the state (an alias: its target's), as 1-tuples.
_rl_members(st::ReportState, name::AbstractString) = rpt_set(st, name).members

"""
    rpt_spelling(st, label) -> String

The label as the state spells it. GAMS ignores case in labels and keeps the spelling of a label's
first use; a record written with another spelling would be another key here. A label the state
does not have is returned as given.
"""
function rpt_spelling(st::ReportState, label::AbstractString)
    n = length(st.uels)
    c = get(st.cache, "rptlite:spelling", nothing)
    if c === nothing || c[1] != n
        d = Dict{String,String}()
        for u in st.uels
            get!(d, label_key(u), u)
        end
        c = (n, d)
        st.cache["rptlite:spelling"] = c
    end
    return get(c[2], label_key(label), String(label))
end

"""
    rpt_ctst(st) -> String

`%CTST%` of the run (initmty.mod L426-430, v4.9.8), from the run file's switches: `**EPS` for OBJ
ALT or LIN, `**0` when OBLONG is YES (OBJ MOD sets OBLONG, L427), empty otherwise; the last line
that applies wins (`\$IFI`: case ignored). The same rule as `ctst(tm)` (src/coef/coef_cpt.jl),
which reads a `TimesModel`.

# GAMS: initmty.mod L426-430, v4.9.8
"""
function rpt_ctst(st::ReportState)
    obj = uppercase(get(st.switches, "OBJ", ""))
    oblong = uppercase(get(st.switches, "OBLONG", "")) == "YES" || obj == "MOD"   # L427
    c = ""                                                                         # L426
    obj == "ALT" && (c = "**EPS")                                                  # L428
    oblong && (c = "**0")                                                          # L429
    obj == "LIN" && (c = "**EPS")                                                  # L430
    return c
end

"""
    rptlite_opt!(st) -> st

The report options as the reports read them.

```
L17  \$IF %RPT_FLOTS%==COM RPT_OPT('FLO','1')=1;
L18    RPT_OPT(ITEM,J)\$(RPT_OPT(ITEM,J)=0)=0;
L19    RPT_OPT('FLO','1')\$RPT_OPT('FLO','3')=1;
```

- L17: `\$IF`, not `\$IFI`: the value is compared as written, so only `COM` in upper case sets
  the option; an unset RPT_FLOTS leaves `%RPT_FLOTS%` as text and the test fails (G47).
- L18: an entry whose value is 0 can only be an EPS record (a plain 0 is not stored); assigning
  it 0 removes it (G24). ITEM is the universe; J filters the second index. That `EPS = 0` holds
  in the comparison is not confirmed on GAMS by this change (U21).
- L19: a `\$`-condition on a parameter: true for a nonzero entry (after L18 no EPS is left).

L16 (`\$IF SET RPT_OPT PARAMETER RPT_OPT / %RPT_OPT% /;`) is a data statement: compile time
(the file header).

# GAMS: rptlite.rpt L17-19, v4.9.8
"""
function rptlite_opt!(st::ReportState)
    opt = rpt_param(st, "RPT_OPT")
    J = _rl_members(st, "J")
    vals = copy(opt.values)
    flo1 = (rpt_spelling(st, "FLO"), rpt_spelling(st, "1"))
    flo3 = (rpt_spelling(st, "FLO"), rpt_spelling(st, "3"))
    # L17: $IF %RPT_FLOTS%==COM RPT_OPT('FLO','1')=1;
    get(st.switches, "RPT_FLOTS", nothing) == "COM" && (vals[flo1] = 1.0)
    # L18: RPT_OPT(ITEM,J)$(RPT_OPT(ITEM,J)=0)=0;
    for (k, x) in collect(vals)
        (k[2],) in J && x == 0.0 && delete!(vals, k)
    end
    # L19: RPT_OPT('FLO','1')$RPT_OPT('FLO','3')=1;
    haskey(vals, flo3) && (vals[flo1] = 1.0)
    return rpt_put!(st, "RPT_OPT", GamsParam{2}("RPT_OPT", collect(keys(vals)), vals))
end

"""
    rptlite_rnglim!(st) -> st

```
L57  OPTION RNGLIM < RNGMAP;
```

RNGLIM(SYSUC) becomes the projection of RNGMAP(SYSUC,BD) on its index of domain SYSUC, the
first (G26, G45); what RNGLIM held is replaced. An executable statement among the declarations:
RNGLIM is empty in `postsolve/` and has RNGMAP's two system labels after the reports.

# GAMS: rptlite.rpt L54, L56-57, v4.9.8
"""
function rptlite_rnglim!(st::ReportState)
    m = Set{NTuple{1,String}}((k[1],) for k in rpt_set(st, "RNGMAP").keys)
    return rpt_put!(st, "RNGLIM", GamsSet{1}("RNGLIM", collect(m), m))
end

"""
    rptlite_salv!(st) -> st

The salvage share of the past investments, for the reports.

```
L124  SALV_INV(OBJ_SUMS(R,PASTMILE(V),P),V)=SUM(OBJ_ICUR(R,V,P,CUR)\$OBJ_PASTI(R,V,P,CUR),SALV_INV(R,V,P,V)*(NCAP_PASTI(R,V,P)/OBJ_PASTI(R,V,P,CUR)))*(1-0%CTST%);
```

- Assigned: the entry (r,v,p,v) of every (r,v,p) of OBJ_SUMS with r in R, v in PASTMILE and in V
  (MODLYEAR) and p in P (G8, G27). A plain `=`: a result of exact zero removes the entry (G24).
- The sum runs over the currencies of OBJ_ICUR(r,v,p,.) with an OBJ_PASTI entry (EPS counts, G3;
  dividing by it is then GAMS's execution error, G34), in OBJ_ICUR's order. Its terms read the
  entry's value before the statement (G51).
- `(1-0%CTST%)`: 1 when %CTST% is empty; with `**0` or `**EPS` it is `1-0**0` or `1-0**EPS`,
  an exact 0 (G13, G23), and every entry assigned is removed.
- EPS arithmetic as G6 (`GNum`): an EPS entry times a number stays EPS, times an exact 0 is 0.

# GAMS: rptlite.rpt L124, v4.9.8
"""
function rptlite_salv!(st::ReportState)
    R, V, P, CUR = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "P"), _rl_members(st, "CUR")
    pastmile = _rl_members(st, "PASTMILE")
    salv = rpt_param(st, "SALV_INV")
    pasti = rpt_param(st, "OBJ_PASTI")
    ncap = rpt_param(st, "NCAP_PASTI")
    # OBJ_ICUR(R,V,P,CUR) by (r,v,p), the currencies in the set's order
    icur = Dict{NTuple{3,String},Vector{String}}()
    for (r, v, p, cur) in rpt_set(st, "OBJ_ICUR").keys
        (cur,) in CUR && push!(get!(icur, (r, v, p), String[]), cur)
    end
    factor = GNum(1.0) - (rpt_ctst(st) == "" ? GZERO : GNum(1.0))      # (1-0%CTST%)
    vals = copy(salv.values)
    for (r, v, p) in rpt_set(st, "OBJ_SUMS").keys
        ((r,) in R && (v,) in pastmile && (v,) in V && (p,) in P) || continue
        s = GZERO
        for cur in get(icur, (r, v, p), String[])
            haskey(pasti, (r, v, p, cur)) || continue                  # $OBJ_PASTI(R,V,P,CUR)
            s += gv(salv, (r, v, p, v)) * (gv(ncap, (r, v, p)) / gv(pasti, (r, v, p, cur)))
        end
        x = s * factor
        iszero(x) ? delete!(vals, (r, v, p, v)) : (vals[(r, v, p, v)] = x.v)
    end
    return rpt_put!(st, "SALV_INV", GamsParam{4}("SALV_INV", collect(keys(vals)), vals))
end

"""
    rptlite_vflo!(st) -> st

"Hold on to costs": the flow cost indicator the reports of the variable costs read
(eqobjvar.rpt L52-93, L150).

```
L126  OBJ_VFLO(R,P,C,CUR,UC_COST)\$(NOT RDCUR(R,CUR)) = NO;
L127  OBJ_VFLO(R,P,C,CUR,'TAX')\$=OBJ_VFLO(R,P,C,CUR,'SUB');
```

- L126 removes the members whose currency is not the region's (RDCUR), among those with r in R,
  p in P, c in C, cur in CUR and the last label in UC_COST.
- L127 adds the member with 'TAX' wherever the one with 'SUB' is in the set (`\$=` adds and never
  removes, G24), read after L126.

# GAMS: rptlite.rpt L125-127, v4.9.8
"""
function rptlite_vflo!(st::ReportState)
    R, P, C, CUR = _rl_members(st, "R"), _rl_members(st, "P"), _rl_members(st, "C"), _rl_members(st, "CUR")
    uc_cost = _rl_members(st, "UC_COST")
    rdcur = rpt_set(st, "RDCUR")
    old = rpt_set(st, "OBJ_VFLO")
    text = rpt_text(st, "OBJ_VFLO")
    inrpcc(k) = (k[1],) in R && (k[2],) in P && (k[3],) in C && (k[4],) in CUR
    # L126: OBJ_VFLO(R,P,C,CUR,UC_COST)$(NOT RDCUR(R,CUR)) = NO;
    m = Set{NTuple{5,String}}(k for k in old.keys if !(inrpcc(k) && (k[5],) in uc_cost && !((k[1], k[4]) in rdcur)))
    # L127: OBJ_VFLO(R,P,C,CUR,'TAX')$=OBJ_VFLO(R,P,C,CUR,'SUB');
    tax, sub = rpt_spelling(st, "TAX"), rpt_spelling(st, "SUB")
    for k in collect(m)
        k[5] == sub && inrpcc(k) && push!(m, (k[1], k[2], k[3], k[4], tax))
    end
    return rpt_put!(st, "OBJ_VFLO", GamsSet{5}("OBJ_VFLO", collect(m), m); text)
end

"""
    rptlite_sysinv!(st) -> st

```
L128  SYSINV(SYSUC)\$=SYSONE(SYSUC);
```

SYSINV gets every system label with a SYSONE entry (L59: `%SYSPREFIX%INV`); `\$=` keeps what it
held (G24; a set assigned from a parameter takes the tuples where it is nonzero or EPS, G41).

# GAMS: rptlite.rpt L54, L59, L128, v4.9.8
"""
function rptlite_sysinv!(st::ReportState)
    sysuc = _rl_members(st, "SYSUC")
    sysone = rpt_param(st, "SYSONE")
    m = Set{NTuple{1,String}}(rpt_set(st, "SYSINV").keys)
    for k in sysone.keys
        k in sysuc && haskey(sysone, k) && push!(m, k)
    end
    return rpt_put!(st, "SYSINV", GamsSet{1}("SYSINV", collect(m), m); text=rpt_text(st, "SYSINV"))
end

"""
    rptlite_ioset!(st) -> st

"Hold on to auxiliary flows": where a trade process has an auxiliary flow, for sol_ire.rpt L19.

```
L130  LOOP(RPC_IRE(R,P,COM,IE),F_IOSET(RTP_VINTYR(R,V,T,P),C,TS,IO)\$(RPCS_VAR(R,P,COM,TS)\$IRE_FLOSUM(R,T,P,COM,TS,IE,C,IO)) = RC(R,C));
```

For each (r,p,com,ie) of RPC_IRE (r in R, p in P, com in COM, ie in IE), in the set's order, and
each IRE_FLOSUM entry (r,t,p,com,ts,ie,c,io) (EPS counts, G3) with t in T, ts in TS, c in C, io
in IO and (r,p,com,ts) in RPCS_VAR: the member (r,v,t,p,c,ts,io) of F_IOSET, for every (v,t) of
RTP_VINTYR(r,.,.,p) with v in V, is set to RC(r,c): in the set when (r,c) is in RC, removed from
it when not (G44). The value depends on (r,c) alone, so a member touched twice gets the same.

# GAMS: rptlite.rpt L50, L129-130, v4.9.8
"""
function rptlite_ioset!(st::ReportState)
    R, P, COM, IE = _rl_members(st, "R"), _rl_members(st, "P"), _rl_members(st, "COM"), _rl_members(st, "IE")
    V, T, C, TS, IO = _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "C"), _rl_members(st, "TS"), _rl_members(st, "IO")
    rpcs_var = rpt_set(st, "RPCS_VAR")
    rc = rpt_set(st, "RC")
    flosum = rpt_param(st, "IRE_FLOSUM")
    m = Set{NTuple{7,String}}(rpt_set(st, "F_IOSET").keys)
    text = rpt_text(st, "F_IOSET")
    if !isempty(flosum.values)
        # IRE_FLOSUM(R,T,P,COM,TS,IE,C,IO) by (r,p,com,ie), in the parameter's order
        fs = Dict{NTuple{4,String},Vector{NTuple{4,String}}}()
        for k in flosum.keys
            haskey(flosum, k) || continue
            r, t, p, com, ts, ie, c, io = k
            ((t,) in T && (ts,) in TS && (c,) in C && (io,) in IO && (r, p, com, ts) in rpcs_var) || continue
            push!(get!(fs, (r, p, com, ie), NTuple{4,String}[]), (t, ts, c, io))
        end
        # RTP_VINTYR(R,V,T,P) by (r,p,t): the vintages
        vt = Dict{NTuple{3,String},Vector{String}}()
        for (r, v, t, p) in rpt_set(st, "RTP_VINTYR").keys
            (v,) in V && (t,) in T && push!(get!(vt, (r, p, t), String[]), v)
        end
        for (r, p, com, ie) in rpt_set(st, "RPC_IRE").keys
            ((r,) in R && (p,) in P && (com,) in COM && (ie,) in IE) || continue
            for (t, ts, c, io) in get(fs, (r, p, com, ie), NTuple{4,String}[])
                yes = (r, c) in rc
                for v in get(vt, (r, p, t), String[])
                    yes ? push!(m, (r, v, t, p, c, ts, io)) : delete!(m, (r, v, t, p, c, ts, io))
                end
            end
        end
    end
    return rpt_put!(st, "F_IOSET", GamsSet{7}("F_IOSET", collect(m), m); text)
end

"""
    rptlite!(st) -> st

The statements of rptlite.rpt L10-134 that run (the file header lists them), in GAMS's order:
`rptlite_opt!` (L17-19), `rptlite_rnglim!` (L57), `rptlite_salv!` (L124), `rptlite_vflo!`
(L126-127), `rptlite_sysinv!` (L128), `rptlite_ioset!` (L130) and L132, `OPTION CLEAR=COEF_RTP;`
(COEF_RTP is the scratch parameter rpt_obj.rpt L29 fills next).

L131, `\$IFI %SENSIS%==YES \$BATINCLUDE solsetv.v3`, is not translated here (solsetv.v3 is M1.6
change 3; rptmain.mod L18 skips its own include of rptlite.rpt under SENSIS): a state whose run
file sets SENSIS to YES is refused.

# GAMS: rptlite.rpt L10-134, v4.9.8
"""
function rptlite!(st::ReportState)
    uppercase(get(st.switches, "SENSIS", "")) == "YES" &&
        throw(ArgumentError("rptlite.rpt L131 (SENSIS YES: solsetv.v3 is included here) is not translated"))
    rptlite_opt!(st)                 # L17-19
    rptlite_rnglim!(st)              # L57
    rptlite_salv!(st)                # L124
    rptlite_vflo!(st)                # L126-127
    rptlite_sysinv!(st)              # L128
    rptlite_ioset!(st)               # L130
    rpt_clear!(st, "COEF_RTP")       # L132: OPTION CLEAR=COEF_RTP;
    return st
end

"""
    RPTLITE_STEP

The entry of `rptlite!` for `RPT_STEPS` (src/report/rpt_state.jl), after the step of solsetv.v3
(rptmain.mod L19 comes before L26). Not pushed there by this file: the managing session lists
the steps, in GAMS's order.
"""
const RPTLITE_STEP = ("rptlite", "rptlite.rpt L10-134", rptlite!)
