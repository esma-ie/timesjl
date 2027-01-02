# User constraints (the EQ(l)_UC* families): eqmain.mod L197, L205-232,
# equcwrap.mod, equserco.mod and the uc_*.mod term files.
#
# GAMS: eqmain.mod L208-226 (the generation maps UC_TMAP, UC_RHSMAP, UC_UT,
# UC_UTS, UC_RTSUC) and L229 (`$BATINCLUDE equcwrap.mod E BD '' SUM(BD$ ,1)
# NOT`); equcwrap.mod L13-42; equserco.mod L23-120; uc_flo.mod, uc_ncap.mod,
# uc_cap.mod, uc_act.mod, uc_com.mod, uc_ire.mod and uc_pasti.mod, v4.9.7.
#
# eqmain.mod L229-232 includes equcwrap.mod four times and %VAR_UC% picks which
# act (equcwrap.mod L13, `uc_includes`; M1.5 change 25):
# - VAR_UC YES, the slack form: the first only (`E BD`). Every row is then
#   `LHS =E= VAR_UC*(...) [+ UC_TIME term]` and the right-hand-side bounds sit
#   on the VAR_UC* slack variables (bnd_ucw.mod, `bnd_ucw!` in bndmain.jl);
# - anything else, the typed form: the other three (`E 'FX'`, `G 'LO'`,
#   `L 'UP'`). Every row is then `LHS =E=/=G=/=L= UC_RHS*(..,bd) [+ UC_TIME
#   term]`, one per bound type with a record, with no slack variable; an 'N'
#   right-hand side gives no row. The maps of eqmain.mod L207-210 then carry
#   the bound type as one more index.
# The left-hand sides are the same. `var_uc` decides as GAMS does.
#
# Translated: the four non-dynamic families whose equserco %8 is 0, with
# HS = 'LHS' (equserco.mod L28) and the terms of uc_flo, uc_ncap, uc_cap,
# uc_act, uc_com (PRD and NET) and uc_ire:
#   equcwrap L26  EQE_UCT(UC_N,T)        region sum, timeslice sum
#   equcwrap L28  EQE_UCRT(R,T,UC_N)     timeslice sum
#   equcwrap L30  EQE_UCTS(UC_N,T,S)     region sum
#   equcwrap L32  EQE_UCRTS(R,T,UC_N,S)  no sum
# and the four dynamic (UC_T_SUCC) families whose %8 is 1, in the LHS
# direction (equserco.mod L52-78: terms at T on the LHS, at T+1 on the RHS,
# through UC_TMAP 'N'; `uc_dyn!`) or, when UC_DYNDIR has an 'RHS' entry, in
# the RHS direction (L80-106: terms at T on the LHS, at T-1 on the RHS, or
# at the periods the CUMSUM, CUM+ and SYNC attributes pick through UC_TMAP,
# less the past investments of uc_pasti.mod in the first period;
# `uc_dyn_rhs!`, M1.3 change 21), with the GROWTH attribute:
#   equcwrap L34  EQE_UCSU(UC_N,T)       region sum, timeslice sum
#   equcwrap L36  EQE_UCRSU(R,T,UC_N)    timeslice sum
#   equcwrap L38  EQE_UCRSUS(R,T,UC_N,S) no sum
#   equcwrap L40  EQE_UCSUS(UC_N,T,S)    region sum
# and the two multi-period families whose %8 is 2 (period sums over
# UC_T_SUM with the FPD factor of cumulative constraints, plus UC_CUMFLO and
# UC_CUMCOM terms; `uc_several_lhs!`):
#   equcwrap L22  EQE_UC(UC_N)           region, period and timeslice sums
#   equcwrap L24  EQE_UCR(R,UC_N)        period and timeslice sums
# and the timeslice-level family whose %8 is S (equserco.mod L30: HS = SIDE),
# for user constraints whose UC_ATTR names a timeslice level (UC_DS):
#   equcwrap L42  EQE_UCRS(R,T,UC_N,TSL,S) the LHS side at S, the RHS side
#                                           at the previous slice RS_PREV
# Macro expansions: %EQ% -> EQ, %VAR%/%VARV%/%SWFLO% -> VAR, %SOW%/%SWT%/
# %SWS%/%SWD% -> '' (setglobs.gms L348); %R_T% -> 'R,T' (maindrv.mod L39);
# RTS(S) -> S; the STAGES lines of equcwrap.mod L16-17 and equserco.mod L55
# drop out (%SWTD%, the dynamic families' %5, is then unused); %cal_red% is
# cal_nored.red (cal_red.jl).
#
# Nothing of the file is refused any more:
# - the climate terms of the RHS direction (L101, uc_cli.mod) came in
#   M1.7 change 8 (`uc_cli!`, src/ext/cli/equ_ext.jl); nested constraints,
#   L76 and L99: UC_GMAP_U/UC_UCN, in M1.3 change 46 (`uc_ucn!`).
# - (none of the UC_ATTR attributes: ONLINE, uc_cap.mod L36-42, came in
#   M1.3 change 44; the others were translated before: PERIOD, NEWFLO, PERDISC, EFF, CAPACT,
#   BUILDUP and COST/DELIV/TAX/SUB in M1.3 change 22; ANNUL with INVCOST,
#   INVTAX and INVSUB, uc_ncap.mod L39 with CST_ANNC of eqbndcst.mod L49-77,
#   in change 42).
# The capacity-related flows of uc_flo.mod L50-59 (UC_CAPFLO, cal_caps.mod) are
# translated since M1.3 change 58 (`uc_capflo!`, `cal_caps!`).
# Read from the pre-solve dump (computed elsewhere): UC_RHS*, UC_ON,
# UC_R_*/UC_T_*/UC_TS_* maps, UC_GMAP_*/UC_MAP_*, UC_ATTR, UC_DYNDIR, LAGT,
# UC_SIGN, RHS_COMBAL/RHS_COMPRD, RTP_OFF (eqmain.mod L199-202 add to it;
# read after those changes), LEAD, M, B, MIYR_1, RTP_CPTYR, COEF_CPT,
# NCAP_PASTI.

"""
    var_uc_value(tm) -> Union{String,Nothing}

The text %VAR_UC% holds in the files that read it from eqmain.mod L197 on (`nothing` when it is not
set), which every test of it compares with YES. Three lines of the source set it before that:

    \$IF SET STEPPED \$SETGLOBAL VAR_UC YES                                 (initmty.mod L447; a stepped run, L445-446)
    \$IF %SYSTEM.LICENSELEVEL%==2 \$SETGLOBAL VAR_UC YES                    (initmty.mod L448; `licence_level2`)
    \$IFE CARD(UC_TIME)+CARD(UC_UCN)>0 \$SETGLOBAL VAR_UC YES               (eqmain.mod L197)

A table made from a run file (`maindrv_switches`: `run_model`, `run_switches`) holds VAR_UC as GAMS has it where
the run reaches maindrv.mod, so L447 and L448 have acted in it already, each in its place among the run's own lines:
a `\$SETGLOBAL VAR_UC NO` before `\$BATINCLUDE initmty.mod` is replaced by their YES, one after it replaces that
YES. The table's `VAR_UC_SCOPE` says what the value is, and only L197 is left to apply:

- "SET", a `\$SET` of the run file (scoped): it hides every global the source sets (G62), so the value stays;
- "SETGLOBAL", a global of the run or of the source: YES with UC_TIME or UC_UCN data (L197), else the value;
- "UNSET", no value there, in a run with TIMESTEP or at level 2 (a TIMESTEP set after initmty.mod, which L446
  does not see; a `\$DROPGLOBAL VAR_UC` after initmty.mod): YES with the data, else not set.

In a stochastic run a fourth line comes between maindrv.mod and L197: stages.stc L20, `\$SETGLOBAL VAR_UC YES`.
`var_uc_stages!` applies it to the table, so this function then finds YES, or the run has stopped there (L21).

A stepped run where the result is not YES stops, as GAMS does (solve.stp L14; in `run_model` the DD reader meets that
line first and stops there). Checked against GAMS 54.6.1 on 990
small programs (G132; the lines named here in their places).

A table without `VAR_UC_SCOPE` is made by hand (a state that starts from a GAMS dump) or comes from an ordinary run
below level 2 that leaves VAR_UC unset. It says nothing of the place of a line:
- no VAR_UC: YES in a stepped run, at level 2 or with the data, else not set;
- VAR_UC YES: YES; another value: kept where none of the three lines acts, and an error where one does, since
  GAMS keeps it or takes YES by its scope and place, and either reading could be wrong.
A table made by hand that gives the scope is read as one made from a run file: its VAR_UC is the value GAMS has at
maindrv.mod, after L447 and L448.

One pair of quotes is taken off, as `\$SET` and `\$IF` do. An empty value (`\$SET VAR_UC` with nothing after it, or
`\$SET VAR_UC ''`) is read as not set; GAMS does not compile such a run file (equserco.mod L114, errors 597 and
119), and TIMES.jl gives no message, but for the stop of a stepped run.

The CARD of L197 is taken when GAMS compiles the line, so it counts the records of the data (EPS
included, zeros not). `note_uc_card!` keeps it before the interpolation, which can empty UC_UCN:
fillparm.gms L54 resets an interpolation option at year 0 to MIN(0,option), so a UC_UCN that holds
nothing but positive options there (other than 2, 12, ..., which fill in EPS) has no record afterwards. filparam.gms
empties no UC_TIME, but coef_ext.vda L57 can: it zeroes the milestone years of every constraint and region
(of REG) in UC_TIME that is not in UC_ON (one with no right-hand side and no UC_DYNBND record, ppmain.mod
L1122-1131 and L1209, or one L56 switched off for a -13 at year 0),
so a UC_TIME with no other record than those is empty at the coef checkpoint. A state that starts from a
GAMS dump made after the interpolation has no such note, and the state itself is read (U50).

GAMS: initmty.mod L445-448, preppm.mod L174-175, fillparm.gms L54, coef_ext.vda L55-57, eqmain.mod L197, solve.stp L14, stages.stc L20-21, v4.9.8.
"""
function var_uc_value(tm::TimesModel)
    v = _unquoted(gswitch(tm, "VAR_UC", ""))
    v == "YES" && return v
    scope = get(tm.switches, VAR_UC_SCOPE, "")
    data = haskey(tm.switches, UC_CARD) || uc_card(tm)
    if scope in ("SET", "SETGLOBAL", "UNSET")                      # the value at maindrv.mod, after initmty.mod L447-448
        data && (scope != "SET" || isempty(v)) && return "YES"                                        # eqmain.mod L197
    elseif stepped(tm) || licence_level2(tm) || data               # made by hand: no scope and no place
        isempty(v) && return "YES"
        throw(ArgumentError("VAR_UC is $v where the source sets it YES (initmty.mod L447-448 or eqmain.mod L197): GAMS keeps $v or takes " *
                            "YES by the scope and the place of the run file's line; the switch table needs $VAR_UC_SCOPE = SET (a \$SET of the " *
                            "run file) or SETGLOBAL (a global), with VAR_UC as GAMS has it where the run reaches maindrv.mod"))
    end
    if stepped(tm)
        what = isempty(v) ? "not set or empty where the run reaches maindrv.mod" :
               scope == "SET" ? "$v, set by the run file's own \$SET" : "$v, a global that initmty.mod L447 did not replace"
        throw(ArgumentError("VAR_UC is $what, in a stepped run: GAMS stops (solve.stp L14: Invalid VAR_UC setting for stepped mode)"))
    end
    return isempty(v) ? nothing : v
end

"""
The key of `tm.switches` that holds GAMS's `%SYSTEM.LICENSELEVEL%`, written by `maindrv_switches` (so by
`run_model` and `run_switches`) when their `licence_level` is not 0. A table without it is level 0 (K3). No line
of a run file gives this key: a control's name has no dot. `var_uc_value` reads it only in a table without
`VAR_UC_SCOPE`.
"""
const LICENCE_LEVEL = "SYSTEM.LICENSELEVEL"

"`\$IF %SYSTEM.LICENSELEVEL%==2`, a demo or community licence (initmty.mod L448, v4.9.8)."
licence_level2(tm::TimesModel) = get(tm.switches, LICENCE_LEVEL, "0") == "2"

"The value without one pair of quotes, as `\$SET` takes it off (G132)."
_unquoted(v::AbstractString) = length(v) >= 2 && v[1] == v[end] && v[1] in ('\'', '"') ? v[nextind(v, 1):prevind(v, end)] : String(v)

"CARD(UC_TIME)+CARD(UC_UCN) > 0 on the state (eqmain.mod L197)."
uc_card(tm::TimesModel) = !isempty(gparam_opt(tm.data, "UC_TIME", 3)) || !isempty(gparam_opt(tm.data, "UC_UCN", 5))

"The key of `tm.switches` that `note_uc_card!` sets when UC_TIME or UC_UCN came with data."
const UC_CARD = "UC_TIME+UC_UCN"

"""
    note_uc_card!(tm) -> tm

Keep `uc_card` of the data, before the interpolation: eqmain.mod L197 is a compile-time `\$IFE` (v4.9.8).
It is kept with the switches, as the other compile-time facts of the data are (`data_switches!`), so that
it goes along when a run's state is carried into another TimesModel (the gate's chain from the input dump
does that at every checkpoint; the cache stays behind).
"""
function note_uc_card!(tm::TimesModel)
    uc_card(tm) ? (tm.switches[UC_CARD] = "YES") : delete!(tm.switches, UC_CARD)
    return tm
end

"""
The key of `tm.switches` that says what VAR_UC is where the run reaches maindrv.mod (`var_uc_value`): "SET" (a
`\$SET` of the run file), "SETGLOBAL" (a global, the run's or the source's) or "UNSET" (no value, written only in a
run with TIMESTEP or at licence level 2). Written by `switch_table` and `maindrv_switches`.
"""
const VAR_UC_SCOPE = "VAR_UC_SCOPE"

"""
    var_uc_stages!(tm) -> tm

stages.stc L20-21 (v4.9.8):

    \$SETGLOBAL VAR_UC YES
    \$IF NOT %VAR_UC%==YES \$ABORT Invalid VAR_UC setting in stochastic mode - abort.

VAR_UC is YES from there on, unless a `\$SET` of the run file hides that with another value: GAMS stops
(G132), and so does TIMES.jl. L20 comes after every line of the run file, so a global is replaced wherever it stands,
and a VAR_UC that is not set gets a value. A switch table made by hand with such a value and no `VAR_UC_SCOPE` is read
here as a `\$SETGLOBAL`: YES, without a message, where `var_uc_value` stops on the same table in a stepped run, at
licence level 2 or with UC_TIME or UC_UCN data. No run file gives such a table: `switch_table` writes the scope
with every VAR_UC.
"""
function var_uc_stages!(tm::TimesModel)
    v = _unquoted(gswitch(tm, "VAR_UC", ""))
    get(tm.switches, VAR_UC_SCOPE, "") == "SET" && v != "YES" &&
        throw(ArgumentError("VAR_UC is $v, set by the run file's own \$SET, in a stochastic run: GAMS stops (stages.stc L21: Invalid VAR_UC setting in stochastic mode)"))
    tm.switches["VAR_UC"] = "YES"
    get(tm.switches, VAR_UC_SCOPE, "") == "UNSET" && (tm.switches[VAR_UC_SCOPE] = "SETGLOBAL")     # L20 has set it
    return tm
end

