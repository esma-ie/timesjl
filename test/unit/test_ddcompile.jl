# M1.4 changes 2-4: GAMS's compile phase (src/dd/compile.jl) on small synthetic run files. The TIMES
# source is not in CI; scripts/m14_probe.jl checks the real run files against the input dumps on
# James's machine.
using Test
using TIMES: GamsCompile, gams_compile!, gsym, grecords, gdx_uels, gdx_symbols, DDSyntaxError, UnportedError

function compile_files(files::Dict{String,String}; run="m.run", kw...)
    dir = mktempdir()
    for (n, t) in files
        write(joinpath(dir, n), t)
    end
    g = GamsCompile(; dirs=[dir], kw...)
    gams_compile!(g, joinpath(dir, run))
end

const MAIN = "\$BATINCLUDE maindrv.mod mod\n"

@testset "switches, \$IF and \$BATINCLUDE arguments" begin
    g = compile_files(Dict(
        "m.run" => "\$SET A yes\n\$SETGLOBAL B 'quoted value' SETGLOBAL C two\n\$BATINCLUDE sub.mod x1 'two words'\n" * MAIN,
        "sub.mod" => "\$IFI %A%==YES SET S1 / a1 /;\n\$IF %A%==YES SET S2 / b1 /;\n\$IF NOT SET ZZ \$SETLOCAL Q %1\nSET S3 / %Q% /;\n\$IF '%2'=='two words' SET S4 / ok /;\n\$IF DECLARED S1 SET S5 / d /;\n\$IF DEFINED NOPE SET S6 / e /;\n"))
    @test gsym(g, "S1") !== nothing && gsym(g, "S2") === nothing
    @test g.globals["B"] == "quoted value" && g.globals["C"] == "two"
    @test first(grecords(g, gsym(g, "S3"))) == [["x1"]]
    @test gsym(g, "S4") !== nothing && gsym(g, "S5") !== nothing && gsym(g, "S6") === nothing
end

@testset "declarations: \$ONMULTI, first non-blank text, aliases, scalars" begin
    # TIMES's own files (.mod) are read in source mode, with ALIAS and SCALAR; the run file in DD mode
    g = compile_files(Dict("m.run" => "\$ONMULTI\nSET T / x /\n\$BATINCLUDE d.mod\n" * MAIN,
        "d.mod" => "SET T 'Universe of T' / y /;\nSET T ' ' / z 'zz' /;\nSET T / z 'new' /;\nALIAS(T,TT,T2);\nSCALAR K 'k' / 3 /, Z0;\nPARAMETER P(T) 'p' / x 1, y 0 /;\n"))
    t = gsym(g, "T")
    @test t.text == "Universe of T"
    @test grecords(g, t) == ([["x"], ["y"], ["z"]], ["", "", "new"])
    @test gsym(g, "TT") === t && g.syms["T2"].kind === :alias
    @test last(grecords(g, gsym(g, "K"))) == [(3.0, :none)]
    @test last(grecords(g, gsym(g, "Z0"))) == [(0.0, :none)]       # a scalar always has its record
    @test first(grecords(g, gsym(g, "P"))) == [["x"]]               # a zero is not stored without $ONEPS
    @test_throws DDSyntaxError compile_files(Dict("m.run" => "SET A / a /;\nSET A / b /;\n" * MAIN))   # no $ONMULTI
end

@testset "data: \$ONEPS, domain checks under \$ONWARNING, \$KILL, labels" begin
    g = compile_files(Dict("m.run" => "\$SET DATAGDX YES\n\$ONMULTI\n\$ONEPS\n\$ONWARNING\nSET R / r1, R2 /;\nSET C / c1 /;\nPARAMETER P(R,C) / r1.c1 0, r2.c1 5, r9.c1 1 /;\nSET Q(R) / r2 /;\nPARAMETER K(R) / r1 2 /;\n\$KILL K\n" * MAIN))
    @test grecords(g, gsym(g, "P")) == ([["r1", "c1"], ["R2", "c1"]], [(0.0, :eps), (5.0, :none)])   # first spelling R2 kept
    @test g.warnings == 1 && occursin("r9", g.warnlog[1])
    @test isempty(first(grecords(g, gsym(g, "K"))))
    def(x) = first(TIMES.gcondition1(g, "DEFINED $x", false, "", 0))
    @test !def("K") && def("P")                              # $KILL takes DEFINED away (GAMS 54.6.1, 1 Jan 2027)
    @test gdx_uels(g) == ["r1", "R2", "c1"]                  # r9 was read but no record keeps it
    @test_throws DDSyntaxError compile_files(Dict("m.run" => "SET R / r1 /;\nPARAMETER P(R) / r9 1 /;\n" * MAIN))
