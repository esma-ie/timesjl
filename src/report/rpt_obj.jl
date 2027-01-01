# The objective by component: investment and fixed costs, and the lump-sum investments with
# DISCSHIFT (M1.6 change 6: docs/m16-plan.md, "The changes", row 6).
#
# GAMS: rpt_obj.rpt L1-127, v4.9.8. L128-149 (the variable costs, eqobjvar.rpt, and the last
# REG_WOBJ lines) are change 7 and L151 (rpt_objc.rpt) is change 8: they are not here.
#
# The five includes of rpt_obj.rpt, and its arguments (L7-9: %1 is S or empty; %2 is `SOW,`,
# `'1',` or empty; %3 is `,SOW` or empty; %4 is the prefix of the labels at L80 and L117; %5 = 0
# stops the file at L148):
# - rptlite.rpt L149: `$ BATINCLUDE rpt_obj.rpt '%1' "%3" "%SOW%" %SYSPREFIX%`. rpt_obj.rpt's %1
#   and %2 are rptlite.rpt's own %1 and %3; its %3 is the control variable %SOW%, which does not
#   depend on them; its %4 is %SYSPREFIX%.
# - rptmain.stc L85, inside the loop over SOW: `S SOW, ,SOW %SYSPREFIX%`.
# - rptmain.tm L38 (`'%1' "%3" '' '' 0`), rpt_ext.mlf L27 and solprep.msa L21
#   (`'' "" '' '%SYSPREFIX%' 0`): the MACRO paths. At rptmain.tm L38 %4 is empty while L27 still
#   reads %SYSPREFIX%, so the two are separate arguments here (`sysprefix`, `label_prefix`).
# What rptlite.rpt's own arguments are, by its callers:
# - rptmain.mod L26 calls it with `S WW, "'1',"`, and rptlite.rpt L10
#   (`$IF NOT %SOLVEDA%==1 $SHIFT SHIFT SHIFT`) drops the three when %SOLVEDA% is not 1 there.
#   rptmain.mod L17 sets it to 1 with `$SETLOCAL`, which an included file does not see. So when
#   the run file's own SOLVEDA is not 1 (the open references: YES), rpt_obj.rpt's %1, %2 and %3
#   are empty: CAP_NEW, REG_WOBJ and CST_PVP have no first index, %VAR%_OBJ has no SOW index, and
#   L78 and L115 display OBJVAL_1 and OBJVAL_2 (G98). The open references agree: `final/` holds
#   CAP_NEW and no SCAP_NEW, and the listing file has the two displays.
# - A run file with `$SET SOLVEDA 1`: no shift. %1 is S and %2 is `'1',`, while %3 (%SOW%) is
#   still empty in a run without stages: SCAP_NEW('1',...), SREG_WOBJ('1',...), SCST_PVP('1',...),
#   `%VAR%_OBJ.L(R,OBV,CUR)` with no SOW index, no display (rpt_dam.mod L11 expects the case).
# - rptmain.stc L123 (`S WW, "'1'," NO`, with %SOW% set empty at L120): %1 is S, %2 is `'1',`, %3
#   is empty. (rptmain.stc L24 and L115, `S WW,`, leave rptlite.rpt at its L134, before the include.)
# - solve.stc L56, L86 and L125 (`S WW, ALLSOW, NO`): each is inside a loop over ALLSOW (L35, L80,
#   L116), so %2 puts the member that loop is at first; %3 is empty.
# - rpt_ext.ecb L68-69 and solve.msa L167-168 (`$SET SOLVEDA 1`, then `rptlite.rpt '' '' '' NO`): no
#   shift; %1 and %2 are empty, %3 is %SOW%.
# rptmain.stc L85, which does not go through rptlite.rpt: %2 and %3 are both the SOW the loop is at.
#
# The set SOW (L18). `SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW))` reads the set SOW, a dynamic subset of
# ALLSOW (initsys.mod L109; W is its alias, L110; WW is an alias of ALLSOW, initmty.stc L22). Where
# no loop controls SOW the sum runs over the members the set has at that moment, not over every first
# label of SW_TSW; inside a loop over SOW it takes the member the loop is at. Each (SOW,T,WW) counts,
# so two members of SOW with the same WW add its OBJ_SIC twice. L17-18 are compiled for %STAGES% YES
# in any case (`$IFI`): that includes the `Yes` of a sensitivity run (maindrv.mod L34).
# The caller passes those members as `sow`, a collection of labels:
# - rptmain.stc L85: the one member its loop over SOW (L33) is at.
# - rptmain.stc L123: the members of SOW that are also in AUXSOW. L122 `SOW(W)=AUXSOW(W)` runs over
#   W, which is SOW itself, so it takes members out and adds none. AUXSOW is declared as /1/
#   (stages.stc L17); solve.stc L47, L73 and L99 change it (rptmain.stc L106 does too, but L107 then
#   jumps over L109-123). This is the other compile path of rptmain.stc (L20 `$GOTO DETERRED`): the
#   loop of L33 is not in it.
# - solve.stc L56 and L86: every WW with SW_TSW(WW,t,ALLSOW), t the year of MIYR_1 and ALLSOW the
#   member the loop is at (L49, L82: assignments over WW, which replace the whole set). This is not
#   `index2`, which is that ALLSOW alone.
# - solve.stc L125: the one ALLSOW the loop is at (L117 clears SOW and adds it).
# - rpt_ext.ecb L69 and solve.msa L168: no loop over SOW and no assignment to it in either file. Where
#   L17-18 are compiled there, the members that the statements before have left. The same for
#   rpt_ext.mlf L27 and solprep.msa L21. (rpt_ext.mlf L12, `SET SOW / 1 /`, assigns nothing at that
#   line: GAMS takes such data at compile time, as members the set starts with; run on GAMS 54.6.1.)
#   rptmain.tm L38 never has L17-18: rptmain.mod L29 includes that file only for MACRO YES, and with
#   stages maindrv.mod L65 includes stages.stc, whose L9 stops the compilation for MACRO YES.
# The three calls of solve.stc are compiled only when %STAGES% is not exactly YES (L54, L85, L124 jump
# over them), which in solve.stc is the `Yes` above: they need `stages=true`.
# `sow` is `nothing` only where L17-18 are not compiled (no stages).
#
# Here: `prefix` (%1), `index2` (the label %2 puts first, or nothing), `index3` (the SOW label %3
# puts last in %VAR%_OBJ.L, or nothing), `sow` (the members of the set SOW, above), `var` (%VAR%).
# Only the default call (the run file's SOLVEDA not 1, no stages) is checked against GAMS references.
# The other calls are on hand-made states at most; for L18 the expected PASTSUM values come from a
# small GAMS 54.6.1 program with L18 and the callers' assignments to SOW. `rpt_obj!` is not in
# `RPT_STEPS` yet, so no caller passes these arguments.
#
# The compile-time facts. Which text GAMS compiles depends on controls this file does not read
# from a run file: the caller gives each one as an argument of `rpt_obj!` (a run's
# controls are read as GAMS compiles them by `run_switches` and `maindrv_switches`, M1.5 change 18).
# - %DISCSHIFT% (L23, L35): 0 (eqobjinv.mod L19), 0.5 with MID_YEAR YES (maindrv.mod L71), or the
#   run's own value;
# - %STAGES% YES (L17-18);
# - %ETL% YES (L37);
# - whether VNRET is defined (L66): the macro of prepret.dsc L41, which the file reaches only
#   with early retirements on (`rcap_ctx` in src/ext/dsc/prepret.jl uses the same fact);
# - %CAPJD% and %CAPWD% (L51, L61, L91, L94, L102, L105): `OBJ_JD(R,CUR,K_EOH,JOT)*` and
#   `OBJ_WD(R,CUR,K_EOH,JOT,K)*` when coef_alt.lin was included (%CTST% not empty: OBJ ALT, LIN
#   or OBLONG YES, which OBJ MOD sets, initmty.mod L426-430; coef_alt.lin L91, L107), else empty (setglobs.gms L360); `objective_switches` in
#   src/model/eqobj.jl decides the same for the objective's equations;
# - %SYSPREFIX% (L27), and %4 (L80, L117), which is %SYSPREFIX% in every include but that of
#   rptmain.tm L38 (empty there).
# maindrv.mod L71 is a `$SET`, so MID_YEAR YES gives 0.5 whatever DISCSHIFT the run file set; the
# run's own value counts only without MID_YEAR YES. %ETL% is compared as written
# (`$IF '%ETL%'==YES`, L37, not `$IFI`): the caller passes `etl=true` only for exactly YES.
# OBJ_ICOST, OBJ_ITAX, OBJ_ISUB, OBJ_FOM, OBJ_FTX, OBJ_FSB, OBJ_DCOST and OBJ_DLAGC are the
# macros of coef_obj.mod L157-164 over OB_ICOST, OB_ITAX, OB_ISUB, OB_FOM, OB_FTX, OB_FSB, OB_DCC
# and OB_DLC, with the year moved last: OBJ_ICOST(r,y,p,cur) is OB_ICOST(r,p,cur,y) (%OBMAC% YES,
# as in src/model/eqobj.jl).
#
# What the state must hold already. rptlite.rpt L10-134 (M1.6 change 4) runs before this file.
# Four of its statements prepare what is read here: L18 (the EPS entries of RPT_OPT are removed,
# so that L13's `$RPT_OPT('CAP','9')`, read here as "has an entry", holds only for a value), L124
# (SALV_INV of the past investments), L128 (`SYSINV(SYSUC)$=SYSONE(SYSUC)`, read at L81) and L132
# (`OPTION CLEAR=COEF_RTP`; L29 assigns COEF_RTP only for processes of PRC_CAP). They are not
# repeated here. A call of rptlite.rpt with NO as its fourth argument jumps over L12-134 (L11 `$GOTO
# REPORT`), so what those lines leave comes from an earlier call without NO: rptmain.stc L115 for
# L123; solve.stc L14 for L56, L86 and L125; rpt_ext.msa L17 for solve.msa L168; for rpt_ext.ecb L69
# rptmain.mod L26, in a run without stages. Where L17-18 are compiled, the earlier call before the
# extensions (rptmain.mod L43) is another one: solve.stc L14 in a sensitivity run (rptmain.mod L18
# jumps to FINISH, past L26); rptmain.stc L24 or L115 with STAGES YES (rptmain.mod L22 jumps past
# L26). But rpt_ext.ecb L69 is not reached in those runs: ppm_ext.ecb L11 (`$IFI %STAGES%==YES $EXIT`,
# which takes the `Yes` of a sensitivity run too) leaves before L20 declares RTC_MS, and rpt_ext.ecb
# L8 is `$IF NOT DEFINED RTC_MS $EXIT`. rptmain.stc L85 includes this file directly, after its L24.
#
# Index names. T and TT are MILESTONYR, V is MODLYEAR, K is EACHYEAR, LL and YEAR are ALLYEAR,
# JOT and LIFE are AGE, JJ is J, C is COM, R is REG, P is PRC; Y, Y_EOH and K_EOH are sets of
# their own. An index narrower than the position's domain keeps out the other members, and is
# written as an explicit test below. `NCAP_YES(R,T(V),P)` (L36) controls T and V together: the
# vintage is a milestone year, and the right-hand side reads it as T.
#
# Zeros and EPS. A GAMS assignment with `=` whose right-hand side is 0 leaves no record; one whose
# right-hand side is EPS leaves an EPS record. The values are computed as `GNum`
# (src/model/gams_data.jl: GAMS's arithmetic with EPS, docs/discrepancies.md G6, G13, G14, G16,
# G21), so a result that GAMS keeps as EPS is kept here: an investment cost given as EPS gives the
# 'LUMPINV' record of CAP_NEW with EPS (seen in `final/` of the OTCGEN and OTNYC references). In the
# dictionaries below an entry of 0.0 is EPS, as in `GamsParam`; `$`-conditions hold for it (G3).
#
# Divisions. On a division by zero or by EPS GAMS 54.6.1 does not stop at once: it logs an
# execution error, stores UNDF and goes on, and the run ends with return code 3. TIMES.jl stops
# instead: the divisions of this file that no `$` guards stop here with an error that names the
# entry (`_ro_div`), and no UNDF is written.

