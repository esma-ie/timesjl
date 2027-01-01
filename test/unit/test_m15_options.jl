# M1.5 change 17 (1 Jan 2027): run options of TIMES v4.9.8 that no reference set before, where TIMES.jl read
# them otherwise than GAMS, and the two whose place in the run file decides what they do. The crafted cases
# demo12_optstd, _optscal, _optprep, _optsow and _optpath carry the options through the GAMS comparison
# (reference/dd); this file holds what can be shown without one. The expected texts and values of 1 and 3
# were seen in GAMS 54.6.1 (small programs without TIMES data, 1 Jan 2027), but where a line says "by reading".
#
# GAMS: initsys.mod L17-19 (RUNTIMES), L36-41, L107-108 (EOTIME, MAXSOW); pp_qaput.mod L10; pp_qafs.mod L59, L76,
# L100 (SHARELAX); initmty.mod L415-416 (GDXPATH), v4.9.8.
using Test, TOML
using TIMES: TimesModel, compile_run, run_switches, times_demo_dir, gvalues, pp_qafs!, qa_title, qcenter, labelpos

const C17_DEMO = times_demo_dir()
const C17_FIXTURES = joinpath(@__DIR__, "..", "fixtures")
"demo12.run with `lines` before its first line, in a new folder."
function c17_run(lines="")
    f = joinpath(mktempdir(), "demo12.run")
    write(f, lines * "\n" * replace(read(joinpath(C17_DEMO, "demo12.run"), String), "\r\n" => "\n"))
    return f
end
c17_compile(f) = compile_run(f; dirs=[dirname(f), C17_DEMO], full=false, globals=Dict("RUN_NAME" => "demo12"))

@testset "1. RUNTIMES: the title of the QA log (initsys.mod L17-19, pp_qaput.mod L10)" begin
    fx = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(C17_FIXTURES, "public_fixtures.toml"))["fixture"]))
    title(kv...) = qa_title(TimesModel(joinpath(C17_FIXTURES, "demo12_off_prelv"); switches=Dict{String,String}(kv...)))
    @test title() == "TIMES -- VERSION 4.9.8"
    @test title("RUNTIMES" => "4.9.8") == "TIMES -- VERSION 4.9.8 -- Restart (v4.9.8)"
    @test title("RUNTIMES" => "") == "TIMES -- VERSION 4.9.8 -- Restart (v)"            # L19 asks only whether it is set
    # by reading (L18): a GAMS of licence level 2
    @test title("RUNTIMES" => "4.9.8", "SYSTEM.LICENSELEVEL" => "2") == "TIMES -- VERSION 4.9.8 -- Runtime (v4.9.8)"
    @test title("SYSTEM.LICENSELEVEL" => "2") == "TIMES -- VERSION 4.9.8"
    # `:<>43`: a text that is too long loses its end
    @test qcenter(title("RUNTIMES" => "4.9.8"), 43) == "TIMES -- VERSION 4.9.8 -- Restart (v4.9.8) "
    @test qcenter(title("RUNTIMES" => "4.9.8b"), 43) == "TIMES -- VERSION 4.9.8 -- Restart (v4.9.8b)"
    @test qcenter(title("RUNTIMES" => "12345678901234"), 43) == "TIMES -- VERSION 4.9.8 -- Restart (v1234567"
    # the table of the run's controls keeps a RUNTIMES set to nothing
    @test run_switches(c17_run("\$SET RUNTIMES"); dirs=[C17_DEMO])["RUNTIMES"] == ""
    @test !haskey(run_switches(c17_run(); dirs=[C17_DEMO]), "RUNTIMES")
end

@testset "2. SHARELAX: only NO, in capitals, turns the relaxation off (pp_qafs.mod L59, L76, L100)" begin
    # REG1's FTE-ELCOIL in 2015, all shares fixed, sum 1.5 (the state of ppmain_dflt_case.jl)
    function left(value)
        tm = TimesModel(joinpath(C17_FIXTURES, "demo12_off_prelv"); switches=Dict{String,String}())
        value === nothing || (tm.switches["SHARELAX"] = value)
        v = gvalues(tm, "FLO_SHAR", 7)
        filter!(e -> !(e[1][1] == "REG1" && e[1][2] == "2015" && e[1][3] == "FTE-ELCOIL"), v)
        for (c, x) in (("LPG", 0.8), ("HFO", 0.7), ("DSL", 0.0), ("OPP", 0.0))
            v[("REG1", "2015", "FTE-ELCOIL", c, "FTE-ELCOIL_NRGI", "ANNUAL", "FX")] = x
        end
        TIMES.gput!(tm, "FLO_SHAR", v)
        pp_qafs!(tm)
        return count(k -> k[1] == "REG1" && k[2] == "2015" && k[3] == "FTE-ELCOIL", keys(gvalues(tm, "FLO_SHAR", 7)))
    end
    @test left("NO") == 4
    @test left(nothing) == left("YES") == 3
    @test left("no") == left("No") == 3
end

@testset "3. MAXSOW and EOTIME: the label order and ALLSOW (initsys.mod L36-41, L107-108)" begin
    members(g, n) = [first(k) for k in keys(g.syms[n].members)]
    pos(g, l) = labelpos(g.labels, l)
    plain = c17_compile(c17_run())
    set = c17_compile(c17_run("\$SET MAXSOW 5\n\$SET EOTIME 2100"))
    glob = c17_compile(c17_run("\$SETGLOBAL MAXSOW 5"))
    # a $SET is seen at L38 and hides the global 96 of L107; a $SETGLOBAL is seen at L38 alone
    @test length(members(plain, "ALLSOW")) == 96 && length(members(set, "ALLSOW")) == 5 && length(members(glob, "ALLSOW")) == 96
    # L38: BOH and the years from 1 come first after the timeslices; without MAXSOW, BOH and the years from BOTIME
    for (g, n) in ((set, 2100), (glob, 2200))
        b = pos(g, "BOH")
        @test [pos(g, string(i)) - b for i in (1, 1500, 1960, n)] == [1, 1500, 1960, n]
    end
    b = pos(plain, "BOH")
    @test pos(plain, "1960") == b + 1 && pos(plain, "1") > pos(plain, "2200")
    @test pos(set, "2101") == 0 && length(members(set, "ALLYEAR")) == 142 && length(members(glob, "ALLYEAR")) == 242
end

@testset "4. GDXPATH: a folder gamssave changes nothing on Linux (initmty.mod L415-416)" begin
    f = c17_run()
    mkdir(joinpath(dirname(f), "gamssave"))
    @test c17_compile(f).globals["GDXPATH"] == ""
    # a $SET of the run hides the global that L415 empties (G62)
    @test run_switches(c17_run("\$SET GDXPATH opt_"); dirs=[C17_DEMO])["GDXPATH"] == "opt_"
end