end

@testset "\$KILL, \$CLEAR, OPTION CLEAR and KILL against \$IF DEFINED (GAMS 54.6.1, compile only, 1 Jan 2027; G141)" begin
    def(g, x) = first(TIMES.gcondition1(g, "DEFINED $x", false, "", 0))
    head = "\$ONEMPTY\n\$ONMULTI\nSET R / A, B /;\n"
    for (cmd, stmt, want) in (("KILL", "", false), ("KILL", "PARAMETER X(R);", false), ("KILL", "PARAMETER X //;", true),
                              ("KILL", "PARAMETER\nX ' '/\n/;", true), ("KILL", "PARAMETER X / A 0, B 0 /;", true),
                              ("KILL", "\$ONEPS\nPARAMETER X / A 0, B 0 /;", true), ("KILL", "PARAMETER X / A 1 /;", true),
                              ("CLEAR", "", true), ("CLEAR", "PARAMETER X(R);", true),
                              ("KILL", "\$CLEAR X", true), ("KILL", "OPTION CLEAR=X;", true), ("KILL", "OPTION KILL=X;", true),
                              ("KILL", "\$CLEAR X\n\$KILL X", false), ("KILL", "OPTION KILL=X;\n\$KILL X", false), ("KILL", "\$KILL X", false))
        g = compile_files(Dict("m.run" => head * "PARAMETER X(R) 'block' //;\n\$$cmd X\n$stmt\n" * MAIN))
        @test def(g, "X") == want
    end
    # several names, other letter case, other items, commas, blanks and line ends, a comment line; after $KILL and for a
    # parameter that is only declared. `Z` is named in the comment alone
    names = ["A1", "A2", "A3", "B1", "B2", "B3", "B4", "B5", "B6", "C1", "C2", "C3", "C4", "C5", "Z"]
    for decl in ("PARAMETER " * join(names .* "(R) //", ", ") * ";\n\$KILL " * join(names, " ") * "\n", "PARAMETER " * join(names .* "(R)", ", ") * ";\n")
        g = compile_files(Dict("m.run" => head * decl * "\$clear a1\n\$CLEAR a2 A3\nOPTION CLEAR=b1;\noption clear = B2 ;\nOption Clear=b3, kill=b4;\n" *
            "OPTIONS KILL=b5, LIMROW=0,KILL=B6;\nOPTION CLEAR=c1,\n* CLEAR=z\n  CLEAR\n = c2;\nOPTION CLEAR=C3 CLEAR=C4\nCLEAR=C5;\n" * MAIN))
        @test [def(g, n) for n in names] == [fill(true, 14); false]
    end
    # in TIMES code: behind a $IF, inside an IF and a LOOP; a quoted string is not an item. The lines stand after
    # maindrv.mod is reached, as the reader refuses executable statements of other files before it
    @test TIMES.gclearnames("IF(0, OPTION CLEAR=C4; );LOOP(R, option kill=C5; ABORT\$(0) 'OPTION CLEAR=Z';)") == ["C4", "C5"]
    @test TIMES.gclearnames("LOOP(R, OPTION CLEAR=A1); CLEAR=5") == ["A1"]
    @test TIMES.gclearnames("OPTION A < B, SOLVEOPT=CLEAR, LIMROW=0") == String[]
    g = compile_files(Dict("m.run" => head * "\$BATINCLUDE s.mod\n" * MAIN,
        "s.mod" => "PARAMETER P(R), Q(R);\n\$IF NOT DEFINED P OPTION CLEAR=P;\n\$IF DEFINED P \$SETGLOBAL WAS YES\n\$IF DEFINED Q \$SETGLOBAL WASQ YES\n"))
    @test def(g, "P") && !def(g, "Q") && g.globals["WAS"] == "YES" && !haskey(g.globals, "WASQ")
    # a set: $KILL makes it DEFINED when it holds no member, and not DEFINED when it does; the other three forms always
    # DEFINED. A scalar goes with the parameters; an alias stands for its set
    for (decl, line, want) in (("SET S(R);", "\$KILL S", true), ("SET S(R) //;", "\$KILL S", true), ("SET S(R) / A /;", "\$KILL S", false),
                               ("SET S(R) / A /;", "\$KILL S\n\$KILL S", true), ("SET S(R) / A /;", "\$CLEAR S\n\$KILL S", true),
                               ("SET S(R) / A /;", "\$KILL S\nSET S / A /;\n\$KILL S", false), ("SET S(R) / A /;", "\$CLEAR S", true),
                               ("SET S(R);", "\$CLEAR S", true), ("SET S(R);", "OPTION CLEAR=S;", true), ("SET S(R);", "OPTION KILL=S;", true),
                               ("SCALAR S;", "\$KILL S", false), ("SCALAR S / 1 /;", "\$KILL S", false), ("SCALAR S;", "\$CLEAR S", true),
                               ("VARIABLE S(R);", "\$KILL S", false), ("VARIABLE S(R);", "\$CLEAR S", true), ("EQUATION S(R);", "OPTION CLEAR=S;", true),
                               ("SET S(R); ALIAS(S,T);", "\$CLEAR T", true), ("SET S(R); ALIAS(S,T);", "OPTION CLEAR=T;", true),
                               ("SET S(R) / A /; ALIAS(S,T);", "\$KILL T", false))
        g = compile_files(Dict("m.run" => head * "\$BATINCLUDE s.mod\n" * MAIN, "s.mod" => decl * "\n" * line * "\n"))
        @test def(g, "S") == want
        @test isempty(gsym(g, "S").members) || occursin("OPTION", line)
    end