"""
    var_uc(tm) -> Bool

Whether the user constraints take the slack form: `\$IF %VAR_UC%==YES`, case-exact (`yes` is not YES), on
`var_uc_value`. Read so by eqmain.mod L206, equcwrap.mod L13, equserco.mod L112-114, bndmain.mod
L69, dynslite.vda L126, mod_equa.mod L167 and solve.stp L14 (v4.9.8).
"""
var_uc(tm::TimesModel) = var_uc_value(tm) == "YES"

"`\$IFI %VAR_UC%==YES`, blind to case: pp_qack.mod L53 alone (UC_GMAP_U, the nested constraints), v4.9.8."
var_uc_anycase(tm::TimesModel) = uppercase(something(var_uc_value(tm), "")) == "YES"

"""
    uc_includes(tm) -> Tuple of (equation type, bound type or nothing)

The equcwrap.mod includes of eqmain.mod L229-232 that act (equcwrap.mod L13, `\$IF %6 %VAR_UC%==YES
\$EXIT`, %6 being NOT in the first):

    \$BATINCLUDE equcwrap.mod E BD '' SUM(BD\$ ,1) NOT        VAR_UC YES
    \$BATINCLUDE equcwrap.mod E "'FX'" ",'FX'"               VAR_UC not YES
    \$BATINCLUDE equcwrap.mod G "'LO'" ",'LO'"
    \$BATINCLUDE equcwrap.mod L "'UP'" ",'UP'"

GAMS: eqmain.mod L229-232, equcwrap.mod L13, v4.9.8.
"""
uc_includes(tm::TimesModel) = var_uc(tm) ? (("E", nothing),) : (("E", "FX"), ("G", "LO"), ("L", "UP"))

"""
    uc_rhs!(rhs, tm, bd, var, varkey, par, parkey) -> rhs

The head of a row's right side, equserco.mod L112-114:

    \$IF %VAR_UC% == YES        %9                 the slack variable `var(varkey)` (`bd` nothing)
    \$IF NOT %VAR_UC% == YES    %10\$(%10 NE 0)     the right-hand side `par(parkey,bd)`; an EPS adds nothing (G12)

GAMS: equserco.mod L112-114, v4.9.8.
"""
function uc_rhs!(rhs::JuMP.AffExpr, tm::TimesModel, bd, var::String, varkey::Tuple, par::String, parkey::Tuple)
    bd === nothing && return addterm!(rhs, GNum(1.0), tm, var, varkey...)
    x = gv(gparam(tm, par), (parkey..., bd))
    return iszero(x.v) ? rhs : addconst!(rhs, x)
end

"""
    uc_time_const!(rhs, terms) -> rhs

Add the UC_TIME constant of a row, equserco.mod L117-118: the sum of `terms` first, as GAMS evaluates the
SUM, then that to the right-hand side already there. In GAMS +INF and -INF add to 0, within the SUM and
between the two (54.6.1, G133), where floating point gives NaN.

GAMS: equserco.mod L112-118, v4.9.8.
"""
function uc_time_const!(rhs::JuMP.AffExpr, terms)
    add(a, b) = isinf(a) && b == -a ? 0.0 : a + b
    rhs.constant = add(rhs.constant, foldl(add, (x.v for x in terms); init=0.0))
    return rhs
end

"""
    uc_row!(tm, name, key, eqtype, lhs, rhs) -> Union{ConstraintRef,Nothing}

`gconstraint!` for a user-constraint row, whose right side can hold an infinite constant in the typed
form (an INF in the data). What GAMS 54.6.1 does with one (G133):

| right-hand side | =E= | =G= | =L= |
| --- | --- | --- | --- |
| +INF, with a variable | stop | stop | free row (=N=) |
| -INF, with a variable | stop | free row | stop |
| +INF, no variable | stop | stop | no row |
| -INF, no variable | no row | no row | no row |

So the check of a row with no variable lets every -INF pass, in =E= and =L= too. A term with an EPS
coefficient is a variable here (G5). The free row has a zero right-hand side.

GAMS: equserco.mod L23 (the row), L110-118 (its sense and right side), v4.9.8.
"""
function uc_row!(tm::TimesModel, name::AbstractString, key::Tuple, eqtype::String, lhs::JuMP.AffExpr, rhs::JuMP.AffExpr)
    b = rhs.constant
    isfinite(b) && return gconstraint!(tm, name, key, eqtype, lhs, rhs)
    eps = _eps_exprs(tm)
    empty = !(lhs in eps || rhs in eps) && _all_cancel(lhs, rhs)          # as `gconstraint!` decides it
    (b == Inf && eqtype == "L") || (b == -Inf && (eqtype == "G" || empty)) ||
        throw(ArgumentError("$(colname(uppercase(name), key)): a right-hand side of $b in an =$eqtype= row; GAMS stops (RHS value will cause infeasibility)"))
    lhs.constant = 0.0
    rhs.constant = 0.0
    return gconstraint!(tm, name, key, "N", lhs, rhs)                     # no row when `empty`
end

_gset_from(name::String, keys::Vector{NTuple{N,String}}, d::DumpData) where {N} =
    (k = unique(keys); gams_sort!(k, d); GamsSet{N}(name, k, Set(k)))

"BD (initsys.mod): the bound types of the typed user-constraint rows."
const UC_BD = ("LO", "UP", "FX")

"""
    uc_setup(tm) -> NamedTuple (rhsmap, ut, uts, rtsuc)

The user-constraint generation maps eqmain.mod computes before the UC
equations. With VAR_UC YES (%UCBD% = %TMP% = %TAKE% = '', L205):

    IF(CARD(UC_RHSRT), OPTION R_UCT < UC_RHSRT, R_UC < UC_TS_SUM;
      UC_RHSTMP(R_UCT(R_UC(R,UC_N),T),ANNUAL,'SEVERAL')\$UC_T_EACH(R,UC_N,T) = YES;
      UC_RHSTMP(R_UCT(R_UC(R,UC_N),T),ANNUAL,'DYNAMIC')\$UC_T_SUCC(R,UC_N,T) = YES);
    IF(CARD(UC_RHSRTS), OPTION RUCTS < UC_RHSRTS;
      UC_RHSTMP(RUCTS(UC_T_EACH(UC_R_EACH(R,UC_N),T),S),'EACH')\$UC_TS_EACH(R,UC_N,S) = YES;
      UC_RHSTMP(RUCTS(UC_T_SUCC(UC_R_EACH(R,UC_N),T),S),'SUCC')\$UC_TS_EACH(R,UC_N,S) = YES;
      UC_RHSTMP(RUCTS(UC_T_EACH(UC_R_EACH(R,UC_N),T),S),UC_NUMBER(TSL))\$(TS_GROUP(R,TSL,S)\$UC_DS(R,UC_N,TSL)) = YES);
    OPTION UC_RTSUC < UC_T_SUCC, UC_RHSMAP < UC_RHSTMP, UC_UT < UC_RHST, UC_UTS < UC_RHSTS;

With VAR_UC not YES (L206: %UCBD% = ',BD', %TMP% = ',LIM', %TAKE% = `UC_RHSRT(R,UC_N,T,BD)\$`) the
maps carry the bound type as their last index: UC_RHSMAP(REG,T,UC_N,UC_NUMBER,S,BD),
UC_UT(UC_N,ALLYEAR,LIM), UC_UTS(UC_N,ALLYEAR,TS,LIM) and RUCTS(ALL_REG,UC_N,ALLYEAR,TS,LIM). The
first two lines read

      UC_RHSTMP(R_UCT(R_UC(R,UC_N),T),ANNUAL,BD,'SEVERAL')\$(UC_RHSRT(R,UC_N,T,BD)\$UC_T_EACH(R,UC_N,T)) = YES;

(and 'DYNAMIC' likewise), the others `RUCTS(..,T),S,BD)`. BD is {LO, UP, FX}, so an 'N' right-hand side
enters UC_UT and UC_UTS (LIM holds N) but not UC_RHSMAP, and no equcwrap include reads it.

`OPTION a < b` projects b onto a, matching indices by their domain sets:
UC_RHSMAP(REG,T,UC_N,UC_NUMBER,S) from UC_RHSTMP(REG,UC_N,T,S,UC_NUMBER),
UC_RTSUC(ALL_R,ALLYEAR,UC_N) from UC_T_SUCC(ALL_R,UC_N,ALLYEAR). R ranges
over REG and T over MILESTONYR. The UC_DS line (L224) gives the RS family
its rows: one per slice S of the level TSL named in UC_DS, with UC_NUMBER =
TSL (setglobs.gms L121: UC_NUMBER holds the level names). ppmain.mod L1114
removes UC_TS_EACH for those constraints, so the EACH lines skip them.

In the model of one step of a stepped run (`stp_is_step`) the maps are the
stored ones: eqmain.mod builds them once, before solve.stp, from the user
constraints' period sets as the data give them, and the loop of the steps
changes only UC_RTSUC (solve.stp L195). The period sets a step cuts down
(UC_T_EACH, UC_T_SUCC; L141-159) are not read again for them.

GAMS: eqmain.mod L205-226; solve.stp L195, v4.9.8.
"""
function uc_setup(tm::TimesModel)
    get!(tm.cache, "UC_SETUP") do
        d = tm.data
        if stp_is_step(tm)
            return (; rhsmap=gset_opt(d, "UC_RHSMAP", 5), ut=gset_opt(d, "UC_UT", 2),
                    uts=gset_opt(d, "UC_UTS", 3), rtsuc=gset_opt(d, "UC_RTSUC", 3))
        end
        reg, milestonyr = gset(tm, "REG"), gset(tm, "MILESTONYR")
        uc_rhsrt, uc_rhsrts = gparam(tm, "UC_RHSRT"), gparam(tm, "UC_RHSRTS")
        t_each, t_succ = gset(tm, "UC_T_EACH"), gset(tm, "UC_T_SUCC")
        r_each, ts_each, ts_sum = gset(tm, "UC_R_EACH"), gset(tm, "UC_TS_EACH"), gset(tm, "UC_TS_SUM")
        uc_ds = gset_opt(d, "UC_DS", 3)
        tsl_of_rn = indexby(uc_ds, (1, 2))                            # (r,n) -> UC_DS(r,n,tsl)
        ts_group = gset(tm, "TS_GROUP")
        rtsuc = _gset_from("UC_RTSUC", [(k[1], k[3], k[2]) for k in t_succ], d)
        if !var_uc(tm)                                                # L206: one more index, the bound type
            tmp6 = NTuple{6,String}[]                                 # UC_RHSTMP(REG,UC_N,T,S,BD,UC_NUMBER)
            r_uc = Set((k[1], k[2]) for k in ts_sum)
            for (r, n, t, bd) in uc_rhsrt.keys                        # L216-220, %TAKE% = UC_RHSRT(R,UC_N,T,BD)$
                (bd in UC_BD && (r,) in reg && (t,) in milestonyr && (r, n) in r_uc) || continue
                (r, n, t) in t_each && push!(tmp6, (r, n, t, "ANNUAL", bd, "SEVERAL"))
                (r, n, t) in t_succ && push!(tmp6, (r, n, t, "ANNUAL", bd, "DYNAMIC"))
            end
            for (r, n, t, s, bd) in uc_rhsrts.keys                    # L221-225, RUCTS(..,S,BD) < UC_RHSRTS
                (bd in UC_BD && (r,) in reg && (t,) in milestonyr && (r, n) in r_each) || continue
                if (r, n, s) in ts_each
                    (r, n, t) in t_each && push!(tmp6, (r, n, t, s, bd, "EACH"))
                    (r, n, t) in t_succ && push!(tmp6, (r, n, t, s, bd, "SUCC"))
                end
                (r, n, t) in t_each || continue
                for (_, _, tsl) in get(tsl_of_rn, (r, n), _NO3)
                    (r, tsl, s) in ts_group && push!(tmp6, (r, n, t, s, bd, tsl))
                end
            end
            return (; rhsmap=_gset_from("UC_RHSMAP", [(r, t, n, num, s, bd) for (r, n, t, s, bd, num) in tmp6], d),
                    ut=_gset_from("UC_UT", collect(gparam(tm, "UC_RHST").keys), d),
                    uts=_gset_from("UC_UTS", collect(gparam(tm, "UC_RHSTS").keys), d), rtsuc)
        end
        tmp = NTuple{5,String}[]                                      # UC_RHSTMP(REG,UC_N,T,S,UC_NUMBER)
        if !isempty(uc_rhsrt)                                         # L216-220
            r_uc = Set((k[1], k[2]) for k in ts_sum)                  # R_UC < UC_TS_SUM
            for (r, n, t) in unique((k[1], k[2], k[3]) for k in uc_rhsrt.keys)   # R_UCT < UC_RHSRT
                ((r,) in reg && (t,) in milestonyr && (r, n) in r_uc) || continue
                (r, n, t) in t_each && push!(tmp, (r, n, t, "ANNUAL", "SEVERAL"))
                (r, n, t) in t_succ && push!(tmp, (r, n, t, "ANNUAL", "DYNAMIC"))
            end
        end
        if !isempty(uc_rhsrts)                                        # L221-225
            for (r, n, t, s) in unique((k[1], k[2], k[3], k[4]) for k in uc_rhsrts.keys)   # RUCTS < UC_RHSRTS
                ((r,) in reg && (t,) in milestonyr && (r, n) in r_each && (r, n, s) in ts_each) || continue
                (r, n, t) in t_each && push!(tmp, (r, n, t, s, "EACH"))
                (r, n, t) in t_succ && push!(tmp, (r, n, t, s, "SUCC"))
            end
            # L224: UC_RHSTMP(RUCTS(UC_T_EACH(UC_R_EACH(R,UC_N),T),S),UC_NUMBER(TSL))
            #         $(TS_GROUP(R,TSL,S)$UC_DS(R,UC_N,TSL)) = YES;
            for (r, n, t, s) in unique((k[1], k[2], k[3], k[4]) for k in uc_rhsrts.keys)
                ((r,) in reg && (t,) in milestonyr && (r, n) in r_each && (r, n, t) in t_each) || continue
                for (_, _, tsl) in get(tsl_of_rn, (r, n), _NO3)
                    (r, tsl, s) in ts_group && push!(tmp, (r, n, t, s, tsl))
                end
            end
        end
        rhsmap = _gset_from("UC_RHSMAP", [(r, t, n, num, s) for (r, n, t, s, num) in tmp], d)
        ut = _gset_from("UC_UT", [(k[1], k[2]) for k in gparam(tm, "UC_RHST").keys], d)
        uts = _gset_from("UC_UTS", [(k[1], k[2], k[3]) for k in gparam(tm, "UC_RHSTS").keys], d)
        (; rhsmap, ut, uts, rtsuc)
    end
end

"""
UC_ATTR attributes refused (UC_NAME, initsys.mod L120-129): none since M1.3
change 44, which translated ONLINE (uc_cap.mod L36-42, the VDA RS family's
VAR_UPS terms, `uc_cap_online!`). The other names were translated before:
ANNUL and the names UC_MAPCOST maps to it (INVCOST, INVTAX, INVSUB), the
annual costs CST_ANNC of eqbndcst.mod L49-77 in the RHS direction of a
dynamic constraint (uc_ncap.mod L39; M1.3 change 42); GROWTH and PERDISC;
the UC_DYNT types N, CUMSUM, CUM+ and SYNC, which pick UC_TMAP entries in the RHS direction (equserco.mod L83;
M1.3 change 21); PERIOD, NEWFLO, EFF, CAPACT, BUILDUP and the cost
attributes COST, DELIV, TAX and SUB (the uc_*.mod factors; change 22); NET
and the old cost names FLO_COST ... NCAP_ISUB, which act only in
preprocessing (preppm.mod L41-43, ppmain.mod L1157); CAPFLO, whose only
effect is UC_CAPFLO (uc_flo.mod L50-59, M1.3 change 58); YES, set only under %CLI%
(init_ext.vda L129, `uc_cli_attr!`), which marks a constraint with a climate term as dynamic.
"""
const UC_ATTR_REFUSED = ()

