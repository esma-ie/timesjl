# M1.5 change 12: fillvint.gms with its four arguments, the run option VINTOPT 1 (weighted vintaged
# attributes), $BATINCLUDEd twice by prep_ext.vda and five times by preppm.mod. Without arguments (its
# initialization, L13-20, for every run) it is `fillvint_init!` (preppm.jl).
#
# GAMS: fillvint.gms L22-35; prep_ext.vda L42-43; preppm.mod L245-251, v4.9.8.
#
# An attribute of a vintaged process holds, for the vintage of period T, the value of the year T itself. The
# capacity a period's vintage stands for is built over the years since the milestone before T, so with
# VINTOPT 1 the value at T becomes an average of those at T and at V, the model year LEAD(T) before T, with
# weight PASTSUM(R,T,P) on T.
#
# PASTSUM is made once, by the first call that finds it empty (L24): the one for VDA_FLOP (prep_ext.vda
# L42), so from NCAP_ILED and NCAP_TLIFE as they are before prep_ext.vda L66-67 and L82 change them. It is in
# GAMS's state at the prep checkpoint, is read by preppm.mod's calls after it, and is cleared at preppm.mod L251.

"""
    vintopt1(tm) -> Bool

`\$IF %VINTOPT%==1`, as prep_ext.vda L42-43 and preppm.mod L245 test it: the text 1, blanks around it apart
(G119; a value of the run with quotes of its own is stopped by `controls_unported`).

# GAMS: prep_ext.vda L42-43; preppm.mod L245, v4.9.8
"""
vintopt1(tm) = strip(gswitch(tm, "VINTOPT", "")) == "1"

"""
    fillvint!(st, name, pre, post) -> st

fillvint.gms with the arguments of one `\$BATINCLUDE fillvint` call: `name` (%1), the control indices `pre`
(%2) and `post` (%3). The name of the write cache (%4) has no effect here: it is filled and cleared in the call.

    IF(CARD(PASTSUM)=0,                                                                           (L24)
      PASTSUM(RTP(R,T,P))\$PRC_VINT(R,P) =                                                         (L25-27)
        MIN(1,(MAX(YEARVAL(T)-(LEAD(T)-1)/2,B(T)+MAX(NCAP_ILED(RTP),(D(T)+NCAP_ILED(RTP)-NCAP_TLIFE(RTP))/2)) -
               (YEARVAL(T)-LEAD(T))) / LEAD(T)));
    TRACKP(PRC_VINT) = YES;                                                                       (L28)
    \$IF DEFINED PRC_SIMV TRACKP(PRC_SIMV) = NO;                                                   (L29)
    LOOP((T(LL),V(LL-LEAD(LL))),                                                                  (L31)
      %4(%2,%3,T)\$(%1(%2,T,%3)\$TRACKP(R,P)) = %1(%2,T,%3)*PASTSUM(R,T,P)+%1(%2,V,%3)*(1-PASTSUM(R,T,P)));
    %1(%2,T,%3) \$= %4(%2,%3,T);                                                                   (L33)
    OPTION CLEAR=%4,CLEAR=TRACKP;                                                                 (L34)

- V is the element LEAD(T) before T in ALLYEAR, where that is a model year (G29, G90); a period without one
  keeps its values.
- The averages go to the cache and into the attribute only after the loop, so each uses the values before
  the call, at V too.
- A process in PRC_VINT whose RTP lacks T has no PASTSUM, which then counts as 0: the value at T becomes the
  one at V (`RVP` holds such records only for the lagged years of fillvint.gms L18).
- Without a record at V, its value counts as 0 (D77 in docs/discrepancies.md); where the average is
  0, L33 leaves the value at T (G24).
- NCAP_TLIFE is the user's, before its default (ppmain.mod's comes later): 0 where there is none.
- A PRC_SIMV that is not DEFINED is empty here, and L29 then takes nothing out.

# GAMS: fillvint.gms L22-35, v4.9.8
"""
function fillvint!(st::InterpState, name::AbstractString, pre::AbstractString, post::AbstractString)
    tm = st.tm
    fpre, fpost = ctlsets(st, pre), ctlsets(st, post)
    fs = vcat(fpre, Union{Nothing,Set{String}}[nothing], fpost)
    yi = length(fpre) + 1
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    LEAD = gvalues(tm, "LEAD", 1)
    vint = gset(tm, "PRC_VINT").members
    # L24-27: IF(CARD(PASTSUM)=0, PASTSUM(RTP(R,T,P))$PRC_VINT(R,P) = ...)
    pastsum = gvalues(tm, "PASTSUM", 3)
    if isempty(pastsum)
        iled, tlife = gvalues(tm, "NCAP_ILED", 3), gvalues(tm, "NCAP_TLIFE", 3)
        B, D = gvalues(tm, "B", 1), gvalues(tm, "D", 1)
        tset = Set(T)
        for k in gset(tm, "RTP").keys
            (k[2] in tset && (k[1], k[3]) in vint) || continue
            gassign!(pastsum, k, fillvint_weight(gyear(st.ax.yearval[k[2]]), gv(LEAD, (k[2],)), gv(B, (k[2],)), gv(D, (k[2],)),
                                                 gv(iled, k), gv(tlife, k)))
        end
        gput!(tm, "PASTSUM", pastsum)
    end
    # L28-29: TRACKP(PRC_VINT) = YES; TRACKP(PRC_SIMV) = NO
    trackp = union!(gmembers(tm, "TRACKP", 2), vint)
    setdiff!(trackp, gmembers(tm, "PRC_SIMV", 2))
    # L31-33: the averages into the cache, then into the attribute
    P = gvalues(tm, name, length(fs))
    _fillvint!(st, P, fs, yi, T, LEAD, pastsum, trackp)
    gput!(tm, name, P)
    # L34: OPTION CLEAR=%4,CLEAR=TRACKP
    gput!(tm, "TRACKP", Set{NTuple{2,String}}())
    return st
