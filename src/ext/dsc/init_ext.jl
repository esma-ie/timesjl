# M1.3 (1), M1.7 (2): the discrete-capacity extension's initial preprocessing.
#
# GAMS: init_ext.dsc L11-23, v4.9.8, run at maindrv.mod L55 (main_ext.mod
# init_ext, before init_ext.vda: DSC precedes VDA in %EXTEND%, initmty.mod
# L467-468). The extension is loaded when %DSC% is YES, which %DSCAUTO% YES
# sets (initmty.mod L453).
#
# The file decides the compile-time switch %DSC% (L15-18, L23): YES only
# when PRC_DSCNCAP is DEFINED, which with %DSCAUTO% YES it is as soon as
# NCAP_DISC is (L17, `OPTION PRC_DSCNCAP < NCAP_DISC`; G1). Its execution
# statements (L12-14, L17) act only on discrete and semi-continuous data
# (PRC_DSCNCAP, NCAP_DISC, NCAP_SEMI, PRC_SEMI). `$IF DEFINED` of these four
# is read from the dump: a symbol is DEFINED when it has records (G35); a DD
# data statement without records would be DEFINED in GAMS but cannot be told
# apart in a dump.
#
# Translated for models without investment data of that kind (PRC_DSCNCAP,
# NCAP_DISC, NCAP_SEMI, PRC_SEMI): then no statement changes anything and
# %DSC% becomes NO. Models with the data raise UnportedError until the lumpy
# investments are translated.
#
# RCAP_BLK (M1.7 change 2: early retirement in blocks, prepret.dsc) is only
# read here by `$IF DEFINED RCAP_BLK $SETGLOBAL SOLMIP YES` (L19), which
# `dsc_data_switches!` applies. initmty.mod L202 gives RCAP_BLK an empty data
# statement, which would make it DEFINED in every run (G40); L455 ($KILL,
# under %DSC% YES) takes that away, so at L19 it is DEFINED by the run's own
# statements. What they give after the $KILL (GAMS 54.6.1, compile only, 1 Jan
# 2027): no statement, or a declaration alone: not DEFINED; a data statement
# with no record, with zeros alone (stored as EPS under $ONEPS, else not at
# all) or with other records: DEFINED; `$CLEAR RCAP_BLK` or an OPTION with
# CLEAR=RCAP_BLK or KILL=RCAP_BLK: DEFINED; a further $KILL: not DEFINED
# (G141). A run from DD files follows that, the reader's own DEFINED test
# giving the cases without a record (`dsc_empty_blocks!`). A model built from a dump cannot: there a statement
# without records looks like none.

const DSC_INIT_DATA = (("PRC_DSCNCAP", 2, :set), ("NCAP_DISC", 4, :param), ("NCAP_SEMI", 3, :param),
                       ("PRC_SEMI", 2, :param))

"The init_ext.dsc paths this model would take that are not translated; empty when init_ext_dsc! can run."
function init_ext_dsc_unported(tm)
    out = String[]
    for (name, N, kind) in DSC_INIT_DATA
        n = kind == :set ? length(gset_opt(tm.data, name, N)) : length(gparam_opt(tm.data, name, N))
        n > 0 && push!(out, "init_ext.dsc L12-20 ($name has data: discrete/semi-continuous capacity, DSC extension)")
    end
    return append!(out, rcap_blk_unported(tm))
end

"""
    solmip(tm) -> Bool

%SOLMIP% is YES: the run is solved as a mixed-integer model (solve.mod L31) and prepret.dsc sets %MIP%
(L10, `\$SET MIP %SOLMIP%==YES`, case-exact) for its L45 and L120.

GAMS: prepret.dsc L10; solve.mod L31, v4.9.8.
"""
solmip(tm) = gswitch(tm, "SOLMIP", "") == "YES"

"""
    dsc_data_switches!(tm) -> tm

`\$ IF DEFINED RCAP_BLK \$SETGLOBAL SOLMIP YES`, on a run that loads the DSC extension. Like POWERFLO
(`data_switches!`) it is set from the data at whatever checkpoint the model is built from, since a dump does
not hold the switch. In a pre-solve dump RCAP_BLK has the positive blocks of a mixed-integer run alone
(prepret.dsc L120, L122), so the switch is right there too, but for a run whose blocks are all EPS: no
equation of it has an integer column.

From DD files `dsc_empty_blocks!` adds the data statement without a record, which a dump does not show.

A SOLMIP the run sets is left alone. It hides the global of L19 when it is a `\$SET` of the run file (G62)
and is replaced by it when it is a `\$SETGLOBAL`; the table of controls does not tell the two apart, so with
RCAP_BLK data any value but YES is refused (`rcap_blk_unported`).

GAMS: init_ext.dsc L19, v4.9.8.
"""
function dsc_data_switches!(tm)
    haskey(tm.switches, "SOLMIP") || !dsc_loaded(tm) || isempty(gparam_opt(tm.data, "RCAP_BLK", 3).keys) ||
        (tm.switches["SOLMIP"] = "YES")
    return tm