"""
    uc_context(tm) -> NamedTuple

Sets, parameters and incidence maps the uc_*.mod terms read, built once.
"""
function uc_context(tm::TimesModel)
    get!(tm.cache, "UC_CONTEXT") do
        rtp_vintyr = gset(tm, "RTP_VINTYR")
        attr = gset(tm, "UC_ATTR")
        (modlyear = gset(tm, "MODLYEAR"),                                      # V: setglobs.gms L147
         milestonyr = gset(tm, "MILESTONYR"),
         rs_fr = gparam(tm, "RS_FR"),
         rtcs_fr = gparam(tm, "RTCS_FR"),
         rs_below = gset(tm, "RS_BELOW"),
         vint_of_rtp = indexby(rtp_vintyr, (1, 3, 4)),                         # (r,t,p) -> RTP_VINTYR(r,v,t,p)
         varf_of_rtpc = indexby(gset(tm, "RTPCS_VARF"), (1, 2, 3, 4)),        # (r,t,p,c) -> (r,t,p,c,ts)
         rtp = gset(tm, "RTP"),
         rtp_off = gset(tm, "RTP_OFF"),
         rtp_vara = gset(tm, "RTP_VARA"),
         rpc_aire = gset(tm, "RPC_AIRE"),
         prc_actflo = gparam(tm, "PRC_ACTFLO"),
         prc_capact = gparam(tm, "PRC_CAPACT"),
         com_ie = gparam(tm, "COM_IE"),
         ts_of_rp = indexby(gset(tm, "PRC_TS"), (1, 2)),                      # (r,p) -> PRC_TS(r,p,ts)
         mapflo_of_nr = indexby(gset(tm, "UC_MAP_FLO"), (1, 2, 3)),           # (n,side,r) -> (n,side,r,p,c)
         gmapp_of_rnk = indexby(gset(tm, "UC_GMAP_P"), (1, 2, 3)),            # (r,n,grp) -> (r,n,grp,p)
         gmapc_of_rnk = indexby(gset(tm, "UC_GMAP_C"), (1, 2, 3)),            # (r,n,var) -> (r,n,var,c,grptype)
         mapire_of_nr = indexby(gset(tm, "UC_MAP_IRE"), (1, 2)),              # (n,r) -> (n,r,p,c,ie)
         rhs_combal_of_rtc = indexby(gset(tm, "RHS_COMBAL"), (1, 2, 3)),      # (r,t,c) -> (r,t,c,ts)
         rhs_comprd_of_rtc = indexby(gset(tm, "RHS_COMPRD"), (1, 2, 3)),
         uc_attr = attr,
         # (r,n,side,grp) -> the UC_COST attributes of the group, in set order
         cost_of_rnsg = indexby(_gset_from("UC_ATTR/cost", [k for k in attr.keys if k[5] in UC_COST], tm.data),
                                (1, 2, 3, 4)),
         uc_dt = gset(tm, "UC_DT"),
         fpd = gparam(tm, "FPD"),
         lead = gparam(tm, "LEAD"),
         coef_pvt = gparam(tm, "COEF_PVT"),
         coef_rpti = gparam(tm, "COEF_RPTI"),
         rvpt = gset(tm, "RVPT"),                                              # eqmain.mod L199-201
         rvpt_to = indexby(gset(tm, "RVPT"), (1, 3, 4)),                      # (r,p,t) -> RVPT(r,v,p,t)
         rvpt_from = indexby(gset(tm, "RVPT"), (1, 2, 3)),                    # (r,v,p) -> RVPT(r,v,p,t)
         rdcur_of_r = indexby(gset(tm, "RDCUR"), (1,)),                       # r -> RDCUR(r,cur)
         tsann_of_ts = indexby(gset(tm, "TS_ANN"), (1,)),                     # ts -> TS_ANN(ts,sl)
         ob_fcos = gparam(tm, "OB_FCOS"),                                      # OBJ_FCOST(r,y,p,c,s,m) = OB_FCOS(r,p,c,s,m,y)
         ob_fdel = gparam(tm, "OB_FDEL"),
         ob_ftax = gparam(tm, "OB_FTAX"),
         ob_act = gparam(tm, "OB_ACT"),                                        # OBJ_ACOST(r,y,p,m) = OB_ACT(r,p,m,y)
         ob_icost = gparam(tm, "OB_ICOST"),                                    # OBJ_ICOST(r,y,p,m) = OB_ICOST(r,p,m,y)
         ob_itax = gparam(tm, "OB_ITAX"),
         ob_isub = gparam(tm, "OB_ISUB"),
         cst_annc = gparam(tm, "CST_ANNC"),                                    # eqbndcst.mod L55-75 (r,tt,p,t,uc_name,cur)
         obj_compd = gparam(tm, "OBJ_COMPD"),                                  # (r,t,c,ts,costype,cur)
         obj_comnt = gparam(tm, "OBJ_COMNT"),
         uc_sign = gparam(tm, "UC_SIGN"),                                      # initsys.mod L116
         uc_flo = gparam(tm, "UC_FLO"),
         uc_act = gparam(tm, "UC_ACT"),
         uc_ncap = gparam(tm, "UC_NCAP"),
         uc_cap = gparam(tm, "UC_CAP"),
         uc_com = gparam(tm, "UC_COM"),
         uc_ire = gparam(tm, "UC_IRE"),
         capflo_of_nsr = indexby(gset(tm, "UC_CAPFLO"), (1, 2, 3)),          # (n,side,r) -> UC_CAPFLO(n,side,r,p,c)
         rpcs_var_of_rpc = indexby(gset(tm, "RPCS_VAR"), (1, 2, 3)))         # (r,p,c) -> RPCS_VAR(r,p,c,ts)
    end
end

const _NO2 = NTuple{2,String}[]
const _NO3 = NTuple{3,String}[]
const _NO4 = NTuple{4,String}[]
const _NO5 = NTuple{5,String}[]

"UC_COST (initsys.mod L131-132)."
const UC_COST = ("COST", "DELIV", "TAX", "SUB", "ANNUL")

"UC_ANNUL (initsys.mod L141): the attributes whose annual costs CST_ANNC uc_ncap.mod L39 reads."
const UC_ANNUL = ("INVCOST", "INVTAX", "INVSUB")

"Whether UC_ATTR(R,UC_N,SIDE,grp,attr) is set."
_uc_has(x, r, n, side, grp, attr) = (r, n, side, grp, attr) in x.uc_attr

"Timeslice weight of the flow-type UC terms: `PROD(RS_BELOW(R,TS,S),RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS)))`."
_uc_tsw(x, r, t, c, s, ts) =
    (r, ts, s) in x.rs_below ? gv(x.rs_fr, (r, s, ts)) * (1 + gv(x.rtcs_fr, (r, t, c, s, ts))) : GNum(1.0)

"""
    _uc_growth(x, r, n, side, grp, coef, lagt) -> GNum

The GROWTH factor of a dynamic term (the `\$IF %6==1` lines of the uc_*.mod
files, with %8 = LAGT(T) of the row):

    PROD(UC_ATTR(R,UC_N,SIDE,grp,'GROWTH'), POWER(ABS(coef), LAGT(T)*UC_SIGN(SIDE)-1))

1 when `lagt` is `nothing` (a non-dynamic term, where those lines are not
compiled) or the attribute is absent.
"""
function _uc_growth(x, r, n, side, grp, coef::GNum, lagt)
    lagt === nothing && return GNum(1.0)
    (r, n, side, grp, "GROWTH") in x.uc_attr || return GNum(1.0)
    return gpower(abs(coef), lagt * gv(x.uc_sign, (side,)) - 1)
end

"""
    _uc_perdisc(x, r, n, grp, t) -> GNum

The period factor of a several-period term (the `\$IF %6==2` lines of
uc_flo.mod L22, uc_act.mod L22, uc_com.mod L25, uc_ire.mod L21):

    (1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS',grp,'PERDISC')-1)\$UC_DT(R,UC_N))

FPD(T) for a cumulative constraint (UC_DT), its present value with
PERDISC, and 1 otherwise; evaluated as written.
"""
function _uc_perdisc(x, r, n, grp, t)
    (r, n) in x.uc_dt || return GNum(1.0)
    fpd = gv(x.fpd, (t,))
    y = fpd + gif(gv(x.coef_pvt, (r, t)) - fpd, _uc_has(x, r, n, "LHS", grp, "PERDISC"))
    return 1 + (y - 1)
end

"""
    _uc_perds(x, r, n, side, grp, v, t, p) -> GNum

The PERIOD and NEWFLO factor of the flow, activity and trade terms
(uc_flo.mod L38-39, uc_act.mod L37-38, uc_ire.mod L38-39):

    PROD(UC_ATTR(R,UC_N,SIDE,grp,UC_PERDS), FPD(T) *
         PROD(UC_NEWFLO(UC_PERDS), 1\$(SAMEAS(V,T)+RVPT(R,V,P,T))/FPD(T)))

UC_PERDS = {PERIOD, NEWFLO}, UC_NEWFLO = {NEWFLO} (initsys.mod L147-148):
PERIOD gives FPD(T); NEWFLO gives FPD(T)*(1/FPD(T)) for the vintage of the
period (or one commissioned in it, RVPT) and 0 for the others.
"""
function _uc_perds(x, r, n, side, grp, v, t, p)
    f = GNum(1.0)
    _uc_has(x, r, n, side, grp, "PERIOD") && (f = f * gv(x.fpd, (t,)))
    if _uc_has(x, r, n, side, grp, "NEWFLO")
        fpd = gv(x.fpd, (t,))
        f = f * (fpd * (gif(GNum(1.0), v == t || (r, v, p, t) in x.rvpt) / fpd))
    end
    return f
end

"""
    _uc_fcost(x, r, n, side, grp, t, p, c, ts) -> GNum

The cost factor of the flow and trade terms (uc_flo.mod L41-46, uc_ire.mod
L41-46), 1 unless the group has a UC_COST attribute:

    PROD(REG(R)\$SUM(UC_ATTR(R,UC_N,SIDE,grp,UC_COST),1),
      SUM((RDCUR(R,CUR),TS_ANN(TS,SL)),
        OBJ_FCOST(R,T,P,C,SL,CUR)\$UC_ATTR(...'COST') + OBJ_FDELV(R,T,P,C,SL,CUR)\$UC_ATTR(...'DELIV')
        + MIN(0,OBJ_FTAX(R,T,P,C,SL,CUR))\$UC_ATTR(...'SUB') + MAX(0,OBJ_FTAX(R,T,P,C,SL,CUR))\$UC_ATTR(...'TAX')))

OBJ_FCOST/FDELV/FTAX(r,y,p,c,s,m) are OB_FCOS/FDEL/FTAX(r,p,c,s,m,y)
(coef_obj.mod L166-168).
"""
function _uc_fcost(x, r, n, side, grp, t, p, c, ts)
    isempty(get(x.cost_of_rnsg, (r, n, side, grp), _NO5)) && return GNum(1.0)
    cost, deliv = _uc_has(x, r, n, side, grp, "COST"), _uc_has(x, r, n, side, grp, "DELIV")
    sub, tax = _uc_has(x, r, n, side, grp, "SUB"), _uc_has(x, r, n, side, grp, "TAX")
    f = GZERO
    for (_, cur) in get(x.rdcur_of_r, (r,), _NO2), (_, sl) in get(x.tsann_of_ts, (ts,), _NO2)
        ftax = gv(x.ob_ftax, (r, p, c, sl, cur, t))
        f = f + (gif(gv(x.ob_fcos, (r, p, c, sl, cur, t)), cost) + gif(gv(x.ob_fdel, (r, p, c, sl, cur, t)), deliv) +
                 gif(gmin(GZERO, ftax), sub) + gif(gmax(GZERO, ftax), tax))
    end
    return f
end

# Every term function below takes the term's period `t` (%4: T, or TT in the
# dynamic blocks; the period of the variables) and, as keywords, the side
# (%5: 'LHS', or SIDE), a factor `k0` that multiplies the whole term (the
# dynamic blocks' UC_SIGN(SIDE), the RS family's 1/G_YRFR), `lagt`, the
# GROWTH exponent's period length of a dynamic term (%6 = 1: LAGT(T) in the
# LHS direction, -LEAD(T) in the RHS direction) or `nothing`, `tc`, the
# period of the UC_* coefficient (%7: T, TT, or LL in the RHS direction; `t`
# by default), and `several`, true for the several-period families (%6 = 2:
# the period factor `_uc_perdisc`).

"""
    uc_flo!(expr, tm, n, r, t, s; side="LHS", k0=1, lagt=nothing, tc=t, several=false) -> expr

    [(1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS','FLO','PERDISC')-1)\$UC_DT(R,UC_N)) *, %6 = 2]
    SUM((RTP_VINTYR(R,V,T,P),RTPCS_VARF(R,T,P,C,TS))\$(UC_MAP_FLO(UC_N,SIDE,R,P,C)\$RS_FR(R,S,TS)),
        [cal_red C COM TS P T] * UC_FLO(UC_N,SIDE,R,TC,P,C,TS) *
        PROD(ANNUAL,1)*PROD(RS_BELOW(R,TS,S),RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS))) *
        [GROWTH factor, dynamic only] * [PERIOD/NEWFLO factor] * [cost factor])

    + SUM(UC_CAPFLO(UC_N,SIDE,R,P,C), [cal_caps.mod T "UC_FLO(UC_N,SIDE,R,TC,P,C,TS)" TS] * ...)   (`uc_capflo!`)

GAMS: uc_flo.mod L4-59, v4.9.7.
"""
function uc_flo!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String;
                 side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    several && (k0 = k0 * _uc_perdisc(x, r, n, "FLO", t))
    for (_, _, _, p, c) in get(x.mapflo_of_nr, (n, side, r), _NO5)
        for (_, v, _, _) in get(x.vint_of_rtp, (r, t, p), _NO4)
            (v,) in x.modlyear || continue
            for (_, _, _, _, ts) in get(x.varf_of_rtpc, (r, t, p, c), _NO5)
                haskey(x.rs_fr, (r, s, ts)) || continue
                coef = gv(x.uc_flo, (n, side, r, tc, p, c, ts))
                k = k0 * coef * _uc_tsw(x, r, t, c, s, ts) * _uc_growth(x, r, n, side, "FLO", coef, lagt) *
                    _uc_perds(x, r, n, side, "FLO", v, t, p) * _uc_fcost(x, r, n, side, "FLO", t, p, c, ts)
                cal_nored!(expr, tm, k, r, v, t, p, c, ts; at)
            end
        end
    end
    uc_capflo!(expr, tm, x, n, r, t, s, side, k0, lagt, tc)          # L50-59
    return expr
end

