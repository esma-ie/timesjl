# par_uc.rpt (TIMES v4.9.8): the marginals of the user constraints in a run with %VAR_UC% not YES,
# where they are plain rows (EQE_UC* for FX, EQG_UC* for LO, EQL_UC* for UP) and have no slack
# variable. M1.6 change 20 (docs/m16-plan.md, "The changes", row 20). With %VAR_UC% YES the same
# parameter comes from the slack variables (rptmisc.rpt L175-183, src/report/rptmisc_uc.jl).
#
# Who includes par_uc.rpt (grep of the v4.9.8 source), with the arguments as written:
#   rptlite.rpt L162-164                     SM EQE|EQG|EQL '%1' "%3"     under L161 `$IF %VAR_UC% == YES $GOTO UC_DONE`
#   rptmain.tm L74-76, rpt_ext.mlf L92-94    SM EQE|EQG|EQL               the MACRO runs, refused
#   rptmain.rpt L255-257                     FXM EQE, LOM EQG, UPM EQL    the legacy report, refused (m16-q6)
# `%1` is the suffix of the parameter's name (PAR_UCSM), `%2` the prefix of the equations' names,
# `%3` and `%4` the prefix and the first index a run file with SOLVEDA 1 adds (S and `'1',`:
# SPAR_UCSM('1',UC_N,...)); both are empty in every other run (the header of src/report/rptlite.jl).
#
# Whether it runs (rptlite.rpt L161) is the test of rptmisc.rpt L166, and `rptmisc_var_uc` answers
# both, so exactly one of the two files writes PAR_UCSM. It reads the number of indices of
# UC_RHSMAP, which eqmain.mod L206-208 declare after the last line that sets %VAR_UC% (L197): five
# under YES, six otherwise. So the answer is the value the model was built with, not the run file's
# line, and it is the same question for both sources of a state:
# - a reference folder: GAMS's UC_RHSMAP in `postsolve/`, its dimension kept also without a member;
# - TIMES.jl's own model: `uc_setup` (src/model/equserco.jl) gives UC_RHSMAP the sixth index when
#   `var_uc` is false (M1.5 change 25).
# A state that does not declare UC_RHSMAP cannot tell, and stops there (`KeyError`).
# A stochastic run has %VAR_UC% YES (stages.stc L20), and so has a stepped one (initmty.mod L447,
# solve.stp L14): neither reaches par_uc.rpt.
#
# GAMS semantics relied on (docs/discrepancies.md): G3 and G24 (`$=`: an EPS is assigned, an absent
# value leaves the entry alone), G6 (EPS arithmetic, `GNum`), G8 and G27 (index filters), G26, G45 and
# G167 (`OPTION a < b`: the match of the indices; it replaces all that `a` held), G34 and G166 (division by
# EPS is an execution error; where GAMS evaluates `x*(1/a)`: the `DomainError` of L23 and L28).

