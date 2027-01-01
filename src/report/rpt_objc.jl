# The objective coefficients of VAR_NCAP for the reports: COEF_OBJINV, the cost of one unit of
# new capacity (COEF_RTP) and its salvage value (PAR_OBJSAL) (M1.6 change 8: docs/m16-plan.md,
# "The changes", row 8).
#
# GAMS: rpt_objc.rpt L1-89 and L127-128, v4.9.8. L90 is
# `$IFI NOT '%BENCOST%'==YES $GOTO FINISH`; the label FINISH is L127 and L128
# (`OPTION CLEAR=RVP,CLEAR=PASTSUM`) runs on every path, so it is translated here. L90-126 (the
# cost-benefit indicators, BENCOST YES) are not translated: TIMES.jl refuses BENCOST (m16-q6), and
# for the same reason L20-21 (`$IF %STAGES%==YES $SET BENCOST NO`, `$IFI '%BENCOST%'==YES CNT = 1`)
# compile to nothing here.
#
# Who includes the file. Only rpt_obj.rpt L151: `$ BATINCLUDE rpt_objc.rpt "%1" "%2" %4`, after
# L148 (`$IFI %5==0 $EXIT`). The lines translated here read none of the three arguments (%1, %2
# and %3 appear only at L102-125), so no keyword stands for them. The callers of rpt_obj.rpt:
#
#   caller                                     rpt_obj.rpt's %5   reaches L151   SOW at L30
#   rptlite.rpt L149 ('%1' "%3" "%SOW%" ..)    empty              yes            see below
#   rptmain.stc L85 (S SOW, ,SOW ..)           empty              yes            the member the loop is at
#   rptmain.tm L38, rpt_ext.mlf L27,
#   solprep.msa L21                            0                  no (L148)      -
#
# and of rptlite.rpt, which reaches its L149 from: rptmain.mod L26; rptmain.stc L123; solve.stc
# L56, L86 and L125; rpt_ext.ecb L69; solve.msa L168. (rptmain.stc L24 and L115, solve.stc L14,
# rptmain.tm L18, rpt_ext.mlf L10 and rpt_ext.msa L17 leave rptlite.rpt at its L134, before the
# include.)
#
# The compile-time facts. Which text GAMS compiles depends on controls this file does not read
# from a run file: the caller gives each one as its own argument of `rpt_objc!`.
# - `capjd`, `capwd`: %CAPJD% (L14, L27) and %CAPWD% (L45, L50) are `OBJ_JD(R,CUR,K_EOH,JOT)*` and
#   `OBJ_WD(R,CUR,K_EOH,JOT,K)*` when coef_alt.lin was included (coef_alt.lin L91, L107), else
#   empty (setglobs.gms L360).
# - `tpulse`: the text of %TPULSE% (L70, L74) as rpt_obj.rpt L121-125 left it; rpt_obj.rpt sets it
#   before it includes this file, and eqobjvar.rpt (included at rpt_obj.rpt L128 with a fifth
#   argument) does not change it (eqobjvar.rpt L14). One of `RPT_OBJC_TPULSES`:
#     :periodyr     L121  PERIODYR(T,Y_EOH),OBJ_DISC(R,Y_EOH,CUR)*
#     :alt          L123  PERIODYR(T,Y_EOH),OBJ_DISC(R,Y_EOH,CUR)* OBJ_ALTV(R,T)*     (%OBJ% is ALT)
#     :lin          L124  TPULSEYR(T,Y_EOH),TPULSE(T,Y_EOH)*OBJ_DISC(R,Y_EOH,CUR)*    (%OBJ% is LIN)
#     :varcost_lin  L125  Y_EOH$OBJ_LINT(R,T,Y_EOH,CUR),OBJ_LINT(R,T,Y_EOH,CUR)*     (%VARCOST% is LIN)
#   L125 is tested last and L124 after L123, so the later one wins.
# - `stages`: whether L30 is compiled. L30 is `$IFI %STAGES%==YES`, which does not look at case:
#   it holds for YES and for the `Yes` that maindrv.mod L34 sets in a sensitivity run. (L20 is
#   `$IF`, exact, but it only sets BENCOST.)
# - `sow`: the members of the set SOW that L30's `SUM(SW_TSW(SOW,T,WW)$...)` runs over. SOW is a
#   dynamic set (initsys.mod L109). Inside the loop of rptmain.stc L85 it is the one member the
#   loop is at; from rptlite.rpt L149 no loop controls it and the sum runs over the members the
#   set has then (rptmain.stc L122, solve.stc L49, L82, L117 set them). The caller gives them as a
#   collection of labels; this file does not work them out.
# OBJ_ICOST, OBJ_ITAX, OBJ_ISUB, OBJ_FOM, OBJ_FTX, OBJ_FSB, OBJ_DCOST, OBJ_DLAGC, OBJ_FCOST,
# OBJ_FDELV and OBJ_FTAX are the macros of coef_obj.mod L157-168 over OB_ICOST, OB_ITAX, OB_ISUB,
# OB_FOM, OB_FTX, OB_FSB, OB_DCC, OB_DLC, OB_FCOS, OB_FDEL and OB_FTAX, with the year moved last:
# OBJ_ICOST(r,y,p,cur) is OB_ICOST(r,p,cur,y), OBJ_FCOST(r,y,p,c,s,cur) is OB_FCOS(r,p,c,s,cur,y).
#
# What the state must hold already (lines of earlier report files; none is repeated here).
# - rptlite.rpt L18 (M1.6 change 4): the EPS entries of RPT_OPT are removed, so CNT (L9) is a
#   number or zero.
# - rptlite.rpt L148 (change 4): `OPTION CLEAR=COEF_OBJINV`. L17 writes only for the processes of
#   PRC_CAP and L18 only where PAR_OBJCAP has a value; an older entry elsewhere would stay.
# - rpt_obj.rpt L11-14 (change 6): NCAP_YES and RTP_CAPVL, read at L82; L66-67: RVPRL and
#   VAR_SCAP.L, read at L82; L71: RTP_ISHPR, read at L44 and L48; L118: PASTSUM is empty.
#
# Index names. T and TT are MILESTONYR, V is MODLYEAR, K is EACHYEAR, LL is ALLYEAR, JOT and LIFE
# are AGE, JJ is J, C is COM, TS and SL are ALL_TS, R is REG, P is PRC; Y, Y_EOH and K_EOH are
# sets of their own. An index narrower than the position's domain keeps out the other members,
# and is written as an explicit test below. `RTP(R,V(TT),P)` (L66) controls TT and V together:
# the year is a milestone year and a model year, the right-hand side reads it as V and its T is
# free (GAMS 54.6.1, a program of the same shape: docs/discrepancies.md G128).
# `Y_EOH(LL+(ORD(AGE)-1))` (L49) is the year that many places after LL in ALLYEAR, kept only when
# it is in Y_EOH; the right-hand side reads it as Y_EOH (as in eqobjann.tm L88,
# src/model/eqobjann.jl).
#
# Zeros and EPS. An assignment with `=` whose right-hand side is 0 leaves no record; one whose
# right-hand side is EPS leaves an EPS record. The values are computed as `GNum`
# (src/model/gams_data.jl). In the dictionaries below an entry of 0.0 is EPS, as in `GamsParam`;
# `$`-conditions hold for it.
#
# Divisions (docs/discrepancies.md G110, U46). None of the divisions of L1-89 has a `$` of its
# own. Which of them GAMS 54.6.1 evaluates was looked at by running the lines themselves, copied by
# line number, on random small states with zero and absent divisors. The rules below describe what
# was seen; GAMS's own condition is not known in full, and at L35 it also evaluates entries that they
# leave out (U46, at the end of this part). Every left-hand side is cleared just before its
# statement (L12, L24, L34, L79); the rules hold for that case.
# - `SUM(...)/B` (L17, and L46 and L56 inside the outer sum) is always evaluated: for every T (L17)
#   and for every member of OBJ_SUMIV with its year in K_EOH (L46, L56), also when the sum on top
#   is empty.
# - The quotients of L13, L26, L35 and L82 are evaluated for the entries of the left-hand side for
#   which GAMS evaluates the right-hand side at all. The rule for that reads the records alone, one
#   index of the left-hand side after the other, in the order R, T, P, CUR. At each index:
#     a symbol holds when it has a record that agrees with the entry up to that index (an index the
#       symbol does not have, or has only behind an index that the left-hand side does not control,
#       says nothing: OBJ_DISC(R,Y,CUR) is looked at for R only);
#     a product, and a SUM over a set or with a `$`, holds when each of its parts holds;
#     `+` and `-` hold when one of the terms holds; `1-x`, `1+x` and a quotient always hold.
#   The entry is evaluated when the right-hand side holds at every index; at L82, a sum of three
#   terms, it need not be the same term each time. Whether a record then adds to the value does not
#   matter: OBJ_SUMII with a year outside K_EOH and OBJ_SUMIII with a K outside EACHYEAR count.
# - EPS. A factor whose symbol has an EPS record anywhere takes the other factors of its product out
#   of the rule (they no longer need to hold), since a product with a special value cannot be
#   skipped for a zero. With an EPS in COR_SALVI or OBJ_DIVI (L13, L26) or in COR_SALVD or
#   OBJ_DIVIII (L35) every entry is evaluated; at L82 every entry with an EPS in RVPRL, and every entry
#   whose (R,CUR) has an OBJ_DCEOH with an EPS in that symbol. An EPS in the value behind a `$` does
#   not count so: SALV_INV at L15, RTP_CAPVL and the levels of VAR_SCAP at L82.
# The rule written out, without EPS: L13 needs OBJ_SUMII for (R,T,P), OBJ_DISC for R and, with %CAPJD%,
# OBJ_JD for (R,CUR); L26 needs the same and OBJ_ICOST, OBJ_ITAX or OBJ_ISUB for (R,P,CUR); L35
# needs OBJ_SUMIII for (R,T,P), OBJ_DCOST for (R,T,P,CUR) and OBJ_DISC for R. At L82 the quotient is
# evaluated also for an entry outside OBJ_SUMS, when the other terms hold; RVPRL and NCAP_YES must
# hold for it in any case.
# Where a quotient is evaluated, a zero, absent or EPS divisor is an execution error, also when
# the numerator is 0 and when the sum beside it is 0. GAMS logs it, stores UNDF and goes on
# (return code 3). TIMES.jl does not go on: the function stops with an error that names the
# entry. Where the rule leaves an entry out, the function neither divides nor stops, and there is no
# record. So the rule is asked only for an entry with a zero divisor (`_oc_div_if`): with a divisor,
# an entry that the rule leaves out has the value 0 and no record.
# Two things GAMS was seen to do are not followed (U46). A symbol that had an EPS record and lost it
# when the whole symbol was assigned anew from another parameter still counts as one with EPS in
# GAMS. And at L35 GAMS can evaluate an entry for which the sum's `$OBJ_DCOST(R,T,P,CUR)` is false,
# with no EPS record in OB_DCC: for example the entry of 2013 when 2010 and 2013 both have a member of
# OBJ_SUMIII and the process has a cost in 2011 only. In the programs tried it was a later entry of
# the same R, P and CUR; the full condition is not known. In both, with a divisor, both sides have
# no record and no value differs. With a zero or absent divisor GAMS logs a division by zero and stores
# UNDF, which the later lines carry on: from L13 into COEF_OBJINV (L18), from L26 and L35 into
# PAR_OBJCAP (L35 by way of L38) and COEF_RTP (L89). The function goes on with no record of the divided
# statement, so those three hold what their other terms give (COEF_OBJINV: the value of MY_ARRAY from
# L17), a number or no record, where GAMS has UNDF. At L82 the UNDF would stay in PAR_OBJSAL and go on
# into COEF_RTP, but no run has a zero divisor there: rpt_obj.rpt L12-14 give NCAP_YES only where
# RTP_CAPVL is above 0.