"""
    uc_capflo!(expr, tm, x, n, r, t, s, side, k0, lagt, tc) -> expr

The capacity-related flows of a flow group (UC_CAPFLO: UC_ATTR CAPFLO on a
commodity of RPC_CAPFLO with UC_FLO data, ppmain.mod L660-661, L1189):

    SUM(UC_CAPFLO(UC_N,SIDE,R,P,C),
        [cal_caps.mod T "UC_FLO(UC_N,SIDE,R,TC,P,C,TS)" TS] *
        [%6 = 1: PROD(UC_ATTR(R,UC_N,SIDE,'FLO','GROWTH'),
                   SUM(RPCS_VAR(R,P,C,TS),RS_FR(R,TS,S)*POWER(ABS(UC_FLO(UC_N,SIDE,R,TC,P,C,TS)),LAGT*UC_SIGN(SIDE)-1)))] *
        PROD(UC_ATTR(R,UC_N,SIDE,'FLO',UC_PERDS),FPD(T)\$(NOT UC_NEWFLO(UC_PERDS))) *
        PROD(REG(R)\$SUM(UC_ATTR(R,UC_N,SIDE,'FLO',UC_COST),1),
          SUM(RPCS_VAR(R,P,C,TS),RS_FR(R,TS,S) *
            SUM((RDCUR(R,CUR),TS_ANN(TS,SL)), OBJ_FCOST\$COST + OBJ_FDELV\$DELIV + MIN(0,OBJ_FTAX)\$SUB + MAX(0,OBJ_FTAX)\$TAX))))

PERIOD gives FPD(T); NEWFLO gives 0, so a group with NEWFLO has no
capacity-related flows. `k0` is the caller's factor on the whole term
(UC_SIGN, 1/G_YRFR, the several-period factor of uc_flo.mod L22).

GAMS: uc_flo.mod L50-59, v4.9.7.
"""
function uc_capflo!(expr::JuMP.AffExpr, tm::TimesModel, x, n, r, t, s, side, k0::GNum, lagt, tc)
    for (_, _, _, p, c) in get(x.capflo_of_nsr, (n, side, r), _NO5)
        tss = [k[4] for k in get(x.rpcs_var_of_rpc, (r, p, c), _NO4)]
        uf = sum((gv(x.rs_fr, (r, ts, s)) * gv(x.uc_flo, (n, side, r, tc, p, c, ts)) for ts in tss); init=GZERO)
        k = k0
        if lagt !== nothing && _uc_has(x, r, n, side, "FLO", "GROWTH")
            k = k * sum((gv(x.rs_fr, (r, ts, s)) *
                         gpower(abs(gv(x.uc_flo, (n, side, r, tc, p, c, ts))), lagt * gv(x.uc_sign, (side,)) - 1) for ts in tss); init=GZERO)
        end
        _uc_has(x, r, n, side, "FLO", "PERIOD") && (k = k * gv(x.fpd, (t,)))
        _uc_has(x, r, n, side, "FLO", "NEWFLO") && (k = k * GZERO)
        if !isempty(get(x.cost_of_rnsg, (r, n, side, "FLO"), _NO5))
            k = k * sum((gv(x.rs_fr, (r, ts, s)) * _uc_fcost(x, r, n, side, "FLO", t, p, c, ts) for ts in tss); init=GZERO)
        end
        cal_caps!(expr, tm, k, r, t, p, c, s, uf)
    end
    return expr
end

"""
    cal_caps!(expr, tm, k, r, t, p, c, s, uf) -> expr

cal_caps.mod, the capacity-related flows of commodity C of process P in
period T at timeslice S whatever their direction, as a user constraint's
flow term reads them (uc_flo.mod L51, %2 = UC_FLO, %3 = TS); `uf` is
`SUM(RPCS_VAR(R,P,C,TS),RS_FR(R,TS,S)*UC_FLO(...,TS))` and `k` the caller's
factor:

    SUM((VNT(V,T),RPC_CAPFLO(R,V,P,C)),
      ((COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)) * G_YRFR(R,S) *
        (VAR_NCAP(R,V,P)\$MILESTONYR(V) + NCAP_PASTI(R,V,P)) * uf)\$(COEF_ICOM(R,V,T,P,C)+COEF_OCOM(R,V,T,P,C)) +
      SUM((RTP_CPTYR(R,V,T,P),IO)\$NCAP_COM(R,V,P,C,IO),
        COEF_CPT(R,V,T,P) * NCAP_COM(R,V,P,C,IO) * G_YRFR(R,S) *
        (VAR_NCAP(R,V,P)\$T(V) + NCAP_PASTI(R,V,P) - SUM(VNTRT(V,MODLYEAR(T)),VAR_SCAP(R,V,T,P))\$PRC_RCAP(R,P)) *
        uf * (1+COEF_CIO(R,V,T,P,C,IO))))

Unlike cal_cap.mod (the balance rows), both terms are read only for the
vintages V of VNT(V,T) with RPC_CAPFLO(R,V,P,C), the lifetime flows of both
directions add up with the same sign, NCAP_PASTI is taken unconditioned, and
early retirement takes off VAR_SCAP(R,V,T,P) of the period itself.
T(V) is MILESTONYR, as in the other uc_*.mod terms.

GAMS: cal_caps.mod L16-28, v4.9.7.
"""
function cal_caps!(expr::JuMP.AffExpr, tm::TimesModel, k::GNum, r, t, p, c, s, uf::GNum)
    y = get!(tm.cache, "CAL_CAPS") do
        (vnt = gset(tm, "VNT"), capflo = gset(tm, "RPC_CAPFLO"), icom = gparam(tm, "COEF_ICOM"),
         ocom = gparam(tm, "COEF_OCOM"), ncom = gparam(tm, "NCAP_COM"), coef_cpt = gparam(tm, "COEF_CPT"),
         coef_cio = gparam(tm, "COEF_CIO"), cptyr = gset(tm, "RTP_CPTYR"), pasti = gparam(tm, "NCAP_PASTI"),
         g_yrfr = gparam(tm, "G_YRFR"), vntrt = gset_opt(tm.data, "VNTRT", 2), prc_rcap = gset(tm, "PRC_RCAP"),
         modlyear = gset(tm, "MODLYEAR"), milestonyr = gset(tm, "MILESTONYR"),
         v_of_t = indexby(gset(tm, "VNT"), (2,)))                           # t -> VNT(v,t)
    end
    yrfr = gv(y.g_yrfr, (r, s))
    for (v, _) in get(y.v_of_t, (t,), NTuple{2,String}[])
        (r, v, p, c) in y.capflo || continue
        ic = gv(y.icom, (r, v, t, p, c)) + gv(y.ocom, (r, v, t, p, c))
        if !iszero(ic)
            kk = k * (ic * yrfr * uf)
            (v,) in y.milestonyr && addterm!(expr, kk, tm, "VAR_NCAP", r, v, p; at=v)   # %VARV%_NCAP%4(R,V,P %SWS%)
            addconst!(expr, kk * gv(y.pasti, (r, v, p)))
        end
        (r, v, t, p) in y.cptyr || continue
        for io in ("IN", "OUT")
            ncom = gv(y.ncom, (r, v, p, c, io))
            iszero(ncom) && continue
            kk = k * (gv(y.coef_cpt, (r, v, t, p)) * ncom * yrfr * uf * (1 + gv(y.coef_cio, (r, v, t, p, c, io))))
            (v,) in y.milestonyr && addterm!(expr, kk, tm, "VAR_NCAP", r, v, p; at=v)   # %VARV%_NCAP%4(R,V,P %SWS%)
            addconst!(expr, kk * gv(y.pasti, (r, v, p)))
            ((r, p) in y.prc_rcap && (v, t) in y.vntrt && (t,) in y.modlyear) && addterm!(expr, -kk, tm, "VAR_SCAP", r, v, t, p; at=t)   # %VARM%_SCAP%4(R,V,%1,P%SWS%), MODLYEAR(%1)
        end
    end
    return expr
end

"""
    uc_ncap!(expr, tm, n, r, t; side="LHS", k0=1, lagt=nothing, tc=t, annul=false) -> expr

    SUM(UC_GMAP_P(R,UC_N,'NCAP',P)\$RTP(R,T,P), UC_NCAP(UC_N,SIDE,R,TC,P) *
        (VAR_NCAP(R,T,P)\$(NOT RTP_OFF(R,T,P)) +
         (SUM(RVPT(R,V,P,T),VAR_NCAP(R,V,P)) + VAR_NCAP(R,T,P) *
          (COEF_RPTI(R,T,P)-PROD(RVPT(R,T,P,MILESTONYR),2)))\$UC_ATTR(R,UC_N,SIDE,'NCAP','PERIOD')) *
        [GROWTH factor, dynamic only] *
        PROD(UC_ATTR(R,UC_N,SIDE,'NCAP','BUILDUP'),1/LEAD(T)) *
        PROD(L('N'),PROD(REG(R)\$SUM(UC_ATTR(R,UC_N,SIDE,'NCAP',UC_COST),1),
          SUM(RDCUR(R,CUR), [\$IF NOT %3==%6: SUM(UC_ATTR(R,UC_N,SIDE,'NCAP',UC_ANNUL),CST_ANNC(R,T,P,TC,UC_ANNUL,CUR))+]
              OBJ_ICOST(R,T,P,CUR)\$UC_ATTR(...'COST')
              + OBJ_ITAX(R,T,P,CUR)\$UC_ATTR(...'TAX') - OBJ_ISUB(R,T,P,CUR)\$UC_ATTR(...'SUB')))))

The CST_ANNC term (L39) is compiled in only where the period index %3 and
the index %6 of UC_NCAP are written differently: the RHS direction of a
dynamic constraint (equserco.mod L87, `TT` and `LL`; `annul=true` from
`uc_dyn_rhs!`), whatever their values. The other includes pass the same
name twice (L36 `T T`, L64 `TT TT`), and there the attributes ANNUL,
INVCOST, INVTAX and INVSUB add nothing; ANNUL, a UC_COST attribute, still
makes the factor of PROD(REG(R)\$...) a sum over RDCUR. UC_ANNUL is
{INVCOST, INVTAX, INVSUB} (initsys.mod L141); CST_ANNC 'INVSUB' is stored
negative (eqbndcst.mod L75), so it is added.

`PROD(RVPT(R,T,P,MILESTONYR),2)` is 2 when the period's investment is
commissioned in a period (RVPT, eqmain.mod L199-201) and 1 otherwise.
OBJ_ICOST/ITAX/ISUB(r,y,p,m) are OB_ICOST/ITAX/ISUB(r,p,m,y) (coef_obj.mod
L157-159).

GAMS: uc_ncap.mod L3-50, v4.9.7.
"""
function uc_ncap!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String;
                  side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false,
                  annul::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    period = _uc_has(x, r, n, side, "NCAP", "PERIOD")
    buildup = _uc_has(x, r, n, side, "NCAP", "BUILDUP")
    hascost = !isempty(get(x.cost_of_rnsg, (r, n, side, "NCAP"), _NO5))
    cost, tax, sub = (_uc_has(x, r, n, side, "NCAP", a) for a in ("COST", "TAX", "SUB"))
    # SUM(UC_ATTR(R,UC_N,SIDE,'NCAP',UC_ANNUL), ...): the names of UC_ANNUL the group has, in set order
    annuls = annul ? [a for a in UC_ANNUL if _uc_has(x, r, n, side, "NCAP", a)] : String[]
    for (_, _, _, p) in get(x.gmapp_of_rnk, (r, n, "NCAP"), _NO4)
        (r, t, p) in x.rtp || continue
        coef = gv(x.uc_ncap, (n, side, r, tc, p))
        k = k0 * coef * _uc_growth(x, r, n, side, "NCAP", coef, lagt)
        buildup && (k = k * (1 / gv(x.lead, (t,))))
        if hascost
            f = GZERO
            for (_, cur) in get(x.rdcur_of_r, (r,), _NO2)
                a = GZERO
                for nm in annuls
                    a = a + gv(x.cst_annc, (r, t, p, tc, nm, cur))
                end
                f = f + (a + gif(gv(x.ob_icost, (r, p, cur, t)), cost) + gif(gv(x.ob_itax, (r, p, cur, t)), tax) -
                         gif(gv(x.ob_isub, (r, p, cur, t)), sub))
            end
            k = k * f
        end
        (r, t, p) in x.rtp_off || addterm!(expr, k, tm, "VAR_NCAP", r, t, p; at)   # %VAR%_NCAP(R,%3,P %SOW%) (uc_ncap.mod L28)
        if period
            for (_, v, _, _) in get(x.rvpt_to, (r, p, t), _NO4)
                addterm!(expr, k, tm, "VAR_NCAP", r, v, p; at=v)                 # %VARV%_NCAP(R,V,P %SWS%) (L29)
            end
            nrvpt = count(kk -> (kk[4],) in x.milestonyr, get(x.rvpt_from, (r, t, p), _NO4))
            addterm!(expr, k * (gv(x.coef_rpti, (r, t, p)) - GNum(2.0^nrvpt)), tm, "VAR_NCAP", r, t, p; at)
        end
    end
    return expr
end

"""
    uc_cap!(expr, tm, n, r, t; side="LHS", k0=1, lagt=nothing, tc=t) -> expr

    SUM(RTP(R,T,P)\$UC_GMAP_P(R,UC_N,'CAP',P),
        VAR_CAP(R,T,P) * UC_CAP(UC_N,SIDE,R,TC,P) *
        [GROWTH factor, dynamic only] *
        PROD(UC_ATTR(R,UC_N,SIDE,'CAP','CAPACT'),PRC_CAPACT(R,P)) * PROD(L('N'),1))

GAMS: uc_cap.mod L3-34, v4.9.7 (L36-50, VDA ONLINE and ABS reserves, only
for the RS family: ONLINE is `uc_cap_online!`, the reserves `uc_cap_reserve!`, src/ext/abs).
"""
function uc_cap!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String;
                 side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    capact = _uc_has(x, r, n, side, "CAP", "CAPACT")
    for (_, _, _, p) in get(x.gmapp_of_rnk, (r, n, "CAP"), _NO4)
        (r, t, p) in x.rtp || continue
        coef = gv(x.uc_cap, (n, side, r, tc, p))
        k = k0 * coef * _uc_growth(x, r, n, side, "CAP", coef, lagt)
        capact && (k = k * gv(x.prc_capact, (r, p)))
        addterm!(expr, k, tm, "VAR_CAP", r, t, p; at)
    end
    return expr
end

