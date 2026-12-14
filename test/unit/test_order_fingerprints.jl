# The order check (scripts/order_fingerprints.jl): one fingerprint of the generated LP per public
# fixture, so that a change of the ORDER of the rows and columns is seen (layer 2 matches by name
# and cannot see it). The whole check, every fixture against test/fixtures/order_fingerprints.json,
# runs in the CI job "order" on one Julia version. This file tests the script's own logic on one
# small fixture (demo12_red: TIMES_Demo demo12, CC BY 4.0), on every Julia version:
#
#   - what --write writes, and that --check of it passes;
#   - that a difference is found and named: a changed hash in the file, the same rows in another
#     order, one bit of a right-hand side, a fixture missing from the file or from the list;
#   - a fixture with rows removed after their creation (demo12_tsoff_disp) is fingerprinted as
#     it is, and a row deleted from the model but left in the equation store stops the check;
#   - what the command refuses: no fixture selected, a partial file in the place of the committed
#     one; and that an interrupt (Ctrl-C) stops the run instead of counting as one failed fixture;
#   - the committed file, once it exists, lists exactly the public fixtures with their counts.

isdefined(@__MODULE__, :P2Identity) || @eval module P2Identity
    include(joinpath($(@__DIR__), "..", "..", "scripts", "p2_identity.jl"))
end
isdefined(P2Identity, :order_main) ||
    Base.include(P2Identity, joinpath(@__DIR__, "..", "..", "scripts", "order_fingerprints.jl"))
import JSON, TOML, JuMP

"Run `order_check` and return the fixtures that differ and what it printed."
function order_check_text(file, new; kw...)
    io = IOBuffer()
    bad = P2Identity.order_check(file, new; io, kw...)
    return bad, String(take!(io))
end

@testset "write, then check: demo12_red" begin
    mktempdir() do dir
        path = joinpath(dir, "order.json")
        io = IOBuffer()
        @test P2Identity.order_main(["--write", path, "--only", "demo12_red"]; io) == 0
        file = JSON.parsefile(path)
        @test file["format"] == P2Identity.ORDER_FORMAT
        @test file["format_version"] == P2Identity.ORDER_FORMAT_VERSION
        @test file["julia"] == string(VERSION)
        @test file["packages"]["JuMP"] == string(pkgversion(JuMP))
        @test haskey(file, "partial")                          # written with --only: marked as not complete
        @test collect(keys(file["fixtures"])) == ["demo12_red"]
        fp = file["fixtures"]["demo12_red"]
        @test (fp["rows"], fp["columns"], fp["nonzeros"]) == (3233, 4485, 18375)     # public_fixtures.toml
        @test sort!(collect(keys(fp["parts"]))) == sort!(collect(P2Identity.P2_LP_PARTS))
        @test all(h -> occursin(r"^[0-9a-f]{64}$", h), values(fp["parts"]))
        @test occursin(r"^[0-9a-f]{64}$", fp["lp"])
        @test count(==('\n'), read(path, String)) < 20         # compact: one line per fixture
        @test readdir(dir) == ["order.json"]                   # the temporary file was renamed, none is left

        # the same generation again: identical, exit code 0
        io = IOBuffer()
        @test P2Identity.order_main(["--check", path, "--only", "demo12_red"]; io) == 0
        @test occursin("all 1 fixtures IDENTICAL", String(take!(io)))

        # one hash of the file changed: exit code 1, the fixture and the part named
        changed = deepcopy(file)
        changed["fixtures"]["demo12_red"]["parts"]["row_order"] = "0"^64
        path2 = joinpath(dir, "changed.json")
        write(path2, JSON.json(changed))
        io = IOBuffer()
        @test P2Identity.order_main(["--check", path2, "--only", "demo12_red"]; io) == 1
        text = String(take!(io))
        @test occursin("demo12_red: DIFFERENT in row_order", text)
        @test occursin("order: the order of the rows differs", text)
        @test occursin("1 DIFFERENT", text)

        # the command refuses what it does not understand
        @test_throws ErrorException P2Identity.order_main(["--write", path, "--check", path]; io)
        @test_throws ErrorException P2Identity.order_main(["--check", path, "--only", "no_such_fixture"]; io)
        @test_throws ErrorException P2Identity.order_main(["--check", path, "demo12_red"]; io)
        # --only that names no fixture: an error, not "all 0 fixtures IDENTICAL"
        @test_throws "no fixture to generate" P2Identity.order_main(["--check", path, "--only", ""]; io)
        @test_throws "no fixture to generate" P2Identity.order_main(["--write", path, "--only", " , "]; io)
        # a part of the fixtures is never written in the place of the committed file (refused before
        # anything is generated; the file, if there is one, is left as it was)
        committed = P2Identity.ORDER_COMMITTED
        @test committed == joinpath(FIXTURES, "order_fingerprints.json")
        before = isfile(committed) ? read(committed) : nothing
        @test_throws "committed file" P2Identity.order_main(["--write", committed, "--only", "demo12_red"]; io)
        @test_throws "committed file" P2Identity.order_main(["--write", joinpath(dirname(committed), "..", "fixtures", basename(committed)), "--only", "demo12_red"]; io)
        @test (isfile(committed) ? read(committed) : nothing) == before
        @test !P2Identity.order_same_file(path, committed)
        # a file of another kind (the fingerprint of scripts/p2_identity.jl)
        @test_throws ErrorException P2Identity.order_main(["--check", joinpath(FIXTURES, "demo12_off_identity.json")]; io)
    end
