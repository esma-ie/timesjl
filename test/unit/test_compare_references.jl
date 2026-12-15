# scripts/compare_references.jl: two GAMS reference folders compared with each other at layer 1
# (sets and parameters) and layer 2 (the matrix).
#
# The big reference folders are not in the repository, so small ones are built here in a temporary
# folder from committed fixtures: tiny_dump stands for each checkpoint dump, and the CONVERT matrix
# of the last step of demo12_step (TIMES_Demo demo12, CC BY 4.0; test/fixtures/public_fixtures.toml)
# for the matrix. A reference compared with a copy of itself must pass as "identical"; one changed
# value, label, record, file or folder on one side must be seen, named and counted.

isdefined(@__MODULE__, :CompareReferences) || @eval module CompareReferences
    include(joinpath($(@__DIR__), "..", "..", "scripts", "compare_references.jl"))
end
import JSON

module CompareReferencesHelpers
import JSON
using TIMES
const Arrow = TIMES.Reference.Arrow
const Tables = TIMES.Reference.Tables

const CHECKPOINTS = ("input", "init", "prep", "prelv", "ppm", "coef", "presolve")

"Copy a fixture folder so that the copy can be changed."
function copy_dump(from, to)
    mkpath(dirname(to))
    cp(from, to)
    chmod(to, 0o700; recursive=true)
    return to
end

"What a GAMS run writes in the run manifest, as far as the comparison reads it."
gams_run(platform; returncode=0) = Dict{String,Any}("returncode" => returncode, "wall_s" => 2.0,
    "gams_version" => "GAMS 54.6.1  20a39885 Oct 24, 2026          $platform - 11/28/26 19:15:52 Page 1")

"""
Write a small reference `<root>/<model>/<variant>/`: the seven checkpoint dumps, and with `matrix`
the matrix and its dictionary (in `steps/<k>/` for a stepped run of `steps` steps). `stages` marks
it as a stochastic run. Returns the variant's folder.
"""
function make_reference(root, fixtures; model="small", variant="reduce_off", matrix=false, steps=0, stages=false,
                        platform="WEX-WEI x86 64bit/MS Windows")
    dir = joinpath(root, model, variant)
    dumps = Dict{String,Any}()
    for name in (steps > 0 ? (CHECKPOINTS..., "equ") : CHECKPOINTS)
        copy_dump(joinpath(fixtures, "tiny_dump"), joinpath(dir, name))
        dumps[name] = Dict("symbols" => 8, "dir" => name)
    end
    mfix = joinpath(fixtures, "demo12_step_step3_matrix")
    for prefix in (steps > 0 ? ["steps/$k/" for k in 1:steps] : matrix ? [""] : String[])
        copy_dump(joinpath(mfix, "matrix"), joinpath(dir, split(prefix * "matrix", '/')...))
        copy_dump(joinpath(mfix, "dictmap"), joinpath(dir, split(prefix * "matrix_dictmap", '/')...))
        dumps[prefix*"matrix"] = Dict("symbols" => 18, "dir" => "matrix")
        dumps[prefix*"matrix_dictmap"] = Dict("symbols" => 54, "dir" => "matrix_dictmap")
    end
    runs = Dict{String,Any}("solve_cplex" => gams_run(platform), "presolve" => gams_run(platform), "convert" => gams_run(platform))
    runs["solve_cplex"]["solveinfo"] = Dict("modelstat" => 1.0, "solvestat" => 1.0, "objval" => 100.0)
    runs["convert"]["solveinfo"] = Dict("modelstat" => 14.0, "solvestat" => 1.0, "numequ" => 540.0, "numvar" => 1949.0, "numnz" => 4756.0)
    manifest = Dict{String,Any}("harness_version" => "0.3.10", "model" => model, "variant" => variant, "overrides" => Dict("REDUCE" => "NO"),
                                "created_utc" => "2026-11-28T19:15:51+00:00", "host" => Dict("platform" => platform),
                                "times" => Dict("version" => "4.9.8", "commit" => "7064680430fe6e42ef3a29a1472ad54a0f8ee68f", "path" => "somewhere"),
                                "runs" => runs, "dumps" => dumps,
                                "patch" => Dict{String,Any}("overrides" => Dict("REDUCE" => "NO"), "removed_lp_options" => ["option LP=CBC;"]))
    if steps > 0
        manifest["steps"] = steps
        manifest["postsolve_skipped"] = Dict("reason" => "stepped")
        runs["solve_cplex"]["steps"] = [Dict("step" => k, "rows" => 540, "columns" => 1949, "nonzeros" => 4756, "solver_status" => 1,
                                             "model_status" => 1, "objective" => 100.0 * k) for k in 1:steps]
    end
    stages && (manifest["postsolve_skipped"] = Dict("reason" => "stages"))
    write_json(joinpath(dir, "manifest.json"), manifest)
    return dir
end

write_json(path, value) = open(f -> JSON.print(f, value, 1), path, "w")