"""
    uc_cap_online!(expr, tm, n, r, t, s; side, k0=1) -> expr

The ONLINE term of the RS family (%VDA% YES, %5 = S): the off-line capacity
of a dispatchable process (RP_UPL(R,P,'FX'), from the VDA dispatching data)
subtracted from its capacity term, for the slice S of a (SIDE, S) pair:

    + %2 SUM(RTP(R,T,P)\$(RP_UPL(R,P,'FX')\$UC_GMAP_P(R,UC_N,'CAP',P)), EPS+
             UC_CAP(UC_N,SIDE,R,T,P)*PROD(UC_ATTR(R,UC_N,SIDE,'CAP','CAPACT'),PRC_CAPACT(R,P)) *
             SUM(RTP_VINTYR(R,V,T,P),(%UPSCAPS%)))\$UC_ATTR(R,UC_N,SIDE,'CAP','ONLINE') )

with %UPSCAPS% (coef_ext.vda L30) `-SUM(TS_MAP(R,ALL_TS,S)\$RPS_UPS(R,P,ALL_TS),VAR_UPS(R,V,T,P,ALL_TS,'N'))`
and %2 the RS family's sum over the (SIDE, S) pairs times UC_SIGN(SIDE)
(`k0`). The EPS is a constant: it adds no column and keeps no row. (With VAR_UC
YES every row of the family has its VAR_UCRTS variable; with VAR_UC not YES a row
with no variable drops out as in GAMS, `gconstraint!`.)

GAMS: uc_cap.mod L36-43 (with coef_ext.vda L30), v4.9.7.
"""
function uc_cap_online!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String;
                        side::String="LHS", k0::GNum=GNum(1.0))
    x = uc_context(tm)
    _uc_has(x, r, n, side, "CAP", "ONLINE") || return expr
    d = tm.data
    rp_upl = get!(() -> gset_opt(d, "RP_UPL", 3), tm.cache, "UC_ONLINE/RP_UPL")
    ups_of_rp = get!(() -> indexby(gset_opt(d, "RPS_UPS", 3), (1, 2)), tm.cache, "UC_ONLINE/RPS_UPS")
    tsmap = get!(() -> gset_opt(d, "TS_MAP", 3), tm.cache, "UC_ONLINE/TS_MAP")
    capact = _uc_has(x, r, n, side, "CAP", "CAPACT")
    for (_, _, _, p) in get(x.gmapp_of_rnk, (r, n, "CAP"), _NO4)
        ((r, t, p) in x.rtp && (r, p, "FX") in rp_upl) || continue
        k = k0 * gv(x.uc_cap, (n, side, r, t, p))
        capact && (k = k * gv(x.prc_capact, (r, p)))
        for (_, v, _, _) in get(x.vint_of_rtp, (r, t, p), _NO4)
            for (_, _, ts) in get(ups_of_rp, (r, p), _NO3)
                (r, ts, s) in tsmap && addterm!(expr, -k, tm, "VAR_UPS", r, v, t, p, ts, "N")
            end
        end
    end
    return expr
end

"""
    uc_act!(expr, tm, n, r, t, s; side="LHS", k0=1, lagt=nothing, tc=t, several=false) -> expr

    [(1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS','ACT','PERDISC')-1)\$UC_DT(R,UC_N)) *, %6 = 2]
    SUM(RTP_VINTYR(R,V,T,P)\$UC_GMAP_P(R,UC_N,'ACT',P),
        SUM(PRC_TS(R,P,TS)\$(RS_FR(R,S,TS)*RTP_VARA(R,T,P)),
            VAR_ACT(R,V,T,P,TS)*UC_ACT(UC_N,SIDE,R,TC,P,TS)*PROD(ANNUAL,RS_FR(R,S,TS)) *
            [GROWTH factor, dynamic only] * [PERIOD/NEWFLO factor]) *
        PROD(UC_ATTR(R,UC_N,SIDE,'ACT','COST'),SUM(RDCUR(R,CUR),OBJ_ACOST(R,T,P,CUR))))

OBJ_ACOST(r,y,p,m) is OB_ACT(r,p,m,y) (coef_obj.mod L165).
GAMS: uc_act.mod L4-52, v4.9.7.
"""
function uc_act!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String;
                 side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    several && (k0 = k0 * _uc_perdisc(x, r, n, "ACT", t))
    cost = _uc_has(x, r, n, side, "ACT", "COST")
    for (_, _, _, p) in get(x.gmapp_of_rnk, (r, n, "ACT"), _NO4)
        (r, t, p) in x.rtp_vara || continue
        fc = GNum(1.0)
        if cost
            fc = GZERO
            for (_, cur) in get(x.rdcur_of_r, (r,), _NO2)
                fc = fc + gv(x.ob_act, (r, p, cur, t))
            end
        end
        for (_, v, _, _) in get(x.vint_of_rtp, (r, t, p), _NO4)
            (v,) in x.modlyear || continue
            for (_, _, ts) in get(x.ts_of_rp, (r, p), _NO3)
                haskey(x.rs_fr, (r, s, ts)) || continue
                coef = gv(x.uc_act, (n, side, r, tc, p, ts))
                k = k0 * coef * gv(x.rs_fr, (r, s, ts)) * _uc_growth(x, r, n, side, "ACT", coef, lagt) *
                    _uc_perds(x, r, n, side, "ACT", v, t, p) * fc
                addterm!(expr, k, tm, "VAR_ACT", r, v, t, p, ts; at)
            end
        end
    end
    return expr
end

"""
    uc_com!(expr, tm, n, r, t, s, kind; side="LHS", k0=1, lagt=nothing, tc=t, several=false) -> expr

`kind` = "NET" (equserco.mod L44/L72: `uc_com ... BAL NET NT`) or "PRD"
(L42/L70: `PRD PRD PD`):

    SUM(UC_GMAP_C(R,UC_N,'%9',C,UC_GRPTYPE),
      [(1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS',UC_GRPTYPE,'PERDISC')-1)\$UC_DT(R,UC_N)) *, %6 = 2]
        SUM(RHS_COM%8(R,T,C,TS)\$RS_FR(R,S,TS),
            UC_COM(UC_N,'%9',SIDE,R,TC,C,TS,UC_GRPTYPE) * VAR_COM%9(R,T,C,TS) *
            (1+(1/COM_IE(R,T,C,TS)-1)\$(UC_ATTR(R,UC_N,SIDE,UC_GRPTYPE,'EFF') XOR DIAG(UC_GRPTYPE,'COM%9'))) *
            PROD(ANNUAL,1)*PROD(RS_BELOW(R,TS,S),RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS))) *
            [GROWTH factor on UC_GRPTYPE, dynamic only] *
            PROD(UC_ATTR(R,UC_N,SIDE,UC_GRPTYPE,'PERIOD'),FPD(T)) *
            PROD(REG(R)\$SUM(UC_ATTR(R,UC_N,SIDE,UC_GRPTYPE,UC_COST),1),
              SUM((UC_ATTR(R,UC_N,SIDE,UC_GRPTYPE,UC_COST),RDCUR(R,CUR)), OBJ_COM%10(R,T,C,TS,UC_COST,CUR)))))

DIAG is GAMS's built-in label comparison (docs/discrepancies.md G15), so a
term whose group type is COMNET (COMPRD) is divided by COM_IE unless EFF is
set, and one of another group type only when EFF is set. %10 is PD for PRD
and NT for NET (OBJ_COMPD, OBJ_COMNT).

GAMS: uc_com.mod L4-47, v4.9.7.
"""
function uc_com!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String, kind::String;
                 side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    kind in ("NET", "PRD") || throw(ArgumentError("uc_com kind must be NET or PRD, got $kind"))
    rhs_of = kind == "NET" ? x.rhs_combal_of_rtc : x.rhs_comprd_of_rtc
    obj_com = kind == "NET" ? x.obj_comnt : x.obj_compd
    var = "VAR_COM" * kind
    for (_, _, _, c, grptype) in get(x.gmapc_of_rnk, (r, n, kind), _NO5)
        kg = several ? k0 * _uc_perdisc(x, r, n, grptype, t) : k0
        ie_div = _uc_has(x, r, n, side, grptype, "EFF") ⊻ (grptype == "COM" * kind)
        period = _uc_has(x, r, n, side, grptype, "PERIOD")
        costs = get(x.cost_of_rnsg, (r, n, side, grptype), _NO5)
        for (_, _, _, ts) in get(rhs_of, (r, t, c), _NO4)
            haskey(x.rs_fr, (r, s, ts)) || continue
            f = ie_div ? 1 + (GNum(1.0) / gv(x.com_ie, (r, t, c, ts)) - 1) : GNum(1.0)
            coef = gv(x.uc_com, (n, kind, side, r, tc, c, ts, grptype))
            k = kg * coef * f * _uc_tsw(x, r, t, c, s, ts) * _uc_growth(x, r, n, side, grptype, coef, lagt)
            period && (k = k * gv(x.fpd, (t,)))
            if !isempty(costs)
                fc = GZERO
                for (_, _, _, _, ucc) in costs, (_, cur) in get(x.rdcur_of_r, (r,), _NO2)
                    fc = fc + gv(obj_com, (r, t, c, ts, ucc, cur))
                end
                k = k * fc
            end
            addterm!(expr, k, tm, var, r, t, c, ts; at)
        end
    end
    return expr
end

"""
    uc_ire!(expr, tm, n, r, t, s; side="LHS", k0=1, lagt=nothing, tc=t, several=false) -> expr

    [(1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS','IRE','PERDISC')-1)\$UC_DT(R,UC_N)) *, %6 = 2]
    SUM((RTP_VINTYR(R,V,T,P),UC_MAP_IRE(UC_N,R,P,C,IE),RTPCS_VARF(R,T,P,C,TS))\$RS_FR(R,S,TS),
        (VAR_IRE(R,V,T,P,C,TS,IE)\$(NOT RPC_AIRE(R,P,C))+(VAR_ACT(R,V,T,P,TS)*PRC_ACTFLO(R,V,P,C))\$RPC_AIRE(R,P,C))
        * UC_IRE(UC_N,SIDE,R,TC,P,C,TS,IE) *
        PROD(ANNUAL,1)*PROD(RS_BELOW(R,TS,S),RS_FR(R,S,TS)*(1+RTCS_FR(R,T,C,S,TS))) *
        [GROWTH factor, dynamic only] * [PERIOD/NEWFLO factor] * [cost factor, as uc_flo])

UC_MAP_IRE has no side index: the same exchanges enter both sides.
GAMS: uc_ire.mod L4-57, v4.9.7.
"""
function uc_ire!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, s::String;
                 side::String="LHS", k0::GNum=GNum(1.0), lagt=nothing, tc::String=t, several::Bool=false, sws::Bool=false)
    at = sws ? t : nothing                     # the term's SOW columns: see `uc_lhs!`
    x = uc_context(tm)
    several && (k0 = k0 * _uc_perdisc(x, r, n, "IRE", t))
    for (_, _, p, c, ie) in get(x.mapire_of_nr, (n, r), _NO5)
        for (_, v, _, _) in get(x.vint_of_rtp, (r, t, p), _NO4)
            (v,) in x.modlyear || continue
            for (_, _, _, _, ts) in get(x.varf_of_rtpc, (r, t, p, c), _NO5)
                haskey(x.rs_fr, (r, s, ts)) || continue
                coef = gv(x.uc_ire, (n, side, r, tc, p, c, ts, ie))
                k = k0 * coef * _uc_tsw(x, r, t, c, s, ts) * _uc_growth(x, r, n, side, "IRE", coef, lagt) *
                    _uc_perds(x, r, n, side, "IRE", v, t, p) * _uc_fcost(x, r, n, side, "IRE", t, p, c, ts)
                if !((r, p, c) in x.rpc_aire)
                    addterm!(expr, k, tm, "VAR_IRE", r, v, t, p, c, ts, ie; at)
                else
                    addterm!(expr, gv(x.prc_actflo, (r, v, p, c)) * k, tm, "VAR_ACT", r, v, t, p, ts; at)
                end
            end
        end
    end
    return expr
end

"""
    uc_lhs!(expr, tm, n, regions, t, ts_of) -> expr

The non-dynamic left-hand side, equserco.mod L34-46 with HS = 'LHS':
uc_flo + uc_ncap + uc_cap + uc_act + uc_com PRD + uc_com NET + uc_ire, each
summed over `regions` (%4%7) and, for the timeslice terms, over `ts_of(r)`
(%6); the period is the row's (%5 is a bracket in all four families).
"""
function uc_lhs!(expr::JuMP.AffExpr, tm::TimesModel, n::String, regions, t::String, ts_of)
    for r in regions, s in ts_of(r)
        uc_flo!(expr, tm, n, r, t, s)
    end
    for r in regions
        uc_ncap!(expr, tm, n, r, t)
    end
    for r in regions
        uc_cap!(expr, tm, n, r, t)
    end
    for r in regions, s in ts_of(r)
        uc_act!(expr, tm, n, r, t, s)
    end
    for kind in ("PRD", "NET"), r in regions, s in ts_of(r)
        uc_com!(expr, tm, n, r, t, s, kind)
    end
    for r in regions, s in ts_of(r)
        uc_ire!(expr, tm, n, r, t, s)
    end
    return expr
end

"""
    uc_nested(tm, r, n) -> Vector{String}

The constraints UCN nested in constraint `n` of region `r`: UC_GMAP_U(R,UC_N,UCN), in GAMS
order (pp_qack.mod L53: `OPTION UC_GMAP_U<=UC_UCN`).
"""
function uc_nested(tm::TimesModel, r::String, n::String)
    m = get!(tm.cache, "UC_GMAP_U/rn") do
        indexby(gset_opt(tm.data, "UC_GMAP_U", 3), (1, 2))
    end
    return [k[3] for k in get(m, (r, n), _NO3)]
end

"""
    uc_ucn!(expr, tm, n, r, ucn, tt, side; tc=tt) -> expr

One nested-constraint term of a dynamic constraint (%8 = 1): the variable of the region-period
constraint UCN at period TT, times its multiplier UC_UCN at the coefficient period `tc` (TT in
the LHS direction, LL in the RHS direction) and UC_SIGN(SIDE), when UCN has an 'N' right-hand
side in TT:

    UC_SIGN(SIDE) * UC_UCN(UC_N,SIDE,R,tc,UCN) * VAR_UCRT(UCN,R,TT)\$UC_RHSRT(R,UCN,TT,'N')

`\$UC_RHSRT(..,'N')` holds for any record, EPS included (G3). UC_UCN is interpolated over
T by preppm.mod L174.

GAMS: equserco.mod L75-76 (LHS direction, the %TSUM% of L60) and L98-99 (RHS direction, the
%TSUM%'UCN'%TUCN% of L82), v4.9.7.
"""
function uc_ucn!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, ucn::String, tt::String,
                 side::String; tc::String=tt, sws::Bool=false)
    x = uc_context(tm)
    rhsrt = get!(() -> gparam_opt(tm.data, "UC_RHSRT", 4), tm.cache, "UC_UCN/UC_RHSRT")
    haskey(rhsrt, (r, ucn, tt, "N")) || return expr
    ucn_p = get!(() -> gparam_opt(tm.data, "UC_UCN", 5), tm.cache, "UC_UCN/UC_UCN")
    return addterm!(expr, gv(x.uc_sign, (side,)) * gv(ucn_p, (n, side, r, tc, ucn)), tm, "VAR_UCRT", ucn, r, tt; at=sws ? tt : nothing)
end

"""
    uc_tmap_n(tm) -> Dict{String,Vector{Tuple{String,String}}}

The 'N' part of UC_TMAP (eqmain.mod L211-212), keyed for the LHS-direction
sum `SUM(UC_TMAP(TT,T,T,SIDE,'N'), ...)` of equserco.mod L60: row period T
-> the (TT, SIDE) pairs.

    UC_TMAP(T,TT(T-DIAG(SIDE,'RHS')),TT,SIDE,'N') = YES;

so UC_TMAP(T,T,T,'LHS','N') for every T and UC_TMAP(T+1,T,T,'RHS','N') for
every T but the last (a non-circular lag): the LHS terms are at T, the RHS
terms at T+1. T is MILESTONYR in GAMS order.
"""
function uc_tmap_n(tm::TimesModel)
    get!(tm.cache, "UC_TMAP_N") do
        ts = [k[1] for k in gset(tm, "MILESTONYR").keys]
        out = Dict{String,Vector{Tuple{String,String}}}()
        for (i, t) in enumerate(ts)
            pairs = [(t, "LHS")]
            i < length(ts) && push!(pairs, (ts[i+1], "RHS"))
            out[t] = pairs
        end
        out
    end