end

@testset "a difference is found and named" begin
    base = P2Identity.order_fingerprint("demo12_red")
    file = Dict{String,Any}("fixtures" => Dict{String,Any}("demo12_red" => base))
    @test P2Identity.order_compare(base, P2Identity.order_fingerprint("demo12_red")) == (String[], String[])
    @test order_check_text(file, Dict("demo12_red" => base)) == (String[], "")

    content = ["rows", "columns", "coefficients", "row_bounds", "column_bounds", "objective"]

    # what rule F is about: the same LP, two equation families generated the other way round
    # (as when two calls in src/model/generate.jl change places). Only the order differs.
    swapped = P2Identity.order_fingerprint("demo12_red"; generate=tm -> begin
        P2Identity.generate!(tm)
        o = tm.eqs.order
        o[1], o[2] = o[2], o[1]
    end)
    parts, lines = P2Identity.order_compare(base, swapped)
    @test "row_order" in parts && "lp" in parts
    @test isempty(intersect(parts, content)) && !("column_order" in parts)
    @test all(l -> startswith(l, "order:"), lines)
    bad, text = order_check_text(file, Dict("demo12_red" => swapped))
    @test bad == ["demo12_red"]
    @test occursin("demo12_red: DIFFERENT in row_order", text)

    # two rows of one family the other way round
    swapped = P2Identity.order_fingerprint("demo12_red"; generate=tm -> begin
        P2Identity.generate!(tm)
        k = tm.eqs.families[tm.eqs.order[1]].keys
        k[1], k[2] = k[2], k[1]
    end)
    parts, lines = P2Identity.order_compare(base, swapped)
    @test "row_order" in parts && isempty(intersect(parts, content))

    # one right-hand side, 0.0 to -0.0: the content, not the order
    bit = P2Identity.order_fingerprint("demo12_red"; generate=tm -> begin
        P2Identity.generate!(tm)
        fam = tm.eqs.families["EQ_ACTFLO"]
        row = fam.refs[fam.keys[1]]
        JuMP.normalized_rhs(row) == 0.0 || error("the test expects a zero right-hand side")
        JuMP.set_normalized_rhs(row, -0.0)
    end)
    parts, lines = P2Identity.order_compare(base, bit)
    @test parts == ["row_bounds", "lp"]
    @test startswith(lines[1], "bounds:")

    # a count that does not go with the hashes (a file edited by hand): named "row count", since
    # "rows" is the name of a hash
    parts, lines = P2Identity.order_compare(merge(base, Dict("rows" => base["rows"] + 1)), base)
    @test parts == ["row count"] && any(l -> startswith(l, "row count:"), lines)
    edited = deepcopy(base)
    edited["parts"]["rows"] = "0"^64
    edited["rows"] += 1
    edited["nonzeros"] += 1
    parts, lines = P2Identity.order_compare(edited, base)
    @test parts == ["rows", "row count", "term count"]

    # a new fixture has no fingerprint in the file yet
    bad, text = order_check_text(Dict("fixtures" => Dict()), Dict("demo12_red" => base))
    @test bad == ["demo12_red"] && occursin("no fingerprint in the file", text)
    # a fixture that could not be generated
    bad, text = order_check_text(file, Dict("demo12_red" => "it failed"))
    @test bad == ["demo12_red"] && occursin("could not be generated: it failed", text)
    # an entry of the file that is no longer a public fixture: reported when every fixture is checked,
    # not when only some are (--only)
    stale = Dict{String,Any}("fixtures" => Dict{String,Any}("demo12_red" => base, "demo12_gone" => base))
    bad, text = order_check_text(stale, Dict("demo12_red" => base); names=["demo12_red"], listed=["demo12_red"])
    @test bad == ["demo12_gone"] && occursin("no longer in public_fixtures.toml", text)
    @test order_check_text(stale, Dict("demo12_red" => base); names=["demo12_red"], listed=["demo12_red", "demo12_off"]) == (String[], "")
end

