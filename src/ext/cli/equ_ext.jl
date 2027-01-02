# M1.7 change 8: the variables, equations, bounds and the user-constraint term of the climate extension.
#
# GAMS: mod_vars.cli L10-26 (maindrv.mod L78), equ_ext.cli L16-110 (L80, before equ_ext.vda), mod_ext.cli L9-13
# (L84: the rows of a model with CLI), uc_cli.mod L17-43 (equserco.mod L101), v4.9.8.
#
# The text macros without STAGES (equ_ext.cli L15-16; SW_NOTAGS, setglobs.gms L348): %EQ% EQ, %VAR%, %VART% and
# %VARTT% VAR, %SWTD%, %SEND%, %SWTS% and %SWT% nothing, %SWO% ",'1'", %CPAR% CM_MAXC(LL,CG). A stochastic run is refused
# (`cli_unported`). An index of a row's domain controls the set of that name in the row: in EQ_CLICONC
# `CM_EMIS(CM_KIND)` makes CM_EMIS the row's gas (G48).

"The variable families of mod_vars.cli L10-13, v4.9.8 (POSITIVE VARIABLES)."
const CLI_VARS = VariableSpec[
    VariableSpec("VAR_CLITOT", ["CM_ITEM", "LL"], true, "Total emissions or forcing by milestone year", 11),
    VariableSpec("VAR_CLIBOX", ["CM_ITEM", "CM_BOX", "LL"], true, "Quantities in the climate reservoirs", 12),
]

"""
    mod_vars_cli!(tm) -> tm

Declare VAR_CLITOT and VAR_CLIBOX after the families of mod_vars.mod in a CLI run; nothing in another run.

# GAMS: mod_vars.cli L10-13 (maindrv.mod L78), v4.9.8
"""
function mod_vars_cli!(tm)
    cli_yes(tm) || return tm
    for spec in CLI_VARS
        u = uppercase(spec.name)
        haskey(tm.vars.families, u) && continue
        tm.vars.families[u] = VarFamily(spec)
        push!(tm.vars.order, u)
    end
    return tm
end

"""
    bnd_cli!(bt, tm) -> bt

Emissions may be negative, and the forcing too:

    %VAR%_CLITOT.LO(CM_VAR,LL %SOW%)\$CM_LED(LL) = MIN(-15,CM_BEMI(CM_VAR,LL));            (L25)
    %VAR%_CLITOT.LO(CM_VAR('FORCING'),LL%SOW%)\$CM_LED(LL) = -2;                          (L26)

# GAMS: mod_vars.cli L25-26, v4.9.8
"""
function bnd_cli!(bt::BoundTable, tm::TimesModel)
    cli_yes(tm) || return bt
    mod_vars_cli!(tm)
    bemi = gparam_opt(tm.data, "CM_BEMI", 2)
    for (y,) in gparam_opt(tm.data, "CM_LED", 1).keys, (v,) in gset(tm, "CM_HISTS").keys
        x = uppercase(v) == "FORCING" ? GNum(-2) : gmin(GNum(-15), gv(bemi, (v, y)))
        setbound!(bt, tm, "VAR_CLITOT", (v, y), :lo, x)
    end
    return bt
end