"`RPT_OBJC_TPULSES`: the texts of %TPULSE% `rpt_objc!` knows (rpt_obj.rpt L121-125)."
const RPT_OBJC_TPULSES = (:periodyr, :alt, :lin, :varcost_lin)

# An entry as a GAMS value: an exact zero when absent, EPS when present with 0.0.
function _oc_g(d::AbstractDict, k)
    v = get(d, k, nothing)
    v === nothing && return GZERO
    return v == 0.0 ? GEPS : GNum(v)
end

# `d[k] = x` as a GAMS `=`: an exact 0 removes the entry; EPS is kept, as 0.0.
function _oc_assign!(d::Dict, k, x::GNum)
    iszero(x) ? delete!(d, k) : (d[k] = x.eps ? 0.0 : x.v)
    return x
end

# `d[k] $= x`: nothing happens for an exact 0.
_oc_assign_if!(d::Dict, k, x::GNum) = iszero(x) ? x : _oc_assign!(d, k, x)

# `a / b` where GAMS evaluates it: a division by zero or EPS, an execution error in GAMS (which
# stores UNDF and goes on), stops here; `what()` names the entry.
function _oc_div(a::GNum, b::GNum, what::Function)
    b.v == 0.0 && throw(ArgumentError("division by zero, an execution error in GAMS: " * what()))
    return a / b
end

# Which entries of a left-hand side (R,T,P,CUR) are evaluated by the rule (the head of this file,
# "Divisions"): whether a part of the right-hand side holds at each of the four indices, and
# whether a symbol in it has an EPS record.
struct _OcPart
    at::NTuple{4,Bool}
    eps::Bool
end
_oc_always(eps::Bool) = _OcPart((true, true, true, true), eps)          # a quotient, `1-x`, `1+x`
_oc_times(a::_OcPart, b::_OcPart) = _OcPart((a.at .| b.eps) .& (b.at .| a.eps), a.eps || b.eps)
_oc_plus(a::_OcPart, b::_OcPart) = _OcPart(a.at .| b.at, a.eps || b.eps)
_oc_over(set::_OcPart, body::_OcPart) = _OcPart(set.at .& body.at, body.eps)   # SUM(set, body), SUM(..$c, body)
_oc_has_eps(d::AbstractDict) = any(==(0.0), values(d))

