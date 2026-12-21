# scripts/release_refusals.jl: the list of what TIMES.jl refuses, generated from src/ and
# scripts/m15_controls.toml for docs/release-notes.md.
#
# The forms the script reads are pinned on a small source tree written here, not on src/: a lane that
# translates a refused feature removes its refusal from src/, and that must not fail this test. On the
# real src/ only what holds whatever is refused: the script runs, each list is non-empty, sorted and
# without repeats, and nothing is left unread. Whether docs/release-notes.md holds the current section
# is checked by the release workflow (`--check`), not here, for the same reason.

isdefined(@__MODULE__, :ReleaseRefusals) || @eval module ReleaseRefusals
    include(joinpath($(@__DIR__), "..", "..", "scripts", "release_refusals.jl"))
end

# a small source tree with one of each form the script reads
function release_refusals_tree(dir)
    mkpath(joinpath(dir, "src", "model"))
    mkpath(joinpath(dir, "scripts"))
    write(joinpath(dir, "src", "model", "generate.jl"), raw"""
        function untranslated_families(tm)
            out = []
            note!(family, gams, why) = push!(out, (; family, gams, why))
            for sw in ("STAGES", "ETL")
                yes(sw) && note!("(variant $sw)", "mod_equa.mod", "switch $sw = YES")
            end
            for (sym, ext) in (("TEG", "ETL"),)
                has(sym) && note!("(extension $ext)", "equ_ext.$(lowercase(ext))", "$sym is declared")
            end
            for (fam, sym, kind) in (("EQ_DSC", "PRC_DSCNCAP", :p),)
                if kind === :decl
                    note!(fam, "x", "$sym is declared")
                elseif nonempty(sym)
                    note!(fam, "x", "$sym is not empty")
                end
            end
            foreach(x -> note!("(stepped run)", x[1], x[2]), stp_unported(tm))
            return out
        end
        """)
    write(joinpath(dir, "src", "model", "solve_stp.jl"), raw"""
        function stp_unported(tm)
            out = Tuple{String,String}[]
            a(tm) && push!(out, ("solve.stp L91", "UC_CLI in a stepped run"))
            return out
        end
        """)
    write(joinpath(dir, "src", "model", "other.jl"), raw"""
        function objective_unported(tm)
            yes("MACRO") && throw(UnportedError("MACRO objective (eqobj.tm)"))
        end
        function coef_unported(tm)
            out = String[]
            yes("VALIDATE") && push!(out, "coef.mod L23 (VALIDATE YES)")
            return out
        end
        function retire_unported(tm)
            r = sw(tm)
            r == "YES" && return String[]
            return ["prepret.dsc L16-18 (RETIRE $r: only YES is translated)"]
        end
        function ppm!(tm)
            u = String[]
            x(tm) && push!(u, "ppm.vda L76-83 (RP_FFSGG)")
            isempty(u) || throw(UnportedError(join(u, "; ")))
        end
        function delegate_unported(tm)
            out = String[]
            foreach(w -> push!(out, w), coef_unported(tm))
            return out
        end
        const G_REFUSED_INCLUDES = Set(["initmty.tm"])
        const OTHER_REFUSED = Set(["not read"])
        """)
    write(joinpath(dir, "scripts", "m15_controls.toml"), """
        [STAGES]
        class = "refused"
        note = "init_ext.vda L133"
        [ETL]
        class = "outside"
        note = "eqobjinv.mod L55, after M1.7"
        [BENCOST]
        class = "refused"
        note = "rpt_objc.rpt L90-126"
        pending = "no file in src/ names it yet"
        [MIXLP]
        class = "outside"
        note = "solve.mod L24"
        pending = "gap: not refused today"
        [OBJ]
        class = "translated"
        note = "initmty.mod L421"
        """)
    return dir
end

