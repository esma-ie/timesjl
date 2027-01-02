# rptmisc.rpt L163-192 (TIMES v4.9.8): "User constraints": the levels (PAR_UCSL), the marginals
# (PAR_UCSM), the UCMAX report (PAR_UCMAX) and the filter of small levels. M1.6 change 13
# (docs/m16-plan.md, "The changes", row 13). The lines before it are src/report/rptmisc.jl
# (change 12), the lines after it (electricity supply by source, L193 on) are change 14.
#
# The include arguments. rptmisc.rpt is included by rptlite.rpt L156 (`'%1' "%3"`), rptmain.tm L43
# (the same), rpt_ext.mlf L67 (`'' ''`) and rptmain.stc L95 (`S SOW, ,SOW ,W)*SW_UNPB(T,W)
# ,SOW)*SW_UNPB('0',SOW`). Here `prefix` is `%1` and `index2` the label `%2` puts first:
# - rptmain.mod L26 on a run whose SOLVEDA is not 1: `%1` and `%2` are empty (the header of
#   src/report/rptlite.jl): PAR_UCSL(UC_N,...). This is the form of the step, and the only one
#   checked against GAMS references.
# - a run file that sets SOLVEDA to 1 itself: `%1` is S and `%2` is `'1',`: SPAR_UCSL('1',UC_N,...).
# `%3`, `%4` and `%5` are empty in both. The third form (rptmain.stc L95) also puts a SOW index on
# the variables and multiplies the marginals by SW_UNPB; it is not translated, and refused as in
# `rptmisc_part1!`.
#
# The other macros: `%VAR%` and `%VART%` are `VAR`, `%EQ%` is `EQ`, `%SWS%` is empty (setglobs.gms
# L348; only the stochastic files change them). `%SYSPREFIX%` is empty (initmty.mod L417): the
# argument `sysprefix`. `%MODEL_NAME%` is TIMES (maindrv.mod L24): its MODELSTAT is `st.modelstat`.
#
# The two compile-time jumps, and how the state shows them:
# - L166 `$IF NOT %VAR_UC%==YES $GOTO UC_DONE`. %VAR_UC% is YES when the run file sets it, in a
#   stepped run (initmty.mod L447), under a demo or community licence (initmty.mod L448; known
#   difference K3) or when UC_TIME or UC_UCN has data (eqmain.mod L197). These three are
#   `$SETGLOBAL`: a run file's own `$SET VAR_UC NO` is read before them and hides them (G7, G62), so
#   %VAR_UC% stays NO even with data in UC_TIME and UC_UCN (the case demo12_ucnot of M1.5 change 25). The switches of
#   the run file alone do not tell. eqmain.mod L206-208 make the same test, after the last line that sets
#   it, and declare UC_RHSMAP(REG,T,UC_N,UC_NUMBER,S) under YES and
#   UC_RHSMAP(REG,T,UC_N,UC_NUMBER,S,BD) otherwise: so the test is the dimension of UC_RHSMAP
#   (`rptmisc_var_uc`). Like L166 it is case-exact (`yes` is not YES, G112).
#   This holds for a state read from a GAMS dump and for TIMES.jl's own UC_RHSMAP, which has six indices
#   when %VAR_UC% is not YES since M1.5 change 25 (`uc_setup`, src/model/equserco.jl), also without a
#   member: so the test also serves a state made from a TIMES.jl solve (U49).
#   Not YES: L168-190 are not compiled and only the filter of L192 is run. Nothing before it in
#   the reports writes PAR_UCSL, so PAR_UCSL stays empty there; the marginals then come from
#   par_uc.rpt (rptlite.rpt L161-164, M1.6 change 20).
# - L186 `$IF NOT DEFINED EQG_UCMAX $GOTO UC_DONE`. Every run with VDA declares EQG_UCMAX
#   (equ_ext.vda L56). GAMS holds an equation DEFINED once a SOLVE of a model that contains it has
#   been compiled (or a line that assigns or clears it), not from its `..` line on (G131). The
#   model contains EQG_UCMAX `$IF DEFINED UC_FLOBET` (mod_ext.vda L39-40), the same test under
#   which equ_ext.vda L99 includes ucbet.vda, which holds the equation's `..` line (L46) and the
#   only declaration of UC_GMAX (L12): so the test is whether the state has UC_GMAX.
#
# No line of this block divides: R_DF, the reciprocal of COEF_PVT, is made at rptmisc.rpt L11
# (`rptmisc_rdf!`), and no line between L11 and L192 changes it.
#
# GAMS semantics relied on (docs/discrepancies.md): G3 (EPS is true in a `$`-condition), G6 (EPS
# arithmetic, `GNum`), G8 and G27 (index filters), G12 (EPS in a comparison is 0), G24 (`$=`; an
# assignment of 0 removes the record), G112 (`$IF` is case-exact), G131 (DEFINED for an equation).