end

@testset "records outside a domain set: one warning for each label; the GDX filter (setglobs.gms L13-24)" begin
    # GAMS 54.6.1 on these lines (14 Nov 2026): `**** 0 ERROR(S)   6 WARNING(S)`, one $170 for each
    # label outside its set (r9.c9 has two), as on TIMES-NZ (84 records, 88 warnings; G56)
    head = "\$ONMULTI\n\$ONWARNING\nSET R / r1 /;\nSET C / c1 /;\n"
    data = "PARAMETER P(R,C) / r1.c1 1, r9.c1 2, r9.c9 3, r1.c9 4 /;\nSET Q(R,C) / r9.c9 /;\n"
    g = compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * head * data * MAIN))
    @test g.warnings == 6 && length(g.warnlog) == 6 && length(g.outside) == 4
    @test grecords(g, gsym(g, "P")) == ([["r1", "c1"]], [(1.0, :none)])
    @test isempty(first(grecords(g, gsym(g, "Q"))))
    @test gdx_uels(g) == ["r1", "c1"]
    # without $ONWARNING the first label outside its set is an error
    @test_throws DDSyntaxError compile_files(Dict("m.run" => "\$SET DATAGDX YES\nSET R / r1 /;\nSET C / c1 /;\n" * data * MAIN))
    # the three cases where GAMS's data would differ from the reader's stop the run where maindrv.mod starts:
    # 1. %DATAGDX% is not YES, so no filter runs and GAMS keeps the records (the comparison is case-sensitive)
    @test_throws UnportedError compile_files(Dict("m.run" => head * data * MAIN))
    @test_throws UnportedError compile_files(Dict("m.run" => "\$SET DATAGDX yes\n" * head * data * MAIN))
    #    L13 is a `$IF` without quotes: a blank is dropped, so the filter runs for "YES " and " YES" (G119), not for "yes "
    for v in ("YES ", " YES", "YES\t", "\tYES")
        @test length(compile_files(Dict("m.run" => "\$SET DATAGDX \"$v\"\n" * head * data * MAIN)).outside) == 4
    end
    @test_throws UnportedError compile_files(Dict("m.run" => "\$SET DATAGDX \"yes \"\n" * head * data * MAIN))
    # 2. a record of a one-dimensional set or parameter: the filter loads no one-dimensional symbol again,
    #    so GAMS keeps it (demo12 with such records under GAMS 54.6.1, 14 Nov 2026: BLE(COM), G_OFFTHD(ALLYEAR)
    #    and REG(ALL_REG) keep the record, and TIMES's code runs with it)
    @test_throws UnportedError compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * head * "SET RR(R) / r1, r9 /;\n" * MAIN))
    @test_throws UnportedError compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * head * "PARAMETER V(R) / r1 1, r9 2 /;\n" * MAIN))
    e = try compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * head * "SET RR(R) / r1, r9 /;\n" * MAIN)) catch err; err end
    @test occursin("RR r9", sprint(showerror, e)) && occursin("gdxfilter.gms L11", sprint(showerror, e))
    # 3. the label is in its set by the end of the data: GAMS's filter keeps r9.c1 (GAMS experiment, 14 Nov 2026)
    @test_throws UnportedError compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * head * data * "SET R / r9 /;\n" * MAIN))
    # no record outside a domain: nothing to filter, with or without DATAGDX
    g = compile_files(Dict("m.run" => head * "PARAMETER P(R,C) / r1.c1 1 /;\n" * MAIN))
    @test g.warnings == 0 && isempty(g.outside)