# The part one symbol makes: `lev[i]` is the left-hand index (1 to 4) at position i of its records.
function _oc_part(keys, lev::Tuple, eps::Bool=false)
    cut(k, m) = ntuple(i -> i <= m ? k[i] : "", Val(4))
    seen = [Set{NTuple{4,String}}(cut(k, m) for k in keys) for m in eachindex(lev)]
    return function (e::NTuple{4,String})
        k = ntuple(i -> i <= length(lev) ? e[lev[i]] : "", Val(4))
        return _OcPart(ntuple(l -> (m = findfirst(==(l), lev); m === nothing || cut(k, m) in seen[m]), Val(4)), eps)
    end
end
_oc_part(d::AbstractDict, lev::Tuple) = _oc_part(keys(d), lev, _oc_has_eps(d))

# `a / b` in a product or sum that GAMS may leave out: `nothing` where it does. `evaluated()` is asked
# only for a zero divisor.
function _oc_div_if(evaluated::Function, a::GNum, b::GNum, what::Function)
    b.v == 0.0 && !evaluated() && return nothing
    return _oc_div(a, b, what)
end

# A part is built from the records the first time it is asked for, so never in a run without a zero divisor.
function _oc_lazy(build::Function)
    part = Ref{Any}(nothing)
    return function (e::NTuple{4,String})
        part[] === nothing && (part[] = build())
        return part[](e)::_OcPart
    end
end

# The spelling the state has for a label the GAMS code writes ('NCAP', '0', '1', ...).
function _oc_label(st::ReportState, s::AbstractString)
    key = label_key(s)
    for u in st.uels
        label_key(u) == key && return u
    end
    return String(s)
end

_oc_dict(st::ReportState, name::AbstractString) = rpt_param(st, name).values

_oc_put!(st::ReportState, name::AbstractString, d::Dict{NTuple{N,String},Float64}) where {N} =
    rpt_put!(st, name, GamsParam{N}(String(name), collect(keys(d)), d))

# members grouped by some of their positions, each group in the order given
function _oc_group(keys, by::NTuple{M,Int}, rest::NTuple{L,Int}) where {M,L}
    g = Dict{NTuple{M,String},Vector{NTuple{L,String}}}()
    for k in keys
        push!(get!(() -> NTuple{L,String}[], g, ntuple(i -> k[by[i]], Val(M))), ntuple(i -> k[rest[i]], Val(L)))
    end
    return g
end

# ROUND(x,7): halves away from zero (as `ground8_stc` in src/ext/stc/stages.jl does for 8
# places); ROUND of EPS is a plain 0 (docs/discrepancies.md G128, G38).
_oc_round7(x::GNum) = GNum(round(x.v * 1e7, RoundNearestTiesAway) / 1e7)