"""
    rptmisc_var_uc(st) -> Bool

Whether %VAR_UC% is YES where rptmisc.rpt L166 tests it: UC_RHSMAP has 5 indices. eqmain.mod
L205-208 give it a sixth (BD) when `'%VAR_UC%'==YES` does not hold (the head of this file).

# GAMS: rptmisc.rpt L166; eqmain.mod L197, L205-208, v4.9.8
"""
rptmisc_var_uc(st::ReportState) = _rpt_info(st, "UC_RHSMAP").dimension == 5

"""
    rptmisc_ucsl!(st; prefix="", sw=(), sysprefix="") -> st

"Levels":

```
L168  VAR_UC.L('%SYSPREFIX%SOLVE_STATUS') \$= TIMES.MODELSTAT;
L169  PAR_UCSL(UC_N,'NONE','NONE','NONE') \$= VAR_UC.L(UC_N);
L170  PAR_UCSL(UC_N,R,'NONE','NONE')      \$= VAR_UCR.L(UC_N,R);
L171  PAR_UCSL(UC_N,'NONE',T,'NONE')      \$= VAR_UCT.L(UC_N,T);
L172  PAR_UCSL(UC_N,R,T,'NONE')           \$= VAR_UCRT.L(UC_N,R,T);
L173  PAR_UCSL(UC_N,'NONE',T,S)           \$= VAR_UCTS.L(UC_N,T,S);
L174  PAR_UCSL(UC_N,R,T,S)                \$= VAR_UCRTS.L(UC_N,R,T,S);
```

- L168 changes a variable: the member SOLVE_STATUS of UC_N (initmty.vda L76), which is in no
  equation, gets the model status of the solve as its level, and L169 then copies it to PAR_UCSL.
  The status is not in a GDX file: it is `st.modelstat`, which `postsolve_state` takes from the
  reference's manifest. A state without it (NaN) stops here with an `ArgumentError`, since the
  number of GAMS's report is not known; a state made from a TIMES.jl solve must be given GAMS's
  code (1 optimal, ...) by whoever makes it. A status of 0 assigns nothing.
- L169-174: every level that is a value or EPS, by the form of the user constraint.

# GAMS: rptmisc.rpt L167-174, v4.9.8
"""
function rptmisc_ucsl!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=(), sysprefix::AbstractString="")
    isnan(st.modelstat) &&
        throw(ArgumentError("rptmisc.rpt L168 reports the model status of the solve, which this state does not hold (modelstat is NaN)"))
    UC_N, R, T, S = _rl_members(st, "UC_N"), _rl_members(st, "R"), _rl_members(st, "T"), _rl_members(st, "S")
    none = rpt_spelling(st, "NONE")
    if st.modelstat != 0                                                          # L168
        lev = copy(rpt_level(st, "VAR_UC").values)
        lev[(rpt_spelling(st, sysprefix * "SOLVE_STATUS"),)] = st.modelstat
        rpt_put_attr!(st, "VAR_UC", "level", GamsParam{1}("VAR_UC", collect(keys(lev)), lev))
    end
    name = prefix * "PAR_UCSL"
    ucsl = _rm_vals(st, name)
    for (k, x) in rpt_level(st, "VAR_UC").values                                  # L169
        (k[1],) in UC_N && (ucsl[(sw..., k[1], none, none, none)] = x)
    end
    for (k, x) in rpt_level(st, "VAR_UCR").values                                 # L170
        ((k[1],) in UC_N && (k[2],) in R) && (ucsl[(sw..., k[1], k[2], none, none)] = x)
    end
    for (k, x) in rpt_level(st, "VAR_UCT").values                                 # L171
        ((k[1],) in UC_N && (k[2],) in T) && (ucsl[(sw..., k[1], none, k[2], none)] = x)
    end
    for (k, x) in rpt_level(st, "VAR_UCRT").values                                # L172
        ((k[1],) in UC_N && (k[2],) in R && (k[3],) in T) && (ucsl[(sw..., k..., none)] = x)
    end
    for (k, x) in rpt_level(st, "VAR_UCTS").values                                # L173
        ((k[1],) in UC_N && (k[2],) in T && (k[3],) in S) && (ucsl[(sw..., k[1], none, k[2], k[3])] = x)
    end
    for (k, x) in rpt_level(st, "VAR_UCRTS").values                               # L174
        ((k[1],) in UC_N && (k[2],) in R && (k[3],) in T && (k[4],) in S) && (ucsl[(sw..., k...)] = x)
    end
    return _rm_put!(st, name, ucsl)