end

@testset "a key given twice in one data statement: GAMS error 172; zeros (G59)" begin
    # each line as GAMS 54.6.1 compiles it (14 Nov 2026)
    dup(body; pre="\$ONMULTI\n\$ONWARNING\n") = compile_files(Dict("m.run" => "\$SET DATAGDX YES\n" * pre * "SET R / r1, r2 /;\n" * body * MAIN))
    @test_throws DDSyntaxError dup("PARAMETER P(R) / r1 1, r2 5, r1 2 /;\n")
    @test_throws DDSyntaxError dup("PARAMETER P(R) / r1 1, r2 5, r1 2 /;\n"; pre="")           # without $ONMULTI too
    @test_throws DDSyntaxError dup("SET Q(R) / r1 'one', r2, r1 'two' /;\n")
    @test_throws DDSyntaxError dup("PARAMETER V(R) / r1 3, R1 EPS /;\n")                      # labels are not case-sensitive
    @test_throws DDSyntaxError dup("PARAMETER Z(R) / r1 3, r1 0 /;\n"; pre="\$ONMULTI\n\$ONEPS\n")   # the zero is an EPS record
    # SET.name is read in TIMES code only (not in DD files): its members count as given
    src(body) = compile_files(Dict("m.run" => "\$ONMULTI\n\$BATINCLUDE d.mod\n" * MAIN, "d.mod" => "SET A / a1, a2 /;\nSET A2 / a2, a3 /;\n" * body))
    @test first(grecords(src("SET B / SET.A, a3 /;\n"), gsym(src("SET B / SET.A, a3 /;\n"), "B"))) == [["a1"], ["a2"], ["a3"]]
    @test_throws DDSyntaxError src("SET B / SET.A, a1 /;\n")
    @test_throws DDSyntaxError src("SET B / SET.A, SET.A2 /;\n")
    @test_throws DDSyntaxError dup("PARAMETER P(R) / r9 1, r2 5, r9 2 /;\n")                  # GAMS: $170, then $170 and $172
    # without $ONEPS a zero is not a record: no error, and the value given in the same statement stays;
    # a zero in a later statement removes the value
    g = dup("PARAMETER Z(R) / r1 3, r2 4, r1 0 /;\nPARAMETER Y(R) / r1 0, r2 4, r1 3 /;\nPARAMETER W(R) / r1 3, r2 4 /;\nPARAMETER W(R) / r1 0 /;\n")
    @test grecords(g, gsym(g, "Z")) == ([["r1"], ["r2"]], [(3.0, :none), (4.0, :none)])
    @test grecords(g, gsym(g, "Y")) == ([["r1"], ["r2"]], [(3.0, :none), (4.0, :none)])
    @test grecords(g, gsym(g, "W")) == ([["r2"]], [(4.0, :none)])
    # the same key in two statements is a merge under $ONMULTI, not an error
    g = dup("PARAMETER P(R) / r1 1 /;\nPARAMETER P(R) / r1 2 /;\nSET A / a1 /;\nSET A / a1 'again' /;\n")
    @test last(grecords(g, gsym(g, "P"))) == [(2.0, :none)]
end

@testset "ranges, SET.x, label lists, \$GOTO, \$ONTEXT, % lines" begin
    g = compile_files(Dict(
        "m.run" => "\$BATINCLUDE sys.mod\n" * MAIN,
        "sys.mod" => "\$ onlisting ontext\nSET IGNORED / i /;\n\$ offtext\nSET Y / 2001*2003 /\nSET E / SET.Y, EOH /\nSET M(Y,Y) / 2001.(2002,2003) /;\n\$GOTO DONE\nSET SKIPPED / s /;\n\$LABEL DONE\n%1\$SET X 1\n"))
    @test gsym(g, "IGNORED") === nothing && gsym(g, "SKIPPED") === nothing
    @test first(grecords(g, gsym(g, "E"))) == [["2001"], ["2002"], ["2003"], ["EOH"]]
    @test first(grecords(g, gsym(g, "M"))) == [["2001", "2002"], ["2001", "2003"]]
end

@testset "a \$MACRO continued over a \$IF line (eqlducs.vda L60-61, SPRSV under ABS)" begin
    body = "\$ macro SP \\\n\$IFI %ABS%==YES -sum(a,x(a))\$b(a)\n*-- comment\nSET AFTER / z /;\n"
    for abs in ("YES", "NO")
        g = compile_files(Dict("m.run" => "\$SET ABS $abs\n\$BATINCLUDE sys.mod\n" * MAIN, "sys.mod" => body))
        @test "SP" in g.macros && first(grecords(g, gsym(g, "AFTER"))) == [["z"]]
    end
