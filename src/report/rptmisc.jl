# rptmisc.rpt L11-108 (TIMES v4.9.8): "Miscellaneous shared reportings", first part. M1.6 change 12
# (docs/m16-plan.md, "The changes", row 12), part 1 of 2: activity levels and marginals, capacity,
# commodities, process flows, the filter of small values, and the first lines of the timeslice
# options. Part 2 is L109-163 (the unused commodity variables, the flows at the requested
# timeslices, VAL_FLO, the completion of PAR_COMPRDL and PAR_COMNETL, cumulative flows, the
# marginals of dynamic bounds).
#
# Who includes rptmisc.rpt (grep of the v4.9.8 source), with the arguments as written:
#   rptlite.rpt L156, rptmain.tm L43     '%1' "%3"
#   rpt_ext.mlf L67                      '' ''
#   rptmain.stc L95                      S SOW, ,SOW ,W)*SW_UNPB(T,W) ,SOW)*SW_UNPB('0',SOW
# This file translates the first form as rptlite.rpt L156 passes it for the call of rptmain.mod
# L26, where rptlite.rpt's own `%1` and `%3` are empty (the header of src/report/rptlite.jl): so
# here `%1` (the prefix of the parameter names), `%2` (the SOW index) and `%3` are empty. `%VAR%`
# is `VAR` (setglobs.gms L348). The form of rptmain.stc L95 (a prefix S and a SOW index) is not
# translated: `rptmisc_part1!` refuses the state of a run with %STAGES% YES.
#
# Where it stands in the reports: rptlite.rpt L156, after L141-144 (`rptlite_flows!`), L148
# (`OPTION CLEAR=COEF_OBJINV`), L149 (rpt_obj.rpt, which includes eqobjvar.rpt and rpt_objc.rpt)
# and L153 (cost_ann.rpt). Those files write symbols this part reads:
#   RTP_CAPVL    rpt_obj.rpt L11-12             read at L71-75
#   NCAP_YES     rpt_obj.rpt L11, L14; cost_ann.rpt L32, L42, L91, L121     read at L18
#   COEF_OBJINV  rpt_objc.rpt L17-18            read at L44
#   VAR_NCAP.M   rpt_objc.rpt L9                read at L44
# rpt_obj.rpt L67 (under VNRET) also assigns VAR_SCAP.L(R,T,'0',P), with '0' in the place of the
# period: L36 and L73 do not read that record (L36 has T there and L73 has TT); of VAR_SCAP this
# part reads the solver's levels only.
# They are read from the state as it stands: this part gives the GAMS values only after the
# steps of rpt_obj.rpt, rpt_objc.rpt and cost_ann.rpt (M1.6 changes 6 to 11).
#
# Compile-time lines:
# - L36 `$IF DEFINED VNRET` is on the line of two statements and guards both (`$IF DEFINED` is
#   true for a defined macro, false for an unknown name: the second reading's GAMS probes 14 and
#   15). VNRET is the macro of prepret.dsc L41, defined when preppm.mod L57 includes prepret.dsc
#   PREP (`$IF SET RETIRE`; RETIRE is YES by default, initmty.mod L454, since PGPRIM is 'ACT' from
#   L138) and PREP is not left at L20. Under RETIRE YES, L18 shifts, so L20 tests RCAP_BND and L24
#   makes PRC_RCAP from RCAP_BND; under another value L20 tests PRC_RCAP; under NO, L16 kills it.
#   A dump does not say whether a macro is defined. Both statements are run here whenever
#   VAR_SCAP has a level or PRC_RCAP a member, and the result is GAMS's in each case:
#   - VNRET defined: GAMS runs both, as here. With no VAR_SCAP level and no PRC_RCAP member the
#     first statement copies nothing and the second is under `$PRC_RCAP(R,P)`: nothing to run.
#   - VNRET not defined, PRC_RCAP empty: no VAR_SCAP column, neither statement is run here.
#   - VNRET not defined, PRC_RCAP with members: PRC_RCAP is also user input (initmty.mod L79), and
#     a run file that sets PGPRIM to another label leaves RETIRE unset, so preppm.mod L57 skips
#     prepret.dsc. The code then runs L36 where GAMS does not. The result is still the same:
#     VNTRT is assigned only at prepret.dsc L59 (DECL, under mod_vars.mod L94 `$IF DECLARED
#     VNRET`), so the sum of L36 over VNTRT is 0, and there is no VAR_SCAP column to copy.
# - L65 `$IF %1==S %1PAR_COMBALGM(...) $= ...;` with `%1` empty reads `$IF ==S ...`. The line is
#   not run (G114): GAMS gives no compile error and does not run the statement (the second
#   reading's GAMS probe 20), and PAR_COMBALGM has no record in `final/` on any of the 174 runs of
#   TIMES_Demo demo12 and its crafted cases, where EQG_COMBAL has levels.
#
# Scratch symbols. The scalar Z is assigned and read within these lines (L17, L20, L91-100) and
# again by later lines; it is kept local here and not written to the state. YKVAL (L18) is
# written to the state as the loop leaves it.
#
# The label of PASTCV after '0' (rptlite.rpt L53; L36, L94) is one byte, A4 hex, in the source:
# it is taken from the second member of PASTCV in the state, never typed here.
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G6 (EPS
# arithmetic, `GNum`), G8 and G27 (index filters), G12 (EPS in a comparison is 0), G14 and G21
# (MAX, MIN), G24 (`$=`; an assignment of 0 removes the record), G26 and G45 (`OPTION a < b`
# matches from the right), G29 (a lead by a number), G34 (a division by EPS is an error), G38
# (`ROUND(EPS)` is 0), G47 (a `$IF` on a statement's line guards that line), G51, G114 (`$IF ==S`),
# G115 (`ROUND(x,7)`), G121 (`SMIN` over no member), G122 (`SIGN(EPS)`), G123 (where a division is
# evaluated).

# A copy of a parameter's values, to assign into; and the writers.
_rm_vals(st::ReportState, name::AbstractString) = copy(rpt_param(st, name).values)
_rm_put!(st::ReportState, name::AbstractString, d::Dict{NTuple{N,String},Float64}) where {N} =
    rpt_put!(st, name, GamsParam{N}(String(name), collect(keys(d)), d))
_rm_putset!(st::ReportState, name::AbstractString, m::Set{NTuple{N,String}}) where {N} =
    rpt_put!(st, name, GamsSet{N}(String(name), collect(m), m))
# RPT_OPT(item, j) as a GAMS value
_rm_opt(st::ReportState, item::AbstractString, j::AbstractString) =
    gv(rpt_param(st, "RPT_OPT"), (rpt_spelling(st, item), rpt_spelling(st, j)))

"""
    rptmisc_rdf!(st) -> st

```
L11  R_DF(R,T) = SIGN(COEF_PVT(R,T))/MAX(1E-9,ABS(COEF_PVT(R,T)));
```

For every region and milestone year: 1/COEF_PVT, with the divisor kept away from zero; no record
where COEF_PVT is absent (`SIGN(0)` is 0); an EPS record where COEF_PVT is EPS (G122: `SIGN(EPS)`
and `ABS(EPS)` are EPS, and EPS over 1E-9 is EPS). Every `\$=` of a marginal times R_DF (L22-24,
L38, L51, L53, L62-64) then stores an EPS record; L21 stores none (`ROUND(EPS,7)` is 0, G38).
R_DF entries of other years (coef_alt.lin
L67 fills R_DF(R,V)) are left alone. Row 12 of the plan starts at L13; L11 is translated here
because every marginal of this file is multiplied by R_DF.

# GAMS: rptmisc.rpt L11, v4.9.8
"""
function rptmisc_rdf!(st::ReportState)
    pvt = rpt_param(st, "COEF_PVT")
    rdf = _rm_vals(st, "R_DF")
    for (r,) in rpt_set(st, "R").keys, (t,) in rpt_set(st, "T").keys
        x = get(pvt.values, (r, t), nothing)                                      # a stored 0.0 is EPS
        x === nothing ? delete!(rdf, (r, t)) : (rdf[(r, t)] = x == 0.0 ? 0.0 : sign(x) / max(1e-9, abs(x)))
    end
    return _rm_put!(st, "R_DF", rdf)
end

"""
    rptmisc_act!(st) -> st

"Activity levels & marginals":

```
L15  PAR_ACTL(RTP_VINTYR(R,V,T,P),S)\$PRC_TS(R,P,S) \$= VAR_ACT.L(R,V,T,P,S);
L17  LOOP((RP_STL(R,P,TSL,BD),TS_GROUP(R,TSL,TS))\$RLUP(R,'DAYNITE',TSL),Z=G_YRFR(R,TS)*365/TS_CYCLE(R,TS);
L18    YKVAL(VNT(V,T))=SMIN(RS_BELOW(R,TS,S),VAR_ACT.L(R,VNT,P,S)/Z)\$NCAP_YES(R,V,P);
L19    PAR_ACTL(R,VNT,P,S)\$(TS_MAP(R,TS,S)\$YKVAL(VNT))=VAR_ACT.L(R,VNT,P,S)+YKVAL(VNT)*(1-(1+Z)\$RS_BELOW(R,TS,S)));
L20  Z = (RPT_OPT('ACT','2') GE 0);
L21  PAR_ACTM(R,V,T,P,S)\$VAR_ACT.M(R,V,T,P,S) = ROUND(VAR_ACT.M(R,V,T,P,S)*R_DF(R,T),7)\$Z;
L22  PAR_ACTM(R,'0',T,P,S) \$= EQL_ACTBND.M(R,T,P,S)*R_DF(R,T);
L23  PAR_ACTM(R,'0',T,P,S) \$= EQG_ACTBND.M(R,T,P,S)*R_DF(R,T);
L24  PAR_ACTM(R,'0',T,P,S) \$= EQE_ACTBND.M(R,T,P,S)*R_DF(R,T);
```

- L15 reads VAR_ACT as sol_flo.red L25-26 left it (rptlite.rpt L142 comes first).
- L17-19 ("Shift up STS activity levels"): for each storage process of RP_STL whose level is
  above DAYNITE, and each timeslice of that level, in the sets' order. YKVAL is assigned over
  all of VNT each time (an exact zero removes the entry); the smallest activity below the
  timeslice, over Z, is taken with GAMS's MIN (G21). `SMIN` over no member is +INF, and 0 under
  a false `\$` (G121): for a timeslice with no member of RS_BELOW, YKVAL is +INF where NCAP_YES
  holds and has no entry elsewhere, and L19 then gives PAR_ACTL = +INF for the timeslices of
  TS_MAP (the factor is 1, none being in RS_BELOW). GAMS has no execution error there, and
  neither has this. The division by Z is made only under NCAP_YES, for each member of
  RS_BELOW (G123). L19 is a plain `=`.
- L21: for every VAR_ACT record with a marginal (EPS counts), v in V, t in T: the marginal
  times R_DF, rounded to 7 decimals, halves away from zero; a result of zero (also where R_DF
  has no entry, and `ROUND` of EPS, G38) removes the record; with RPT_OPT ACT.2 below 0 all
  are removed.
- L22-24: under the vintage label '0', `\$=`, each over the last.

# GAMS: rptmisc.rpt L13-24, v4.9.8
"""
function rptmisc_act!(st::ReportState)
    R, V, T, P, S = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P"), _rl_members(st, "S")
    actL, actM = rpt_level(st, "VAR_ACT"), rpt_marginal(st, "VAR_ACT")
    vintyr = rpt_set(st, "RTP_VINTYR")
    prc_ts = rpt_set(st, "PRC_TS")
    actl = _rm_vals(st, "PAR_ACTL")
    # L15
    for (k, x) in actL.values
        r, v, t, p, s = k
        ((r,) in R && (v,) in V && (t,) in T && (p,) in P && (s,) in S && (r, v, t, p) in vintyr && (r, p, s) in prc_ts) || continue
        actl[k] = x
    end
    # L17-19
    stl = rpt_set(st, "RP_STL")
    if !isempty(stl)
        rlup, yrfr, cycle = rpt_set(st, "RLUP"), rpt_param(st, "G_YRFR"), rpt_param(st, "TS_CYCLE")
        ncap_yes = rpt_set(st, "NCAP_YES")
        daynite = rpt_spelling(st, "DAYNITE")
        vnt = [k for k in rpt_set(st, "VNT").keys if (k[1],) in V && (k[2],) in T]
        group = Dict{NTuple{2,String},Vector{String}}()                           # TS_GROUP(R,TSL,TS) by (r,tsl)
        for (r, tsl, ts) in rpt_set(st, "TS_GROUP").keys
            (ts,) in S && push!(get!(group, (r, tsl), String[]), ts)
        end
        below = Dict{NTuple{2,String},Vector{String}}()                           # RS_BELOW(R,TS,S) by (r,ts)
        for (r, ts, s) in rpt_set(st, "RS_BELOW").keys
            (s,) in S && push!(get!(below, (r, ts), String[]), s)
        end
        tsmap = Dict{NTuple{2,String},Vector{String}}()                           # TS_MAP(R,TS,S) by (r,ts)
        for (r, ts, s) in rpt_set(st, "TS_MAP").keys
            (s,) in S && push!(get!(tsmap, (r, ts), String[]), s)
        end
        ykval = _rm_vals(st, "YKVAL")
        for (r, p, tsl, bd) in stl.keys
            ((r,) in R && (p,) in P && (r, daynite, tsl) in rlup) || continue
            for ts in get(group, (r, tsl), String[])
                z = gv(yrfr, (r, ts)) * GNum(365.0) / gv(cycle, (r, ts))          # L17
                bl = get(below, (r, ts), String[])
                inbelow = Set(bl)
                for (v, t) in vnt                                                 # L18
                    y = GZERO
                    if (r, v, p) in ncap_yes
                        y = GNum(Inf)                                             # SMIN over no member (G121)
                        for s in bl
                            y = gmin(y, gv(actL, (r, v, t, p, s)) / z)
                        end
                    end
                    _sf_assign!(ykval, (v, t), y)
                end
                for (v, t) in vnt                                                 # L19
                    haskey(ykval, (v, t)) || continue
                    y = _sf_gv(ykval, (v, t))
                    for s in get(tsmap, (r, ts), String[])
                        f = GNum(1.0) - gif(GNum(1.0) + z, s in inbelow)
                        _sf_assign!(actl, (r, v, t, p, s), gv(actL, (r, v, t, p, s)) + y * f)
                    end
                end
            end
        end
        _rm_put!(st, "YKVAL", ykval)
    end
    _rm_put!(st, "PAR_ACTL", actl)
    # L20-21
    z = _rm_opt(st, "ACT", "2").v >= 0
    rdf = rpt_param(st, "R_DF")
    actm = _rm_vals(st, "PAR_ACTM")
    for (k, m) in actM.values
        r, v, t, p, s = k
        ((r,) in R && (v,) in V && (t,) in T && (p,) in P && (s,) in S) || continue
        x = z ? round(m * get(rdf.values, (r, t), 0.0), RoundNearestTiesAway; digits=7) : 0.0
        x == 0.0 ? delete!(actm, k) : (actm[k] = x)
    end
    # L22-24
    zero_ = rpt_spelling(st, "0")
    for eq in ("EQL_ACTBND", "EQG_ACTBND", "EQE_ACTBND")
        em = rpt_marginal(st, eq)
        for (k, _) in em.values
            r, t, p, s = k
            ((r,) in R && (t,) in T && (p,) in P && (s,) in S) || continue
            _sf_dassign!(actm, (r, zero_, t, p, s), gv(em, k) * gv(rdf, (r, t)))
        end
    end
    return _rm_put!(st, "PAR_ACTM", actm)
end

"""
    rptmisc_cap!(st) -> st

"Capacity":

```
L29  OPTION CLEAR=RTP_CAPYR,CLEAR=COEF_CAP;
L30  RTP_CAPYR(RTP_CPTYR(R,TT,T,P))\$VAR_NCAP.L(R,TT,P) = YES;
L31  VAR_CAP.M(RTP)\$(NOT VAR_CAP.M(RTP)) \$= EQE_CPT.M(RTP);
L33  PAR_CAPL(RTP(R,T,P))  = SUM(RTP_CAPYR(R,TT,T,P), COEF_CPT(R,TT,T,P)*VAR_NCAP.L(R,TT,P));
L34  PAR_PASTI(RTP(R,T,P),'0') = SUM(PYR(K)\$COEF_CPT(R,K,T,P),COEF_CPT(R,K,T,P)*NCAP_PASTI(R,K,P)-RTFORC(R,K,T,P)\$PYR_S(K));
L36  \$IF DEFINED VNRET COEF_CAP(R,V,T,P)\$=VAR_SCAP.L(R,V,T,P); PAR_PASTI(RTP(R,T,P),'¤')\$PRC_RCAP(R,P) = -SUM(VNTRT(V,T),COEF_CAP(R,V,T,P)*COEF_CPT(R,V,T,P)-RTFORC(R,V,T,P));
L37  IF(RPT_OPT('CAP','5')>0,PAR_CUMRET(RTP_CPTYR) \$= COEF_CAP(RTP_CPTYR));
L38  PAR_CAPM(RTP(R,T,P))   \$= VAR_CAP.M(RTP)*R_DF(R,T);
L39  PAR_CAPBD(RTP,'LO')    \$= CAP_BND(RTP,'LO');
L40  PAR_CAPBD(RTP_OFF(RTP),'UP')\$RCAP_BND(RTP,'N') \$= PRC_RESID(RTP);
L41  PAR_CAPBD(RTP,'UP')\$(CAP_BND(RTP,'UP') NE INF) \$= CAP_BND(RTP,'UP');
L43  PAR_NCAPL(RTP(R,V,P))  \$= VAR_NCAP.L(RTP);
L44  PAR_NCAPM(RTP)\$(VAR_NCAP.M(RTP)*COEF_OBJINV(RTP)) = VAR_NCAP.M(RTP)/COEF_OBJINV(RTP);
```

- `'¤'` stands here for the second label of PASTCV (one byte, A4 hex, in the source).
- L31 changes a variable: VAR_CAP gets the marginal of EQE_CPT where it has none (EPS counts as
  one). A key with no VAR_CAP record gets one (`rpt_put_attr!`).
- L33, L34, L36: plain `=` over RTP with a milestone year: a sum of zero removes the record.
  The sums run in the order of RTP_CPTYR (L33), COEF_CPT's vintages (L34) and VNTRT (L36).
- L36: see the file header for `\$IF DEFINED VNRET`.
- L39-L44: RTP alone as an index is every member of RTP, of any year; L43 keeps v in V.
- L44: assigned where the product is not zero (EPS counts); a COEF_OBJINV of EPS there is
  GAMS's division error and a `DomainError` here. COEF_OBJINV and VAR_NCAP.M are read as
  rpt_objc.rpt left them (the file header).

# GAMS: rptmisc.rpt L26-44, v4.9.8
"""
function rptmisc_cap!(st::ReportState)
    R, V, T, P = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P")
    TT = _rl_members(st, "TT")
    rtp = rpt_set(st, "RTP")
    cptyr = rpt_set(st, "RTP_CPTYR")
    cpt = rpt_param(st, "COEF_CPT")
    ncapL, ncapM = rpt_level(st, "VAR_NCAP"), rpt_marginal(st, "VAR_NCAP")
    rdf = rpt_param(st, "R_DF")
    zero_ = rpt_spelling(st, "0")
    # L29-30
    capyr = Set{NTuple{4,String}}()
    capyr_by = Dict{NTuple{3,String},Vector{String}}()                            # RTP_CAPYR(R,TT,T,P) by (r,t,p)
    for k in cptyr.keys
        r, tt, t, p = k
        ((r,) in R && (tt,) in TT && (t,) in T && (p,) in P && haskey(ncapL, (r, tt, p))) || continue
        push!(capyr, k)
        push!(get!(capyr_by, (r, t, p), String[]), tt)
    end
    _rm_putset!(st, "RTP_CAPYR", capyr)
    coef_cap = Dict{NTuple{4,String},Float64}()
    # L31
    capM = copy(rpt_marginal(st, "VAR_CAP").values)
    eqm = rpt_marginal(st, "EQE_CPT")
    for (k, x) in eqm.values
        (k in rtp && !haskey(capM, k)) && (capM[k] = x)
    end
    rpt_put_attr!(st, "VAR_CAP", "marginal", GamsParam{3}("VAR_CAP", collect(keys(capM)), capM))
    # L33, L34
    capl = _rm_vals(st, "PAR_CAPL")
    pasti = _rm_vals(st, "PAR_PASTI")
    PYR, pyr_s = _rl_members(st, "PYR"), rpt_set(st, "PYR_S")
    ncap_pasti, rtforc = rpt_param(st, "NCAP_PASTI"), rpt_param(st, "RTFORC")
    cpt_by = Dict{NTuple{3,String},Vector{String}}()                              # COEF_CPT(R,K,T,P) by (r,t,p), k in PYR
    for k in cpt.keys
        haskey(cpt, k) && (k[2],) in PYR && push!(get!(cpt_by, (k[1], k[3], k[4]), String[]), k[2])
    end
    rtp_t = [k for k in rtp.keys if (k[1],) in R && (k[2],) in T && (k[3],) in P]
    for (r, t, p) in rtp_t
        x = GZERO
        for tt in get(capyr_by, (r, t, p), String[])
            x += gv(cpt, (r, tt, t, p)) * gv(ncapL, (r, tt, p))
        end
        _sf_assign!(capl, (r, t, p), x)
        x = GZERO
        for k in get(cpt_by, (r, t, p), String[])
            x += gv(cpt, (r, k, t, p)) * gv(ncap_pasti, (r, k, p)) - gif(gv(rtforc, (r, k, t, p)), (k,) in pyr_s)
        end
        _sf_assign!(pasti, (r, t, p, zero_), x)
    end
    _rm_put!(st, "PAR_CAPL", capl)
    # L36
    scapL = rpt_level(st, "VAR_SCAP")
    rcap = rpt_set(st, "PRC_RCAP")
    if !isempty(scapL.values) || !isempty(rcap)
        for (k, x) in scapL.values
            ((k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P) && (coef_cap[k] = x)
        end
        ret = rpt_set(st, "PASTCV").keys[2][1]
        vntrt = Dict{String,Vector{String}}()                                     # VNTRT(V,T) by t
        for (v, t) in rpt_set(st, "VNTRT").keys
            (v,) in V && push!(get!(vntrt, t, String[]), v)
        end
        for (r, t, p) in rtp_t
            (r, p) in rcap || continue
            x = GZERO
            for v in get(vntrt, t, String[])
                x += _sf_gv(coef_cap, (r, v, t, p)) * gv(cpt, (r, v, t, p)) - gv(rtforc, (r, v, t, p))
            end
            _sf_assign!(pasti, (r, t, p, ret), -x)
        end
    end
    _rm_put!(st, "PAR_PASTI", pasti)
    _rm_put!(st, "COEF_CAP", coef_cap)
    # L37
    if _rm_opt(st, "CAP", "5").v > 0
        cumret = _rm_vals(st, "PAR_CUMRET")
        for k in cptyr.keys
            haskey(coef_cap, k) && (cumret[k] = coef_cap[k])
        end
        _rm_put!(st, "PAR_CUMRET", cumret)
    end
    # L38
    capm = _rm_vals(st, "PAR_CAPM")
    for k in rtp_t
        _sf_dassign!(capm, k, _sf_gv(capM, k) * gv(rdf, (k[1], k[2])))
    end
    _rm_put!(st, "PAR_CAPM", capm)
    # L39-41
    capbd = _rm_vals(st, "PAR_CAPBD")
    cap_bnd, rcap_bnd, resid, off = rpt_param(st, "CAP_BND"), rpt_param(st, "RCAP_BND"), rpt_param(st, "PRC_RESID"), rpt_set(st, "RTP_OFF")
    lo, up, n = rpt_spelling(st, "LO"), rpt_spelling(st, "UP"), rpt_spelling(st, "N")
    for (k, x) in cap_bnd.values                                                  # L39
        (k[4] == lo && (k[1], k[2], k[3]) in rtp) && (capbd[k] = x)
    end
    for (k, x) in resid.values                                                    # L40
        (k in off && k in rtp && haskey(rcap_bnd, (k..., n))) && (capbd[(k..., up)] = x)
    end
    for (k, x) in cap_bnd.values                                                  # L41
        (k[4] == up && (k[1], k[2], k[3]) in rtp && x != Inf) && (capbd[k] = x)
    end
    _rm_put!(st, "PAR_CAPBD", capbd)
    # L43
    ncapl = _rm_vals(st, "PAR_NCAPL")
    for (k, x) in ncapL.values
        (k in rtp && (k[1],) in R && (k[2],) in V && (k[3],) in P) && (ncapl[k] = x)
    end
    _rm_put!(st, "PAR_NCAPL", ncapl)
    # L44
    objinv = rpt_param(st, "COEF_OBJINV")
    ncapm = _rm_vals(st, "PAR_NCAPM")
    for (k, _) in ncapM.values
        k in rtp || continue
        m, o = gv(ncapM, k), gv(objinv, k)
        iszero(m * o) || _sf_assign!(ncapm, k, m / o)
    end
    return _rm_put!(st, "PAR_NCAPM", ncapm)
end

"""
    rptmisc_com!(st) -> st

"Commodities":

```
L50  PAR_COMPRDL(R,T,C,S) \$= VAR_COMPRD.L(R,T,C,S);
L51  PAR_COMPRDM(R,T,C,S) \$= VAR_COMPRD.M(R,T,C,S)*R_DF(R,T);
L52  PAR_COMNETL(R,T,C,S) \$= VAR_COMNET.L(R,T,C,S);
L53  PAR_COMNETM(R,T,C,S) \$= VAR_COMNET.M(R,T,C,S)*R_DF(R,T);
L54  OPTION AGR < COM_AGG;
L55  AGG_OUT(R,T,C,S)\$(RTCS_VARC(R,T,C,S)\$AGR(R,C)) =
L56    SUM(RTC(R,T,COM)\$COM_AGG(RTC,C),COM_AGG(RTC,C) *
L57       SUM(RTCS_VARC(RTC,TS)\$RS_FR(R,S,TS),RS_FR(R,S,TS)*(1+RTCS_FR(R,T,COM,S,TS)) *
L58         (VAR_COMNET.L(RTC,TS)\$RC_AGP(R,COM,'LO') + VAR_COMPRD.L(RTC,TS)\$RC_AGP(R,COM,'FX'))));
L59  OPTION CLEAR=AGR;
L62  PAR_COMBALEM(R,T,C,S) \$= EQG_COMBAL.M(R,T,C,S)*R_DF(R,T);
L63  PAR_COMBALEM(R,T,C,S) \$= EQE_COMBAL.M(R,T,C,S)*R_DF(R,T);
L64  PAR_PEAKM(R,T,CG,S)   \$= EQ_PEAK.M(R,T,CG,S)*R_DF(R,T);
L65  \$IF %1==S %1PAR_COMBALGM(%2RTC,S) \$= EQG_COMBAL.L(RTC,S);
```

- L54: AGR(R,C) from COM_AGG(REG,ALLYEAR,COM,COM): the match runs from the right, so C is the
  last index of COM_AGG, the commodity aggregated into (G26, G45).
- L55-58: a plain `=` over RTCS_VARC with (r,c) in AGR: a sum of zero removes the record. The
  outer sum runs in RTC's order, the inner in RTCS_VARC's.
- L65 is not run (`%1` is empty; the file header).

# GAMS: rptmisc.rpt L46-65, v4.9.8
"""
function rptmisc_com!(st::ReportState)
    R, T, C, S, CG, COM = _rl_members(st, "R"), _rl_members(st, "T"), _rl_members(st, "C"), _rl_members(st, "S"), _rl_members(st, "CG"), _rl_members(st, "COM")
    rdf = rpt_param(st, "R_DF")
    ok(k) = (k[1],) in R && (k[2],) in T && (k[3],) in C && (k[4],) in S
    prdL, netL = rpt_level(st, "VAR_COMPRD"), rpt_level(st, "VAR_COMNET")
    # L50-53
    for (name, src, withdf) in (("PAR_COMPRDL", prdL, false), ("PAR_COMPRDM", rpt_marginal(st, "VAR_COMPRD"), true),
                                ("PAR_COMNETL", netL, false), ("PAR_COMNETM", rpt_marginal(st, "VAR_COMNET"), true))
        out = _rm_vals(st, name)
        for (k, _) in src.values
            ok(k) || continue
            _sf_dassign!(out, k, withdf ? gv(src, k) * gv(rdf, (k[1], k[2])) : gv(src, k))
        end
        _rm_put!(st, name, out)
    end
    # L54-59
    agg = rpt_param(st, "COM_AGG")
    agr = Set{NTuple{2,String}}((k[1], k[4]) for k in agg.keys if haskey(agg, k))
    if !isempty(agr)
        rtc, varc = rpt_set(st, "RTC"), rpt_set(st, "RTCS_VARC")
        rs_fr, rtcs_fr, agp = rpt_param(st, "RS_FR"), rpt_param(st, "RTCS_FR"), rpt_set(st, "RC_AGP")
        lo, fx = rpt_spelling(st, "LO"), rpt_spelling(st, "FX")
        coms = Dict{NTuple{3,String},Vector{String}}()                            # COM_AGG(R,T,COM,C) by (r,t,c), com in RTC's order
        for k in agg.keys
            r, t, com, c = k
            (haskey(agg, k) && (com,) in COM && (r, t, com) in rtc) && push!(get!(coms, (r, t, c), String[]), com)
        end
        tss = Dict{NTuple{3,String},Vector{String}}()                             # RTCS_VARC(R,T,COM,TS) by (r,t,com)
        for (r, t, com, ts) in varc.keys
            (ts,) in S && push!(get!(tss, (r, t, com), String[]), ts)
        end
        out = _rm_vals(st, "AGG_OUT")
        for k in varc.keys
            r, t, c, s = k
            (ok(k) && (r, c) in agr) || continue
            x = GZERO
            for com in get(coms, (r, t, c), String[])
                y = GZERO
                for ts in get(tss, (r, t, com), String[])
                    haskey(rs_fr, (r, s, ts)) || continue
                    y += gv(rs_fr, (r, s, ts)) * (GNum(1.0) + gv(rtcs_fr, (r, t, com, s, ts))) *
                         (gif(gv(netL, (r, t, com, ts)), (r, com, lo) in agp) + gif(gv(prdL, (r, t, com, ts)), (r, com, fx) in agp))
                end
                x += gv(agg, (r, t, com, c)) * y
            end
            _sf_assign!(out, k, x)
        end
        _rm_put!(st, "AGG_OUT", out)
    end
    rpt_clear!(st, "AGR")
    # L62-64
    balem = _rm_vals(st, "PAR_COMBALEM")
    for eq in ("EQG_COMBAL", "EQE_COMBAL")
        em = rpt_marginal(st, eq)
        for (k, _) in em.values
            ok(k) && _sf_dassign!(balem, k, gv(em, k) * gv(rdf, (k[1], k[2])))
        end
    end
    _rm_put!(st, "PAR_COMBALEM", balem)
    peakm = _rm_vals(st, "PAR_PEAKM")
    em = rpt_marginal(st, "EQ_PEAK")
    for (k, _) in em.values
        ((k[1],) in R && (k[2],) in T && (k[3],) in CG && (k[4],) in S) && _sf_dassign!(peakm, k, gv(em, k) * gv(rdf, (k[1], k[2])))
    end
    return _rm_put!(st, "PAR_PEAKM", peakm)
end

"""
    rptmisc_flo!(st) -> st

"Process flows":

```
L70  OPTION CLEAR=UNCD1,CLEAR=RTP_CAPYR,CLEAR=F_INOUT;
L71  F_INOUT(R,V,T,P,C,'IN')\$COEF_ICOM(R,V,T,P,C) = COEF_ICOM(R,V,T,P,C) * RTP_CAPVL(R,V,P);
L72  F_INOUT(R,V(LL),T,P,C,'OUT')\$COEF_OCOM(R,V,T,P,C) = COEF_OCOM(R,V,T,P,C) * RTP_CAPVL(R,V,P) +
L73    SUM(VNTRT(V,TT(LL+MIN(VN2T(V,T),RVPRL(R,V,P)))), -COEF_OCOM(R,V,T,P,C) * VAR_SCAP.L(R,V,TT,P) + COEF_RCOM(R,V,T,P,C)*VAR_RCAP.L(R,V,TT,P))\$RCAP_OCAP(R,V,P,C);
L74  F_INOUT(RTP_CPTYR(R,V,T,P),C,IO)\$NCAP_COM(R,V,P,C,IO) = F_INOUT(R,V,T,P,C,IO) +
L75    (RTP_CAPVL(R,V,P)-COEF_CAP(R,V,T,P)) * COEF_CPT(R,V,T,P) * NCAP_COM(R,V,P,C,IO) * (1+COEF_CIO(R,V,T,P,C,IO));
L76  F_INOUTS(R,V,T,P,C,ANNUAL(S),IO)\$F_INOUT(R,V,T,P,C,IO) = F_INOUTS(R,V,T,P,C,S,IO)+F_INOUT(R,V,T,P,C,IO);
L79  F_IN(R,V,T,P,C,S)\$TOP(R,P,C,'IN')   \$= PAR_FLO(R,V,T,P,C,S);
L80  F_IN(R,V,T,P,C,S)                   \$= PAR_IRE(R,V,T,P,C,S,'EXP');
L81  F_IN(R,V,T,P,C,S)\$RPCS_VAR(R,P,C,S) \$= VAR_SIN.L(R,V,T,P,C,S);
L82  F_IN(R,V,T,P,C,S)\$F_INOUTS(R,V,T,P,C,S,'IN') = F_IN(R,V,T,P,C,S)+F_INOUTS(R,V,T,P,C,S,'IN');
L84  PAR_FLO(R,V,T,P,C,S)\$RPCS_VAR(R,P,C,S)  \$= VAR_SOUT.L(R,V,T,P,C,S)*STG_EFF(R,V,P);
L85  F_OUT(R,V,T,P,C,S)\$TOP(R,P,C,'OUT') \$= PAR_FLO(R,V,T,P,C,S);
L86  F_OUT(R,V,T,P,C,S)                  \$= PAR_IRE(R,V,T,P,C,S,'IMP');
L87  F_OUT(R,V,T,P,C,S)\$F_INOUTS(R,V,T,P,C,S,'OUT') = F_OUT(R,V,T,P,C,S)+F_INOUTS(R,V,T,P,C,S,'OUT');
```

- L71-75: the flows tied to capacity (investment, decommissioning, and the commodity flows of
  NCAP_COM), from RTP_CAPVL as rpt_obj.rpt L12 left it and COEF_CAP as L36 left it.
- L73: the sum has at most one term: TT is the year `MIN(VN2T(V,T),RVPRL(R,V,P))` places after
  v in ALLYEAR (a lead by a number, G29), when that year is a milestone year and (v,tt) is in
  VNTRT. The whole sum is under `\$RCAP_OCAP(R,V,P,C)`.
- L76 adds them, at ANNUAL, to F_INOUTS (sol_ire.rpt L19 wrote the auxiliary flows of trade).
- L79-82 and L85-87: F_IN and F_OUT from the flows of TOP, the trade flows (exports in, imports
  out), the storage flows, and F_INOUTS; each `\$=` over the last, then the sum of L82 and L87.
- L84 finishes PAR_FLO: the storage output flows, VAR_SOUT.L times STG_EFF.
- The indices filter: r in R, v in V, t in T, p in P, c in C, s in ALL_TS, io in IO.

# GAMS: rptmisc.rpt L67-87, v4.9.8
"""
function rptmisc_flo!(st::ReportState)
    R, V, T, P = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P")
    C, S, IO, TT = _rl_members(st, "C"), _rl_members(st, "S"), _rl_members(st, "IO"), _rl_members(st, "TT")
    inl, outl, imp, expl = rpt_spelling(st, "IN"), rpt_spelling(st, "OUT"), rpt_spelling(st, "IMP"), rpt_spelling(st, "EXP")
    one = GNum(1.0)
    # L70
    rpt_clear!(st, "UNCD1")
    rpt_clear!(st, "RTP_CAPYR")
    finout = Dict{NTuple{6,String},Float64}()
    capvl = rpt_param(st, "RTP_CAPVL")
    ok5(k) = (k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P && (k[5],) in C
    # L71
    icom = rpt_param(st, "COEF_ICOM")
    for (k, _) in icom.values
        ok5(k) || continue
        r, v, t, p, c = k
        _sf_assign!(finout, (r, v, t, p, c, inl), gv(icom, k) * gv(capvl, (r, v, p)))
    end
    # L72-73
    ocom = rpt_param(st, "COEF_OCOM")
    if !isempty(ocom.values)
        rcom, ocap = rpt_param(st, "COEF_RCOM"), rpt_param(st, "RCAP_OCAP")
        vn2t, rvprl, vntrt = rpt_param(st, "VN2T"), rpt_param(st, "RVPRL"), rpt_set(st, "VNTRT")
        scapL, rcapL = rpt_level(st, "VAR_SCAP"), rpt_level(st, "VAR_RCAP")
        ll = [k[1] for k in rpt_set(st, "LL").keys]
        pos = Dict(y => i for (i, y) in enumerate(ll))
        for (k, _) in ocom.values
            ok5(k) || continue
            r, v, t, p, c = k
            x = gv(ocom, k) * gv(capvl, (r, v, p))
            if haskey(ocap, (r, v, p, c))
                i = pos[v] + glead(gmin(gv(vn2t, (v, t)), gv(rvprl, (r, v, p))).v)
                if 1 <= i <= length(ll) && (ll[i],) in TT && (v, ll[i]) in vntrt
                    tt = ll[i]
                    x += -gv(ocom, k) * gv(scapL, (r, v, tt, p)) + gv(rcom, k) * gv(rcapL, (r, v, tt, p))
                end
            end
            _sf_assign!(finout, (r, v, t, p, c, outl), x)
        end
    end
    # L74-75
    ncom = rpt_param(st, "NCAP_COM")
    if !isempty(ncom.values)
        cpt, cio, coef_cap = rpt_param(st, "COEF_CPT"), rpt_param(st, "COEF_CIO"), rpt_param(st, "COEF_CAP")
        by = Dict{NTuple{3,String},Vector{NTuple{2,String}}}()                    # NCAP_COM(R,V,P,C,IO) by (r,v,p)
        for k in ncom.keys
            (haskey(ncom, k) && (k[4],) in C && (k[5],) in IO) && push!(get!(by, (k[1], k[2], k[3]), NTuple{2,String}[]), (k[4], k[5]))
        end
        for (r, v, t, p) in rpt_set(st, "RTP_CPTYR").keys
            ((r,) in R && (v,) in V && (t,) in T && (p,) in P) || continue
            for (c, io) in get(by, (r, v, p), NTuple{2,String}[])
                k = (r, v, t, p, c, io)
                x = _sf_gv(finout, k) + (gv(capvl, (r, v, p)) - gv(coef_cap, (r, v, t, p))) * gv(cpt, (r, v, t, p)) *
                                        gv(ncom, (r, v, p, c, io)) * (one + gv(cio, k))
                _sf_assign!(finout, k, x)
            end
        end
    end
    _rm_put!(st, "F_INOUT", finout)
    # L76
    inouts = _rm_vals(st, "F_INOUTS")
    for (annual,) in rpt_set(st, "ANNUAL").keys, (k, _) in finout
        r, v, t, p, c, io = k
        ks = (r, v, t, p, c, annual, io)
        _sf_assign!(inouts, ks, _sf_gv(inouts, ks) + _sf_gv(finout, k))
    end
    _rm_put!(st, "F_INOUTS", inouts)
    # L79-87
    top, rpcs = rpt_set(st, "TOP"), rpt_set(st, "RPCS_VAR")
    ok6(k) = ok5(k) && (k[6],) in S
    par_flo = _rm_vals(st, "PAR_FLO")
    par_ire = rpt_param(st, "PAR_IRE")
    sinL, soutL, eff = rpt_level(st, "VAR_SIN"), rpt_level(st, "VAR_SOUT"), rpt_param(st, "STG_EFF")
    f_in = _rm_vals(st, "F_IN")
    for (k, x) in par_flo                                                         # L79
        (ok6(k) && (k[1], k[4], k[5], inl) in top) && (f_in[k] = x)
    end
    for (k, x) in par_ire.values                                                  # L80
        k6 = (k[1], k[2], k[3], k[4], k[5], k[6])
        (k[7] == expl && ok6(k6)) && (f_in[k6] = x)
    end
    for (k, x) in sinL.values                                                     # L81
        (ok6(k) && (k[1], k[4], k[5], k[6]) in rpcs) && (f_in[k] = x)
    end
    for (k, _) in inouts                                                          # L82
        k[7] == inl || continue
        k6 = (k[1], k[2], k[3], k[4], k[5], k[6])
        ok6(k6) && _sf_assign!(f_in, k6, _sf_gv(f_in, k6) + _sf_gv(inouts, k))
    end
    _rm_put!(st, "F_IN", f_in)
    for (k, _) in soutL.values                                                    # L84
        (ok6(k) && (k[1], k[4], k[5], k[6]) in rpcs) || continue
        _sf_dassign!(par_flo, k, gv(soutL, k) * gv(eff, (k[1], k[2], k[4])))
    end
    _rm_put!(st, "PAR_FLO", par_flo)
    f_out = _rm_vals(st, "F_OUT")
    for (k, x) in par_flo                                                         # L85
        (ok6(k) && (k[1], k[4], k[5], outl) in top) && (f_out[k] = x)
    end
    for (k, x) in par_ire.values                                                  # L86
        k6 = (k[1], k[2], k[3], k[4], k[5], k[6])
        (k[7] == imp && ok6(k6)) && (f_out[k6] = x)
    end
    for (k, _) in inouts                                                          # L87
        k[7] == outl || continue
        k6 = (k[1], k[2], k[3], k[4], k[5], k[6])
        ok6(k6) && _sf_assign!(f_out, k6, _sf_gv(f_out, k6) + _sf_gv(inouts, k))
    end
    return _rm_put!(st, "F_OUT", f_out)
end

"""
    rptmisc_filter!(st) -> st

"Filter out small values if requested":

```
L90   IF(SUM(UC_GRPTYPE\$RPT_OPT(UC_GRPTYPE,'9'),1),RPT_OPT(UC_GRPTYPE,'9')\$(RPT_OPT(UC_GRPTYPE,'9')>.1)=0;
L91     Z=RPT_OPT('ACT','9'); IF(Z>0,PAR_ACTL(R,V,T,P,S)\$((PAR_ACTL(R,V,T,P,S)<Z)\$PAR_ACTL(R,V,T,P,S))=0);
L92     Z=RPT_OPT('CAP','9');
L93     IF(Z>0,PAR_CAPL(RTP)\$((PAR_CAPL(RTP)<Z)\$PAR_CAPL(RTP))=0;
L94            PAR_PASTI(RTP(R,T,P),'¤')\$((ABS(PAR_PASTI(RTP,'¤'))<Z)\$PAR_PASTI(RTP,'¤'))=0);
L95     Z=RPT_OPT('NCAP','9');IF(Z>0,PAR_NCAPL(RTP)\$((PAR_NCAPL(RTP)<Z)\$PAR_NCAPL(RTP))=0);
L96     Z=RPT_OPT('FLO','9');
L97     IF(Z>0,F_OUT(R,V,T,P,C,S)\$((ABS(F_OUT(R,V,T,P,C,S))<Z)\$F_OUT(R,V,T,P,C,S)) = 0;
L98            F_IN(R,V,T,P,C,S)\$((ABS(F_IN(R,V,T,P,C,S))<Z)\$F_IN(R,V,T,P,C,S)) = 0));
L99     Z=RPT_OPT('COMPRD','9'); IF(Z>0,PAR_COMPRDL(R,T,C,S)\$((ABS(PAR_COMPRDL(R,T,C,S))<Z)\$PAR_COMPRDL(R,T,C,S))=0);
L100    Z=RPT_OPT('COMNET','9'); IF(Z>0,PAR_COMNETL(R,T,C,S)\$((ABS(PAR_COMNETL(R,T,C,S))<Z)\$PAR_COMNETL(R,T,C,S))=0);
```

- The IF of L90 is closed by the second `)` of L98: L91-98 run only when some member of
  UC_GRPTYPE has an option 9; L99 and L100 run always.
- L90 changes RPT_OPT: an option 9 above 0.1 of a member of UC_GRPTYPE is removed, so the
  filter then does nothing for it. COMPRD and COMNET are members of UC_GRPTYPE.
- L91, L93, L95 compare the value itself (a negative value is removed too); L94 and L97-100 its
  absolute value. An EPS record is below any positive Z and is removed.

# GAMS: rptmisc.rpt L88-100, v4.9.8
"""
function rptmisc_filter!(st::ReportState)
    nine = rpt_spelling(st, "9")
    opt = _rm_vals(st, "RPT_OPT")
    grp = [k[1] for k in rpt_set(st, "UC_GRPTYPE").keys]
    R, V, T, P, C, S = _rl_members(st, "R"), _rl_members(st, "V"), _rl_members(st, "T"), _rl_members(st, "P"), _rl_members(st, "C"), _rl_members(st, "S")
    rtp = rpt_set(st, "RTP")
    function drop!(name, z, keep_sign::Bool, inset)
        d = _rm_vals(st, name)
        n = length(d)
        for (k, x) in collect(d)
            (inset(k) && (keep_sign ? x : abs(x)) < z) && delete!(d, k)
        end
        length(d) == n || _rm_put!(st, name, d)
        return nothing
    end
    z9(item) = get(opt, (rpt_spelling(st, item), nine), 0.0)
    ok6(k) = (k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P && (k[5],) in C && (k[6],) in S
    ok4(k) = (k[1],) in R && (k[2],) in T && (k[3],) in C && (k[4],) in S
    if any(g -> haskey(opt, (g, nine)), grp)                                      # L90
        for g in grp
            get(opt, (g, nine), 0.0) > 0.1 && delete!(opt, (g, nine))
        end
        _rm_put!(st, "RPT_OPT", opt)
        z = z9("ACT")                                                             # L91
        z > 0 && drop!("PAR_ACTL", z, true, k -> (k[1],) in R && (k[2],) in V && (k[3],) in T && (k[4],) in P && (k[5],) in S)
        z = z9("CAP")                                                             # L92-94
        if z > 0
            drop!("PAR_CAPL", z, true, k -> k in rtp)
            ret = rpt_set(st, "PASTCV").keys[2][1]
            drop!("PAR_PASTI", z, false, k -> k[4] == ret && (k[1], k[2], k[3]) in rtp && (k[1],) in R && (k[2],) in T && (k[3],) in P)
        end
        z = z9("NCAP")                                                            # L95
        z > 0 && drop!("PAR_NCAPL", z, true, k -> k in rtp)
        z = z9("FLO")                                                             # L96-98
        if z > 0
            drop!("F_OUT", z, false, ok6)
            drop!("F_IN", z, false, ok6)
        end
    end
    z = z9("COMPRD")                                                              # L99
    z > 0 && drop!("PAR_COMPRDL", z, false, ok4)
    z = z9("COMNET")                                                              # L100
    z > 0 && drop!("PAR_COMNETL", z, false, ok4)
    return st
end

"""
    rptmisc_tsopt!(st) -> st

"If power levels or fall-back to ANNUAL is requested, set reporting at com_TS", its first lines:

```
L103  UNCD1(U2(COM_TYPE))\$RPT_OPT(U2,'3')=YES;
L104  UNCD1(U2(NRG_TYPE))\$RPT_OPT(U2,'1')=YES;
L105  UNCD1(U2(NRG_TYPE))\$RPT_OPT(U2,'3')=YES;
L106  RPT_OPT('FLO','1')\$CARD(UNCD1)=YES;
L107  MY_TS(S) = ORD(S) EQ CARD(S);
L108  OPTION CLEAR=RTP_CAPVL,CLEAR=RVTPC,CLEAR=F_INOUTS,CLEAR=RCS;
```

- L103-105: UNCD1 (cleared at L70) gets the commodity types with an option 3 and the energy
  types with an option 1 or 3. L106: with any, RPT_OPT FLO.1 becomes 1.
- L107: MY_TS becomes the last member of ALL_TS alone.
- L108 clears F_INOUTS, which sol_ire.rpt L19 and L76 filled.

# GAMS: rptmisc.rpt L101-108, v4.9.8
"""
function rptmisc_tsopt!(st::ReportState)
    opt = _rm_vals(st, "RPT_OPT")
    one, three = rpt_spelling(st, "1"), rpt_spelling(st, "3")
    uncd1 = Set(rpt_set(st, "UNCD1").keys)
    for (u,) in rpt_set(st, "COM_TYPE").keys
        haskey(opt, (u, three)) && push!(uncd1, (u,))                             # L103
    end
    for (u,) in rpt_set(st, "NRG_TYPE").keys
        (haskey(opt, (u, one)) || haskey(opt, (u, three))) && push!(uncd1, (u,))  # L104-105
    end
    _rm_putset!(st, "UNCD1", uncd1)
    if !isempty(uncd1)                                                            # L106
        opt[(rpt_spelling(st, "FLO"), one)] = 1.0
        _rm_put!(st, "RPT_OPT", opt)
    end
    ts = rpt_set(st, "ALL_TS").keys                                               # L107
    _rm_putset!(st, "MY_TS", isempty(ts) ? Set{Tuple{String}}() : Set([ts[end]]))
    for name in ("RTP_CAPVL", "RVTPC", "F_INOUTS", "RCS")                         # L108
        rpt_clear!(st, name)
    end
    return st
end

"""
    rptmisc_part1!(st) -> st

rptmisc.rpt L11-108 with `%1`, `%2` and `%3` empty (the file header), in GAMS's order:
`rptmisc_rdf!` (L11), `rptmisc_act!` (L13-24), `rptmisc_cap!` (L26-44), `rptmisc_com!` (L46-65),
`rptmisc_flo!` (L67-87), `rptmisc_filter!` (L88-100), `rptmisc_tsopt!` (L101-108).

What it leaves for L109-163 (part 2): PAR_COMPRDL (L128, L133, L144, L147), PAR_COMNETL and
VAR_COMNET.L (L145-148), and, when a timeslice option is set (RCS not empty, L113-116), F_IN and
F_OUT (L118-127).

Refused: the state of a run with %STAGES% YES, where rptmisc.rpt is included with the prefix S
(rptmain.stc L95 with a SOW index, and rptlite.rpt L156 from rptmain.stc L123, whose fourth
argument NO jumps from rptlite.rpt L11 to REPORT). It is known by SW_UNPB, which only rptmain.stc
declares (L16; rptmain.mod L32 includes rptmain.stc under %STAGES% YES). The other calls of
rptlite.rpt with the prefix S (rptmain.stc L24 and L115, solve.stc L14) never reach L156: SOLVEDA
is 1 there, so L10 does not shift, `%3` is empty and L134 (`\$IF "%3%SOLVEDA%%3"=="1" \$EXIT`)
leaves the file. Read from the source, not run on TIMES. A run file that sets SOLVEDA to 1
itself (not YES) reaches L156 with the prefix S from rptmain.mod L26, without SW_UNPB: whether
this step runs there is the caller's (M1.6 change 18), as for `rptlite!`.

# GAMS: rptmisc.rpt L11-108, v4.9.8
"""
function rptmisc_part1!(st::ReportState)
    rpt_has(st, "SW_UNPB") &&
        throw(ArgumentError("rptmisc.rpt as included for a stochastic run (rptmain.stc L95; the prefix S and a " *
                            "SOW index; SW_UNPB of rptmain.stc L16 is declared) is not translated"))
    rptmisc_rdf!(st)
    rptmisc_act!(st)
    rptmisc_cap!(st)
    rptmisc_com!(st)
    rptmisc_flo!(st)
    rptmisc_filter!(st)
    rptmisc_tsopt!(st)
    return st
end

"""
    RPTMISC_STEP_1

The entry of `rptmisc_part1!` for `RPT_STEPS` (src/report/rpt_state.jl): after the steps of
rpt_obj.rpt and cost_ann.rpt (rptlite.rpt L149, L153), before part 2. Not pushed there by this
file: the managing session lists the steps, in GAMS's order.

# GAMS: rptmisc.rpt L11-108, v4.9.8
"""
const RPTMISC_STEP_1 = ("rptmisc_1", "rptmisc.rpt L11-108", rptmisc_part1!)