end

"""
    fillvint_weight(y, lead, b, d, iled, tlife) -> GNum

The weight PASTSUM(R,T,P) of the value at T, from YEARVAL(T), LEAD(T), B(T), D(T) and the process's NCAP_ILED
and NCAP_TLIFE at T. The point in time it measures, from V (0) to T (1), is the middle of the years after V up
to T or, when later, the start of the period plus the lead time, or plus half of what the period, with the
lead time, has beyond the technical life; no later than T.

# GAMS: fillvint.gms L26-27, v4.9.8
"""
function fillvint_weight(y::GNum, lead::GNum, b::GNum, d::GNum, iled::GNum, tlife::GNum)
    at = gmax(y - (lead - GNum(1.0)) / GNum(2.0), b + gmax(iled, (d + iled - tlife) / GNum(2.0)))
    return gmin(GNum(1.0), (at - (y - lead)) / lead)
end

# fillvint.gms L31-33 on the values P of the attribute, the year at position yi, R and P at yi-1 and yi+1
function _fillvint!(st::InterpState, P::Dict{NTuple{N,String},Float64}, fs, yi, T, LEAD, pastsum, trackp) where {N}
    modl = gset(st.tm, "MODLYEAR").members
    prev = Dict{String,String}()                               # V(LL-LEAD(LL)) by T(LL)
    for t in T
        v = lead(st.ax, t, -glead(gv(LEAD, (t,)).v))
        (v !== nothing && (v,) in modl) && (prev[t] = v)
    end
    C = Dict{NTuple{N,String},Float64}()                       # %4, the write cache
    for k in keys(P)
        t = k[yi]
        (haskey(prev, t) && (k[yi-1], k[yi+1]) in trackp && passes(k, fs)) || continue
        w = gv(pastsum, (k[yi-1], t, k[yi+1]))
        gassign!(C, k, gv(P, k) * w + gv(P, Base.setindex(k, prev[t], yi)) * (GNum(1.0) - w))
    end
    foreach(((k, _),) -> gassign!(P, k, gv(C, k)), C)          # L33: `$=`, an EPS average included
    return P
end