end

@testset "GDX label order is the order of first writing (G55)" begin
    g = compile_files(Dict("m.run" => "\$ONMULTI\nSET A / a1, a2 /;\nSET B / b1 /;\nSET A / a0 /;\n" * MAIN))
    @test g.labels.labels == ["a1", "a2", "b1", "a0"]
    @test gdx_uels(g) == ["a1", "a2", "a0", "b1"]
end

@testset "the run must reach maindrv.mod; unknown dollar controls stop" begin
    @test_throws DDSyntaxError compile_files(Dict("m.run" => "SET A / a /;\n"))
    @test_throws DDSyntaxError compile_files(Dict("m.run" => "\$FOO bar\n" * MAIN))
end

@testset "change 2b: TIMES code after maindrv.mod" begin
    files = Dict(
        "m.run" => "\$ONEPS\nSET I / a, b /;\n\$BATINCLUDE maindrv.mod mod\nPARAMETER AFTER(I) 'after' //;\n",
        "maindrv.mod" =>
            # $SETARGS: a name with no argument is empty (setglobs.gms L13, L342)
            "\$SETARGS X1 X2\n\$IF NOT '%X2%'=='' \$EXIT\n" *
            # $IF with nothing after the condition governs the next line (eqobjfix.mod L205)
            "\$IF %NOPE%==YES\nSET SKIPPED / s /;\n\$IF NOT %NOPE%==YES\nSET KEPT / k /;\n" *
            # a declaration that goes on after a dollar line (eqdeclr.mod)
            "EQUATIONS\n  E1(I) 'one' //\n\$IF %NOPE%==YES E9 'not this'\n  E2(I) 'two' //\n;\n" *
            # code from a $IF line joins the next line (prepret.dsc L45-46)
            "\$IF NOT %NOPE%==YES POSITIVE\nVARIABLE V1(I);\nVARIABLE V2(I);\n" *
            # executable statements after maindrv.mod are skipped; they may span dollar lines
            "LOOP(I,\n\$IF %NOPE%==YES DISPLAY I;\n  V1.UP(I) = 1);\n" *
            # $IFE with CARD at compile time; $EVAL
            "\$IFE CARD(I)=2 SET CARD2 / c2 /;\n\$EVAL N '1+2*3'\nSET EV / e%N% /;\n" *
            # macros count as DECLARED and DEFINED (prepret.dsc L41 VNRET; VAR_STS)
            "\$MACRO MAC(X) V2(X)\n\$IF NOT DEFINED MAC PARAMETER MAC(I) //;\n\$IF DECLARED MAC SET MACSEEN / m /;\n" *
            # a scalar's 0 stays 0 under $ONEPS; arguments beyond 9
            "SCALAR Z0 / 0 /;\n\$BATINCLUDE args.mod 1 2 3 4 5 6 7 8 9 10 eleven\n" *
            # blanks before the dot of a key (eqbndcst.mod L22)
            "SET PAIR(I,I) / a   .(a,b) /;\nE1(I).. V1(I) =E= 1;\nVARIABLE UNUSED, UNUSEDI(I);\nEQUATION EMOD;\nMODEL M / E1, EMOD /;\n",
        "args.mod" => "SET ARG11 / %11 /;\n")
    dir = mktempdir()
    for (n, t) in files
        write(joinpath(dir, n), t)
    end
    g = GamsCompile(; dirs=[dir], full=true)
    gams_compile!(g, joinpath(dir, "m.run"))
    @test first(grecords(g, gsym(g, "EV"))) == [["e7"]]
    @test gsym(g, "SKIPPED") === nothing && gsym(g, "KEPT") !== nothing
    @test g.syms["E1"].kind === :equation && haskey(g.syms, "E2") && !haskey(g.syms, "E9")
    @test g.syms["V1"].kind === :variable
    @test gsym(g, "CARD2") !== nothing
    @test !haskey(g.syms, "MAC") && gsym(g, "MACSEEN") !== nothing
    @test last(grecords(g, gsym(g, "Z0"))) == [(0.0, :none)]
    @test first(grecords(g, gsym(g, "ARG11"))) == [["eleven"]]
    @test first(grecords(g, gsym(g, "PAIR"))) == [["a", "a"], ["a", "b"]]
    @test gsym(g, "AFTER") !== nothing                       # the run file goes on after maindrv.mod
    names = [s.name for s in gdx_symbols(g)]
    # G57: an unused scalar variable or equation is left out, and a MODEL statement does not count as
    # a use; one with a domain is always written
    @test "E1" in names && "V1" in names && "UNUSEDI" in names && !("UNUSED" in names) && !("EMOD" in names)
    @test [x[2] for x in g.trace] == ["m.run", "maindrv.mod", "args.mod"]
