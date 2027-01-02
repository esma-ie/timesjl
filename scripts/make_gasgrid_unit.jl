# Run gasgrids.vda (TIMES v4.9.8) itself with GAMS on random synthetic gas grids, so that
# test/unit/test_gasgrids_mip.jl checks the data statements and the rows of src/ext/vda/gasgrids.jl against
# GAMS (M1.7 change 3: the pressure points GG_PP, a mixed-integer formulation). The data come from no model:
# made-up sets and random numbers, with EPS, zeros and absent values on purpose.
#
#   TJL_PYTHON=<python with the GAMS API> julia --project=test scripts/make_gasgrid_unit.jl <TIMES_model dir> <out dir> <first seed> <number> [<kind> [<gams>]]
#
# One small GAMS program for each seed: the PREP lines of powerflo.vda L199-203, then gasgrids.vda's main block, DECL
# and MODEL, and CONVERT for the rows, columns, bounds and types. Nothing is solved, and no listing or log is read.
# GAMS stops before CONVERT (return code 3, no matrix/) where a random pressure bound is EPS and the lower is above the upper.
#
# The kinds of grid (`kinds`): `any`, and the forms in which GG_KGF or GG_PP has records when GAMS compiles the
# program and none later:
#   emptied     1 to 3 pipelines whose points have no pressure drop (UP equal to LO, or LO alone), GG_KGF in milestone
#               years only: gasgrids.vda L94 clears GG_KGF, in many grids all of it
#   kgfoption   GG_KGF holds interpolation options at year 0 alone, which fillparm.gms resets (-1 it keeps)
#   ppoption    GG_PP holds such options alone, by UP or LO
#   negative    `any`, with negative pressure bounds here and there (L53-54 under `$=`)
#   solmip      `$SETGLOBAL SOLMIP YES` and no GG_PP, as init_ext.dsc L19 sets it on retirement blocks (RCAP_BLK)
#
# Writes <out dir>/<seed>/{in,out,eqire,matrix,dictmap}, or <out dir>/<kind>-<seed>/... The fixture,
# test/fixtures/gasgrid_unit_gams: seeds 1 (G_NOINTERP 1), 17 (no GG_PP) and 18 (an 'N' count at one end), and
# of the other kinds emptied-203 (UP equal to LO), kgfoption-228 (GG_KGF empty and rows of RPC_EQIRE deleted in both), ppoption-245 and
# solmip-276. Compared on 2 Jan 2027, all equal: 520 grids, the seeds from 201 on (60 any, 60 negative, 100, 80, 110 and 110).

using Random

const REPO = dirname(@__DIR__)
const MILE, YEARS = ["2005", "2010", "2020"], ["0", "2000", "2005", "2010", "2020"]
const REGS, GAS, SL = ["R1", "R2", "R3"], ["GA", "GB"], ["S1", "S2"]

val(rng, lo, hi; eps=0.04) = rand(rng) < eps ? "EPS" : string(round(lo + (hi - lo) * rand(rng); digits=4))