"The climate sets and parameters of the equations, read once per model."
function cli_context(tm::TimesModel)
    get!(tm.cache, "CLI_CONTEXT") do
        d = tm.data
        S1(n) = Set(k[1] for k in gset(tm, n).keys)
        hists = S1("CM_HISTS")
        groups(name, N, key, keep) = (out = Dict{Any,Vector{NTuple{N,String}}}();
            foreach(k -> keep(k) && push!(get!(() -> NTuple{N,String}[], out, key(k)), k), gset(tm, name).keys); out)
        (; hists, emis=S1("CM_EMIS"), kind=S1("CM_KIND"), tkind=S1("CM_TKIND"), atmap=gset(tm, "CM_ATMAP"),
           # CM_BOXMAP(K,CM_VAR,BOX): by K, and by (K,BOX)
           box_k=groups("CM_BOXMAP", 3, k -> k[1], k -> k[2] in hists), box_kb=groups("CM_BOXMAP", 3, k -> (k[1], k[3]), k -> k[2] in hists),
           forc=groups("CM_FORCMAP", 2, k -> k[1], k -> true), coup=groups("CM_COUPMAP", 3, k -> (k[1], k[3]), k -> k[2] in hists),
           ppm=gparam(tm, "CM_PPM"), phi=gparam_opt(d, "CM_PHI", 3), stat0=gparam_opt(d, "CM_STAT0", 2),
           aa=gparam_opt(d, "CM_AA", 5), bb=gparam_opt(d, "CM_BB", 4), cc=gparam_opt(d, "CM_CC", 4),
           couple=gparam_opt(d, "CM_COUPLE", 4), led=gparam_opt(d, "CM_LED", 1), maxc=gparam_opt(d, "CM_MAXC", 2),
           linfor=gparam_opt(d, "CM_LINFOR", 3))
    end
end

const _NOBOX = NTuple{3,String}[]

