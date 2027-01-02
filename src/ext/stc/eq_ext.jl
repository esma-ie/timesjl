# M1.3 change 74e: the uncertain data that reach the equation files through a text macro, in a model with the
# stochastic SOW tags (STAGES or SPINES YES; `tm.tags.stochastic`).
#
# Two kinds of macro, with two different SOWs:
#
# 1. The GAMS macros of recurrin.stc L46-49 (v4.9.8), defined when S_NCAP_AFS or S_COM_FR is DEFINED:
#
#      COEF_AFMX(R,V,T,P,S,BD)  COEF_AF(R,V,T,P,S,BD)*(1+RTP_SAFS(R,T,P,S,SOW))                                  (L46)
#      RTCS_FR(R,T,C,S,TS)      RTCS_FRMX(R,T,C,S,TS)+SUM(SW_T2W(SOW,T,W,T0),RCS_SSFR(R,C,S,TS,W,T0))            (L48)
#      COM_FRMX(R,T,C,S)        COM_FR(R,T,C,S)*(1+S_COM_FR(R,T,C,S,'1',SOW))                                    (L49)
#
#    Their SOW is the name SOW itself: the SOW of the row, also where the file has set %SOW% to `,WW`
#    (eqcumflo.mod L16, L26; eqobjvar.mod L24). COEF_AFMX and COM_FRMX are read only where the file writes
#    %MX% after the name; elsewhere COEF_AF and COM_FR are the plain parameters. RTCS_FR has no such mark: with
#    S_COM_FR the macro takes the parameter's name, and every `RTCS_FR(...)` after it is the macro.
# 2. The setting %SHFF%S of setglobs.gms L353, `1+RTP_FFCS(R,V,P,CG,C%SOW%)`: RTP_FFCS has the SOW index of
#    stages.stc L215 (`%SWD%`), and the line passes its own %SOW%. So the SOW is that of the variable beside it:
#    the row's for `%SOW%`, the node's (`at` of `addterm!`, SW_TSW(SOW,T,WW)) where the file has set it to `,WW`.
#
# Each is a small view with the `gv` of a parameter, which looks up `tm.tags.sow` when it is read, not when it is
# fetched: the builders fetch their parameters once, before the loop over the SOWs, and some keep them in
# `tm.cache`. A read must therefore come after `set_sow!`.
#
# In a run without the tags every function here returns the plain parameter: a deterministic model, and a SENSIS
# run, whose forms (`SUM(SOW,1+...)`, L37; RTP_FFCS without an index, stages.stc L16) belong to change 76 with its
# solve loop. A SENSIS run is refused.

"The macro RTCS_FR of recurrin.stc L48, v4.9.8, for the SOW of the row (`tags.sow`): see `rtcs_fr_stc`."
struct RtcsFrStc
    tags::SowTags
    frmx::GamsParam{5}                                                  # RTCS_FRMX(R,T,C,S,TS)
    nodes::Dict{NTuple{2,String},Vector{NTuple{2,String}}}              # (SOW,T) => the (W,T0) of SW_T2W(SOW,T,W,T0)
    ssfr::GamsParam{6}                                                  # RCS_SSFR(R,C,S,TS,W,T0)
end

"""
The value of the macro RTCS_FR: its two summands, RTCS_FRMX(R,T,C,S,TS) and the SUM, not yet added up.

GAMS puts the text of the macro into the line. L48 has no brackets around it, so `(1+RTCS_FR(R,T,C,S,TS))` is
`(1+RTCS_FRMX(R,T,C,S,TS)+SUM(..))`, added from the left: the 1 and RTCS_FRMX first, the SUM after them.
`a + x` does the same. It is the only thing that can be done with this value: every reader of RTCS_FR in v4.9.8 writes
`1+` in front of it, and a use without one would need its own look at the text, so it is an error here.

The order is not a matter of the last digit alone. Where the share of a timeslice is 0 in one period of stage 2 by an
S_COM_FR of 0 and not in a later one, the sum is 0 or a residue of about 1E-16, a coefficient in GAMS's matrix, and
which of the two it is depends on the order. Where the share is 0 for want of a COM_FR (RTCS_FRMX is -1), the two
records of RCS_SSFR cancel (stages.stc L267, L270), and the sum is exactly 0 in both orders.

GAMS: recurrin.stc L48; stages.stc L267-271, v4.9.8.
"""
struct RtcsFrVal
    frmx::GNum
    sum::GNum
