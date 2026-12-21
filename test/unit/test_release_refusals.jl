# scripts/release_refusals.jl: the list of what TIMES.jl refuses, generated from src/ and
# scripts/m15_controls.toml for docs/release-notes.md. Checked here: the script runs, each list is
# non-empty, sorted and without repeats, known refusals are found, every check named `*unported*`
# has its messages read, and the Markdown section is well formed. Whether the notes hold the current
# section is checked by the release workflow (`--check`), not here: a change to a refusal elsewhere
# would otherwise fail this test on a file its author does not own.

isdefined(@__MODULE__, :ReleaseRefusals) || @eval module ReleaseRefusals
    include(joinpath($(@__DIR__), "..", "..", "scripts", "release_refusals.jl"))
end

let R = ReleaseRefusals, r = R.collect_refusals()
    for key in (:families, :stepped, :sites, :options, :options_open)
        xs = getproperty(r, key)
        @test !isempty(xs)
        @test issorted(xs)
        @test allunique(xs)
    end
    # known refusals, one from each source the script reads
    @test any(x -> x[1] == "(variant STAGES)" && x[3] == "switch STAGES = YES", r.families)   # a loop unrolled
    @test any(x -> x[1] == "(extension ETL)" && x[2] == "equ_ext.etl", r.families)            # a computed name
    @test any(x -> x[1] == "EQ_DSCNCAP/EQ_DSCONE" && x[3] == "PRC_DSCNCAP is not empty", r.families)
    @test !any(x -> x[1] == "EQ_DSCNCAP/EQ_DSCONE" && x[3] == "PRC_DSCNCAP is declared", r.families)  # the branch not taken
    @test any(x -> x[1] == "solve.stp L91", r.stepped)
    @test any(x -> x[2] == "objective_unported" && occursin("MACRO", x[3]), r.sites)          # UnportedError("...")
    @test any(x -> x[2] == "coef_cpt_unported" && occursin("VALIDATE", x[3]), r.sites)        # push!(out, "...")
    @test any(x -> x[2] == "prepret_unported" && occursin("RETIRE …", x[3]), r.sites)         # return ["..."]
    @test any(x -> x[2] == "`G_REFUSED_INCLUDES`", r.sites)
    @test any(x -> x[1] == "STAGES" && x[2] == "refused", r.options)
    @test any(x -> x[1] == "BENCOST", r.options_open)            # not refused by the code yet
    @test !any(x -> x[1] == "BENCOST", r.options)
    @test all(x -> x[2] in ("refused", "outside"), vcat(r.options, r.options_open))
    @test isempty(R.unread_checks(r))                            # no `*unported*` check left unread
    @test isempty(r.dynamic)                                     # no refusal whose message is all data
    @test r.v497_files > 0 && r.v497_lines >= r.v497_files && r.v497_gams_lines <= r.v497_lines

    md = R.render_markdown(r)
    @test startswith(md, R.BEGIN_MARK) && endswith(md, R.END_MARK * "\n")
    rows = filter(l -> startswith(l, "| ") && !startswith(l, "| ---"), split(md, '\n'))
    @test length(rows) == 5 + length(r.families) + length(r.stepped) + length(r.sites) + length(r.options) + length(r.options_open)
    # a cell may hold an escaped \| but every row has the columns of its table
    @test all(l -> count("|", replace(l, "\\|" => "")) in (3, 4), rows)

    # --write puts the section between the markers and --check then passes; text around is kept
    mktempdir() do d
        path = joinpath(d, "notes.md")
        write(path, "before\n\n" * R.BEGIN_MARK * "\nold\n" * R.END_MARK * "\n\nafter\n")
        @test R.main(["--check", path]) == 1
        @test R.main(["--write", path]) == 0
        @test R.main(["--check", path]) == 0
        t = read(path, String)
        @test startswith(t, "before\n\n" * R.BEGIN_MARK) && endswith(t, R.END_MARK * "\n\nafter\n")
        write(path, "no markers\n")
        @test R.main(["--check", path]) == 1
    end
end
