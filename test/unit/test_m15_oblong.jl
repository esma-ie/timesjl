# M1.5 change 21 (31 Dec 2026): %OBLONG% under OBJ MOD when the run file sets OBLONG itself.
# GAMS: initmty.mod L426-432, v4.9.8. L427 (`$IFI %OBJ%==MOD $SETGLOBAL OBLONG YES`) sets the global;
# a run file's own `$SET OBLONG NO` hides it in every file the run file includes (G62), so L429 does
# not hold and %CTST% stays empty (G111: seen on GAMS 54 with `$SET OBJ MOD` and `$SET OBLONG NO`).
#
# The switch logic on the synthetic tiny_dump (no model data is read), then the crafted case
# demo12_oblno (TIMES_Demo demo12, CC BY 4.0, with `$SET OBLONG NO` after `$SET OBJ MOD`) from its
# DD files to the generated model. This file compares nothing with GAMS. The case's GAMS reference
# exists (Linux crafted set, both variants) and the gate from its DD files passed layers 1 to 3 on
# both (31 Dec 2026).
#
# Three of the lines that now call `oblong_yes` cannot be turned red by a test, because the old
# rule (OBLONG YES, or OBJ MOD) and the new one differ only under OBJ MOD with the run's own OBLONG
# not YES: `varcost` (initmty.mod L431) and `linacc` (coef_alt.lin L43) also need OBJ ALT, and the
# test of coef_alt.lin L80 in `coef_alt!` is reached only with a non-empty %CTST% (L59 ends the
# include before it), which under OBJ MOD means OBLONG YES by both rules. They call `oblong_yes`
# so that one rule is written once. `ctst`, `objective_switches` and `ppmain_years!` do turn red.
using Test
import JuMP
using TIMES: TimesModel, ctst, oblong_yes, objective_switches, varcost, linacc, linflo, times_demo_dir, run_switches,
             ppmain_head!, ppmain_years!, gvalues, gput!, gput_scalar!, gparam
import TOML

let tiny(sw) = TimesModel(joinpath(@__DIR__, "..", "fixtures", "tiny_dump"); switches=sw)
    D(p...) = Dict{String,String}(p...)
    # OBJ MOD alone: L427 sets OBLONG, L429 sets %CTST% **0 (as before)
    @test oblong_yes(tiny(D("OBJ" => "MOD"))) && ctst(tiny(D("OBJ" => "MOD"))) == "**0"
    @test oblong_yes(tiny(D("OBJ" => "mod")))                                 # $IFI
    # OBJ MOD with the run's own OBLONG NO: OBLONG stays NO, %CTST% empty
    for v in ("NO", "No", "no", "0", "")
        m = tiny(D("OBJ" => "MOD", "OBLONG" => v))
        @test !oblong_yes(m)
        @test ctst(m) == ""
        @test objective_switches(m) == (obj="MOD", oblong=false, ctst="", varcost="", objvar_obj="MOD")
        @test varcost(m) == "" && !linacc(m) && !linflo(m)
    end
    # the run's own OBLONG YES, in any case (`$IFI`), with or without OBJ MOD
    for v in ("YES", "Yes", "yes"), o in ("MOD", "AUTO")
        @test oblong_yes(tiny(D("OBJ" => o, "OBLONG" => v))) && ctst(tiny(D("OBJ" => o, "OBLONG" => v))) == "**0"
    end
    # without OBJ MOD nothing changes: OBLONG is the run's, or not set
    @test !oblong_yes(tiny(D("OBJ" => "AUTO"))) && ctst(tiny(D("OBJ" => "AUTO"))) == ""
    @test !oblong_yes(tiny(D()))
    @test ctst(tiny(D("OBJ" => "ALT", "OBLONG" => "NO"))) == "**EPS"          # L428
    @test ctst(tiny(D("OBJ" => "ALT", "OBLONG" => "YES"))) == "**0"           # L429 after L428
    @test ctst(tiny(D("OBJ" => "LIN", "OBLONG" => "YES"))) == "**EPS"         # L430 last
    @test ctst(tiny(D("OBJ" => "LIN", "OBLONG" => "NO"))) == "**EPS"
    # the methods on a switch table give the same
    for d in (D("OBJ" => "MOD"), D("OBJ" => "MOD", "OBLONG" => "NO"), D("OBJ" => "ALT", "OBLONG" => "YES"), D("OBJ" => "LIN"), D())
        @test oblong_yes(d) == oblong_yes(tiny(d)) && ctst(d) == ctst(tiny(d))
    end
    alt = tiny(D("OBJ" => "ALT", "OBLONG" => "YES"))
    @test varcost(alt) == "LIN" && linacc(alt) && !linflo(alt)                # L431; coef_alt.lin L42-43
    @test varcost(tiny(D("OBJ" => "ALT", "OBLONG" => "NO"))) == "" && !linacc(tiny(D("OBJ" => "ALT", "OBLONG" => "NO")))