end

@testset "an assignment makes its symbol DEFINED (G35; preppm.mod L27-28, R_CUREX)" begin
    using TIMES: gassignees
    @test gassignees("R_CUREX(R,CURR,CUR)\$NO=0") == ["R_CUREX"]
    @test gassignees("R_CUREX(R,CURR,CUR)\$(NOT R_CUREX(R,CURR,CUR))\$=G_CUREX(CURR,CUR)") == ["R_CUREX"]
    @test gassignees("IF(CNT=DONE+1,CNT=DONE)") == ["CNT"]                 # the first `=` compares
    @test gassignees("LOOP((R,P)\$X(R,P),GR_GID(R,P)=1)") == ["GR_GID"]
    @test gassignees("A(I)\$((B(I)=1)\$B(I))=YES") == ["A"]
    @test gassignees("V.UP(I) = 1") == String[]                           # an attribute (issue #87)
    @test gassignees("X(I)\$(Y(I) <= 2) = 3") == ["X"]
    @test gassignees("E1(I).. V1(I) =E= 1") == String[]
    # after maindrv.mod, as in preppm.mod: G_CUREX has data, so the assignment to R_CUREX is compiled
    g = compile_files(Dict(
        "m.run" => "SET I / a /;\nPARAMETER G(I) / a 1 /;\n\$BATINCLUDE maindrv.mod mod\n",
        "maindrv.mod" => "PARAMETER R(I), U(I);\n\$IF DEFINED G R(I)\$NO=0;\n\$IF DEFINED R SET RSEEN / r /;\n" *
                         "\$IF DEFINED U SET USEEN / u /;\n"); full=true)
    @test gsym(g, "RSEEN") !== nothing                    # R is DEFINED: its assignment was compiled
    @test gsym(g, "USEEN") === nothing                    # U is only declared
end

@testset "one line's %name% and %1 in one pass, as GAMS 54.6.1 (compile only, 2 Jan 2027; G183)" begin
    using TIMES: GLevel, gsubst
    g = GamsCompile()
    merge!(g.globals, Dict("A" => "aa", "B" => "bb", "AB" => "abval", "AAB" => "aabval", "ONE" => "1", "PCT" => "%", "EMPTY" => "",
        "HASREF" => "pre%aa%post", "D_1" => "dee", "N2" => "2"))
    args = ["first", "second arg", "", "q\"q", "fifth", "aa", "%NOPE%", "aa", "a b", "tenth", "eleven"]
    push!(g.stack, GLevel("/dir/inc.gms", args, Dict{String,String}(), Dict{String,String}()))
    # the line as written, and what GAMS makes of it
    for (line, want) in (
            # an argument: all its digits; beside letters, digits and `%`
            "%1" => "first", "x%1y" => "xfirsty", "%1%2" => "firstsecond arg", "%10" => "tenth", "%11" => "eleven", "%12" => "",
            "%100" => "", "%01" => "first", "%012" => "", "%1.5" => "first.5", "%99999999999999999999" => "", "%0" => "/dir/inc.gms",
            "%00" => "/dir/inc.gms", "%0A%" => "/dir/inc.gmsA%", "%3" => "", "%4" => "q\"q", "%7" => "%NOPE%",
            # an argument before a name: rptlite.rpt L134
            "\"%3%ONE%%3\"" => "\"1\"", "%3%ONE%%3%" => "1%", "%1%A%%1" => "firstaafirst", "%1%ONE%" => "first1", "%1%N2%" => "first2",
            "%1%" => "first%", "%1%%2" => "first%second arg", "%1A%" => "firstA%", "%1%A" => "first%A", "%1_x%A%" => "first_xaa",
            # names beside and inside names; letter case
            "%A%B%" => "aaB%", "%A%%B%" => "aabb", "%%A%%" => "%aa%", "%%A%B%" => "%aaB%", "%a%" => "aa", "%EMPTY%" => "", "%D_1%" => "dee",
            "%EMPTY%%EMPTY%" => "", "%A%%EMPTY%1" => "aa1", "%NAME%N2%%" => "%NAME2%",
            # a name that is not set: its closing `%` opens the next one
            "%NOPE%" => "%NOPE%", "%NOPE%A%" => "%NOPEaa", "%NOPE%%A%" => "%NOPE%aa", "%NOPE%1" => "%NOPEfirst", "%NOPE%1%" => "%NOPEfirst%",
            "%NOPE%%1%%2" => "%NOPE%first%second arg", "%nope.x%A%" => "%nope.xaa", "%NOPE X%A%" => "%NOPE Xaa", "%_U%A%" => "%_Uaa",
            # `%` as text
            "%" => "%", "% A%" => "% A%", "%A %" => "%A %", "100% of %A%" => "100% of aa", "%%" => "%%", "%%%A%" => "%%aa", "%A" => "%A",
            "%A-B%" => "%A-B%", "%A.B%" => "%A.B%", "%*" => "%*", "%*%A%" => "%*aa", "%(%1" => "%(first",
            # `%$` is `$`, but not where the `%` closes a name that is set
            "%\$" => "\$", "%\$X" => "\$X", "%\$%A%" => "\$aa", "%%\$" => "%\$", "%\$\$" => "\$\$", "%\$%\$" => "\$\$", "%A%\$X" => "aa\$X",
            "%1\$X" => "first\$X", "%1%\$X" => "first\$X", "%NOPE%\$(A)" => "%NOPE\$(A)", "100%\$(A)" => "100\$(A)",
            # what is put in is not read again
            "%HASREF%" => "pre%aa%post", "%PCT%A%PCT%" => "%A%", "%PCT%1" => "%1", "%A%PCT%B%PCT%" => "aaPCTbbPCT%",
            # more than one byte to a letter
            "é%A%é%1é" => "éaaéfirsté", "é" => "é")
        @test gsubst(g, line) == want
    end
    # as GAMS: nothing set, and no argument at all
    @test gsubst(GamsCompile(), "%A%x%1") == "%A%x"
    # the names of GAMS's own tables: three have a value here, the others stay whole (GAMS has one for each)
    @test gsubst(g, "%SYSTEM.LICENSELEVEL%%system.title%<%SYSTEM.INCPARENT%>") == "0TIMES<>"
    @test gsubst(g, "%SYSTEM.FILESYS%==MSNT %gams.idir1%A %solvelink.AsyncGrid%;") == "%SYSTEM.FILESYS%==MSNT %gams.idir1%A %solvelink.AsyncGrid%;"
