# rpt_dam.mod L10-54 (TIMES v4.9.8): the damage report: the damage costs by commodity and period
# (CST_DAM, DAM_OBJ), by region and period (REG_ACOST 'DAM'), discounted by commodity (CST_PVC
# 'DAM'), and the damage items of the objective by region (REG_WOBJ 'DAM', 'DAS', 'DAM-EXT+').
# M1.6 change 16 (docs/m16-plan.md, "The changes", row 16).
#
# Where GAMS includes it. rptmain.mod L38, `$IF DEFINED DAM_COST $BATINCLUDE rpt_dam.%1`, after
# the reports of rptlite.rpt (rptmain.mod L26) and before the clean-up of solsetv.v3 (L48). So it
# reads VAR_COMNET.L as rptmisc.rpt L148 leaves it (`rptmisc_part2!`), and it overwrites RXX, which
# rptmisc.rpt L111 used. No line between L38 and the end of the reports of a run without
# extensions writes its results again, but solsetv.v3 L201-202, which move the items of REG_ACOST
# and REG_WOBJ to the labels with %SYSPREFIX% (empty here; M1.6 change 15).
# - Not reached under %SENSIS% YES (rptmain.mod L18) or with VAR_NTX defined (L21, MACRO MSA).
# - solve.stc L57, L87 and L126 and preppm.msa L60 include the file too: the stochastic runs and
#   MACRO MSA, not translated.
#
# `$IF DEFINED DAM_COST` is the test under which eqmain.mod L262 includes eqdamage.mod, and no
# line between the two gives DAM_COST its first data, so it is read from what eqdamage.mod L72
# leaves in the state: OBJDAM in OBV (`rpt_dam_on`; `dam_included` in src/model/eqdamage.jl is the
# same test of the model generator). It holds for a DAM_COST with records, with EPS records only
# (eqdamage.mod L28 has removed them by then) and with none at all (G125): then RXX is cleared
# and nothing else changes.
#
# %DAMAGE% is not tested in rpt_dam.mod. "Always report the accurate non-linear costs" (L15): the
# report computes the cost curve itself from the emissions (L22-39), whatever the model did:
# - not set (LP): the steps of EQ_OBJDAM cost VAR_OBJ.L(R,'OBJDAM',CUR); 'DAM' and 'DAS' share
#   that amount, and 'DAM-EXT+' is the non-linear cost less it (L54);
# - NLP: the same lines; the model itself is refused by TIMES.jl (`damage_unported`);
# - NO: VAR_OBJ has no OBJDAM record, its level is 0: 'DAM' and 'DAS' have no record, and the
#   whole cost is in 'DAM-EXT+'.
#
# The macros (L10-12): `%SWP%` and `%SW1%` are empty, or `S` and `'1',` when the run file itself
# sets SOLVEDA to 1 (the arguments `prefix` and `index2`, as in src/report/rptmisc_uc.jl;
# rptmain.mod L17 sets its 1 with `$SETLOCAL`, which an included file does not see, G62). %VAR%
# and %VART% are `VAR`, %SOW% and %SWS% are empty. Not translated: the form of %STAGES% YES (L12,
# L27, L41-42, L56; refused) and the climate lines L19-20 (`$IF %CLI%==YES`; refused).
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G6 (EPS
# arithmetic), G8 (a subset as an index), G12 (EPS in a comparison is 0), G13 and G61 (`x**y`:
# `gpow`; 0**0 is 1, a negative base is an execution error), G21 (MIN), G24 (an assignment of 0
# removes the record), G48 and G123 (where a division is evaluated; a parameter divisor gives the
# quotient), G135 (a bare tuple as an index is not restricted by the loop around it), G136 (where
# GAMS evaluates the other factor of a product whose first factor is absent).

"""
    rpt_dam_on(st) -> Bool

Whether rptmain.mod L38 includes rpt_dam.mod (`\$IF DEFINED DAM_COST`): OBJDAM is in OBV, which
eqdamage.mod L72 adds when eqmain.mod L262 includes that file under the same test (the head of
this file).

# GAMS: rptmain.mod L38; eqmain.mod L262, eqdamage.mod L72, v4.9.8
"""
rpt_dam_on(st::ReportState) = any(k -> label_key(k[1]) == "objdam", rpt_set(st, "OBV").keys)

"""
    _dam_curve_everywhere(params...) -> Bool

Whether GAMS evaluates the cost curve of rpt_dam.mod L28-38 also for the members of L25 where DAM_COST has
no record: when one of the parameters in the curve (`params`: the values of CST_DAM as L22 leaves it,
DAM_TVOC, DAM_SIZE, DAM_ELAST, DAM_TQTY) holds an EPS or an infinite entry, whatever its labels. An EPS in
DAM_COST itself has no such effect, and an EPS that was there and is gone has none. A member with an old
record of DAM_OBJ is evaluated in any case (`rpt_dam_cost!`).

The source does not say this; it is what GAMS 54.6.1 does (G136), run on 1 Jan 2027 with rpt_dam.mod itself
on small states. An NA entry has the same effect in GAMS; `rpt_param` refuses it.

The rule covers only which members are evaluated: GAMS's own errors on infinite values (infinity times 0 or
EPS, INF in a power) are not reproduced, and with INF in DAM_TQTY, DAM_TVOC or DAM_ELAST, 7 of 1,200 random
states ended with return code 3 in GAMS while `rpt_dam!` finished.

# GAMS: rpt_dam.mod L25-39, v4.9.8
"""
_dam_curve_everywhere(params::AbstractDict...) = any(p -> any(x -> x == 0 || !isfinite(x), values(p)), params)

"""
    _dam_curve(q, tvoc, sz, base, n, lo, up) -> GNum

The cost curve for the emissions `q` (CST_DAM after L22): `tvoc` DAM_TVOC 'N', `sz` DAM_SIZE 'N', `base`
DAM_TQTY, and `n`, `lo`, `up` the entries of DAM_ELAST.

# GAMS: rpt_dam.mod L28-38, v4.9.8
"""
function _dam_curve(q::GNum, tvoc::GNum, sz::GNum, base::GNum, n::GNum, lo::GNum, up::GNum)
    x = tvoc * (gmin(q, sz) + sz * n)                                                                              # L28
    x += (gpow(gmin(base, q), lo + 1) + n * (gpow(base, lo + 1) - gpow(sz, lo + 1)) - gpow(gmin(sz, q), lo + 1)) /
         (gpow(base, lo) * (lo + 1))                                                                               # L29-33
    q.v > base.v && (x += (gpow(q, up + 1) - gpow(base, up + 1)) / (gpow(base, up) * (up + 1)))                    # L34-36
    return x + n * (q + n * base)                                                                                  # L38
end

"""
    rpt_dam_cost!(st; prefix="", sw=()) -> st

The damage costs by commodity:

```
L13  VAR_OBJ.M(R,'OBJDAM',CUR)\$RDCUR(R,CUR) = 0;
L16  OPTION CLEAR=RXX; LOOP(RDCUR(R,CUR), RXX(RTC)\$DAM_COST(RTC,CUR) = YES);
L22  CST_DAM(RXX(R,T,C))\$RC(R,C) =
L23    SUM(COM_TS(R,C,S),DAM_COEF(R,T,C,S) *
L24      (VAR_COMNET.L(R,T,C,S)\$(NOT DAM_ELAST(R,C,'N'))+VAR_COMPRD.L(R,T,C,S)\$DAM_ELAST(R,C,'N')));
L25  DAM_OBJ(RXX(R,T,C),CUR)\$RDCUR(R,CUR) =
L26   DAM_COST(R,T,C,CUR) *
L28   (DAM_TVOC(R,T,C,'N')*(MIN(CST_DAM(R,T,C),DAM_SIZE(R,T,C,'N'))+DAM_SIZE(R,T,C,'N')*DAM_ELAST(R,C,'N')) +
L29    ((MIN(DAM_TQTY(R,T,C),CST_DAM(R,T,C))**(DAM_ELAST(R,C,'LO')+1) +
L31      DAM_ELAST(R,C,'N')*(DAM_TQTY(R,T,C)**(DAM_ELAST(R,C,'LO')+1)-DAM_SIZE(R,T,C,'N')**(DAM_ELAST(R,C,'LO')+1)) -
L32      MIN(DAM_SIZE(R,T,C,'N'),CST_DAM(R,T,C))**(DAM_ELAST(R,C,'LO')+1)) /
L33     (DAM_TQTY(R,T,C)**DAM_ELAST(R,C,'LO')*(DAM_ELAST(R,C,'LO')+1))) +
L34    ((CST_DAM(R,T,C)**(DAM_ELAST(R,C,'UP')+1) -
L35      DAM_TQTY(R,T,C)**(DAM_ELAST(R,C,'UP')+1)) /
L36     (DAM_TQTY(R,T,C)**DAM_ELAST(R,C,'UP')*(DAM_ELAST(R,C,'UP')+1)))\$(CST_DAM(R,T,C) GT DAM_TQTY(R,T,C)) +
L38    DAM_ELAST(R,C,'N')*(CST_DAM(R,T,C)+DAM_ELAST(R,C,'N')*DAM_TQTY(R,T,C))
L39   );
L44  CST_DAM(RXX(R,T,C)) = SUM(RDCUR(R,CUR),DAM_OBJ(R,T,C,CUR));
```

- L13 changes the marginal only: a record of VAR_OBJ keeps its other attributes, and no record is
  made. The unload to `final/` drops a record whose attributes are then all at their defaults (small
  runs on GAMS 54.6.1, 1 Jan 2027: 292 such keys in 777 states). The layer 4 comparison takes a
  missing record as one at the defaults, so the result is the same.
- L16 `RXX(RTC)\$DAM_COST(RTC,CUR)`: RTC stands bare, so the loop's R does not restrict it: a row of
  RTC is in RXX when its DAM_COST has a currency of RDCUR of ANY region (G135, run on GAMS
  54.6.1). It matters only for a region with a DAM_COST in a currency it does not discount in, and
  then only for the members of RXX: such a row has no DAM_OBJ (L25) and L44 gives it a cost of
  zero. eqdamage.mod L30 is the same statement.
- L22-24: CST_DAM holds the emissions weighted by DAM_COEF until L44 replaces them by the costs.
  VAR_COMPRD is read for a commodity with a DAM_ELAST 'N' record (EPS included), VAR_COMNET
  otherwise.
- L28-38 are the integral of the cost curve: free up to DAM_SIZE 'N' (without 'N'), rising with the
  elasticity 'LO' up to the base quantity DAM_TQTY and with 'UP' beyond it. A commodity
  without a base quantity has DAM_TQTY 0 and no elasticity (eqdamage.mod L38-40, L46-47): every
  power is then 0**0 = 1 or x**1, and the cost is DAM_COST times the emissions.
- **Which members are evaluated** (G136). L26 multiplies the curve by DAM_COST(R,T,C,CUR). Where that has no
  record GAMS leaves the curve alone, with two exceptions: where DAM_OBJ holds an old record of that
  member, and, for every member, when CST_DAM, DAM_TVOC, DAM_SIZE, DAM_ELAST or DAM_TQTY holds an EPS
  or an infinite entry anywhere, also outside the statement's domain (`_dam_curve_everywhere`). The
  result is 0 both ways, so it matters only where the curve has no value, and only for a row that is
  in RXX through another region's currency (G135): any other row has a member with a cost. Where
  DAM_COST has a record, EPS included, the curve is always evaluated. Run on GAMS 54.6.1.
- In a member that is evaluated, the division of L33 always is, that of L36 only above the base
  quantity (G123). A DAM_TQTY of 0 with an elasticity would be a division by zero; eqdamage.mod L40
  leaves no such state.
- **Negative emissions.** MIN(..)**(..) of L29 and L32 with a CST_DAM below 0 is an execution error in
  GAMS (G13) in a member that is evaluated, and stops here with a `DomainError` that names the member.
  EQ_DAMAGE, whose left-hand side is a sum of non-negative variables, keeps the emissions of a damage
  commodity at or above 0. They can be negative in three cases: %DAMAGE% NO, which leaves the equation
  out; a DAM_STEP 'N' other than zero, with which the equation is there with a right-hand side of 0
  (eqdamage.mod L87) and does not hold the emissions; and a row with no DAM_COST in a currency of its
  own region, which has no equation (eqdamage.mod L79).
- L44 sums the currencies with no conversion, as in GAMS.

# GAMS: rpt_dam.mod L10-44, v4.9.8 (L12, L19-20, L27 and L41-42 not translated)
"""
function rpt_dam_cost!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=())
    RC, rdcur = rpt_set(st, "RC"), rpt_set(st, "RDCUR")
    n_, lo_, up_ = rpt_spelling(st, "N"), rpt_spelling(st, "LO"), rpt_spelling(st, "UP")
    # L13
    objdam = rpt_spelling(st, "OBJDAM")
    mar = copy(rpt_marginal(st, "VAR_OBJ").values)
    hit = [k for k in keys(mar) if k[2] == objdam && (k[1], k[3]) in rdcur]
    if !isempty(hit)
        foreach(k -> delete!(mar, k), hit)
        rpt_put_attr!(st, "VAR_OBJ", "marginal", GamsParam{3}("VAR_OBJ", collect(keys(mar)), mar))
    end
    # L16
    cost = rpt_param(st, "DAM_COST")
    curs = Set(k[2] for k in rdcur.keys)
    RTC = rpt_set(st, "RTC")
    rxx = Set{NTuple{3,String}}(k[1:3] for k in keys(cost.values) if k[4] in curs && k[1:3] in RTC)
    _rm_putset!(st, "RXX", rxx)
    rows = rpt_records(st, "RXX").keys                                            # in GAMS's storage order
    # L22-24
    coef, elast = rpt_param(st, "DAM_COEF"), rpt_param(st, "DAM_ELAST")
    net, prd = rpt_level(st, "VAR_COMNET"), rpt_level(st, "VAR_COMPRD")
    ts = Dict{NTuple{2,String},Vector{String}}()                                  # COM_TS(R,C,S) by (r,c)
    for (r, c, s) in rpt_set(st, "COM_TS").keys
        push!(get!(ts, (r, c), String[]), s)
    end
    cst = _rm_vals(st, prefix * "CST_DAM")
    for (r, t, c) in rows
        (r, c) in RC || continue
        byprd = haskey(elast, (r, c, n_))
        x = GZERO
        for s in get(ts, (r, c), String[])
            k = (r, t, c, s)
            x += gv(coef, k) * (gif(gv(net, k), !byprd) + gif(gv(prd, k), byprd))
        end
        _sf_assign!(cst, (sw..., r, t, c), x)
    end
    # L25-39
    tvoc, size, tqty = rpt_param(st, "DAM_TVOC"), rpt_param(st, "DAM_SIZE"), rpt_param(st, "DAM_TQTY")
    rcurs = Dict{String,Vector{String}}()                                         # RDCUR(R,CUR) by r
    for (r, cur) in rdcur.keys
        push!(get!(rcurs, r, String[]), cur)
    end
    obj = _rm_vals(st, prefix * "DAM_OBJ")
    everywhere = _dam_curve_everywhere(cst, tvoc.values, size.values, elast.values, tqty.values)
    for (r, t, c) in rows
        q, sz, base = _sf_gv(cst, (sw..., r, t, c)), gv(size, (r, t, c, n_)), gv(tqty, (r, t, c))
        n, lo, up = gv(elast, (r, c, n_)), gv(elast, (r, c, lo_)), gv(elast, (r, c, up_))
        for cur in get(rcurs, r, String[])
            if !(everywhere || haskey(cost, (r, t, c, cur)) || haskey(obj, (sw..., r, t, c, cur)))   # GAMS does not evaluate the curve
                _sf_assign!(obj, (sw..., r, t, c, cur), GZERO)
                continue
            end
            x = try
                _dam_curve(q, gv(tvoc, (r, t, c, n_)), sz, base, n, lo, up)
            catch e
                e isa DomainError || rethrow()
                throw(DomainError(q.v, "rpt_dam.mod L28-38 (TIMES v4.9.8): the damage cost curve of region $r, period $t, commodity $c has no " *
                                       "value for currency $cur, with emissions of $(q.v) and a base quantity of $(base.v) (a negative number " *
                                       "to a power, or a division by zero). GAMS records an execution error there and ends with return code 3"))
            end
            _sf_assign!(obj, (sw..., r, t, c, cur), gv(cost, (r, t, c, cur)) * x)
        end
    end
    _rm_put!(st, prefix * "DAM_OBJ", obj)
    # L44
    for (r, t, c) in rows
        _sf_assign!(cst, (sw..., r, t, c), sum(cur -> _sf_gv(obj, (sw..., r, t, c, cur)), get(rcurs, r, String[]); init=GZERO))
    end
    return _rm_put!(st, prefix * "CST_DAM", cst)