"""
    par_uc!(st, suffix, eq; prefix="", index2=nothing) -> st

One include of par_uc.rpt: `suffix` is `%1`, `eq` is `%2` (`"EQE"`, `"EQG"` or `"EQL"`), `prefix`
is `%3` and `index2` the label `%4` puts first (neither, or `"S"` and `"1"`).

```
L12  %3PAR_UC%1(%4UC_N,'NONE','NONE','NONE') \$= %2_UC.M(UC_N);
L13  %3PAR_UC%1(%4UC_N,'NONE',T,'NONE')      \$= %2_UCT.M(UC_N,T);
L14  %3PAR_UC%1(%4UC_N,'NONE',T,S)           \$= %2_UCTS.M(UC_N,T,S);
L15  %3PAR_UC%1(%4UC_N,'NONE',T,'NONE')      \$= %2_UCSU.M(UC_N,T);
L16  %3PAR_UC%1(%4UC_N,'NONE',T,S)           \$= %2_UCSUS.M(UC_N,T,S);
L18  PAR_RTUS(R,'0',UC_N,ANNUAL)             \$= %2_UCR.M(R,UC_N);
L19  PAR_RTUS(R,T,UC_N,ANNUAL)               \$= %2_UCRT.M(R,T,UC_N);
L20  PAR_RTUS(R,T,UC_N,ANNUAL)               \$= %2_UCRSU.M(R,T,UC_N);
L21  OPTION PAR_URTS<PAR_RTUS,CLEAR=PAR_RTUS;
L22  %3PAR_UC%1(%4UC_N,R,'NONE','NONE')      \$= PAR_URTS(UC_N,R,'0','ANNUAL');
L23  %3PAR_UC%1(%4UC_N,R,T,'NONE')           \$= PAR_URTS(UC_N,R, T, 'ANNUAL')*(1/COEF_PVT(R,T));
L24  PAR_RTUS(R,T,UC_N,S)                    \$= %2_UCRTS.M(R,T,UC_N,S);
L25  PAR_RTUS(R,T,UC_N,S)                    \$= %2_UCRSUS.M(R,T,UC_N,S);
L26  LOOP(TSL,PAR_RTUS(R,T,UC_N,S)           \$= %2_UCRS.M(R,T,UC_N,TSL,S));
L27  OPTION PAR_URTS<PAR_RTUS,CLEAR=PAR_RTUS;
L28  %3PAR_UC%1(%4UC_N,R,T,S)                \$= PAR_URTS(UC_N,R,T,S)*(1/COEF_PVT(R,T));
L29  OPTION CLEAR=PAR_URTS;
```

- Every `\$=` writes over what an earlier line, or an earlier include, left at the same entry where
  its marginal is a value or EPS, and leaves it otherwise. So a dynamic row (L15, L16, L20, L25)
  replaces a static one, in L26 the last level of TSL the others, and a later include an earlier
  one: an EPS marginal of a UP row replaces the value of the LO row at the same entry. In TIMES's
  data a constraint is not static and dynamic in one region and period (ppmain.mod L1177).
- L12-16: the rows summed over regions, not undiscounted, under the region 'NONE'.
- L18-20 and L24-26 collect the rows by region in PAR_RTUS, L21 and L27 turn its indices round
  into PAR_URTS (the whole of PAR_URTS is replaced). What a row over several periods has is under
  the year '0' and is not undiscounted (L22).
- L23 and L28: the marginal times `1/COEF_PVT`, computed so and not as a quotient: the last digit
  differs. This is not R_DF of rptmisc.rpt L11, which has no division by zero. A COEF_PVT that is
  absent where PAR_URTS has an entry, or EPS anywhere, is GAMS's execution error (GAMS evaluates
  the line for an EPS divisor also where PAR_URTS has no entry), and a `DomainError` here. An
  absent COEF_PVT without an entry of PAR_URTS is no error.
- PAR_RTUS and PAR_URTS are empty at the end (L27, L29).

# GAMS: par_uc.rpt L10-29, v4.9.8
"""
function par_uc!(st::ReportState, suffix::AbstractString, eq::AbstractString; prefix::AbstractString="",
                 index2::Union{Nothing,AbstractString}=nothing)
    (prefix == "") == (index2 === nothing) ||
        throw(ArgumentError("par_uc.rpt is included with both last arguments or with neither: prefix=$(repr(prefix)), index2=$(repr(index2))"))
    sw = index2 === nothing ? () : (rpt_spelling(st, index2),)                    # %4, the first index
    UC_N, R, T, S = _rl_members(st, "UC_N"), _rl_members(st, "R"), _rl_members(st, "T"), _rl_members(st, "S")
    none, zero_, annual_ = rpt_spelling(st, "NONE"), rpt_spelling(st, "0"), rpt_spelling(st, "ANNUAL")
    marginal(fam) = rpt_marginal(st, eq * fam).values                             # %2_UC*.M, a value or EPS
    name = prefix * "PAR_UC" * suffix
    uc = _rm_vals(st, name)
    for ((n,), x) in marginal("_UC")                                              # L12
        (n,) in UC_N && (uc[(sw..., n, none, none, none)] = x)
    end
    ucnt!(fam) = for ((n, t), x) in marginal(fam)
        ((n,) in UC_N && (t,) in T) && (uc[(sw..., n, none, t, none)] = x)
    end
    ucnts!(fam) = for ((n, t, s), x) in marginal(fam)
        ((n,) in UC_N && (t,) in T && (s,) in S) && (uc[(sw..., n, none, t, s)] = x)
    end
    ucnt!("_UCT")                                                                 # L13
    ucnts!("_UCTS")                                                               # L14
    ucnt!("_UCSU")                                                                # L15
    ucnts!("_UCSUS")                                                              # L16
    # 1/COEF_PVT(R,T), for L23 and L28
    pvt = rpt_param(st, "COEF_PVT")
    function inverse(r, t)
        a = gv(pvt, (r, t))
        a.v == 0 && throw(DomainError((r, t), "par_uc.rpt L23, L28 (TIMES v4.9.8) divide by COEF_PVT($r,$t), which is " *
                                              (a.eps ? "EPS" : "absent") * ": GAMS has an execution error (division by zero)"))
        return GNum(1.0) / a
    end
    for ((r, t), x) in pvt.values                                                 # an EPS divisor: an error with or without an entry
        x == 0.0 && (r,) in R && (t,) in T && inverse(r, t)
    end
    # L18-20: the rows by region without a timeslice, at the members of ANNUAL
    annual = [s for (s,) in rpt_set(st, "ANNUAL").keys if (s,) in S]
    rtus = _rm_vals(st, "PAR_RTUS")
    for ((r, n), x) in marginal("_UCR"), s in annual                              # L18
        ((r,) in R && (n,) in UC_N) && (rtus[(r, zero_, n, s)] = x)
    end
    for fam in ("_UCRT", "_UCRSU"), ((r, t, n), x) in marginal(fam), s in annual  # L19, L20
        ((r,) in R && (t,) in T && (n,) in UC_N) && (rtus[(r, t, n, s)] = x)
    end
    # L21: PAR_URTS(n,r,y,s) is PAR_RTUS(r,y,n,s), read through `rtus`; then L22-23 and CLEAR=PAR_RTUS
    for (k, x) in rtus                                                            # L22
        r, y, n, s = k
        (y == zero_ && s == annual_ && (r,) in R && (n,) in UC_N) && (uc[(sw..., n, r, none, none)] = x)
    end
    for k in keys(rtus)                                                           # L23
        r, t, n, s = k
        (s == annual_ && (r,) in R && (t,) in T && (n,) in UC_N) || continue
        _sf_dassign!(uc, (sw..., n, r, t, none), _sf_gv(rtus, k) * inverse(r, t))
    end
    empty!(rtus)
    # L24-26: the rows by region and timeslice
    for fam in ("_UCRTS", "_UCRSUS"), ((r, t, n, s), x) in marginal(fam)          # L24, L25
        ((r,) in R && (t,) in T && (n,) in UC_N && (s,) in S) && (rtus[(r, t, n, s)] = x)
    end
    ucrs = marginal("_UCRS")
    for (tsl,) in rpt_set(st, "TSL").keys, ((r, t, n, l, s), x) in ucrs           # L26, in the order of TSL
        (l == tsl && (r,) in R && (t,) in T && (n,) in UC_N && (s,) in S) && (rtus[(r, t, n, s)] = x)
    end
    for k in keys(rtus)                                                           # L27-28
        r, t, n, s = k
        _sf_dassign!(uc, (sw..., n, r, t, s), _sf_gv(rtus, k) * inverse(r, t))
    end
    rpt_clear!(st, "PAR_RTUS")                                                    # L27
    rpt_clear!(st, "PAR_URTS")                                                    # L29
    return _rm_put!(st, name, uc)