@testset "rows removed after their creation: demo12_tsoff_disp" begin
    # holdfixed! (src/ext/vda/dynslite.jl) removes 14 rows of EQ_ACTRMPC from the JuMP model, and
    # since #221 d4 from the equation store with them (deleteeqs!; test_holdfixed_store.jl): the
    # fixture is fingerprinted like any other, with nothing taken out of the store by this script
    io = IOBuffer()
    fp = P2Identity.order_generate(["demo12_tsoff_disp"]; io)["demo12_tsoff_disp"]
    @test (fp["rows"], fp["columns"], fp["nonzeros"]) == (3239, 4416, 17811)         # public_fixtures.toml
    @test !haskey(fp, "removed_rows") && !occursin("removed", String(take!(io)))
    # the fingerprint is the committed one, written when the script still cleaned its copy of the
    # store: the LP is the same (on the Julia and package versions that wrote the file)
    file = JSON.parsefile(joinpath(FIXTURES, "order_fingerprints.json"))
    if file["julia"] == string(VERSION) && file["packages"] == P2Identity.order_packages()
        @test P2Identity.order_compare(file["fixtures"]["demo12_tsoff_disp"], fp) == (String[], String[])
    end

    # the guard that replaced the workaround: a row deleted from the model and left in the store is
    # an error that names the row, and the check counts the fixture as failed (exit code 1)
    leaky = tm -> begin
        P2Identity.generate!(tm)
        f = tm.eqs.families["EQ_ACTFLO"]
        JuMP.delete(tm.model, f.refs[f.keys[1]])
    end
    @test_throws "lists 1 rows that are not in the JuMP model (EQ_ACTFLO(" P2Identity.order_fingerprint("demo12_red"; generate=leaky)
    io = IOBuffer()
    fps = P2Identity.order_generate(["demo12_red"]; io, fingerprint=(p; kw...) -> P2Identity.order_fingerprint(p; generate=leaky, kw...))
    @test fps["demo12_red"] isa AbstractString && occursin("demo12_red: FAILED: the equation store lists 1 rows", String(take!(io)))
    bad, text = order_check_text(Dict{String,Any}("fixtures" => Dict{String,Any}("demo12_red" => fp)), fps)
    @test bad == ["demo12_red"] && occursin("could not be generated", text)
end

@testset "one fixture that fails, and an interrupt" begin
    io = IOBuffer()
    # a fixture that cannot be generated is recorded with its message, and the run goes on
    fps = P2Identity.order_generate(["a", "b"]; io, fingerprint=(p; kw...) -> p == "a" ? error("it failed") :
                                    Dict{String,Any}("rows" => 1, "columns" => 1, "nonzeros" => 1, "lp" => "0"^64))
    @test fps["a"] == "it failed" && fps["b"]["rows"] == 1
    text = String(take!(io))
    @test occursin("a: FAILED: it failed", text) && !occursin("removed", text)
    # Ctrl-C stops the run; it is not one fixture that failed
    @test_throws InterruptException P2Identity.order_generate(["a", "b"]; io, fingerprint=(p; kw...) -> throw(InterruptException()))
end

@testset "the committed file: every public fixture, with its counts" begin
    path = joinpath(FIXTURES, "order_fingerprints.json")
    listed = TOML.parsefile(joinpath(FIXTURES, "public_fixtures.toml"))["fixture"]
    @test P2Identity.order_fixtures() == [fx["prefix"] for fx in listed]
    if !isfile(path)
        # the file is written by the managing session with the script's --write, not by this test
        @test_skip isfile(path)
    else
        file = JSON.parsefile(path)
        @test file["format"] == P2Identity.ORDER_FORMAT
        @test file["format_version"] == P2Identity.ORDER_FORMAT_VERSION
        # the CI job "order" installs these three versions: plain numbers such as 1.13.2
        plain = r"^\d+\.\d+\.\d+$"
        @test occursin(plain, file["julia"])
        @test occursin(plain, file["packages"]["JuMP"]) && occursin(plain, file["packages"]["MathOptInterface"])
        @test !haskey(file, "partial")
        @test sort!(collect(keys(file["fixtures"]))) == sort!([fx["prefix"] for fx in listed])
        for fx in listed
            fp = get(file["fixtures"], fx["prefix"], nothing)
            fp === nothing && continue
            @test (fx["prefix"], fp["rows"], fp["columns"], fp["nonzeros"]) == (fx["prefix"], fx["rows"], fx["cols"], fx["nonzeros"])
        end
        # demo12_off has a second fingerprint, that of scripts/p2_identity.jl: the two files agree
        # when the same Julia version wrote them
        ref = JSON.parsefile(joinpath(FIXTURES, "demo12_off_identity.json"))
        if ref["julia"] == file["julia"] && haskey(file["fixtures"], "demo12_off")
            @test file["fixtures"]["demo12_off"]["lp"] == ref["lp"]
            @test file["fixtures"]["demo12_off"]["parts"] == ref["parts"]
        end
    end
end