end

"""
    rpt_dam_sums!(st; prefix="", sw=()) -> st

The sums of the damage costs, annual and discounted:

```
L45  REG_ACOST(R,T,'DAM') = SUM(RXX(R,T,C),CST_DAM(R,T,C));
L46  CST_PVC('DAM',R,C)\$DAM_STEP(R,C,'FX') = SUM(T,CST_DAM(R,T,C)*COEF_PVT(R,T));
L48  REG_WOBJ(R,'DAM',CUR) = SUM(RXX(R,T,C)\$((NOT DAM_ELAST(R,C,'N'))\$DAM_STEP(R,C,'FX')),OBJ_PVT(R,T,CUR)*DAM_OBJ(R,T,C,CUR));
L49  REG_WOBJ(R,'DAS',CUR) = SUM(RXX(R,T,C)\$(DAM_ELAST(R,C,'N')\$DAM_STEP(R,C,'FX')),OBJ_PVT(R,T,CUR)*DAM_OBJ(R,T,C,CUR));
L50  REG_WOBJ(R,'DAM-EXT+',CUR) = REG_WOBJ(R,'DAM',CUR)+REG_WOBJ(R,'DAS',CUR);
L51  REG_WOBJ(R,'DAM',CUR) = (REG_WOBJ(R,'DAM',CUR)/REG_WOBJ(R,'DAM-EXT+',CUR)*VAR_OBJ.L(R,'OBJDAM',CUR))\$(REG_WOBJ(R,'DAM-EXT+',CUR) GT 0);
L52  REG_WOBJ(R,'DAS',CUR) = VAR_OBJ.L(R,'OBJDAM',CUR) - REG_WOBJ(R,'DAM',CUR);
L54  REG_WOBJ(R,'DAM-EXT+',CUR) = SUM(RXX(R,T,C),OBJ_PVT(R,T,CUR)*DAM_OBJ(R,T,C,CUR)) - VAR_OBJ.L(R,'OBJDAM',CUR);
```

- DAM_STEP 'FX' is the number of fixed steps eqdamage.mod L67 sets; it has no record where the data give
  a DAM_STEP 'N' other than zero, which leaves the damage out of the model. Such a damage is in
  REG_ACOST and 'DAM-EXT+' and not in CST_PVC, 'DAM' or 'DAS'.
- L50 uses 'DAM-EXT+' as a scratch entry for the sum; L54 gives it its value.
- L51-52 share the cost in the objective between 'DAM' (damages) and 'DAS' (elastic supply curves,
  DAM_ELAST 'N') by their non-linear costs. The division is evaluated only where the sum is above 0
  (G123, shape 6); elsewhere 'DAM' has no record and 'DAS' takes the whole level.
- Every statement is a plain `=` over all of R and T, or R and CUR: a sum of exactly zero leaves no
  record. 'DAS' of a region with endogenous damages alone is x/x*y less y, and GAMS's references
  have no record there.

# GAMS: rpt_dam.mod L45-54, v4.9.8 (L56 not translated)
"""
function rpt_dam_sums!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=())
    R, T, CUR = rpt_set(st, "R").keys, rpt_set(st, "T").keys, rpt_set(st, "CUR").keys
    dam, das, ext = rpt_spelling(st, "DAM"), rpt_spelling(st, "DAS"), rpt_spelling(st, "DAM-EXT+")
    n_, fx_, objdam = rpt_spelling(st, "N"), rpt_spelling(st, "FX"), rpt_spelling(st, "OBJDAM")
    cst, obj = rpt_param(st, prefix * "CST_DAM").values, rpt_param(st, prefix * "DAM_OBJ").values
    elast, step = rpt_param(st, "DAM_ELAST"), rpt_param(st, "DAM_STEP")
    pvt, opvt, lev = rpt_param(st, "COEF_PVT"), rpt_param(st, "OBJ_PVT"), rpt_level(st, "VAR_OBJ")
    rows = Dict{String,Vector{NTuple{3,String}}}()                                # RXX(R,T,C) by r, in GAMS's storage order
    for k in rpt_records(st, "RXX").keys
        push!(get!(rows, k[1], NTuple{3,String}[]), k)
    end
    of(r) = get(rows, r, NTuple{3,String}[])
    # L45
    acost = _rm_vals(st, prefix * "REG_ACOST")
    for (r,) in R
        tot = Dict{String,GNum}()
        for k in of(r)
            tot[k[2]] = get(tot, k[2], GZERO) + _sf_gv(cst, (sw..., k...))
        end
        foreach(((t,),) -> _sf_assign!(acost, (sw..., r, t, dam), get(tot, t, GZERO)), T)
    end
    _rm_put!(st, prefix * "REG_ACOST", acost)
    # L46
    RS, C = _rl_members(st, "R"), _rl_members(st, "C")
    pvc = _rm_vals(st, prefix * "CST_PVC")
    for (r, c, bd) in keys(step.values)
        (bd == fx_ && (r,) in RS && (c,) in C) || continue
        _sf_assign!(pvc, (sw..., dam, r, c), sum(((t,),) -> _sf_gv(cst, (sw..., r, t, c)) * gv(pvt, (r, t)), T; init=GZERO))
    end
    _rm_put!(st, prefix * "CST_PVC", pvc)
    # L48-54
    wobj = _rm_vals(st, prefix * "REG_WOBJ")
    w(r, item, cur) = _sf_gv(wobj, (sw..., r, item, cur))
    set!(r, item, cur, x) = _sf_assign!(wobj, (sw..., r, item, cur), x)
    for (r,) in R, (cur,) in CUR
        part(f) = sum(k -> gv(opvt, (r, k[2], cur)) * _sf_gv(obj, (sw..., k..., cur)), Iterators.filter(f, of(r)); init=GZERO)
        endo(k) = haskey(step, (r, k[3], fx_))
        elas(k) = haskey(elast, (r, k[3], n_))
        y = gv(lev, (r, objdam, cur))
        set!(r, dam, cur, part(k -> !elas(k) && endo(k)))                                                          # L48
        set!(r, das, cur, part(k -> elas(k) && endo(k)))                                                           # L49
        set!(r, ext, cur, w(r, dam, cur) + w(r, das, cur))                                                         # L50
        set!(r, dam, cur, w(r, ext, cur).v > 0 ? w(r, dam, cur) / w(r, ext, cur) * y : GZERO)                      # L51
        set!(r, das, cur, y - w(r, dam, cur))                                                                      # L52
        set!(r, ext, cur, part(k -> true) - y)                                                                     # L54
    end
    return _rm_put!(st, prefix * "REG_WOBJ", wobj)