end

"""
    uc_dyn!(expr, tm, n, regions, t, ts_of) -> expr

The dynamic body in the LHS direction, equserco.mod L56-78 (%8 = 1):

    ( SUM(UC_TMAP(TT,T,T,SIDE,'N'), UC_SIGN(SIDE) * [uc_flo, uc_ncap, uc_cap, uc_act,
          uc_com PRD, uc_com NET, uc_ire at period TT and side SIDE, GROWTH exponent LAGT(T)])
      + SUM((%7UC_GMAP_U(R,UC_N,UCN)), SUM(UC_TMAP(TT,T,T,SIDE,'N'),UC_SIGN(SIDE)*
            UC_UCN(UC_N,SIDE,R,TT,UCN)*VAR_UCRT(UCN,R,TT)\$UC_RHSRT(R,UCN,TT,'N'))) )\$(NOT SUM(UC_DYNDIR(R,UC_N,'RHS'),1))

summed over `regions` (%4%7) and the timeslice terms over `ts_of(r)` (%6).
The caller takes this block or [`uc_dyn_rhs!`](@ref), by the UC_DYNDIR
condition (`uc_rhsdir`).
"""
function uc_dyn!(expr::JuMP.AffExpr, tm::TimesModel, n::String, regions, t::String, ts_of)
    x = uc_context(tm)
    lagt = gv(gparam(tm, "LAGT"), (t,))
    pairs = uc_tmap_n(tm)[t]
    kw(tt, side) = (; side, k0=gv(x.uc_sign, (side,)), lagt, sws=true)   # equserco.mod L55: the dynamic form
    for r in regions, (tt, side) in pairs, s in ts_of(r)
        uc_flo!(expr, tm, n, r, tt, s; kw(tt, side)...)
    end
    for r in regions, (tt, side) in pairs
        uc_ncap!(expr, tm, n, r, tt; kw(tt, side)...)
    end
    for r in regions, (tt, side) in pairs
        uc_cap!(expr, tm, n, r, tt; kw(tt, side)...)
    end
    for r in regions, (tt, side) in pairs, s in ts_of(r)
        uc_act!(expr, tm, n, r, tt, s; kw(tt, side)...)
    end
    for kind in ("PRD", "NET"), r in regions, (tt, side) in pairs, s in ts_of(r)
        uc_com!(expr, tm, n, r, tt, s, kind; kw(tt, side)...)
    end
    for r in regions, (tt, side) in pairs, s in ts_of(r)
        uc_ire!(expr, tm, n, r, tt, s; kw(tt, side)...)
    end
    for r in regions, ucn in uc_nested(tm, r, n), (tt, side) in pairs     # L76 (M1.3 change 46)
        uc_ucn!(expr, tm, n, r, ucn, tt, side; tc=tt, sws=true)
    end
    return expr
end

"""
    uc_tmap(tm) -> GamsSet{5}

UC_TMAP(YEAR,YEAR,T,SIDE,UC_DYNT), the period maps of the dynamic user
constraints, eqmain.mod L211-215:

    UC_TMAP(T,TT(T-DIAG(SIDE,'RHS')),TT,SIDE,'N') = YES;
    UC_TMAP(T,TT(T-DIAG(SIDE,'RHS')),MILESTONYR,SIDE,'CUMSUM')\$(ORD(T) > ORD(MILESTONYR)+DIAG(SIDE,'RHS')) = YES;
    UC_TMAP(T,T,T,'RHS','SYNC') = YES;
    UC_TMAP(T,T,TT,'RHS','CUM+')\$UC_TMAP(T,T,TT,'LHS','CUMSUM') = YES;

With T the i-th milestone year and T-1 the one before it (a lag on
MILESTONYR, not circular): (T,T,T,'LHS','N'); (T,T-1,T-1,'RHS','N') for
i > 1; (T,T,M,'LHS','CUMSUM') for every milestone M before T;
(T,T-1,M,'RHS','CUMSUM') for every M before T-1; (T,T,T,'RHS','SYNC'); and
(T,T,M,'RHS','CUM+') for every M before T. DIAG is GAMS's label comparison
(docs/discrepancies.md G15). In the RHS direction (equserco.mod L83) the
first index is the row's period, the second (LL) the period of the
coefficients and the third (TT) that of the variables. The set is in the
presolve dump; `test_equserco_dyn.jl` checks this one against it.
"""
function uc_tmap(tm::TimesModel)
    get!(tm.cache, "UC_TMAP") do
        ts = [k[1] for k in gset(tm, "MILESTONYR").keys]
        out = NTuple{5,String}[]
        for (i, t) in enumerate(ts)
            push!(out, (t, t, t, "LHS", "N"))                                  # L212, SIDE = LHS
            i > 1 && push!(out, (t, ts[i-1], ts[i-1], "RHS", "N"))             # L212, SIDE = RHS
            for j in 1:i-1
                push!(out, (t, t, ts[j], "LHS", "CUMSUM"))                     # L213: ORD(T) > ORD(M)
                j < i - 1 && push!(out, (t, ts[i-1], ts[j], "RHS", "CUMSUM"))  # L213: ORD(T) > ORD(M)+1
                push!(out, (t, t, ts[j], "RHS", "CUM+"))                       # L215
            end
            push!(out, (t, t, t, "RHS", "SYNC"))                               # L214
        end
        _gset_from("UC_TMAP", out, tm.data)
    end
end

"UC_TMAP keyed by its first index (the row's period): T -> (LL, TT, SIDE, UC_DYNT), in set order."
uc_tmap_of_t(tm::TimesModel) =
    get!(tm.cache, "UC_TMAP/t") do
        out = Dict{String,Vector{NTuple{4,String}}}()
        for (t, ll, tt, side, dynt) in uc_tmap(tm)
            push!(get!(() -> NTuple{4,String}[], out, t), (ll, tt, side, dynt))
        end
        out
    end::Dict{String,Vector{NTuple{4,String}}}

"""
    uc_rhsdir(tm, n[, r]) -> Bool

The condition that picks a dynamic constraint's direction, equserco.mod L78
and L106: `SUM(UC_DYNDIR(R,UC_N,'RHS'),1)`, with R the row's region (the
UCRSU and UCRSUS families) or, when the row has no region index (UCSU and
UCSUS), any region (the SUM then controls R).
"""
function uc_rhsdir(tm::TimesModel, n::String, r=nothing)
    dyn = get!(tm.cache, "UC_DYNDIR/RHS") do
        Set((k[1], k[2]) for k in gset(tm, "UC_DYNDIR") if k[3] == "RHS")
    end::Set{Tuple{String,String}}
    r === nothing && return any(k -> k[2] == n, dyn)
    return (r, n) in dyn
end

"""
    uc_dyn_rhs!(expr, tm, n, regions, t, ts_of) -> expr

The dynamic body in the RHS direction, equserco.mod L80-106 (%8 = 1):

    ( SUM(UC_TMAP(T,LL,TT,SIDE,UC_DYNT)\$(LIM(UC_DYNT) xor UC_ATTR(R,UC_N,SIDE,grp,UC_DYNT)), UC_SIGN(SIDE)*
          [uc_flo, uc_ncap, uc_cap, uc_act, uc_com PRD, uc_com NET, uc_ire: the variables at TT,
           the coefficients at LL, side SIDE, GROWTH exponent -LEAD(T)*UC_SIGN(SIDE)-1])
      + SUM((%7UC_GMAP_U(R,UC_N,UCN)), SUM(UC_TMAP(T,LL,TT,SIDE,UC_DYNT)\$(LIM(UC_DYNT) xor UC_ATTR(R,UC_N,SIDE,'UCN',UC_DYNT)),
            UC_SIGN(SIDE)*UC_UCN(UC_N,SIDE,R,LL,UCN)*VAR_UCRT(UCN,R,TT)\$UC_RHSRT(R,UCN,TT,'N')))
      + [uc_cli.mod under %CLI%, L101: `uc_cli!`, src/ext/cli/equ_ext.jl, M1.7 change 8]
      - [uc_pasti.mod] )\$SUM(UC_DYNDIR(R,UC_N,'RHS'),1)

grp is the name each include passes to the TSUM macro: FLO, NCAP, CAP, ACT,
COMPRD, COMNET and IRE (for uc_com it is not the term's UC_GRPTYPE). LIM =
{LO, FX, UP, N} (initsys.mod L70) and UC_DYNT = {N, CUMSUM, CUM+, SYNC}
(L142), so an 'N' entry of UC_TMAP is taken unless the group has the
attribute N, and a CUMSUM, CUM+ or SYNC entry only when it has that
attribute (ppmain.mod L1160-1168 set them). Each term is summed over
`regions` (%4%7, which also controls the R of the UC_ATTR test), then the
UC_TMAP entries, then, for the timeslice terms, `ts_of(r)` (%6).

GAMS: equserco.mod L80-106 with uc_flo.mod, uc_ncap.mod, uc_cap.mod,
uc_act.mod, uc_com.mod, uc_ire.mod (%6 = 1) and uc_pasti.mod, v4.9.7.
"""
function uc_dyn_rhs!(expr::JuMP.AffExpr, tm::TimesModel, n::String, regions, t::String, ts_of)
    x = uc_context(tm)
    mlead = -gv(gparam(tm, "LEAD"), (t,))
    entries = get(uc_tmap_of_t(tm), t, _NO4)
    take(r, grp) = [(ll, tt, side) for (ll, tt, side, dynt) in entries
                    if (dynt == "N") ⊻ ((r, n, side, grp, dynt) in x.uc_attr)]
    kw(ll, side) = (; side, k0=gv(x.uc_sign, (side,)), lagt=mlead, tc=ll, sws=true)   # equserco.mod L55
    for r in regions, (ll, tt, side) in take(r, "FLO"), s in ts_of(r)
        uc_flo!(expr, tm, n, r, tt, s; kw(ll, side)...)
    end
    for r in regions, (ll, tt, side) in take(r, "NCAP")
        uc_ncap!(expr, tm, n, r, tt; kw(ll, side)..., annul=true)            # equserco.mod L87: %3 TT, %6 LL
    end
    for r in regions, (ll, tt, side) in take(r, "CAP")
        uc_cap!(expr, tm, n, r, tt; kw(ll, side)...)
    end
    for r in regions, (ll, tt, side) in take(r, "ACT"), s in ts_of(r)
        uc_act!(expr, tm, n, r, tt, s; kw(ll, side)...)
    end
    for (kind, grp) in (("PRD", "COMPRD"), ("NET", "COMNET")), r in regions, (ll, tt, side) in take(r, grp), s in ts_of(r)
        uc_com!(expr, tm, n, r, tt, s, kind; kw(ll, side)...)
    end
    for r in regions, (ll, tt, side) in take(r, "IRE"), s in ts_of(r)
        uc_ire!(expr, tm, n, r, tt, s; kw(ll, side)...)
    end
    for r in regions, ucn in uc_nested(tm, r, n), (ll, tt, side) in take(r, "UCN")   # L99 (M1.3 change 46)
        uc_ucn!(expr, tm, n, r, ucn, tt, side; tc=ll, sws=true)
    end
    if cli_exact(tm)                                 # L101: $IF %CLI%==YES (M1.7 change 8)
        for r in regions, (ll, tt, side) in take(r, "CLI"), _ in ts_of(r)
            uc_cli!(expr, tm, n, r, tt; side, k0=gv(x.uc_sign, (side,)), lagt=mlead, tc=ll)
        end
    end
    return uc_pasti!(expr, tm, n, regions, t)
end

"""
    uc_pasti!(expr, tm, n, regions, t) -> expr

The past investments' capacity, subtracted in the RHS direction
(equserco.mod L103-104: `- uc_pasti.mod %4%7 MIYR_1 T 'RHS'`):

    - %4%7 SUM(RTP(R,T,P)\$UC_GMAP_P(R,UC_N,'CAP',P),
              SUM(RTP_CPTYR(R,PASTYEAR,T,P),COEF_CPT(R,PASTYEAR,T,P)*NCAP_PASTI(R,PASTYEAR,P)) *
              UC_CAP(UC_N,'RHS',R,T,P) *
              PROD(SIDE('RHS'),PROD(UC_ATTR(R,UC_N,SIDE,'CAP','GROWTH'),
                   POWER(ABS(UC_CAP(UC_N,'RHS',R,T,P)),M(T)-B(T))))) )\$SUM(MIYR_1(T),1)

a constant, only in the first period's rows: the capacity the past
investments leave in the first period stands for the RHS capacity of the
period before it. GAMS moves it to the right-hand side.

GAMS: uc_pasti.mod L16-32, v4.9.7.
"""
function uc_pasti!(expr::JuMP.AffExpr, tm::TimesModel, n::String, regions, t::String)
    (t,) in gset(tm, "MIYR_1") || return expr
    x = uc_context(tm)
    y = get!(tm.cache, "UC_PASTI") do
        (cptyr = indexby(gset(tm, "RTP_CPTYR"), (1, 3, 4)),                  # (r,t,p) -> RTP_CPTYR(r,v,t,p)
         pastyear = gset(tm, "PASTYEAR"),
         coef_cpt = gparam(tm, "COEF_CPT"),
         ncap_pasti = gparam(tm, "NCAP_PASTI"),
         m = gparam(tm, "M"),
         b = gparam(tm, "B"))
    end
    for r in regions
        for (_, _, _, p) in get(x.gmapp_of_rnk, (r, n, "CAP"), _NO4)
            (r, t, p) in x.rtp || continue
            pasti = GNum(0.0)
            for (_, v, _, _) in get(y.cptyr, (r, t, p), _NO4)
                (v,) in y.pastyear || continue
                pasti += gv(y.coef_cpt, (r, v, t, p)) * gv(y.ncap_pasti, (r, v, p))
            end
            coef = gv(x.uc_cap, (n, "RHS", r, t, p))
            g = (r, n, "RHS", "CAP", "GROWTH") in x.uc_attr ?
                gpower(abs(coef), gv(y.m, (t,)) - gv(y.b, (t,))) : GNum(1.0)
            addconst!(expr, -(pasti * coef * g))
        end
    end
    return expr
end