end

@testset "where a line is substituted: once, before it is read (G183)" begin
    set(g, n) = gsym(g, n) === nothing ? nothing : [only(k) for k in first(grecords(g, gsym(g, n)))]
    # an include's lines: data, \$IF and the code after it, \$SET, \$EVAL, \$BATINCLUDE arguments, \$SHIFT, a line that
    # starts with a `%`. `%PCT%A%PCT%` gives the text %A%, which GAMS does not read again in any of them
    g = compile_files(Dict("m.run" => "\$ONMULTI\n\$SETGLOBAL A aa\n\$SETGLOBAL PCT %\n\$SETGLOBAL ONE 1\n\$SETGLOBAL DOL \$\n\$SETGLOBAL STAR *\n" *
        "\$BATINCLUDE inc.mod first \"second arg\" '' d5 five\n" * MAIN,
        "inc.mod" => """
            SET K / 'k1|%PCT%A%PCT%|', 'k2|%3%ONE%%3|', 'k3|%PCT%1|', 'k4|%NOPE%1%|', 'k5|%\$|' /;
            %DOL%SETGLOBAL FROMPCT %PCT%A%PCT%
            %STAR% a comment; SET K / nope /;
            \$IF SET A SET K / 'k7|%PCT%A%PCT%|', 'k8|%PCT%1|' /;
            %EMPTYARG%3
            """ |> x -> replace(x, "%EMPTYARG%3\n" => "%3SET K / 'k9|%PCT%1|' /;\n") * """
            \$IF "%3%ONE%%3"=="1" \$SETGLOBAL ISONE yes
            \$IF "%PCT%A%PCT%"=="aa" \$SETGLOBAL REREAD yes
            \$SET Z1 %PCT%A%PCT%
            \$SETGLOBAL G1 [%Z1%]
            \$SET Z3 'q1' SET Z4 '[%Z3%]'
            \$SETGLOBAL G4 %Z4%
            \$EVALGLOBAL E1 %ONE%%3+1
            \$BATINCLUDE args.mod "%PCT%A%PCT%" "%1" %2 %3 x%3y "it's" %NOPE%1%
            \$SHIFT SETGLOBAL P1 '%1'
            \$SETGLOBAL P2 '%1|%2|%3'
            \$GOTO LAB%ONE%
            \$SETGLOBAL NOTJUMPED yes
            \$LABEL LAB%ONE%
            """,
        "args.mod" => "\$SETGLOBAL ARGS %1|%2|%3|%4|%5|%6|%7|%8|%9\n"))
    @test set(g, "K") == ["k1|%A%|", "k2|1|", "k3|%1|", "k4|%NOPEfirst%|", "k5|\$|", "k7|%A%|", "k8|%1|", "k9|%1|"]
    @test g.globals["FROMPCT"] == "%A%" && g.globals["ISONE"] == "yes" && !haskey(g.globals, "REREAD")
    @test g.globals["G1"] == "[%A%]" && g.globals["G4"] == "[%Z3%]" && g.globals["E1"] == "2"
    @test g.globals["ARGS"] == "%A%|first|second|arg|xy|it's|%NOPEfirst%||"
    @test g.globals["P1"] == "first" && g.globals["P2"] == "second arg||d5" && !haskey(g.globals, "NOTJUMPED")

    # the end-of-line comment goes from the line as written, before the substitution and on a dollar line too, and
    # not inside quotes: with the marker `,%` a value that holds it is no comment (solsysd.v3 L7)
    g = compile_files(Dict("m.run" => "\$ONMULTI\n\$SETGLOBAL A aa\n\$SETGLOBAL C2 ,%\n\$BATINCLUDE inc.mod\n" * MAIN, "inc.mod" => """
        \$EOLCOM !
        SET S / 'a1' /; ! SET S / 'a1no' /;
        SET S / 'a4!x' /;
        \$IF SET A SET S / 'a5!x' /; ! no
        \$SETGLOBAL W1 val ! a note %A%
        \$SETGLOBAL W2 'q!r' SETGLOBAL W3 two
        \$IF 'a!b'=='a!c' \$SETGLOBAL CUT yes
        \$BATINCLUDE args.mod x ! y
        \$EOLCOM ,%
        SET S / 'b1' /;,%A%; SET S / 'b1no' /;
        SET S / 'b4,%A%' /;
        \$IF SET A SET S / 'b5' /;,%A%; SET S / 'b5no' /;
        """, "args.mod" => "\$SETGLOBAL ARGS '%1|%2|%3'\n"))
    @test set(g, "S") == ["a1", "a4!x", "a5!x", "b1", "b4,aa", "b5"]
    @test [g.globals[k] for k in ("W1", "W2", "W3", "ARGS")] == ["val", "q!r", "two", "x||"] && !haskey(g.globals, "CUT")
    # the marker in use given again is cut as a comment (GAMS: error 286); it stays in use, as before
    g = compile_files(Dict("m.run" => "\$EOLCOM !\n\$EOLCOM !\nSET S / a / ! b\n;\n" * MAIN))
    @test set(g, "S") == ["a"]
