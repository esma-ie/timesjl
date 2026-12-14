# #221 d4: the equation store after holdfixed! (src/ext/vda/dynslite.jl; GAMS: dynslite.vda L114,
# %MODEL_NAME%.HOLDFIXED=1). holdfixed! takes out of the JuMP model the rows whose columns are all
# fixed, as GAMS does not generate them. Before this fix it left their keys and references in the
# equation store (tm.eqs), and whatever walked the store after generation stopped on them. The rows
# now leave the model and the store together (deleteeqs!, src/model/equations.jl).
#
# Checked on the public fixture demo12_tsoff_disp (TIMES_Demo demo12, CC BY 4.0, crafted case with
# dynamic timeslices and the dispatching rows: 14 of the 24 rows of EQ_ACTRMPC are created and
# removed again), from one generation:
#
#   - the store lists exactly the rows and the columns of the model, each reference valid, each
#     row under its GAMS name, and the family's count is the number of its rows in the model;
#   - the walkers of the store run on it as it is: lp_record of scripts/p2_identity.jl (which had
#     to be given a cleaned copy before) and write_solution (src/model/solution.jl);
#   - the LP is the one the committed order fingerprint describes (same rows, columns, order and
#     backend indices), compared on the Julia and package versions that wrote the file;
#   - deleteeqs! itself: nothing to delete, a whole family deleted, and its stops, each before
#     anything is deleted: a row given twice, a row the store does not list, a row no longer in
#     the model.
#
# Not confirmed against GAMS (no GAMS solution dump with equation records exists for a
# dynamic-timeslice case yet): whether GAMS's solution lists the rows and the fixed columns that
# HOLDFIXED keeps out of the matrix. The counts of write_solution below pin what the store holds
# (the rows of the LP), not what GAMS reports; layer 4 (M1.6) decides the reports.

isdefined(@__MODULE__, :P2Identity) || @eval module P2Identity
    include(joinpath($(@__DIR__), "..", "..", "scripts", "p2_identity.jl"))
end
isdefined(P2Identity, :order_main) ||
    Base.include(P2Identity, joinpath(@__DIR__, "..", "..", "scripts", "order_fingerprints.jl"))
import JSON, JuMP, HiGHS
using TIMES: generate!, write_solution, deleteeqs!, colname
using TIMES.Reference: load_dump

