# M1.3 change 72: fillsow.stc, the uncertain attributes copied down the event tree. stages.stc L189-205
# $BATINCLUDEs it once per attribute, after the tree is built (`stages_stc!`, stages.jl).
#
# GAMS: fillsow.stc L18-47, v4.9.8.
#
# The arguments (L9-15): %1 the attribute X (the uncertain one is S_X), %2 the indexes before the year
# (with their comma), %3 those after it, %4 the year index (T, LL or none), %5 YES for an absolute
# attribute (NO for a multiplier), %6 the period control of the merge, %7 YES to copy the deterministic
# X to stage 1.
#
# Compile time (L18-21): %TAIL% is ',%3' ('' when %3 is empty), %STG% is `SW_TSTG(T,J)$` when %4 is T
# ('' otherwise), %IX% is '0', the year label that flags a series with data ('' when there is no year).
# The tests of L39, L43 and L44 compare a quoted argument with a bare word (`'%7'==YES`, `'%4'==LL`):
# GAMS compares them without the quotes (G89), so they hold for YES and LL.
#
# Index sets: J is the stage, WW is ALLSOW, SOW the states of the tree (`stages_stc!`). The year flag
# `LL--ORD(LL)` is the last element of ALLYEAR, '0' (G31). A statement reads the values from before it
# (G11); `$=` assigns where the right side is nonzero or EPS (G24); `NOT x` is false for EPS (G25); a
# controlling index filters by its set (G8, G27).

"""
    ctl_stc(tm, name)

The members of the set a control index of fillsow.stc names (an alias resolved); `nothing` for the universe.

GAMS: fillsow.stc L24-47 (the indexes of %2 and %3, as stages.stc L189-205 pass them), v4.9.8.
"""
function ctl_stc(tm, name::AbstractString)
    info = tm.data.dump.symbols[uppercase(name)]
    target = info.kind == :alias ? info.alias_with : info.name
    return target == "*" ? nothing : Set{String}(k[1] for k in gset(tm, target).keys)
end

"""
    fillsow_stc!(tm, tr, name, pre, post, year, absolute; period=nothing, baseline=false) -> F

fillsow.stc for the attribute `name` (%1; the parameter assigned is `S_<name>`), with `pre` (%2) and
`post` (%3) the lists of control indexes before and after the year index, `year` (%4) "T", "LL" or "",
`absolute` (%5 YES), `period` (%6: `:sw_t` for `SW_T(T,WW)`, `:superyr` for `SUPERYR(T,LL)`, `:yes`)
and `baseline` (%7 YES). `tr` is the event tree of `stages_stc!` (`sw_tree_stc!`). Returns the scalar
F as L28 leaves it (CARD of the attribute).

- L24: at stage 1 only SOW 1 holds data: the records of the other SOWs are removed.
- L27: a record at year '0' flags each series (the other indexes, the stage and the SOW) with data.
- L31: a SOW whose parent took its children from the first parent (SW_CPMAP) and that has no data
  of its own at a stage takes the data of the SOW it copies; with a period index, only for the
  periods the stage is valid in (SW_TSTG).
- L33: a multiplier (%5 NO) ends here; its flags at '0' stay.
- L36: the flags again when L31 added records.
- L39: with `baseline`, the deterministic attribute becomes stage 1, SOW 1, where that has no data.
- L43-44: the merge to one stage: for each stage in turn, the stage-1 record of every SOW alive in
  the period takes the value its ancestor at that stage holds, so a later stage overrides an
  earlier one. With an end year (LL, the cumulative limits) the period is the one whose SUPERYR
  holds the year.
- L47: with LL, the flags at '0' are removed.

Only the forms stages.stc L189-205 call are translated: %4 T with %6 `SW_T(T,WW)` (`period=:sw_t`), %4
LL with %6 `SUPERYR(T,LL)` (`:superyr`), and no year with %6 YES (`:yes`); any other pair of %4 and %6
on an absolute attribute stops with an `ArgumentError`. The refusal is wider than stages.stc needs, and it
matters for the file's other callers in the climate module, which are not translated: coef_ext.cli
L114 (CM_CONST, no year, %6 YES) and L202 (CM_MAXC, LL with `SUPERYR(T,LL)`) are among the three forms,
but L115 calls it for DAM_COST with the year index TT and %6 YES, which `fillsow_stc!` stops on
(`year` is T, LL or empty). Whoever translates coef_ext.cli adds that form here first.

GAMS: fillsow.stc L18-47, v4.9.8.
"""
function fillsow_stc!(tm, tr, name::AbstractString, pre::AbstractString, post::AbstractString, year::AbstractString,
                      absolute::Bool; period=nothing, baseline::Bool=false)
    year in ("T", "LL", "") || throw(ArgumentError("fillsow.stc %4 is T, LL or empty, not $year"))
    fpre = Any[ctl_stc(tm, strip(s)) for s in split(pre, ',') if !isempty(strip(s))]
    fpost = Any[ctl_stc(tm, strip(s)) for s in split(post, ',') if !isempty(strip(s))]
    np, nq = length(fpre), length(fpost)
    yi = year == "" ? 0 : np + 1                         # the position of the year index
    N = np + (yi > 0 ? 1 : 0) + nq + 2
    return _fillsow_stc!(tm, tr, name, gvalues(tm, "S_" * name, N), yi > 0 ? Any[fpre; nothing; fpost] : Any[fpre; fpost],
                         yi, year, absolute, period, baseline)
