# M1.7 change 8: the coefficients of the climate extension, coef_ext.cli.
#
# GAMS: coef_ext.cli L15-219 (maindrv.mod L73, before coef_ext.vda), v4.9.8.
#
# Not translated, and refused (`cli_unported`): the lines under %STAGES% (L77, L87, L114-117, L184-185, L196-202).
# The entry `coef_ext.cli SLOPE` (L11) is that of forcupd.cli L22, which only preppm.msa L62 includes (MACRO MSA).
# Index sets as in ppm_ext.jl; CM_BUCK is CM_BOX, SOW holds '1' alone, FIL and MY_FIL are ALLYEAR, L is LIM
# (LO, UP, FX, N). `FOR(F = a TO b, ...)` leaves F one step past the last pass.

"""
    coef_ext_cli!(tm) -> tm

coef_ext.cli on the state after coefmain.mod:

- L15-32: CM_CALIB (1; with the control CM_CALIB B the years from the start of the first period to its milestone plus
  one; M: EPS) and CM_STAT0, the state of the reservoirs in the calibration year, which is CM_CALIB years before the
  first milestone. What the user gave in CM_STATS goes before CM_HISTORY.
- L35-51: the decay rates, the reservoirs of the user's gases, the coupled life times.
- L54-78: CM_PHI, and which of the gases, the forcing and the temperature are modelled (CM_KIND, CM_EMIS, CM_TKIND).
- L82-109: the years beyond the last period (CM_CONST EXT-EOH > 0): CM_LED is the number of years since the year before.
- L111-161: the transport matrices of every step, CM_AA (the state of the year before), CM_BB and CM_CC (the emissions
  or forcing of this and of the year before), by the recurrence of the yearly matrices CM_PHI and CM_SIG.
- L164-174: the commodity balances of the emissions, which years each period stands for (SUPERYR).
- L179-194: interpolation, and CO2 bounds given as a mass or as a forcing turned into ppm.
- L206-219: the linear forcing function of CO2, by the chord of the logarithm; the default exogenous forcing.

Three conditions read the value of a sum, not whether a record exists: L54 and L63 (`NOT SUM(..,CM_PHI)`) and L219
(`NOT SUM(T,CM_EXOFORC(T))`), where values that cancel count as none given. GAMS adds in set order with the EPS rules of
G6: EPS alone gives EPS, which is true, and so does an EPS after values that cancel, but not one before them. The
SUMs of L40, L41, L69, L71, L73, L76, L142 and the outer one of L78 add 1 per record; in L78 the two damage
quantities inside are added first.

# GAMS: coef_ext.cli L15-219, v4.9.8
"""
function coef_ext_cli!(tm)
    u = cli_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    d = tm.data
    register_uel!(d, "")
    allyear, T = cli_labels(tm, "ALLYEAR"), cli_labels(tm, "MILESTONYR")
    tset = Set(T)
    ax = YearAxis(tm)
    yv, pos = ax.yearval, ax.pos
    M, B = gparam(tm, "M"), gparam(tm, "B")
    LEAD = gparam(tm, "LEAD")
    miyr1 = cli_labels(tm, "MIYR_1")
    miyr_vl = gscalar(tm, "MIYR_VL")
    lims = cli_labels(tm, "LIM")
    boxes = [q for q in cli_labels(tm, "CM_Q") if (q,) in gset(tm, "CM_BOX")]
    boxset = Set(boxes)
    co2, forc = "CO2-GTC", "FORCING"
    one_ = GNum(1)
    const_ = gparam(tm, "CM_CONST")
    cst(n) = gv(const_, (n,))
    ppm = gparam(tm, "CM_PPM")
    hists = gset(tm, "CM_HISTS")
    histl = cli_labels(tm, "CM_HISTS")
    emis = gmembers(tm, "CM_EMIS", 1)
    emisl() = cli_sorted(tm, emis)
    putset1!(n, ys) = gput!(tm, n, Set{Tuple{String}}((y,) for y in ys))

    # --- calibration year and the state in it (L15-32) ------------------------------------------------
    calib = one_                                                        # L15
    ctl = uppercase(strip(gswitch(tm, "CM_CALIB", "")))
    if ctl == "B"                                                       # L16
        calib = sum((gv(M, (t,)) - gv(B, (t,)) for t in miyr1 if t in tset); init=GZERO) + one_
    elseif ctl == "M"                                                   # L17
        calib = GEPS
    end
    gput_scalar!(tm, "CM_CALIB", calib)
    calyear(y) = lead(ax, y, glead(-calib.v))
    fil = Set{String}(y for y in calyear.(miyr1) if y !== nothing)      # L20
    filv() = [y for y in allyear if y in fil]
    st = InterpState(tm)
    pad(n) = fill("", n)
    filparam!(st, "CM_HISTORY", "", "CM_HISTS", pad(6), allyear, filv())                       # L21
    stat0 = gvalues(tm, "CM_STAT0", 2)
    filter!(kv -> !((kv[1][1],) in hists && kv[1][2] in boxset), stat0)  # L23
    usubs = gmembers(tm, "CM_USUBS", 1)                                 # L24
    for v in histl
        (v,) in emis && v != co2 ? push!(usubs, (v,)) : delete!(usubs, (v,))
    end
    stats = gvalues(tm, "CM_STATS", 3)
    for (v, y, q) in keys(stats)                                        # L25
        ((v,) in hists && q in boxset) && (stat0[(v, q)] = 0.0)
    end
    hist = gparam(tm, "CM_HISTORY")
    boxmap = gmembers(tm, "CM_BOXMAP", 3)
    for (h, v, q) in gams_sort!(collect(boxmap), d)                     # L26-27
        ((h,) in hists && (v,) in hists && !haskey(stat0, (h, q))) || continue
        for y in allyear
            x = gv(hist, (y, v))
            iszero(x) || gassign!(stats, (h, y, q), x * gpower(gv(ppm, (h,)), (h,) in usubs ? -1 : 0))
        end
    end
    gput!(tm, "CM_STATS", stats)
    filparam!(st, "CM_STATS", "CM_HISTS,", "CM_BOX", pad(5), allyear, filv())                  # L28
    stats = gvalues(tm, "CM_STATS", 3)
    for m in miyr1                                                      # L30-31
        y = calyear(m)
        y === nothing && continue
        for h in histl, q in boxes
            gassign!(stat0, (h, q), gv(stats, (h, y, q)) * gpower(gv(ppm, (h,)), (h,) in usubs ? 1 : 0))
        end
    end
    filter!(kv -> !((kv[1][1],) in hists && kv[1][2] == "N"), stat0)    # L32
    s0(i, q) = gv(stat0, (i, q))

    # --- decay, reservoirs and coupling (L35-51) -------------------------------------------------------
    decay = gvalues(tm, "CM_DECAY", 2)
    dc(i, q) = gv(decay, (i, q))
    gassign!(decay, ("CH4-MT", "ATM"), cst("PHI-CH4"))                  # L35-36
    gassign!(decay, ("N2O-MT", "ATM"), cst("PHI-N2O"))
    atmap = gmembers(tm, "CM_ATMAP", 2)
    for (e,) in emis
        iszero(dc(e, "N")) || gassign!(decay, (e, "ATM"), dc(e, "N"))   # L37
        foreach(l -> delete!(decay, (e, l)), lims)                      # L38: CM_Q(L), the boxes UP, LO and N among them
        foreach(q -> iszero(s0(e, q)) || gassign!(decay, (e, q), dc(e, q) + GEPS), boxes)      # L39
    end
    hasat = Set(k[1] for k in atmap if (k[2],) in hists)                # L40
    foreach(((e,),) -> e in hasat || push!(atmap, (e, e)), emis)
    gput!(tm, "CM_ATMAP", atmap)
    for e in emisl()                                                    # L41
        any(k -> k[1] == e && (k[2],) in hists, boxmap) && continue
        for (e2, v) in collect(atmap), q in boxes
            (e2 == e && (v,) in hists && !iszero(dc(e, q))) && push!(boxmap, (e, v, q))
        end
    end
    for (v, e, q) in gmembers(tm, "CM_COUPMAP", 3)                      # L43-44
        (q == "ATM" && (v,) in hists && (e,) in emis && !iszero(s0(e, "UP"))) || continue
        gassign!(decay, (e, "N"), dc(e, "ATM"))
        push!(boxmap, (e, e, "N"))
    end
    gput!(tm, "CM_BOXMAP", boxmap)
    gput!(tm, "CM_DECAY", decay)
    gput!(tm, "CM_STAT0", stat0)
    couple = gvalues(tm, "CM_COUPLE", 4)
    cp(v, t, e, q) = gv(couple, (v, t, e, q))
    for k in [k for k in keys(couple) if k[4] == "ATM" && k[2] in tset && (k[1],) in hists && (k[3],) in emis]
        v, t, e, _ = k
        cp(v, t, e, "FX").v <= 0 && gassign!(couple, (v, t, e, "FX"), s0(e, "ATM") * dc(e, "ATM"))          # L46-47
        gassign!(couple, (v, t, e, "N"),                                                                  # L49-50
                 (cp(v, t, e, "FX") + s0(e, "UP") / s0(e, "LIFE")) * dc(e, "ATM") / gv(ppm, (v,)))
    end
    gput!(tm, "CM_COUPLE", couple)
    gput!(tm, "CM_COUPMAP", project(keys(couple), (3, 1, 4)))           # L51: OPTION CM_COUPMAP < CM_COUPLE: the coupled gas first now

    # --- the yearly matrices and the kinds of variable (L54-78) -------------------------------------------
    phi = gvalues(tm, "CM_PHI", 3)
    ph(i, a, b) = gv(phi, (i, a, b))
    nophi(i) = iszero(sum((ph(i, a, b) for a in boxes for b in boxes); init=GZERO))
    if nophi(co2)                                                       # L54-60
        for (a, b, n) in (("ATM", "UP", "PHI-UP-AT"), ("UP", "ATM", "PHI-AT-UP"), ("UP", "LO", "PHI-LO-UP"), ("LO", "UP", "PHI-UP-LO"))
            gassign!(phi, (co2, a, b), cst(n))
        end
    end
    for (e,) in usubs                                                   # L62-66: LOOP(CM_USUBS(CM_EMIS), ...)
        ((e,) in emis && nophi(e)) || continue
        foreach(q -> iszero(dc(e, q)) || gassign!(phi, (e, q, q), one_ - dc(e, q) + GEPS), boxes)
        gassign!(phi, (e, "UP", e), gif(GEPS, !iszero(s0(e, "UP"))))
    end
    hasphi = Set(k[1] for k in keys(phi) if k[2] in boxset && k[3] in boxset)
    kind = gmembers(tm, "CM_KIND", 1)
    foreach(v -> (v in hasphi && (v,) in emis) && push!(kind, (v,)), histl)                    # L69
    for v in histl                                                      # L70
        (v,) in kind && haskey(ppm, (v,)) ? push!(emis, (v,)) : delete!(emis, (v,))
    end
    maxc = gvalues(tm, "CM_MAXC", 2)
    capped = Set(k[2] for k in keys(maxc))
    setforc!(on) = on ? push!(kind, (forc,)) : delete!(kind, (forc,))
    setforc!("DELTA-ATM" in capped || length(emis) > 1)                 # L71
    isempty(gparam_opt(d, "UC_CLI", 5)) || setforc!(true)               # L72
    tkind = union!(gmembers(tm, "CM_TKIND", 1), kind)                   # L73
    forcmap = gmembers(tm, "CM_FORCMAP", 2)
    for (v, h) in forcmap
        ((v,) in hists && (h,) in hists && v in capped) && push!(tkind, (v,))
    end
    for v in histl                                                      # L74-75
        haskey(ppm, (v,)) || continue
        (v, v) in forcmap || push!(forcmap, ("FORC-KYO", v))
    end
    foreach(v -> haskey(ppm, (v,)) && push!(forcmap, (forc, v)), histl)
    grouped = Set(v for (v, e) in forcmap if (e,) in emis)              # L76
    filter!(k -> !((k[1],) in hists && (k[2],) in hists && k[2] in grouped && !((k[2],) in emis)), forcmap)
    if damage_on(tm) || dam_included(tm)                                # L78: $IF DEFINED DAM_COST, also with no record
        bqty, reg = gparam(tm, "DAM_BQTY"), gset(tm, "REG")
        any(k -> (k[1],) in reg && k[2] in (forc, "DELTA-ATM") && !iszero(gv(bqty, (k[1], forc)) + gv(bqty, (k[1], "DELTA-ATM"))),
            keys(bqty.values)) && setforc!(true)
    end
    for (n, s) in (("CM_USUBS", usubs), ("CM_KIND", kind), ("CM_EMIS", emis), ("CM_TKIND", tkind), ("CM_FORCMAP", forcmap))
        gput!(tm, n, s)
    end

    # --- the years beyond the end of the horizon (L82-109) -------------------------------------------------
    empty!(fil)                                                         # L82
    yr_vl, first_val = 0, cst("EXT-EOH")
    bemi, evar = gvalues(tm, "CM_BEMI", 2), gvalues(tm, "CM_EVAR", 2)
    if first_val.v > 0
        first_val = grnd(gmax(GNum(miyr_vl), first_val))                # L83
        for m in miyr1                                                  # L84
            st.F = first_val - GNum(yv[m])
            y = lead(ax, m, glead(st.F.v))
            y === nothing || push!(fil, y)
        end
        for (e,) in emis, y in fil                                      # L85
            bemi[(e, y)] = 0.0
            evar[(e, y)] = 1.0
        end
        f = maximum(pos[t] for t in T)                                  # L88
        st.F = GNum(f)
        maxcm = gvalues(tm, "CM_MAXC_M", 2)
        foreach(((y, i),) -> (i,) in hists && (maxcm[(i, y)] = 0.0), keys(maxc))
        gput!(tm, "CM_MAXC_M", maxcm)
        for y in allyear, v in histl                                    # L89-90
            (pos[y] > f && haskey(maxcm, (v, y))) || continue
            if (yv[y] > first_val.v || !((v,) in emis)) && yv[y] != 0
                yr_vl = pos[y]
                push!(fil, y)
            end
        end
        filter!(y -> pos[y] <= yr_vl, fil)                              # L91
        for (e,) in emis, y in fil                                      # L93-94
            yv[y] > first_val.v || continue
            (e,) in hists && gassign!(bemi, (e, y), gv(maxc, (y, e)))
            gassign!(evar, (e, y), gif(GEPS, !iszero(gv(bemi, (e, y)))))
        end
        my_f = grnd(gmax(one_, cst("BEOHMOD")))                         # L98
        st.MY_F = my_f
        for y in allyear                                                # L99
            (pos[y] < yr_vl && rem(yv[y], my_f.v) == 0) || continue
            pos[y] > f ? push!(fil, y) : delete!(fil, y)
        end
    end
    filter!(kv -> !((kv[1][2],) in emis && (kv[1][2],) in hists && yv[kv[1][1]] > miyr_vl), maxc)              # L101
    gput!(tm, "CM_MAXC", maxc)
    led = gvalues(tm, "CM_LED", 1)
    for y in filv()                                                     # L103
        st.Z = GNum(pos[y])
        gassign!(led, (y,), st.Z - st.F)
        st.F = st.Z
    end
    foreach(t -> gassign!(led, (t,), gv(LEAD, (t,))), T)                # L104
    foreach(m -> gassign!(led, (m,), calib), miyr1)
    gput!(tm, "CM_LED", led)
    gput!(tm, "PRET", union!(gmembers(tm, "PRET", 2), ((T[i], T[i-1]) for i in 2:length(T))))  # L105
    gput!(tm, "CM_BEMI", bemi)
    gput!(tm, "CM_EVAR", evar)
    st.FIRST_VAL = first_val
    filparam!(st, "CM_BEMI", "CM_EMIS,", "", pad(5), allyear, filv())   # L107-108
    filparam!(st, "CM_EVAR", "CM_EMIS,", "", pad(5), allyear, filv())
    evar = gvalues(tm, "CM_EVAR", 2)
    foreach(t -> foreach(((e,),) -> evar[(e, t)] = 1.0, emis), T)       # L109
    gput!(tm, "CM_EVAR", evar)

    # --- the matrices of the forcing and temperature boxes (L111-133) ----------------------------------------
    ledl = [y for y in allyear if haskey(led, (y,))]
    lv(y) = gv(led, (y,))
    AA, BB, CC = gvalues(tm, "CM_AA", 5), gvalues(tm, "CM_BB", 4), gvalues(tm, "CM_CC", 4)
    reset!(v) = for y in ledl
        for a in boxes, b in boxes
            gassign!(AA, (v, y, "1", a, b), gif(one_, a == b))
        end
        foreach(a -> delete!(BB, (v, y, "1", a)), boxes)
    end
    # one year of the recurrence: CM_AA times the yearly matrix
    function step!(v, y, mat)
        old = Dict((a, b) => gv(AA, (v, y, "1", a, b)) for a in boxes for b in boxes)
        for a in boxes, b in boxes
            gassign!(AA, (v, y, "1", a, b), sum((old[(a, q)] * mat(q, b) for q in boxes); init=GZERO))
        end
    end
    add!(X, v, y, a, x) = gassign!(X, (v, y, "1", a), gv(X, (v, y, "1", a)) + x)
    # IF(CNT, CNT=1; Z = CM_LED(LL); ELSE CNT=EPS; Z=CM_CALIB); FOR(F = 0 TO Z-1, MY_F = F/Z*CNT; ...)   (L128-132, L155-159)
    function linear!(v, y, in_, mat)
        iszero(st.CNT) ? ((st.CNT, st.Z) = (GEPS, calib)) : ((st.CNT, st.Z) = (one_, lv(y)))
        st.F = GZERO
        while st.F.v <= st.Z.v - 1
            st.MY_F = st.F / st.Z * st.CNT
            for a in boxes
                x = in_(v, y, a)
                add!(BB, v, y, a, (one_ - st.MY_F) * x)
                add!(CC, v, y, a, st.MY_F * x)
            end
            step!(v, y, mat)
            st.F += one_
        end
    end
    if (forc,) in kind
        sig1 = cst("SIGMA1")
        sg = Dict{NTuple{3,String},Float64}(gvalues(tm, "CM_SIG", 3))
        gassign!(sg, ("1", "ATM", "ATM"), one_ - sig1 * (cst("LAMBDA") + cst("SIGMA2")))       # L112-121
        gassign!(sg, ("1", "ATM", "LO"), sig1 * cst("SIGMA2"))
        gassign!(sg, ("1", "LO", "ATM"), cst("SIGMA3"))
        gassign!(sg, ("1", "LO", "LO"), one_ - cst("SIGMA3"))
        gput!(tm, "CM_SIG", sg)
        gput!(tm, "CM_SIG1", gassign!(gvalues(tm, "CM_SIG1", 1), ("1",), sig1))
        phi[(forc, "ATM", forc)] = 1.0                                  # L122
        reset!(forc)                                                    # L124-125
        st.CNT = GZERO
        foreach(y -> linear!(forc, y, (v, y, a) -> sig1 * gv(AA, (v, y, "1", a, "ATM")), (q, b) -> gv(sg, ("1", q, b))), ledl)
    end

    # --- the reservoirs with an equation, and the matrices of the emissions (L136-161) -------------------------
    gput!(tm, "CM_CONC", project(boxmap, (1, 3)))                       # L136
    old = copy(phi)
    for (k,) in kind, q in boxes                                        # L137
        haskey(old, (k, q, q)) && continue
        gassign!(phi, (k, q, q), gif(one_, !iszero(s0(k, q))) - sum((gv(old, (k, a, q)) for a in boxes if a != q); init=GZERO))
    end
    altobj3 = gscalar(tm, "ALTOBJ") == 3
    for v in emisl()
        (v,) in hists || continue                                       # L141: LOOP(CM_EMIS(CM_VAR), ...)
        haskey(phi, (v, "ATM", v)) || (phi[(v, "ATM", v)] = 1.0)        # L142
        reset!(v)                                                       # L143-144
        st.CNT = gif(one_, !altobj3)
        inp(v, y, a) = sum((ph(v, b, v) * gv(AA, (v, y, "1", a, b)) for b in boxes); init=GZERO)
        mat(q, b) = ph(v, q, b)
        altobj3 || for (i, t) in enumerate(T)                           # L146-152
            if i > 1
                st.MY_F, st.Z = gv(M, (t,)) - gv(B, (t,)) + one_, gv(LEAD, (t,))
            else
                st.MY_F = st.Z = calib
            end
            st.F = one_
            while st.F.v <= st.Z.v
                X = st.F.v <= st.MY_F.v ? BB : CC
                foreach(a -> add!(X, v, t, a, inp(v, t, a)), boxes)
                step!(v, t, mat)
                st.F += one_
            end
        end
        foreach(y -> (altobj3 || !(y in tset)) && linear!(v, y, inp, mat), ledl)               # L154-160
    end
    gput!(tm, "CM_PHI", phi)
    gput!(tm, "CM_AA", AA)
    gput!(tm, "CM_BB", BB)
    gput!(tm, "CM_CC", CC)

    # --- commodity balances and years (L164-174) ------------------------------------------------------------
    ghg = gvalues(tm, "CM_GHGMAP", 3)                                   # L164
    foreach(((k, x),) -> ghg[(k..., co2)] = x, collect(gvalues(tm, "CM_CO2GTC", 2)))
    gput!(tm, "CM_GHGMAP", ghg)
    used = Set((r, c) for (r, c, g) in keys(ghg) if (g,) in kind && (g,) in hists)             # L165-167
    if !isempty(used)
        rhs, rcs = gmembers(tm, "RHS_COMBAL", 4), gmembers(tm, "RCS_COMBAL", 5)
        for (r, t, c, s) in gset(tm, "RTCS_VARC").keys
            (t in tset && (r, c) in used) || continue
            push!(rhs, (r, t, c, s))
            push!(rcs, (r, t, c, s, "FX"))
        end
        gput!(tm, "RHS_COMBAL", rhs)
        gput!(tm, "RCS_COMBAL", rcs)
    end
    sup = gmembers(tm, "SUPERYR", 2)
    for (t, y) in gset(tm, "PERIODYR").keys                             # L170-171
        t in tset || continue
        if yv[y] <= yv[t]
            push!(sup, (t, y))
        else
            i = findfirst(==(t), T)
            i < length(T) && push!(sup, (T[i+1], y))
        end
    end
    for m in miyr1                                                      # L172: LOOP(MIYR_1(T++1), ...): T is the period before, in a circle
        i = findfirst(==(m), T)
        i === nothing && continue
        t = T[mod1(i - 1, length(T))]
        foreach(y -> yv[y] > gv(M, (t,)).v && push!(sup, (t, y)), allyear)
    end
    gput!(tm, "SUPERYR", sup)
    fil = Set(ledl)                                                     # L173-174
    my_fil = Set(cli_labels(tm, "Y"))
    foreach(y -> (yv[y] > miyr_vl && pos[y] <= yr_vl) && push!(my_fil, y), allyear)
    my_filv = [y for y in allyear if y in my_fil]
    putset1!("FIL", fil)
    putset1!("MY_FIL", my_fil)
    gput_scalar!(tm, "YR_VL", yr_vl)

    # --- interpolation and bounds (L179-194) ----------------------------------------------------------------
    datayear = [y for y in allyear if (y,) in gset(tm, "DATAYEAR")]
    filparam!(st, "CM_LINFOR", "", "CM_VAR,LIM", pad(5), datayear, filv())
    filparam!(st, "CM_MAXCO2C", "", "", pad(6), allyear, T; default=-1)
    filparam!(st, "CM_MAXC", "", "CG", pad(6), allyear, filv(); default=-1)
    filparam!(st, "CM_EXOFORC", "", "", pad(6), allyear, my_filv)
    filparam!(st, "UC_CLI", "UC_N,SIDE,R,", "CM_VAR", pad(3), datayear, T)
    maxc = gvalues(tm, "CM_MAXC", 2)
    maxco2c, exo = gparam(tm, "CM_MAXCO2C"), gvalues(tm, "CM_EXOFORC", 1)
    p2 = gv(ppm, (co2,))
    mx(y, i) = gv(maxc, (y, i))
    tighten!(y, x) = gassign!(maxc, (y, "CO2-PPM"), gmin(mx(y, "CO2-PPM") + gif(GNum(Inf), iszero(mx(y, "CO2-PPM"))), x))
    for y in allyear
        iszero(gv(maxco2c, (y,))) || tighten!(y, gv(maxco2c, (y,)) / p2)                                      # L188
        iszero(mx(y, "CO2-ATM")) || tighten!(y, mx(y, "CO2-ATM") * cst("CO2-PREIND") / p2)                    # L189
        (iszero(mx(y, forc)) || (forc,) in kind) ||                                                          # L190-192
            tighten!(y, cst("CO2-PREIND") / p2 * gexp((mx(y, forc) - gv(exo, (y,))) * GNum(log(2)) / cst("GAMMA")))
    end
    f = minimum(yv[t] for t in T)                                       # L194
    st.F = GNum(f)
    filter!(kv -> !(yv[kv[1][1]] < f), maxc)
    gput!(tm, "CM_MAXC", maxc)

    # --- the linear forcing function of CO2 (L206-219) --------------------------------------------------------
    if (forc,) in kind
        linfor = gvalues(tm, "CM_LINFOR", 3)
        lf(y, l) = gv(linfor, (y, co2, l))
        for (e, v) in gams_sort!(collect(atmap), d), y in ledl, l in lims                                    # L207
            x = gv(linfor, (y, v, l))
            ((e,) in emis && (v,) in hists && !iszero(x)) && gassign!(linfor, (y, e, l), x)
        end
        g, ln2 = cst("GAMMA"), GNum(log(2))
        for y in ledl
            for l in ("LO", "UP")                                       # L208
                x = gv(linfor, (y, "CO2-ATM", l))
                iszero(x) || gassign!(linfor, (y, co2, l), x * cst("CO2-PREIND") * (one_ / p2))
            end
            lo, up = lf(y, "LO"), lf(y, "UP")
            z = lo.v > 0 ? gmax(lo, (up - lo) / GNum(log(gmax(GNum(1.001), up / lo).v))) : GZERO              # L209-211
            gassign!(st.my_array, (y,), z)
            iszero(z) && continue
            gassign!(linfor, (y, co2, "N"), g / z / ln2)                # L212
            gassign!(linfor, (y, co2, "FX"),                            # L213-216
                     (g / ln2 * GNum(log((z * lo / gpower(cst("CO2-PREIND") / p2, 2)).v)) - lf(y, "N") * (z + lo)) / GNum(2))
        end
        gput!(tm, "CM_LINFOR", linfor)
    end
    if iszero(sum((gv(exo, (t,)) for t in T); init=GZERO))              # L219: NOT SUM(T,CM_EXOFORC(T)), the value: 0.5 and -0.5 are none
        foreach(y -> gassign!(exo, (y,), min(1.15, -0.1965 + 0.013465 * (yv[y] - 1995))), my_filv)
        gput!(tm, "CM_EXOFORC", exo)
    end
    put_interp_scratch!(st)
    return tm
end
