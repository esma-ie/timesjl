# The marginal costs of trade: PAR_IPRIC, REG_IREC and CST_IREC (M1.6 change 10:
# docs/m16-plan.md, "The changes", row 10).
#
# GAMS: cost_ann.rpt L124-161, v4.9.8 (the statements are L126-153 and L159-160; the other lines
# are comments and blank lines). cost_ann.rpt has five includes: rptlite.rpt L153, rptmain.stc
# L89 (inside the loop over SOW), and on the MACRO paths rptmain.tm L39 (`'%1' "%3"`),
# rpt_ext.mlf L28 and solprep.msa L22 (no argument). L15-123 of the file (the annual investment and fixed
# costs; the statements start at L15, which sets OBJ_YES) are change 9 and L163-209 (the annual variable costs and the rest) are change 11: they
# are not here.
#
# The arguments of the include. rptlite.rpt L153 is `$ BATINCLUDE cost_ann.rpt '%1' "%3"`, with
# rptlite.rpt's own %1 and %3; cost_ann.rpt's %1 is the prefix and its %2 the first index.
# - rptmain.mod L26 calls rptlite.rpt with `S WW, "'1',"`, and rptlite.rpt L10
#   (`$IF NOT %SOLVEDA%==1 $SHIFT SHIFT SHIFT`) drops the three when the run file's own SOLVEDA
#   is not 1 (G98 of M1.6 change 6, not merged: the included file sees the run file's own SOLVEDA,
#   not the `$SETLOCAL` of rptmain.mod L17; the open references set YES). Then %1 and %2 are empty: L150 writes
#   REG_IREC(R), L159 writes CST_IREC(R,V,T,P,C), and L152 is not compiled. The open references
#   agree: `final/` holds REG_IREC and CST_IREC and no SREG_IREC.
# - A run file with `$SET SOLVEDA 1`: no shift, %1 is S and %2 is `'1',`: SREG_IREC('1',R),
#   SCST_IREC('1',R,V,T,P,C), and L152 copies PAR_IPRIC to SPAR_IPRIC('1',...). The same from
#   rptmain.stc L123 (`S WW, "'1'," NO`).
# - solve.stc L56, L86 and L125 (`S WW, ALLSOW, NO`), each inside a loop over ALLSOW: %2 puts
#   the member that loop is at first.
# - rptmain.stc L89, inside the loop over SOW: `S SOW,`: the SOW the loop is at.
# - rpt_ext.ecb L68-69 and solve.msa L167-168 (`$SET SOLVEDA 1`, then `rptlite.rpt '' '' '' NO`):
#   no shift, and %1 and %2 are empty as in the first case.
# Here: `prefix` (%1) and `index2` (the label %2 puts first: '1' or a SOW; nothing when %2 is
# empty). The lines read no other compile-time control. No statement of L124-161 sums or loops
# over SOW: the set SOW appears only through %2, as the index a loop of the caller is at, so
# nothing here depends on which members SOW has. Only the first
# case is checked against GAMS references; the others on hand-made states.
#
# What the state must hold already.
# - PAR_IRE, the trade flows of the solution: sol_ire.rpt L13-14, included at rptlite.rpt L144
#   (M1.6 change 5). L148 and L160 read it; no line between rptlite.rpt L144 and here changes it.
# - EQ_IRE.M. From rptmain.stc L89 it is the marginal of the SOW the loop is at: rptmain.stc L68
#   fills it before the include. From solve.stc L56, L86 and L125 it is what the solve just before
#   left. What it holds at rptmain.stc L123 is not confirmed. These lines read EQ_IRE.M with no
#   SOW index in every case.
# - Everything else that is read is a set or parameter of the model or the solution itself:
#   EQ_IRE.M, RTP, TOP_IRE, RPC_MARKET, RPC_EQIRE, RPC_IREIO, RTPCS_VARF, RS_TREE, RS_FR,
#   IRE_TSCVT, IRE_CCVT, IRE_FLO, RP_IRE, RTP_VINTYR, RPCS_VAR, RPC, COEF_PVT.
# - CG_GRP and PRC_YMAX are work symbols that L128 and L148 add to without clearing them first:
#   they are read from the state as they are. (Every use of CG_GRP before the reports ends with
#   its clear, and no open reference has a record of either after the solve.)
#
# What these lines clear. L126 clears OBJ_YES and CSTVNT, which cost_ann.rpt L15-123 (change 9)
# uses, and PAR_IPRIC. L153 clears CG_GRP and PAR_XPRI of these lines, and PAR_OBJCAP, RTP_OBJ,
# RTP_NPV, COEF_CRF and COEF_RVPT, which rpt_obj.rpt (changes 6 to 8) and cost_ann.rpt L15-123
# (change 9) write and read. So this step runs after those, and nothing after it may read them.
# PRC_YMAX is left as L148 wrote it: cost_ann.rpt L182 (change 11) reads it and L198 clears it.
#
# Index names. R and REG are the same set (initsys.mod L88): the regions of the model, not the
# external ones of ALL_REG. C, COM and COM1 are COM (initsys.mod L99). TS, S and ALL_TS are the
# same set (initmty.mod L89). IE is IMPEXP (initsys.mod L66). T is MILESTONYR and V is MODLYEAR.
# An index narrower than the position's domain keeps out the other members: TOP_IRE and
# RTPCS_VARF have ALL_REG positions, and a region index there is tested against REG below.
#
# Zeros and EPS. The values are computed as `GNum` (src/model/gams_data.jl: GAMS's arithmetic with
# EPS; docs/discrepancies.md G6, and G124 for SMAX), so a result that GAMS keeps as EPS is kept here: a marginal
# of EPS gives a PAR_IPRIC record of EPS (about one PAR_IPRIC record in seven of the open
# references' `final/`). In the dictionaries below an entry of 0.0 is EPS, as in `GamsParam`;
# a `$`-condition holds for it. A `=` whose right-hand side is an exact zero removes the entry;
# a `$=` assigns only where the right-hand side is a value or EPS.
#
# Divisions. L145 divides by IRE_FLO and L151 by COEF_PVT with no `$` that guards them. A divisor
# that is zero (absent) or EPS is an execution error in GAMS 54.6.1, also when the numerator is
# zero too (0/0): GAMS logs it, stores UNDF and goes on, and the run ends with return code 3.
# Nothing is evaluated where the left-hand condition fails (L151: no entry of PAR_IPRIC) or where
# the sum has no term (L145: no member of IRE_TSCVT). TIMES.jl does not go on after such an
# error: it stops with an error that names the entry.
#
# A maximum over no member (L139; G124, and G121 for SMIN). ppmain.mod L861-862 give
# RPC_IREIO(R,P,C,'EXP','IN') to an (R,C,P) that has a member of TOP_IRE(R,C,REG,COM,P), but
# TOP_IRE is edited afterwards: ppmain.mod L915, `TOP_IRE(R,C,R,COM,P)$RPC_EQIRE(R,P,C,'EXP') = NO`,
# takes out a link inside a region whose export has the equation (L911-912), and RPC_IREIO stays.
# So an export 'IN' can reach L139 with no member of TOP_IRE left. GAMS 54.6.1 then gives SMAX the
# value -INF, and `$=` assigns it, with no execution error. After that:
# - L141 replaces it wherever EQ_IRE.M(R,T,P,C,'EXP',TS) is a value or EPS;
# - L151 keeps it: -INF times a positive number is -INF (times a negative one +INF); L152 copies it;
# - L148 and L160 multiply the price by a flow of PAR_IRE: +-INF times a flow with a level is
#   +-INF, and no error; +-INF times a flow that is absent or EPS is an execution error in GAMS
#   (the result UNDF), for every member of the sum, also one PAR_IRE has no entry for. There this
#   file stops with an error that names the entry, as for the divisions;
# - in a sum, -INF and +INF together give 0 with no error (L148, L150, L160; a program of the same
#   shape, GAMS 54.6.1), and -INF and a number give -INF.
# NA, the marginals of a mixed-integer run (M1.6 change 24; src/report/rpt_state.jl, "NA"). A price
# made from an NA marginal is NA, and the maximum of L139 is NA when one price is. L148 and L160
# multiply two parameters: GAMS gives NA there for an NA price also where PAR_IRE has no entry, so every
# member of the sum with such a price counts. An absent IRE_FLO at L136: the note there.
# No stop where GAMS finishes clean. That a full TIMES run takes such a topology through to the
# reports is not confirmed by a run.

