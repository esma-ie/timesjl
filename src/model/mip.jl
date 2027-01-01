# M1.7 (2): solving a model with integer columns.
#
# GAMS solves such a run as a MIP (solve.mod L24-33, v4.9.8: %SOLMIP% YES, `$SET MIXLP MI`). The file
# holds what `run_model` needs beside the translated equations: whether the model has integer columns,
# the gap it is solved to, and the one line on what its saved solution lacks.

"The number of discrete columns of the generated model: integer, binary, semi-continuous, semi-integer, in special ordered sets."
function discrete_columns(m::JuMP.Model)
    n = 0
    for (F, S) in JuMP.list_of_constraint_types(m)
        if F === JuMP.VariableRef && S <: Union{JuMP.MOI.Integer,JuMP.MOI.ZeroOne,JuMP.MOI.Semicontinuous,JuMP.MOI.Semiinteger}
            n += JuMP.num_constraints(m, F, S)
        elseif S <: Union{JuMP.MOI.SOS1,JuMP.MOI.SOS2}
            n += sum(c -> length(JuMP.constraint_object(c).func), JuMP.all_constraints(m, F, S); init=0)
        end
    end
    return n
end

"""
    mip_gap!(attrs, m) -> Bool

The HiGHS options of a run whose model `m` has discrete columns: a zero relative gap (`mip_rel_gap`), as the
mixed-integer GAMS references are solved with (`optcr=0`; James, 30 Dec 2026, plan-q38). HiGHS's own default
is 1e-4. An option file that gives `mip_rel_gap` keeps its value. HiGHS's absolute gap (`mip_abs_gap`) is not
touched. Returns whether the option was added; an LP's options are unchanged.
"""
function mip_gap!(attrs::Vector{Pair{String,Any}}, m::JuMP.Model)
    (any(p -> first(p) == "mip_rel_gap", attrs) || discrete_columns(m) == 0) && return false
    push!(attrs, "mip_rel_gap" => 0.0)
    return true
end

"""
    set_mip_gap!(m) -> m

`mip_gap!` for a model whose optimizer is set already to HiGHS: the gate scripts, which solve the same model as
`run_model` and so to the same gap. Nothing for an LP.
"""
function set_mip_gap!(m::JuMP.Model)
    attrs = Pair{String,Any}[]
    mip_gap!(attrs, m)
    foreach(((a, v),) -> JuMP.set_attribute(m, a, v), attrs)
    return m
end