end

Base.:+(a::Union{Int,GNum}, x::RtcsFrVal) = (a + x.frmx) + x.sum

function gv(x::RtcsFrStc, (r, t, c, s, ts)::NTuple{5,String})
    # SUM(SW_T2W(SOW,T,W,T0),RCS_SSFR(R,C,S,TS,W,T0)): one node W, and T0 = T and, in stage 2, '0' (stages.stc L251):
    # two records at most, so their order is no matter
    d = GZERO
    for (w, t0) in get(x.nodes, (x.tags.sow, t), NTuple{2,String}[])
        d = d + gv(x.ssfr, (r, c, s, ts, w, t0))
    end
    return RtcsFrVal(gv(x.frmx, (r, t, c, s, ts)), d)
end

"""
    rtcs_fr_stc(tm) -> Union{GamsParam{5},RtcsFrStc}

What `RTCS_FR(R,T,C,S,TS)` means in an equation of a model with the stochastic tags. When S_COM_FR is
DEFINED, RTCS_FRMX is the parameter and RTCS_FR a macro (recurrin.stc L47-48):

    RTCS_FRMX(R,T,C,S,TS)+SUM(SW_T2W(SOW,T,W,T0),RCS_SSFR(R,C,S,TS,W,T0))

with SOW the row's own, in every reader. RCS_SSFR(..,W,'0') holds the change common to the later
periods and RCS_SSFR(..,W,T) what period T adds to it (stages.stc L251, L267-271). Without S_COM_FR it
is the parameter RTCS_FR. Which of the two is read from the symbol table (`rtcs_fr_target_stc`).
`1 + gv(.., k)` is `1+RTCS_FR(k)` in both cases, with GAMS's order of addition (`RtcsFrVal`).

`gparam(tm, "RTCS_FR")` (src/model/equations.jl) calls this function when the tags are stochastic, so that
every equation builder gets the macro, as every equation file of GAMS does. The preprocessing, stages.stc
and the reports do not read RTCS_FR through that method (docs/m13-plan.md, change 74e, has the list).

GAMS: recurrin.stc L42, L47-48; ppmain.mod L739; stages.stc L251, L271, v4.9.8.
"""
function rtcs_fr_stc(tm)
    d = tm.data
    rtcs_fr_target_stc(d) == "RTCS_FRMX" || return gparam(d, "RTCS_FR")
    return get!(tm.cache, "RTCS_FR_STC") do
        nodes = Dict{NTuple{2,String},Vector{NTuple{2,String}}}()
        for (sow, t, w, t0) in gset_opt(d, "SW_T2W", 4).keys
            push!(get!(() -> NTuple{2,String}[], nodes, (sow, t)), (w, t0))
        end
        RtcsFrStc(tm.tags, gparam(d, "RTCS_FRMX"), nodes, gparam_opt(d, "RCS_SSFR", 6))
    end::RtcsFrStc
end

# Without brackets around the macro, `COEF_CPT(..)*COEF_AFMX(..)` is (COEF_CPT*COEF_AF)*(1+RTP_SAFS) in GAMS, and here
# COEF_CPT*(COEF_AF*(1+RTP_SAFS)); so too COM_FRMX below. The two can differ in the last digit, never in being zero: a
# product is 0 or EPS by its factors alone. The factors themselves (1+RTP_SAFS, 1+S_COM_FR, 1+RTP_FFCS) are in
# brackets in the text and have two summands. No line divides by either macro outside brackets.

"`COEF_AFMX` of recurrin.stc L46, v4.9.8, for the SOW of the row: see `coef_afmx_stc`."
struct CoefAfmxStc
    tags::SowTags
    af::GamsParam{6}                                                    # COEF_AF(R,V,T,P,S,BD)
    safs::GamsParam{5}                                                  # RTP_SAFS(R,T,P,S,SOW)
end