# An entry as a GAMS value: an exact zero when absent, EPS when present with 0.0.
function _ci_g(d::AbstractDict, k)
    v = get(d, k, nothing)
    v === nothing && return GZERO
    return v == 0.0 ? GEPS : GNum(v)
end

# `d[k] = x` as a GAMS `=`: an exact 0 removes the entry; EPS is kept, as 0.0.
function _ci_assign!(d::Dict, k, x::GNum)
    iszero(x) ? delete!(d, k) : (d[k] = x.eps ? 0.0 : x.v)
    return x
end

# `d[k] $= x`: nothing happens for an exact 0.
_ci_assign_if!(d::Dict, k, x::GNum) = iszero(x) ? x : _ci_assign!(d, k, x)

# `a / b` as GAMS evaluates it; a division by zero or EPS, an execution error in GAMS, stops here.
function _ci_div(a::GNum, b::GNum, what::Function)
    b.v == 0.0 && throw(ArgumentError("division by zero, an execution error in GAMS: " * what()))
    return a / b
end

# `a + b` inside a GAMS sum: -INF and +INF together are 0, with no error (GAMS 54.6.1).
_ci_add(a::GNum, b::GNum) = isinf(a.v) && isinf(b.v) && a.v != b.v ? GZERO : a + b

# A price of -INF or +INF times a flow, where GAMS evaluates the product (L148, L160): a flow that
# is absent or EPS is an execution error in GAMS (the result UNDF) and stops here.
function _ci_inf_flow(flow::GNum, what::Function)
    flow.v == 0.0 && throw(ArgumentError("an infinite price times a flow that is zero or EPS, an execution error in GAMS: " * what()))
    return flow
