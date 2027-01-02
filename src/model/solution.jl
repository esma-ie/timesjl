# Issue #97 (M1.6, started before M1.6 opens, as an experiment: James, 12 Nov 2026): the solution
# of a solved model written as a TIMES.jl dump, in the layout the reference harness writes from
# GAMS's GDX files (reference/python/gdx2arrow.py, format version 1). Downstream tools then read
# results from GAMS (the harness's `final/` dump: GAMS's `execute_unload` after the SOLVE) and
# from TIMES.jl with one reader, and compare them with no conversion step.
#
# This is not a translation of GAMS code: GAMS writes its solution to a GDX file, which TIMES.jl
# does not write. The report parameters of rpt*.mod (PAR_*, CST_*) come with M1.6 proper.

"""
    write_solution(tm, dir; source="", solver="", step=nothing, periods=nothing) -> String

Write the solution of the solved model `tm` to `dir` as a TIMES.jl dump (`manifest.json`,
`uels.arrow`, one `<symbol>.arrow` per variable and equation family with rows), and return `dir`.

Every variable and equation instance TIMES.jl generated is written, family by family in
declaration and creation order, with the columns of a GAMS GDX solution:

- `level`: the value of the variable; for an equation, the value of its variable terms (the
  row activity: GAMS moves the constants to the right-hand side, as JuMP does);
- `marginal`: for a variable its reduced cost (`JuMP.reduced_cost`), for an equation its dual
  (`JuMP.dual`). For a minimisation, both are the change in the objective per unit of the bound
  or right-hand side, GAMS's sign convention. `NaN` (special value NA) when the solver gave no
  duals;
- `lower`, `upper`: the bounds (for an equation, its right-hand side: `=E=` both, `=G=` the
  lower, `=L=` the upper), `±Inf` where there is none;
- `scale`: 1 (TIMES.jl does not scale).

Domains, GAMS types and descriptions come from the model's input dump (`tm.data`), so the
column names match GAMS's. A type the input dump does not give (TIMES.jl's own dump from DD
files has none, K2) comes from the model: `positive`, `free`, `integer` or `binary` for a variable, `eq`, `geq`,
`leq` or `nonbinding` (=N=) for an equation. The manifest adds `content = "solution"`, the objective, the
termination status and `solver`; for one step of a stepped run (`step`, the step's number, and
`periods`, its periods; [`write_step_solution`](@ref)) also `step` and `periods`. The layout, the
names and the units of every column: docs/arrow-v1.md.

A zero is written as 0.0: the solver's -0.0 (HiGHS gives it for many levels and duals) loses its
sign, since -0.0 is the format's EPS. Every other value is written as the solver gave it.

Not written, unlike GAMS's GDX: instances that no row references (GAMS keeps records with
non-default values), and EPS marginals (GAMS writes EPS for a zero marginal of a non-basic
column; TIMES.jl writes 0). Under REDUCE the flows that cal_red.red substitutes are not
columns, as in GAMS's model; their levels come with the report (M1.6).
"""
function write_solution(tm::TimesModel, dir::AbstractString; source::AbstractString="", solver::AbstractString="",
                        step::Union{Nothing,Integer}=nothing, periods=nothing)
    m = tm.model
    JuMP.has_values(m) || throw(ArgumentError("write_solution: the model has no solution; solve it first"))
    duals = JuMP.has_duals(m)
    mkpath(dir)
    uels, seen = String[], Set{String}()
    addlabels!(k) = for x in k
        x in seen || (push!(seen, x); push!(uels, x))
    end
    sv(x) = isnan(x) ? Int8(2) : Int8(0)
    z(x) = x == 0 ? 0.0 : x             # -0.0 is the format's EPS: a zero from the solver is written as 0.0
    entries = Any[]

    function entry!(name, kind, N, rows, dflt_type)
        info = get(tm.data.dump.symbols, uppercase(name), nothing)
        dom = info !== nothing && length(info.domain) == N ? copy(info.domain) : fill("*", N)
        typ = info !== nothing && !isempty(info.type) ? info.type : dflt_type
        e = Dict{String,Any}("name" => info === nothing ? name : info.name, "kind" => kind, "type" => typ,
                             "dimension" => N, "domain" => dom,
                             "description" => info === nothing ? "" : info.description,
                             "records" => 0, "file" => nothing)
        if !isempty(rows.keys)
            ks = rows.keys
            foreach(addlabels!, ks)
            cols = Pair{Symbol,Any}[Symbol("d", i) => String[k[i] for k in ks] for i in 1:N]
            for c in (:level, :marginal, :lower, :upper, :scale)
                v = z.(getfield(rows, c))
                push!(cols, c => v)
                push!(cols, Symbol(c, "__sv") => Int8[sv(x) for x in v])
            end
            file = e["name"] * ".arrow"
            Arrow.write(joinpath(dir, file), NamedTuple(cols))
            e["records"] = length(ks)
            e["file"] = file
        end
        push!(entries, e)
    end

    for u in tm.vars.order
        f = tm.vars.families[u]
        N = dimension(f.spec)
        n = length(f.keys)
        lv, mg, lo, up = Vector{Float64}(undef, n), Vector{Float64}(undef, n), Vector{Float64}(undef, n), Vector{Float64}(undef, n)
        for (i, k) in enumerate(f.keys)
            v = f.refs[k]
            lv[i] = JuMP.value(v)
            mg[i] = duals ? JuMP.reduced_cost(v) : NaN
            if JuMP.is_fixed(v)
                lo[i] = up[i] = JuMP.fix_value(v)
            else
                lo[i] = JuMP.has_lower_bound(v) ? JuMP.lower_bound(v) : -Inf
                up[i] = JuMP.has_upper_bound(v) ? JuMP.upper_bound(v) : Inf
            end
        end
        entry!(f.spec.name, "variable", N, (keys=f.keys, level=lv, marginal=mg, lower=lo, upper=up, scale=ones(n)),
               f.spec.vartype !== :continuous ? string(f.spec.vartype) : f.spec.positive ? "positive" : "free")
    end

    for u in tm.eqs.order
        f = tm.eqs.families[u]
        N = _eqdim(f)                   # from the type: a family may have no rows
        n = length(f.keys)
        lv, mg, lo, up = Vector{Float64}(undef, n), Vector{Float64}(undef, n), Vector{Float64}(undef, n), Vector{Float64}(undef, n)
        typ = ""
        for (i, k) in enumerate(f.keys)
            c = f.refs[k]
            lv[i] = JuMP.value(c)
            mg[i] = duals ? JuMP.dual(c) : NaN
            s = JuMP.constraint_object(c).set
            lo[i], up[i], t = _rowbounds(s)
            i == 1 && (typ = t)
        end
        entry!(f.name, "equation", N, (keys=f.keys, level=lv, marginal=mg, lower=lo, upper=up, scale=ones(n)), typ)
    end

    Arrow.write(joinpath(dir, "uels.arrow"), (uel=uels,))
    st = JuMP.termination_status(m)
    manifest = Dict{String,Any}("format" => Reference.FORMAT, "format_version" => 1, "content" => "solution",
                                "source" => source, "solver" => solver, "termination" => string(st),
                                "objective" => JuMP.objective_value(m), "duals" => duals,
                                "times_version" => "$(TIMES_GAMS_VERSION) @ $(TIMES_GAMS_COMMIT)",
                                "uels" => "uels.arrow", "symbols" => entries)
    step === nothing || (manifest["step"] = Int(step))
    periods === nothing || (manifest["periods"] = String[string(p) for p in periods])
    open(joinpath(dir, "manifest.json"), "w") do io
        JSON.print(io, manifest, 1)
    end
    return String(dir)