"One random state: the records of every set and parameter gasgrids.vda reads, with a number of pipelines from `pipes`."
function data(rng; pipes=5:9)
    names = ("TOP_IRE", "GR_TOP", "GR_ARC", "GR_FLOW", "RPC_IRE", "RP_IRE", "RTP", "RTPC", "PRC_TS", "RTPCS_VARF", "RTP_VINTYR", "RPC_AIRE",
             "PRC_ACTFLO", "RPC_PG", "RPC_EQIRE", "GG_DENS", "GG_KGF", "GG_KLP", "GG_GAMMA", "GG_PRBD", "GG_PP", "RC_GRID", "GR_GRID", "NRG_GMAP", "PRC")
    d = Dict{String,Vector{String}}(n => String[] for n in names)
    add(n, x) = push!(d[n], x)
    nointerp = rand(rng) < 0.3                                                # G_NOINTERP: fillparm does nothing
    mip = rand(rng) < 0.85
    nodes = [(r, c) for r in REGS for c in GAS]
    for (i, (r, c)) in enumerate(nodes)
        rand(rng) < 0.8 && add("GG_DENS", "$r.$c " * val(rng, 0.5, 1))
        add("GR_GRID", "$(rand(rng) < 0.7 ? 1 : 2).$r.$c")
        rand(rng) < 0.9 && add("NRG_GMAP", "$r.GAS.$c")
        for t in MILE
            rand(rng) < 0.97 && add("RC_GRID", "$r.$t.$c")
            (nointerp || t == "2005" || rand(rng) < 0.3) || continue
            rand(rng) < 0.9 && add("GG_PRBD", "$r.$t.$c.LO " * val(rng, 15, 55))
            rand(rng) < 0.95 && add("GG_PRBD", "$r.$t.$c.UP " * val(rng, 45, 90))
        end
    end
    for i in 1:rand(rng, pipes)
        p = "P$i"
        add("PRC", p)
        ns = shuffle(rng, nodes)
        kind = rand(rng, (:one, :one, :two, :two, :two, :fan, :chain, :intra))
        links = kind == :one ? [(ns[1], ns[2])] : kind == :two ? [(ns[1], ns[2]), (ns[2], ns[1])] :
                kind == :fan ? [(ns[1], ns[2]), (ns[1], ns[3])] :
                kind == :chain ? [(ns[1], ns[2]), (ns[2], ns[1]), (ns[2], ns[3]), (ns[3], ns[2])] :
                [((ns[1][1], "GA"), (ns[1][1], "GB")), ((ns[1][1], "GB"), (ns[1][1], "GA"))]
        default = Set{Any}()                                                  # GR_TOP: one direction of each pair
        for (a, b) in links
            (b, a) in default || push!(default, (a, b))
            add("TOP_IRE", "$(a[1]).$(a[2]).$(b[1]).$(b[2]).$p")
            add("RPC_IRE", "$(a[1]).$p.$(a[2]).EXP"); add("RPC_IRE", "$(b[1]).$p.$(b[2]).IMP")
            add("RPC_EQIRE", "$(b[1]).$p.$(b[2]).IMP")
        end
        for (a, b) in default
            add("GR_TOP", "$(a[1]).$(a[2]).$(b[1]).$(b[2]).$p"); add("GR_ARC", "$(a[1]).$(a[2]).$(b[1]).$(b[2])")
        end
        ends = unique(vcat(first.(links), last.(links)))
        fine = rand(rng) < 0.5
        for (r, c) in ends
            add("GR_FLOW", "$r.$p.$c " * (any(l -> l[1] == (r, c), links) ? "1" : "-1"))
            add("RPC_PG", "$r.$p.$c"); rand(rng) < 0.3 && add("RPC_AIRE", "$r.$p.$c")
        end
        for r in unique(first.(ends))
            add("RP_IRE", "$r.$p")
            foreach(s -> add("PRC_TS", "$r.$p.$s"), fine ? SL : ["ANNUAL"])
        end
        # what the pipeline ends are given: points by UP and LO, an 'N' count, both, or nothing
        how = mip ? rand(rng, (:points, :points, :count, :both, :none)) : :none
        pts = rand(rng, 1:8)
        for (r, c) in ends, t in MILE
            rand(rng) < 0.97 || continue
            add("RTP", "$r.$t.$p"); add("RTPC", "$r.$t.$p.$c"); add("RTP_VINTYR", "$r.$t.$t.$p")
            rand(rng) < 0.5 && add("PRC_ACTFLO", "$r.$t.$p.$c " * val(rng, 0.5, 1.5))
            foreach(s -> rand(rng) < 0.97 && add("RTPCS_VARF", "$r.$t.$p.$c.$s"), fine ? SL : ["ANNUAL"])
            (nointerp || t == "2005" || rand(rng) < 0.3) || continue
            rand(rng) < 0.8 && add("GG_KGF", "$r.$t.$p.$c " * val(rng, 1, 9))
            rand(rng) < 0.3 && add("GG_KLP", "$r.$t.$p.$c " * val(rng, 0.01, 0.2))
            rand(rng) < 0.1 && add("GG_KLP", "$r.$t.$p.ACT " * val(rng, 0.01, 0.2))
            rand(rng) < 0.5 && add("GG_GAMMA", "$r.$t.$p.$c " * val(rng, 0.9, 1.6))
            if how in (:points, :both)
                for j in 1:pts
                    rand(rng) < 0.93 && add("GG_PP", "$r.$t.$p.$c.UP.$j " * val(rng, 50, 100))
                    rand(rng) < 0.93 && add("GG_PP", "$r.$t.$p.$c.LO.$j " * val(rng, 10, 80))
                end
                rand(rng) < 0.05 && add("GG_PP", "$r.$t.$p.$c.$(rand(rng, ("UP", "LO", "N"))).60 70")       # beyond OMG's 51
            end
        end
        if how in (:count, :both)
            for (r, c) in ends
                rand(rng) < 0.6 && add("GG_PP", "$r.0.$p.$c.N.1 " * rand(rng, ("3", "8.4", "8.5", "9", "12", "25", "50", "70", "0.4", "EPS")))
                rand(rng) < 0.1 && add("GG_PP", "$r.2005.$p.$c.N.2 5")
            end
        end
        rand(rng) < 0.1 && mip && add("GG_PP", "$(ends[1][1]).0.$p.$(ends[1][2]).UP.1 " * rand(rng, ("1", "-1", "3")))    # an option alone
    end
    foreach(x -> unique!(l -> first(split(l, ' ')), x), values(d))                 # one value for each record
    return d, nointerp