"""
    eq_cli!(tm) -> Int

The rows of equ_ext.cli, in the order of mod_ext.cli; 0 without CLI. Each `%EQ%_X` is EQ_X.

    EQ_CLITOT(CM_TKIND,SUPERYR(T,LL))\$CM_LED(LL)..                                               (L20-30)
      SUM((RTCS_VARC(R,T,C,S),CG(CM_EMIS(CM_TKIND)))\$CM_GHGMAP(R,C,CG),
        VAR_COMNET(R,T,C,S)*CM_GHGMAP(R,C,CG)*CM_EVAR(CM_TKIND,LL))\$CM_PPM(CM_TKIND) + CM_BEMI(CM_TKIND,LL) +
      SUM(CM_FORCMAP(CM_TKIND,CM_EMIS)\$(NOT CM_EMIS(CM_TKIND)),CM_LINFOR(LL,CM_EMIS,'FX') +
        CM_LINFOR(LL,CM_EMIS,'N')/CM_PPM(CM_EMIS)*SUM(CM_BOXMAP(CM_EMIS,CM_VAR,CM_BOX)\$CM_PHI(CM_EMIS,CM_BOX,CM_EMIS),VAR_CLIBOX(CM_VAR,CM_BOX,LL))) +
      SUM(CM_FORCMAP(CM_TKIND,CM_VAR(CG))\$(NOT CM_EMIS(CM_VAR)),CM_MAXC(LL,CG)) + SUM(SAMEAS('FORCING',CM_TKIND),CM_EXOFORC(LL))
      =E= VAR_CLITOT(CM_TKIND,LL);

    EQ_CLICONC(CM_CONC(CM_EMIS(CM_KIND),CM_BOX),T)..                                              (L33-46)
      SUM(CM_BOXMAP(CM_KIND,CM_VAR,CM_BUCK),CM_AA(CM_KIND,T,'1',CM_BOX,CM_BUCK)*VAR_CLIBOX(CM_VAR,CM_BUCK,T-1)) +
      CM_CC(CM_KIND,T,'1',CM_BOX)*VAR_CLITOT(CM_KIND,T-1) + CM_BB(CM_KIND,T,'1',CM_BOX)*VAR_CLITOT(CM_KIND,T) +
      SUM(CM_COUPMAP(CM_EMIS,CM_VAR,CM_BOX),CM_COUPLE(CM_VAR,T,CM_EMIS,'N')*CM_COUPLE(CM_VAR,T,CM_EMIS,'ATM')*
        (CM_BB(CM_KIND,T,'1','ATM')*VAR_CLIBOX(CM_VAR,'ATM',T) + CM_CC(CM_KIND,T,'1','ATM')*VAR_CLIBOX(CM_VAR,'ATM',T-1))) +
      SUM(CM_BOXMAP(CM_KIND,CM_HISTS,CM_BUCK)\$CM_AA(...),CM_AA(...)*CM_STAT0(CM_KIND,CM_BUCK))\$(ORD(T)=1)
      =E= SUM(CM_BOXMAP(CM_KIND,CM_VAR,CM_BOX),VAR_CLIBOX(CM_VAR,CM_BOX,T));

    EQ_CLITEMP(CM_CONC(CM_KIND('FORCING'),CM_BOX),T)..  the same without the coupling               (L49-59)

    EQ_CLIBEOH(CM_CONC(CM_KIND,CM_BOX),SUPERYR(T,LL))\$((NOT MILESTONYR(LL))\$CM_LED(LL))..           (L62-77)
      the same with LL for T and the year CM_LED(LL) before it for T-1, without the coupling and the start values;

    EQ_CLIMAX(LL,CM_HISTS(CG))\$CM_MAXC(LL,CG).. `eq_climax!`                                      (L81-110)

# GAMS: equ_ext.cli L16-77, mod_ext.cli L9-13, v4.9.8
"""
function eq_cli!(tm::TimesModel)
    cli_yes(tm) || return 0
    mod_vars_cli!(tm)
    d = tm.data
    x = cli_context(tm)
    T = cli_labels(tm, "MILESTONYR")
    tpos = Dict(t => i for (i, t) in enumerate(T))
    ax = YearAxis(tm)
    superyr = gset(tm, "SUPERYR")
    ghg, evar, bemi = gparam_opt(d, "CM_GHGMAP", 3), gparam_opt(d, "CM_EVAR", 2), gparam_opt(d, "CM_BEMI", 2)
    exo = gparam_opt(d, "CM_EXOFORC", 1)
    ghg_of = Dict{String,Dict{NTuple{2,String},GNum}}()                 # CG => (R,C) => CM_GHGMAP
    for k in ghg.keys
        get!(() -> Dict{NTuple{2,String},GNum}(), ghg_of, k[3])[(k[1], k[2])] = gv(ghg, k)
    end
    varc_t = indexby(gset(tm, "RTCS_VARC"), (2,))
    n = 0
    row!(name, key, lhs, rhs) = gconstraint!(tm, name, key, "E", lhs, rhs) === nothing || (n += 1)

    # --- EQ_CLITOT (L20-30) ---------------------------------------------------------------------------
    for (k,) in gset(tm, "CM_TKIND").keys, (t, y) in superyr.keys
        haskey(x.led, (y,)) || continue
        lhs = JuMP.AffExpr(0.0)
        if k in x.emis && haskey(x.ppm, (k,))
            f = get(ghg_of, k, Dict{NTuple{2,String},GNum}())
            e = gv(evar, (k, y))
            for (r, _, c, s) in get(varc_t, (t,), NTuple{4,String}[])
                haskey(f, (r, c)) && addterm!(lhs, f[(r, c)] * e, tm, "VAR_COMNET", r, t, c, s)
            end
        end
        addconst!(lhs, gv(bemi, (k, y)))
        for (_, e) in get(x.forc, k, NTuple{2,String}[])
            if e in x.emis
                k in x.emis && continue
                addconst!(lhs, gv(x.linfor, (y, e, "FX")))
                f = gv(x.linfor, (y, e, "N")) / gv(x.ppm, (e,))
                for (_, v, b) in get(x.box_k, e, _NOBOX)
                    haskey(x.phi, (e, b, e)) && addterm!(lhs, f, tm, "VAR_CLIBOX", v, b, y)
                end
            elseif e in x.hists
                addconst!(lhs, gv(x.maxc, (y, e)))
            end
        end
        k == "FORCING" && addconst!(lhs, gv(exo, (y,)))
        row!("EQ_CLITOT", (k, t, y), lhs, addterm!(JuMP.AffExpr(0.0), GNum(1), tm, "VAR_CLITOT", k, y))
    end

    # the state of the year `prev` carried to `y`, and the emissions or forcing of both years
    function carry!(lhs, k, box, y, prev)
        if prev !== nothing
            for (_, v, b) in get(x.box_k, k, _NOBOX)
                addterm!(lhs, gv(x.aa, (k, y, "1", box, b)), tm, "VAR_CLIBOX", v, b, prev)
            end
            addterm!(lhs, gv(x.cc, (k, y, "1", box)), tm, "VAR_CLITOT", k, prev)
        end
        addterm!(lhs, gv(x.bb, (k, y, "1", box)), tm, "VAR_CLITOT", k, y)
        return lhs
    end
    start!(lhs, k, box, t) = for (_, _, b) in get(x.box_k, k, _NOBOX)
        addconst!(lhs, gv(x.aa, (k, t, "1", box, b)) * gv(x.stat0, (k, b)))
    end
    function boxes(k, box, y)
        rhs = JuMP.AffExpr(0.0)
        foreach(((_, v, b),) -> addterm!(rhs, GNum(1), tm, "VAR_CLIBOX", v, b, y), get(x.box_kb, (k, box), _NOBOX))
        return rhs
    end
    conc = gset(tm, "CM_CONC").keys

    # --- EQ_CLICONC (L33-46) ---------------------------------------------------------------------------
    for (k, box) in conc, (i, t) in enumerate(T)
        (k in x.emis && k in x.kind) || continue
        prev = i == 1 ? nothing : T[i-1]
        lhs = carry!(JuMP.AffExpr(0.0), k, box, t, prev)
        for (_, v, _) in get(x.coup, (k, box), _NOBOX)                   # L39-41
            f = gv(x.couple, (v, t, k, "N")) * gv(x.couple, (v, t, k, "ATM"))
            addterm!(lhs, f * gv(x.bb, (k, t, "1", "ATM")), tm, "VAR_CLIBOX", v, "ATM", t)
            prev === nothing || addterm!(lhs, f * gv(x.cc, (k, t, "1", "ATM")), tm, "VAR_CLIBOX", v, "ATM", prev)
        end
        i == 1 && start!(lhs, k, box, t)
        row!("EQ_CLICONC", (k, box, t), lhs, boxes(k, box, t))
    end

    # --- EQ_CLITEMP (L49-59) ---------------------------------------------------------------------------
    for (k, box) in conc, (i, t) in enumerate(T)
        (k == "FORCING" && k in x.kind) || continue
        lhs = carry!(JuMP.AffExpr(0.0), k, box, t, i == 1 ? nothing : T[i-1])
        i == 1 && start!(lhs, k, box, t)
        row!("EQ_CLITEMP", (k, box, t), lhs, boxes(k, box, t))
    end

    # --- EQ_CLIBEOH (L62-77) ---------------------------------------------------------------------------
    for (k, box) in conc, (t, y) in superyr.keys
        (k in x.kind && !haskey(tpos, y) && haskey(x.led, (y,))) || continue
        prev = lead(ax, y, glead(-gv(x.led, (y,)).v))                    # YEAR(LL-CM_LED(LL)): no such year, no term
        lhs = JuMP.AffExpr(0.0)
        prev === nothing || carry!(lhs, k, box, y, prev)
        row!("EQ_CLIBEOH", (k, box, t, y), lhs, boxes(k, box, y))
    end
    return n + eq_climax!(tm)