end

# GAMS: fillsow.stc L24-47, v4.9.8: the statements of `fillsow_stc!`, typed on the attribute's dimension.
function _fillsow_stc!(tm, tr, name, x::Dict{K,Float64}, fs, yi, year, absolute, period, baseline) where {N,K<:NTuple{N,String}}
    jp, wp = N - 1, N                                    # J and the SOW
    jset, wset, sowset, tset = tr.jset, tr.wset, tr.sowset, tr.tset
    zero_lbl = tr.year0                                  # LL--ORD(LL): '0' (G31)
    dom(k) = passes(k, fs)                               # the %2 and %3 indexes in their sets
    yrok(k) = year == "T" ? k[yi] in tset : year == "LL" ? k[yi] in tr.allyear : true
    at(k, i, l) = K(ntuple(n -> n == i ? l : k[n], N))
    at2(k, j, w) = K(ntuple(n -> n == jp ? j : n == wp ? w : k[n], N))
    flag(k) = yi > 0 ? at(k, yi, zero_lbl) : k           # %2%IX%%TAIL%: the series' flag (the record itself with no year)

    # L24: S_%1(%2%4%TAIL%,'1',SOW)$(NOT SAMEAS(SOW,'1')) = 0
    filter!(((k, _),) -> !(dom(k) && yrok(k) && k[jp] == "1" && k[wp] in sowset && k[wp] != "1"), x)

    # L27: $IF NOT '%4'=='' S_%1(%2LL--ORD(LL)%TAIL%,J,WW) $= S_%1(%2LL%TAIL%,J,WW)
    #   (every LL of a series writes the one record at '0': the last LL in GAMS order with a record gives its value)
    function flags!()
        best = Dict{K,Tuple{Int,Float64}}()
        for (k, v) in x
            (dom(k) && k[yi] in tr.allyear && k[jp] in jset && k[wp] in wset) || continue
            f, p = flag(k), tr.yearpos[k[yi]]
            (!haskey(best, f) || p > best[f][1]) && (best[f] = (p, v))
        end
        foreach(((f, pv),) -> (x[f] = pv[2]), best)
    end
    yi > 0 && flags!()
    F = length(x)                                        # L28: F = CARD(S_%1)

    # apply!(acc): `X(k) $= SUM(...)` for the sums gathered in `acc`
    apply!(acc) = foreach(((k, s),) -> iszero(s) || (x[k] = s.eps ? 0.0 : s.v), acc)
    add!(acc, k, v) = (acc[k] = get(acc, k, GZERO) + (v == 0.0 ? GEPS : GNum(v)))

    # L31: S_%1(%2%4%TAIL%,J,WW)$(%STG%(NOT S_%1(%2%IX%%TAIL%,J,WW))) $= SUM(SW_CPMAP(J,WW,SOW),S_%1(%2%4%TAIL%,J,SOW))
    acc = Dict{K,GNum}()
    for (k, v) in x
        (dom(k) && yrok(k) && k[jp] in jset && k[wp] in sowset) || continue
        for ww in get(tr.cp_to, (k[jp], k[wp]), String[])                  # SW_CPMAP(J,WW,SOW)
            (year == "T" && !((k[yi], k[jp]) in tr.sw_tstg)) && continue   # %STG%: SW_TSTG(T,J)$
            t = at(k, wp, ww)
            haskey(x, flag(t)) && continue                                 # NOT S_%1(%2%IX%%TAIL%,J,WW): EPS is data (G25)
            add!(acc, t, v)
        end
    end
    apply!(acc)

    # L33: $IF NOT '%5' == 'YES' $EXIT
    if !absolute
        gput!(tm, "S_" * name, x)
        return Float64(F)
    end

    # L36: $IF NOT '%4'=='' IF(CARD(S_%1)>F, S_%1(%2LL--ORD(LL)%TAIL%,J,WW) $= S_%1(%2LL%TAIL%,J,WW))
    (yi > 0 && length(x) > F) && flags!()

    # L39: $IF '%7'==YES S_%1(%2%4%TAIL%,'1','1')$(NOT S_%1(%2%IX%%TAIL%,'1','1')) $= %1(%2%4%TAIL%)
    if baseline
        put = Pair{K,Float64}[]
        for (b, v) in gparam_opt(tm.data, name, N - 2).values
            k = K((b..., "1", "1"))
            (dom(k) && yrok(k)) || continue
            haskey(x, flag(k)) || push!(put, k => v)
        end
        foreach(((k, v),) -> (x[k] = v), put)
    end

    # L43: $IFI NOT '%4'==LL LOOP(J$SW_START(J),S_%1(%2%4%TAIL%,'1',WW)$(%STG%%6) $= SUM(SW_REV(WW,J,SOW),S_%1(%2%4%TAIL%,J,SOW)))
    # L44: $IFI '%4' == LL   LOOP(SW_TSTG(T,J), S_%1(%2%4%TAIL%,'1',WW)$(%6$SW_T(T,WW)) $= SUM(SW_REV(WW,J,SOW),S_%1(%2%4%TAIL%,J,SOW)))
    # merge!(j, ok): one statement, the records of stage j added to stage 1 of the SOWs `ok(k, ww)` admits
    function merge!(j, ok)
        acc = Dict{K,GNum}()
        for (k, v) in x
            (k[jp] == j && dom(k) && yrok(k) && k[wp] in sowset) || continue
            for ww in get(tr.rev_to, (j, k[wp]), String[])                 # SW_REV(WW,J,SOW)
                ok(k, ww) && add!(acc, at2(k, "1", ww), v)
            end
        end
        apply!(acc)
    end
    if year == "T"
        period === :sw_t || throw(ArgumentError("fillsow.stc with %4 = T is called with %6 = SW_T(T,WW) (stages.stc L190-202)"))
        for j in tr.jstart                               # LOOP(J$SW_START(J), ...): SW_TSTG(T,J)$SW_T(T,WW)
            merge!(j, (k, ww) -> (k[yi], j) in tr.sw_tstg && (k[yi], ww) in tr.sw_t)
        end
    elseif year == ""
        period === :yes || throw(ArgumentError("fillsow.stc with no year index is called with %6 = YES (stages.stc L204-205)"))
        foreach(j -> merge!(j, (k, ww) -> true), tr.jstart)
    else
        period === :superyr || throw(ArgumentError("fillsow.stc with %4 = LL is called with %6 = SUPERYR(T,LL) (stages.stc L196-197)"))
        for (t, j) in tr.tstg_order                      # LOOP(SW_TSTG(T,J), ...): SUPERYR(T,LL)$SW_T(T,WW)
            merge!(j, (k, ww) -> (t, k[yi]) in tr.superyr && (t, ww) in tr.sw_t)
        end
        # L47: $IF '%4'=='LL' S_%1(%2%IX%%TAIL%,J,WW) = 0
        filter!(((k, _),) -> !(k[yi] == zero_lbl && dom(k) && k[jp] in jset && k[wp] in wset), x)
    end
    gput!(tm, "S_" * name, x)
    return Float64(F)
end