"`a / b`; a division by zero, an execution error in GAMS (which stores UNDF and goes on), stops here; `what()` names the entry."
function _ro_div(a::GNum, b::GNum, what::Function)
    b.v == 0.0 && throw(ArgumentError("division by zero, an execution error in GAMS: " * what()))
    return a / b
end
_ro_div(a, b, what::Function) = _ro_div(GNum(a), GNum(b), what)

# An entry as a GAMS value: an exact zero when absent, EPS when present with 0.0.
function _ro_g(d::AbstractDict, k)
    v = get(d, k, nothing)
    v === nothing && return GZERO
    return v == 0.0 ? GEPS : GNum(v)
end

# The spelling the state has for a label the GAMS code writes ('INSTCAP', 'INVX', '1', ...): GAMS
# knows one spelling of each label and compares without regard to case.
function _ro_labels(st::ReportState)
    return _cached(st, "rpt_obj:labels:" * string(length(st.uels))) do
        d = Dict{String,String}()
        for u in st.uels
            get!(d, label_key(u), u)
        end
        d
    end
end

_ro_dict(st::ReportState, name::AbstractString) = rpt_param(st, name).values

function _ro_scalar(st::ReportState, name::AbstractString)
    return _ro_g(_ro_dict(st, name), ())
end

# A scalar: a plain 0 is no record; EPS (or `eps`) keeps a zero as EPS.
function _ro_put_scalar!(st::ReportState, name::AbstractString, x::Number; eps::Bool=false)
    d = Dict{Tuple{},Float64}()
    g = GNum(x)
    (!iszero(g) || eps) && (d[()] = g.v)
    return rpt_put!(st, name, GamsParam{0}(String(name), collect(keys(d)), d))
end

# A parameter as the assignments left it: an entry of 0.0 is EPS (the head of this file).
function _ro_put!(st::ReportState, name::AbstractString, d::Dict{NTuple{N,String},Float64}) where {N}
    return rpt_put!(st, name, GamsParam{N}(String(name), collect(keys(d)), d))
end

_ro_put_set!(st::ReportState, name::AbstractString, s::Set{NTuple{N,String}}) where {N} =
    rpt_put!(st, name, GamsSet{N}(String(name), collect(s), s))

# `d[k] = x` as a GAMS `=`: an exact 0 removes the entry; EPS is kept, as 0.0.
function _ro_assign!(d::Dict, k, x::Number)
    g = GNum(x)
    iszero(g) ? delete!(d, k) : (d[k] = g.v)
    return g
end

# members of a set grouped by some of their positions
function _ro_group(keys, by::NTuple{M,Int}, rest::NTuple{L,Int}) where {M,L}
    g = Dict{NTuple{M,String},Vector{NTuple{L,String}}}()
    for k in keys
        push!(get!(() -> NTuple{L,String}[], g, ntuple(i -> k[by[i]], Val(M))), ntuple(i -> k[rest[i]], Val(L)))
    end
    return g
end

"""
    rpt_obj_tpulse(; obj, varcost) -> Symbol

The text rpt_obj.rpt L121-125 sets in %TPULSE% for eqobjvar.rpt (included at L128, M1.6
change 7); the last line that applies wins:

- `:periodyr` (L121): `PERIODYR(T,Y_EOH),OBJ_DISC(R,Y_EOH,CUR)*`;
- `:alt` (L123, %OBJ% is ALT in any case): the same with `OBJ_ALTV(R,T)*` after it;
- `:lin` (L124, %OBJ% is LIN): `TPULSEYR(T,Y_EOH),TPULSE(T,Y_EOH)*OBJ_DISC(R,Y_EOH,CUR)*`;
- `:varcost_lin` (L125, %VARCOST% is LIN): %TMP% of L122,
  `Y_EOH\$OBJ_LINT(R,T,Y_EOH,CUR),OBJ_LINT(R,T,Y_EOH,CUR)*`.

`obj` and `varcost` are %OBJ% and %VARCOST% as rpt_obj.rpt reads them; the caller gives them
(the head of this file). These lines only set compile-time text: nothing in the state changes.

GAMS: rpt_obj.rpt L121-125, v4.9.8.
"""
function rpt_obj_tpulse(; obj::AbstractString, varcost::AbstractString)
    r = :periodyr                                   # L121
    uppercase(obj) == "ALT" && (r = :alt)           # L123: $IFI %OBJ%==ALT
    uppercase(obj) == "LIN" && (r = :lin)           # L124: $IFI %OBJ%==LIN
    uppercase(varcost) == "LIN" && (r = :varcost_lin)   # L125: $IFI %VARCOST%==LIN
    return r
end