end

"""
    dsc_empty_blocks!(tm, g) -> tm

`\$ IF DEFINED RCAP_BLK \$SETGLOBAL SOLMIP YES` for a run compiled from its DD files (`g`) whose RCAP_BLK is
DEFINED without a record, e.g. by `PARAMETER RCAP_BLK //;` or `\$CLEAR RCAP_BLK` (`dsc_data_switches!` has the runs with records). GAMS
then solves as a MIP. Without other discrete forms no column is integer; with a gas grid the direction columns
are binary, which `gasgrids_unported` refuses. L19 replaces a SOLMIP the run gave with `\$SETGLOBAL`; the run
file's own `\$SET SOLMIP` hides L19's global (G62).

GAMS: init_ext.dsc L19; initmty.mod L202, L455, v4.9.8 (DEFINED: G40, G141).
"""
function dsc_empty_blocks!(tm, g)
    s = gsnap(g)                                 # the reader's record at the include of maindrv.mod
    hidden = haskey(s.at, "SOLMIP") && last(s.at["SOLMIP"])
    s.blk && !hidden && dsc_loaded(tm) && isempty(gparam_opt(tm.data, "RCAP_BLK", 3).keys) &&
        (tm.switches["SOLMIP"] = "YES")
    return tm
end

"""
    rcap_blk_unported(tm) -> Vector{String}

The runs with retirement blocks (RCAP_BLK) that are still refused:
- %SOLMIP% is not YES. When the DSC extension is not loaded (so init_ext.dsc L19 is not run), or the run file's
  own `\$SET SOLMIP` hides the global of L19, GAMS clears RCAP_BLK (prepret.dsc L120) and solves an LP without
  blocks. When the run gives SOLMIP with `\$SETGLOBAL`, L19 replaces it and GAMS keeps the blocks: that run is
  refused too, since the table of controls does not tell the two apart;
- a stepped run (TIMESTEP): one mixed-integer solve per step, not checked against GAMS. Also refused where the
  blocks do nothing, in a model without early retirement (prepret.dsc L20);
- an infinite block: the coefficient of VAR_DRCAP in EQ_DSCRET (L95) would be infinite. -INF, which L122 would
  remove, is refused too.

GAMS: init_ext.dsc L19; prepret.dsc L10, L20, L95, L120, L122, v4.9.8.
"""
function rcap_blk_unported(tm)
    out = String[]
    blk = gparam_opt(tm.data, "RCAP_BLK", 3)
    isempty(blk.keys) && return out
    solmip(tm) || push!(out, "init_ext.dsc L19, prepret.dsc L120 (RCAP_BLK has data and SOLMIP is not YES: the DSC extension is " *
                             "not loaded, DSCAUTO or DSC not YES, and GAMS solves an LP without the blocks; or the run sets SOLMIP itself: with " *
                             "\$SET GAMS solves that LP too, with \$SETGLOBAL it replaces the value and keeps the blocks)")
    stepped(tm) && push!(out, "prepret.dsc L92-95 (RCAP_BLK data in a stepped run, TIMESTEP: early retirement in blocks)")
    any(isinf, values(blk.values)) && push!(out, "prepret.dsc L95 (an infinite retirement block, RCAP_BLK = INF or -INF)")
    return out
end

"""
    init_ext_dsc!(tm) -> tm

init_ext.dsc on the GAMS state in `tm`, for a model without discrete or
semi-continuous investment data: L13 leaves PRC_SEMI empty, no other statement
of the data applies, L19 is `dsc_data_switches!`, and %DSC% becomes NO (L15,
L23), as `\$SETGLOBAL` makes it for the code compiled after it.

GAMS: init_ext.dsc L11-23, v4.9.8.
"""
function init_ext_dsc!(tm)
    dsc_data_switches!(tm)                       # L19, before L23
    u = init_ext_dsc_unported(tm)
    isempty(u) || throw(UnportedError(join(u, "; ")))
    # L12: $IF DEFINED PRC_DSCNCAP ...                       (not DEFINED)
    # L13: OPTION PRC_SEMI<NCAP_SEMI; NCAP_SEMI(R,'0',P)$(...$PRC_SEMI(R,P)) = 10   (both empty)
    # L14: $IFE CARD(NCAP_SEMI) ...                           (CARD 0)
    # L15-18: $SET DSC NO; $IFI %DSCAUTO%==YES $IF DEFINED NCAP_DISC OPTION PRC_DSCNCAP < NCAP_DISC   (not DEFINED)
    # L20: $IF %DSC%==YES $SETGLOBAL SOLMIP YES               (DSC NO)
    # L23: $SETGLOBAL DSC %DSC%
    tm.switches["DSC"] = "NO"
    return tm
end

"True when the run loads the DSC extension (initmty.mod L453, L467: `\$IF %DSCAUTO%==YES` is case-sensitive)."
dsc_loaded(tm) = uppercase(gswitch(tm, "DSC", "")) == "YES" || gswitch(tm, "DSCAUTO", "") == "YES"