end

"The state of one seed in the form of `kind` (the header): `data`, with GG_KGF or GG_PP given anew."
function kind_data(rng, kind)
    kind == "any" && return data(rng)
    if kind == "negative"
        d, nointerp = data(rng)
        d["GG_PRBD"] = [rand(rng) < 0.3 && !endswith(x, "EPS") ? replace(x, ' ' => " -") : x for x in d["GG_PRBD"]]
        return d, nointerp
    end
    d, nointerp = data(rng; pipes=kind == "emptied" ? (1:3) : (3:6))
    option() = rand(rng, ("1", "2", "3", "3", "5", "11", "2010", "-1", "EPS"))
    ends = unique(let q = split(first(split(x, ' ')), '.'); "$(q[1]).T.$(q[2]).$(q[3])" end for x in d["GR_FLOW"])
    at(e, t) = replace(e, ".T." => ".$t.")
    if kind == "kgfoption"
        d["GG_KGF"] = [at(e, "0") * " " * option() for e in ends if rand(rng) < 0.7]
        isempty(d["GG_KGF"]) && push!(d["GG_KGF"], at(ends[1], "0") * " 3")
        return d, nointerp
    end
    d["GG_PP"] = String[]
    if kind == "ppoption"
        for e in ends, l in ("UP", "LO")
            rand(rng) < 0.4 && push!(d["GG_PP"], at(e, "0") * ".$l.$(rand(rng, (1, 1, 2, 60))) " * option())
        end
        isempty(d["GG_PP"]) && push!(d["GG_PP"], at(ends[1], "0") * ".UP.1 3")
    elseif kind == "emptied"
        drop = rand(rng) < 0.25                                               # one point with a drop: GG_KGF stays for its pipeline
        for p in d["PRC"]
            equal, v = rand(rng) < 0.6, rand(rng, ("50", "62.5", "EPS"))
            for e in ends, t in MILE
                split(e, '.')[3] == p && (nointerp || t == "2005") || continue
                equal && push!(d["GG_PP"], at(e, t) * ".UP.1 " * v)
                push!(d["GG_PP"], at(e, t) * ".LO.1 " * (drop && v != "EPS" ? "20" : v))
            end
            drop = false
        end
    end
    return d, nointerp
end

block(head, xs) = "$head /\n" * join(("  " * x for x in xs), "\n") * "\n/;\n"