end

"""
    rptmisc_ucsm!(st; prefix="", sw=()) -> st

"Marginals":

```
L176  PAR_UCSM(UCN,R,T,ANNUAL)\$UC_R_SUM(R,UCN) \$= VAR_UCT.M(UCN,T)*R_DF(R,T);
L177  PAR_UCSM(UCN,R,T,S)\$UC_TS_EACH(R,UCN,S)  \$= VAR_UCTS.M(UCN,T,S)*R_DF(R,T);
L178  PAR_UCSM(UC_N,'NONE','NONE','NONE') \$= VAR_UC.M(UC_N);
L179  PAR_UCSM(UC_N,R,'NONE','NONE')      \$= VAR_UCR.M(UC_N,R);
L180  PAR_UCSM(UC_N,'NONE',T,'NONE')      \$= VAR_UCT.M(UC_N,T);
L181  PAR_UCSM(UC_N,R,T,'NONE')           \$= VAR_UCRT.M(UC_N,R,T)*R_DF(R,T);
L182  PAR_UCSM(UC_N,'NONE',T,S)           \$= VAR_UCTS.M(UC_N,T,S);
L183  PAR_UCSM(UC_N,R,T,S)                \$= VAR_UCRTS.M(UC_N,R,T,S)*R_DF(R,T);
```

- UCN is an alias of UC_N (initmty.mod L126).
- L176-177: the marginal of a constraint summed over regions, undiscounted with each region's
  R_DF, for every region of its sum (L176, at the timeslices of the set ANNUAL) or with the
  timeslice in UC_TS_EACH (L177). L180 and L182 report the same marginals again, not undiscounted,
  under the region 'NONE'.
- L176, L177 and L183 write the same entries (UC_N,R,T,S): the later line replaces the earlier one
  where its product is a value or EPS, and leaves it where the product is an exact zero (no
  marginal, or no R_DF).
- L178-180 and L182 are not multiplied by R_DF.

# GAMS: rptmisc.rpt L175-183, v4.9.8
"""
function rptmisc_ucsm!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=())
    UC_N, R, T, S = _rl_members(st, "UC_N"), _rl_members(st, "R"), _rl_members(st, "T"), _rl_members(st, "S")
    none = rpt_spelling(st, "NONE")
    rdf = rpt_param(st, "R_DF")
    uc, ucr, uct = rpt_marginal(st, "VAR_UC"), rpt_marginal(st, "VAR_UCR"), rpt_marginal(st, "VAR_UCT")
    ucrt, ucts, ucrts = rpt_marginal(st, "VAR_UCRT"), rpt_marginal(st, "VAR_UCTS"), rpt_marginal(st, "VAR_UCRTS")
    name = prefix * "PAR_UCSM"
    ucsm = _rm_vals(st, name)
    r_sum = Dict{String,Vector{String}}()                                         # UC_R_SUM(R,UCN) by ucn
    for (r, n) in rpt_set(st, "UC_R_SUM").keys
        (r,) in R && push!(get!(r_sum, n, String[]), r)
    end
    annual = [s for (s,) in rpt_set(st, "ANNUAL").keys]
    for (k, _) in uct.values                                                      # L176
        n, t = k
        ((n,) in UC_N && (t,) in T) || continue
        for r in get(r_sum, n, String[]), s in annual
            _sf_dassign!(ucsm, (sw..., n, r, t, s), gv(uct, k) * gv(rdf, (r, t)))
        end
    end
    ts_each = Dict{NTuple{2,String},Vector{String}}()                             # UC_TS_EACH(R,UCN,S) by (ucn,s)
    for (r, n, s) in rpt_set(st, "UC_TS_EACH").keys
        (r,) in R && push!(get!(ts_each, (n, s), String[]), r)
    end
    for (k, _) in ucts.values                                                     # L177
        n, t, s = k
        ((n,) in UC_N && (t,) in T && (s,) in S) || continue
        for r in get(ts_each, (n, s), String[])
            _sf_dassign!(ucsm, (sw..., n, r, t, s), gv(ucts, k) * gv(rdf, (r, t)))
        end
    end
    for (k, x) in uc.values                                                       # L178
        (k[1],) in UC_N && (ucsm[(sw..., k[1], none, none, none)] = x)
    end
    for (k, x) in ucr.values                                                      # L179
        ((k[1],) in UC_N && (k[2],) in R) && (ucsm[(sw..., k[1], k[2], none, none)] = x)
    end
    for (k, x) in uct.values                                                      # L180
        ((k[1],) in UC_N && (k[2],) in T) && (ucsm[(sw..., k[1], none, k[2], none)] = x)
    end
    for (k, _) in ucrt.values                                                     # L181
        n, r, t = k
        ((n,) in UC_N && (r,) in R && (t,) in T) && _sf_dassign!(ucsm, (sw..., n, r, t, none), gv(ucrt, k) * gv(rdf, (r, t)))
    end
    for (k, x) in ucts.values                                                     # L182
        ((k[1],) in UC_N && (k[2],) in T && (k[3],) in S) && (ucsm[(sw..., k[1], none, k[2], k[3])] = x)
    end
    for (k, _) in ucrts.values                                                    # L183
        n, r, t, s = k
        ((n,) in UC_N && (r,) in R && (t,) in T && (s,) in S) && _sf_dassign!(ucsm, (sw..., k...), gv(ucrts, k) * gv(rdf, (r, t)))
    end
    return _rm_put!(st, name, ucsm)