end

_eqdim(::EqFamily{N}) where {N} = N

"""
    step_solution_dir(out, k) -> String

The folder of the solution of step `k` of a stepped run whose output goes to `out`:
`out/steps/<k>/solution`, as the reference harness keeps GAMS's dump after the SOLVE of step k in
`steps/<k>/final` (reference/README.md, "The steps of a stepped run").
"""
step_solution_dir(out::AbstractString, k::Integer) = joinpath(out, "steps", string(k), "solution")

"""
    write_step_solution(st, out, info; source="", solver="") -> String

Write the solution of one step of a stepped run: `st` is the solved model of the step and `info`
the step's record, as `solve_stepped!` hands both to its `step_hook`. The solution goes to
[`step_solution_dir`](@ref)`(out, info.step)`, written by [`write_solution`](@ref) with the step and
its periods in the manifest (`step`, `periods`).

What the folder holds: the level and marginal of every column and row of the step's model, as the
solver left them at the end of the SOLVE of that step (solve.mod L37, in the loop of solve.stp
L109-321; v4.9.8). The rows of a step's model are those over the periods of the step (SUBT,
maindrv.mod L38-40). Its columns of the earlier steps' periods (BACKWARD) are set at solve.stp
L199-233: VAR_ACT, VAR_FLO, VAR_IRE, VAR_SIN, VAR_SOUT, VAR_UPS, VAR_UPT, VAR_UDP, VAR_COMNET,
VAR_COMPRD, VAR_ELAST and VAR_DAM (L200-212), VAR_SCAP (L220) and VAR_BLND (L233) are fixed at their
levels; VAR_NCAP is fixed at MAX(EPS, level) (L214); VAR_CAP is freed (UP = INF, LO = 0; L215-216).
Not fixed there are, among others, VAR_RCAP, VAR_RLD and the period-indexed UC slacks (VAR_UCT,
VAR_UCRT, VAR_UCTS, VAR_UCRTS). L250-255, inside `IF(MY_FYEAR, ...)` (L236), would loosen the fixing
of VAR_IRE, and of VAR_ACT under REDUCE, to a band around the level (TOLX); MY_FYEAR is set only
when %RTPX% is X (L46; maindrv.mod L41), which needs REG_FIXT to be defined; REG_FIXT is always
declared (initmty.mod L289), but is defined only with FIXBOH (without it, setglobs.gms L11 \$KILLs
it, so maindrv.mod L41's `\$IF DEFINED REG_FIXT` is false); `solve_stepped!` refuses FIXBOH
(`stp_init!`), so those lines never apply here. Its columns of the later periods (FORWARD) are set
at L266-282: VAR_ACT, VAR_FLO, VAR_SIN and VAR_SOUT (L268-272), VAR_COMNET, VAR_COMPRD and VAR_ELAST
(L274-276) and VAR_BLND (L281) are fixed at zero. L268-272 run over RTP_VINTYR(R,V,FORWARD(T),P),
and V (an alias of MODLYEAR, setglobs.gms L147) is without the pending periods in a step (solve.stp
L115, `V(FORWARD) = NO`): so L268-272 fix what earlier vintages do in a pending period and leave a
pending vintage's own records alone (as src/model/bnd_stp.jl says). VAR_IRE is not fixed (its line
is commented out, L270); VAR_CAP gets LO = 0 and UP = CAP_BND's upper bound where one is given
(L278-279). The other columns of those periods are not touched there: among others VAR_NCAP,
VAR_UPS, VAR_UPT, VAR_UDP, VAR_SCAP, VAR_RCAP, VAR_RLD, VAR_DAM and the UC slacks. Whether they are
in a step's model at all is not confirmed from the source: the rows are over the step's periods
(SUBT, maindrv.mod L38-40), but solve.stp alone does not show that no row of a step reaches such a
column. GAMS fixes VAR_ELAST (L211, L276) and VAR_DAM (L212, only under `\$IF DEFINED %VAR%_DAM`);
TIMES.jl's step bounds translate L211 and L276 since M1.3 change 77b, with bndmain.mod L20-21 after
each step; L212 is not translated until change 77c, and a stepped run with damage costs is refused
(src/model/bnd_stp.jl L42-46). Not in it:
what solve.stp does after the SOLVE (L299-301, a zero marginal of VAR_UC, VAR_UCR or VAR_CUMFLO
given the value saved before the solve; L325-330 after the loop, L330 only under MY_FYEAR), and the
run's merged point (SOLVEOPT=MERGE, L286), which `solve_stepped!` keeps in its point store.

GAMS: solve.stp L109, L286, L294 (the SOLVE of a step); solve.mod L37, v4.9.8.
"""
function write_step_solution(st::TimesModel, out::AbstractString, info; source::AbstractString="",
                             solver::AbstractString="")
    return write_solution(st, step_solution_dir(out, info.step); source=source, solver=solver, step=info.step,
                          periods=info.periods)
end

# the bounds of a row from its JuMP set, and GAMS's equation type
_rowbounds(s::JuMP.MOI.EqualTo) = (s.value, s.value, "eq")
_rowbounds(s::JuMP.MOI.GreaterThan) = (s.lower, Inf, "geq")
_rowbounds(s::JuMP.MOI.LessThan) = (-Inf, s.upper, "leq")
# an =N= row (gconstraint!: lhs - rhs in [-Inf, Inf]) is GAMS's type "nonbinding", as gams.transfer names it
_rowbounds(s::JuMP.MOI.Interval) = (s.lower, s.upper, isinf(s.lower) && isinf(s.upper) ? "nonbinding" : "range")
_rowbounds(s) = (-Inf, Inf, "")