"The state before powerflo.vda PREP: the declarations follow initsys.mod, initmty.mod, initmty.vda and powerflo.vda."
function program(d, nointerp; solmip=false)
    coms = [GAS; "ACT"]
    io = IOBuffer()
    b(h, xs) = print(io, block(h, xs))
    println(io, "\$onEmpty onEps onWarning\nOPTION SOLPRINT=OFF, LIMROW=0, LIMCOL=0;")
    println(io, "\$setglobal PGPRIM \"'ACT'\"\n\$setglobal R_T R,T\n\$setglobal DFLBL '0'\n\$set RESET 0")
    solmip && println(io, "\$setglobal SOLMIP YES")
    b("SET ITEM", coms)
    b("SET ALLYEAR", YEARS); println(io, "ALIAS(ALLYEAR,YEAR,LL);")
    b("SET ALL_TS", ["ANNUAL"; SL]); println(io, "ALIAS(ALL_TS,TS,S,RTS); SET ANNUAL(TS) / ANNUAL /;")
    b("SET ALL_REG", REGS); println(io, "ALIAS(ALL_REG,ALL_R);")
    b("SET REG(ALL_REG)", REGS); println(io, "ALIAS(REG,R);")
    b("SET COM_GRP", [coms; "GAS"]); println(io, "ALIAS(COM_GRP,CG);")
    b("SET COM(COM_GRP)", coms); println(io, "ALIAS(COM,C,COM1,COM2); SET ACTCG(CG) / ACT /; SET NRG_GRID / GAS /;")
    b("SET PRC", d["PRC"]); println(io, "ALIAS(PRC,P); SET J / 1*120 /;")
    println(io, "SET LIM / LO, FX, UP, N /; ALIAS(LIM,L); SET BD(LIM) / LO, FX, UP /;\nSET LNX(L) / N, FX /, IPS / IN, N /, BDUPX(BD) / UP, FX /, BDLOX(BD) / LO, FX /, BDNEQ(BD) / LO, UP /;")
    println(io, "SET IMPEXP / IMP, EXP /; ALIAS(IMPEXP,IE); SET XPT(IE) / EXP /; SET IN_OUT / IN, OUT /; ALIAS(IN_OUT,IO);")
    b("SET MILESTONYR(ALLYEAR)", MILE); println(io, "ALIAS(MILESTONYR,T); SET MODLYEAR(ALLYEAR) / 2005, 2010, 2020 /; ALIAS(MODLYEAR,V);")
    println(io, "SET MIYR_1(ALLYEAR) / 2005 /; SET DATAYEAR(ALLYEAR) / 0, 2000, 2005, 2010, 2020 /; SET DM_YEAR(ALLYEAR) / 2000, 2005, 2010, 2020 /;")
    println(io, "PARAMETER YEARVAL(ALLYEAR) / 2000 2000, 2005 2005, 2010 2010, 2020 2020 /; SET UNCD7(*,*,*,*,*,*,*); PARAMETER MY_ARRAY(ALLYEAR), MY_FIL2(ALLYEAR);")
    println(io, "SCALAR G_NOINTERP / $(Int(nointerp)) /, CNT /0/, DFUNC /0/, MY_F /0/, F /0/, Z /0/, DONE /0/, LAST_VAL /0/, FIRST_VAL /0/, MY_FYEAR /0/;")
    b("SET RC(R,C)", ["$r.$c" for r in REGS for c in GAS]); b("SET RTC(R,ALLYEAR,C)", ["$r.$t.$c" for r in REGS for t in MILE for c in GAS])
    b("SET NRG_GMAP(R,NRG_GRID,C)", d["NRG_GMAP"]); b("SET COM_GMAP(R,CG,C)", ["$r.$c.$c" for r in REGS for c in coms])
    println(io, "SET TRACKC(R,C), TRACKP(R,P), TRACKPC(R,P,C);")
    for (n, dom) in (("TOP_IRE", "ALL_REG,COM,ALL_R,C,P"), ("GR_TOP", "ALL_REG,C,ALL_REG,C,P"), ("GR_ARC", "ALL_REG,C,ALL_REG,C"), ("RPC_IRE", "R,P,C,IE"), ("RP_IRE", "R,P"),
                     ("RTP", "R,ALLYEAR,P"), ("RTPC", "R,ALLYEAR,P,C"), ("PRC_TS", "R,P,TS"), ("RTPCS_VARF", "R,ALLYEAR,P,C,TS"), ("RTP_VINTYR", "R,ALLYEAR,ALLYEAR,P"),
                     ("RPC_AIRE", "R,P,C"), ("RPC_PG", "R,P,CG"), ("RPC_EQIRE", "R,P,C,IE"), ("RC_GRID", "R,T,C"), ("GR_GRID", "J,R,COM"))
        b("SET $n($dom)", d[n])
    end
    b("SET RS_PREV(R,TS,TS)", [["$r.ANNUAL.ANNUAL" for r in REGS]; ["$r.S1.S2" for r in REGS]; ["$r.S2.S1" for r in REGS]])
    b("PARAMETER RS_STG(R,TS)", ["$r.S1 -1" for r in REGS] ∪ ["$r.S2 1" for r in REGS])       # S--RS_STG: S1's is S2, S2's is S1
    b("PARAMETER RS_STGPRD(R,TS)", ["$r.$s $(s == "ANNUAL" ? 1 : 3)" for r in REGS for s in ["ANNUAL"; SL]])
    b("PARAMETER G_YRFR(R,TS)", ["$r.$s $x" for r in REGS for (s, x) in (("ANNUAL", 1), ("S1", 0.4), ("S2", 0.6))])
    for (n, dom) in (("GR_FLOW", "R,P,C"), ("PRC_ACTFLO", "R,ALLYEAR,P,C"), ("GG_DENS", "R,C"), ("GG_GAMMA", "R,YEAR,P,C"), ("GG_KGF", "R,YEAR,P,C"),
                     ("GG_KLP", "R,YEAR,P,C"), ("GG_PRBD", "R,YEAR,C,LIM"), ("GG_PP", "R,YEAR,P,C,L,J"), ("IRE_FLOSUM", "R,YEAR,P,C,TS,IE,C,IO"))
        b("PARAMETER $n($dom)", get(d, n, String[]))
    end
    print(io, """
POSITIVE VARIABLES VAR_IRE(R,YEAR,YEAR,P,C,TS,IE), VAR_ACT(R,YEAR,YEAR,P,TS);
VARIABLE OBJZ;
execute_unload 'in.gdx';
\$BATINCLUDE fillparm GG_GAMMA R 'P,C' ",'0','0','0','0'" T 'RTP(R,T,P)' 'GE 0'
\$BATINCLUDE fillparm GG_KGF   R 'P,C' ",'0','0','0','0'" T 'RTP(R,T,P)' 'GE 0'
\$BATINCLUDE fillparm GG_KLP   R 'P,C' ",'0','0','0','0'" T 'RTP(R,T,P)' 'GE 0'
\$BATINCLUDE fillparm GG_PP    R 'P,C,BD,J'    ",'0','0'" T 'RTP(R,T,P)' 'GE 0'
\$BATINCLUDE fillparm GG_PRBD  R 'C,L' ",'0','0','0','0'" T  1 'GE 0'
\$BATINCLUDE gasgrids.vda
execute_unload 'out.gdx', GG_DENS,GG_GAMMA,GG_KGF,GG_KLP,GG_PRBD,GG_PP,GG_ARC,GG_TOP,GG_LINK,GG_EDGE,GG_WINK,GG_RTC,GG_RTPC,GG_WTX,OMG,GG_M1,
  GG_MM,GG_PPM,GG_PPW,IRE_FLOSUM,CNT,F,Z,DFUNC,MY_F,DONE;
\$BATINCLUDE gasgrids.vda DECL
execute_unload 'eqire.gdx', RPC_EQIRE;
EQUATION EQ_OBJ; EQ_OBJ.. OBJZ =E= 0;
\$BATINCLUDE gasgrids.vda MODEL
MODEL M / ALL /;
OPTION LP=CONVERT, MIP=CONVERT; M.OPTFILE=1;
SOLVE M MINIMIZING OBJZ USING MIP;
""")
    return String(take!(io))