let R = ReleaseRefusals
    # the forms, on the small tree
    mktempdir() do d
        r = R.collect_refusals(release_refusals_tree(d))
        @test ("(variant ETL)", "mod_equa.mod", "switch ETL = YES") in r.families        # a loop unrolled
        @test ("(variant STAGES)", "mod_equa.mod", "switch STAGES = YES") in r.families
        @test ("(extension ETL)", "equ_ext.etl", "TEG is declared") in r.families      # a computed name
        @test ("EQ_DSC", "x", "PRC_DSCNCAP is not empty") in r.families                # the branch taken ...
        @test !any(x -> x[3] == "PRC_DSCNCAP is declared", r.families)                 # ... and not the other
        @test ("(stepped run)", "see `stp_unported(tm)`", "see `stp_unported(tm)`") in r.families
        @test r.stepped == [("solve.stp L91", "UC_CLI in a stepped run")]
        @test ("src/model/other.jl", "objective_unported", "MACRO objective (eqobj.tm)") in r.sites
        @test ("src/model/other.jl", "coef_unported", "coef.mod L23 (VALIDATE YES)") in r.sites
        @test ("src/model/other.jl", "retire_unported", "prepret.dsc L16-18 (RETIRE …: only YES is translated)") in r.sites
        @test ("src/model/other.jl", "ppm!", "ppm.vda L76-83 (RP_FFSGG)") in r.sites  # pushed outside a check
        @test ("src/model/other.jl", "`G_REFUSED_INCLUDES`", "files the DD reader does not include: INITMTY.TM") in r.sites
        @test !any(x -> occursin("OTHER_REFUSED", x[2]), r.sites)
        @test !any(x -> x[2] == "delegate_unported", r.sites)                           # passes on, adds nothing
        @test isempty(r.dynamic)
        @test isempty(R.unread_checks(r, d))
        @test r.error_calls == 2
        @test r.options == [("ETL", "outside", "eqobjinv.mod L55"), ("STAGES", "refused", "init_ext.vda L133")]
        @test r.options_open == [("BENCOST", "refused", "rpt_objc.rpt L90-126"), ("MIXLP", "outside", "solve.mod L24")]
        @test r.v497_lines == 0 && r.v497_files == 0

        # a check whose message the script cannot read is reported, not dropped
        write(joinpath(d, "src", "model", "more.jl"), raw"""
            function hidden_unported(tm)
                out = String[]
                push!(out, string("data: ", message_of(tm)))
                return out
            end
            """)
        r2 = R.collect_refusals(d)
        @test ("src/model/more.jl", "hidden_unported") in r2.dynamic
        @test ("src/model/more.jl", "hidden_unported") in R.unread_checks(r2, d)
    end

    # the real src/: whatever it refuses today
    r = R.collect_refusals()
    for key in (:families, :stepped, :sites, :options, :options_open)
        xs = getproperty(r, key)
        @test !isempty(xs)
        @test issorted(xs)
        @test allunique(xs)
    end
    @test all(x -> x[2] in ("refused", "outside"), vcat(r.options, r.options_open))
    @test isempty(R.unread_checks(r))            # every `*unported*` check is read
    @test isempty(r.dynamic)                     # every message is read
    # every `UnportedError(` of the code (comments and docstrings left out) is one the script walked
    ncalls = sum(R.srcfiles(R.REPO)) do rel
        t = replace(read(joinpath(R.REPO, rel), String), r"\"\"\"(?s:.)*?\"\"\"" => "")
        sum(l -> count("UnportedError(", replace(l, r"#.*$" => "")), split(t, '\n'))
    end
    @test r.error_calls == ncalls
    @test r.v497_files > 0 && r.v497_lines >= r.v497_files && r.v497_gams_lines <= r.v497_lines

    md = R.render_markdown(r)
    @test startswith(md, R.BEGIN_MARK) && endswith(md, R.END_MARK * "\n")
    rows = filter(l -> startswith(l, "| ") && !startswith(l, "| ---"), split(md, '\n'))
    @test length(rows) == 5 + length(r.families) + length(r.stepped) + length(r.sites) + length(r.options) + length(r.options_open)
    @test all(l -> count("|", replace(l, "\\|" => "")) in (3, 4), rows)   # 2 or 3 columns; a cell may hold \|

    # --write puts the section between the markers and --check then passes; the text around is kept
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
