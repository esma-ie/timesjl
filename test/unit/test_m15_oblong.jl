# M1.5 change 21 (31 Dec 2026): %OBLONG% under OBJ MOD when the run file sets OBLONG itself.
# GAMS: initmty.mod L426-432, v4.9.8. L427 (`$IFI %OBJ%==MOD $SETGLOBAL OBLONG YES`) sets the global;
# a run file's own `$SET OBLONG NO` hides it in every file the run file includes (G62), so L429 does
# not hold and %CTST% stays empty (G111: seen on GAMS 54 with `$SET OBJ MOD` and `$SET OBLONG NO`).
#
# The switch logic on the synthetic tiny_dump (no model data is read), then the crafted case
# demo12_oblno (TIMES_Demo demo12, CC BY 4.0, with `$SET OBLONG NO` after `$SET OBJ MOD`) from its
# DD files to the generated model. No GAMS run is behind the second part.
using Test
import JuMP
using TIMES: TimesModel, ctst, oblong_yes, objective_switches, varcost, linacc, linflo, times_demo_dir, run_switches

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
    r = run_model(crafted; dd=[demo], solve=false, verbose=false)
    @test r.ok && r.status == :generated
    @test ctst(r.model) == "" && !oblong_yes(r.model)
    @test JuMP.num_variables(r.model.model) > 0
end