"""
    uc_several_lhs!(expr, tm, n, regions, ts_of) -> expr

The left-hand side of the UC and UCR families (equcwrap.mod L22/L24, %8 = 2,
HS = 'LHS'): each term summed over `regions` (%4%7), over the periods of
UC_T_SUM(R,UC_N,T) (%5 = `SUM(UC_T_SUM(R,UC_N,T),`) and, for the timeslice
terms, over `ts_of(r)` (%6). The flow, activity, commodity and trade terms
are multiplied by the period factor of the `\$IF %6==2` lines

    (1+(FPD(T)+(COEF_PVT(R,T)-FPD(T))\$UC_ATTR(R,UC_N,'LHS',grp,'PERDISC')-1)\$UC_DT(R,UC_N))

(`_uc_perdisc`: FPD(T) for a cumulative constraint, UC_DT, ppmain.mod
L1150, its present value COEF_PVT with PERDISC, 1 otherwise); the capacity
terms are not. Then the cumulative terms:

    + SUM((%7RPC_CUMFLO(R,P,C,ALLYEAR,LL))\$UC_CUMFLO(UC_N,R,P,C,ALLYEAR,LL),
          UC_CUMFLO(UC_N,R,P,C,ALLYEAR,LL)*VAR_CUMFLO(R,P,C,ALLYEAR,LL)*%CUFSCAL%)
    + SUM((%7COM_VAR,C,YEAR,LL)\$UC_CUMCOM(UC_N,R,COM_VAR,C,YEAR,LL),
          UC_CUMCOM(UC_N,R,COM_VAR,C,YEAR,LL)*VAR_CUMCOM(R,C,COM_VAR,YEAR,LL)*%CUCSCAL%)

The cumulative-commodity term needs no RC_CUMCOM entry (a range dropped by
bnd_cum.mod L31 keeps its column). T is MILESTONYR (G8).

GAMS: equserco.mod L34-49 with uc_flo.mod L22/L77, uc_act.mod L22,
uc_com.mod L25, uc_ire.mod L21, v4.9.7.
"""
function uc_several_lhs!(expr::JuMP.AffExpr, tm::TimesModel, n::String, regions, ts_of)
    x = uc_context(tm)
    milestonyr = gset(tm, "MILESTONYR")
    tsum_of_rn = get!(() -> indexby(gset(tm, "UC_T_SUM"), (1, 2)), tm.cache, "UC_T_SUM/rn")
    periods(r) = [k[3] for k in get(tsum_of_rn, (r, n), _NO3) if (k[3],) in milestonyr]
    for r in regions, t in periods(r), s in ts_of(r)
        uc_flo!(expr, tm, n, r, t, s; several=true, sws=true)
    end
    for r in regions, t in periods(r)
        uc_ncap!(expr, tm, n, r, t; sws=true)
    end
    for r in regions, t in periods(r)
        uc_cap!(expr, tm, n, r, t; sws=true)
    end
    for r in regions, t in periods(r), s in ts_of(r)
        uc_act!(expr, tm, n, r, t, s; several=true, sws=true)
    end
    for kind in ("PRD", "NET"), r in regions, t in periods(r), s in ts_of(r)
        uc_com!(expr, tm, n, r, t, s, kind; several=true, sws=true)
    end
    for r in regions, t in periods(r), s in ts_of(r)
        uc_ire!(expr, tm, n, r, t, s; several=true, sws=true)
    end
    # Cumulative flows (uc_flo.mod L77) and commodities (equserco.mod L49).
    cufscal = parse(Float64, gswitch(tm, "CUFSCAL", "10"))
    cucscal = parse(Float64, gswitch(tm, "CUCSCAL", "1000"))
    cumflo = gparam(tm, "UC_CUMFLO")
    cumflo_of_nr = get!(() -> indexby(cumflo, (1, 2)), tm.cache, "UC_CUMFLO/nr")
    rpc_cumflo = gset(tm, "RPC_CUMFLO")
    cumcom = gparam(tm, "UC_CUMCOM")
    cumcom_of_nr = get!(() -> indexby(cumcom, (1, 2)), tm.cache, "UC_CUMCOM/nr")
    for r in regions
        for k in get(cumflo_of_nr, (n, r), NTuple{6,String}[])
            (_, _, p, c, y1, y2) = k
            (r, p, c, y1, y2) in rpc_cumflo || continue
            addterm!(expr, gv(cumflo, k) * cufscal, tm, "VAR_CUMFLO", r, p, c, y1, y2)
        end
    end
    for r in regions
        for k in get(cumcom_of_nr, (n, r), NTuple{6,String}[])
            (_, _, cv, c, y1, y2) = k
            addterm!(expr, gv(cumcom, k) * cucscal, tm, "VAR_CUMCOM", r, c, cv, y1, y2)
        end
    end
    return expr
end

"""
    uc_rs_pairs(tm, r, n, tsl, sl) -> Vector{Tuple{String,String}}

The (SIDE, S) pairs of the RS family's %5 sum, equcwrap.mod L42:

    SUM((UC_TSL(R,UC_N,SIDE,TSL),G_UDS(SL,SIDE,S))\$(RHS(SIDE)->RS_PREV(R,SL,S)), UC_SIGN(SIDE)* ...

G_UDS(S,'LHS',S) for every slice and G_UDS(S,'RHS',TS) for the previous
slice RS_PREV (ppmain.mod L1178-1179), so the LHS side is taken at the row's
slice SL and the RHS side at its predecessor in the cycle. RHS = {'RHS'}
(setglobs.gms L120).
"""
function uc_rs_pairs(tm::TimesModel, r::String, n::String, tsl::String, sl::String)
    x = get!(tm.cache, "UC_RS") do
        (sides = indexby(gset(tm, "UC_TSL"), (1, 2, 4)),          # (r,n,tsl) -> UC_TSL(r,n,side,tsl)
         uds = indexby(gset(tm, "G_UDS"), (1, 2)),                # (sl,side) -> G_UDS(sl,side,s)
         rs_prev = gset(tm, "RS_PREV"))
    end
    out = Tuple{String,String}[]
    for (_, _, side, _) in get(x.sides, (r, n, tsl), _NO4)
        for (_, _, s) in get(x.uds, (sl, side), _NO3)
            (side == "RHS" && !((r, sl, s) in x.rs_prev)) && continue
            push!(out, (side, s))
        end
    end
    return out
end

"""
    uc_rs_lhs!(expr, tm, n, r, t, pairs) -> expr

The RS family's left-hand side, equserco.mod L34-46 with %4%7 = '(', %5 =
the (SIDE, S) sum of [`uc_rs_pairs`](@ref), %6 = '(' and %8 = S (HS = SIDE):
each uc_*.mod term at period T, side SIDE and slice S, times UC_SIGN(SIDE).
The flow-type files (uc_flo L5, uc_act L15, uc_com L14, uc_ire L15) add the
factor `1/G_YRFR(R,S)` for %6 = S; uc_ncap and uc_cap have none. uc_cap.mod
L36-50 (VDA ONLINE and ABS reserve terms, compiled for %VDA%%5 = YESS): the
ONLINE term is [`uc_cap_online!`](@ref), right after the CAP term (M1.3
change 44); the ABS terms are `uc_cap_reserve!` (src/ext/abs, M1.7 change 7).

GAMS: equcwrap.mod L42 with equserco.mod L23-46, uc_flo.mod L5, uc_act.mod
L15, uc_com.mod L14, uc_ire.mod L15, uc_cap.mod L15-27, v4.9.7.
"""
function uc_rs_lhs!(expr::JuMP.AffExpr, tm::TimesModel, n::String, r::String, t::String, pairs)
    x = uc_context(tm)
    g_yrfr = gparam(tm, "G_YRFR")
    sgn(side) = gv(x.uc_sign, (side,))
    per_s(side, s) = sgn(side) * (GNum(1.0) / gv(g_yrfr, (r, s)))
    for (side, s) in pairs
        uc_flo!(expr, tm, n, r, t, s; side, k0=per_s(side, s))
    end
    for (side, _) in pairs
        uc_ncap!(expr, tm, n, r, t; side, k0=sgn(side))
    end
    for (side, _) in pairs
        uc_cap!(expr, tm, n, r, t; side, k0=sgn(side))
    end
    for (side, s) in pairs
        uc_cap_online!(expr, tm, n, r, t, s; side, k0=sgn(side))
    end
    for (side, s) in pairs
        abs_on(tm) && uc_cap_reserve!(expr, tm, n, r, t, s; side, k0=sgn(side))     # uc_cap.mod L44-50 (src/ext/abs)
    end
    for (side, s) in pairs
        uc_act!(expr, tm, n, r, t, s; side, k0=per_s(side, s))
    end
    for kind in ("PRD", "NET"), (side, s) in pairs
        uc_com!(expr, tm, n, r, t, s, kind; side, k0=per_s(side, s))
    end
    for (side, s) in pairs
        uc_ire!(expr, tm, n, r, t, s; side, k0=per_s(side, s))
    end
    return expr
end

"""
    eq_uc!(tm::TimesModel) -> Int

Generate the user-constraint rows: for each equcwrap.mod include that acts
(`uc_includes`), the eleven families of `eq_uc_include!`. Returns the number
of rows.

GAMS: eqmain.mod L229-232, v4.9.8.
"""
function eq_uc!(tm::TimesModel)
    setup = uc_setup(tm)
    has_rhs = !isempty(setup.rhsmap) || !isempty(setup.ut) || !isempty(setup.uts) ||
              !isempty(gparam(tm, "UC_RHS")) || !isempty(gparam(tm, "UC_RHSR"))
    has_rhs || return 0
    return sum(eq_uc_include!(tm, setup, eq, bd) for (eq, bd) in uc_includes(tm))
end