end

"""
    eq_climax!(tm) -> Int

The limits on a concentration, the temperature, a forcing or the emissions of a year:

    EQ_CLIMAX(LL,CM_HISTS(CG))\$CM_MAXC(LL,CG)..
      SUM((SUPERYR(YK(T,LL)),PRET(T,TT)),                                                            (L82)
        SUM(CM_BOXMAP(CM_EMIS,CM_VAR,CM_BOX)\$(CM_ATMAP(CM_EMIS,CM_HISTS)*CM_PHI(CM_EMIS,CM_BOX,CM_EMIS)),    (L84-86)
          (X(T) + (X(TT)-X(T))*(YEARVAL(T)-YEARVAL(LL))/LEAD(T))/CM_PPM(CM_EMIS))\$(NOT CM_TKIND(CM_HISTS)) +
        SUM(CM_BOXMAP('FORCING',CM_VAR,'ATM')\$CM_ATMAP('FORCING',CM_HISTS), ...) +                     (L88-92)
        SUM(CM_TKIND(CM_HISTS)\$(SUM(CM_FORCMAP(CM_TKIND,CM_EMIS),1)\$(NOT CM_EMIS(CM_HISTS))), ...)) +  (L94-96)
      SUM((CM_EMIS(CM_HISTS),PERIODYR(T,EOHYEARS(LL))),VAR_CLITOT(CM_HISTS,T))                         (L98)
        (with OBJ LIN: SUM((CM_EMIS(CM_HISTS),TPULSEYR(T,LL)),TPULSE(T,LL)*VAR_CLITOT(CM_EMIS,T)))      (L99)
      + SUM(SUPERYR(T,LL)\$(NOT YK(T,LL)), the same quantities at LL itself)                            (L102-106)
      =L= CM_MAXC(LL,CG)\$(SUM(CM_ATMAP(CM_KIND,CM_HISTS),YES)+CM_TKIND(CM_HISTS));                     (L110)

Between two milestone years the quantity is on the straight line between them (PRET(T,TT): TT is the period before T),
so a limit in the first period, which has none before it, has no term of L82-96. A reservoir counts where CM_PHI is
EPS too, as it is for the upper box of CH4 and N2O (coef_ext.cli L65).

# GAMS: equ_ext.cli L81-110, v4.9.8
"""
function eq_climax!(tm::TimesModel)
    x = cli_context(tm)
    d = tm.data
    isempty(x.maxc.keys) && return 0
    yv = gparam(tm, "YEARVAL")
    LEAD = gparam(tm, "LEAD")
    YK, eohyears = gset(tm, "YK"), gset(tm, "EOHYEARS")
    sup_y = indexby(gset(tm, "SUPERYR"), (2,))
    pret_t = indexby(gset(tm, "PRET"), (1,))
    linobj = uppercase(strip(gswitch(tm, "OBJ", ""))) == "LIN"           # $IFI %OBJ%==LIN
    per_y = indexby(gset(tm, linobj ? "TPULSEYR" : "PERIODYR"), (2,))
    pulse = gparam_opt(d, "TPULSE", 2)
    milestones = gset(tm, "MILESTONYR")
    no2 = NTuple{2,String}[]
    one_ = GNum(1)
    n = 0
    for h in cli_labels(tm, "CM_HISTS")
        # the columns behind the limit, as (family, key before the year, divisor)
        cols = Tuple{String,Tuple,GNum}[]
        if !(h in x.tkind)
            for (e, v, b) in gset(tm, "CM_BOXMAP").keys
                (e in x.emis && v in x.hists && (e, h) in x.atmap && haskey(x.phi, (e, b, e))) || continue
                push!(cols, ("VAR_CLIBOX", (v, b), gv(x.ppm, (e,))))
            end
        end
        if ("FORCING", h) in x.atmap
            foreach(((_, v, b),) -> b == "ATM" && push!(cols, ("VAR_CLIBOX", (v, b), one_)), get(x.box_k, "FORCING", _NOBOX))
        end
        if h in x.tkind && !(h in x.emis) && any(k -> k[2] in x.emis, get(x.forc, h, no2))
            push!(cols, ("VAR_CLITOT", (h,), one_))
        end
        capped = h in x.tkind || any(k -> k[2] == h && k[1] in x.kind, x.atmap.keys)
        for (y, g) in x.maxc.keys
            g == h || continue
            lhs = JuMP.AffExpr(0.0)
            for (t, _) in get(sup_y, (y,), no2)
                if (t, y) in YK                                          # L82-96
                    for (_, tt) in get(pret_t, (t,), no2)
                        w = (gv(yv, (t,)) - gv(yv, (y,))) / gv(LEAD, (t,))
                        for (fam, key, p) in cols
                            addterm!(lhs, (one_ - w) / p, tm, fam, key..., t)
                            addterm!(lhs, w / p, tm, fam, key..., tt)
                        end
                    end
                else                                                     # L102-106
                    foreach(((fam, key, p),) -> addterm!(lhs, one_ / p, tm, fam, key..., y), cols)
                end
            end
            if h in x.emis                                               # L98-99
                for (t, _) in get(per_y, (y,), no2)
                    (t,) in milestones || continue
                    if linobj
                        addterm!(lhs, gv(pulse, (t, y)), tm, "VAR_CLITOT", h, t)
                    elseif (y,) in eohyears
                        addterm!(lhs, one_, tm, "VAR_CLITOT", h, t)
                    end
                end
            end
            rhs = addconst!(JuMP.AffExpr(0.0), gif(gv(x.maxc, (y, h)), capped))
            gconstraint!(tm, "EQ_CLIMAX", (y, h), "L", lhs, rhs) === nothing || (n += 1)
        end
    end
    return n