end

"""
    rpt_dam!(st; prefix="", index2=nothing) -> st

The damage report, rpt_dam.mod L10-54, when rptmain.mod L38 includes it (`rpt_dam_on`; otherwise
the state is left as it is): `rpt_dam_cost!` (L13-44), then `rpt_dam_sums!` (L45-54). `prefix` is
`%SWP%` and `index2` the label `%SW1%` puts first: neither, or `"S"` and `"1"` for a run file that
sets SOLVEDA to 1 itself (L11).

It reads the level of VAR_COMNET after rptmisc.rpt L148, so it runs after `rptmisc_part2!`.

Refused, where the file is included: a run with %STAGES% YES for the report files (`rpt_stages`:
STAGES, SENSIS or SPINES), whose forms of these lines (L12, L27, L41-42, L56) are not translated;
and %CLI% YES, for the climate lines L19-20.

# GAMS: rptmain.mod L38, rpt_dam.mod L10-54, v4.9.8
"""
function rpt_dam!(st::ReportState; prefix::AbstractString="", index2::Union{Nothing,AbstractString}=nothing)
    (prefix == "") == (index2 === nothing) ||
        throw(ArgumentError("rpt_dam.mod L10-11 sets both tags or neither: prefix=$(repr(prefix)), index2=$(repr(index2))"))
    rpt_dam_on(st) || return st
    rpt_stages(st) &&
        throw(ArgumentError("rpt_dam.mod with %STAGES% YES (L12, L27, L41-42, L56: the stochastic and sensitivity runs) is not translated"))
    # L19-20 are `$IF %CLI%==YES` without quotes: YES in capitals alone, blanks dropped (G119), as at init_ext.vda L129.
    # "yes " loads no extension (initmty.mod L466 has quotes): GAMS writes the ordinary damage report for it
    gif_equal(get(st.switches, "CLI", "%CLI%"), "YES") &&
        throw(ArgumentError("rpt_dam.mod L19-20 (%CLI% YES: damages of the climate extension) is not translated"))
    sw = index2 === nothing ? () : (rpt_spelling(st, index2),)
    rpt_dam_cost!(st; prefix, sw)
    return rpt_dam_sums!(st; prefix, sw)
end

"""
    RPT_DAM_STEP

The entry of `rpt_dam!` for `RPT_STEPS` (src/report/rpt_state.jl): after every step of rptlite.rpt
(L10-173) and before the clean-up of solsetv.v3 L195-210 (M1.6 change 15), for a run whose SOLVEDA is
not 1. Not pushed there by this file: the managing session lists the steps, in GAMS's order.

# GAMS: rptmain.mod L38, rpt_dam.mod L10-54, v4.9.8
"""
const RPT_DAM_STEP = ("rpt_dam", "rptmain.mod L38; rpt_dam.mod L10-54", st -> rpt_dam!(st))