end

let demo = times_demo_dir(),
    crafted = joinpath(@__DIR__, "..", "..", "reference", "dd", "demo12_oblno", "demo12_oblno.run")
    base = replace(read(joinpath(demo, "demo12.run"), String), "\r" => "")
    # the crafted case is demo12.run with one line added, under a three-line header
    @test split(read(crafted, String), '\n')[4:end] ==
          split(replace(base, "\$   SET OBJ                   MOD\n" => "\$   SET OBJ                   MOD\n\$   SET OBLONG                NO\n"), '\n')
    sw = run_switches(crafted)
    @test sw["OBJ"] == "MOD" && sw["OBLONG"] == "NO"
    # the forms a run file may use, through `run_switches`: single quotes go (`$SET` keeps none), any case, and a
    # `$SET OBLONG ` with a space and no value is set and empty, which hides L427's global: OBLONG not YES, %CTST% empty
    mktempdir() do d
        sw_of(line) = (f = joinpath(d, "r.run"); write(f, "\$SET OBJ MOD\n" * line * "\n\$BATINCLUDE maindrv.mod mod\n"); run_switches(f))
        for (line, val, yes) in (("\$SET OBLONG 'NO'", "NO", false), ("\$SET OBLONG 'YES'", "YES", true), ("\$   SET OBLONG   'Yes'  ", "Yes", true),
                                 ("\$SET OBLONG 'no'", "no", false), ("\$SET OBLONG ", "", false))
            s = sw_of(line)
            @test s["OBJ"] == "MOD" && s["OBLONG"] == val
            @test oblong_yes(s) == yes && ctst(s) == (yes ? "**0" : "")
        end
    end
    r = run_model(crafted; dd=[demo], solve=false, verbose=false)
    @test r.ok && r.status == :generated
    @test ctst(r.model) == "" && !oblong_yes(r.model)
    @test JuMP.num_variables(r.model.model) > 0
end

# ppmain.mod L159 (`$IFI '%OBLONG%'==YES IF(... NE 1, ABORT "Inconsistent periods - cannot use OBLONG.")`) reads the same
# %OBLONG%. The state: the demo12 init checkpoint with a one-year gap after 2010 (E(2010) = 2011) and ALTOBJ 0, so that
# L150-155 do not rebuild the periods. (With ALTOBJ 1, as OBJ MOD leaves it without VALIDATE, the rebuilt periods are
# always contiguous and L159 cannot abort.) No GAMS run is behind this part: GAMS ABORTs, or makes no check.
let fixtures = joinpath(@__DIR__, "..", "fixtures")
    fx = only(filter(f -> f["prefix"] == "demo12_off", TOML.parsefile(joinpath(fixtures, "public_fixtures.toml"))["fixture"]))
    function gap(pairs...)
        sw = Dict{String,String}(k => string(v) for (k, v) in fx["switches"])
        delete!(sw, "OBLONG")
        foreach(((k, v),) -> sw[k] = v, pairs)
        tm = TimesModel(joinpath(fixtures, "demo12_off_init"); switches=sw)
        gput_scalar!(tm, "ALTOBJ", 0.0)
        E = gvalues(tm, "E", 1)
        E[("2010",)] = 2011.0
        gput!(tm, "E", E)
        ppmain_head!(tm)
        return tm
    end
    @test fx["switches"]["OBJ"] == "MOD"
    @test_throws "Inconsistent periods - cannot use OBLONG." ppmain_years!(gap())                       # OBJ MOD alone: L427, the abort
    @test_throws "Inconsistent periods - cannot use OBLONG." ppmain_years!(gap("OBLONG" => "YES"))
    @test_throws "Inconsistent periods - cannot use OBLONG." ppmain_years!(gap("OBJ" => "STD", "OBLONG" => "Yes"))
    for v in ("NO", "no")                                                                                # the run's own OBLONG NO: no check
        tm = ppmain_years!(gap("OBLONG" => v))
        @test gparam(tm, "E")[("2010",)] == 2011.0
    end
    @test gparam(ppmain_years!(gap("OBJ" => "STD")), "E")[("2010",)] == 2011.0                           # no OBLONG at all: no check
end