gv(x::CoefAfmxStc, k::NTuple{6,String}) = gv(x.af, k) * (1 + gv(x.safs, (k[1], k[3], k[4], k[5], x.tags.sow)))

"""
    coef_afmx_stc(tm) -> Union{GamsParam{6},CoefAfmxStc}

`COEF_AF%MX%(R,V,T,P,S,BD)`: COEF_AF times 1+RTP_SAFS(R,T,P,S,SOW) under the stochastic tags (the factor
of the period T and the row's SOW, whatever the vintage V or K), the parameter COEF_AF otherwise. Without
S_NCAP_AFS RTP_SAFS has no record and the factor is 1, as L41 maps the macro to COEF_AF.

Read where GAMS writes %MX%: eqcapact.mod L36 and L44 for EQE_CAPACT and EQL_CAPACT (eqmain.mod L64-65;
L66 passes nothing, so EQG_CAPACT keeps COEF_AF), eqcaflac.vda L31-32 (equ_ext.vda L88-89) and
eqactups.vda L45 (equ_ext.vda L90). AFS (eqcapact.mod L20), EQ(l)_CAPVAC (eqcapvac.mod L27),
eqlducs.vda L103 (the 'UP' of EQ_SUDLOAD) and resloadc.vda read COEF_AF.

GAMS: recurrin.stc L41, L46; stages.stc L239-246, v4.9.8.
"""
coef_afmx_stc(tm) = tm.tags.stochastic ?
    CoefAfmxStc(tm.tags, gparam(tm.data, "COEF_AF"), gparam_opt(tm.data, "RTP_SAFS", 5)) : gparam(tm.data, "COEF_AF")

"`COM_FRMX` of recurrin.stc L49, v4.9.8, for the SOW of the row: see `com_frmx_stc`."
struct ComFrmxStc
    tags::SowTags
    fr::GamsParam{4}                                                    # COM_FR(R,T,C,S)
    sfr::GamsParam{6}                                                   # S_COM_FR(R,T,C,S,J,SOW), J = '1'
end

gv(x::ComFrmxStc, k::NTuple{4,String}) = gv(x.fr, k) * (1 + gv(x.sfr, (k..., "1", x.tags.sow)))

"""
    com_frmx_stc(tm) -> Union{GamsParam{4},ComFrmxStc}

`COM_FR%MX%(R,T,C,S)`: COM_FR times 1+S_COM_FR(R,T,C,S,'1',SOW) under the stochastic tags, S_COM_FR being the
change that stages.stc L265 leaves at stage '1'; the parameter COM_FR otherwise. Without S_COM_FR the factor
is 1, as L43 maps the macro to COM_FR.

Read where GAMS writes %MX%: eqcombal.mod L110, eqpeak.mod L82, eqobjels.mod L50 and bnd_elas.mod L24.

GAMS: recurrin.stc L43, L49; stages.stc L265, v4.9.8.
"""
com_frmx_stc(tm) = tm.tags.stochastic ?
    ComFrmxStc(tm.tags, gparam(tm.data, "COM_FR"), gparam_opt(tm.data, "S_COM_FR", 6)) : gparam(tm.data, "COM_FR")

"RTP_FFCS(R,V,P,CG,C,SOW), the shape factor of a stochastic run less 1: see `rtp_ffcs_stc`."
struct RtpFfcsStc
    tags::SowTags
    ffcs::GamsParam{6}
end

gv(x::RtpFfcsStc, k::NTuple{5,String}) = gv(x.ffcs, (k..., x.tags.sow))

"""
    rtp_ffcs_stc(tm) -> Union{GamsParam{5},RtpFfcsStc}

RTP_FFCS, which the files add to 1 through `%SHFF%S(R,V,P,CG,C%SOW%)` (setglobs.gms L353) under `\$IF DEFINED
RTP_FFCS`. stages.stc L215 declares it with the index %SWD%: a SOW under the stochastic tags. `gv` with the
five labels then reads the SOW of the row; `ffcs_at` reads that of a term with `at`. Without S_FLO_FUNC it is
not declared and the factor is 1.

GAMS: stages.stc L214-231; setglobs.gms L353, v4.9.8.
"""
rtp_ffcs_stc(tm) = tm.tags.stochastic ? RtpFfcsStc(tm.tags, gparam_opt(tm.data, "RTP_FFCS", 6)) : gparam_opt(tm.data, "RTP_FFCS", 5)