end

"""
    par_uc_rptlite!(st; prefix="", index2=nothing) -> st

rptlite.rpt L161-164, "User constraints":

```
L161  \$IF %VAR_UC% == YES \$GOTO UC_DONE
L162  \$ BATINCLUDE par_uc.rpt SM EQE '%1' "%3"
L163  \$ BATINCLUDE par_uc.rpt SM EQG '%1' "%3"
L164  \$ BATINCLUDE par_uc.rpt SM EQL '%1' "%3"
```

Nothing when %VAR_UC% is YES (`rptmisc_var_uc`, the head of this file); otherwise `par_uc!` for the
FX, the LO and the UP rows, in this order, all into PAR_UCSM. `prefix` and `index2` are rptlite.rpt's
`%1` and `%3`: neither, or `"S"` and `"1"`. It reads nothing rptmisc.rpt writes.

# GAMS: rptlite.rpt L161-164, v4.9.8
"""
function par_uc_rptlite!(st::ReportState; prefix::AbstractString="", index2::Union{Nothing,AbstractString}=nothing)
    rptmisc_var_uc(st) && return st                                               # L161
    for eq in ("EQE", "EQG", "EQL")                                               # L162-164
        par_uc!(st, "SM", eq; prefix, index2)
    end
    return st
end

"""
    PAR_UC_STEP

The entry of `par_uc_rptlite!` for `RPT_STEPS` (src/report/rpt_state.jl), after the steps of
rptmisc.rpt (rptlite.rpt L156) and before rptlite.rpt L168, with the empty arguments of a run whose
SOLVEDA is not 1. Not pushed there by this file: the managing session lists the steps, in GAMS's
order.

# GAMS: rptlite.rpt L161-164; par_uc.rpt, v4.9.8
"""
const PAR_UC_STEP = ("par_uc", "rptlite.rpt L161-164; par_uc.rpt", st -> par_uc_rptlite!(st))