"Change `<dir>/manifest.json` with `f(manifest)`."
function change_manifest!(f, dir)
    path = joinpath(dir, "manifest.json")
    m = JSON.parsefile(path; dicttype=Dict{String,Any})
    f(m)
    write_json(path, m)
end

"Change the Arrow file `path` with `f(columns)`, where `columns[:name]` is a vector that may be changed or replaced."
function change_arrow!(f, path)
    t = Arrow.Table(read(path))     # read into memory first, so that the file can be written again
    names = collect(Tables.columnnames(t))
    cols = Dict{Symbol,Any}(n => collect(Tables.getcolumn(t, n)) for n in names)
    f(cols)
    Arrow.write(path, NamedTuple{Tuple(names)}(Tuple(cols[n] for n in names)))
end

"The first two entries of a vector the other way round."
function swap_first_two!(v)
    v[1], v[2] = v[2], v[1]
    return v
end

"Add the scalar parameter `name` with `value` to the dump in `dir`."
function add_scalar!(dir, name, value)
    Arrow.write(joinpath(dir, name * ".arrow"), (value=Float64[value], value__sv=Int8[0]))
    change_manifest!(dir) do m
        push!(m["symbols"], Dict{String,Any}("name" => name, "kind" => "parameter", "type" => "", "dimension" => 0, "domain" => Any[],
                                             "description" => "", "records" => 1, "file" => name * ".arrow"))
    end
end
end # module CompareReferencesHelpers