"""
    ffcs_at(ffcs, k, at) -> GNum

`RTP_FFCS(k %SOW%)` beside a variable that `addterm!` reads with the same `at`. `at === nothing`: %SOW% is the
row's SOW. `at` a period T: the file has set %SOW% to `,WW` inside `SUM(SW_TSW(SOW,T,WW), ...)` (eqcumflo.mod
L16, L26-31; eqobjvar.mod L24-25, L83), and the factor is that of the node WW, as the variable's index is. A SOW
has one node in a period (stages.stc L160-162, L168); with none the sum is empty and so is the variable's.
The plain parameter has no SOW.

GAMS: cal_red.red L18-21, cal_nored.red L17, eqobjvar.mod L83-85, v4.9.8.
"""
ffcs_at(ffcs::GamsParam{5}, k::NTuple{5,String}, at) = gv(ffcs, k)
function ffcs_at(x::RtpFfcsStc, k::NTuple{5,String}, at::Union{Nothing,AbstractString})
    at === nothing && return gv(x, k)
    w = get(x.tags.sw_tsw, (x.tags.sow, String(at)), String[])
    return isempty(w) ? GZERO : gv(x.ffcs, (k..., w[1]))
end

# --- eqdamage.mod under STAGES: the uncertain damage cost S_DAM_COST -------------------------------------------------
#
#     $IFI %STAGES%==YES OPTION SWW<=SW_TSW; LOOP(SOW,DAM_COST(R,T,C,CUR)$S_DAM_COST(R,T,C,CUR,'1',SOW) = DAM_COST(R,T,C,CUR)+EPS);  (L29)
#     RTDAM(RXX(R,T,C)%SWX%)$(%SWTX%YES+WWDAM(C)) = YES;                                                                        (L69)
#     $IFI %STAGES%==YES SUM(SWW(SOW,WW)$(SW_TSW(SOW,T,WW)$(NOT WWDAM(C))+SWW(WW,SOW)$WWDAM(C)), ... * OBJ_PVT(R,T,CUR) *        (L95)
#     $IFI NOT %STAGES%==YES DAM_COST(R,T,C,CUR)                                                                                (L106)
#     $IFI %STAGES%==YES   S_DAM_COST(R,T,C,CUR,'1',WW))                                                                        (L107)
#
# WWDAM is the one label DELTA-ATM (L17), the climate module's commodity. Its damage cost counts the nodes that map
# to themselves in SWW, without the period.

"WWDAM(C) (eqdamage.mod L17, v4.9.8): the commodity DELTA-ATM."
wwdam_stc(c::AbstractString) = uppercase(c) == "DELTA-ATM"

"""
    dam_cost_stc!(tm, cost) -> cost

eqdamage.mod L29 on the records `cost` of DAM_COST as L28 left them:

    OPTION SWW<=SW_TSW; LOOP(SOW,DAM_COST(R,T,C,CUR)\$S_DAM_COST(R,T,C,CUR,'1',SOW) = DAM_COST(R,T,C,CUR)+EPS);

SWW(SOW,WW) is written into the data: the pairs of SW_TSW(SOW,T,WW) over the periods. Where stage '1' of S_DAM_COST has a record (EPS too) for a member of SOW, DAM_COST gets one: EPS when it had
none, its own value otherwise. So the tests on DAM_COST (L30, L68, L79, L94) hold for an uncertain cost
alone. The assignment is over R, T (MILESTONYR), C (COM) and CUR, so a record of another year adds nothing. The
line stands under `\$IFI`: a SENSIS run has it too (`stages_on_stc`). Nothing in a deterministic run.

GAMS: eqdamage.mod L29, v4.9.8.
"""
function dam_cost_stc!(tm, cost::Dict{NTuple{4,String},Float64})
    stages_on_stc(tm) || return cost
    gput!(tm, "SWW", Set((a, w) for (a, _, w) in gset(tm, "SW_TSW").keys))
    regs, ts, coms, curs, sows = gset(tm, "REG"), gset(tm, "MILESTONYR"), gset(tm, "COM"), gset(tm, "CUR"), gset(tm, "SOW")
    for (r, t, c, cur, j, w) in keys(gvalues(tm, "S_DAM_COST", 6))
        (j == "1" && (w,) in sows && (r,) in regs && (t,) in ts && (c,) in coms && (cur,) in curs) || continue
        get!(cost, (r, t, c, cur), 0.0)                                 # 0+EPS = EPS; x+EPS = x
    end
    return cost