end

"""
    rptmisc_ucmax!(st; prefix="", sw=()) -> st

"UCMAX equations", compiled only when EQG_UCMAX is DEFINED (the head of this file):

```
L187  PAR_UCMAX(UC_N,ALL_R,'-',C)\$UC_GMAX(UC_N,ALL_R,'N',C,'N') = VAR_UC.L(UC_N)-EQG_UCMAX.L(UC_N,ALL_R,'N',C,'N');
L188  PAR_UCMAX(UC_N,ALL_R,P,C)\$UC_GMAX(UC_N,ALL_R,P,C,'EACH')  = VAR_UC.L(UC_N)-EQG_UCMAX.L(UC_N,ALL_R,P,C,'EACH');
L189  PAR_UCMAX(UC_N,R,'-',C)\$(UC_R_EACH(R,UC_N)\$UC_GMAX(UC_N,R,'N',C,'N')) = VAR_UCR.L(UC_N,R)-EQG_UCMAX.L(UC_N,R,'N',C,'N');
L190  PAR_UCMAX(UC_N,R,P,C)\$(UC_R_EACH(R,UC_N)\$UC_GMAX(UC_N,R,P,C,'EACH'))  = VAR_UCR.L(UC_N,R)-EQG_UCMAX.L(UC_N,R,P,C,'EACH');
```

- The level of EQG_UCMAX is its variable (VAR_UC, or VAR_UCR for a regional constraint) less the
  flows or activities it limits (ucbet.vda L46-119): so the difference is those flows, by
  commodity (`'-'` in the place of the process) or by process.
- A plain `=` under a condition: a difference of exactly zero removes the record. L189-190 replace
  what L187-188 wrote for the members with UC_R_EACH, by the regional variable.
- UC_GMAX is as ucbet.vda L22-31 made it: no later line changes it.

# GAMS: rptmisc.rpt L185-190, v4.9.8
"""
function rptmisc_ucmax!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=())
    UC_N, ALL_R, R = _rl_members(st, "UC_N"), _rl_members(st, "ALL_R"), _rl_members(st, "R")
    P, C = _rl_members(st, "P"), _rl_members(st, "C")
    n_, each_, dash = rpt_spelling(st, "N"), rpt_spelling(st, "EACH"), rpt_spelling(st, "-")
    ucL, ucrL, eqL = rpt_level(st, "VAR_UC"), rpt_level(st, "VAR_UCR"), rpt_level(st, "EQG_UCMAX")
    r_each = rpt_set(st, "UC_R_EACH")
    name = prefix * "PAR_UCMAX"
    ucmax = _rm_vals(st, name)
    gmax = [k for k in rpt_set(st, "UC_GMAX").keys if (k[1],) in UC_N && (k[2],) in ALL_R && (k[4],) in C]
    com = [k for k in gmax if k[3] == n_ && k[5] == n_]                           # UC_GMAX(UC_N,ALL_R,'N',C,'N')
    prc = [k for k in gmax if (k[3],) in P && k[5] == each_]                      # UC_GMAX(UC_N,ALL_R,P,C,'EACH')
    for k in com                                                                  # L187
        _sf_assign!(ucmax, (sw..., k[1], k[2], dash, k[4]), gv(ucL, (k[1],)) - gv(eqL, k))
    end
    for k in prc                                                                  # L188
        _sf_assign!(ucmax, (sw..., k[1], k[2], k[3], k[4]), gv(ucL, (k[1],)) - gv(eqL, k))
    end
    for k in com                                                                  # L189
        ((k[2],) in R && (k[2], k[1]) in r_each) &&
            _sf_assign!(ucmax, (sw..., k[1], k[2], dash, k[4]), gv(ucrL, (k[1], k[2])) - gv(eqL, k))
    end
    for k in prc                                                                  # L190
        ((k[2],) in R && (k[2], k[1]) in r_each) &&
            _sf_assign!(ucmax, (sw..., k[1], k[2], k[3], k[4]), gv(ucrL, (k[1], k[2])) - gv(eqL, k))
    end
    return _rm_put!(st, name, ucmax)