let CR = CompareReferences, H = CompareReferencesHelpers
    # Run the comparison of `left` and `right`; returns (ok, record, the printed text).
    function run_compare(left, right; kwargs...)
        io = IOBuffer()
        ok, rec = CR.compare_roots(left, right; io, kwargs...)
        return ok, rec, String(take!(io))
    end
    item(rec, model, name; variant="reduce_off") = only(i for i in rec["items"] if i["model"] == model && i["variant"] == variant && i["item"] == name)
    verdicts(rec, group) = [i["verdict"] for i in rec["items"] if i["group"] == group]

    mktempdir() do tmp
        left = joinpath(tmp, "left")
        H.make_reference(left, FIXTURES; model="small")
        H.make_reference(left, FIXTURES; model="small", variant="as_run")
        H.make_reference(left, FIXTURES; model="withmatrix", matrix=true)
        H.make_reference(left, FIXTURES; model="stepped", steps=2)
        H.make_reference(left, FIXTURES; model="stoch", stages=true)
        n = Ref(0)
        # a fresh copy of the left root, to change on one side
        function right_copy()
            to = joinpath(tmp, "right$(n[] += 1)")
            cp(left, to)
            chmod(to, 0o700; recursive=true)
            return to
        end

        @testset "a reference against a copy of itself: identical, and counted" begin
            right = right_copy()
            ok, rec, text = run_compare(left, right)
            @test ok
            @test rec["verdict"] == "PASS"
            @test all(i -> i["verdict"] == "PASS", rec["items"])
            @test all(i -> i["word"] in ("identical", "same"), rec["items"])
            # 5 variants; layer 1: 7 checkpoints each, and equ in the stepped run; layer 2: matrix,
            # dictionary and LP by name for the plain matrix and for step 1; step 2 on its own
            @test rec["totals"]["variants_compared"] == 5
            @test rec["totals"]["manifest"] == Dict("compared" => 5, "pass" => 5)
            @test rec["totals"]["layer1"] == Dict("compared" => 36, "pass" => 36, "identical" => 36, "within" => 0)
            @test rec["totals"]["layer2"] == Dict("compared" => 6, "pass" => 6, "identical" => 6, "within" => 0)
            @test rec["totals"]["later_steps"] == Dict("compared" => 3, "pass" => 3, "identical" => 3, "within" => 0, "look" => 0)
            @test occursin("== small/reduce_off coef: PASS (identical; 5 sets and parameters, 10 records, 11 labels; 3 other symbols", text)
            @test occursin("== withmatrix/reduce_off LP by name: PASS (identical; 540 rows, 1949 columns, 4756 nonzeros)", text)
            @test occursin("small/reduce_off matrix: in neither run manifest and on neither side, not compared", text)
            @test occursin("solve_cplex: objective 100.0 vs 100.0, exactly equal", text)
            @test endswith(rstrip(text), "0 missing or unreadable)")
            @test findfirst("small/reduce_off", text).start < findfirst("small/as_run", text).start   # reduce_off first
        end

        @testset "one value: within the tolerance, and beyond it" begin
            right = right_copy()
            file = joinpath(right, "small", "reduce_off", "coef", "NCAP_COST.arrow")
            H.change_arrow!(c -> c[:value][1] *= 1 + 5e-10, file)
            ok, rec, text = run_compare(left, right; models=["small"])
            @test ok
            @test item(rec, "small", "coef")["word"] == "within 1e-9"
            @test occursin("== small/reduce_off coef: PASS (within 1e-9; 1 values in 1 symbols not exactly equal", text)
            @test item(rec, "small", "ppm")["word"] == "identical"
            # the last line tells the two kinds of pass apart
            @test rec["totals"]["layer1"] == Dict("compared" => 14, "pass" => 14, "identical" => 13, "within" => 1)
            @test occursin("layer 1 14 of 14 pass (13 identical, 1 within 1e-9)", text)

            H.change_arrow!(c -> c[:value][1] *= 1 + 1e-6, file)
            ok, rec, text = run_compare(left, right; models=["small"])
            @test !ok
            @test rec["verdict"] == "FAIL"
            @test item(rec, "small", "coef")["verdict"] == "FAIL"
            @test item(rec, "small", "coef")["word"] == "DIFFERENT"
            @test any(occursin("NCAP_COST(REG1,2020,ELC01,EUR) value [value]: 1200.5 vs", l) for l in item(rec, "small", "coef")["examples"])
            @test count(==("FAIL"), verdicts(rec, "layer1")) == 1          # the other dumps and the other variant still pass
            @test rec["totals"]["layer1"] == Dict("compared" => 14, "pass" => 13, "identical" => 13, "within" => 0)
            # a wider tolerance on the command line takes it
            ok, rec, _ = run_compare(left, right; models=["small"], rtol=1e-5, rtol_text="1e-5")
            @test ok && item(rec, "small", "coef")["word"] == "within 1e-5"
        end

        @testset "EPS, infinities and NA: equal only to themselves, at any tolerance" begin
            # value__sv: 0 an ordinary number, 1 EPS, 2 NA, 3 UNDEF
            function word_for(a, b; kwargs...)
                l2, right = right_copy(), right_copy()
                for (root, (v, sv)) in ((l2, a), (right, b))
                    H.change_arrow!(c -> (c[:value][1] = v; c[:value__sv][1] = Int8(sv)), joinpath(root, "small", "reduce_off", "coef", "NCAP_COST.arrow"))
                end
                ok, rec, _ = run_compare(l2, right; models=["small"], kwargs...)
                return ok, item(rec, "small", "coef")["word"]
            end
            @test word_for((0.0, 0), (-0.0, 1)) == (false, "DIFFERENT")                               # 0 against EPS
            @test word_for((Inf, 0), (1e300, 0)) == (false, "DIFFERENT")
            @test word_for((Inf, 0), (1e300, 0); rtol=2.0, rtol_text="2") == (false, "DIFFERENT")     # no tolerance makes infinity a number
            @test word_for((Inf, 0), (-Inf, 0)) == (false, "DIFFERENT")
            @test word_for((Inf, 0), (Inf, 0)) == (true, "identical")
            @test word_for((NaN, 2), (NaN, 3)) == (false, "DIFFERENT")                                # NA against UNDEF
            @test word_for((NaN, 2), (5.0, 0); rtol=2.0, rtol_text="2") == (false, "DIFFERENT")
            @test word_for((NaN, 2), (NaN, 2)) == (true, "identical")
        end

        @testset "labels, record counts and kinds that the value comparison alone would let through" begin
            # two labels the other way round in uels.arrow
            right = right_copy()
            H.change_arrow!(c -> H.swap_first_two!(c[:uel]), joinpath(right, "small", "reduce_off", "prep", "uels.arrow"))
            ok, rec, _ = run_compare(left, right; models=["small"])
            @test !ok && item(rec, "small", "prep")["word"] == "DIFFERENT"
            @test occursin("labels (uels.arrow): 11 vs 11, first difference at position 1: \"REG2\" vs \"REG1\"", item(rec, "small", "prep")["examples"][1])

            # a stored zero on one side: GAMS and the library read it as absent, the record count says it
            right = right_copy()
            dump = joinpath(right, "small", "reduce_off", "input")
            H.change_arrow!(joinpath(dump, "NCAP_COST.arrow")) do c
                for (k, v) in ((:d1, "REG2"), (:d2, "2020"), (:d3, "ELC01"), (:d4, "EUR"), (:value, 0.0), (:value__sv, Int8(0)))
                    push!(c[k], v)
                end
            end
            H.change_manifest!(m -> only(s for s in m["symbols"] if s["name"] == "NCAP_COST")["records"] = 5, dump)
            ok, rec, _ = run_compare(left, right; models=["small"])
            @test !ok && item(rec, "small", "input")["word"] == "DIFFERENT"
            @test occursin("NCAP_COST: parameter, dimension 4, 4 records vs parameter, dimension 4, 5 records", item(rec, "small", "input")["examples"][1])

            # a symbol on one side only, and one of another kind (a variable is not compared by value in layer 1)
            right = right_copy()
            dump = joinpath(right, "small", "reduce_off", "init")
            H.change_manifest!(dump) do m
                filter!(s -> s["name"] != "TOP", m["symbols"])
                only(s for s in m["symbols"] if s["name"] == "VAR_ACT")["kind"] = "equation"
            end
            ok, rec, _ = run_compare(left, right; models=["small"])
            ex = item(rec, "small", "init")["examples"]
            @test !ok && any(==("TOP: only on the left"), ex) && any(startswith("VAR_ACT: variable positive, dimension 5, 1 records vs equation positive"), ex)

            # the type of an equation (eq against ge) and the domain of a variable: seen although their values are not compared
            right = right_copy()
            H.change_manifest!(joinpath(right, "small", "reduce_off", "ppm")) do m
                only(s for s in m["symbols"] if s["name"] == "EQE_COMBAL")["type"] = "ge"
                only(s for s in m["symbols"] if s["name"] == "VAR_ACT")["domain"][5] = "TS"
            end
            ok, rec, _ = run_compare(left, right; models=["small"])
            ex = item(rec, "small", "ppm")["examples"]
            @test !ok && item(rec, "small", "ppm")["word"] == "DIFFERENT"
            @test any(startswith("EQE_COMBAL: equation eq, dimension 4, 1 records vs equation ge, dimension 4, 1 records"), ex)
            @test any(endswith("(domain R,ALLYEAR,ALLYEAR,P,S vs R,ALLYEAR,ALLYEAR,P,TS)"), ex)

            # a bound of a variable in a checkpoint dump is not part of layer 1: the dump passes, and an
            # information line says that the numbers are not equal
            right = right_copy()
            H.change_arrow!(c -> c[:upper][1] = 77.0, joinpath(right, "small", "reduce_off", "presolve", "VAR_ACT.arrow"))
            ok, rec, text = run_compare(left, right; models=["small"])
            @test ok && item(rec, "small", "presolve")["word"] == "identical"
            @test occursin("info small/reduce_off: presolve: levels, marginals, bounds and scales of variables and equations (not part of layer 1): 1 values NOT exactly equal, 1 of them beyond 1e-9", text)
            @test occursin("[upper]", text)
            @test occursin("info small/reduce_off: coef: levels, marginals, bounds and scales of variables and equations (not part of layer 1): exactly equal, 2 symbols, 2 records", text)

            # the labels file gone on both sides: two dumps with "no labels" are not equal, they are unreadable
            right = right_copy(); l2 = right_copy()
            foreach(root -> rm(joinpath(root, "small", "reduce_off", "ppm", "uels.arrow")), (l2, right))
            ok, rec, _ = run_compare(l2, right; models=["small"])
            @test !ok && item(rec, "small", "ppm")["word"] == "ERROR"
            @test occursin("no labels file (uels.arrow) in " * joinpath(l2, "small", "reduce_off", "ppm"), only(item(rec, "small", "ppm")["examples"]))

            # the order of a one-dimensional set
            right = right_copy()
            H.change_arrow!(c -> reverse!(c[:d1]), joinpath(right, "small", "reduce_off", "prelv", "REG.arrow"))
            ok, rec, _ = run_compare(left, right; models=["small"])
            @test !ok && any(occursin("REG(REG2) order", l) for l in item(rec, "small", "prelv")["examples"])
        end

        @testset "the symbols left out are printed, and only where they are left out" begin
            right = right_copy()
            for (root, value) in ((left, 1.5), (right, 2.5)), model in ("small", "stoch"), dump in ("coef", "presolve")
                H.add_scalar!(joinpath(root, model, "reduce_off", dump), "DUR_MAX", value)
            end
            for (root, value) in ((left, 1.5), (right, 2.5))
                H.add_scalar!(joinpath(root, "small", "as_run", "ppm"), "TJL_SOLVEINFO", value)
            end
            ok, rec, text = run_compare(left, right; models=["small", "stoch"])
            @test !ok
            # the harness's own record: left out everywhere
            @test item(rec, "small", "ppm"; variant="as_run")["verdict"] == "PASS"
            @test item(rec, "small", "ppm"; variant="as_run")["skipped"] == ["TJL_SOLVEINFO: the harness's own record of the run, with run times"]
            @test occursin("       skipped TJL_SOLVEINFO", text)
            # DUR_MAX: left out in presolve/ of the stochastic run only
            @test item(rec, "stoch", "presolve")["verdict"] == "PASS"
            @test any(startswith("DUR_MAX"), item(rec, "stoch", "presolve")["skipped"])
            @test item(rec, "stoch", "coef")["verdict"] == "FAIL"
            @test item(rec, "small", "presolve")["verdict"] == "FAIL"
            @test item(rec, "small", "coef")["verdict"] == "FAIL"
            @test isempty(item(rec, "small", "presolve")["skipped"])
            for model in ("small", "stoch"), dump in ("coef", "presolve")      # put the left root back as it was
                dir = joinpath(left, model, "reduce_off", dump)
                rm(joinpath(dir, "DUR_MAX.arrow"))
                H.change_manifest!(m -> filter!(s -> s["name"] != "DUR_MAX", m["symbols"]), dir)
            end
            dir = joinpath(left, "small", "as_run", "ppm")
            rm(joinpath(dir, "TJL_SOLVEINFO.arrow"))
            H.change_manifest!(m -> filter!(s -> s["name"] != "TJL_SOLVEINFO", m["symbols"]), dir)
        end

        @testset "the run manifest" begin
            right = right_copy()
            # another platform of the same GAMS build is the same GAMS; host, paths and times are not compared
            H.change_manifest!(joinpath(right, "small", "reduce_off")) do m
                for run in values(m["runs"])
                    run["gams_version"] = "GAMS 54.6.1  20a39885 Oct 24, 2026          LEX-LEG x86 64bit/Linux - 12/14/26 21:02:26 Page 1"
                    run["wall_s"] = 9.0
                end
                m["host"]["platform"] = "Linux"
                m["times"]["path"] = "elsewhere"
                m["created_utc"] = "2026-12-14T21:02:25+00:00"
            end
            # another build, a failed run and another LP size are differences
            H.change_manifest!(joinpath(right, "small", "as_run")) do m
                m["runs"]["presolve"]["gams_version"] = "GAMS 54.6.1  0badc0de Nov 30, 2026          WEX-WEI x86 64bit/MS Windows - 11/28/26 19:15:52 Page 1"
                m["runs"]["solve_cplex"]["returncode"] = 3
                m["runs"]["solve_cplex"]["solveinfo"] = Dict{String,Any}()
                m["runs"]["convert"]["solveinfo"]["numnz"] = 4757.0
                delete!(m["dumps"], "prelv")
                m["dumps"]["prep"] = nothing               # the harness writes null for a dump it could not make
                push!(m["patch"]["removed_lp_options"], "option LP=CPLEX;")
            end
            ok, rec, text = run_compare(left, right; models=["small"])
            @test !ok
            @test item(rec, "small", "manifest")["verdict"] == "PASS"
            bad = item(rec, "small", "manifest"; variant="as_run")
            @test bad["verdict"] == "FAIL"
            @test sort(bad["examples"]) == ["dump prelv: symbols: 8 vs absent",
                                            "dump prep: symbols: 8 vs not made",
                                            "patch removed_lp_options: [option LP=CBC;] vs [option LP=CBC;, option LP=CPLEX;]",
                                            "run convert: nonzeros: 4756 vs 4757",
                                            "run presolve: GAMS: 54.6.1 build 20a39885 vs 54.6.1 build 0badc0de",
                                            "run solve_cplex: return code: 0 vs 3"]
            @test occursin("solve_cplex: no objective on the right (return code 0 vs 3)", text)
            @test all(==("PASS"), verdicts(rec, "layer1"))          # the dumps themselves are the same
            @test rec["totals"]["manifest"] == Dict("compared" => 2, "pass" => 1)
        end

        @testset "the matrix: values, bounds, and the order alone" begin
            mdir(root) = joinpath(root, "withmatrix", "reduce_off", "matrix")
            # one coefficient
            right = right_copy()
            H.change_arrow!(c -> c[:value][7] *= 1 + 1e-6, joinpath(mdir(right), "A.arrow"))
            ok, rec, _ = run_compare(left, right; models=["withmatrix"])
            @test !ok
            @test item(rec, "withmatrix", "matrix")["verdict"] == "FAIL"
            @test item(rec, "withmatrix", "matrix_dictmap")["verdict"] == "PASS"
            @test item(rec, "withmatrix", "LP by name")["verdict"] == "FAIL"
            @test occursin("coef_value=1", item(rec, "withmatrix", "LP by name")["compared"])
            @test any(startswith("coef_value: "), item(rec, "withmatrix", "LP by name")["examples"])

            # a level of x is not part of the LP (CONVERT solves nothing); an upper bound is
            right = right_copy()
            H.change_arrow!(c -> c[:level][3] += 1.0, joinpath(mdir(right), "x.arrow"))
            ok, rec, text3 = run_compare(left, right; models=["withmatrix"])
            @test ok && item(rec, "withmatrix", "matrix")["word"] == "identical"
            # ... but it is not passed over in silence: an information line says so
            @test occursin("info withmatrix/reduce_off: matrix: levels and marginals of the equation e and the variable x (not part of layer 2): 1 values NOT exactly equal, 1 of them beyond 1e-9", text3)
            H.change_arrow!(c -> c[:upper][3] = 12345.0, joinpath(mdir(right), "x.arrow"))
            ok, rec, _ = run_compare(left, right; models=["withmatrix"])
            @test !ok && item(rec, "withmatrix", "matrix")["verdict"] == "FAIL" && item(rec, "withmatrix", "LP by name")["verdict"] == "FAIL"
            @test any(occursin("[upper]", l) for l in item(rec, "withmatrix", "matrix")["examples"])

            # the same rows listed in another order: form (a) fails, form (b) says the LP is the same
            right = right_copy()
            H.change_arrow!(c -> H.swap_first_two!(c[:d1]), joinpath(mdir(right), "i.arrow"))
            ok, rec, _ = run_compare(left, right; models=["withmatrix"])
            @test !ok
            @test item(rec, "withmatrix", "matrix")["verdict"] == "FAIL"
            @test any(occursin(" order", l) for l in item(rec, "withmatrix", "matrix")["examples"])
            @test item(rec, "withmatrix", "LP by name")["verdict"] == "PASS"
        end

        @testset "a stepped run: step 1 counts, a later step is to look at" begin
            right = right_copy()
            H.change_arrow!(c -> c[:value][7] *= 1 + 1e-6, joinpath(right, "stepped", "reduce_off", "steps", "2", "matrix", "A.arrow"))
            ok, rec, text = run_compare(left, right; models=["stepped"])
            @test ok                                                       # not counted in the verdict
            @test item(rec, "stepped", "steps/2/matrix")["verdict"] == "LOOK"
            @test item(rec, "stepped", "steps/2/LP by name")["verdict"] == "LOOK"
            @test item(rec, "stepped", "steps/2/matrix_dictmap")["verdict"] == "PASS"
            @test rec["totals"]["later_steps"] == Dict("compared" => 3, "pass" => 1, "identical" => 1, "within" => 0, "look" => 2)
            @test occursin("== stepped/reduce_off steps/2/matrix: LOOK (DIFFERENT; built on the optimum of the step before, not counted in the verdict", text)
            @test occursin("step 2, solve_cplex: objective 200.0 vs 200.0, equal as recorded (4 decimals)", text)
            @test occursin("later steps of stepped runs 1 of 3 pass (1 identical, 0 within 1e-9), 2 to look at", text)
            @test item(rec, "stepped", "equ")["verdict"] == "PASS"

            H.change_arrow!(c -> c[:value][7] *= 1 + 1e-6, joinpath(right, "stepped", "reduce_off", "steps", "1", "matrix", "A.arrow"))
            ok, rec, _ = run_compare(left, right; models=["stepped"])
            @test !ok && item(rec, "stepped", "steps/1/matrix")["verdict"] == "FAIL"

            # a later step that is missing on one side is a failure, not something to look at
            right = right_copy()
            rm(joinpath(right, "stepped", "reduce_off", "steps", "2", "matrix"); recursive=true)
            ok, rec, _ = run_compare(left, right; models=["stepped"])
            @test !ok && item(rec, "stepped", "steps/2/matrix")["verdict"] == "FAIL"
            @test item(rec, "stepped", "steps/2/matrix")["examples"] == ["no dump (manifest.json) in " * joinpath(right, "stepped", "reduce_off", "steps", "2", "matrix")]
            @test isempty([i for i in rec["items"] if i["item"] == "steps/2/LP by name"])     # not compared, so no line

            # a later step within the tolerance passes, and the last line says that it is not identical
            right = right_copy()
            H.change_arrow!(c -> c[:value][7] *= 1 + 5e-10, joinpath(right, "stepped", "reduce_off", "steps", "2", "matrix", "A.arrow"))
            ok, rec, text = run_compare(left, right; models=["stepped"])
            @test ok && item(rec, "stepped", "steps/2/matrix")["word"] == "within 1e-9"
            @test occursin("later steps of stepped runs 3 of 3 pass (1 identical, 2 within 1e-9), 0 to look at", text)
        end

        @testset "missing on both sides: what the run manifests list must be there" begin
            # the same dump lost on both sides, with both run manifests still listing it
            both(f) = (right = right_copy(); l2 = right_copy(); foreach(f, (l2, right)); (l2, right))
            gone(root, parts...) = rm(joinpath(root, parts...); recursive=true)
            # a checkpoint dump
            l2, right = both(root -> gone(root, "small", "reduce_off", "coef"))
            ok, rec, text = run_compare(l2, right; models=["small"])
            @test !ok && rec["verdict"] == "FAIL"
            @test item(rec, "small", "coef")["verdict"] == "FAIL" && item(rec, "small", "coef")["word"] == "MISSING"
            @test item(rec, "small", "coef")["examples"] == ["no dump (manifest.json) in " * joinpath(root, "small", "reduce_off", "coef") for root in (l2, right)]
            @test rec["totals"]["layer1"] == Dict("compared" => 14, "pass" => 13, "identical" => 13, "within" => 0)
            # the matrix and its dictionary: two failures, and no line for the LP by name
            l2, right = both(root -> foreach(n -> gone(root, "withmatrix", "reduce_off", n), ("matrix", "matrix_dictmap")))
            ok, rec, text = run_compare(l2, right; models=["withmatrix"])
            @test !ok
            @test item(rec, "withmatrix", "matrix")["word"] == "MISSING" && item(rec, "withmatrix", "matrix_dictmap")["word"] == "MISSING"
            @test isempty([i for i in rec["items"] if i["item"] == "LP by name"])
            @test rec["totals"]["layer2"] == Dict("compared" => 2, "pass" => 0, "identical" => 0, "within" => 0)
            # the matrix of step 1, and equ, of a stepped run
            l2, right = both(root -> (gone(root, "stepped", "reduce_off", "steps", "1", "matrix"); gone(root, "stepped", "reduce_off", "equ")))
            ok, rec, text = run_compare(l2, right; models=["stepped"])
            @test !ok
            @test item(rec, "stepped", "steps/1/matrix")["word"] == "MISSING"
            @test item(rec, "stepped", "equ")["word"] == "MISSING"
            @test occursin("== stepped/reduce_off equ: FAIL (MISSING; nothing compared)", text)
            # a later step lost on both sides is a failure too, not something to look at
            l2, right = both(root -> gone(root, "stepped", "reduce_off", "steps", "2", "matrix_dictmap"))
            ok, rec, _ = run_compare(l2, right; models=["stepped"])
            @test !ok && item(rec, "stepped", "steps/2/matrix_dictmap")["verdict"] == "FAIL"

            # a dump that neither run manifest lists and neither side holds is not compared, and said so
            unlist(root, model, names...) = H.change_manifest!(m -> foreach(n -> delete!(m["dumps"], n), names), joinpath(root, model, "reduce_off"))
            l2, right = both(root -> (gone(root, "small", "reduce_off", "coef"); unlist(root, "small", "coef")))
            ok, rec, text = run_compare(l2, right; models=["small"])
            @test ok && occursin("small/reduce_off coef: in neither run manifest and on neither side, not compared", text)
            @test rec["totals"]["layer1"] == Dict("compared" => 13, "pass" => 13, "identical" => 13, "within" => 0)
            # listed on one side only (null on the other, as the harness writes it) and on neither disk: a failure
            l2, right = both(root -> gone(root, "small", "reduce_off", "coef"))
            H.change_manifest!(m -> m["dumps"]["coef"] = nothing, joinpath(right, "small", "reduce_off"))
            ok, rec, _ = run_compare(l2, right; models=["small"])
            @test !ok && item(rec, "small", "coef")["word"] == "MISSING"
            # no checkpoint dump at all, listed or on disk: nothing to show at layer 1 is not a pass
            l2, right = both(root -> foreach(n -> (gone(root, "withmatrix", "reduce_off", n); unlist(root, "withmatrix", n)), H.CHECKPOINTS))
            ok, rec, text = run_compare(l2, right; models=["withmatrix"])
            @test !ok && item(rec, "withmatrix", "layer 1")["word"] == "MISSING"
            @test all(==("PASS"), verdicts(rec, "layer2"))
        end

        @testset "missing on one side: fails and names the folder" begin
            # a dump
            right = right_copy()
            rm(joinpath(right, "small", "reduce_off", "ppm"); recursive=true)
            ok, rec, text = run_compare(left, right; models=["small"])
            @test !ok
            @test item(rec, "small", "ppm")["word"] == "MISSING"
            @test occursin("== small/reduce_off ppm: FAIL (MISSING; nothing compared)\n       no dump (manifest.json) in " * joinpath(right, "small", "reduce_off", "ppm"), text)
            @test rec["totals"]["layer1"]["compared"] == 14 && rec["totals"]["layer1"]["pass"] == 13
            # a file of a dump
            right = right_copy()
            rm(joinpath(right, "small", "reduce_off", "ppm", "NCAP_COST.arrow"))
            ok, rec, _ = run_compare(left, right; models=["small"])
            @test !ok && item(rec, "small", "ppm")["word"] == "ERROR"
            # a dump that lists no symbol on either side: nothing was compared, so it is not a pass
            right = right_copy()
            for root in (left, right)
                H.change_manifest!(m -> empty!(m["symbols"]), joinpath(root, "small", "as_run", "prep"))
            end
            ok, rec, _ = run_compare(left, right; models=["small"])
            @test !ok && item(rec, "small", "prep"; variant="as_run")["word"] == "ERROR"
            @test occursin("no set or parameter to compare", only(item(rec, "small", "prep"; variant="as_run")["examples"]))
            cp(joinpath(left, "small", "as_run", "ppm", "manifest.json"), joinpath(left, "small", "as_run", "prep", "manifest.json"); force=true)
            # a run manifest that cannot be read: a failure that names the folders, and the other variant is still compared
            right = right_copy()
            write(joinpath(right, "small", "reduce_off", "manifest.json"), "{ not JSON")
            ok, rec, text = run_compare(left, right; models=["small"])
            @test !ok && item(rec, "small", "reference")["word"] == "ERROR"
            @test occursin("while comparing " * joinpath(left, "small", "reduce_off") * " and " * joinpath(right, "small", "reduce_off"), text)
            @test rec["totals"]["layer1"]["compared"] == 7 && rec["totals"]["layer1"]["pass"] == 7
            # a variant, and a variant that is not complete (no manifest.json yet)
            right = right_copy()
            rm(joinpath(right, "small", "as_run"); recursive=true)
            rm(joinpath(right, "small", "reduce_off", "manifest.json"))
            ok, rec, text = run_compare(left, right; models=["small"])
            @test !ok
            @test rec["totals"]["variants_compared"] == 0 && rec["totals"]["missing"] == 2
            @test occursin("no folder " * joinpath(right, "small", "as_run"), text)
            @test occursin("no manifest.json in " * joinpath(right, "small", "reduce_off"), text)
            @test occursin("no dump was compared", text)
            # a model: named, or found on one side with no --model, it fails; with --common it is listed
            right = right_copy()
            rm(joinpath(right, "stoch"); recursive=true)
            ok, rec, text = run_compare(left, right; models=["small", "stoch"])
            @test !ok && occursin("== stoch: FAIL (MISSING; nothing compared)\n       no folder " * joinpath(right, "stoch"), text)
            ok, rec, _ = run_compare(left, right)
            @test !ok && rec["totals"]["missing"] == 1
            ok, rec, text = run_compare(left, right; common=true)
            @test ok && rec["not_compared_models"] == ["stoch"] && rec["totals"]["variants_compared"] == 4
            @test occursin("not compared, on the left only (1): stoch", text)
            # one folder as both sides, here through a link at model level: a failure, nothing compared
            right = right_copy()
            rm(joinpath(right, "stoch"); recursive=true)
            linked = try
                symlink(joinpath(left, "stoch"), joinpath(right, "stoch"))
                true
            catch
                false       # a system that does not let this user make links
            end
            if linked
                ok, rec, text = run_compare(left, right; models=["small", "stoch"])
                @test !ok && item(rec, "stoch", "reference")["word"] == "SAME FOLDER"
                @test occursin("left and right are one and the same folder: " * realpath(joinpath(left, "stoch", "reduce_off")), text)
                @test rec["totals"]["variants_compared"] == 2 && rec["totals"]["missing"] == 1
            end
            ok, rec, text = run_compare(left, left)
            @test !ok && rec["totals"]["variants_compared"] == 0 && occursin("no dump was compared", text)
            # nothing in common: nothing compared is not a pass
            empty = mkpath(joinpath(tmp, "empty"))
            ok, rec, text = run_compare(left, empty; common=true)
            @test !ok && occursin("compare_references: FAIL", text) && occursin("no dump was compared", text)
        end

        @testset "the command line: exit codes and the JSON record" begin
            right = right_copy()
            out = joinpath(tmp, "record.json")
            quiet(f) = redirect_stdout(() -> redirect_stderr(f, devnull), devnull)
            @test quiet(() -> CR.main([left, right, "--model", "small", "stoch", "--out", out])) == 0
            rec = JSON.parsefile(out)
            @test rec["verdict"] == "PASS" && rec["models"] == ["small", "stoch"] && rec["rtol"] == 1e-9
            @test length(rec["items"]) == 3 * 8                                        # 3 variants: manifest and 7 dumps
            H.change_arrow!(c -> c[:value][1] *= 2, joinpath(right, "small", "reduce_off", "coef", "NCAP_COST.arrow"))
            @test quiet(() -> CR.main([left, right, "--common", "--out", out])) == 1
            @test JSON.parsefile(out)["verdict"] == "FAIL"
            @test quiet(() -> CR.main([left, right, "--common", "--rtol", "2"])) == 0   # a tolerance from the command line
            # a root folder that does not exist: exit code 2 and a message that names it
            gone = joinpath(tmp, "no-such-root")
            err = joinpath(tmp, "stderr.txt")
            code = open(io -> redirect_stderr(() -> CR.main([left, gone]), io), err, "w")
            @test code == 2 && occursin("no such folder: " * gone, read(err, String))
            @test quiet(() -> CR.main([left])) == 2
            @test quiet(() -> CR.main([left, right, "--nonsense"])) == 2
            @test quiet(() -> CR.main([left, right, "--common", "--model", "small"])) == 2
            # --model with no name, a tolerance that is not a finite number, and the same root twice
            @test quiet(() -> CR.main([left, right, "--model"])) == 2
            @test quiet(() -> CR.main([left, right, "--model", "--out", out])) == 2
            @test quiet(() -> CR.main([left, right, "--common", "--rtol", "Inf"])) == 2
            @test quiet(() -> CR.main([left, right, "--common", "--rtol", "NaN"])) == 2
            code = open(io -> redirect_stderr(() -> CR.main([left, left]), io), err, "w")
            @test code == 2 && occursin("left and right are one and the same folder: " * realpath(left), read(err, String))
            # --out into a folder that does not exist: said before anything is compared
            code = open(io -> redirect_stderr(() -> CR.main([left, right, "--out", joinpath(tmp, "no-such-folder", "r.json")]), io), err, "w")
            @test code == 2 && occursin("no such folder for --out: " * joinpath(tmp, "no-such-folder"), read(err, String))
            # a model named twice is compared and counted once
            fresh = right_copy()
            @test quiet(() -> CR.main([left, fresh, "--model", "small", "small", "--out", out])) == 0
            @test JSON.parsefile(out)["totals"]["variants_compared"] == 2
        end
    end
end
