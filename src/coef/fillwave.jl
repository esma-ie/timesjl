# M1.5 change 13: the run option WAVER YES, fillwave.gms: PRC_RESID and COM_PROJ become averages over the
# years of each period, weighted by the discount factors of the years. coef_ext.vda includes the file twice,
# before it makes the capacity coefficients from PRC_RESID; the equations read COM_PROJ later.
#
# GAMS: fillwave.gms L8-21; coef_ext.vda L12-17, v4.9.8.
#
# The option also acts earlier, each time through `waver_yes`: init_ext.vda L60 puts PASTI in INT_DEFAULT
# (`init_ext_vda!`; ppmain.mod L200-207 and coef_alt.lin L68-69 read it), and prep_ext.vda L63 ends the
# interpolation of PRC_RESID (`prc_resid_vda!`).

"""
    waver_yes(tm) -> Bool

`\$IFI %WAVER%==YES`, as init_ext.vda L60, prep_ext.vda L63 and coef_ext.vda L14 (with NOT) test it: YES in any
case, blanks and tabs around it apart (`switch_yes`; G119; a value of the run with quotes of its own is stopped by `controls_unported`).

# GAMS: init_ext.vda L60; prep_ext.vda L63; coef_ext.vda L14, v4.9.8
"""
waver_yes(tm) = switch_yes(tm.switches, "WAVER")