end

# The spelling the state has for a label the GAMS code writes ('IMP', 'EXP', 'IN').
function _ci_label(st::ReportState, s::AbstractString)
    key = label_key(s)
    for u in st.uels
        label_key(u) == key && return u
    end
    return String(s)
end

# A parameter of the state as a dictionary that may be changed (the state's own is not touched).
_ci_dict(st::ReportState, name::AbstractString) = copy(rpt_param(st, name).values)

_ci_put!(st::ReportState, name::AbstractString, d::Dict{NTuple{N,String},Float64}) where {N} =
    rpt_put!(st, name, GamsParam{N}(String(name), collect(keys(d)), d))

# members grouped by some of their positions, each group in the order given
function _ci_group(keys, by::NTuple{M,Int}, rest::NTuple{L,Int}) where {M,L}
    g = Dict{NTuple{M,String},Vector{NTuple{L,String}}}()
    for k in keys
        push!(get!(() -> NTuple{L,String}[], g, ntuple(i -> k[by[i]], Val(M))), ntuple(i -> k[rest[i]], Val(L)))
    end
    return g
end

"""
    cost_ann_ire!(st; prefix="", index2=nothing, counts=nothing) -> st

The marginal costs of trade between regions, from the marginals of the trade equations EQ_IRE.

GAMS: cost_ann.rpt L124-161, v4.9.8 (statements at L126-153 and L159-160). `prefix` is %1 and
`index2` the label %2 puts first. From rptlite.rpt L153: neither given when the run file's
SOLVEDA is not 1 (%1 and %2 empty; also from rpt_ext.ecb L69 and solve.msa L168);
`prefix="S"`, `index2="1"` when it is 1, and from rptmain.stc L123; `prefix="S"` and `index2`
the member of ALLSOW the caller's loop is at from solve.stc L56, L86 and L125. From rptmain.stc
L89: `prefix="S"` and `index2` the member of SOW the loop is at.

What it writes:
- PAR_IPRIC(R,T,P,C,TS,IE) (L126-146, L151): the price of each traded flow, per unit, in the
  money of its year (L151 divides the marginals, which are discounted, by COEF_PVT);
- PRC_YMAX(R,P) (L148): the discounted value of a trade process's flows over all periods, read by
  cost_ann.rpt L182 and cleared at L198 (change 11);
- REG_IREC(R) (L150): the same summed over the processes of a region;
- CST_IREC(R,V,T,P,C) (L159-160): the yearly value of the flows by vintage, period and commodity;
- with `prefix="S"`, SREG_IREC(i,R), SCST_IREC(i,R,V,T,P,C) and SPAR_IPRIC(i,...) (L152), i being `index2`.

What it clears: OBJ_YES, CSTVNT (L126); CG_GRP, PAR_OBJCAP, PAR_XPRI, RTP_OBJ, RTP_NPV, COEF_CRF,
COEF_RVPT (L153).

`counts`, when given a dictionary, gets the number of entries each statement wrote with a value or
EPS ("L127", "L130", "L135", "L139", "L141", "L143", "L148", "L150", "L159"); it changes nothing.

An export 'IN' with no member of TOP_IRE left (ppmain.mod L915) gets a price of -INF at L139,
as in GAMS (G124). The function stops with an error only where GAMS logs an execution error: a
division by zero or EPS (L145, L151), and an infinite price times a flow that is absent or EPS
(L148, L160). An NA marginal, as every marginal of a mixed-integer run is, gives NA.

The state must hold PAR_IRE (sol_ire.rpt, M1.6 change 5). The function is not a step of
`RPT_STEPS` yet.
"""
function cost_ann_ire!(st::ReportState; prefix::AbstractString="", index2::Union{Nothing,AbstractString}=nothing,
                       counts::Union{Nothing,AbstractDict}=nothing)
    (prefix == "") == (index2 === nothing) ||
        throw(ArgumentError("cost_ann.rpt is included with both arguments or with neither: prefix=$(repr(prefix)), index2=$(repr(index2))"))
    sw = index2 === nothing ? () : (String(index2),)             # %2, the first index
    S(name) = rpt_set(st, name)
    D(name) = rpt_param(st, name).values
    # how many entries each statement wrote (a value or EPS), for whoever asks
    count!(line, x::GNum) = (counts === nothing || (counts[line] = get(counts, line, 0) + 1 - iszero(x)); x)
    IMP, EXP, IN = _ci_label(st, "IMP"), _ci_label(st, "EXP"), _ci_label(st, "IN")

    REG = Set(k[1] for k in S("REG").keys)
    T = Set(k[1] for k in S("T").keys)
    V = Set(k[1] for k in S("V").keys)
    RTP = S("RTP").members
    M = rpt_attr(st, "EQ_IRE", "marginal").values                # EQ_IRE.M(R,T,P,C,IE,S)
    TOP_IRE = S("TOP_IRE")
    RPC_MARKET = S("RPC_MARKET").members
    RPC_IREIO = S("RPC_IREIO")
    RS_TREE = S("RS_TREE")
    IRE_TSCVT, IRE_CCVT, IRE_FLO, RS_FR = D("IRE_TSCVT"), D("IRE_CCVT"), D("IRE_FLO"), D("RS_FR")

    # RTPCS_VARF(R,T,P,C,TS) with R a region of the model and T a milestone year, by (R,P,C)
    varf = _ci_group((k for k in S("RTPCS_VARF").keys if k[1] in REG && k[2] in T), (1, 3, 4), (2, 5))
    # TOP_IRE(R1,C1,R2,C2,P), both regions of the model: (R2,C2), the importing side, by (R1,C1,P),
    # the exporting side. L130 and L143 read it from REG to R, L135 and L139 from R to REG.
    top = [k for k in TOP_IRE.keys if k[1] in REG && k[3] in REG]
    top_to = _ci_group(top, (1, 2, 5), (3, 4))
    # RS_TREE(R,S1,S2): the first by (R, the second), and the second by (R, the first)
    tree_up = _ci_group(RS_TREE.keys, (1, 3), (2,))
    tree_dn = _ci_group(RS_TREE.keys, (1, 2), (3,))
    # IRE_TSCVT(R,ALL_TS,REG,S): S and the factor by (R,ALL_TS,REG)
    tscvt = Dict{NTuple{3,String},Vector{Tuple{String,GNum}}}()
    for k in rpt_sort!(st, collect(keys(IRE_TSCVT)))
        push!(get!(() -> Tuple{String,GNum}[], tscvt, (k[1], k[2], k[3])), (k[4], _ci_g(IRE_TSCVT, k)))
    end

    # L126: OPTION CLEAR=OBJ_YES,CLEAR=CSTVNT,CLEAR=PAR_IPRIC;
    rpt_clear!(st, "OBJ_YES")
    rpt_clear!(st, "CSTVNT")
    PAR_IPRIC = Dict{NTuple{6,String},Float64}()

    # L127: PAR_IPRIC(RTP(R,T,P),C,TS,'IMP') $= (-1) * EQ_IRE.M(R,T,P,C,'IMP',TS);
    for (k, _) in M
        r, t, p, c, ie, ts = k
        ie == IMP && t in T && (r, t, p) in RTP || continue
        count!("L127", _ci_assign_if!(PAR_IPRIC, (r, t, p, c, ts, IMP), GNum(-1.0) * _ci_g(M, k)))
    end

    # L128: CG_GRP(R,P,C,COM)$TOP_IRE(R,C,R,COM,P) = YES;
    CG_GRP = copy(S("CG_GRP").members)
    for (r, c, r2, com, p) in top
        r == r2 && push!(CG_GRP, (r, p, c, com))
    end

    # L129-133: LOOP(CG_GRP(REG,P,COM1,COM)$RPC_MARKET(REG,P,COM,'IMP'),
    #   PAR_IPRIC(RTPCS_VARF(R,T,P,C,TS),'IMP')$TOP_IRE(REG,COM1,R,C,P) =
    #     -SUM((RS_TREE(R,ALL_TS,TS),S)$(IRE_TSCVT(R,ALL_TS,REG,S)$EQ_IRE.M(REG,T,P,COM,'IMP',S)),
    #              EQ_IRE.M(REG,T,P,COM,'IMP',S) *
    #              IRE_CCVT(REG,COM1,REG,COM) * IRE_CCVT(R,C,REG,COM1) * RS_FR(R,ALL_TS,TS) * IRE_TSCVT(R,ALL_TS,REG,S)));
    # The members in GAMS's order: a later member's `=` replaces an earlier one's on the same entry.
    for (reg, p, com1, com) in rpt_sort!(st, collect(CG_GRP))
        (reg, p, com, IMP) in RPC_MARKET || continue
        for (r, c) in get(top_to, (reg, com1, p), ())
            for (t, ts) in get(varf, (r, p, c), ())
                x = GZERO
                for (all_ts,) in get(tree_up, (r, ts), ())
                    for (s, cvt) in get(tscvt, (r, all_ts, reg), ())
                        m = _ci_g(M, (reg, t, p, com, IMP, s))
                        iszero(m) && continue
                        x += m * _ci_g(IRE_CCVT, (reg, com1, reg, com)) * _ci_g(IRE_CCVT, (r, c, reg, com1)) *
                             _ci_g(RS_FR, (r, all_ts, ts)) * cvt
                    end
                end
                count!("L130", _ci_assign!(PAR_IPRIC, (r, t, p, c, ts, IMP), -x))
            end
        end
    end

    # L135-138: PAR_XPRI(RTPCS_VARF(R,T,P,C,TS),REG,COM)$(TOP_IRE(R,C,REG,COM,P)$RPC_IREIO(R,P,C,'EXP','IN')) =
    #   SUM((RS_TREE(R,TS,ALL_TS),S)$(IRE_TSCVT(R,ALL_TS,REG,S)$EQ_IRE.M(REG,T,P,COM,'IMP',S)),
    #             EQ_IRE.M(REG,T,P,COM,'IMP',S) * IRE_FLO(R,T,P,C,REG,COM,S) *
    #             IRE_CCVT(R,C,REG,COM) * RS_FR(R,ALL_TS,TS) * IRE_TSCVT(R,ALL_TS,REG,S));
    # L139: PAR_IPRIC(RTPCS_VARF(R,T,P,C,TS),'EXP')$RPC_IREIO(R,P,C,'EXP','IN') $= SMAX(TOP_IRE(R,C,REG,COM,P),PAR_XPRI(R,T,P,C,TS,REG,COM));
    # L136 has RS_TREE(R,TS,ALL_TS), the other way round from L131 and L144, and RS_FR(R,ALL_TS,TS)
    # as they have it. The maximum is over every member of TOP_IRE, an entry of PAR_XPRI that is
    # not there counting as 0. Every entry L139 reads is one L135 assigns (same conditions), so
    # what PAR_XPRI held before does not matter to L139; it is kept for the entries L135 leaves.
    # With no member of TOP_IRE(R,C,REG,COM,P) (ppmain.mod L915 can take the last one out and leave
    # RPC_IREIO) the maximum is -INF and `$=` assigns it (G124).
    # An NA marginal times an absent IRE_FLO is 0, but NA when one of the three factors after it has an EPS
    # or infinite entry anywhere, also one the statement never reads (the effect of G136). The other
    # factors of L130, L136 and L145 are there for every link: ppmain.mod L741 and L980-986 fill them.
    special = any(d -> any(x -> x == 0.0 || isinf(x), values(d)), (IRE_CCVT, RS_FR, IRE_TSCVT))
    PAR_XPRI = _ci_dict(st, "PAR_XPRI")
    for k in rpt_sort!(st, [k for k in RPC_IREIO.keys if k[4] == EXP && k[5] == IN && k[1] in REG])
        r, p, c = k[1], k[2], k[3]
        partners = get(top_to, (r, c, p), ())
        for (t, ts) in get(varf, (r, p, c), ())
            best = nothing
            for (reg, com) in partners
                x = GZERO
                for (all_ts,) in get(tree_dn, (r, ts), ())
                    for (s, cvt) in get(tscvt, (r, all_ts, reg), ())
                        m = _ci_g(M, (reg, t, p, com, IMP, s))
                        iszero(m) && continue
                        f = _ci_g(IRE_FLO, (r, t, p, c, reg, com, s))
                        iszero(f) && !(rpt_isna(m) && special) && continue
                        x += rpt_isna(m) ? m : m * f * _ci_g(IRE_CCVT, (r, c, reg, com)) *
                             _ci_g(RS_FR, (r, all_ts, ts)) * cvt
                    end
                end
                count!("L135", _ci_assign!(PAR_XPRI, (r, t, p, c, ts, reg, com), x))
                best = best === nothing ? x : rpt_gmax(best, x)
            end
            best === nothing && (best = GNum(-Inf))              # SMAX over no member
            count!("L139", _ci_assign_if!(PAR_IPRIC, (r, t, p, c, ts, EXP), best))
        end
    end

    # L141: PAR_IPRIC(RTP(R,T,P),C,TS,'EXP') $= EQ_IRE.M(R,T,P,C,'EXP',TS);
    for (k, _) in M
        r, t, p, c, ie, ts = k
        ie == EXP && t in T && (r, t, p) in RTP || continue
        count!("L141", _ci_assign_if!(PAR_IPRIC, (r, t, p, c, ts, EXP), _ci_g(M, k)))
    end

    # L142-146: LOOP(RPC_EQIRE(REG,P,COM,'EXP'),
    #   PAR_IPRIC(RTPCS_VARF(R,T,P,C,TS),'IMP')$TOP_IRE(REG,COM,R,C,P) =
    #     -SUM((RS_TREE(R,ALL_TS,TS),S)$IRE_TSCVT(R,ALL_TS,REG,S),
    #              EQ_IRE.M(REG,T,P,COM,'EXP',S) / IRE_FLO(REG,T,P,COM,R,C,TS) *
    #              IRE_CCVT(R,C,REG,COM) * RS_FR(R,ALL_TS,TS) * IRE_TSCVT(R,ALL_TS,REG,S)));
    # IRE_FLO is read at TS, the timeslice of the entry, not at S; the division has no guard.
    for k in rpt_sort!(st, [k for k in S("RPC_EQIRE").keys if k[4] == EXP])
        reg, p, com = k[1], k[2], k[3]
        for (r, c) in get(top_to, (reg, com, p), ())
            for (t, ts) in get(varf, (r, p, c), ())
                x = GZERO
                for (all_ts,) in get(tree_up, (r, ts), ())
                    for (s, cvt) in get(tscvt, (r, all_ts, reg), ())
                        q = _ci_div(_ci_g(M, (reg, t, p, com, EXP, s)), _ci_g(IRE_FLO, (reg, t, p, com, r, c, ts)),
                                    () -> "cost_ann.rpt L145, IRE_FLO($reg,$t,$p,$com,$r,$c,$ts)")
                        x += q * _ci_g(IRE_CCVT, (r, c, reg, com)) * _ci_g(RS_FR, (r, all_ts, ts)) * cvt
                    end
                end
                count!("L143", _ci_assign!(PAR_IPRIC, (r, t, p, c, ts, IMP), -x))
            end
        end
    end

    # L148-149: PRC_YMAX(RP_IRE(R,P)) $= SUM((RPC_IREIO(R,P,C,IE,'IN'),RTP_VINTYR(R,V,T,P),RPCS_VAR(R,P,C,S)),
    #                                         PAR_IPRIC(R,T,P,C,S,IE)*PAR_IRE(R,V,T,P,C,S,IE));
    # With a finite price a term is not zero only where PAR_IRE has an entry, so the sum goes over
    # PAR_IRE's entries, in the order of the sum's indices. A price of -INF (L139) is first checked
    # against every member of the sum: GAMS has an execution error where the flow is absent or EPS.
    PAR_IRE = D("PAR_IRE")                                       # PAR_IRE(R,V,T,P,C,S,IE)
    RP_IRE, RTP_VINTYR, RPCS_VAR, RPC = S("RP_IRE").members, S("RTP_VINTYR").members, S("RPCS_VAR").members, S("RPC").members
    ireio = RPC_IREIO.members
    PRC_YMAX = _ci_dict(st, "PRC_YMAX")
    vint_of = _ci_group((k for k in RTP_VINTYR if k[2] in V && k[3] in T), (1, 3, 4), (2,))   # (r,t,p) => v
    for k in rpt_sort!(st, [k for (k, x) in PAR_IPRIC if isinf(x)])
        r, t, p, c, s, ie = k
        r in REG && (r, p) in RP_IRE && (r, p, c, ie, IN) in ireio && (r, p, c, s) in RPCS_VAR || continue
        for (v,) in get(vint_of, (r, t, p), ())
            _ci_inf_flow(_ci_g(PAR_IRE, (r, v, t, p, c, s, ie)),
                         () -> "cost_ann.rpt L148, PAR_IPRIC$(k) and PAR_IRE$((r, v, t, p, c, s, ie))")
        end
    end
    ymax = Dict{NTuple{2,String},GNum}()
    for k in rpt_sort!(st, [(k[1], k[4], k[5], k[7], k[2], k[3], k[6]) for k in keys(PAR_IRE)])
        r, p, c, ie, v, t, s = k
        r in REG && (r, p) in RP_IRE && (r, p, c, ie, IN) in ireio && v in V && t in T && (r, v, t, p) in RTP_VINTYR &&
            (r, p, c, s) in RPCS_VAR || continue
        ymax[(r, p)] = _ci_add(get(ymax, (r, p), GZERO), _ci_g(PAR_IPRIC, (r, t, p, c, s, ie)) * _ci_g(PAR_IRE, (r, v, t, p, c, s, ie)))
    end
    for (k, y) in PAR_IPRIC                                      # NA times an absent flow is NA (two parameters)
        r, t, p, c, s, ie = k
        rpt_isna(y) && r in REG && (r, p) in RP_IRE && (r, p, c, ie, IN) in ireio && (r, p, c, s) in RPCS_VAR &&
            haskey(vint_of, (r, t, p)) && (ymax[(r, p)] = GNum(RPT_NA))
    end
    for (k, x) in ymax
        count!("L148", _ci_assign_if!(PRC_YMAX, k, x))
    end
    _ci_put!(st, "PRC_YMAX", PRC_YMAX)

    # L150: %1REG_IREC(%2R) $= SUM(P,PRC_YMAX(R,P));
    name = String(prefix) * "REG_IREC"
    REG_IREC = _ci_dict(st, name)
    tot = Dict{String,GNum}()
    for k in rpt_sort!(st, collect(keys(PRC_YMAX)))
        k[1] in REG || continue
        tot[k[1]] = _ci_add(get(tot, k[1], GZERO), _ci_g(PRC_YMAX, k))
    end
    for (r, x) in tot
        count!("L150", _ci_assign_if!(REG_IREC, (sw..., r), x))
    end
    _ci_put!(st, name, REG_IREC)

    # L151: PAR_IPRIC(R,T,P,C,TS,IE)$PAR_IPRIC(R,T,P,C,TS,IE) = PAR_IPRIC(R,T,P,C,TS,IE)*(1/COEF_PVT(R,T));
    COEF_PVT = D("COEF_PVT")
    for k in collect(keys(PAR_IPRIC))
        inv = _ci_div(GNum(1.0), _ci_g(COEF_PVT, (k[1], k[2])), () -> "cost_ann.rpt L151, COEF_PVT($(k[1]),$(k[2]))")
        _ci_assign!(PAR_IPRIC, k, _ci_g(PAR_IPRIC, k) * inv)
    end
    _ci_put!(st, "PAR_IPRIC", PAR_IPRIC)

    # L152: $IF %1==S  %1PAR_IPRIC(%2R,T,P,C,TS,IE) $= PAR_IPRIC(R,T,P,C,TS,IE);
    if prefix == "S"
        SPAR = _ci_dict(st, "SPAR_IPRIC")
        for (k, _) in PAR_IPRIC
            k[1] in REG && k[2] in T || continue
            _ci_assign_if!(SPAR, (sw..., k...), _ci_g(PAR_IPRIC, k))
        end
        _ci_put!(st, "SPAR_IPRIC", SPAR)
    end

    # L153: OPTION CLEAR=CG_GRP,CLEAR=PAR_OBJCAP,CLEAR=PAR_XPRI,CLEAR=RTP_OBJ,CLEAR=RTP_NPV,CLEAR=COEF_CRF,CLEAR=COEF_RVPT;
    # (CG_GRP and PAR_XPRI were kept in local tables above; the state's are cleared with the rest.)
    for s in ("CG_GRP", "PAR_OBJCAP", "PAR_XPRI", "RTP_OBJ", "RTP_NPV", "COEF_CRF", "COEF_RVPT")
        rpt_clear!(st, s)
    end

    # L159-160: %1CST_IREC(%2RTP_VINTYR(R,V,T,P),C)$(RPC(R,P,C)$RP_IRE(R,P)) $=
    #    SUM((RTPCS_VARF(R,T,P,C,S),RPC_IREIO(R,P,C,IE,'IN')),PAR_IPRIC(R,T,P,C,S,IE)*PAR_IRE(R,V,T,P,C,S,IE));
    # PAR_IPRIC is now the one L151 left, in the money of its year. An infinite price is checked
    # against every member of the sum first, as at L148; the sum here is over RTPCS_VARF.
    name = String(prefix) * "CST_IREC"
    CST_IREC = _ci_dict(st, name)
    RTPCS_VARF = S("RTPCS_VARF").members
    for k in rpt_sort!(st, [k for (k, x) in PAR_IPRIC if isinf(x)])
        r, t, p, c, s, ie = k
        r in REG && (r, p, c) in RPC && (r, p) in RP_IRE && (r, t, p, c, s) in RTPCS_VARF && (r, p, c, ie, IN) in ireio || continue
        for (v,) in get(vint_of, (r, t, p), ())
            _ci_inf_flow(_ci_g(PAR_IRE, (r, v, t, p, c, s, ie)),
                         () -> "cost_ann.rpt L160, PAR_IPRIC$(k) and PAR_IRE$((r, v, t, p, c, s, ie))")
        end
    end
    cst = Dict{NTuple{5,String},GNum}()
    for k in rpt_sort!(st, collect(keys(PAR_IRE)))
        r, v, t, p, c, s, ie = k
        r in REG && v in V && t in T && (r, v, t, p) in RTP_VINTYR && (r, p, c) in RPC && (r, p) in RP_IRE &&
            (r, t, p, c, s) in RTPCS_VARF && (r, p, c, ie, IN) in ireio || continue
        cst[(r, v, t, p, c)] = _ci_add(get(cst, (r, v, t, p, c), GZERO), _ci_g(PAR_IPRIC, (r, t, p, c, s, ie)) * _ci_g(PAR_IRE, k))
    end
    for (k, y) in PAR_IPRIC                                      # NA times an absent flow is NA, as at L148
        r, t, p, c, s, ie = k
        rpt_isna(y) && r in REG && (r, p, c) in RPC && (r, p) in RP_IRE && (r, t, p, c, s) in RTPCS_VARF && (r, p, c, ie, IN) in ireio || continue
        foreach(((v,),) -> cst[(r, v, t, p, c)] = GNum(RPT_NA), get(vint_of, (r, t, p), ()))
    end
    for (k, x) in cst
        count!("L159", _ci_assign_if!(CST_IREC, (sw..., k...), x))
    end
    _ci_put!(st, name, CST_IREC)
    return st
end

"""
    COST_ANN_IRE_STEP

The entry of `cost_ann_ire!` for `RPT_STEPS` (src/report/rpt_state.jl), with the arguments of
rptlite.rpt L153 when the run file's SOLVEDA is not 1.

GAMS: cost_ann.rpt L124-161, v4.9.8, as rptlite.rpt L153 includes it with empty %1 and %3
(rptlite.rpt L10).

Its place: after sol_ire.rpt (M1.6 change 5), rpt_obj.rpt
(changes 6 to 8) and cost_ann.rpt L15-123 (change 9), before cost_ann.rpt L163-209 (change 11).
Not pushed there by this file: the managing session lists the steps, in GAMS's order.

As defined it covers only the callers that give empty %1 and %2. For the others (a run file with
SOLVEDA 1, rptmain.stc, solve.stc) whoever registers the step must pass `prefix` and `index2` from
the run file's SOLVEDA and the caller.
"""
const COST_ANN_IRE_STEP = ("cost_ann_ire", "cost_ann.rpt L124-161", st -> cost_ann_ire!(st))