end

"""
    rtdam_stc(tm, rxx) -> Set{NTuple{4,String}}

RTDAM as eqdamage.mod L69 sets it from RXX(R,T,C):

    RTDAM(RXX(R,T,C)%SWX%)\$(%SWTX%YES+WWDAM(C)) = YES;

Under the stochastic tags `RTDAM(RXX(R,T,C),SOW)\$(SW_T(T,SOW)\$YES+WWDAM(C))`: the SOWs of the period, and every
SOW for a commodity of WWDAM. Otherwise, a SENSIS run included, `RTDAM(RXX(R,T,C),'1')` (setglobs.gms L365).

GAMS: eqdamage.mod L17, L69; stages.stc L15, v4.9.8.
"""
function rtdam_stc(tm, rxx)
    stages_stc(tm) == "YES" || return Set((k..., "1") for k in rxx)
    sw_t, sows = gset(tm, "SW_T"), [k[1] for k in gset(tm, "SOW").keys]
    return Set((r, t, c, w) for (r, t, c) in rxx for w in sows if (t, w) in sw_t || wwdam_stc(c))
end

"""
    dam_nodes_stc(tm, r, t, c, cur) -> Vector{Tuple{String,GNum}}

The nodes WW of eqdamage.mod L95 for the SOW of the EQ_OBJDAM row, each with its damage cost (L107):

    SUM(SWW(SOW,WW)\$(SW_TSW(SOW,T,WW)\$(NOT WWDAM(C))+SWW(WW,SOW)\$WWDAM(C)), ... * S_DAM_COST(R,T,C,CUR,'1',WW))

SWW(SOW,WW) is the projection of SW_TSW(SOW,T,WW) over the periods (L29, `OPTION SWW<=SW_TSW`; the `<=` keeps
the order of the two SOWs: run on GAMS 54.6.1). So the sum has the node of the period, or for WWDAM every
WW that SWW holds both ways. The damage variables beside it are `%VAR%_DAM(..%SWD%)`, those of WW.
The deterministic DAM_COST has no part in the sum: fillsow.stc copies it to S_DAM_COST (stages.stc L202).
Only under the stochastic tags.

GAMS: eqdamage.mod L29, L95, L107, v4.9.8.
"""
function dam_nodes_stc(tm, r, t, c, cur)
    sow, s = tm.tags.sow, gparam_opt(tm.data, "S_DAM_COST", 6)
    nodes = String[]
    if wwdam_stc(c)
        sww = get!(() -> Set((a, w) for ((a, _), ws) in tm.tags.sw_tsw for w in ws), tm.cache, "SWW")::Set{NTuple{2,String}}
        append!(nodes, w for w in tm.tags.sows if (sow, w) in sww && (w, sow) in sww)
    else
        append!(nodes, get(tm.tags.sw_tsw, (sow, t), nodes))
    end
    return Tuple{String,GNum}[(w, gv(s, (r, t, c, cur, "1", w))) for w in nodes]
end

"""
    addterm_ww_stc!(expr, coef, tm, name, key, ww) -> expr

`addterm!` for a term with the SOW index written out, `%VAR%_X(key,WW)`, with WW controlled by the line itself
and not by SW_TSW(SOW,T,WW) alone (eqdamage.mod L95-104). `ww` is `""` in a deterministic run: `VAR_X(key)`.
"""
addterm_ww_stc!(expr, coef::GNum, tm, name, key::Tuple, ww::String) = isempty(ww) ? addterm!(expr, coef, tm, name, key...) :
    addterm!(expr, coef, tm, vartag(tm, name), key..., ww; tagged=false)