"""
    fillwave!(tm, name, ctl, extrap, vda_disc) -> vda_disc

fillwave.gms with the arguments of one `\$BATINCLUDE fillwave` call: `name` (%1), the index `ctl` after the
year (%2) and `extrap` (%3, 0 or 1). `vda_disc` is VDA_DISC(R,ALLYEAR): empty for the first call, which fills it.

    \$ SET TMP OBJ_DISC(R,LL,CUR)/COEF_PVT(R,T)                                                     (L8)
    \$ IF '%CTST%'=='' \$SET TMP 1/D(T)                                                              (L9)
    SET REG_%2(REG,%2);                                                                           (L10)
    IF(CARD(VDA_DISC)=0, VDA_DISC(R,MIYR_1)=1;                                                    (L11)
      LOOP((G_RCUR(R,CUR),T(TT+1)), VDA_DISC(R,Y_EOH(LL))\$PERIODYR(T,LL)=%TMP%));
    OPTION REG_%2 <= %1; DONE=SMAX(T,M(T));                                                       (L12)
    LOOP(REG_%2(R,%2), OPTION CLEAR=FIL2;                                                         (L13)
      MY_ARRAY(DM_YEAR)=%1(R,DM_YEAR,%2); MY_F=0; Z=0;                                            (L14)
      LOOP(DM_YEAR(LL)\$MY_ARRAY(LL),                                                              (L16)
        LAST_VAL=MY_F; F=Z; MY_F=MY_ARRAY(LL); Z=YEARVAL(LL);                                     (L17)
        IF(LAST_VAL, FOR(CNT=F-Z+1 TO -1, FIL2(LL+CNT)=MY_F+(MY_F-LAST_VAL)/(Z-F)*CNT)));          (L18)
      IF(DONE=Z\$%3, FIL2(Y_EOH)\$(YEARVAL(Y_EOH)>Z)=MY_F);                                         (L19)
      %1(R,T,%2) = SUM(PERIODYR(T,Y_EOH(LL)),(MY_ARRAY(LL)+FIL2(LL))*VDA_DISC(R,LL)));            (L21)

- `T(TT+1)` is every period but the first. The first has the weight 1 at its milestone year and none at its
  other years, so its value is the one of that year.
- A region with several currencies in G_RCUR gets the weights of the last one; a region with none has only
  the record of L11's first statement, and its values at the later periods go.
- The weights of a period add up to 1 where COEF_PVT is the sum of OBJ_DISC over its years in one currency
  (coef_obj.mod L63-64), or with 1/D(T). They do not where %CTST% is `**EPS` (OBJ LIN, or ALT without OBLONG):
  coef_alt.lin L47 has made COEF_PVT again there, from the pulse years.
- The data are those of DM_YEAR, EPS records too (G3); a year outside DM_YEAR is not read from %1, but what
  MY_ARRAY held there on entry counts in the SUM. FIL2 is filled strictly between two data years.
- L19 reads `DONE=(Z\$%3)` (`\$` binds first): never for %3 = 0, where the right side is 0, and for %3 = 1 when
  the last data year is the largest M(T). Only then are the years after it filled, with the last value.
- L21 assigns every period: an average of 0 removes the record, an EPS one stays. Values at other years,
  the one at '0' included, stay as they are.
- The scalars, FIL2 and MY_ARRAY stay as the last pass leaves them; `FOR` leaves CNT at 0, one step past its
  end. REG_%2 is a new set that nothing clears.

# GAMS: fillwave.gms L8-21, v4.9.8
"""
function fillwave!(tm, name::AbstractString, ctl::AbstractString, extrap::Int, vda_disc::Dict{NTuple{2,String},Float64})
    st = InterpState(tm)
    ax, yv = st.ax, st.ax.yearval
    T = [k[1] for k in gset(tm, "MILESTONYR").keys]
    R = [k[1] for k in gset(tm, "REG").keys]
    # the years of PERIODYR(T,Y_EOH), by period in year order
    yeoh = gset(tm, "Y_EOH").members
    years = Dict{String,Vector{String}}(t => String[] for t in T)
    for (t, y) in gset(tm, "PERIODYR").keys
        (haskey(years, t) && (y,) in yeoh) && push!(years[t], y)
    end
    # L11: the weights of the years, for the first call (CARD(VDA_DISC)=0)
    if isempty(vda_disc)
        foreach(r -> foreach(y -> gassign!(vda_disc, (r, y), 1.0), st.miyr_1), R)
        bydur = ctst(tm) == ""                                    # L8-9: %TMP%
        disc, pvt, D = gparam(tm, "OBJ_DISC"), gparam(tm, "COEF_PVT"), gparam(tm, "D")
        for (r, cur) in gset(tm, "G_RCUR").keys, t in T[2:end], y in years[t]
            gassign!(vda_disc, (r, y), bydur ? GNum(1.0) / gv(D, (t,)) : gv(disc, (r, y, cur)) / gv(pvt, (r, t)))
        end
    end
    # L10, L12: REG_%2, the projection of %1 whatever its year, EPS records too (G26); DONE
    P = gvalues(tm, name, 3)
    rows = gams_sort!(unique((k[1], k[3]) for k in keys(P)), tm.data)
    gput!(tm, "REG_" * ctl, Set(rows))
    M = gparam(tm, "M")
    done = maximum(Float64(gv(M, (t,))) for t in T)
    gput!(tm, "DONE", gassign!(Dict{Tuple{},Float64}(), (), done))
    for (r, p) in rows
        # L13-14
        empty!(st.fil2)
        arr = row_array(st, P, (r, "0", p), 2)
        set_my_array!(st, arr)
        st.MY_F, st.Z = GZERO, GZERO
        # L16-18: the years between two data years, on the straight line
        for (ll, x) in arr
            st.LAST_VAL, st.F, st.MY_F, st.Z = st.MY_F, st.Z, x, gyear(yv[ll])
            iszero(st.LAST_VAL) && continue                       # IF(LAST_VAL, ...): EPS is true
            for cnt in Int(st.F.v - st.Z.v)+1:-1
                y = lead(ax, ll, cnt)
                y === nothing ||
                    gassign!(st.fil2, (y,), st.MY_F + (st.MY_F - st.LAST_VAL) / (st.Z - st.F) * gyear(cnt))
            end
            st.CNT = GZERO                                         # two data years are at least one year apart
        end
        # L19: IF(DONE=Z$%3, ...)
        if done == (extrap == 0 ? 0.0 : st.Z.v)
            for (y,) in yeoh
                yv[y] > st.Z.v && gassign!(st.fil2, (y,), st.MY_F)
            end
        end
        # L21: the weighted average of each period
        for t in T
            s = GZERO
            for y in years[t]
                s += (gv(st.my_array, (y,)) + gv(st.fil2, (y,))) * gv(vda_disc, (r, y))
            end
            gassign!(P, (r, t, p), s)
        end
    end
    gput!(tm, name, P)
    gput!(tm, "FIL2", st.fil2)
    put_interp_scratch!(st)
    return vda_disc
end