"""
    rpt_objc!(st; capjd, capwd, tpulse, stages, sow=nothing, trace=nothing) -> st

The objective coefficients of new capacity, for the reports that divide a marginal by them.

GAMS: rpt_objc.rpt L1-89 and L127-128, v4.9.8, as rpt_obj.rpt L151 includes it (the head of this
file has the callers). The keyword arguments are the compile-time facts: `capjd` and `capwd`
(%CAPJD% and %CAPWD% are not empty), `tpulse` (the text of %TPULSE%, one of
`RPT_OBJC_TPULSES`), `stages` (L30's `\$IFI %STAGES%==YES` holds) and, with `stages`, `sow`: the
labels of the members of SOW that L30 sums over, one label inside the loop of rptmain.stc L85.

What it writes:
- VAR_NCAP.M (L9): 0 for the processes and periods of RTP_OFF;
- CNT (L9): RPT_OPT('NCAP','1');
- MY_ARRAY(T) (L17): the discount factors of a period's investment years over its lead time,
  for the last pair of G_RCUR;
- COEF_OBJINV(R,T,P) (L17-18): the effect of one unit of investment cost on the objective, and
  for a process without investment costs the value of MY_ARRAY;
- with CNT not zero, PAR_OBJCAP(R,T,P,CUR) (L26-62): the discounted cost of one unit of new
  capacity, investment (L26-30), decommissioning (L35-38), fixed costs (L43-58) and
  decommissioning surveillance (L61-62); without it PAR_OBJCAP is empty (L24);
- PAR_OBJSAL(R,T,P,CUR) (L80-87): the salvage value of one unit of new capacity;
- COEF_RTP(R,T,P) (L89): the cost less the salvage value, rounded to 7 places, summed over the
  currencies; empty when CNT is zero.

What it clears: PAR_OBJCAP (L12, L24), PAR_OBJSAL (L34, L41, L65, L79), COEF_RTP (L79), RVP and
PASTSUM (L128). PASTSUM, the cost of the flows tied to capacity (L66-75, with CNT not zero), is
computed and then cleared at L128: only L90-126, which are not translated, read it.

`trace`, when given a dictionary, gets copies of what a later line clears or writes over:
"PAR_OBJCAP@L13" (L13-15, read by L18), "PAR_OBJSAL@L35", "PAR_OBJSAL@L43" and "PASTSUM@L66".
It changes nothing.

A division that the rule of G110 evaluates with a zero, absent or EPS divisor stops with an error
that names the entry (the head of this file, "Divisions"). For an entry GAMS
evaluates outside the rule (U46) with a zero or absent divisor (L13, L26, L35) there is no stop: PAR_OBJCAP,
COEF_RTP and COEF_OBJINV can then hold a number or no record where GAMS has UNDF.
"""
function rpt_objc!(st::ReportState; capjd::Bool, capwd::Bool, tpulse::Symbol, stages::Bool,
                   sow::Union{Nothing,AbstractVector{<:AbstractString},AbstractSet{<:AbstractString},Tuple}=nothing,
                   trace::Union{Nothing,AbstractDict}=nothing)
    tpulse in RPT_OBJC_TPULSES || throw(ArgumentError("tpulse = $tpulse: one of $(RPT_OBJC_TPULSES)"))
    stages && sow === nothing &&
        throw(ArgumentError("rpt_objc!: with stages=true the caller gives the members of SOW that L30 sums over (sow)"))
    lab(s) = _oc_label(st, s)
    D(name) = _oc_dict(st, name)
    S(name) = rpt_set(st, name)
    NO1, NO2, NO3 = NTuple{1,String}[], NTuple{2,String}[], NTuple{3,String}[]

    RTP, T, V, K = S("RTP"), S("T"), S("V"), S("K")
    Y, Y_EOH, K_EOH = S("Y"), S("Y_EOH"), S("K_EOH")
    RDCUR, OBJ_ICUR, OBJ_FCUR, CUR = S("RDCUR"), S("OBJ_ICUR"), S("OBJ_FCUR"), S("CUR")
    inT(y) = (y,) in T
    inV(y) = (y,) in V
    inK(y) = (y,) in K
    inY(y) = (y,) in Y
    curs_of = _oc_group(RDCUR.keys, (1,), (2,))                                    # r => cur of RDCUR
    obj_disc, salv_inv = D("OBJ_DISC"), D("SALV_INV")
    cor_salvi, obj_divi = D("COR_SALVI"), D("OBJ_DIVI")
    ob_icost, ob_itax, ob_isub = D("OB_ICOST"), D("OB_ITAX"), D("OB_ISUB")
    ob_dcc, ob_dlc = D("OB_DCC"), D("OB_DLC")
    icost(r, k, p, cur) = _oc_g(ob_icost, (r, p, cur, k))        # the macro OBJ_ICOST(r,y,p,m) (coef_obj.mod L157)
    dcost(r, k, p, cur) = _oc_g(ob_dcc, (r, p, cur, k))          # OBJ_DCOST (L163)
    dlagc(r, k, p, cur) = _oc_g(ob_dlc, (r, p, cur, k))          # OBJ_DLAGC (L164)
    obj_jd = capjd ? D("OBJ_JD") : Dict{NTuple{4,String},Float64}()
    jd(r, cur, k_eoh, jot) = capjd ? _oc_g(obj_jd, (r, cur, k_eoh, jot)) : GNum(1.0)       # %CAPJD%
    obj_wd = capwd ? D("OBJ_WD") : Dict{NTuple{5,String},Float64}()
    wd(r, cur, k_eoh, jot, k) = capwd ? _oc_g(obj_wd, (r, cur, k_eoh, jot, k)) : GNum(1.0) # %CAPWD%

    # ---- L9: VAR_NCAP.M(RTP_OFF(R,T,P)) = 0; CNT = RPT_OPT('NCAP','1');
    ncap_m = rpt_attr(st, "VAR_NCAP", "marginal").values
    off = [k for k in S("RTP_OFF").keys if inT(k[2]) && haskey(ncap_m, k)]
    if !isempty(off)
        m = copy(ncap_m)
        foreach(k -> delete!(m, k), off)
        rpt_put_attr!(st, "VAR_NCAP", "marginal", GamsParam{3}("VAR_NCAP", collect(keys(m)), m))
    end
    cnt = _oc_g(D("RPT_OPT"), (lab("NCAP"), lab("1")))
    cnt_on = !iszero(cnt)                                        # IF(CNT, ...) and $CNT

    # ---- L12: OPTION CLEAR=PAR_OBJCAP;
    par_objcap = Dict{NTuple{4,String},Float64}()
    # ---- L13-15: PAR_OBJCAP(OBJ_ICUR(R,T,P,CUR)) = COR_SALVI(R,T,P,CUR) / OBJ_DIVI(R,T,P) *
    #        SUM(OBJ_SUMII(R,T,P,LIFE,K_EOH,JOT), %CAPJD%
    #          SUM(INVSPRED(K_EOH,JOT,Y,K), (1-SALV_INV(R,T,P,Y)$OBJ_SUMS(R,T,P)) * OBJ_DISC(R,K,CUR)));
    sumii_of = _oc_group((k for k in S("OBJ_SUMII").keys if (k[5],) in K_EOH), (1, 2, 3), (4, 5, 6))   # (r,t,p) => (life, k_eoh, jot)
    # which entries the rule evaluates (the head of this file, "Divisions"; G110)
    p_disc = _oc_lazy(() -> _oc_part(obj_disc, (1,)))
    p_sumii = _oc_lazy(() -> _oc_part(S("OBJ_SUMII").keys, (1, 2, 3)))
    p_jd = capjd ? _oc_lazy(() -> _oc_part(obj_jd, (1, 4))) : (_ -> nothing)
    with_jd(x, e) = capjd ? _oc_times(p_jd(e), x) : x            # %CAPJD%
    quot_i = _oc_lazy(() -> (q = _oc_always(_oc_has_eps(cor_salvi) || _oc_has_eps(obj_divi)); _ -> q))
    evaluated13(e) = all(_oc_times(quot_i(e), _oc_over(p_sumii(e), with_jd(p_disc(e), e))).at)
    INVSPRED = S("INVSPRED")
    invspred_yk = _oc_group((k for k in INVSPRED.keys if inY(k[3]) && inK(k[4])), (1, 2), (3, 4))       # (k_eoh,jot) => (y, k)
    OBJ_SUMS = S("OBJ_SUMS")
    for k in OBJ_ICUR.keys
        (r, t, p, cur) = k
        inT(t) || continue
        sums = (r, t, p) in OBJ_SUMS
        s = GZERO
        for (_, k_eoh, jot) in get(sumii_of, (r, t, p), NO3)
            a = GZERO
            for (y, kk) in get(invspred_yk, (k_eoh, jot), NO2)
                a += (1 - gif(_oc_g(salv_inv, (r, t, p, y)), sums)) * _oc_g(obj_disc, (r, kk, cur))
            end
            s += jd(r, cur, k_eoh, jot) * a
        end
        q = _oc_div_if(() -> evaluated13(k), _oc_g(cor_salvi, k), _oc_g(obj_divi, (r, t, p)),
                       () -> "COR_SALVI$(k)/OBJ_DIVI$((r, t, p)) (rpt_objc.rpt L13)")
        q === nothing && continue                                # left out by the rule: no record
        _oc_assign!(par_objcap, k, q * s)
    end
    trace === nothing || (trace["PAR_OBJCAP@L13"] = copy(par_objcap))
    # ---- L17: LOOP(G_RCUR(R,CUR), MY_ARRAY(T)=SUM(PERDINV(T,Y),OBJ_DISC(R,Y,CUR))/LEAD(T);
    #             COEF_OBJINV(RTP(R,T,P))$PRC_CAP(R,P)=MY_ARRAY(T));
    my_array = copy(D("MY_ARRAY"))
    coef_objinv = copy(D("COEF_OBJINV"))
    lead_ = D("LEAD")
    perdinv_of = _oc_group((k for k in S("PERDINV").keys if inT(k[1]) && inY(k[2])), (1,), (2,))        # t => y
    PRC_CAP = S("PRC_CAP")
    rtp_cap_of = _oc_group((k for k in RTP.keys if inT(k[2]) && (k[1], k[3]) in PRC_CAP), (1,), (2, 3)) # r => (t, p)
    for (r, cur) in S("G_RCUR").keys
        for (t,) in T.keys
            s = GZERO
            for (y,) in get(perdinv_of, (t,), NO1)
                s += _oc_g(obj_disc, (r, y, cur))
            end
            _oc_assign!(my_array, (t,), _oc_div(s, _oc_g(lead_, (t,)), () -> "MY_ARRAY('$t'): LEAD('$t') (rpt_objc.rpt L17)"))
        end
        for (t, p) in get(rtp_cap_of, (r,), NO2)
            _oc_assign!(coef_objinv, (r, t, p), _oc_g(my_array, (t,)))
        end
    end
    # ---- L18: COEF_OBJINV(RTP(R,T,P)) $= SUM(RDCUR(R,CUR)$PAR_OBJCAP(R,T,P,CUR),PAR_OBJCAP(R,T,P,CUR));
    sum_cur(d, r, t, p) = sum((_oc_g(d, (r, t, p, cur)) for (cur,) in get(curs_of, (r,), NO1)); init=GZERO)
    for (r, t, p) in unique!([(k[1], k[2], k[3]) for k in keys(par_objcap)])
        ((r, t, p) in RTP && inT(t)) || continue
        _oc_assign_if!(coef_objinv, (r, t, p), sum_cur(par_objcap, r, t, p))
    end
    # ---- L20-21: BENCOST, not compiled (the head of this file)
    # ---- L24: OPTION CLEAR=PAR_OBJCAP;
    empty!(par_objcap)
    par_objsal = Dict{NTuple{4,String},Float64}()
    # `PAR_OBJCAP(RTP(R,T,P),CUR)$PAR_OBJSAL(R,T,P,CUR) = PAR_OBJCAP(R,T,P,CUR) + PAR_OBJSAL(R,T,P,CUR)` (L38, L58)
    function add_objsal!()
        for (k, _) in par_objsal
            ((k[1], k[2], k[3]) in RTP && inT(k[2])) || continue
            _oc_assign!(par_objcap, k, _oc_g(par_objcap, k) + _oc_g(par_objsal, k))
        end
    end
    sumivs_of = _oc_group((k for k in S("OBJ_SUMIVS").keys if inK(k[4]) && inY(k[5])), (1, 2, 3), (4, 5)) # (r,t,p) => (k, y)
    if cnt_on
        # ---- L25-30: IF(CNT,
        #   PAR_OBJCAP(OBJ_ICUR(R,T,P,CUR)) = COR_SALVI(R,T,P,CUR) / OBJ_DIVI(R,T,P) *
        #     SUM(OBJ_SUMII(R,T,P,LIFE,K_EOH,JOT), %CAPJD%
        #       SUM(INVSPRED(K_EOH,JOT,Y,K), OBJ_DISC(R,K,CUR) *
        #         (OBJ_ICOST(R,K,P,CUR) + OBJ_ITAX(R,K,P,CUR) - OBJ_ISUB(R,K,P,CUR)
        # $IFI %STAGES%==YES +SUM(SW_TSW(SOW,T,WW)$OBJ_SIC(R,T,P,WW),OBJ_SIC(R,T,P,WW)*OBJ_ICOST(R,K,P,CUR)*(1-SALV_INV(R,T,P,Y)))
        #         )));
        obj_sic = stages ? D("OBJ_SIC") : Dict{NTuple{4,String},Float64}()
        sows = stages ? Set{String}(String(s) for s in sow) : Set{String}()
        tsw_of = stages ? _oc_group((k for k in S("SW_TSW").keys if k[1] in sows && inT(k[2])), (2,), (3,)) :
                 Dict{NTuple{1,String},Vector{NTuple{1,String}}}()                                      # t => ww, once per member of SOW
        # which entries the rule evaluates: as L13, and the costs in the product with OBJ_DISC
        p_icost, p_itax, p_isub = (let d = d; _oc_lazy(() -> _oc_part(d, (1, 3, 4))); end for d in (ob_icost, ob_itax, ob_isub))
        p_sic = _oc_lazy(() -> _oc_part(obj_sic, (1, 2, 3)))
        function evaluated26(e)
            c = _oc_plus(_oc_plus(p_icost(e), p_itax(e)), p_isub(e))
            stages && (c = _oc_plus(c, _oc_over(p_sic(e), _oc_times(_oc_times(p_sic(e), p_icost(e)), _oc_always(_oc_has_eps(salv_inv))))))
            return all(_oc_times(quot_i(e), _oc_over(p_sumii(e), with_jd(_oc_times(p_disc(e), c), e))).at)
        end
        for k in OBJ_ICUR.keys
            (r, t, p, cur) = k
            inT(t) || continue
            s = GZERO
            for (_, k_eoh, jot) in get(sumii_of, (r, t, p), NO3)
                a = GZERO
                for (y, kk) in get(invspred_yk, (k_eoh, jot), NO2)
                    c = icost(r, kk, p, cur) + _oc_g(ob_itax, (r, p, cur, kk)) - _oc_g(ob_isub, (r, p, cur, kk))
                    if stages
                        e = GZERO
                        for (ww,) in get(tsw_of, (t,), NO1)
                            haskey(obj_sic, (r, t, p, ww)) || continue
                            e += _oc_g(obj_sic, (r, t, p, ww)) * icost(r, kk, p, cur) * (1 - _oc_g(salv_inv, (r, t, p, y)))
                        end
                        c += e
                    end
                    a += _oc_g(obj_disc, (r, kk, cur)) * c
                end
                s += jd(r, cur, k_eoh, jot) * a
            end
            q = _oc_div_if(() -> evaluated26(k), _oc_g(cor_salvi, k), _oc_g(obj_divi, (r, t, p)),
                           () -> "COR_SALVI$(k)/OBJ_DIVI$((r, t, p)) (rpt_objc.rpt L26)")
            q === nothing && continue
            _oc_assign!(par_objcap, k, q * s)
        end
        # ---- L34: OPTION CLEAR=PAR_OBJSAL;
        # ---- L35-36: PAR_OBJSAL(RTP(R,T,P),CUR)$RDCUR(R,CUR) = COR_SALVD(R,T,P,CUR) / OBJ_DIVIII(R,T,P) *
        #        SUM(OBJ_SUMIII(R,T,P,LL,K,Y)$OBJ_DCOST(R,T,P,CUR), OBJ_DISC(R,Y,CUR) * OBJ_DCOST(R,K,P,CUR));
        cor_salvd, obj_diviii = D("COR_SALVD"), D("OBJ_DIVIII")
        sumiii_of = _oc_group((k for k in S("OBJ_SUMIII").keys if inK(k[5]) && inY(k[6])), (1, 2, 3), (5, 6)) # (r,t,p) => (k, y)
        # which entries the rule evaluates; the sum's `$` is at the period, OBJ_DCOST(R,T,P,CUR). GAMS can also
        # evaluate an entry for which that `$` is false (U46 (b); the full condition is not known): not followed here
        quot_iii = _oc_lazy(() -> (q = _oc_always(_oc_has_eps(cor_salvd) || _oc_has_eps(obj_diviii)); _ -> q))
        p_sumiii = _oc_lazy(() -> _oc_part(S("OBJ_SUMIII").keys, (1, 2, 3)))
        p_dcost = _oc_lazy(() -> _oc_part(ob_dcc, (1, 3, 4)))
        function evaluated35(e)
            at_t = _OcPart((true, true, true, haskey(ob_dcc, (e[1], e[3], e[4], e[2]))), false)
            return all(_oc_times(quot_iii(e), _oc_over(p_sumiii(e), _oc_over(at_t, _oc_times(p_disc(e), p_dcost(e))))).at)
        end
        for (r, t, p) in RTP.keys
            inT(t) || continue
            for (cur,) in get(curs_of, (r,), NO1)
                q = _oc_div_if(() -> evaluated35((r, t, p, cur)), _oc_g(cor_salvd, (r, t, p, cur)), _oc_g(obj_diviii, (r, t, p)),
                               () -> "COR_SALVD$((r, t, p, cur))/OBJ_DIVIII$((r, t, p)) (rpt_objc.rpt L35)")
                q === nothing && continue
                s = GZERO
                for (kk, y) in (haskey(ob_dcc, (r, p, cur, t)) ? get(sumiii_of, (r, t, p), NO2) : NO2)   # the sum's `$`
                    s += _oc_g(obj_disc, (r, y, cur)) * dcost(r, kk, p, cur)
                end
                _oc_assign!(par_objsal, (r, t, p, cur), q * s)
            end
        end
        trace === nothing || (trace["PAR_OBJSAL@L35"] = copy(par_objsal))
        # ---- L38: PAR_OBJCAP(RTP(R,T,P),CUR)$PAR_OBJSAL(R,T,P,CUR) = PAR_OBJCAP(R,T,P,CUR) + PAR_OBJSAL(R,T,P,CUR));
        add_objsal!()
    end
    # ---- L41: OPTION CLEAR=PAR_OBJSAL;
    empty!(par_objsal)
    if cnt_on
        # ---- L42-56: IF(CNT,
        #   PAR_OBJSAL(OBJ_FCUR(R,T,P,CUR)) =
        #     SUM(OBJ_SUMIV(K_EOH,R,T,P,JOT,LIFE)$(NOT RTP_ISHPR(R,T,P)),
        #        SUM(INVSPRED(K_EOH,JOT,LL,K), OBJ_LIFE(LL,R,JOT,LIFE,CUR) * %CAPWD%
        #         (OBJ_FOM(R,K,P,CUR)+OBJ_FTX(R,K,P,CUR)-OBJ_FSB(R,K,P,CUR))) / OBJ_DIVIV(R,T,P)) +
        #     SUM(OBJ_SUMIV(K_EOH,RTP_ISHPR(R,T,P),JOT,LIFE),
        #        SUM((INVSPRED(K_EOH,JOT,LL,K),OPYEAR(LIFE,AGE),Y_EOH(LL+(ORD(AGE)-1))),
        #            OBJ_DISC(R,Y_EOH,CUR) * %CAPWD%
        #               (
        #                 OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,T,P,'1',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) +
        #                 OBJ_FTX(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,T,P,'2',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) -
        #                 OBJ_FSB(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,T,P,'3',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1))
        #               )
        #            ) / OBJ_DIVIV(R,T,P));
        sumiv_of = _oc_group((k for k in S("OBJ_SUMIV").keys if (k[1],) in K_EOH), (2, 3, 4), (1, 5, 6))  # (r,t,p) => (k_eoh, jot, life)
        invspred_llk = _oc_group((k for k in INVSPRED.keys if inK(k[4])), (1, 2), (3, 4))                 # (k_eoh,jot) => (ll, k)
        RTP_ISHPR = S("RTP_ISHPR")
        obj_life, obj_diviv = D("OBJ_LIFE"), D("OBJ_DIVIV")
        ob_fom, ob_ftx, ob_fsb = D("OB_FOM"), D("OB_FTX"), D("OB_FSB")
        ages_of = _oc_group(S("OPYEAR").keys, (1,), (2,))                                                 # life => age
        ord_age = Dict(k[1] => i for (i, k) in enumerate(S("AGE").keys))                                  # ORD(AGE)
        allyear = [k[1] for k in S("ALLYEAR").keys]
        pos_year = Dict(y => i for (i, y) in enumerate(allyear))
        shape, multi = D("SHAPE"), D("MULTI")
        shape_of = _oc_group(S("RTP_SHAPE").keys, (1, 2, 3, 4), (5, 6))                                   # (r,t,p,class) => (j, jj)
        j1, j2, j3 = lab("1"), lab("2"), lab("3")
        function shaped(r, t, p, cls, age, y_eoh)
            s = GZERO
            for (j, jj) in get(shape_of, (r, t, p, cls), NO2)
                s += _oc_g(shape, (j, age)) * _oc_g(multi, (jj, y_eoh)) - 1
            end
            return 1 + s
        end
        for k in OBJ_FCUR.keys
            (r, t, p, cur) = k
            inT(t) || continue
            ishpr = (r, t, p) in RTP_ISHPR
            x = GZERO
            for (k_eoh, jot, life) in get(sumiv_of, (r, t, p), NO3)
                a = GZERO
                for (ll, kk) in get(invspred_llk, (k_eoh, jot), NO2)
                    w = wd(r, cur, k_eoh, jot, kk)
                    fom, ftx, fsb = _oc_g(ob_fom, (r, p, cur, kk)), _oc_g(ob_ftx, (r, p, cur, kk)), _oc_g(ob_fsb, (r, p, cur, kk))
                    if !ishpr
                        a += _oc_g(obj_life, (ll, r, jot, life, cur)) * w * (fom + ftx - fsb)
                    else
                        for (age,) in get(ages_of, (life,), NO1)
                            i = pos_year[ll] + ord_age[age] - 1
                            i <= length(allyear) || continue
                            y = allyear[i]
                            (y,) in Y_EOH || continue
                            a += _oc_g(obj_disc, (r, y, cur)) * w *
                                 (fom * shaped(r, t, p, j1, age, y) + ftx * shaped(r, t, p, j2, age, y) - fsb * shaped(r, t, p, j3, age, y))
                        end
                    end
                end
                x += _oc_div(a, _oc_g(obj_diviv, (r, t, p)), () -> "OBJ_DIVIV$((r, t, p)) (rpt_objc.rpt L$(ishpr ? 56 : 46))")
            end
            _oc_assign!(par_objsal, k, x)
        end
        trace === nothing || (trace["PAR_OBJSAL@L43"] = copy(par_objsal))
        # ---- L58: PAR_OBJCAP(RTP(R,T,P),CUR)$PAR_OBJSAL(R,T,P,CUR) = PAR_OBJCAP(R,T,P,CUR) + PAR_OBJSAL(R,T,P,CUR));
        add_objsal!()
        # ---- L61-62: PAR_OBJCAP(RTP(R,T,P),CUR)$(OBJ_DLAGC(R,T,P,CUR)$CNT) = PAR_OBJCAP(R,T,P,CUR) +
        #        SUM(OBJ_SUMIVS(R,T,P,K,Y), OBJ_DISC(R,Y,CUR) * OBJ_DLAGC(R,K,P,CUR));
        for (r, p, cur, t) in collect(keys(ob_dlc))
            ((r, t, p) in RTP && inT(t)) || continue
            s = GZERO
            for (kk, y) in get(sumivs_of, (r, t, p), NO2)
                s += _oc_g(obj_disc, (r, y, cur)) * dlagc(r, kk, p, cur)
            end
            _oc_assign!(par_objcap, (r, t, p, cur), _oc_g(par_objcap, (r, t, p, cur)) + s)
        end
    end
    # ---- L65: OPTION CLEAR=PAR_OBJSAL;
    empty!(par_objsal)
    # ---- L66-75: PASTSUM(RTP(R,V(TT),P))$CNT =
    #   SUM((RPC_CAPFLO(R,V,P,C),RDCUR(R,CUR)),
    #     SUM(VNT(V,T)$(COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)),(COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)) *
    #       SUM(RPCS_VAR(R,P,C,TS), G_YRFR(R,TS) * SUM(TS_ANN(TS,SL),SUM(%TPULSE%(OBJ_FCOST(R,Y_EOH,P,C,SL,CUR)+OBJ_FDELV(R,Y_EOH,P,C,SL,CUR)+OBJ_FTAX(R,Y_EOH,P,C,SL,CUR)))))) +
    #     SUM((RTP_CPTYR(R,V,T,P),IO)$NCAP_COM(R,V,P,C,IO),
    #       COEF_CPT(R,V,T,P) * NCAP_COM(R,V,P,C,IO) * (1 + COEF_CIO(R,V,T,P,C,IO)) *
    #       SUM(RPCS_VAR(R,P,C,TS), G_YRFR(R,TS) * SUM(TS_ANN(TS,SL),SUM(%TPULSE%(OBJ_FCOST(R,Y_EOH,P,C,SL,CUR)+OBJ_FDELV(R,Y_EOH,P,C,SL,CUR)+OBJ_FTAX(R,Y_EOH,P,C,SL,CUR))))))
    #   );
    pastsum = copy(D("PASTSUM"))
    if cnt_on
        capflo_of = _oc_group(S("RPC_CAPFLO").keys, (1, 2, 3), (4,))                                      # (r,v,p) => c
        if !isempty(capflo_of)
            coef_icom, coef_ocom = D("COEF_ICOM"), D("COEF_OCOM")
            ncap_com, coef_cpt, coef_cio = D("NCAP_COM"), D("COEF_CPT"), D("COEF_CIO")
            g_yrfr = D("G_YRFR")
            ob_fcos, ob_fdel, ob_ftax = D("OB_FCOS"), D("OB_FDEL"), D("OB_FTAX")
            vnt_of = _oc_group((k for k in S("VNT").keys if inT(k[2])), (1,), (2,))                       # v => t
            cptyr_of = _oc_group((k for k in S("RTP_CPTYR").keys if inT(k[3])), (1, 2, 4), (3,))          # (r,v,p) => t
            ts_of = _oc_group(S("RPCS_VAR").keys, (1, 2, 3), (4,))                                        # (r,p,c) => ts
            sl_of = _oc_group(S("TS_ANN").keys, (1,), (2,))                                               # ts => sl
            ios = [k[1] for k in S("IO").keys]
            # SUM(%TPULSE%(f(Y_EOH))) for one (r,t,cur): the year pairs and their weights
            pulse_of = Dict{NTuple{3,String},Vector{Tuple{String,GNum}}}()
            periodyr_of = tpulse in (:periodyr, :alt) ? _oc_group((k for k in S("PERIODYR").keys if (k[2],) in Y_EOH), (1,), (2,)) : nothing
            tpulseyr_of = tpulse == :lin ? _oc_group((k for k in S("TPULSEYR").keys if (k[2],) in Y_EOH), (1,), (2,)) : nothing
            tpulse_p = tpulse == :lin ? D("TPULSE") : nothing
            obj_altv = tpulse == :alt ? D("OBJ_ALTV") : nothing
            obj_lint = tpulse == :varcost_lin ? D("OBJ_LINT") : nothing
            function pulse(r, t, cur)
                return get!(pulse_of, (r, t, cur)) do
                    w = Tuple{String,GNum}[]
                    if tpulse == :periodyr
                        for (y,) in get(periodyr_of, (t,), NO1)
                            push!(w, (y, _oc_g(obj_disc, (r, y, cur))))
                        end
                    elseif tpulse == :alt
                        for (y,) in get(periodyr_of, (t,), NO1)
                            push!(w, (y, _oc_g(obj_disc, (r, y, cur)) * _oc_g(obj_altv, (r, t))))
                        end
                    elseif tpulse == :lin
                        for (y,) in get(tpulseyr_of, (t,), NO1)
                            push!(w, (y, _oc_g(tpulse_p, (t, y)) * _oc_g(obj_disc, (r, y, cur))))
                        end
                    else
                        for (y,) in Y_EOH.keys
                            haskey(obj_lint, (r, t, y, cur)) && push!(w, (y, _oc_g(obj_lint, (r, t, y, cur))))
                        end
                    end
                    w
                end
            end
            # SUM(RPCS_VAR(R,P,C,TS), G_YRFR(R,TS) * SUM(TS_ANN(TS,SL),SUM(%TPULSE%(...))))
            function flowcost(r, t, p, c, cur)
                s = GZERO
                for (ts,) in get(ts_of, (r, p, c), NO1)
                    a = GZERO
                    for (sl,) in get(sl_of, (ts,), NO1)
                        b = GZERO
                        for (y, wgt) in pulse(r, t, cur)
                            b += wgt * (_oc_g(ob_fcos, (r, p, c, sl, cur, y)) + _oc_g(ob_fdel, (r, p, c, sl, cur, y)) + _oc_g(ob_ftax, (r, p, c, sl, cur, y)))
                        end
                        a += b
                    end
                    s += _oc_g(g_yrfr, (r, ts)) * a
                end
                return s
            end
            for (r, v, p) in RTP.keys
                (inV(v) && inT(v)) || continue
                x = GZERO
                for (c,) in get(capflo_of, (r, v, p), NO1), (cur,) in get(curs_of, (r,), NO1)
                    a = GZERO
                    for (t,) in get(vnt_of, (v,), NO1)
                        io2 = _oc_g(coef_icom, (r, v, t, p, c)) + _oc_g(coef_ocom, (r, v, t, p, c))
                        iszero(io2) && continue
                        a += io2 * flowcost(r, t, p, c, cur)
                    end
                    b = GZERO
                    for (t,) in get(cptyr_of, (r, v, p), NO1), io in ios
                        haskey(ncap_com, (r, v, p, c, io)) || continue
                        b += _oc_g(coef_cpt, (r, v, t, p)) * _oc_g(ncap_com, (r, v, p, c, io)) * (1 + _oc_g(coef_cio, (r, v, t, p, c, io))) *
                             flowcost(r, t, p, c, cur)
                    end
                    x += a + b
                end
                _oc_assign!(pastsum, (r, v, p), x)
            end
        else
            for k in RTP.keys
                inV(k[2]) && inT(k[2]) && delete!(pastsum, k)
            end
        end
    end
    trace === nothing || (trace["PASTSUM@L66"] = copy(pastsum))
    # ---- L79: OPTION CLEAR=PAR_OBJSAL,CLEAR=COEF_RTP;
    coef_rtp = Dict{NTuple{3,String},Float64}()
    # ---- L80-87: PAR_OBJSAL(RTP(R,T,P),CUR)$RDCUR(R,CUR) =
    #   SUM(OBJ_SUMS(R,T,P), OBJSCC(R,T,P,CUR)) * OBJ_DCEOH(R,CUR) * (1+SUM(NCAP_YES(RTP),VAR_SCAP.L(R,T,'0',P)/RTP_CAPVL(RTP)-1)$RVPRL(RTP)) +
    #   SUM(OBJ_SUMS3(R,T,P), SALV_DEC(R,T,P,CUR)) * OBJ_DCEOH(R,CUR) +
    #     SUM(OBJ_SUMIVS(R,T,P,K,Y)$SALV_INV(R,T,P,K),
    #         OBJ_DISC(R,Y,CUR) * OBJ_DLAGC(R,K,P,CUR) * SALV_INV(R,T,P,K));
    objscc, obj_dceoh, salv_dec = D("OBJSCC"), D("OBJ_DCEOH"), D("SALV_DEC")
    OBJ_SUMS3 = S("OBJ_SUMS3")
    rvprl = D("RVPRL")
    NCAP_YES = isempty(rvprl) ? nothing : S("NCAP_YES")
    rtp_capvl = isempty(rvprl) ? nothing : D("RTP_CAPVL")
    scap_l = isempty(rvprl) ? nothing : rpt_attr(st, "VAR_SCAP", "level").values
    zero_ = lab("0")
    # which entries the rule evaluates: the three terms of the right-hand side, as one (the head of this file)
    p_s = _oc_lazy(() -> _oc_part(OBJ_SUMS.keys, (1, 2, 3)))
    p_s3 = _oc_lazy(() -> _oc_part(OBJ_SUMS3.keys, (1, 2, 3)))
    p_ivs = _oc_lazy(() -> _oc_part(S("OBJ_SUMIVS").keys, (1, 2, 3)))
    p_scc = _oc_lazy(() -> _oc_part(objscc, (1, 2, 3, 4)))
    p_dec = _oc_lazy(() -> _oc_part(salv_dec, (1, 2, 3, 4)))
    p_dceoh = _oc_lazy(() -> _oc_part(obj_dceoh, (1, 4)))
    p_sinv = _oc_lazy(() -> _oc_part(salv_inv, (1, 2, 3)))
    p_dlagc = _oc_lazy(() -> _oc_part(ob_dlc, (1, 3, 4)))
    p_rvprl = _oc_lazy(() -> (q = _oc_always(_oc_has_eps(rvprl)); _ -> q))
    function evaluated82(e)
        t1 = _oc_times(_oc_times(_oc_over(p_s(e), p_scc(e)), p_dceoh(e)), p_rvprl(e))
        t2 = _oc_times(_oc_over(p_s3(e), p_dec(e)), p_dceoh(e))
        t3 = _oc_over(p_ivs(e), _oc_over(p_sinv(e), _oc_times(_oc_times(p_disc(e), p_dlagc(e)), p_sinv(e))))
        return all(_oc_plus(_oc_plus(t1, t2), t3).at)
    end
    for (r, t, p) in RTP.keys
        inT(t) || continue
        rtp = (r, t, p)
        in_s, in_s3 = rtp in OBJ_SUMS, rtp in OBJ_SUMS3
        ivs = get(sumivs_of, rtp, NO2)
        for (cur,) in get(curs_of, (r,), NO1)
            # the last factor of the first term, evaluated also when the entry is not in OBJ_SUMS
            f = GNum(1.0)
            if haskey(rvprl, rtp)
                e = GZERO
                if rtp in NCAP_YES
                    q = _oc_div_if(() -> evaluated82((r, t, p, cur)), _oc_g(scap_l, (r, t, zero_, p)), _oc_g(rtp_capvl, rtp),
                                   () -> "VAR_SCAP.L/RTP_CAPVL$(rtp) (rpt_objc.rpt L82)")
                    q === nothing && continue                    # left out by the rule: no record
                    e += q - 1
                end
                f = 1 + e
            end
            x = gif(_oc_g(objscc, (r, t, p, cur)), in_s) * _oc_g(obj_dceoh, (r, cur)) * f
            in_s3 && (x += _oc_g(salv_dec, (r, t, p, cur)) * _oc_g(obj_dceoh, (r, cur)))
            e = GZERO
            for (kk, y) in ivs
                haskey(salv_inv, (r, t, p, kk)) || continue
                e += _oc_g(obj_disc, (r, y, cur)) * dlagc(r, kk, p, cur) * _oc_g(salv_inv, (r, t, p, kk))
            end
            x += e
            _oc_assign!(par_objsal, (r, t, p, cur), x)
        end
    end
    # ---- L89: COEF_RTP(R,T,P) $= SUM(CUR$PAR_OBJCAP(R,T,P,CUR),ROUND(PAR_OBJCAP(R,T,P,CUR)-PAR_OBJSAL(R,T,P,CUR),7));
    curs = [k[1] for k in CUR.keys]
    for (r, t, p) in unique!([(k[1], k[2], k[3]) for k in keys(par_objcap)])
        inT(t) || continue
        x = GZERO
        for cur in curs
            haskey(par_objcap, (r, t, p, cur)) || continue
            x += _oc_round7(_oc_g(par_objcap, (r, t, p, cur)) - _oc_g(par_objsal, (r, t, p, cur)))
        end
        _oc_assign_if!(coef_rtp, (r, t, p), x)
    end
    # ---- L90: $IFI NOT '%BENCOST%'==YES $GOTO FINISH; L127-128: OPTION CLEAR=RVP,CLEAR=PASTSUM;
    empty!(pastsum)

    d0 = Dict{Tuple{},Float64}()
    iszero(cnt) || (d0[()] = cnt.eps ? 0.0 : cnt.v)
    rpt_put!(st, "CNT", GamsParam{0}("CNT", collect(keys(d0)), d0))
    _oc_put!(st, "MY_ARRAY", my_array)
    _oc_put!(st, "COEF_OBJINV", coef_objinv)
    _oc_put!(st, "PAR_OBJCAP", par_objcap)
    _oc_put!(st, "PAR_OBJSAL", par_objsal)
    _oc_put!(st, "COEF_RTP", coef_rtp)
    _oc_put!(st, "PASTSUM", pastsum)
    rpt_clear!(st, "RVP")
    return st
end

"""
    RPT_OBJC_STEP

The entry of `rpt_objc!` for `RPT_STEPS` (src/report/rpt_state.jl). Its place: after rpt_obj.rpt
L1-149 (M1.6 changes 6 and 7), which rpt_obj.rpt L151 follows, and before sol_flo.rpt's
successors in rptlite.rpt (cost_ann.rpt, changes 9 to 11). Not pushed there by this file: the
managing session lists the steps, in GAMS's order.

As defined it holds no compile-time fact: whoever registers the step gives `capjd`, `capwd`,
`tpulse`, `stages` and `sow` from the run's controls and the caller (the head of this file), and
leaves the step out for the callers that stop at rpt_obj.rpt L148.
"""
const RPT_OBJC_STEP = ("rpt_objc", "rpt_objc.rpt L1-89, L127-128",
                       (st; kw...) -> rpt_objc!(st; kw...))