end

@testset "a syntax error names the file and the line the text stands on" begin
    err(files; kw...) = try compile_files(files; kw...); nothing catch e; e isa DDSyntaxError ? (basename(e.file), e.line, e.msg) : rethrow() end
    # a statement that never ends, from an include: GAMS's rptmisc.rpt L176 was named as line 176 of the run file
    files = Dict("m.run" => "SET R / r1 /;\n\$BATINCLUDE a.mod\n" * MAIN, "maindrv.mod" => "* nothing\n",
        "a.mod" => "SCALAR Z;\n* a comment\n Z = SUM(R,\n\$BATINCLUDE b.mod\n  1;\n", "b.mod" => "* one\n  2 +\n")
    @test err(files; full=true) == ("a.mod", 3, "statement without ';'")
    @test err(files) == ("a.mod", 3, "statement without ';'")                     # up to maindrv.mod too
    # a fault after the open statement, in the file that continues it and after it
    files["a.mod"] = "SCALAR Z;\n Z = SUM(R,\n\$BATINCLUDE b.mod\n\n\n1); SET ? ;\n"
    @test err(files; full=true)[1:2] == ("a.mod", 6)
    files["a.mod"] = "SCALAR Z;\n Z = SUM(R,\n\$BATINCLUDE b.mod\n"
    files["b.mod"] = "* one\n  2); Z = 3;\n SET ? ;\n"
    @test err(files; full=true)[1:2] == ("b.mod", 3)
    # two statements open one after the other: the second is named
    files["b.mod"] = "* one\n  2); Z = 3;\n Z = (4\n"
    @test err(files; full=true) == ("b.mod", 3, "statement without ';'")
    # a declaration over several dollar lines
    files["a.mod"] = "SET A1 / a /,\n\$IF SET NOPE X\n\n  A2 / b /,\n\$IF SET NOPE X\n  A3 / 'x /;\n"
    @test err(files; full=true)[1:2] == ("a.mod", 6)
end