end

"""
    uc_cli!(expr, tm, n, r, tt; side, k0, lagt, tc) -> expr

The climate term of a dynamic user constraint in the RHS direction, for one region, side and pair of periods: TT of
the variables (`tt`), LL of the coefficient (`tc`); `k0` is UC_SIGN(SIDE), `lagt` is -LEAD(T).

    SUM(CM_VAR\$UC_CLI(UC_N,SIDE,R,LL,CM_VAR), UC_CLI(UC_N,SIDE,R,LL,CM_VAR) *
      (VAR_CLITOT(CM_VAR,TT)\$CM_KIND(CM_VAR) +
       SUM(CM_BOXMAP(CM_KIND,CM_VAR,CM_BOX)\$(NOT CM_ATMAP(CM_KIND,CM_VAR)\$CM_EMIS(CM_KIND)),VAR_CLIBOX(CM_VAR,CM_BOX,TT)) +
       SUM(CM_BOXMAP(CM_EMIS,CM_HISTS,CM_BOX)\$(CM_PHI(CM_EMIS,CM_BOX,CM_EMIS)\$CM_ATMAP(CM_EMIS,CM_VAR)),
           VAR_CLIBOX(CM_VAR,CM_BOX,TT)/CM_PPM(CM_EMIS))\$(NOT CM_TKIND(CM_VAR))) *
      PROD(UC_ATTR(R,UC_N,SIDE,'CLI','GROWTH'),POWER(ABS(UC_CLI(UC_N,SIDE,R,LL,CM_VAR)),-LEAD(T)*UC_SIGN(SIDE)-1)) *
      PROD(UC_ATTR(R,UC_N,SIDE,'CLI','PERIOD'),FPD(TT)))

The last SUM runs over CM_HISTS but names VAR_CLIBOX(CM_VAR,...): a term on a concentration (CO2-PPM) reads the column
VAR_CLIBOX(CO2-PPM,ATM,TT), which no climate equation has, not the reservoir CO2-ATM. Translated as written.
The caller includes it once per timeslice of the constraint (the `%6` of equserco.mod), as GAMS does.

# GAMS: uc_cli.mod L17-43; equserco.mod L101, v4.9.8
"""
function uc_cli!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, tt::String; side, k0, lagt, tc)
    mod_vars_cli!(tm)
    x, c = uc_context(tm), cli_context(tm)
    by = get!(() -> indexby(gparam(tm, "UC_CLI"), (1, 2, 3, 4)), tm.cache, "UC_CLI/nsry")
    for k in get(by, (n, side, r, tc), NTuple{5,String}[])
        v = k[5]
        v in c.hists || continue
        coef = gv(gparam(tm, "UC_CLI"), k)
        f = k0 * coef * _uc_growth(x, r, n, side, "CLI", coef, lagt)
        _uc_has(x, r, n, side, "CLI", "PERIOD") && (f *= gv(x.fpd, (tt,)))
        v in c.kind && addterm!(expr, f, tm, "VAR_CLITOT", v, tt)
        for (e, h, b) in gset(tm, "CM_BOXMAP").keys
            if h == v && e in c.kind && !((e, v) in c.atmap && e in c.emis)
                addterm!(expr, f, tm, "VAR_CLIBOX", v, b, tt)
            end
            if !(v in c.tkind) && h in c.hists && e in c.emis && (e, v) in c.atmap && haskey(c.phi, (e, b, e))
                addterm!(expr, f / gv(c.ppm, (e,)), tm, "VAR_CLIBOX", v, b, tt)
            end
        end
    end
    return expr
end