end

"""
    rptmisc_ucfilter!(st; prefix="", sw=()) -> st

The filter of small levels, run whatever %VAR_UC% is (it stands after `\$LABEL UC_DONE`):

```
L192  Z=RPT_OPT('UCN','9'); IF(Z>0,PAR_UCSL(UCN,R,T,ITEM)\$((ABS(PAR_UCSL(UCN,R,T,ITEM))<Z)\$PAR_UCSL(UCN,R,T,ITEM))=0);
```

- Only the entries of a region and a milestone year are filtered: 'NONE' is in neither R nor T, so
  the levels of L169-171 and L173 (the model status among them) stay whatever their size.
- ITEM is an alias of the universe (initsys.mod L33): 'NONE' and every timeslice are in it.
- An EPS record is below any positive Z and is removed.
- UCN is a member of UC_GRPTYPE (initsys.mod L150-151), so rptmisc.rpt L90 (`rptmisc_filter!`) has
  already removed an option above 0.1: only 0 < RPT_OPT('UCN','9') <= 0.1 filters anything.

# GAMS: rptmisc.rpt L191-192, v4.9.8
"""
function rptmisc_ucfilter!(st::ReportState; prefix::AbstractString="", sw::Tuple{Vararg{String}}=())
    z = _rm_opt(st, "UCN", "9").v
    z > 0 || return st
    UC_N, R, T = _rl_members(st, "UC_N"), _rl_members(st, "R"), _rl_members(st, "T")
    name = prefix * "PAR_UCSL"
    m = length(sw)
    d = _rm_vals(st, name)
    n = length(d)
    for (k, x) in collect(d)
        (k[1:m] == sw && (k[m+1],) in UC_N && (k[m+2],) in R && (k[m+3],) in T && abs(x) < z) && delete!(d, k)
    end
    length(d) == n || _rm_put!(st, name, d)
    return st