"""
    rpt_obj!(st::ReportState; discshift, stages, etl, vnret, capjd, capwd, sysprefix="",
             label_prefix=sysprefix, prefix="", index2=nothing, index3=nothing, sow=nothing,
             var="VAR", display=nothing) -> st

The objective function reporter up to the variable costs: rpt_obj.rpt L11-127 on the state `st`
(a state after rptlite.rpt L10-134; the head of this file).

The arguments are the compile-time facts of the run (the head of this file): `discshift`
(%DISCSHIFT%), `stages` (%STAGES% is YES in any case, L17-18), `etl` (%ETL% is YES, L37), `vnret`
(VNRET is defined, L66), `capjd` and `capwd` (%CAPJD% and %CAPWD% are the OBJ_JD and OBJ_WD
factors), `sysprefix` (%SYSPREFIX%, L27), and the include's arguments: `prefix` (%1: "" or "S"),
`index2` (the label %2 puts first in CAP_NEW, REG_WOBJ and CST_PVP: a SOW or '1'; `nothing` for
an empty %2), `index3` (the SOW label %3 puts last in %VAR%_OBJ.L; `nothing` for an empty %3),
`label_prefix` (%4, L80 and L117) and `var` (%VAR%). %2 and %3 are independent: the head of this
file lists the callers. `sow` holds the members of the set SOW as the caller has them when it
includes this file, for L18: a vector or set of labels, one label for a loop over SOW, none for an
empty set (the head of this file gives the rule for each caller). It is needed with `stages`;
`nothing` is only for a run without stages, where L17-18 are not compiled and `sow` is not read.
`display`, a vector, receives what L78 and L115 display when %1 is not S: `(line, OBJVAL_1,
OBJVAL_2)`.

What each line does:

- L11: NCAP_YES, RTP_OBJ, RTP_NPV and RTP_CAPVL are cleared.
- L12: RTP_CAPVL(RTP) = VAR_NCAP.L + NCAP_PASTI.
- L13-14: Z = MAX(0, (RPT_OPT('NCAP','9') if RPT_OPT('CAP','9')) / 8); NCAP_YES holds each RTP
  whose RTP_CAPVL is not 0 and is above Z, or above 0 where NCAP_PASTI has an entry.
- L15: MY_F = ROUND(RPT_OPT('OBJ','1')).
- L16-18: %SIC% is empty; with `stages` it is `*(1+PASTSUM(R,V,P))`, PASTSUM(NCAP_YES(R,T,P)) is
  the sum of OBJ_SIC(R,T,P,WW) over SW_TSW(SOW,T,WW) for the members of SOW (`sow`), and MY_F
  becomes EPS if it was not 0.
- L21-23: the hurdle-rate share COEF_CRF of each (r,v,p,cur) of OBJ_ICUR in NCAP_YES with
  NCAP_DRATE above 0; other entries of COEF_CRF stay.
- L27-32: F = RPT_OPT('NCAP','7') > 0. COEF_RTP of each milestone RTP of PRC_CAP: the new
  capacity if in NCAP_YES, plus, with F, the past investments of the period's years in Y_EOH,
  each divided by COEF_RPTI unless its year is a milestone year. CAP_NEW(...,'INSTCAP') takes it
  over RVPT (L31), and COEF_RPTI times it at (r,t,p,t) for an RTP not in OBJ_2A (L32).
- L33: UNCD1 is the first two elements of J.
- L35-41: Z = %DISCSHIFT%. RTP_OBJ(j,r,t,p,cur) for j in UNCD1 and the milestone vintages of
  OBJ_ICUR in NCAP_YES: the lump-sum investment (j the second element) or its taxes less
  subsidies (j the first), undiscounted but for the shift of L41.
- L42: SYSPLIT(SYSUC) = 1 - the number of SYSUCMAP entries of the label.
- L43-44: for each j of UNCD1 in turn, CAP_NEW(r,t,p,tt,sysuc) for the labels SUCMAP gives j,
  where CAP_NEW(r,t,p,tt,'INSTCAP') is set; then, if MY_F is 0, COEF_CRF is cleared. The IF is
  inside the loop: with MY_F 0 only the first j (the taxes and subsidies) sees the hurdle shares.
- L45: COEF_RTP and RTP_OBJ are cleared.
- L50-64: RTP_OBJ('1',...) is the discounted investment cost less salvage, with decommissioning
  and the surveillance costs; RTP_OBJ('2',...) the taxes less subsidies.
- L66-72, only with `vnret`: VAR_SCAP.L(R,T,'0',P) (L67), PAR_OBJCAP (L68), the two corrections
  of RTP_OBJ (L69, then L70, which reads the RTP_OBJ('1') of L69), RTP_ISHPR for the RTP of
  PRC_RCAP (L71), and the factor %TMP% of L72 used at L95 and L106.
- L75-77: REG_WOBJ(r,'INVX',cur), OBJVAL_1 and OBJVAL_2 (L78 displays them).
- L80-81: with MY_F not 0, SYSINV gains '%4INV+'; with MY_F above 0, CST_PVP(SYSINV,r,p).
- L87: PASTSUM = RTP_CAPVL / OBJ_DIVIV for the NCAP_YES entries that have an OBJ_DIVIV.
- L89-110: RTP_NPV('1',...) the discounted fixed costs, RTP_NPV('2',...) their taxes less
  subsidies, with the shaped branch for RTP_ISHPR.
- L112-114: REG_WOBJ(r,'FIXX',cur), OBJVAL_1 and OBJVAL_2 (L115 displays them).
- L117-118: with MY_F above 0, CST_PVP('%4FIX',r,p); PASTSUM and TRACKP are cleared.
- L127: UNCD1 is cleared; '1' is a member if MY_F + ACL is not 0.

EPS in MY_F (only with `stages`, L18): taken as true at L44 (`IF(NOT MY_F` does not run) and
L80 (`IF(MY_F` runs), as not above 0 at L81 and L117, and as a member at L127 (`UNCD1('1') =
MY_F+ACL` with ACL 0). ROUND at L15 rounds a tie away from zero and gives 0 for EPS. All
confirmed on GAMS 54.6.1 (G117).

GAMS: rpt_obj.rpt L11-127, v4.9.8.
"""
function rpt_obj!(st::ReportState; discshift::Real, stages::Bool, etl::Bool, vnret::Bool, capjd::Bool, capwd::Bool,
                  sysprefix::AbstractString="", label_prefix::AbstractString=sysprefix, prefix::AbstractString="",
                  index2::Union{Nothing,AbstractString}=nothing, index3::Union{Nothing,AbstractString}=nothing,
                  sow::Union{Nothing,AbstractVector{<:AbstractString},AbstractSet{<:AbstractString}}=nothing,
                  var::AbstractString="VAR", display::Union{Nothing,AbstractVector}=nothing)
    labels = _ro_labels(st)
    lab(s) = get(labels, label_key(s), String(s))
    D(name) = _ro_dict(st, name)
    S(name) = rpt_set(st, name)
    sw = index2 === nothing ? () : (String(index2),)             # %2: the first index of CAP_NEW, REG_WOBJ, CST_PVP
    sw3 = index3 === nothing ? () : (String(index3),)            # %3: the last index of %VAR%_OBJ.L
    shift = Float64(discshift)

    RTP, T, V, K = S("RTP"), S("T"), S("V"), S("K")
    Y, Y_EOH, K_EOH = S("Y"), S("Y_EOH"), S("K_EOH")
    J = S("J")
    RDCUR, OBJ_ICUR, OBJ_FCUR = S("RDCUR"), S("OBJ_ICUR"), S("OBJ_FCUR")
    PRC_CAP = S("PRC_CAP")
    inT(y) = (y,) in T
    inV(y) = (y,) in V
    inK(y) = (y,) in K
    j1, j2 = lab("1"), lab("2")
    rpt_opt = D("RPT_OPT")
    opt(a, b) = _ro_g(rpt_opt, (lab(a), lab(b)))
    ncap_l = rpt_level(st, "VAR_NCAP").values
    ncap_pasti = D("NCAP_PASTI")
    coef_rpti = D("COEF_RPTI")
    cor_salvi, obj_divi, g_drate = D("COR_SALVI"), D("OBJ_DIVI"), D("G_DRATE")
    obj_disc, salv_inv, obj_pasti = D("OBJ_DISC"), D("SALV_INV"), D("OBJ_PASTI")
    ob_icost, ob_itax, ob_isub = D("OB_ICOST"), D("OB_ITAX"), D("OB_ISUB")
    icost(r, k, p, cur) = _ro_g(ob_icost, (r, p, cur, k))      # the macro OBJ_ICOST(r,y,p,m) (coef_obj.mod L157)
    itaxsub(r, k, p, cur) = _ro_g(ob_itax, (r, p, cur, k)) - _ro_g(ob_isub, (r, p, cur, k))   # L159, L158
    obj_jd = capjd ? D("OBJ_JD") : Dict{NTuple{4,String},Float64}()
    jd(r, cur, k_eoh, jot) = capjd ? _ro_g(obj_jd, (r, cur, k_eoh, jot)) : 1.0       # %CAPJD%
    obj_wd = capwd ? D("OBJ_WD") : Dict{NTuple{5,String},Float64}()
    wd(r, cur, k_eoh, jot, k) = capwd ? _ro_g(obj_wd, (r, cur, k_eoh, jot, k)) : 1.0 # %CAPWD%

    # ---- L11: OPTION CLEAR=NCAP_YES,CLEAR=RTP_OBJ,CLEAR=RTP_NPV,CLEAR=RTP_CAPVL;
    ncap_yes = Set{NTuple{3,String}}()
    rtp_obj = Dict{NTuple{5,String},Float64}()
    rtp_npv = Dict{NTuple{5,String},Float64}()
    rtp_capvl = Dict{NTuple{3,String},Float64}()
    # ---- L12: RTP_CAPVL(RTP)=VAR_NCAP.L(RTP)+NCAP_PASTI(RTP);
    for rtp in RTP
        _ro_assign!(rtp_capvl, rtp, _ro_g(ncap_l, rtp) + _ro_g(ncap_pasti, rtp))
    end
    # ---- L13: Z=MAX(0,RPT_OPT('NCAP','9')$RPT_OPT('CAP','9')/8);
    z = gmax(GZERO, gif(opt("NCAP", "9"), haskey(rpt_opt, (lab("CAP"), lab("9")))) / 8)
    # ---- L14: NCAP_YES(RTP)$(RTP_CAPVL(RTP)>Z-Z$NCAP_PASTI(RTP)) $= RTP_CAPVL(RTP);
    for (rtp, x) in rtp_capvl
        x > (z - gif(z, haskey(ncap_pasti, rtp))).v && push!(ncap_yes, rtp)
    end
    # ---- L15: MY_F=ROUND(RPT_OPT('OBJ','1'));
    my_f = round(opt("OBJ", "1").v, RoundNearestTiesAway)
    my_f_eps = false
    # ---- L16-18: $SETLOCAL SIC '' SET TMP ''; with %STAGES% YES: SIC "*(1+PASTSUM(R,V,P))",
    #      PASTSUM(NCAP_YES(R,T,P)) = SUM(SW_TSW(SOW,T,WW),OBJ_SIC(R,T,P,WW)); MY_F=EPS$MY_F;
    pastsum = copy(D("PASTSUM"))
    if stages
        obj_sic = D("OBJ_SIC")
        in_sow = Set{String}(sow::Union{AbstractVector,AbstractSet})     # the members of SOW; `nothing` is an error here
        ww_of = Dict{String,Vector{String}}()
        for (s, t, ww) in S("SW_TSW")
            s in in_sow && push!(get!(() -> String[], ww_of, t), ww)
        end
        for (r, t, p) in ncap_yes
            inT(t) || continue
            _ro_assign!(pastsum, (r, t, p), sum((_ro_g(obj_sic, (r, t, p, ww)) for ww in get(ww_of, t, String[])); init=GZERO))
        end
        my_f_eps = my_f != 0.0
        my_f = 0.0
    end
    sic(r, v, p) = stages ? 1.0 + _ro_g(pastsum, (r, v, p)) : GNum(1.0)     # %SIC%
    my_f_true = my_f != 0.0 || my_f_eps                                  # IF(MY_F ...): EPS is true (G117)

    # ---- L21-23: hurdle rates
    #   COEF_CRF(OBJ_ICUR(NCAP_YES(R,V,P),CUR))$(NCAP_DRATE(R,V,P)>0) = MAX(0,1-
    #    ((1-(1+NCAP_DRATE(R,V,P))**(-NCAP_ELIFE(R,V,P))) / (1-(1+OBJ_RFR(R,V,CUR))**(-NCAP_ELIFE(R,V,P)))) /
    #    (NCAP_DRATE(R,V,P)/OBJ_RFR(R,V,CUR)*((1+NCAP_DRATE(R,V,P))/(1+OBJ_RFR(R,V,CUR)))**MIN(%DISCSHIFT%-1,-0.5$NCAP_ILED(R,V,P))));
    coef_crf = copy(D("COEF_CRF"))
    ncap_drate, ncap_elife, obj_rfr, ncap_iled = D("NCAP_DRATE"), D("NCAP_ELIFE"), D("OBJ_RFR"), D("NCAP_ILED")
    for k in OBJ_ICUR
        (r, v, p, cur) = k
        ((r, v, p) in ncap_yes && inV(v)) || continue
        dr = _ro_g(ncap_drate, (r, v, p))
        dr.v > 0 || continue
        el = _ro_g(ncap_elife, (r, v, p))
        rfr = _ro_g(obj_rfr, (r, v, cur))
        what() = "COEF_CRF$(k) (rpt_obj.rpt L21-23)"
        a = _ro_div(1 - gpow(1 + dr, -el), 1 - gpow(1 + rfr, -el), what)
        b = _ro_div(dr, rfr, what) * gpow(_ro_div(1 + dr, 1 + rfr, what), gmin(GNum(shift - 1), gif(-0.5, haskey(ncap_iled, (r, v, p)))))
        _ro_assign!(coef_crf, k, gmax(GZERO, 1 - _ro_div(a, b, what)))
    end

    # ---- L27-32: lump-sum investment costs; $SET P1 "'%SYSPREFIX%INSTCAP'"
    instcap = lab(sysprefix * "INSTCAP")
    # L28: F = RPT_OPT('NCAP','7')>0;
    f = opt("NCAP", "7").v > 0 ? 1.0 : 0.0
    # L29-30: COEF_RTP(RTP(R,T,P))$PRC_CAP(R,P) = VAR_NCAP.L(RTP)$NCAP_YES(RTP) +
    #   SUM(PERIODYR(T,Y_EOH)$NCAP_PASTI(R,Y_EOH,P),NCAP_PASTI(R,Y_EOH,P)*POWER(COEF_RPTI(RTP),1$T(Y_EOH)-1))$F;
    coef_rtp = copy(D("COEF_RTP"))
    years_of = f != 0.0 ? _ro_group((k for k in S("PERIODYR") if (k[2],) in Y_EOH), (1,), (2,)) : Dict{NTuple{1,String},Vector{NTuple{1,String}}}()
    for rtp in RTP
        (r, t, p) = rtp
        (inT(t) && (r, p) in PRC_CAP) || continue
        x = gif(_ro_g(ncap_l, rtp), rtp in ncap_yes)
        if f != 0.0
            for (y,) in get(years_of, (t,), NTuple{1,String}[])
                haskey(ncap_pasti, (r, y, p)) || continue
                pi = _ro_g(ncap_pasti, (r, y, p))
                x += inT(y) ? pi : pi * _ro_div(1.0, _ro_g(coef_rpti, rtp), () -> "POWER(COEF_RPTI$(rtp),-1) (rpt_obj.rpt L30)")
            end
        end
        _ro_assign!(coef_rtp, rtp, x)
    end
    cap_new = copy(D(prefix * "CAP_NEW"))
    N5 = length(sw) + 5
    capkey(r, t, p, tt, u) = (sw..., r, t, p, tt, u)::NTuple{N5,String}
    # L31: %1CAP_NEW(%2RVPT(R,T,P,TT),%P1%) $= COEF_RTP(R,T,P);
    for (r, t, p, tt) in S("RVPT")
        (inT(t) && inT(tt)) || continue
        haskey(coef_rtp, (r, t, p)) && (cap_new[capkey(r, t, p, tt, instcap)] = coef_rtp[(r, t, p)])   # `$=`: a value or EPS
    end
    # L32: %1CAP_NEW(%2RTP(R,T,P),T,%P1%)$((NOT OBJ_2A(RTP))$COEF_RTP(RTP)) = COEF_RPTI(RTP)*COEF_RTP(RTP);
    OBJ_2A = S("OBJ_2A")
    for rtp in RTP
        (r, t, p) = rtp
        (inT(t) && !(rtp in OBJ_2A) && haskey(coef_rtp, rtp)) || continue
        _ro_assign!(cap_new, capkey(r, t, p, t, instcap), _ro_g(coef_rpti, rtp) * _ro_g(coef_rtp, rtp))
    end
    # ---- L33: OPTION CLEAR=UNCD1; UNCD1(J)$(ORD(J)<3)=YES;
    uncd1 = String[k[1] for k in J.keys[1:min(2, length(J.keys))]]
    ordj = Dict(j => i for (i, j) in enumerate(uncd1))
    # ---- L35: Z = %DISCSHIFT%;
    z = shift
    # ---- L36-41: lumpinv adjusted for DISCSHIFT
    #   RTP_OBJ(JJ(UNCD1(J)),OBJ_ICUR(NCAP_YES(R,T(V),P),CUR)) =
    # $IF '%ETL%'==YES (VAR_IC.L(R,T,P)*COR_SALVI(R,T,P,CUR))$SEG(R,P) +
    #     SUM((OBJ_SUMII(R,T,P,LIFE,K_EOH,JOT),INVSPRED(K_EOH,JOT,Y,K)),
    #         (OBJ_ICOST(R,K,P,CUR)%SIC%$(ORD(J)=2)+(OBJ_ITAX(R,K,P,CUR)-OBJ_ISUB(R,K,P,CUR))$(ORD(J)=1))) *
    #     COEF_RTP(R,T,P) * COR_SALVI(R,T,P,CUR) / OBJ_DIVI(R,T,P) /
    #     (1+G_DRATE(R,T,CUR))**(Z+(MAX(0,-LOG(OBJ_DIVI(R,T,P))/LOG(1+G_DRATE(R,T,CUR))-COEF_ILED(R,T,P))-Z)$COEF_ILED(R,T,P));
    sumii_of = _ro_group((k for k in S("OBJ_SUMII") if (k[5],) in K_EOH), (1, 2, 3), (4, 5, 6))   # (r,v,p) => (age, k_eoh, jot)
    invspred_of = _ro_group((k for k in S("INVSPRED") if inK(k[4])), (1, 2), (3, 4))              # (k_eoh, jot) => (year, k)
    NO3, NO2 = NTuple{3,String}[], NTuple{2,String}[]
    coef_iled = D("COEF_ILED")
    var_ic = etl ? rpt_level(st, "VAR_IC").values : Dict{NTuple{3,String},Float64}()
    SEG = etl ? S("SEG") : nothing
    for j in uncd1, k in OBJ_ICUR
        (r, t, p, cur) = k
        ((r, t, p) in ncap_yes && inT(t) && inV(t)) || continue
        s = GZERO
        for (_, k_eoh, jot) in get(sumii_of, (r, t, p), NO3), (y, kk) in get(invspred_of, (k_eoh, jot), NO2)
            (y,) in Y || continue
            s += gif(icost(r, kk, p, cur) * sic(r, t, p), ordj[j] == 2) + gif(itaxsub(r, kk, p, cur), ordj[j] == 1)
        end
        divi = _ro_g(obj_divi, (r, t, p))
        g = 1 + _ro_g(g_drate, (r, t, cur))
        what() = "RTP_OBJ$((j, k...)) (rpt_obj.rpt L36-41)"
        e = GNum(z)
        if haskey(coef_iled, (r, t, p))
            (divi.v > 0 && g.v > 0) || throw(ArgumentError("LOG of a value that is not above 0, which GAMS stops on: " * what()))
            e = z + (gmax(GZERO, _ro_div(-log(divi.v), log(g.v), what) - _ro_g(coef_iled, (r, t, p))) - z)
        end
        x = _ro_div(_ro_div(s * _ro_g(coef_rtp, (r, t, p)) * _ro_g(cor_salvi, k), divi, what), gpow(g, e), what)
        etl && (r, p) in SEG && (x = _ro_g(var_ic, (r, t, p)) * _ro_g(cor_salvi, k) + x)
        _ro_assign!(rtp_obj, (j, r, t, p, cur), x)
    end
    # ---- L42: SYSPLIT(SYSUC)=1-SUM(SYSUCMAP(SYSUC,ITEM),1);
    nmap = Dict{String,Int}()
    for (u, _) in S("SYSUCMAP")
        nmap[u] = get(nmap, u, 0) + 1
    end
    sysplit = Dict{NTuple{1,String},Float64}()
    for (u,) in S("SYSUC")
        x = 1.0 - get(nmap, u, 0)
        x != 0.0 && (sysplit[(u,)] = x)
    end
    # ---- L43-44: LOOP(UNCD1(J),%1CAP_NEW(%2R,T,P,TT,SYSUC)$(%1CAP_NEW(%2R,T,P,TT,%P1%)$SUCMAP(J,SYSUC))=
    #        SUM(RDCUR(R,CUR),RTP_OBJ(J,R,T,P,CUR)*ABS(SYSPLIT(SYSUC)-COEF_CRF(R,T,P,CUR)))
    #        IF(NOT MY_F,OPTION CLEAR=COEF_CRF));
    cur_of = _ro_group(RDCUR.keys, (1,), (2,))
    sucmap_of = _ro_group(S("SUCMAP").keys, (1,), (2,))
    n0 = length(sw)
    for j in uncd1
        inst = [k for k in keys(cap_new) if k[n0+5] == instcap && inT(k[n0+2]) && inT(k[n0+4]) &&
                (index2 === nothing || k[1] == index2)]
        for k in inst, (u,) in get(sucmap_of, (j,), NTuple{1,String}[])
            r, t, p, tt = k[n0+1], k[n0+2], k[n0+3], k[n0+4]
            x = GZERO
            for (cur,) in get(cur_of, (r,), NTuple{1,String}[])
                x += _ro_g(rtp_obj, (j, r, t, p, cur)) * abs(_ro_g(sysplit, (u,)) - _ro_g(coef_crf, (r, t, p, cur)))
            end
            _ro_assign!(cap_new, capkey(r, t, p, tt, u), x)
        end
        my_f_true || empty!(coef_crf)
    end
    # ---- L45: OPTION CLEAR=COEF_RTP,CLEAR=RTP_OBJ;
    empty!(coef_rtp)
    empty!(rtp_obj)

    # ---- L50-57: check objective INV
    #   RTP_OBJ('1',OBJ_ICUR(NCAP_YES(R,V,P),CUR)) =
    #     SUM(OBJ_SUMII(R,V,P,AGE,K_EOH,JOT), %CAPJD%
    #       SUM(INVSPRED(K_EOH,JOT,YEAR,K), OBJ_DISC(R,K,CUR) * (1-SALV_INV(R,V,P,YEAR)) * OBJ_ICOST(R,K,P,CUR)) *
    #       (VAR_NCAP.L(R,V,P)$T(V) + OBJ_PASTI(R,V,P,CUR))%SIC% * COR_SALVI(R,V,P,CUR) / OBJ_DIVI(R,V,P)) +
    #      SUM(OBJ_SUMIII(R,V,P,LL,K,Y), OBJ_DISC(R,Y,CUR) * (1-SALV_INV(R,V,P,LL)) *
    #        (VAR_NCAP.L(R,V,P)$T(V) + OBJ_PASTI(R,V,P,CUR)) / OBJ_DIVIII(R,V,P) *
    #        (COR_SALVD(R,V,P,CUR)*OBJ_DCOST(R,K,P,CUR)-SUM(C$NCAP_OCOM(R,V,P,C),NCAP_OCOM(R,V,P,C)*NCAP_VALU(R,K,P,C,CUR))$(NOT Y_EOH(Y)))) -
    #      SUM(OBJ_SUMIVS(R,V,P,K,Y),OBJ_DISC(R,Y,CUR)*SALV_INV(R,V,P,K)*OBJ_DLAGC(R,K,P,CUR)*RTP_CAPVL(R,V,P));
    # ---- L60-64: discounted taxes & subsidies
    #   RTP_OBJ('2',OBJ_ICUR(NCAP_YES(R,V,P),CUR)) =
    #     SUM(OBJ_SUMII(R,V,P,AGE,K_EOH,JOT), %CAPJD%
    #       SUM(INVSPRED(K_EOH,JOT,YEAR,K), OBJ_DISC(R,K,CUR) * (1-SALV_INV(R,V,P,YEAR)) *
    #         (OBJ_ITAX(R,K,P,CUR) - OBJ_ISUB(R,K,P,CUR))) *
    #       (VAR_NCAP.L(R,V,P)$T(V) + OBJ_PASTI(R,V,P,CUR)) * COR_SALVI(R,V,P,CUR) / OBJ_DIVI(R,V,P));
    sumiii_of = _ro_group((k for k in S("OBJ_SUMIII") if inK(k[5]) && (k[6],) in Y), (1, 2, 3), (4, 5, 6))  # (r,v,p) => (ll, k, y)
    sumivs_of = _ro_group((k for k in S("OBJ_SUMIVS") if inK(k[4]) && (k[5],) in Y), (1, 2, 3), (4, 5))     # (r,v,p) => (k, y)
    obj_diviii, cor_salvd, ob_dcc, ob_dlc = D("OBJ_DIVIII"), D("COR_SALVD"), D("OB_DCC"), D("OB_DLC")
    ncap_valu = D("NCAP_VALU")
    COM = S("C")
    ocom_of = Dict{NTuple{3,String},Vector{Pair{String,Float64}}}()
    for (k, x) in D("NCAP_OCOM")
        (k[4],) in COM && push!(get!(() -> Pair{String,Float64}[], ocom_of, (k[1], k[2], k[3])), k[4] => x)
    end
    for k in OBJ_ICUR
        (r, v, p, cur) = k
        ((r, v, p) in ncap_yes && inV(v)) || continue
        cap = gif(_ro_g(ncap_l, (r, v, p)), inT(v)) + _ro_g(obj_pasti, k)
        cor = _ro_g(cor_salvi, k)
        divi = _ro_g(obj_divi, (r, v, p))
        o1 = GZERO
        o2 = GZERO
        for (_, k_eoh, jot) in get(sumii_of, (r, v, p), NO3)
            c = GZERO
            x = GZERO
            for (year, kk) in get(invspred_of, (k_eoh, jot), NO2)
                w = _ro_g(obj_disc, (r, kk, cur)) * (1 - _ro_g(salv_inv, (r, v, p, year)))
                c += w * icost(r, kk, p, cur)
                x += w * itaxsub(r, kk, p, cur)
            end
            what() = "RTP_OBJ$(k): OBJ_DIVI$((r, v, p)) (rpt_obj.rpt L53, L64)"
            o1 += _ro_div(jd(r, cur, k_eoh, jot) * c * cap * sic(r, v, p) * cor, divi, what)
            o2 += _ro_div(jd(r, cur, k_eoh, jot) * x * cap * cor, divi, what)
        end
        for (ll, kk, y) in get(sumiii_of, (r, v, p), NO3)
            oc = GZERO
            if !((y,) in Y_EOH)
                for (c, x) in get(ocom_of, (r, v, p), Pair{String,Float64}[])
                    oc += (x == 0.0 ? GEPS : GNum(x)) * _ro_g(ncap_valu, (r, kk, p, c, cur))
                end
            end
            what() = "RTP_OBJ$(k): OBJ_DIVIII$((r, v, p)) (rpt_obj.rpt L55)"
            o1 += _ro_div(_ro_g(obj_disc, (r, y, cur)) * (1 - _ro_g(salv_inv, (r, v, p, ll))) * cap, _ro_g(obj_diviii, (r, v, p)), what) *
                  (_ro_g(cor_salvd, k) * _ro_g(ob_dcc, (r, p, cur, kk)) - oc)
        end
        for (kk, y) in get(sumivs_of, (r, v, p), NO2)
            o1 -= _ro_g(obj_disc, (r, y, cur)) * _ro_g(salv_inv, (r, v, p, kk)) * _ro_g(ob_dlc, (r, p, cur, kk)) * _ro_g(rtp_capvl, (r, v, p))
        end
        _ro_assign!(rtp_obj, (j1, r, v, p, cur), o1)
        _ro_assign!(rtp_obj, (j2, r, v, p, cur), o2)
    end

    # ---- L66-72: $IF NOT DEFINED VNRET $GOTO ISUM
    RTP_ISHPR = Set{NTuple{3,String}}(S("RTP_ISHPR").keys)
    par_objcap = copy(D("PAR_OBJCAP"))
    scap_l = vnret ? copy(rpt_level(st, "VAR_SCAP").values) : Dict{NTuple{4,String},Float64}()
    PRC_RCAP = vnret ? S("PRC_RCAP") : nothing
    obj_diviv = D("OBJ_DIVIV")
    scap_written = false
    if vnret
        zero_ = lab("0")
        rvprl = D("RVPRL")
        # L67: VAR_SCAP.L(R,T,'0',P)$(NCAP_FDR(R,T,P)$RVPRL(R,'0',P)$RVPRL(R,T,P)) = RTP_CAPVL(R,T,P);
        for (r, t, p) in keys(D("NCAP_FDR"))
            (inT(t) && haskey(rvprl, (r, zero_, p)) && haskey(rvprl, (r, t, p))) || continue
            x = _ro_g(rtp_capvl, (r, t, p))
            _ro_assign!(scap_l, (r, t, zero_, p), x)
            scap_written = true
        end
        # L68: PAR_OBJCAP(OBJ_ICUR(NCAP_YES(R,V,P),CUR))$RVPRL(R,V,P)=OBJSCC(R,V,P,CUR)*OBJ_DCEOH(R,CUR)*(RTP_CAPVL(R,V,P)-VAR_SCAP.L(R,V,'0',P))$OBJ_SUMS(R,V,P);
        objscc, obj_dceoh, OBJ_SUMS = D("OBJSCC"), D("OBJ_DCEOH"), S("OBJ_SUMS")
        for k in OBJ_ICUR
            (r, v, p, cur) = k
            ((r, v, p) in ncap_yes && inV(v) && haskey(rvprl, (r, v, p))) || continue
            x = gif(_ro_g(rtp_capvl, (r, v, p)) - _ro_g(scap_l, (r, v, zero_, p)), (r, v, p) in OBJ_SUMS)
            _ro_assign!(par_objcap, k, _ro_g(objscc, k) * _ro_g(obj_dceoh, (r, cur)) * x)
        end
        # L69: RTP_OBJ('1',R,V,P,CUR)$PAR_OBJCAP(R,V,P,CUR) = RTP_OBJ('1',R,V,P,CUR)+PAR_OBJCAP(R,V,P,CUR)*(1-(1/(1+RTP_OBJ('1',R,V,P,CUR)/RTP_OBJ('2',R,V,P,CUR)))$(RTP_OBJ('2',R,V,P,CUR)>0));
        # L70: RTP_OBJ('2',R,V,P,CUR)$((RTP_OBJ('2',R,V,P,CUR)>0)$PAR_OBJCAP(R,V,P,CUR)) = RTP_OBJ('2',R,V,P,CUR)+PAR_OBJCAP(R,V,P,CUR)/(1+RTP_OBJ('1',R,V,P,CUR)/RTP_OBJ('2',R,V,P,CUR));
        ks = [k for k in keys(par_objcap) if inV(k[2])]
        for (r, v, p, cur) in ks                                     # L69, over every entry, then L70
            pc = _ro_g(par_objcap, (r, v, p, cur))
            o1 = _ro_g(rtp_obj, (j1, r, v, p, cur))
            o2 = _ro_g(rtp_obj, (j2, r, v, p, cur))
            what() = "RTP_OBJ('1',$r,$v,$p,$cur) (rpt_obj.rpt L69)"
            _ro_assign!(rtp_obj, (j1, r, v, p, cur), o1 + pc * (1 - (o2.v > 0 ? _ro_div(1.0, 1 + o1 / o2, what) : GZERO)))
        end
        for (r, v, p, cur) in ks
            o2 = _ro_g(rtp_obj, (j2, r, v, p, cur))
            o2.v > 0 || continue
            o1 = _ro_g(rtp_obj, (j1, r, v, p, cur))                # as L69 left it
            what() = "RTP_OBJ('2',$r,$v,$p,$cur) (rpt_obj.rpt L70)"
            _ro_assign!(rtp_obj, (j2, r, v, p, cur), o2 + _ro_div(_ro_g(par_objcap, (r, v, p, cur)), 1 + o1 / o2, what))
        end
        # L71: RTP_ISHPR(RTP(R,V,P))$PRC_RCAP(R,P)=YES;
        for (r, v, p) in RTP
            inV(v) && (r, p) in PRC_RCAP && push!(RTP_ISHPR, (r, v, p))
        end
    end
    # L72: $ SET TMP (1-(VAR_SCAP.L(R,V,Y,P)/PASTSUM(R,V,P)/OBJ_DIVIV(R,V,P))$PRC_RCAP(R,P))*   (PASTSUM as L87 leaves it)
    function tmp(r, v, y, p)
        (vnret && (r, p) in PRC_RCAP) || return GNum(1.0)
        what() = "VAR_SCAP.L($r,$v,$y,$p)/PASTSUM/OBJ_DIVIV (rpt_obj.rpt L72)"
        return 1 - _ro_div(_ro_div(_ro_g(scap_l, (r, v, y, p)), _ro_g(pastsum, (r, v, p)), what), _ro_g(obj_diviv, (r, v, p)), what)
    end

    # ---- L75-77
    reg_wobj = copy(D(prefix * "REG_WOBJ"))
    wkey(r, item, cur) = (sw..., r, item, cur)
    obj_l = rpt_level(st, var * "_OBJ").values
    objl(r, obv, cur) = _ro_g(obj_l, (r, obv, cur, sw3...))
    sum_obj = D("SUM_OBJ")
    OBV = S("OBV")
    regs = [k[1] for k in S("R").keys]
    curs = [k[1] for k in S("CUR").keys]
    # the sum of X(j,r,v,p,cur) over OBJ_xCUR(NCAP_YES(R,V,P),CUR), by (r,cur)
    function by_rcur(x::Dict{NTuple{5,String},Float64}, j, set)
        d = Dict{NTuple{2,String},GNum}()
        for (r, v, p, cur) in set
            ((r, v, p) in ncap_yes && inV(v)) || continue
            d[(r, cur)] = get(d, (r, cur), GZERO) + _ro_g(x, (j, r, v, p, cur))
        end
        return d
    end
    # L75: %1REG_WOBJ(%2R,'INVX',CUR) = SUM(OBJ_ICUR(NCAP_YES(R,V,P),CUR),RTP_OBJ('2',R,V,P,CUR));
    invx = lab("INVX")
    x2 = by_rcur(rtp_obj, j2, OBJ_ICUR)
    for r in regs, cur in curs
        _ro_assign!(reg_wobj, wkey(r, invx, cur), get(x2, (r, cur), GZERO))
    end
    # L76: OBJVAL_1 = SUM(OBJ_ICUR(NCAP_YES(R,V,P),CUR),RTP_OBJ('1',R,V,P,CUR)) + SUM(RDCUR(R,CUR),%1REG_WOBJ(%2R,'INVX',CUR));
    objval_1 = sum(values(by_rcur(rtp_obj, j1, OBJ_ICUR)); init=GZERO) +
               sum((_ro_g(reg_wobj, wkey(r, invx, cur)) for (r, cur) in RDCUR); init=GZERO)
    # L77: OBJVAL_2 = SUM(RDCUR(R,CUR),SUM(OBV,SUM_OBJ('OBJINV',OBV)*%VAR%_OBJ.L(R,OBV,CUR%3))-%VAR%_OBJ.L(R,'OBJSAL',CUR%3));
    objinv, objsal, objfix = lab("OBJINV"), lab("OBJSAL"), lab("OBJFIX")
    objval_2 = GZERO
    for (r, cur) in RDCUR
        objval_2 += sum((_ro_g(sum_obj, (objinv, o)) * objl(r, o, cur) for (o,) in OBV); init=GZERO) - objl(r, objsal, cur)
    end
    # L78: $IF NOT %1==S DISPLAY OBJVAL_1,OBJVAL_2;
    display !== nothing && prefix != "S" && push!(display, (line="L78", OBJVAL_1=objval_1.v, OBJVAL_2=objval_2.v))

    # ---- L80: IF(MY_F, SYSINV('%4INV+')=YES);
    sysinv = Set{NTuple{1,String}}(S("SYSINV").keys)
    my_f_true && push!(sysinv, (lab(label_prefix * "INV+"),))
    # ---- L81: IF(MY_F>0,OPTION TRACKP<RTP_OBJ; %1CST_PVP(%2SYSINV,TRACKP(R,P))=SUM((J,V,CUR)$RTP_OBJ(J,R,V,P,CUR),RTP_OBJ(J,R,V,P,CUR)*ABS(SYSONE(SYSINV)-COEF_CRF(R,V,P,CUR))));
    cst_pvp = copy(D(prefix * "CST_PVP"))
    trackp = Set{NTuple{2,String}}(S("TRACKP").keys)
    pkey(u, r, p) = (sw..., u, r, p)
    inJ(j) = (j,) in J
    inCUR(c) = (c,) in S("CUR")
    if my_f > 0
        sysone = D("SYSONE")
        trackp = Set{NTuple{2,String}}((k[2], k[4]) for k in keys(rtp_obj))
        acc = Dict{Tuple{String,String,String},GNum}()
        for (j, r, v, p, cur) in keys(rtp_obj)
            (inJ(j) && inV(v) && inCUR(cur)) || continue
            x = _ro_g(rtp_obj, (j, r, v, p, cur))
            for (u,) in sysinv
                acc[(u, r, p)] = get(acc, (u, r, p), GZERO) + x * abs(_ro_g(sysone, (u,)) - _ro_g(coef_crf, (r, v, p, cur)))
            end
        end
        for (r, p) in trackp, (u,) in sysinv
            _ro_assign!(cst_pvp, pkey(u, r, p), get(acc, (u, r, p), GZERO))
        end
    end

    # ---- L87: PASTSUM(NCAP_YES(R,V,P))$OBJ_DIVIV(R,V,P) = RTP_CAPVL(R,V,P)/OBJ_DIVIV(R,V,P);
    for rvp in ncap_yes
        (inV(rvp[2]) && haskey(obj_diviv, rvp)) || continue
        _ro_assign!(pastsum, rvp, _ro_div(_ro_g(rtp_capvl, rvp), obj_diviv[rvp], () -> "PASTSUM$(rvp) (rpt_obj.rpt L87)"))
    end
    # ---- L89-97: check objective FIX
    #  RTP_NPV('1',OBJ_FCUR(NCAP_YES(R,V,P),CUR)) =
    #    SUM(OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE)$(NOT RTP_ISHPR(R,V,P)),
    #       SUM(INVSPRED(K_EOH,JOT,LL,K), OBJ_LIFE(LL,R,JOT,LIFE,CUR) * %CAPWD%
    #         OBJ_FOM(R,K,P,CUR)) * PASTSUM(R,V,P)) +
    #    SUM(OBJ_SUMIV(K_EOH,RTP_ISHPR(R,V,P),JOT,LIFE), PASTSUM(R,V,P) *
    #       SUM(INVSPRED(K_EOH,JOT,LL,K), %CAPWD%
    #         SUM(KTYAGE(LL,Y,Y_EOH,AGE)$OPYEAR(LIFE,AGE), OBJ_DISC(R,Y_EOH,CUR) * (1+RTP_CPX(R,V,P,Y)$NCAP_CPX(R,V,P)) * %TMP%
    #              OBJ_FOM(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'1',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1))))) +
    #    SUM(OBJ_SUMIVS(R,V,P,K,Y),OBJ_DISC(R,Y,CUR)*OBJ_DLAGC(R,K,P,CUR)*PASTSUM(R,V,P));
    # ---- L100-110: discounted taxes & subsidies
    #   RTP_NPV('2',OBJ_FCUR(NCAP_YES(R,V,P),CUR)) =
    #     SUM(OBJ_SUMIV(K_EOH,R,V,P,JOT,LIFE)$(NOT RTP_ISHPR(R,V,P)),
    #       SUM(INVSPRED(K_EOH,JOT,LL,K), OBJ_LIFE(LL,R,JOT,LIFE,CUR) * %CAPWD%
    #         (OBJ_FTX(R,K,P,CUR)-OBJ_FSB(R,K,P,CUR))) * PASTSUM(R,V,P)) +
    #     SUM(OBJ_SUMIV(K_EOH,RTP_ISHPR(R,V,P),JOT,LIFE), PASTSUM(R,V,P) *
    #       SUM(INVSPRED(K_EOH,JOT,LL,K), %CAPWD%
    #         SUM(KTYAGE(LL,Y,Y_EOH,AGE)$OPYEAR(LIFE,AGE), OBJ_DISC(R,Y_EOH,CUR) * (1+RTP_CPX(R,V,P,Y)$NCAP_CPX(R,V,P)) * %TMP%
    #             (
    #               OBJ_FTX(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'2',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1)) -
    #               OBJ_FSB(R,K,P,CUR) * (1+SUM(RTP_SHAPE(R,V,P,'3',J,JJ),SHAPE(J,AGE)*MULTI(JJ,Y_EOH)-1))
    #             ))));
    sumiv_of = _ro_group((k for k in S("OBJ_SUMIV") if (k[1],) in K_EOH), (2, 3, 4), (1, 5, 6))    # (r,v,p) => (k_eoh, jot, life)
    obj_life = D("OBJ_LIFE")
    ob_fom, ob_ftx, ob_fsb = D("OB_FOM"), D("OB_FTX"), D("OB_FSB")
    shaped_any = !isempty(RTP_ISHPR)
    ktyage_of = shaped_any ? _ro_group((k for k in S("KTYAGE") if (k[2],) in Y && (k[3],) in Y_EOH), (1,), (2, 3, 4)) :
                Dict{NTuple{1,String},Vector{NTuple{3,String}}}()                                   # ll => (y, y_eoh, age)
    OPYEAR = S("OPYEAR")
    rtp_cpx, ncap_cpx = D("RTP_CPX"), D("NCAP_CPX")
    shape, multi = D("SHAPE"), D("MULTI")
    shape_of = _ro_group(S("RTP_SHAPE").keys, (1, 2, 3, 4), (5, 6))                                 # (r,v,p,class) => (j, jj)
    j3 = lab("3")
    function shaped(r, v, p, cls, age, y_eoh)
        s = GZERO
        for (j, jj) in get(shape_of, (r, v, p, cls), NO2)
            s += _ro_g(shape, (j, age)) * _ro_g(multi, (jj, y_eoh)) - 1
        end
        return 1 + s
    end
    for k in OBJ_FCUR
        (r, v, p, cur) = k
        ((r, v, p) in ncap_yes && inV(v)) || continue
        ps = _ro_g(pastsum, (r, v, p))
        n1 = GZERO
        n2 = GZERO
        ishpr = (r, v, p) in RTP_ISHPR
        for (k_eoh, jot, life) in get(sumiv_of, (r, v, p), NO3)
            a1 = GZERO
            a2 = GZERO
            for (ll, kk) in get(invspred_of, (k_eoh, jot), NO2)
                w = wd(r, cur, k_eoh, jot, kk)
                fom = _ro_g(ob_fom, (r, p, cur, kk))
                ftx = _ro_g(ob_ftx, (r, p, cur, kk))
                fsb = _ro_g(ob_fsb, (r, p, cur, kk))
                if !ishpr
                    l = _ro_g(obj_life, (ll, r, jot, life, cur))
                    a1 += l * w * fom
                    a2 += l * w * (ftx - fsb)
                else
                    b1 = GZERO
                    b2 = GZERO
                    for (y, y_eoh, age) in get(ktyage_of, (ll,), NO3)
                        (life, age) in OPYEAR || continue
                        d = _ro_g(obj_disc, (r, y_eoh, cur)) * (1 + gif(_ro_g(rtp_cpx, (r, v, p, y)), haskey(ncap_cpx, (r, v, p)))) * tmp(r, v, y, p)
                        b1 += d * fom * shaped(r, v, p, j1, age, y_eoh)
                        b2 += d * (ftx * shaped(r, v, p, j2, age, y_eoh) - fsb * shaped(r, v, p, j3, age, y_eoh))
                    end
                    a1 += w * b1
                    a2 += w * b2
                end
            end
            n1 += a1 * ps
            n2 += a2 * ps
        end
        for (kk, y) in get(sumivs_of, (r, v, p), NO2)
            n1 += _ro_g(obj_disc, (r, y, cur)) * _ro_g(ob_dlc, (r, p, cur, kk)) * ps
        end
        _ro_assign!(rtp_npv, (j1, r, v, p, cur), n1)
        _ro_assign!(rtp_npv, (j2, r, v, p, cur), n2)
    end
    # ---- L112: %1REG_WOBJ(%2R,'FIXX',CUR) = SUM(OBJ_FCUR(NCAP_YES(R,V,P),CUR),RTP_NPV('2',R,V,P,CUR));
    fixx = lab("FIXX")
    x2 = by_rcur(rtp_npv, j2, OBJ_FCUR)
    for r in regs, cur in curs
        _ro_assign!(reg_wobj, wkey(r, fixx, cur), get(x2, (r, cur), GZERO))
    end
    # ---- L113: OBJVAL_1 = SUM(OBJ_FCUR(NCAP_YES(R,V,P),CUR),RTP_NPV('1',R,V,P,CUR)) + SUM(RDCUR(R,CUR),%1REG_WOBJ(%2R,'FIXX',CUR));
    objval_1 = sum(values(by_rcur(rtp_npv, j1, OBJ_FCUR)); init=GZERO) +
               sum((_ro_g(reg_wobj, wkey(r, fixx, cur)) for (r, cur) in RDCUR); init=GZERO)
    # ---- L114: OBJVAL_2 = SUM(RDCUR(REG,CUR),SUM(OBV,SUM_OBJ('OBJFIX',OBV)*%VAR%_OBJ.L(REG,OBV,CUR%3)));
    objval_2 = GZERO
    for (r, cur) in RDCUR
        objval_2 += sum((_ro_g(sum_obj, (objfix, o)) * objl(r, o, cur) for (o,) in OBV); init=GZERO)
    end
    # ---- L115: $IF NOT %1==S DISPLAY OBJVAL_1,OBJVAL_2;
    display !== nothing && prefix != "S" && push!(display, (line="L115", OBJVAL_1=objval_1.v, OBJVAL_2=objval_2.v))
    # ---- L117: IF(MY_F>0,OPTION TRACKP<RTP_NPV; %1CST_PVP(%2'%4FIX',TRACKP(R,P))=SUM((J,V,CUR)$RTP_NPV(J,R,V,P,CUR),RTP_NPV(J,R,V,P,CUR)));
    if my_f > 0
        fix = lab(label_prefix * "FIX")
        trackp = Set{NTuple{2,String}}((k[2], k[4]) for k in keys(rtp_npv))
        acc2 = Dict{NTuple{2,String},GNum}()
        for (j, r, v, p, cur) in keys(rtp_npv)
            (inJ(j) && inV(v) && inCUR(cur)) || continue
            acc2[(r, p)] = get(acc2, (r, p), GZERO) + _ro_g(rtp_npv, (j, r, v, p, cur))
        end
        for (r, p) in trackp
            _ro_assign!(cst_pvp, pkey(fix, r, p), get(acc2, (r, p), GZERO))
        end
    end
    # ---- L118: OPTION CLEAR=PASTSUM,CLEAR=TRACKP;
    empty!(pastsum)
    empty!(trackp)
    # ---- L127: OPTION CLEAR=UNCD1; UNCD1('1')=MY_F+ACL;
    acl = D("ACL")
    uncd1_end = Set{NTuple{1,String}}()
    (!iszero(my_f + _ro_g(acl, ())) || my_f_eps) && push!(uncd1_end, (j1,))

    # ---- the state as L127 leaves it
    _ro_put_set!(st, "NCAP_YES", ncap_yes)
    _ro_put!(st, "RTP_CAPVL", rtp_capvl)
    _ro_put!(st, "RTP_OBJ", rtp_obj)
    _ro_put!(st, "RTP_NPV", rtp_npv)
    _ro_put!(st, "COEF_CRF", coef_crf)
    rpt_clear!(st, "COEF_RTP")
    _ro_put!(st, prefix * "CAP_NEW", cap_new)
    _ro_put!(st, "SYSPLIT", sysplit)
    _ro_put!(st, prefix * "REG_WOBJ", reg_wobj)
    _ro_put!(st, prefix * "CST_PVP", cst_pvp)
    _ro_put_set!(st, "SYSINV", sysinv)
    rpt_clear!(st, "PASTSUM")
    rpt_clear!(st, "TRACKP")
    _ro_put_set!(st, "UNCD1", uncd1_end)
    _ro_put_scalar!(st, "Z", z)
    _ro_put_scalar!(st, "F", f)
    _ro_put_scalar!(st, "MY_F", my_f; eps=my_f_eps)
    _ro_put_scalar!(st, "OBJVAL_1", objval_1)
    _ro_put_scalar!(st, "OBJVAL_2", objval_2)
    if vnret
        _ro_put!(st, "PAR_OBJCAP", par_objcap)
        _ro_put_set!(st, "RTP_ISHPR", RTP_ISHPR)
        scap_written && rpt_put_attr!(st, "VAR_SCAP", "level", GamsParam{4}("VAR_SCAP", collect(keys(scap_l)), scap_l))
    end
    return st
end