end

# GAMS with no output but its return code: a listing and a log carry licence lines
gams_rc(gams, dir, gms, times_dir) =
    run(pipeline(ignorestatus(Cmd(`$gams $gms lo=0 filecase=4 idir1=$(abspath(times_dir))`; dir)); stdout=devnull, stderr=devnull)).exitcode

function main(times_dir, outroot, first_seed, n, kind="any", gams="gams")
    kind in ("any", "negative", "emptied", "kgfoption", "ppoption", "solmip") || error("no kind $kind")
    py = get(ENV, "TJL_PYTHON", "python3")
    work = mktempdir()
    jobs = String[]
    for seed in parse(Int, first_seed):parse(Int, first_seed)+parse(Int, n)-1
        dir = mkpath(joinpath(work, string(seed)))
        d, nointerp = kind_data(MersenneTwister(seed), kind)
        write(joinpath(dir, "g.gms"), program(d, nointerp; solmip=kind == "solmip"))
        write(joinpath(dir, "convert.opt"), "DumpGDX matrix.gdx\nDictMap dictmap.gdx\n")
        rc = gams_rc(gams, dir, "g.gms", times_dir)
        println("$kind, seed $seed: GAMS return code $rc, G_NOINTERP $(Int(nointerp)), $(length(d["GG_PP"])) records of GG_PP")
        for g in ("in", "out", "eqire", "matrix", "dictmap")
            isfile(joinpath(dir, "$g.gdx")) && push!(jobs, joinpath(dir, "$g.gdx") * "|" * joinpath(abspath(outroot), (kind == "any" ? "" : kind * "-") * string(seed), g))
        end
    end
    write(joinpath(work, "jobs.txt"), join(jobs, "\n"))
    code = "import sys; sys.path.insert(0, sys.argv[1]); from pathlib import Path; from gdx2arrow import convert_gdx\n" *
           "for l in open(sys.argv[2]):\n    a, b = l.strip().split('|'); convert_gdx(Path(a), Path(b))"
    run(pipeline(`$py -c $code $(joinpath(REPO, "reference", "python")) $(joinpath(work, "jobs.txt"))`; stdout=devnull))
    for j in jobs                                                             # no path of this machine in a manifest
        gdx, out = split(j, "|")
        mf = joinpath(out, "manifest.json")
        write(mf, replace(read(mf, String), gdx => "<scripts/make_gasgrid_unit.jl>"))
    end
end

main(ARGS...)