end

"""
    rptmisc_uc!(st; prefix="", index2=nothing, sysprefix="") -> st

rptmisc.rpt L163-192 in GAMS's order: `rptmisc_ucsl!` (L167-174), `rptmisc_ucsm!` (L175-183) and
`rptmisc_ucmax!` (L185-190) when %VAR_UC% is YES, the last only when EQG_UCMAX is DEFINED, then
`rptmisc_ucfilter!` (L192) in every case. `prefix` is `%1` and `index2` the label `%2` puts first
(neither, or `"S"` and `"1"`: the head of this file), `sysprefix` is %SYSPREFIX%.

It reads R_DF as `rptmisc_part1!` leaves it and RPT_OPT after rptmisc.rpt L90, so it runs after
`rptmisc_part1!` and `rptmisc_part2!`.

Refused, as in `rptmisc_part1!`: the state of a run with %STAGES% YES (SW_UNPB is declared,
rptmain.stc L16).

# GAMS: rptmisc.rpt L163-192, v4.9.8
"""
function rptmisc_uc!(st::ReportState; prefix::AbstractString="", index2::Union{Nothing,AbstractString}=nothing,
                     sysprefix::AbstractString="")
    (prefix == "") == (index2 === nothing) ||
        throw(ArgumentError("rptmisc.rpt is included with both arguments or with neither: prefix=$(repr(prefix)), index2=$(repr(index2))"))
    rpt_has(st, "SW_UNPB") &&
        throw(ArgumentError("rptmisc.rpt as included for a stochastic run (rptmain.stc L95; the prefix S and a " *
                            "SOW index; SW_UNPB of rptmain.stc L16 is declared) is not translated"))
    sw = index2 === nothing ? () : (rpt_spelling(st, index2),)                    # %2, the first index
    if rptmisc_var_uc(st)                                                         # L166
        rptmisc_ucsl!(st; prefix, sw, sysprefix)
        rptmisc_ucsm!(st; prefix, sw)
        rpt_has(st, "UC_GMAX") && rptmisc_ucmax!(st; prefix, sw)                  # L186
    end
    return rptmisc_ucfilter!(st; prefix, sw)
end

"""
    RPTMISC_UC_STEP

The entry of `rptmisc_uc!` for `RPT_STEPS` (src/report/rpt_state.jl), right after `RPTMISC_STEP_2`,
with the empty arguments of rptlite.rpt L156 for a run whose SOLVEDA is not 1. Not pushed there by
this file: the managing session lists the steps, in GAMS's order.

# GAMS: rptmisc.rpt L163-192, v4.9.8
"""
const RPTMISC_UC_STEP = ("rptmisc_uc", "rptmisc.rpt L163-192", st -> rptmisc_uc!(st))