"""
    eq_uc_include!(tm, setup, eq, bd) -> Int

One include of equcwrap.mod (`eq`: its %1, the equation type; `bd`: its %2, the bound type, or `nothing`
for the first, `E BD`), on the maps `setup` of `uc_setup`. The forms below are those of the first
(VAR_UC YES). In the other three (VAR_UC not YES) the rows are EQE_, EQG_ or EQL_UC*, with these changes
(equcwrap.mod %2 to %5, equserco.mod L112-114):

- EQE_UC and EQE_UCR stand on `UC_RHS(UC_N,bd)` and `UC_RHSR(R,UC_N,bd)` in place of the SUM over BD;
  the other nine on the maps' members with the bound type: `UC_UT(UC_N,T,bd)`, `UC_UTS(UC_N,T,S,bd)`,
  `UC_RHSMAP(R,T,UC_N,..,..,bd)`;
- the slack variable is replaced by the right-hand side, `UC_RHSRT(R,UC_N,T,bd)\$(UC_RHSRT(R,UC_N,T,bd) NE 0)`
  for EQ(l)_UCRT and so on (`uc_rhs!`); the UC_TIME term stays.

A typed row has no slack variable, so one whose terms all drop out is no row (an infeasible one stops
the run, as in GAMS; `gconstraint!`, G22).

The EQE_UC, EQE_UCR, EQE_UCT, EQE_UCRT, EQE_UCTS and EQE_UCRTS rows:

    EQE_UC(UC_N)\$(SUM(BD\$UC_RHS(UC_N,BD),1)\$(SUM(UC_TS_SUM(UC_R_SUM(R,UC_N),S),1)\$SUM(UC_T_SUM(R,UC_N,T),1))) ..
        [several-period LHS summed over UC_R_SUM(R,UC_N)] =E= VAR_UC(UC_N) +
        SUM((UC_R_SUM(R,UC_N),V(T))\$UC_TIME(UC_N,R,T), SUM(UC_T_SUM(R,UC_N,T), UC_TIME(UC_N,R,T)*FPD(T)));
    EQE_UCR(UC_R_EACH(R,UC_N))\$(SUM(BD\$UC_RHSR(R,UC_N,BD),1)\$(SUM(UC_TS_SUM(R,UC_N,S),1)\$SUM(UC_T_SUM(R,UC_N,T),1))) ..
        [several-period LHS at R] =E= VAR_UCR(UC_N,R) + [the UC_TIME term at R];

whose left-hand side is [`uc_several_lhs!`](@ref) (a SUM over a
multi-dimensional set controls all its free indices: the UC_T_SUM test of
EQE_UC holds for any region);

    EQE_UCRTS(R,T,UC_N,S)\$UC_RHSMAP(R,T,UC_N,'EACH',S) ..
        [LHS at (R,T,S)] =E= VAR_UCRTS(UC_N,R,T,S) + SUM((V(T))\$UC_TIME(UC_N,R,T), (UC_TIME(UC_N,R,T)*FPD(T)));
    EQE_UCRT(R,T,UC_N)\$UC_RHSMAP(R,T,UC_N,'SEVERAL','ANNUAL') ..
        [LHS at R,T summed over UC_TS_SUM(R,UC_N,S)] =E= VAR_UCRT(UC_N,R,T) + [same UC_TIME term];
    EQE_UCTS(UC_N,T,S)\$(SUM(UC_T_EACH(UC_R_SUM(R,UC_N),T)\$UC_TS_EACH(R,UC_N,S),1)\$UC_UTS(UC_N,T,S)) ..
        [LHS summed over UC_R_SUM(R,UC_N)] =E= VAR_UCTS(UC_N,T,S) + SUM((UC_R_SUM(R,UC_N),V(T))\$UC_TIME(UC_N,R,T), (...));
    EQE_UCT(UC_N,T)\$(SUM(UC_T_EACH(UC_R_SUM(R,UC_N),T)\$SUM(UC_TS_SUM(R,UC_N,S),1),1)\$UC_UT(UC_N,T)) ..
        [LHS summed over UC_R_SUM(R,UC_N) and UC_TS_SUM(R,UC_N,S)] =E= VAR_UCT(UC_N,T) + [region-summed UC_TIME term];

the timeslice-level rows (UC_DS), whose left-hand side is [`uc_rs_lhs!`](@ref):

    EQE_UCRS(R,T,UC_N,TSL(UC_NUMBER),SL)\$(UC_RHSMAP(R,T,UC_N,UC_NUMBER,SL)\$UC_DS(R,UC_N,TSL)) ..
        [RS LHS] =E= VAR_UCRTS(UC_N,R,T,SL) +
        SUM((V(T))\$UC_TIME(UC_N,R,T), SUM((UC_TSL(...),G_UDS(...))\$(...), UC_SIGN(SIDE)*UC_TIME(UC_N,R,T)*FPD(T)));

and the dynamic rows (UC_T_SUCC), whose left-hand side is [`uc_dyn!`](@ref):

    EQE_UCRSUS(UC_RTSUC(R,T,UC_N),S)\$UC_RHSMAP(R,T,UC_N,'SUCC',S) ..
        [dynamic LHS at (R,T,S)] =E= VAR_UCRTS(UC_N,R,T,S) +
        SUM((V(T))\$UC_TIME(UC_N,R,T), UC_TIME(UC_N,R,T)*(LEAD(T)\$UC_DYNDIR(R,UC_N,'RHS')+LAGT(T)\$(NOT UC_DYNDIR(R,UC_N,'RHS'))));
    EQE_UCRSU(UC_RTSUC(R,T,UC_N))\$UC_RHSMAP(R,T,UC_N,'DYNAMIC','ANNUAL') ..
        [summed over UC_TS_SUM(R,UC_N,S)] =E= VAR_UCRT(UC_N,R,T) + [same UC_TIME term];
    EQE_UCSUS(UC_N,T,S)\$(SUM(UC_T_SUCC(UC_R_SUM(R,UC_N),T)\$UC_TS_EACH(R,UC_N,S),1)\$UC_UTS(UC_N,T,S)) ..
        [summed over UC_R_SUM(R,UC_N)] =E= VAR_UCTS(UC_N,T,S) + [region-summed UC_TIME term];
    EQE_UCSU(UC_N,T)\$(SUM(UC_T_SUCC(UC_R_SUM(R,UC_N),T)\$SUM(UC_TS_SUM(R,UC_N,S),1),1)\$UC_UT(UC_N,T)) ..
        [summed over UC_R_SUM(R,UC_N) and UC_TS_SUM(R,UC_N,S)] =E= VAR_UCT(UC_N,T) + [region-summed UC_TIME term];

`V(T)` with T controlled is a membership test (docs/discrepancies.md G14).
Returns the number of rows.

The SOW tags (sow_tags.jl), as equcwrap.mod and equserco.mod write them. (1)
EQE_UC and EQE_UCR: the head ends in `%SOW%` (L22, L24), one row per SOW;
equserco.mod L29 (%8 = 2) sets %SOW% to `%SWD%` (`,WW`) and %SWT% to `,SOW`,
and the %TSUM% of equcwrap.mod L16 sums over SW_TSW(SOW,T,WW), so every term
of period T is read `at = t` (`sws` of the uc_x! functions) while VAR_CUMFLO
and VAR_CUMCOM (`%SWT%`: uc_flo.mod L77, equserco.mod L49) and the slack
`%VAR%_UC(UC_N%SW1%)` are the row's own SOW. (2) EQE_UCT, UCRT, UCTS, UCRTS
and UCRS: the head ends in `%SWT%` (L26-32, L42) and the terms are
`%VAR%_X(... %SOW%)`. (3) The dynamic EQE_UCSU, UCRSU, UCRSUS and UCSUS: the
head ends in `%SOW%` under SW_UCT(UC_N,T,SOW) (the local %SWS%, L16, L34-40),
and equserco.mod L55 turns every variable into
`SUM(SW_TSW(SOW,TT,WW),VAS_X(..,WW))` at the term's own period (`sws`). In all
of them uc_ncap.mod L29 and cal_caps.mod L21-26 read `%VARV%_NCAP` and
`%VARM%_SCAP` (`at = v`, `at = t`). The %SCUM% forms (equcwrap.mod L17:
SPINES) are change 75, S_UC_RHS and S_UCOBJ change 74.

GAMS: equcwrap.mod L13-42 with equserco.mod L23-120, v4.9.8.
"""
function eq_uc_include!(tm::TimesModel, setup, eq::String, bd::Union{String,Nothing})
    # The members of the maps for this include: %3 of equcwrap.mod (none, or the bound type).
    rhsmap = bd === nothing ? setup.rhsmap : [k[1:5] for k in setup.rhsmap if k[6] == bd]
    ut = bd === nothing ? setup.ut : [k[1:2] for k in setup.ut if k[3] == bd]
    uts = bd === nothing ? setup.uts : [k[1:3] for k in setup.uts if k[4] == bd]
    fam(x) = eqtag(tm, "EQ$(eq)_$x")                                  # %EQ%%2_UC%3 (equserco.mod L23)
    milestonyr, modlyear = gset(tm, "MILESTONYR"), gset(tm, "MODLYEAR")
    r_sum, t_each = gset(tm, "UC_R_SUM"), gset(tm, "UC_T_EACH")
    ts_each = gset(tm, "UC_TS_EACH")
    uc_time, fpd = gparam_opt(tm.data, "UC_TIME", 3), gparam(tm, "FPD")
    regs_of_n = Dict{String,Vector{String}}()
    for (r, n) in r_sum
        (r,) in gset(tm, "REG") && push!(get!(() -> String[], regs_of_n, n), r)
    end
    tssum_of_rn = indexby(gset(tm, "UC_TS_SUM"), (1, 2))      # (r,n) -> UC_TS_SUM(r,n,s)
    tssum(r, n) = [k[3] for k in get(tssum_of_rn, (r, n), _NO3)]

    # SUM((%7V(T))$UC_TIME(UC_N,R,T), %5 UC_TIME(UC_N,R,T)*FPD(T))) over `regions`.
    function add_time!(rhs, n, regions, t)
        (t,) in modlyear || return rhs
        return uc_time_const!(rhs, (gv(uc_time, (n, r, t)) * gv(fpd, (t,)) for r in regions if haskey(uc_time, (n, r, t))))
    end

    # L118, %8 = 1: SUM((%7V(T))$UC_TIME(UC_N,R,T), UC_TIME(UC_N,R,T)*(LEAD(T)$UC_DYNDIR(R,UC_N,'RHS')
    #                                      +LAGT(T)$(NOT UC_DYNDIR(R,UC_N,'RHS')))).
    lead, lagt = gparam(tm, "LEAD"), gparam(tm, "LAGT")
    dyndir = gset(tm, "UC_DYNDIR")
    function add_time_dyn!(rhs, n, regions, t)
        (t,) in modlyear || return rhs
        terms = GNum[]
        for r in regions
            haskey(uc_time, (n, r, t)) || continue
            rhsdir = (r, n, "RHS") in dyndir
            push!(terms, gv(uc_time, (n, r, t)) * (gif(gv(lead, (t,)), rhsdir) + gif(gv(lagt, (t,)), !rhsdir)))
        end
        return uc_time_const!(rhs, terms)
    end
    t_succ, rtsuc = gset(tm, "UC_T_SUCC"), setup.rtsuc
    # The rows of the dynamic families: `%SOW%` with the local `%SWS%`, SW_UCT(UC_N,T,SOW) (equcwrap.mod L16, L34-40;
    # the set is built by stages.stc L176-178, change 72). One pass with no SOW in a deterministic run.
    sw_uct = gset_opt(tm.data, "SW_UCT", 3)
    uct_rows(n, t) = tm.tags.stochastic ? String[w for w in tm.tags.sows if (n, t, w) in sw_uct] : sow_rows(tm)
    # The dynamic body (equserco.mod L56-106): the LHS direction (L56-78) or the RHS
    # direction (L80-106), each under its UC_DYNDIR condition; `r` is the row's region
    # or `nothing` for the region-summed families.
    dyn!(expr, n, r, regions, t, ts_of) = uc_rhsdir(tm, n, r) ?
        uc_dyn_rhs!(expr, tm, n, regions, t, ts_of) : uc_dyn!(expr, tm, n, regions, t, ts_of)

    n_rows = 0
    # EQE_UC(UC_N), equcwrap L22, %8 = 2: SUM(BD$UC_RHS(UC_N,BD),1) and some
    # UC_TS_SUM(UC_R_SUM(R,UC_N),S) and some UC_T_SUM(R,UC_N,T).
    tsum_of_n = indexby(gset(tm, "UC_T_SUM"), (2,))                # n -> UC_T_SUM(r,n,t)
    tsum_of_rn = indexby(gset(tm, "UC_T_SUM"), (1, 2))             # (r,n) -> UC_T_SUM(r,n,t)
    bds = bd === nothing ? UC_BD : (bd,)                           # SUM(BD$UC_RHS(UC_N,BD),1), or UC_RHS(UC_N,%2)
    uc_rhs, uc_rhsr = gparam(tm, "UC_RHS"), gparam(tm, "UC_RHSR")
    # SUM((%7V(T))$UC_TIME(UC_N,R,T), SUM(UC_T_SUM(R,UC_N,T), UC_TIME(UC_N,R,T)*FPD(T))): the
    # inner SUM over an already-controlled T is a condition (G18).
    function add_time_several!(rhs, n, regions)
        terms = GNum[]
        for r in regions, (_, _, t) in get(tsum_of_rn, (r, n), _NO3)
            ((t,) in milestonyr && (t,) in modlyear && haskey(uc_time, (n, r, t))) || continue
            push!(terms, gv(uc_time, (n, r, t)) * gv(fpd, (t,)))
        end
        return uc_time_const!(rhs, terms)
    end
    uc_n_order = [k[1] for k in gset(tm, "UC_N").keys]
    for n in uc_n_order
        any(b -> haskey(uc_rhs, (n, b)), bds) || continue
        regs = get(regs_of_n, n, String[])
        any(r -> !isempty(tssum(r, n)), regs) || continue
        isempty(get(tsum_of_n, (n,), _NO3)) && continue
        for sow in sow_rows(tm)   # %SOW% (equcwrap.mod L22)
            set_sow!(tm, sow)
            lhs = uc_several_lhs!(JuMP.AffExpr(0.0), tm, n, regs, r -> tssum(r, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UC", (n,), "UC_RHS", (n,))
            add_time_several!(rhs, n, regs)
            uc_row!(tm, fam("UC"), sowkey(tm, (n,)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCR(R,UC_N), equcwrap L24, %8 = 2, over UC_R_EACH(R,UC_N).
    for (r, n) in gset(tm, "UC_R_EACH")
        (r,) in gset(tm, "REG") || continue
        any(b -> haskey(uc_rhsr, (r, n, b)), bds) || continue
        (!isempty(tssum(r, n)) && !isempty(get(tsum_of_rn, (r, n), _NO3))) || continue
        for sow in sow_rows(tm)   # %SOW% (equcwrap.mod L24)
            set_sow!(tm, sow)
            lhs = uc_several_lhs!(JuMP.AffExpr(0.0), tm, n, (r,), rr -> tssum(rr, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCR", (n, r), "UC_RHSR", (r, n))
            add_time_several!(rhs, n, (r,))
            uc_row!(tm, fam("UCR"), sowkey(tm, (r, n)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCT(UC_N,T), equcwrap L26.
    for (n, t) in ut
        (t,) in milestonyr || continue
        regs = get(regs_of_n, n, String[])
        any(r -> (r, n, t) in t_each && !isempty(tssum(r, n)), regs) || continue
        for sow in sw_rows(tm, t)   # %SWT% (equcwrap.mod L26)
            set_sow!(tm, sow)
            lhs = uc_lhs!(JuMP.AffExpr(0.0), tm, n, regs, t, r -> tssum(r, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCT", (n, t), "UC_RHST", (n, t))
            add_time!(rhs, n, regs, t)
            uc_row!(tm, fam("UCT"), swt(tm, (n, t), t), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCRT(R,T,UC_N), equcwrap L28: RT(%R_T%,UC_N), SUBT in a stepped run (maindrv.mod L38-40).
    tx = eq_periods(tm)
    for (r, t, n, num, s) in rhsmap
        (num == "SEVERAL" && s == "ANNUAL" && (t,) in tx) || continue
        for sow in sw_rows(tm, t)   # %SWT% (equcwrap.mod L28)
            set_sow!(tm, sow)
            lhs = uc_lhs!(JuMP.AffExpr(0.0), tm, n, (r,), t, rr -> tssum(rr, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCRT", (n, r, t), "UC_RHSRT", (r, n, t))
            add_time!(rhs, n, (r,), t)
            uc_row!(tm, fam("UCRT"), swt(tm, (r, t, n), t), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCTS(UC_N,T,S), equcwrap L30.
    for (n, t, s) in uts
        (t,) in milestonyr || continue
        regs = get(regs_of_n, n, String[])
        any(r -> (r, n, t) in t_each && (r, n, s) in ts_each, regs) || continue
        for sow in sw_rows(tm, t)   # %SWT% (equcwrap.mod L30)
            set_sow!(tm, sow)
            lhs = uc_lhs!(JuMP.AffExpr(0.0), tm, n, regs, t, _ -> (s,))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCTS", (n, t, s), "UC_RHSTS", (n, t, s))
            add_time!(rhs, n, regs, t)
            uc_row!(tm, fam("UCTS"), swt(tm, (n, t, s), t), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCRTS(R,T,UC_N,S), equcwrap L32: RTS(%R_T%,UC_N,RTS(S)).
    for (r, t, n, num, s) in rhsmap
        (num == "EACH" && (t,) in tx) || continue
        for sow in sw_rows(tm, t)   # %SWT% (equcwrap.mod L32)
            set_sow!(tm, sow)
            lhs = uc_lhs!(JuMP.AffExpr(0.0), tm, n, (r,), t, _ -> (s,))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCRTS", (n, r, t, s), "UC_RHSRTS", (r, n, t, s))
            add_time!(rhs, n, (r,), t)
            uc_row!(tm, fam("UCRTS"), swt(tm, (r, t, n, s), t), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCRS(R,T,UC_N,TSL,SL), equcwrap L42: RS(%R_T%,UC_N,TSL(UC_NUMBER),RTS(SL)).
    uc_ds = gset_opt(tm.data, "UC_DS", 3)
    for (r, t, n, tsl, sl) in rhsmap
        ((r, n, tsl) in uc_ds && (t,) in tx) || continue
        pairs = uc_rs_pairs(tm, r, n, tsl, sl)
        for sow in sw_rows(tm, t)   # %SWT% (equcwrap.mod L42)
            set_sow!(tm, sow)
            lhs = uc_rs_lhs!(JuMP.AffExpr(0.0), tm, n, r, t, pairs)
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCRTS", (n, r, t, sl), "UC_RHSRTS", (r, n, t, sl))
            if (t,) in modlyear && haskey(uc_time, (n, r, t))      # L117 with %5 = the (SIDE, S) sum
                uc_time_const!(rhs, (gv(gparam(tm, "UC_SIGN"), (side,)) * (gv(uc_time, (n, r, t)) * gv(fpd, (t,))) for (side, _) in pairs))
            end
            uc_row!(tm, fam("UCRS"), swt(tm, (r, t, n, tsl, sl), t), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCSU(UC_N,T), equcwrap L34.
    for (n, t) in ut
        (t,) in milestonyr || continue
        regs = get(regs_of_n, n, String[])
        any(r -> (r, n, t) in t_succ && !isempty(tssum(r, n)), regs) || continue
        for sow in uct_rows(n, t)   # %SOW% with SW_UCT(UC_N,T,SOW) (equcwrap.mod L16, L34)
            set_sow!(tm, sow)
            lhs = dyn!(JuMP.AffExpr(0.0), n, nothing, regs, t, r -> tssum(r, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCT", (n, t), "UC_RHST", (n, t))
            add_time_dyn!(rhs, n, regs, t)
            uc_row!(tm, fam("UCSU"), sowkey(tm, (n, t)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCRSU(R,T,UC_N), equcwrap L36.
    for (r, t, n, num, s) in rhsmap
        (num == "DYNAMIC" && s == "ANNUAL" && (r, t, n) in rtsuc) || continue
        for sow in uct_rows(n, t)   # %SOW% with SW_UCT(UC_N,T,SOW) (equcwrap.mod L16, L36)
            set_sow!(tm, sow)
            lhs = dyn!(JuMP.AffExpr(0.0), n, r, (r,), t, rr -> tssum(rr, n))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCRT", (n, r, t), "UC_RHSRT", (r, n, t))
            add_time_dyn!(rhs, n, (r,), t)
            uc_row!(tm, fam("UCRSU"), sowkey(tm, (r, t, n)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCRSUS(R,T,UC_N,S), equcwrap L38.
    for (r, t, n, num, s) in rhsmap
        (num == "SUCC" && (r, t, n) in rtsuc) || continue
        for sow in uct_rows(n, t)   # %SOW% with SW_UCT(UC_N,T,SOW) (equcwrap.mod L16, L38)
            set_sow!(tm, sow)
            lhs = dyn!(JuMP.AffExpr(0.0), n, r, (r,), t, _ -> (s,))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCRTS", (n, r, t, s), "UC_RHSRTS", (r, n, t, s))
            add_time_dyn!(rhs, n, (r,), t)
            uc_row!(tm, fam("UCRSUS"), sowkey(tm, (r, t, n, s)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    # EQE_UCSUS(UC_N,T,S), equcwrap L40.
    for (n, t, s) in uts
        (t,) in milestonyr || continue
        regs = get(regs_of_n, n, String[])
        any(r -> (r, n, t) in t_succ && (r, n, s) in ts_each, regs) || continue
        for sow in uct_rows(n, t)   # %SOW% with SW_UCT(UC_N,T,SOW) (equcwrap.mod L16, L40)
            set_sow!(tm, sow)
            lhs = dyn!(JuMP.AffExpr(0.0), n, nothing, regs, t, _ -> (s,))
            rhs = JuMP.AffExpr(0.0)
            uc_rhs!(rhs, tm, bd, "VAR_UCTS", (n, t, s), "UC_RHSTS", (n, t, s))
            add_time_dyn!(rhs, n, regs, t)
            uc_row!(tm, fam("UCSUS"), sowkey(tm, (n, t, s)), eq, lhs, rhs) === nothing || (n_rows += 1)
        end
    end
    return n_rows
end