let fixtures = joinpath(@__DIR__, "..", "fixtures"), prefix = "demo12_tsoff_disp"
    tm = P2Identity.p2_fixture_model(prefix; fixtures)
    generate!(tm)
    m = tm.model
    eqs = tm.eqs
    nrow = JuMP.num_constraints(m; count_variable_in_set_constraints=false)
    model_rows = [JuMP.name(c) for (F, S) in JuMP.list_of_constraint_types(m) if F <: JuMP.GenericAffExpr
                  for c in JuMP.all_constraints(m, F, S)]

    @testset "the store lists the rows of the model, and only them" begin
        @test nrow == 3239 == length(model_rows)                        # public_fixtures.toml
        @test sum(length(eqs.families[u].keys) for u in eqs.order) == nrow
        @test sort!(collect(keys(eqs.families))) == sort(eqs.order) && allunique(eqs.order)
        store_rows = String[]
        for u in eqs.order
            f = eqs.families[u]
            @test !isempty(f.keys)                                      # a family in the store has a row
            @test length(f.keys) == length(f.refs) == length(f) && allunique(f.keys)
            @test all(k -> JuMP.is_valid(m, f.refs[k]), f.keys)
            @test all(k -> JuMP.name(f.refs[k]) == colname(u, k), f.keys)
            append!(store_rows, colname(u, k) for k in f.keys)
        end
        @test sort!(store_rows) == sort(model_rows)
        # the family holdfixed! takes rows from: 10 of the 24 rows created are in GAMS's matrix
        f = eqs.families["EQ_ACTRMPC"]
        @test length(f.keys) == 10 == count(startswith("EQ_ACTRMPC("), model_rows)
        # the columns: holdfixed! always took the fixed ones out of the variable store
        @test sum(length(tm.vars.families[u].keys) for u in tm.vars.order) == JuMP.num_variables(m) == 4416
        @test all(f -> length(f.keys) == length(f.refs) && all(k -> JuMP.is_valid(m, f.refs[k]), f.keys),
                  values(tm.vars.families))
    end

    @testset "the walkers of the store run on it as it is" begin
        @test P2Identity.order_store_rows(tm) == nrow
        rec = P2Identity.lp_record(tm)                                  # no cleaned copy needed
        @test length(rec.rownames) == nrow && rec.families == eqs.order
        @test rec.famrows == [length(eqs.families[u].keys) for u in eqs.order]
        fp = P2Identity.lp_fingerprint(rec)
        @test (fp["rows"], fp["columns"], fp["nonzeros"]) == (3239, 4416, 17811)

        # the LP did not change: the committed fingerprint of this fixture, written before the fix
        # (it records the order of the rows and each row's index in JuMP's backend)
        file = JSON.parsefile(joinpath(fixtures, "order_fingerprints.json"))
        if file["julia"] == string(VERSION) && file["packages"] == P2Identity.order_packages()
            old = file["fixtures"][prefix]
            @test fp["lp"] == old["lp"]
            @test all(p -> fp["parts"][p] == old["parts"][p], P2Identity.P2_LP_PARTS)
        else
            @test fp["parts"]["rows"] == file["fixtures"][prefix]["parts"]["rows"]         # the names, on any version
            @test fp["parts"]["columns"] == file["fixtures"][prefix]["parts"]["columns"]
        end

        # the solution reader walks every row of the store (level, dual, bounds). The two counts are
        # the store's, the rows of the LP: what GAMS's own solution lists under HOLDFIXED is not
        # confirmed (see the header)
        JuMP.set_optimizer(m, HiGHS.Optimizer)
        JuMP.set_silent(m)
        # no "threads" attribute: HiGHS fixes its thread count at the first solve of a process
        JuMP.optimize!(m)
        @test JuMP.termination_status(m) == JuMP.OPTIMAL
        d = load_dump(write_solution(tm, mktempdir(); source=prefix, solver="HiGHS"))
        @test sum(s.records for s in values(d.symbols) if s.kind === :equation) == nrow
        @test d.symbols["EQ_ACTRMPC"].records == 10
    end

    @testset "deleteeqs!" begin
        order, names = copy(eqs.order), Dict(u => copy(eqs.families[u].keys) for u in eqs.order)
        @test deleteeqs!(tm, JuMP.ConstraintRef[]) == 0
        @test eqs.order == order

        # some rows of a family: the others keep their order; the other families are untouched
        f = eqs.families["EQ_ACTRMPC"]
        gone = f.keys[[2, 5]]
        @test deleteeqs!(tm, [f.refs[k] for k in gone]) == 2
        @test f.keys == filter(!in(gone), names["EQ_ACTRMPC"]) && !any(k -> haskey(f.refs, k), gone)
        @test eqs.order == order && all(u -> u == "EQ_ACTRMPC" || eqs.families[u].keys == names[u], order)
        @test P2Identity.order_store_rows(tm) == nrow - 2 == JuMP.num_constraints(m; count_variable_in_set_constraints=false)

        # the rest of the family: it leaves the store, as a family that never had a row is not in it
        @test deleteeqs!(tm, [f.refs[k] for k in f.keys]) == 8
        @test !haskey(eqs.families, "EQ_ACTRMPC") && eqs.order == filter(!=("EQ_ACTRMPC"), order)
        @test P2Identity.order_store_rows(tm) == nrow - 10 == JuMP.num_constraints(m; count_variable_in_set_constraints=false)
        @test length(P2Identity.lp_record(tm).rownames) == nrow - 10

        # the stops, each before anything is deleted from the model or the store
        g = eqs.families[eqs.order[2]]
        g1, g2 = g.refs[g.keys[1]], g.refs[g.keys[2]]
        gkeys, left = copy(g.keys), nrow - 10
        unchanged() = g.keys == gkeys && P2Identity.order_store_rows(tm) == left ==
                      JuMP.num_constraints(m; count_variable_in_set_constraints=false) - 1    # - 1: `outside`
        outside = JuMP.@constraint(m, first(JuMP.all_variables(m)) <= 1e30)    # a row the store does not list
        @test_throws "given twice" deleteeqs!(tm, [g1, g2, g1])
        @test unchanged()
        @test_throws "1 of them listed in the equation store" deleteeqs!(tm, [g1, outside])
        @test unchanged() && JuMP.is_valid(m, g1) && JuMP.is_valid(m, outside)

        # a row deleted from the model alone (the fault this change removes) is found, not passed over:
        # by the order check's guard, and by deleteeqs! when it is given that row
        JuMP.delete(m, g1)
        @test_throws "not in the JuMP model" P2Identity.order_store_rows(tm)
        @test_throws "not in the JuMP model" deleteeqs!(tm, [g2, g1])
        @test JuMP.is_valid(m, g2) && g.keys == gkeys
        # and it does not hide a row the store does not list: the store's entries are matched to the
        # rows given, so the dead row cannot stand in for `outside`
        @test_throws "0 of them listed in the equation store" deleteeqs!(tm, [outside])
        @test JuMP.is_valid(m, outside)
        # the rows of the store that are in the model can still be removed
        @test deleteeqs!(tm, [g2]) == 1 && !JuMP.is_valid(m, g2) && g.keys == gkeys[[1; 3:end]]
    end
end
